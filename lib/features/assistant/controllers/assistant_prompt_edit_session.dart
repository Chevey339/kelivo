import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../../../core/providers/assistant_provider.dart';
import '../../../core/services/app_exit_flush.dart';
import '../../../core/services/memory/memory_prompts.dart';
import '../widgets/system_prompt_editor.dart';

/// The inline editors for one assistant share the same draft through route
/// transitions. Keep it available until its last accepted edit reaches SQLite.
class AssistantPromptEditSession {
  AssistantPromptEditSession._(this._provider, this._id, String text)
    : draft = SystemPromptDraft(text),
      timeVariables = ValueNotifier(detectTimeVariables(text)) {
    _lifecycle = AppLifecycleListener(
      onInactive: () {
        unawaited(flush().catchError((Object _) {}));
      },
    );
    AppExitFlush.register(flush);
  }

  static final _sessions = Expando<Map<String, AssistantPromptEditSession>>();

  static AssistantPromptEditSession open(
    AssistantProvider provider,
    String id,
  ) {
    final sessions = _sessions[provider] ??= {};
    final session = sessions.putIfAbsent(
      id,
      () => AssistantPromptEditSession._(
        provider,
        id,
        provider.getById(id)!.systemPrompt,
      ),
    );
    session._owners++;
    return session;
  }

  final AssistantProvider _provider;
  final String _id;
  final SystemPromptDraft draft;
  final ValueNotifier<Future<List<String>>> timeVariables;
  int _owners = 0;
  int _revision = 0;
  int get revision => _revision;
  bool _dirty = false;
  Future<String>? _replacement;
  late final AppLifecycleListener _lifecycle;
  bool get _pending => _dirty || _replacement != null;
  Timer? _timer;
  Future<void>? _writing;

  static Future<List<String>> detectTimeVariables(String text) =>
      text.length > 64 * 1024
      ? compute(MemoryPrompts.detectTimeVariablesInSystemPrompt, text)
      : SynchronousFuture(
          MemoryPrompts.detectTimeVariablesInSystemPrompt(text),
        );

  void edited(VoidCallback onSaveError) {
    _revision++;
    _replacement = null;
    _dirty = true;
    _timer?.cancel();
    void save() => unawaited(flush().catchError((Object _) => onSaveError()));
    if (draft.pageCount == 1) {
      save();
    } else {
      _timer = Timer(const Duration(milliseconds: 350), save);
    }
  }

  Future<void> replace(String text) => saveReplacement(SynchronousFuture(text));

  Future<void> saveReplacement(Future<String> text) {
    _replacement = text;
    _revision++;
    return flush();
  }

  Future<void> flush() {
    _timer?.cancel();
    if (_writing case final writing?) return writing;
    if (!_pending) return Future.value();
    final done = Completer<void>();
    _writing = done.future;
    unawaited(_writePending(done));
    return done.future;
  }

  Future<void> _writePending(Completer<void> done) async {
    Future<String>? replacement;
    try {
      while (_pending) {
        final revision = _revision;
        replacement = _replacement;
        final text = await (replacement ?? draft.snapshot());
        if (revision != _revision) continue;
        if (replacement == null) {
          timeVariables.value = detectTimeVariables(text);
        }
        await _provider.setSystemPrompt(_id, text);
        if (revision == _revision) {
          if (replacement != null) {
            draft.replace(text, atEnd: true);
            timeVariables.value = detectTimeVariables(text);
          }
          _replacement = null;
          _dirty = false;
        }
      }
      done.complete();
    } catch (error, stack) {
      if (identical(replacement, _replacement)) _replacement = null;
      done.completeError(error, stack);
    } finally {
      _writing = null;
      _releaseIfSaved();
    }
  }

  void close() {
    _owners--;
    if (_owners != 0) return;
    if (_pending || _writing != null) {
      // On failure the session keeps the unsaved draft for a retry or reopen.
      unawaited(flush().catchError((Object _) {}));
    } else {
      _releaseIfSaved();
    }
  }

  void _releaseIfSaved() {
    if (_owners != 0 || _pending || _writing != null) return;
    _timer?.cancel();
    _lifecycle.dispose();
    AppExitFlush.unregister(flush);
    _sessions[_provider]!.remove(_id);
    timeVariables.dispose();
    draft.dispose();
  }
}
