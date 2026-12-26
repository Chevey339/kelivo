part of 'app_control_service.dart';

extension _ProviderCommands on AppControlService {
  Iterable<ProviderConfig> get _configs sync* {
    final configured = settings.providerConfigs;
    for (final id in {...settings.providersOrder, ...configured.keys}) {
      if (configured.containsKey(id) ||
          SettingsProvider.isBuiltInProvider(id)) {
        yield configured[id] ?? settings.getProviderConfig(id);
      }
    }
  }

  ControlRecord _providerRecord(ProviderConfig v) =>
      ControlRecord(v.id, v.name, {
        'name': v.name,
        'enabled': v.enabled,
        'multiKeyEnabled': v.multiKeyEnabled ?? false,
        'providerType': v.isLlamaCpp ? 'llamacpp' : v.kind.name,
        'baseUrl': v.baseUrl,
        'apiKey': v.apiKey,
      }, revision: v.toJson);
  List<String> _providerUses(String id, {String? model}) {
    final slots = {
      'default': settings.currentModelKey,
      'title': settings.titleModelKey,
      'translation': settings.translateModelKey,
      'ocr': settings.ocrModelKey,
      'summary': settings.summaryModelKey,
      'suggestions': settings.suggestionModelKey,
      'compression': settings.compressModelKey,
      'memory': settings.memoryModelKey,
      for (final slot in CreationModelSlot.values)
        slot.name: settings.creationModelKey(slot),
    };
    return [
      for (final e in slots.entries)
        if (model == null
            ? e.value?.startsWith('$id::') == true
            : e.value == '$id::$model')
          e.key,
      if (settings.subagentModels.any(
        (route) =>
            route.providerKey == id &&
            (model == null || route.modelId == model),
      ))
        'subagentModels',
      for (final a in assistants.assistants)
        if (a.chatModelProvider == id &&
            (model == null || a.chatModelId == model))
          'assistant ${a.name}',
    ];
  }

  Future<Set<String>> _conversationSelections(
    String id, {
    String? model,
  }) async =>
      await assistants.chatService?.conversationIdsUsingModel(
        providerKey: id,
        modelId: model,
      ) ??
      <String>{};

  ControlResource _providers() => ControlResource(
    records: () => _configs.map(_providerRecord),
    consequences: (r) => _providerUses(r.id),
    conversationReferences: (r) => _conversationSelections(r.id),
    save: (id, v, {required adding, required check}) async {
      check();
      final old = adding ? null : settings.getProviderConfig(id);
      if (old?.isOAuth == true &&
          (v.containsKey('apiKey') ||
              v.containsKey('baseUrl') ||
              v.containsKey('providerType'))) {
        throw const ControlError(
          'Manage authenticated provider credentials and endpoints in provider settings.',
        );
      }
      if (adding && v['baseUrl'] == null) {
        throw const ControlError('Supply --base-url.');
      }
      final llama = v['providerType'] == null
          ? old?.isLlamaCpp == true
          : v['providerType'] == 'llamacpp';
      final base = llama
          ? llamaCppBaseUrl(v['baseUrl'] ?? old!.baseUrl)
          : v['baseUrl'];
      if (llama && (base == null || SettingsProvider.isBuiltInProvider(id))) {
        throw const ControlError(
          'Use a custom provider and a llama.cpp server URL without credentials, query or fragment.',
        );
      }
      final next =
          (old ??
                  ProviderConfig(
                    id: id,
                    enabled: true,
                    name: v['name'],
                    apiKey: '',
                    baseUrl: v['baseUrl'],
                    providerType: ProviderKind.openai,
                  ))
              .copyWith(
                name: v['name'],
                enabled: v['enabled'],
                multiKeyEnabled: v['multiKeyEnabled'],
                apiKey: v['apiKey'],
                baseUrl: base,
                llamaCpp: llama,
                providerType: llama
                    ? ProviderKind.openai
                    : v['providerType'] == null
                    ? null
                    : ProviderKind.values.byName(v['providerType']),
              );
      await settings.setProviderConfig(id, next);
      if (old?.enabled == true && !next.enabled) {
        await settings.clearSelectionsForProvider(id);
        await assistants.clearModelSelectionsForProvider(id);
      }
      return _providerRecord(next);
    },
    remove: (id, check) async {
      if (SettingsProvider.isBuiltInProvider(id)) {
        throw const ControlError('Built-in providers can be disabled.');
      }
      check();
      await settings.removeProviderConfig(id);
      await assistants.clearModelSelectionsForProvider(id);
    },
  );
  ControlResource _providerKeys(String? parent) {
    final provider = resolveRecord(_providers().records(), parent).id;
    ProviderConfig config() => settings.getProviderConfig(provider);
    ControlRecord record(ApiKeyConfig k) =>
        ControlRecord(k.id, k.name ?? k.id, {
          'name': k.name ?? k.id,
          'api-key': k.key,
          'priority': k.priority,
          'enabled': k.isEnabled,
        });
    return ControlResource(
      scope: {'provider': provider},
      serialKey: 'provider-keys:$provider',
      records: () => (config().apiKeys ?? const <ApiKeyConfig>[]).map(record),
      save: (id, v, {required adding, required check}) async {
        check();
        final cfg = config();
        if (cfg.isOAuth) {
          throw const ControlError(
            'Authenticated providers manage their own credentials.',
          );
        }
        final list = cfg.apiKeys ?? const <ApiKeyConfig>[];
        final old = list.firstWhereOrNull((k) => k.id == id);
        final key = (v['api-key'] ?? old?.key ?? '').toString().trim();
        if (key.isEmpty || list.any((k) => k.id != id && k.key == key)) {
          throw const ControlError('Supply a nonempty, unique --api-key.');
        }
        final next = (old ?? ApiKeyConfig.create(key)).copyWith(
          id: id,
          key: key,
          name: v['name'],
          isEnabled: v['enabled'],
          priority: v['priority'],
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        await settings.setProviderConfig(
          provider,
          cfg.copyWith(
            apiKeys: [
              for (final k in list) k.id == id ? next : k,
              if (adding) next,
            ],
          ),
        );
        return record(next);
      },
      remove: (id, check) async {
        check();
        final cfg = config();
        await settings.setProviderConfig(
          provider,
          cfg.copyWith(apiKeys: cfg.apiKeys?.where((k) => k.id != id).toList()),
        );
      },
    );
  }

  ControlRecord _modelRecord(ProviderConfig provider, String id) =>
      ControlRecord(
        id,
        id,
        {'name': id, 'enabled': provider.isModelEnabled(id)},
        revision: () => [
          id,
          provider.isModelEnabled(id),
          provider.modelOverrides[id],
        ],
      );
  ControlResource _models(String? target) {
    final id = resolveRecord(_providers().records(), target).id;
    ProviderConfig config() => settings.getProviderConfig(id);
    return ControlResource(
      scope: {'provider': id},
      serialKey: 'provider-models:$id',
      records: () {
        final v = config();
        return v.models.map((m) => _modelRecord(v, m));
      },
      consequences: (r) => _providerUses(id, model: r.id),
      conversationReferences: (r) => _conversationSelections(id, model: r.id),
      save: (model, v, {required adding, required check}) async {
        check();
        final old = config();
        if (adding) {
          if (old.isLlamaCpp) {
            throw const ControlError(
              'llama.cpp discovers models automatically.',
            );
          }
          if (old.isOAuth) {
            throw const ControlError(
              'The authenticated provider manages its model catalog.',
            );
          }
          final next = old.copyWith(models: [...old.models, model]);
          await settings.setProviderConfig(id, next);
          return _modelRecord(next, model);
        }
        final enabled = v['enabled'] as bool;
        await settings.setModelEnabled(id, model, enabled);
        if (!enabled) {
          await assistants.clearModelSelectionsForProvider(id, modelId: model);
        }
        return _modelRecord(
          old.copyWith(
            disabledModels: {
              ...old.disabledModels.where((m) => m != model),
              if (!enabled) model,
            },
          ),
          model,
        );
      },
      remove: (model, check) async {
        check();
        if (config().isLlamaCpp) {
          throw const ControlError('Disable llama.cpp catalog models instead.');
        }
        if (config().isOAuth) {
          throw const ControlError(
            'Disable authenticated catalog models instead.',
          );
        }
        await settings.deleteModels(id, {model});
        await assistants.clearModelSelectionsForProvider(id, modelId: model);
      },
    );
  }

  Future<ClientToolResult> _fetchModels(
    AppCommand c,
    ToolCallPermission perm,
  ) async {
    final r = resolveRecord(_providers().records(), c.target);
    final cfg = settings.getProviderConfig(r.id);
    final token = CancelToken();
    final stopped = Completer<List<ModelSpec>>();
    final remove = ToolCallCancellation.current?.onCancel(() {
      token.cancel();
      if (!stopped.isCompleted) {
        stopped.completeError(
          const ControlError('Model discovery was cancelled.', 'cancelled'),
        );
      }
    });
    stopped.future.ignore();
    late final List<ModelSpec> models;
    try {
      models =
          await Future.any([
            fetchModels(cfg, cancelToken: token),
            stopped.future,
          ]).timeout(
            const Duration(seconds: 30),
            onTimeout: () {
              token.cancel();
              throw TimeoutException('Model discovery timed out.');
            },
          );
    } finally {
      remove?.call();
    }
    perm.check();
    return _result(
      c,
      '${models.length} available models for ${r.name} [${r.id}]\n${models.map((m) => m.id).join("\n")}',
      id: r.id,
      target: r.name,
      facts: ['${models.length}'],
    );
  }

  ControlRecord _serverRecord(McpServerConfig s) =>
      ControlRecord(s.id, s.name, {
        'name': s.name,
        'enabled': s.enabled,
        'transport': s.transport.name,
        if (s.transport == McpTransportType.stdio) ...{
          'command': s.command,
          'args': s.args,
          'env': s.env,
        } else ...{
          'url': s.url,
          'headers': s.headers,
        },
      }, revision: () => s.toJson(includeRuntime: false));
  ControlResource _servers() => ControlResource(
    records: () => mcp.servers.map(_serverRecord),
    consequences: (r) => [
      for (final a in assistants.assistants)
        if (a.mcpServerIds.contains(r.id)) 'assistant ${a.name}',
    ],
    save: (id, v, {required adding, required check}) async {
      final old = mcp.getById(id);
      if (old?.transport == McpTransportType.inmemory) {
        throw const ControlError(
          'Built-in MCP servers are managed by the app.',
        );
      }
      final transport = v['transport'] == null
          ? (old?.transport ?? McpTransportType.http)
          : McpTransportType.values.byName(v['transport']);
      final stdio = transport == McpTransportType.stdio;
      if (stdio && !mcp.supportsStdio) {
        throw const ControlError(
          'Local MCP processes are unavailable on this device.',
        );
      }
      if (stdio && ['url', 'headers'].any(v.containsKey) ||
          !stdio && ['command', 'args', 'env'].any(v.containsKey)) {
        throw const ControlError('Options must match the MCP transport.');
      }
      if (v.containsKey('transport') &&
          old != null &&
          transport != old.transport) {
        throw const ControlError(
          'Add a new server to use a different transport.',
        );
      }
      final command = v['command'] as String? ?? old?.command;
      final url = v['url'] as String? ?? old?.url ?? '';
      if (stdio ? (command ?? '').trim().isEmpty : url.isEmpty) {
        throw ControlError(stdio ? 'Supply --command.' : 'Supply --url.');
      }
      Map<String, String>? dict(String key) {
        if (!v.containsKey(key)) return null;
        final m = v[key] ?? {};
        if (m is! Map ||
            m.entries.any((e) => e.key is! String || e.value is! String)) {
          throw ControlError('--$key expects a JSON object of strings.');
        }
        return Map<String, String>.from(m);
      }

      final next =
          (old ??
                  McpServerConfig(
                    id: id,
                    enabled: true,
                    name: v['name'],
                    transport: transport,
                  ))
              .copyWith(
                name: v['name'],
                enabled: v['enabled'],
                url: url,
                command: command,
                args: (v['args'] as List?)?.cast<String>(),
                headers: dict('headers'),
                env: dict('env'),
              );
      if (adding) {
        final saved = await mcp.addServer(
          enabled: next.enabled,
          name: next.name,
          transport: transport,
          url: url,
          command: command,
          args: next.args,
          headers: next.headers,
          env: next.env,
          beforeCommit: check,
        );
        return _serverRecord(next.copyWith(id: saved));
      }
      await mcp.updateServerMetadata(
        next,
        beforeCommit: check,
        waitForDisconnect: false,
      );
      return _serverRecord(next);
    },
    remove: (id, check) async {
      if (mcp.getById(id)?.transport == McpTransportType.inmemory) {
        throw const ControlError('Built-in MCP servers cannot be removed.');
      }
      await mcp.removeServers(
        {id},
        beforeCommit: check,
        waitForDisconnect: false,
      );
    },
  );
}
