import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show CancelToken;

import '../api/tool_call_cancellation.dart';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../theme/chat_bubble_style.dart';
import '../../models/media_creation.dart';
import '../../models/api_keys.dart';
import '../asr/asr_service_options.dart';
import '../../../shared/markdown/kelivo_markdown_extensions.dart';
import '../../../features/world_book/utils/world_book_import.dart';
import '../workspace/workspace_file_coordinator.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/mcp_structured_image.dart';
import '../../../utils/utf16_safe_cut.dart';
import '../../models/assistant.dart';
import '../../models/assistant_regex.dart';
import '../../models/instruction_injection.dart';
import '../../models/quick_phrase.dart';
import '../../models/scheduled_task.dart';
import '../../models/world_book.dart';
import '../../providers/assistant_provider.dart';
import '../../providers/instruction_injection_provider.dart';
import '../../providers/mcp_provider.dart';
import '../../providers/model_provider.dart';
import '../../providers/quick_phrase_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/tag_provider.dart';
import '../../providers/world_book_provider.dart';
import '../conversation_tool_permissions.dart';
import '../logging/context_log_tail_reader.dart';
import '../logging/log_redactor.dart';
import '../logging/reverse_log_reader.dart';
import '../model_spec/model_spec_resolver.dart';
import '../chat/chat_service.dart';
import '../scheduled_tasks_service.dart';
import '../search/search_service.dart';
import '../skills/skills_service.dart';
import '../subagent/delegation.dart';
import '../tts/network_tts.dart';
import '../../../features/settings/logs/request_log_tail_reader.dart';
import '../workspace/workspace_tool_context.dart';
import '../workspace/workspace_runtime.dart';
import 'command.dart';
import 'control_resource.dart';

part 'provider_commands.dart';
part 'worldbook_commands.dart';
part 'assistant_commands.dart';
part 'settings_commands.dart';
part 'log_commands.dart';

class AppControlService {
  AppControlService({
    required this.read,
    required this.assistantId,
    required this.conversationId,
    this.currentProvider,
    this.currentModel,
    this.workspace,
    this.openPage,
    this.fileToolEnabled,
    this.fetchModels = ProviderManager.listModels,
  });
  final T Function<T>() read;
  final String assistantId, conversationId;
  final String? currentProvider, currentModel;
  final WorkspaceToolContext? workspace;
  final Future<List<ModelSpec>> Function(
    ProviderConfig, {
    CancelToken? cancelToken,
  })
  fetchModels;
  final void Function(String)? openPage;
  final bool Function(String)? fileToolEnabled;
  static const toolName = 'kelivo';
  SettingsProvider get settings => read<SettingsProvider>();
  AssistantProvider get assistants => read<AssistantProvider>();
  WorldBookProvider get books => read<WorldBookProvider>();
  McpProvider get mcp => read<McpProvider>();
  String _id() => const Uuid().v4();
  static const _equal = DeepCollectionEquality();
  static String _clip(Object? value, [int max = 320]) {
    final s = value is String ? value : jsonEncode(value);
    return s.length <= max ? s : '${truncateHeadUtf16Safe(s, max)}…';
  }

  Set<String>? schedulingNames(String domain, String name, [String? parent]) {
    try {
      final rows = switch (domain) {
        'task' => ScheduledTasksService.instance.tasks.map(
          (t) => (t.id, t.name),
        ),
        'phrase' => read<QuickPhraseProvider>().phrases.map(
          (p) => (p.id, p.title),
        ),
        'worldbook entry' =>
          books
              .getById(resolveRecord(_worldBooks().records(), parent).id)!
              .entries
              .map((e) => (e.id, e.name)),
        _ => _resourceFor(domain, {
          if (domain == 'provider key') 'provider': parent,
          if (domain == 'assistant regex' &&
              parent != null &&
              parent.isNotEmpty)
            'assistant': parent,
        }).records().map((r) => (r.id, r.name)),
      };
      final key = (domain == 'assistant' && name.isEmpty ? assistantId : name)
          .toLowerCase();
      final names = <String>{};
      for (final (id, title) in rows) {
        if (id.toLowerCase() == key || title.toLowerCase() == key) {
          names.addAll([id.toLowerCase(), title.toLowerCase()]);
        }
      }
      return names.isEmpty ? null : names;
    } on ControlError {
      return null;
    } // An earlier call may still be creating the parent.
  }

  Future<ClientToolResult> run(
    Fields args,
    ToolCallPermission permission,
  ) async {
    AppCommand? call;
    try {
      permission.check();
      call = AppCommand.parse(args);
      if (call.helpPath case final path?) {
        final output = manualTopics.contains(path)
            ? await _manual(path)
            : AppCommand.help(path);
        permission.check();
        return _result(call, output);
      }
      await _ready(call.spec.object);
      permission.check();
      if (call.spec.object == 'log') return await _log(call, permission);
      if (call.spec.object == 'page') {
        if (![
              'providers',
              'mcp',
              'default-model',
              'backup',
            ].contains(call.target) ||
            openPage == null) {
          throw const ControlError('Page unavailable. See kelivo page --help.');
        }
        openPage!(call.target!);
        return _result(call, 'Opened ${call.target}.');
      }
      if (call.spec.object == 'worldbook' &&
          ['import', 'export'].contains(call.spec.action)) {
        return await _bookFile(call, permission);
      }
      if (call.spec.object == 'worldbook entry' &&
          call.options.containsKey('json')) {
        return await _batchEntries(call, permission);
      }
      if (call.spec.object == 'provider models' &&
          call.spec.action == 'fetch') {
        return await _fetchModels(call, permission);
      }
      if (call.spec.action == 'select' || call.spec.action == 'assign') {
        return await _selection(call, permission);
      }
      final resource = _resourceFor(
        call.spec.object,
        call.options,
        target: call.target,
      );
      return await _operate(call, resource, permission);
    } on ToolPermissionException catch (e) {
      return ClientToolResult(
        '${e.code}: ${LogRedactor.redactText(e.message)}',
        metadata: {
          'toolPermissionError': e.code,
          'appControl': {
            'status': 'denied',
            'object': call?.spec.object,
            'action': call?.spec.action,
            'target': call?.target,
          },
        },
      );
    } on ControlError catch (e) {
      return _error(
        call,
        e.code,
        '${e.message}${call == null || call.helpPath != null ? '' : '\nUsage: ${call.spec.usage}'}',
      );
    } on TimeoutException {
      return _error(
        call,
        'timeout',
        'The read timed out. Retry when the service is available.',
      );
    } catch (_) {
      // Transport and parser exceptions may carry a request, credentials or file content.
      return _error(
        call,
        'execution_error',
        'The operation could not be completed. Read the current state before retrying.',
      );
    }
  }

  Future<void> _ready(String object) async {
    switch (object) {
      case 'worldbook' || 'worldbook entry' || 'worldbook binding':
        await books.initialize();
      case 'mcp':
        await mcp.loaded;
      case 'assistant' || 'assistant regex':
        await assistants.loaded;
      case 'injection':
        await read<InstructionInjectionProvider>().initialize();
      case 'phrase':
        await read<QuickPhraseProvider>().initialize();
      case 'skill':
        await read<SkillsService>().loaded;
      case 'task':
        await ScheduledTasksService.instance.refresh();
      case 'tag':
        await read<TagProvider>().loaded;
      default:
        await settings.loaded;
    }
  }

  ControlResource _resourceFor(
    String object,
    Fields scope, {
    String? target,
    bool restoring = false,
  }) => switch (object) {
    'provider' => _providers(),
    'provider key' => _providerKeys(scope['provider']),
    'provider models' => _models(scope['provider'] ?? target),
    'mcp' => _servers(),
    'worldbook' => _worldBooks(),
    'worldbook binding' => _bookBindings(scope['assistant']),
    'worldbook entry' => _entries(scope['book']),
    'assistant' => _assistants(restoring: restoring),
    'assistant regex' => _regex(scope['assistant']),
    'phrase' => _phrases(scope['assistant']),
    'injection' => _injections(scope['assistant'] ?? assistantId),
    'tag' => _tags(),
    'skill' => _skills(),
    'task' => _tasks(scope['assistant']),
    'settings' => _settings(restoring: restoring),
    'message-style' => _styles(),
    'search' => _networkService(object),
    'voice' || 'voice input' => _networkService(object),
    _ => throw const ControlError('Unknown object.'),
  };

  static bool _secret(String key) =>
      const {'apiKey', 'api-key', 'env', 'headers', 'args'}.contains(key);
  static bool _hasValue(dynamic v) =>
      v != null &&
      v != '' &&
      !(v is Map && v.isEmpty) &&
      !(v is List && v.isEmpty);
  static bool _privateEndpoint(Object? value) {
    final uri = value is String ? Uri.tryParse(value) : null;
    return uri != null && (uri.userInfo.isNotEmpty || uri.hasQuery);
  }

  static dynamic _visible(String key, dynamic value) => _secret(key)
      ? (_hasValue(value) ? 'set' : 'unset')
      : {'baseUrl', 'base-url', 'url'}.contains(key) && _privateEndpoint(value)
      ? Uri.parse(value)
            .replace(userInfo: '', query: '', fragment: '')
            .toString()
            .split('?')
            .first
      : value;
  ClientToolResult _error(AppCommand? c, String code, String message) =>
      ClientToolResult(
        '$code: ${LogRedactor.redactText(message)}',
        metadata: {
          'appControl': {
            'object': c?.spec.object,
            'action': c?.spec.action,
            'status': 'error',
          },
        },
      );
  ClientToolResult _result(
    AppCommand c,
    String text, {
    String? id,
    String? target,
    List<String> facts = const [],
    Fields? receipt,
    String? fillKey,
  }) => ClientToolResult(
    LogRedactor.redactText(_clip(text, 24000)),
    metadata: {
      'appControl': {
        'object': c.helpPath != null ? 'help' : c.spec.object,
        'action': c.helpPath != null ? 'help' : c.spec.action,
        'target': target ?? c.target ?? c.helpPath,
        'read': c.readOnly,
        'status': 'done',
        if (id != null) 'id': id,
        if (facts.isNotEmpty)
          'facts': facts.map(LogRedactor.redactText).toList(),
        if (receipt != null) 'undo': receipt,
        if (fillKey != null) 'fillKey': fillKey,
      },
    },
  );

  Future<ClientToolResult> _operate(
    AppCommand c,
    ControlResource res,
    ToolCallPermission perm,
  ) async {
    final action = c.spec.action, object = c.spec.object;
    final isModels = object == 'provider models';
    final String? target = isModels ? c.options['model'] : c.target;
    if (action == 'list') {
      final rows = res.records().toList();
      String describe(ControlRecord r) {
        final label = '${r.name} [${r.id}]';
        if (object != 'task') return label;
        final f = r.fields;
        return [
          label,
          'runMode=${f['runMode']}',
          if (f['targetChat'] != null) 'targetChat=${f['targetChat']}',
          if (f['targetMessage'] != null) 'targetMessage=${f['targetMessage']}',
        ].join(' ');
      }

      return _result(
        c,
        '${rows.length} $object\n${rows.map(describe).join("\n")}',
        facts: ['${rows.length}'],
      );
    }
    final adding = action == 'add';
    final old = adding ? null : resolveRecord(res.records(), target);
    if (action == 'show') {
      final fields = {
        // Keep the roster ahead of a potentially long, clipped system prompt.
        if (object == 'assistant')
          ..._delegationInfo(assistants.getById(old!.id)!),
        for (final e in old!.fields.entries) e.key: _visible(e.key, e.value),
      };
      return _result(
        c,
        '${old.name} [${old.id}]\n${jsonEncode(fields)}',
        id: old.id,
        target: old.name,
      );
    }
    final changes = <String, dynamic>{
      for (final e in c.options.entries)
        if (!{'assistant', 'book', 'provider', 'json'}.contains(e.key) &&
            !(isModels && e.key == 'model'))
          c.spec.options[e.key]!.key ?? e.key: e.value,
      if (action == 'enable' || action == 'disable')
        'enabled': action == 'enable',
      if (adding && isModels) 'name': target,
    };
    if (object == 'task' && (adding || action == 'set')) {
      _resolveTaskTarget(changes, old?.fields);
    }
    if (object == 'voice' &&
        (adding || action == 'set') &&
        (old?.fields['type'] ?? changes['type']) == 'volcengine') {
      _prepareVolcengineVoice(changes, old);
    }
    if (changes.containsKey('name') &&
        (changes['name'] is! String ||
            (changes['name'] as String).trim().isEmpty)) {
      throw const ControlError('Supply a nonempty --name.');
    }
    if (adding &&
        !_hasValue(changes['name']) &&
        !['search', 'voice', 'voice input'].contains(object)) {
      throw const ControlError('A name is required.');
    }
    final name =
        (changes['name'] as String?)?.trim() ??
        old?.name ??
        changes['type']?.toString() ??
        object;
    if (changes.containsKey('name')) changes['name'] = name;
    if (action != 'remove' && changes.isEmpty) {
      throw const ControlError('Supply at least one editable option.');
    }
    final limitIncrease = object == 'settings' && old?.id == 'subagent'
        ? _limitIncrease(old!, changes)
        : null;
    if (old != null) {
      changes.removeWhere((k, v) => _equal.equals(old.fields[k], v));
    }
    if (action != 'remove' && changes.isEmpty) {
      return _result(c, 'Already up to date.', target: name, id: old?.id);
    }
    final credential =
        old != null &&
        changes.keys.any((k) => _secret(k) && _hasValue(old.fields[k]));
    final address =
        old != null &&
        changes.keys.any(
          (k) => {
            'baseUrl',
            'base-url',
            'url',
            'transport',
            'providerType',
            'type',
          }.contains(k),
        );
    final stdio =
        object == 'mcp' &&
        (changes['transport'] ?? old?.fields['transport']) == 'stdio' &&
        action != 'remove' &&
        (adding ||
            (changes['enabled'] ?? old?.fields['enabled']) == true ||
            changes.keys.any({'command', 'args', 'env'}.contains));
    final removing = action == 'remove';
    final disablesReferences =
        changes['enabled'] == false &&
        {'worldbook', 'provider', 'provider models'}.contains(object);
    final references = (removing || disablesReferences) && old != null
        ? res.consequences?.call(old)
        : null;
    final readSelections = res.conversationReferences;
    final selections =
        old != null &&
            (removing || disablesReferences) &&
            readSelections != null
        ? await readSelections(old)
        : const <String>{};
    final cascades =
        disablesReferences &&
        (references?.isNotEmpty == true || selections.isNotEmpty);
    final current =
        old != null &&
        (removing || disablesReferences) &&
        (object == 'provider' && currentProvider == old.id ||
            isModels &&
                currentProvider == res.scope['provider'] &&
                currentModel == old.id);
    final effects = <String>[
      ...?references,
      if (selections.isNotEmpty) 'conversationOverrides:${selections.length}',
      if (current) 'currentConversation',
      if (cascades) 'bulk',
      if (credential) 'credential',
      if (address) 'endpoint',
      if (stdio) 'local-command',
      if (object == 'task') 'schedule',
      if (limitIncrease != null) 'subagentLimit',
      if (removing) 'delete',
    ];
    final risk = effects.isNotEmpty;
    final before = old?.fingerprint;
    final args = {
      'object': object,
      'action': action,
      'target': old?.name ?? name,
      if (old != null) 'id': old.id,
      if (old != null && changes.containsKey('name'))
        'detail': '${old.name} → $name',
      if (limitIncrease != null) 'detail': limitIncrease,
      'effects': effects,
      'command': _summaryCommand(c),
      if (stdio)
        'executable': LogRedactor.redactText(
          (changes['command'] ?? old?.fields['command'] ?? '').toString(),
        ),
      if (stdio)
        'arguments': LogRedactor.redactCommandArguments(
          ((changes['args'] ?? old?.fields['args'] ?? const []) as List)
              .cast<String>(),
        ),
      if (address)
        'destination': _clip(
          LogRedactor.redactUrl(
            (changes['baseUrl'] ?? changes['base-url'] ?? changes['url'] ?? '')
                .toString(),
          ),
        ),
      if (object == 'task')
        'schedule': _clip({
          for (final key in _AssistantCommands._targetKeys)
            if (changes.containsKey(key)) key: changes[key],
          ...?old?.fields,
          ...changes,
        }, 800),
    };
    if (risk) await perm.authorize(needed: true, arguments: args);
    final unsafePreviousEndpoint =
        address &&
        old.fields.entries.any(
          (e) =>
              {'baseUrl', 'base-url', 'url'}.contains(e.key) &&
              _privateEndpoint(e.value),
        );
    final undoable =
        !removing &&
        !cascades &&
        !credential &&
        !unsafePreviousEndpoint &&
        (!adding || res.remove != null);
    final signer = undoable ? await ControlReceipts.signer(settings) : null;
    final id = old?.id ?? (isModels ? target! : _id());
    void check() {
      perm.checkAuthorized();
      if (old != null) {
        final now = res.records().where((r) => r.id == id).firstOrNull;
        if (now == null ||
            now.fingerprint != before ||
            (removing || disablesReferences) &&
                !_equal.equals(res.consequences?.call(now), references)) {
          throw staleControlTarget;
        }
      }
      if ((adding || changes.containsKey('name')) &&
          res.records().any(
            (r) =>
                r.id != old?.id && r.name.toLowerCase() == name.toLowerCase(),
          )) {
        throw const ControlError(
          'That name is already in use. Choose a unique name.',
        );
      }
    }

    return ControlWrites.run(res.serialKey ?? '$object:${res.scope}:$id', () async {
      if (old != null &&
          (removing || disablesReferences) &&
          readSelections != null &&
          !_equal.equals(selections, await readSelections(old))) {
        throw staleControlTarget;
      }
      check();
      if (removing) {
        await res.remove!(id, check);
        return _result(
          c,
          'Removed $object "$name" [$id].',
          id: id,
          target: name,
          facts: [name],
        );
      }
      final saved = await res.save!(id, changes, adding: adding, check: check);
      final bookId = res.scope['book'];
      final facts = <String>[
        if (bookId != null)
          '${books.getById(bookId)?.name ?? bookId} · ${saved.name}'
        else if (!changes.containsKey('name'))
          saved.name,
        for (final e in changes.entries)
          '${e.key}: ${adding ? "" : "${_clip(_visible(e.key, old!.fields[e.key]), 90)} → "}${_clip(_visible(e.key, saved.fields[e.key]), 140)}',
      ];
      final payload = {
        'object': object,
        'scope': res.scope,
        'id': saved.id,
        'added': adding,
        'expected': saved.fingerprint,
        if (adding && res.consequences != null)
          'references': res.consequences!(saved),
        if (!adding)
          'previous': {for (final k in changes.keys) k: old!.fields[k]},
        'conversation': conversationId,
      };
      return _result(
        c,
        '${adding ? "Added" : "Updated"} $object "${saved.name}" [${saved.id}]\n${facts.join("\n")}${object == "provider" && adding ? "\nNext: kelivo provider models fetch ${saved.id}" : ""}${object == "mcp" ? "\nIf sign-in is required, authorize the server in MCP settings." : ""}',
        target: saved.name,
        id: saved.id,
        facts: facts,
        receipt: signer == null
            ? null
            : {
                'payload': payload,
                'signature': ControlReceipts.signature(signer, payload),
              },
        fillKey: object == 'provider' && !_hasValue(saved.fields['apiKey'])
            ? saved.id
            : null,
      );
    });
  }

  static String _summaryCommand(AppCommand c) =>
      'kelivo ${c.spec.path} ${c.target ?? ""} ${c.options.entries.map((e) => "--${e.key} ${_secret(e.key) || e.key == "arg" || e.key == "json" ? "[redacted]" : _clip(e.value, 120)}").join(" ")}'
          .trim();

  Future<void> undo(Fields receipt) async {
    final payload = receipt['payload'];
    if (payload is! Fields ||
        payload['conversation'] != conversationId ||
        receipt['signature'] !=
            ControlReceipts.signature(
              await ControlReceipts.signer(settings),
              payload,
            )) {
      throw const ControlError(
        'This undo belongs to another conversation or device.',
        'undo_unavailable',
      );
    }
    final object = payload['object'] as String;
    await _ready(object);
    if (object == 'entry-batch') {
      await _undoBatch(payload);
      return;
    }
    if (object == 'selection') {
      await _undoSelection(payload);
      return;
    }
    final res = _resourceFor(
      object,
      Fields.from(payload['scope'] as Map),
      restoring: true,
    );
    final id = payload['id'] as String;
    void check() {
      final now = res.records().where((r) => r.id == id).firstOrNull;
      if (now == null || now.fingerprint != payload['expected']) {
        throw staleControlTarget;
      }
      if (payload['added'] == true &&
          !_equal.equals(
            res.consequences?.call(now) ?? const [],
            payload['references'] ?? const [],
          )) {
        throw staleControlTarget;
      }
    }

    await ControlWrites.run(
      res.serialKey ?? '$object:${res.scope}:$id',
      () async {
        final readSelections = res.conversationReferences;
        if (payload['added'] == true && readSelections != null) {
          final current = res.records().where((r) => r.id == id).firstOrNull;
          if (current == null || (await readSelections(current)).isNotEmpty) {
            throw staleControlTarget;
          }
        }
        check();
        if (payload['added'] == true) {
          await res.remove!(id, check);
        } else {
          await res.save!(
            id,
            Fields.from(payload['previous'] as Map),
            adding: false,
            check: check,
          );
        }
      },
    );
  }
}
