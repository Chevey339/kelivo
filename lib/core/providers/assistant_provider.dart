import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../../utils/sandbox_path_resolver.dart';
import '../database/business_preferences.dart';
import '../database/business_data.dart'
    show businessJsonWorkerThreshold, needsBusinessJsonWorker;
import '../models/assistant.dart';
import '../models/assistant_copy_options.dart';
import '../models/assistant_regex.dart';
import '../models/preset_message.dart';
import '../services/chat/chat_service.dart';
import '../services/assistant_copy_service.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/avatar_cache.dart';
import '../../utils/app_directories.dart';

class AssistantProvider extends ChangeNotifier {
  static const String _assistantsKey = 'assistants_v1';
  static const String _currentAssistantKey = 'current_assistant_id_v1';
  static const String _orphanedAssistantKey =
      'orphaned_conversations_assistant_id_v1';

  final BusinessPreferences preferences;
  final List<Assistant> _assistants = <Assistant>[];
  String? _currentAssistantId;
  String? _orphanedAssistantId;
  final ChatService? chatService;
  bool _isLoaded = false;

  List<Assistant> get assistants => List.unmodifiable(_assistants);
  String? get currentAssistantId => currentAssistant?.id;
  Assistant? get currentAssistant {
    final idx = _assistants.indexWhere((a) => a.id == _currentAssistantId);
    if (idx != -1) return _assistants[idx];
    if (_assistants.isNotEmpty) return _assistants.first;
    return null;
  }

  bool get currentSearchEnabled => currentAssistant?.searchEnabled ?? false;

  AssistantProvider({required this.preferences, this.chatService}) {
    loaded = _load();
  }

  late final Future<void> loaded;
  bool get isLoaded => _isLoaded;

  Future<void> _load() async {
    if (!preferences.isLoaded) {
      await preferences.load();
    }
    final raw = preferences.getString(_assistantsKey);
    if (raw != null && raw.isNotEmpty) {
      final decoded = raw.length >= businessJsonWorkerThreshold
          ? await compute(_decodeAssistants, raw)
          : _decodeAssistants(raw);
      _assistants
        ..clear()
        ..addAll(decoded);
      // Fix any sandboxed local paths (avatars/backgrounds) imported from other platforms
      bool changed = false;
      for (int i = 0; i < _assistants.length; i++) {
        final a = _assistants[i];
        String? av = a.avatar;
        String? bg = a.background;
        var itemChanged = false;
        if (av != null &&
            av.isNotEmpty &&
            (av.startsWith('/') || av.contains(':')) &&
            !av.startsWith('http')) {
          final fixed = SandboxPathResolver.fix(av);
          if (fixed != av) {
            av = fixed;
            changed = true;
            itemChanged = true;
          }
        }
        if (bg != null &&
            bg.isNotEmpty &&
            (bg.startsWith('/') || bg.contains(':')) &&
            !bg.startsWith('http')) {
          final fixedBg = SandboxPathResolver.fix(bg);
          if (fixedBg != bg) {
            bg = fixedBg;
            changed = true;
            itemChanged = true;
          }
        }
        if (itemChanged) {
          _assistants[i] = a.copyWith(avatar: av, background: bg);
        }
      }
      if (changed) {
        try {
          await _persist();
        } catch (_) {}
      }
    }
    // Do not create defaults here because localization is not available.
    // Defaults will be ensured later via ensureDefaults(context).
    // Restore current assistant if present
    final savedValue = preferences.get(_currentAssistantKey);
    final savedId = savedValue is String ? savedValue : null;
    if (savedId != null && _assistants.any((a) => a.id == savedId)) {
      _currentAssistantId = savedId;
    } else {
      _currentAssistantId = _assistants.firstOrNull?.id;
    }
    await _ensureOrphanedAssistant();
    if (_currentAssistantId != null && savedValue != _currentAssistantId) {
      await preferences.setString(_currentAssistantKey, _currentAssistantId!);
    }
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _ensureOrphanedAssistant() async {
    final savedValue = preferences.get(_orphanedAssistantKey);
    final savedId = savedValue is String ? savedValue : null;
    _orphanedAssistantId =
        (savedId == null ? null : getById(savedId))?.id ??
        _assistants.firstOrNull?.id;
    if (_orphanedAssistantId != null && savedValue != _orphanedAssistantId) {
      await preferences.setString(_orphanedAssistantKey, _orphanedAssistantId!);
    }
  }

  static List<Assistant> _decodeAssistants(String raw) {
    // A decode failure is not an empty installation: ensureDefaults would
    // replace all saved assistant IDs if we swallowed it and returned [].
    final decoded = jsonDecode(raw) as List<dynamic>;
    return [
      for (final e in decoded)
        Assistant.fromJson((e as Map).cast<String, dynamic>()),
    ];
  }

  Assistant _defaultAssistant(AppLocalizations l10n) => Assistant(
    id: const Uuid().v4(),
    name: l10n.assistantProviderDefaultAssistantName,
    systemPrompt: '',
    temperature: null,
    topP: null,
    limitContextMessages: false,
  );

  // Ensure localized default assistants exist; call this after localization is ready.
  Future<void> ensureDefaults(dynamic context) async {
    await loaded;
    if (_assistants.isNotEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    // 1) 默认助手
    _assistants.add(_defaultAssistant(l10n));
    // 2) 示例助手（带提示词模板）
    _assistants.add(
      Assistant(
        id: const Uuid().v4(),
        name: l10n.assistantProviderSampleAssistantName,
        systemPrompt: l10n.assistantProviderSampleAssistantSystemPrompt(
          '{model_name}',
        ),
        temperature: null,
        topP: null,
        limitContextMessages: false,
      ),
    );
    await _persist();
    // Set current assistant if not set
    if (_currentAssistantId == null && _assistants.isNotEmpty) {
      _currentAssistantId = _assistants.first.id;
      await preferences.setString(_currentAssistantKey, _currentAssistantId!);
    }
    notifyListeners();
  }

  String _buildCopyName(Assistant source, AppLocalizations? l10n) {
    final suffix = (l10n?.assistantSettingsCopySuffix ?? 'Copy').trim();
    final baseName = source.name.trim().isEmpty
        ? (l10n?.assistantProviderNewAssistantName ?? 'Assistant')
        : source.name.trim();
    final existingNames = _assistants.map((a) => a.name).toSet();

    String candidate = suffix.isEmpty ? baseName : '$baseName $suffix';
    int counter = 2;
    while (existingNames.contains(candidate)) {
      final counterSuffix = suffix.isEmpty ? '$counter' : '$suffix $counter';
      candidate = '$baseName $counterSuffix';
      counter++;
    }
    return candidate;
  }

  Future<String?> _duplicateLocalFile(
    String? rawPath, {
    required bool isAvatar,
    required String newId,
    required List<File> createdFiles,
  }) async {
    final raw = (rawPath ?? '').trim();
    if (raw.isEmpty) return rawPath;
    if (raw.startsWith('http') || raw.startsWith('data:')) return rawPath;
    final fixed = SandboxPathResolver.fix(raw);
    final src = File(fixed);
    if (!await src.exists()) return rawPath;

    final dir = isAvatar
        ? await AppDirectories.getAvatarsDirectory()
        : await AppDirectories.getImagesDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    String ext = '';
    final dot = fixed.lastIndexOf('.');
    if (dot != -1 && dot < fixed.length - 1) {
      ext = fixed.substring(dot + 1).toLowerCase();
      if (ext.length > 6) ext = 'jpg';
    } else {
      ext = 'jpg';
    }
    final prefix = isAvatar ? 'assistant' : 'background';
    final dest = File(
      '${dir.path}/${prefix}_${newId}_${DateTime.now().millisecondsSinceEpoch}.$ext',
    );
    createdFiles.add(dest);
    await src.copy(dest.path);
    return dest.path;
  }

  Future<String?> _copyLocalAssetToManagedDirectory(
    String? rawPath, {
    required Future<Directory> Function() directoryAsync,
    required String filenamePrefix,
    required String id,
  }) async {
    final raw = (rawPath ?? '').trim();
    if (raw.isEmpty || raw.startsWith('http') || raw.startsWith('data:')) {
      return rawPath;
    }
    if (!(raw.startsWith('/') || raw.contains(':'))) return rawPath;

    final fixed = SandboxPathResolver.fix(raw);
    final src = File(fixed);
    if (!await src.exists()) return rawPath;

    final managedDir = await directoryAsync();
    final managedRoot = p.normalize(managedDir.absolute.path);
    final sourcePath = p.normalize(src.absolute.path);
    if (p.isWithin(managedRoot, sourcePath)) return fixed;

    if (!await managedDir.exists()) {
      await managedDir.create(recursive: true);
    }

    var ext = p.extension(fixed).toLowerCase();
    if (ext.isEmpty || ext.length > 7) ext = '.jpg';
    final safeId = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final dest = File(
      p.join(
        managedDir.path,
        '${filenamePrefix}_${safeId}_${DateTime.now().millisecondsSinceEpoch}$ext',
      ),
    );
    await src.copy(dest.path);
    return dest.path;
  }

  Future<void> _deleteManagedFileIfOwned(
    String? rawPath, {
    required Future<Directory> Function() directoryAsync,
    required String? replacementPath,
  }) async {
    final raw = (rawPath ?? '').trim();
    if (raw.isEmpty) return;
    try {
      final dir = await directoryAsync();
      final root = p.normalize(dir.absolute.path);
      final targetFile = File(raw);
      final target = p.normalize(targetFile.absolute.path);
      if (!p.isWithin(root, target)) return;
      if (replacementPath != null &&
          p.equals(target, p.normalize(File(replacementPath).absolute.path))) {
        return;
      }
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
    } catch (_) {}
  }

  static Future<String> _encodeAssistants(List<Assistant> assistants) async =>
      needsBusinessJsonWorker(assistants.map((a) => a.systemPrompt.length))
      ? compute(Assistant.encodeList, List<Assistant>.of(assistants))
      : Assistant.encodeList(assistants);

  Future<void> _persist() => preferences.runExclusiveMutation(() async {
    await preferences.setString(
      _assistantsKey,
      await _encodeAssistants(_assistants),
    );
    await _ensureOrphanedAssistant();
  });

  Future<void> setCurrentAssistant(String id) async {
    await loaded;
    if (getById(id) == null) return;
    if (_currentAssistantId == id) return;
    _currentAssistantId = id;
    notifyListeners();
    await preferences.setString(_currentAssistantKey, id);
  }

  Assistant? getById(String id) {
    final idx = _assistants.indexWhere((a) => a.id == id);
    if (idx == -1) return null;
    return _assistants[idx];
  }

  /// Resolves conversation ownership consistently for navigation and requests.
  /// Unbound conversations follow the selected assistant. A missing owner uses
  /// the saved recovery assistant without rewriting the stored owner. Its identity
  /// stays stable across selection changes, reordering, and restarts; only
  /// deleting that assistant assigns another existing assistant.
  Assistant? resolveConversationAssistant(String? assistantId) {
    if (assistantId == null) return currentAssistant;
    return getById(assistantId) ??
        getById(_orphanedAssistantId ?? '') ??
        _assistants.firstOrNull;
  }

  // Lightweight accessor so callers don't depend on Assistant.presetMessages symbol
  List<Map<String, String>> getPresetMessagesForAssistant(String? assistantId) {
    Assistant? a;
    if (assistantId != null) {
      a = getById(assistantId);
    } else {
      a = currentAssistant;
    }
    if (a == null) return const <Map<String, String>>[];
    return [
      for (final m in a.presetMessages) {'role': m.role, 'content': m.content},
    ];
  }

  Future<String> addAssistant({String? name, dynamic context}) async {
    final a = Assistant(
      id: const Uuid().v4(),
      name:
          (name ??
          (context != null
              ? AppLocalizations.of(context)!.assistantProviderNewAssistantName
              : 'New Assistant')),
      temperature: null,
      topP: null,
      limitContextMessages: false,
    );
    if (!_isLoaded) await loaded;
    _assistants.add(a);
    await _persist();
    notifyListeners();
    return a.id;
  }

  Future<String?> duplicateAssistant(
    String id, {
    AppLocalizations? l10n,
    AssistantCopyOptions options = const AssistantCopyOptions(),
  }) async {
    if (!_isLoaded) await loaded;
    final source = getById(id);
    if (source == null) return null;
    final newId = const Uuid().v4();
    final createdFiles = <File>[];
    var committed = false;
    try {
      final avatarCopy = await _duplicateLocalFile(
        source.avatar,
        isAvatar: true,
        newId: newId,
        createdFiles: createdFiles,
      );
      final backgroundCopy = await _duplicateLocalFile(
        source.background,
        isAvatar: false,
        newId: newId,
        createdFiles: createdFiles,
      );
      return await preferences.runExclusiveMutation(() async {
        final index = _assistants.indexWhere((a) => a.id == id);
        if (index == -1) return null;
        final copy = source.copyWith(
          id: newId,
          name: _buildCopyName(source, l10n),
          avatar: avatarCopy,
          background: backgroundCopy,
          mcpServerIds: options.mcp
              ? List<String>.of(source.mcpServerIds)
              : const [],
          allowConversationMcp: options.mcp && source.allowConversationMcp,
          delegationEnabled: options.tools && source.delegationEnabled,
          generalSubagentEnabled:
              !options.tools || source.generalSubagentEnabled,
          delegateAssistantIds: options.tools
              ? List.of(source.delegateAssistantIds)
              : const [],
          localToolIds: options.tools
              ? List<String>.of(source.localToolIds)
              : const [],
          imageToolDefaults: options.tools
              ? {
                  for (final e in source.imageToolDefaults.entries)
                    e.key: Map.of(e.value),
                }
              : const {},
          searchEnabled: options.tools && source.searchEnabled,
          defaultWorkspaceId: options.workspace
              ? source.defaultWorkspaceId
              : null,
          clearDefaultWorkspaceId: !options.workspace,
          defaultWorkspaceSetup: options.workspace
              ? null
              : DefaultWorkspaceSetup.automatic,
          skillIds: !options.skills
              ? const []
              : source.skillIds == null
              ? null
              : List<String>.of(source.skillIds!),
          healthDataTypeIds: options.tools
              ? List<String>.of(source.healthDataTypeIds)
              : const [],
          customHeaders: source.customHeaders
              .map((e) => Map<String, String>.from(e))
              .toList(),
          customBody: source.customBody
              .map((e) => Map<String, String>.from(e))
              .toList(),
          presetMessages: source.presetMessages
              .map((m) => PresetMessage(role: m.role, content: m.content))
              .toList(),
          regexRules: !options.regexRules
              ? const []
              : source.regexRules
                    .map(
                      (r) => AssistantRegex(
                        id: const Uuid().v4(),
                        name: r.name,
                        pattern: r.pattern,
                        replacement: r.replacement,
                        scopes: List<AssistantRegexScope>.of(r.scopes),
                        visualOnly: r.visualOnly,
                        replaceOnly: r.replaceOnly,
                        enabled: r.enabled,
                      ),
                    )
                    .toList(),
        );

        final assistants = List<Assistant>.of(_assistants)
          ..insert(index + 1, copy);
        final updates = AssistantCopyService(
          preferences,
        ).relatedUpdates(sourceId: id, targetId: newId, options: options);
        await preferences.setMany({
          _assistantsKey: await _encodeAssistants(assistants),
          ...updates,
        });
        committed = true;
        // Keep edits made while SQLite was committing. Their queued persistence
        // reads the live list after this insertion, so it also retains the copy.
        final currentIndex = _assistants.indexWhere((a) => a.id == id);
        _assistants.insert(
          currentIndex == -1 ? _assistants.length : currentIndex + 1,
          copy,
        );
        notifyListeners();
        return copy.id;
      });
    } finally {
      if (!committed) {
        for (final file in createdFiles) {
          try {
            if (await file.exists()) await file.delete();
          } catch (_) {}
        }
      }
    }
  }

  Future<void> clearModelSelectionsForProvider(
    String providerKey, {
    String? modelId,
  }) async {
    await loaded;
    for (final assistant in assistants) {
      if (assistant.chatModelProvider == providerKey &&
          (modelId == null || assistant.chatModelId == modelId)) {
        await updateAssistant(assistant.copyWith(clearChatModel: true));
      }
    }
    await chatService?.clearConversationModelOverrides(
      providerKey: providerKey,
      modelId: modelId,
    );
  }

  /// Publish a prompt only after its write succeeds. Other settings may change
  /// while the worker is encoding the list; merge into the live assistant so
  /// their queued writes observe both edits.
  Future<void> setSystemPrompt(String id, String text) async {
    if (!_isLoaded) await loaded;
    await preferences.runExclusiveMutation(() async {
      final index = _assistants.indexWhere((a) => a.id == id);
      if (index < 0) return;
      final original = _assistants[index];
      final toSave = List<Assistant>.of(_assistants)
        ..[index] = original.copyWith(systemPrompt: text);
      await preferences.setString(
        _assistantsKey,
        await _encodeAssistants(toSave),
      );

      final currentIndex = _assistants.indexWhere((a) => a.id == id);
      if (currentIndex < 0) return;
      final current = _assistants[currentIndex];
      if (current.systemPromptRevision == original.systemPromptRevision &&
          current.systemPrompt != text) {
        _assistants[currentIndex] = current.copyWith(
          systemPrompt: text,
          systemPromptRevision: current.systemPromptRevision + 1,
        );
        notifyListeners();
      }
    });
  }

  Future<void> updateAssistant(Assistant updated) async {
    if (!_isLoaded) await loaded;
    final idx = _assistants.indexWhere((a) => a.id == updated.id);
    if (idx == -1) return;

    var next = updated;

    try {
      final prev = _assistants[idx];
      final raw = (updated.avatar ?? '').trim();
      final prevRaw = (prev.avatar ?? '').trim();
      final changed = raw != prevRaw;

      if (changed) {
        final avatarPath = await _copyLocalAssetToManagedDirectory(
          raw,
          directoryAsync: AppDirectories.getAvatarsDirectory,
          filenamePrefix: 'assistant',
          id: updated.id,
        );
        if (avatarPath != updated.avatar) {
          await _deleteManagedFileIfOwned(
            prevRaw,
            directoryAsync: AppDirectories.getAvatarsDirectory,
            replacementPath: avatarPath,
          );
          next = updated.copyWith(avatar: avatarPath);
        } else if (raw.isEmpty) {
          await _deleteManagedFileIfOwned(
            prevRaw,
            directoryAsync: AppDirectories.getAvatarsDirectory,
            replacementPath: null,
          );
        }
      }

      // Prefetch URL avatar to allow offline display later
      if (changed && raw.startsWith('http')) {
        try {
          await AvatarCache.getPath(raw);
        } catch (_) {}
      }

      // Handle background persistence similar to avatar, but under images/
      final bgRaw = (updated.background ?? '').trim();
      final prevBgRaw = (prev.background ?? '').trim();
      final bgChanged = bgRaw != prevBgRaw;
      if (bgChanged) {
        final backgroundPath = await _copyLocalAssetToManagedDirectory(
          bgRaw,
          directoryAsync: AppDirectories.getImagesDirectory,
          filenamePrefix: 'background',
          id: updated.id,
        );
        if (backgroundPath != updated.background) {
          await _deleteManagedFileIfOwned(
            prevBgRaw,
            directoryAsync: AppDirectories.getImagesDirectory,
            replacementPath: backgroundPath,
          );
          next = next.copyWith(background: backgroundPath);
        } else if (bgRaw.isEmpty) {
          await _deleteManagedFileIfOwned(
            prevBgRaw,
            directoryAsync: AppDirectories.getImagesDirectory,
            replacementPath: null,
          );
        }
      }
    } catch (_) {
      // On any failure, fall back to the provided value unchanged.
    }

    // A chooser or an asset copy can complete after a prompt edit (or after
    // reordering assistants). Apply settings to the original ID and preserve
    // a prompt newer than the snapshot the caller was editing.
    final currentIndex = _assistants.indexWhere((a) => a.id == updated.id);
    if (currentIndex < 0) return;
    final current = _assistants[currentIndex];
    if (next.systemPromptRevision != current.systemPromptRevision) {
      next = next.copyWith(
        systemPrompt: current.systemPrompt,
        systemPromptRevision: current.systemPromptRevision,
      );
    } else if (next.systemPrompt != current.systemPrompt) {
      next = next.copyWith(
        systemPromptRevision: current.systemPromptRevision + 1,
      );
    }
    final profileRevoked = current.canUseUserProfile && !next.canUseUserProfile;
    _assistants[currentIndex] = next;
    // A waiting tool round must see the revocation before persistence yields.
    if (profileRevoked) notifyListeners();
    await _persist();
    if (!profileRevoked) notifyListeners();
  }

  Future<void> setSearchEnabledForCurrentAssistant(bool enabled) async {
    if (!_isLoaded) await loaded;
    final a = currentAssistant;
    if (a == null || a.searchEnabled == enabled) return;
    await updateAssistant(a.copyWith(searchEnabled: enabled));
  }

  Future<void> reorderAssistantRegex({
    required String assistantId,
    required int oldIndex,
    required int newIndex,
  }) async {
    final idx = _assistants.indexWhere((a) => a.id == assistantId);
    if (idx == -1) return;
    final list = List<AssistantRegex>.of(_assistants[idx].regexRules);
    if (oldIndex < 0 || oldIndex >= list.length) return;
    if (newIndex < 0 || newIndex >= list.length) return;
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    _assistants[idx] = _assistants[idx].copyWith(regexRules: list);
    notifyListeners();
    await _persist();
  }

  Future<bool> deleteAssistant(String id) async {
    if (!_isLoaded) await loaded;
    final idx = _assistants.indexWhere((a) => a.id == id);
    if (idx == -1) return false;
    // Do not allow deleting the last remaining assistant
    if (_assistants.length <= 1) return false;

    await chatService?.deleteConversationsForAssistant(id);

    final removingCurrent = _assistants[idx].id == _currentAssistantId;
    _assistants.removeAt(idx);
    if (removingCurrent) {
      _currentAssistantId = _assistants.isNotEmpty
          ? _assistants.first.id
          : null;
    }
    await _persist();
    if (_currentAssistantId != null) {
      await preferences.setString(_currentAssistantKey, _currentAssistantId!);
    } else {
      await preferences.remove(_currentAssistantKey);
    }
    notifyListeners();
    return true;
  }

  Future<void> reorderAssistants(int oldIndex, int newIndex) async {
    if (!_isLoaded) await loaded;
    if (oldIndex == newIndex) return;
    if (oldIndex < 0 || oldIndex >= _assistants.length) return;
    if (newIndex < 0 || newIndex >= _assistants.length) return;

    final assistant = _assistants.removeAt(oldIndex);
    _assistants.insert(newIndex, assistant);

    // Notify listeners immediately for smooth UI update
    notifyListeners();

    // Then persist the changes
    await _persist();
  }

  // Reorder only within a subset (e.g., assistants belonging to a tag group or ungrouped).
  // subsetIds defines the set and order boundary; other assistants remain in place.
  Future<void> reorderAssistantsWithin({
    required List<String> subsetIds,
    required int oldIndex,
    required int newIndex,
  }) async {
    if (!_isLoaded) await loaded;
    if (oldIndex == newIndex) return;
    if (subsetIds.isEmpty) return;

    // Build subset indices in the master list preserving current order
    final idSet = subsetIds.toSet();
    final subsetIndices = <int>[];
    for (int i = 0; i < _assistants.length; i++) {
      if (idSet.contains(_assistants[i].id)) subsetIndices.add(i);
    }
    if (subsetIndices.isEmpty) return;
    if (oldIndex < 0 || oldIndex >= subsetIndices.length) return;
    if (newIndex < 0 || newIndex >= subsetIndices.length) return;

    // Extract subset in current order
    final subset = subsetIndices
        .map((i) => _assistants[i])
        .toList(growable: true);
    final moved = subset.removeAt(oldIndex);
    subset.insert(newIndex, moved);

    // Merge back into master list
    final merged = <Assistant>[];
    int take = 0;
    for (int i = 0; i < _assistants.length; i++) {
      final a = _assistants[i];
      if (idSet.contains(a.id)) {
        merged.add(subset[take++]);
      } else {
        merged.add(a);
      }
    }
    _assistants
      ..clear()
      ..addAll(merged);

    notifyListeners();
    await _persist();
  }
}
