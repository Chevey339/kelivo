import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/generation_run.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import '../host/ui_source_map.dart';
import '../host/ui_source_selection.dart';
import '../protocol/ui_source_hash.dart';
import '../protocol/ui_stream_parser.dart';
import '../protocol/ui_validation.dart';
import '../runtime/ui_surface_state.dart';

enum UiTransferDatabase {
  main('main'),
  mergeSource('merge_source');

  const UiTransferDatabase(this.sql);
  final String sql;
}

typedef _Program = ({
  UiSourceFence fence,
  UiValidationResult program,
  String hash,
});
typedef _SavedState = ({
  UiSurfaceSnapshot snapshot,
  String searchText,
  DateTime updatedAt,
});

/// A frozen copy source. Only explicit copy/fork consumes temporary snapshots;
/// ordinary temporary edits never enter the database.
final class UiRevisionTransfer {
  UiRevisionTransfer._(this.message, this.run, this._programs, this._states);

  final ChatMessage message;
  final GenerationRunRow? run;
  final Map<String, _Program> _programs;
  final List<_SavedState> _states;

  static Map<String, _Program> _parsePrograms(ChatMessage message) {
    final result = <String, _Program>{};
    for (final fence in uiEligibleFences(message)) {
      if (!fence.node.closed) continue;
      final parsed = UiStreamParser().update(fence.body, closed: true);
      if (!parsed.invalid) {
        result[fence.surfaceKey] = (
          fence: fence,
          program: parsed.program,
          hash: uiSourceHash(parsed.source),
        );
      }
    }
    return result;
  }

  factory UiRevisionTransfer.temporary(
    ChatMessage message,
    Iterable<UiSurfaceSnapshot> snapshots,
  ) {
    message = message.copyWith();
    final programs = _parsePrograms(message);
    final states = <String, _SavedState>{};
    for (final snapshot in snapshots) {
      final source = programs[snapshot.owner.surfaceKey];
      if (snapshot.owner.revisionId != message.id ||
          source == null ||
          source.hash != snapshot.sourceHash) {
        continue;
      }
      states[snapshot.owner.surfaceKey] = (
        snapshot: UiSurfaceSnapshot(
          owner: snapshot.owner,
          sourceHash: source.hash,
          state: UiSurfaceState.decode(
            source.program,
            snapshot.state.json,
            stateVersion: snapshot.stateVersion,
          ),
        ),
        searchText: '',
        updatedAt: DateTime.now().toUtc(),
      );
    }
    return UiRevisionTransfer._(
      message,
      null,
      programs,
      states.values.toList(),
    );
  }

  GenerationRunState? get generation {
    final state = message.generationState;
    if (state == null) return null;
    return message.isStreaming || !state.isTerminal
        ? GenerationRunState.interrupted
        : state;
  }

  /// Keep ordinary message fingerprints unchanged. Cache-only/default rows do
  /// not create conflicts, but confirmed UI completion is part of its behavior.
  Object? get fingerprint {
    if (_programs.isEmpty) return null;
    final overrides = _states.where((s) => !s.snapshot.state.isDefault).toList()
      ..sort(
        (a, b) =>
            a.snapshot.owner.surfaceKey.compareTo(b.snapshot.owner.surfaceKey),
      );
    return [
      'genui',
      generation == GenerationRunState.completed,
      for (final saved in overrides)
        [
          saved.snapshot.owner.surfaceKey,
          saved.snapshot.sourceHash,
          saved.snapshot.stateVersion,
          saved.snapshot.state.json,
        ],
    ];
  }
}

/// Batch reads and writes belong to the caller's serialized transaction. SQL
/// source names are closed, and ownership always comes from actual message rows.
final class UiStateTransfer {
  const UiStateTransfer(this.db);
  final AppDatabase db;

  Future<Map<String, UiRevisionTransfer>> read({
    UiTransferDatabase source = UiTransferDatabase.main,
    String? conversationId,
    Iterable<String>? revisionIds,
  }) async {
    if ((conversationId == null) == (revisionIds == null)) {
      throw ArgumentError('Choose one source selector');
    }
    final result = <String, UiRevisionTransfer>{};
    if (conversationId != null) {
      result.addAll(
        await _read(source, 'm.conversation_id = ?', [conversationId]),
      );
    } else {
      final ids = revisionIds!.toSet().toList();
      for (var start = 0; start < ids.length; start += 400) {
        final batch = ids.skip(start).take(400).toList();
        result.addAll(
          await _read(
            source,
            'm.id IN (${List.filled(batch.length, '?').join(',')})',
            batch,
          ),
        );
      }
    }
    return result;
  }

  Future<Map<String, UiRevisionTransfer>> _read(
    UiTransferDatabase source,
    String where,
    List<String> values,
  ) async {
    final schema = source.sql;
    final variables = values.map(Variable<String>.new).toList();
    final messages = await db
        .customSelect(
          'SELECT m.* FROM $schema.message_rows m WHERE $where;',
          variables: variables,
        )
        .get();
    if (messages.isEmpty) return {};
    final parts = await db
        .customSelect(
          'SELECT p.revision_id, p.kind, p.payload FROM $schema.message_part_rows p '
          'JOIN $schema.message_rows m ON m.id = p.revision_id WHERE $where '
          'ORDER BY p.revision_id, p.ordinal;',
          variables: variables,
        )
        .get();
    final states = await db
        .customSelect(
          'SELECT s.* FROM $schema.gen_ui_surface_state_rows s '
          'JOIN $schema.message_rows m ON m.id = s.revision_id WHERE $where;',
          variables: variables,
        )
        .get();
    final runs = await db
        .customSelect(
          'SELECT r.* FROM $schema.generation_run_rows r '
          'JOIN $schema.message_rows m ON m.id = r.target_revision_id WHERE $where '
          'ORDER BY r.created_at DESC, r.updated_at DESC, r.id DESC;',
          variables: variables,
        )
        .get();
    final partsById = <String, List<MessagePart>>{};
    for (final part in parts) {
      final kind = part.read<String>('kind');
      final payload = part.read<String>('payload');
      partsById.putIfAbsent(part.read<String>('revision_id'), () => []).add(
        switch (kind) {
          'text' => TextPart(payload),
          'reasoning' => ReasoningPart(payload),
          _ => UnknownPart(rawKind: kind, payload: payload),
        },
      );
    }
    final latest = <String, GenerationRunRow>{};
    for (final raw in runs) {
      final run = db.generationRunRows.map(raw.data);
      latest.putIfAbsent(run.targetRevisionId, () => run);
    }
    final byId = <String, List<GenUiSurfaceStateRow>>{};
    for (final raw in states) {
      final state = db.genUiSurfaceStateRows.map(raw.data);
      byId.putIfAbsent(state.revisionId, () => []).add(state);
    }
    final result = <String, UiRevisionTransfer>{};
    for (final raw in messages) {
      final row = db.messageRows.map(raw.data);
      final messageParts = partsById[row.id] ?? const <MessagePart>[];
      final run = latest[row.id];
      final message =
          ChatMessage(
            id: row.id,
            conversationId: row.conversationId,
            role: row.role,
            timestamp: row.timestamp,
            isStreaming: row.isStreaming,
            parts: messageParts,
            reasoningSegmentsJson: row.reasoningSegmentsJson,
            reasoningText: messageParts
                .whereType<ReasoningPart>()
                .map((p) => p.text)
                .join('\n'),
          )..hydrateGenerationState(
            run == null ? null : GenerationRunState.fromDatabase(run.state),
          );
      final programs = UiRevisionTransfer._parsePrograms(message);
      final saved = <_SavedState>[];
      for (final state in byId[row.id] ?? const <GenUiSurfaceStateRow>[]) {
        final program = programs[state.surfaceKey];
        if (program == null || program.hash != state.sourceHash) continue;
        // Matching malformed private data is an error, never a default reset.
        saved.add((
          snapshot: UiSurfaceSnapshot(
            owner: UiSurfaceOwner(
              revisionId: row.id,
              surfaceKey: state.surfaceKey,
            ),
            sourceHash: state.sourceHash,
            state: UiSurfaceState.decode(
              program.program,
              state.stateJson,
              stateVersion: state.stateVersion,
            ),
          ),
          searchText: state.searchText,
          updatedAt: state.updatedAt,
        ));
      }
      result[row.id] = UiRevisionTransfer._(message, run, programs, saved);
    }
    return result;
  }

  /// SQLite has already copied the text byte-for-byte. Only revisions with
  /// saved overrides need their source programs decoded. Ordinary generation
  /// runs carry the same terminal state without loading either message body.
  Future<void> copyFromBackup({
    required String sourceConversationId,
    required String targetConversationId,
    required Map<String, String> messageIdMap,
  }) async {
    final owners = await db
        .customSelect(
          'SELECT m.id, EXISTS (SELECT 1 FROM merge_source.gen_ui_surface_state_rows s '
          'WHERE s.revision_id = m.id) AS has_state FROM merge_source.message_rows m '
          "WHERE m.conversation_id = ? AND m.role = 'assistant' AND (has_state OR "
          'EXISTS (SELECT 1 FROM merge_source.generation_run_rows r WHERE r.target_revision_id = m.id))',
          variables: [Variable<String>(sourceConversationId)],
        )
        .get();
    final saved = owners
        .where((r) => r.read<bool>('has_state'))
        .map((r) => r.read<String>('id'));
    for (final ids in saved.slices(16)) {
      await copy(
        sources: await read(
          source: UiTransferDatabase.mergeSource,
          revisionIds: ids,
        ),
        messageIdMap: {for (final id in ids) id: messageIdMap[id]!},
        targetConversationId: targetConversationId,
      );
    }
    final runsOnly = owners
        .where((r) => !r.read<bool>('has_state'))
        .map((r) => r.read<String>('id'));
    for (final ids in runsOnly.slices(256)) {
      final runs = await db
          .customSelect(
            'SELECT r.*, m.is_streaming AS source_streaming FROM merge_source.generation_run_rows r '
            'JOIN merge_source.message_rows m ON m.id = r.target_revision_id '
            "WHERE m.id IN (${List.filled(ids.length, '?').join(',')}) "
            'ORDER BY r.created_at DESC, r.updated_at DESC, r.id DESC',
            variables: ids.map(Variable<String>.new).toList(),
          )
          .get();
      final seen = <String>{};
      await db.batch((batch) {
        for (final row in runs) {
          final run = db.generationRunRows.map(row.data);
          if (!seen.add(run.targetRevisionId)) continue;
          final state = GenerationRunState.fromDatabase(run.state);
          batch.insert(
            db.generationRunRows,
            _copiedRun(
              oldRun: run,
              generation:
                  row.read<bool>('source_streaming') || !state.isTerminal
                  ? GenerationRunState.interrupted
                  : state,
              targetConversationId: targetConversationId,
              targetId: messageIdMap[run.targetRevisionId]!,
              createdAt: run.createdAt,
            ),
          );
        }
      });
    }
  }

  GenerationRunRowsCompanion _copiedRun({
    required GenerationRunRow? oldRun,
    required GenerationRunState generation,
    required String targetConversationId,
    required String targetId,
    required DateTime createdAt,
  }) {
    final terminalAt = [
      DateTime.now().toUtc(),
      createdAt,
      if (oldRun != null) oldRun.updatedAt,
    ].reduce((a, b) => a.isAfter(b) ? a : b);
    return GenerationRunRowsCompanion.insert(
      id: const Uuid().v4(),
      conversationId: targetConversationId,
      targetRevisionId: targetId,
      state: generation.databaseValue,
      createdAt: createdAt,
      updatedAt: oldRun?.terminalAt == null ? terminalAt : oldRun!.updatedAt,
      terminalAt: Value(oldRun?.terminalAt ?? terminalAt),
      errorCode: Value(
        generation == GenerationRunState.completed ? null : oldRun?.errorCode,
      ),
    );
  }

  Future<void> copy({
    required Map<String, UiRevisionTransfer> sources,
    required Map<String, String> messageIdMap,
    required String targetConversationId,
  }) async {
    final targets = await read(revisionIds: messageIdMap.values);
    for (final entry in messageIdMap.entries) {
      final source = sources[entry.key];
      if (source == null) continue; // Synthetic summary has no source owner.
      final target = targets[entry.value];
      if (target == null ||
          target.message.conversationId != targetConversationId) {
        throw StateError('genui_copy_target_missing');
      }
      if (source.message.role != 'assistant' ||
          target.message.role != 'assistant' ||
          source.message.content != target.message.content) {
        continue;
      }
      final generation = source.generation;
      if (generation != null) {
        if (target.run != null) throw StateError('genui_copy_target_not_new');
        await db
            .into(db.generationRunRows)
            .insert(
              _copiedRun(
                oldRun: source.run,
                generation: generation,
                targetConversationId: targetConversationId,
                targetId: entry.value,
                createdAt: source.run?.createdAt ?? source.message.timestamp,
              ),
            );
      }
      for (final saved in source._states) {
        final original = source._programs[saved.snapshot.owner.surfaceKey]!;
        final from =
            original.fence.run.joinedStart + original.fence.node.span.start;
        final to =
            original.fence.run.joinedStart + original.fence.node.span.end;
        _Program? matching;
        for (final candidate in target._programs.values) {
          final fence = candidate.fence;
          if (fence.run.joinedStart + fence.node.span.start == from &&
              fence.run.joinedStart + fence.node.span.end == to &&
              fence.source == original.fence.source &&
              candidate.hash == original.hash) {
            matching = candidate;
            break;
          }
        }
        if (matching == null) continue;
        final normalized = UiSurfaceState.decode(
          matching.program,
          saved.snapshot.state.json,
          stateVersion: saved.snapshot.stateVersion,
        );
        await db
            .into(db.genUiSurfaceStateRows)
            .insert(
              GenUiSurfaceStateRowsCompanion.insert(
                revisionId: entry.value,
                surfaceKey: matching.fence.surfaceKey,
                sourceHash: matching.hash,
                stateJson: Value(normalized.json),
                searchText: Value(saved.searchText),
                updatedAt: saved.updatedAt,
              ),
            );
      }
    }
  }
}
