import 'dart:convert';

import '../../database/chat_database_repository.dart';
import '../../models/carried_original.dart';
import '../../models/chat_message.dart';
import '../../models/native_compaction.dart';
import 'memory_block_builder.dart';

/// Native compression can retain complete model inputs. Rebuild their readable
/// user text for the current assistant without changing the persisted history.
Future<List<ChatMessage>> profileAwareHistory(
  List<ChatMessage> history, {
  required bool includeUserProfile,
  required ChatDatabaseRepository? repository,
}) async {
  if (includeUserProfile) return history;
  final carriedIds = <String>{};
  final nativeIds = <String>{};
  final sourceConversations = <String>{};
  final retained = <ChatMessage>{};
  for (final message in history) {
    final artifacts = message.providerArtifactSnapshot;
    if (artifacts.containsKey(carriedModelInputKey)) {
      retained.add(message);
      carriedIds.add(carriedSourceId(message.id));
    } else if (artifacts[nativeCompactionArtifactKind] case final native?
        when native.contains('<user_profile') ||
            native.contains('[…truncated…]')) {
      retained.add(message);
      if (artifacts[nativeProfileSourceIdsKey] case final ids?) {
        nativeIds.addAll((jsonDecode(ids) as List).whereType<String>());
      }
      if (artifacts[nativeProfileConversationKey] case final id?) {
        sourceConversations.add(id);
      }
    }
  }
  if (retained.isEmpty) return history;
  final sources =
      await repository?.profileReplaySources(
        carriedIds: carriedIds,
        nativeIds: nativeIds,
        sourceConversations: sourceConversations,
      ) ??
      const [];
  final byId = {for (final source in sources) source.id: source};

  bool retainedFrom(String text, String input) {
    if (text == input) return true;
    const cut = '\n[…truncated…]\n';
    final at = text.indexOf(cut);
    return at >= 0 &&
        input.startsWith(text.substring(0, at)) &&
        input.endsWith(text.substring(at + cut.length));
  }

  String filter(String text, {String? sourceId, String? beforeEdit}) {
    final captured = beforeEdit ?? text;
    final known = byId[sourceId];
    final candidates = known == null ? sources : [known];
    for (final source in candidates) {
      final frozen = source.frozen;
      if (frozen != null && retainedFrom(captured, frozen)) {
        if (!source.injected) return text;
        return MemoryBlockBuilder.withoutUserProfile(
          text,
          frozen: frozen,
          beforeEdit: beforeEdit,
          originalText: source.text,
        );
      }
    }
    // A user can paste a snapshot from the context viewer. A message template
    // or timestamp can follow the pasted text in the retained request.
    if (candidates.any(
      (s) =>
          s.text.contains('<user_profile') &&
          (captured.startsWith(s.text) || retainedFrom(captured, s.text)),
    )) {
      return text;
    }
    return MemoryBlockBuilder.withoutUserProfile(
      text,
      beforeEdit: beforeEdit,
      originalText: known?.text ?? '',
    );
  }

  Map<String, dynamic> filterWire(
    Map<String, dynamic> wire, {
    String? sourceId,
    String? beforeEdit,
  }) {
    if (wire['role'] != 'user') return wire;
    String redact(String text) =>
        filter(text, sourceId: sourceId, beforeEdit: beforeEdit);
    final content = wire['content'];
    if (content is String) return {...wire, 'content': redact(content)};
    if (content is! List) return wire;
    return {
      ...wire,
      'content': [
        for (final part in content)
          if (part is Map &&
              part['type'] == 'input_text' &&
              part['text'] is String)
            {...part, 'text': redact(part['text'] as String)}
          else
            part,
      ],
    };
  }

  ChatMessage project(ChatMessage message) {
    if (!retained.contains(message)) return message;
    final artifacts = Map.of(message.providerArtifactSnapshot);
    if (NativeCompactionPayload.forMessage(message) case final native?) {
      artifacts[nativeCompactionArtifactKind] = jsonEncode({
        ...native.toJson(),
        'output': native.output.map(filterWire).toList(),
      });
      return message.copyWith()..hydrateProviderArtifacts(artifacts);
    }
    final sourceId = carriedSourceId(message.id);
    final beforeEdit = artifacts.remove(carriedModelInputKey);
    if (artifacts[carriedArtifactKind] case final wire?) {
      artifacts[carriedArtifactKind] = jsonEncode(
        filterWire(
          (jsonDecode(wire) as Map).cast<String, dynamic>(),
          sourceId: sourceId,
          beforeEdit: beforeEdit,
        ),
      );
    }
    final text = filter(
      message.content,
      sourceId: sourceId,
      beforeEdit: beforeEdit,
    );
    return message.copyWith(content: text)..hydrateProviderArtifacts(artifacts);
  }

  return history.map(project).toList();
}
