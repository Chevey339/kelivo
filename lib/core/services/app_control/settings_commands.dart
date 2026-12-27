part of 'app_control_service.dart';

extension _SettingsCommands on AppControlService {
  String? _limitIncrease(ControlRecord limits, Fields changes) {
    if (changes.length != 1 ||
        !limits.fields.containsKey(changes.keys.single)) {
      throw const ControlError(
        'Set --concurrency or --max-requests, one at a time.',
      );
    }
    final change = changes.entries.single;
    final previous = limits.fields[change.key] as int;
    return (change.value as int) > previous
        ? '${change.key}: $previous → ${change.value}'
        : null;
  }

  ControlResource _settings({required bool restoring}) {
    final s = settings;
    Map<String, Fields> values() => {
      'rendering': {
        'math': s.enableMathRendering,
        'dollar': s.enableDollarLatex,
        'user-markdown': s.enableUserMarkdown,
        'assistant-markdown': s.enableAssistantMarkdown,
        'reasoning-markdown': s.enableReasoningMarkdown,
      },
      'logging': {
        'requests': s.requestLogEnabled,
        'app': s.flutterLogEnabled,
        'context': s.contextLogEnabled,
      },
      'subagent': {
        'concurrency': s.subagentConcurrency,
        'max-requests': s.subagentMaxRequests,
      },
      'default-model': {
        'model': s.currentModelKey,
        'title-model': s.titleModelKey,
        'title-enabled': s.isTitleGenerationEnabled,
        'translation-model': s.translateModelKey,
        'ocr-model': s.ocrModelKey,
        'ocr-enabled': s.ocrEnabled,
        'summary-model': s.summaryModelKey,
        'suggestion-model': s.suggestionModelKey,
        'suggestion-enabled': s.isSuggestionGenerationEnabled,
        'memory-model': s.memoryModelKey,
        'compression-model': s.compressModelKey,
      },
      'display': {
        'quota-remaining': s.quotaRemaining,
        'user-avatar': s.showUserAvatar,
        'assistant-avatar': s.showModelIcon,
        'user-time': s.showUserTimestamp,
        'assistant-time': s.showModelTimestamp,

        'assistant-bubble': s.configuredAssistantBodyBubble,
        'fit-content': s.configuredAssistantBubbleFitContent,
        'split-paragraphs': s.configuredAssistantBubbleSplitParagraphs,
      },
    };
    return ControlResource(
      records: () =>
          values().entries.map((e) => ControlRecord(e.key, e.key, e.value)),
      save: (id, v, {required adding, required check}) async {
        check();
        final old = values()[id]!;
        // Only signed undo receipts can supply the switches paired with a
        // model. An unset model by itself also means "use the chat model".
        final enabledKey = switch (id) {
          'default-model' when v.containsKey('title-model') => 'title-enabled',
          'default-model' when v.containsKey('suggestion-model') =>
            'suggestion-enabled',
          'default-model' when v.containsKey('ocr-model') => 'ocr-enabled',
          _ => null,
        };
        final restoreEnabled = restoring && enabledKey != null
            ? v.remove(enabledKey) as bool?
            : null;
        if (v.length != 1 || !old.containsKey(v.keys.single)) {
          final editable = old.keys.where(settingFields.containsKey);
          throw ControlError('Change one of: ${editable.join(", ")}.');
        }
        final e = v.entries.single;
        switch (e.key) {
          case 'concurrency':
            await s.setSubagentConcurrency(e.value);
          case 'max-requests':
            await s.setSubagentMaxRequests(e.value);
          case 'quota-remaining':
            await s.setQuotaRemaining(e.value);
          case 'user-avatar':
            await s.setShowUserAvatar(e.value);
          case 'assistant-avatar':
            await s.setShowModelIcon(e.value);
          case 'user-time':
            await s.setShowUserTimestamp(e.value);
          case 'assistant-time':
            await s.setShowModelTimestamp(e.value);
          case 'math':
            await s.setEnableMathRendering(e.value);
          case 'dollar':
            await s.setEnableDollarLatex(e.value);
          case 'user-markdown':
            await s.setEnableUserMarkdown(e.value);
          case 'assistant-markdown':
            await s.setEnableAssistantMarkdown(e.value);
          case 'reasoning-markdown':
            await s.setEnableReasoningMarkdown(e.value);
          case 'requests':
            await s.setRequestLogEnabled(e.value);
          case 'context':
            await s.setContextLogEnabled(e.value);
          case 'app':
            await s.setFlutterLogEnabled(e.value);
          case 'assistant-bubble':
            await s.setShowAssistantBodyBubble(e.value);
          case 'fit-content':
            await s.setAssistantBubbleFitContent(e.value);
          case 'split-paragraphs':
            await s.setAssistantBubbleSplitParagraphs(e.value);
          case 'model' ||
              'title-model' ||
              'translation-model' ||
              'ocr-model' ||
              'summary-model' ||
              'suggestion-model' ||
              'memory-model' ||
              'compression-model':
            final (set, reset) = switch (e.key) {
              'title-model' => (s.setTitleModel, s.resetTitleModel),
              'translation-model' => (
                s.setTranslateModel,
                s.resetTranslateModel,
              ),
              'ocr-model' => (s.setOcrModel, s.resetOcrModel),
              'summary-model' => (s.setSummaryModel, s.resetSummaryModel),
              'suggestion-model' => (
                s.setSuggestionModel,
                s.resetSuggestionModel,
              ),
              'memory-model' => (s.setMemoryModel, s.resetMemoryModel),
              'compression-model' => (s.setCompressModel, s.resetCompressModel),
              _ => (s.setCurrentModel, s.resetCurrentModel),
            };
            if (restoreEnabled == false && e.key == 'title-model') {
              await s.disableTitleGeneration();
            } else if (restoreEnabled == false && e.key == 'suggestion-model') {
              await s.disableSuggestionGeneration();
            } else if (e.value == null || e.value == '') {
              await reset();
              v[e.key] = null;
            } else {
              final m = _resolveModel(e.value, restoring: restoring);
              await set(m.$1, m.$2);
              v[e.key] = '${m.$1}::${m.$2}';
            }
            if (e.key == 'ocr-model' && restoreEnabled != null) {
              await s.setOcrEnabled(restoreEnabled);
            }
            // Include side effects in both the displayed change and its undo.
            if (!restoring && enabledKey != null) {
              final enabled = values()[id]![enabledKey];
              if (enabled != old[enabledKey]) v[enabledKey] = enabled;
            }
        }
        return ControlRecord(id, id, {...old, ...v});
      },
    );
  }

  ControlResource _styles() {
    final s = settings;
    ControlRecord record(ChatBubbleStyleTarget target) =>
        ControlRecord(target.name, target.name, {
          'style': s.chatMessageBackgroundStyle.name,
          ...s.chatBubbleStyleOverridesFor(target).toJson(),
          if (target == ChatBubbleStyleTarget.thinkingToolCard)
            'customize': s.customizeThinkingToolCards,
        });
    return ControlResource(
      serialKey: 'message-style',
      records: () => ChatBubbleStyleTarget.values.map(record),
      save: (id, v, {required adding, required check}) async {
        check();
        final target = ChatBubbleStyleTarget.values.byName(id);
        if (v.containsKey('style')) {
          if (v.length > 1) {
            throw const ControlError(
              'Set the shared bubble surface first, then edit target colors and geometry.',
            );
          }
          await s.setChatMessageBackgroundStyle(
            ChatMessageBackgroundStyle.values.byName(v['style']),
          );
        } else if (v.containsKey('customize')) {
          if (target != ChatBubbleStyleTarget.thinkingToolCard ||
              v.length != 1) {
            throw const ControlError(
              '--customize applies to thinkingToolCard alone.',
            );
          }
          await s.setCustomizeThinkingToolCards(v['customize']);
        } else {
          if (target == ChatBubbleStyleTarget.thinkingToolCard &&
              (!s.canCustomizeThinkingToolCards ||
                  !s.customizeThinkingToolCards)) {
            throw const ControlError(
              'Choose a solid or frosted surface, then set thinkingToolCard --customize true.',
            );
          }
          final next = ChatBubbleStyleOverrides.fromJson({
            ...s.chatBubbleStyleOverridesFor(target).toJson(),
            ...v,
          });
          await s.setChatBubbleStyleOverridesFor(target, next);
        }
        return record(target);
      },
    );
  }

  // Include version-dependent changes in endpoint approval and undo.
  void _prepareVolcengineVoice(Fields changes, ControlRecord? old) {
    final previous = VolcengineTtsModel.byId(old?.fields['model']);
    final model = changes.containsKey('model')
        ? VolcengineTtsModel.byId(changes['model'])
        : previous ?? VolcengineTtsModel.v3;
    if (model == null) {
      throw const ControlError(
        'Choose doubao-seed-tts-3.0 or doubao-seed-tts-2.0.',
      );
    }
    if (previous != model) {
      if (previous == null ||
          previous.usesDefaultBaseUrl(old!.fields['base-url'])) {
        changes.putIfAbsent('base-url', () => model.baseUrl);
      }
      changes.putIfAbsent('voice', () => model.defaultVoiceId);
    }
    if (changes.containsKey('voice') && !model.acceptsVoice(changes['voice'])) {
      throw const ControlError(
        'Supply a valid --voice for the selected model.',
      );
    }
  }

  ControlResource _networkService(String object) {
    final search = object == 'search', asr = object == 'voice input';
    Iterable<Fields> all() => search
        ? settings.searchServices.map((s) => s.toJson())
        : asr
        ? settings.asrServices.map((s) => s.toJson())
        : settings.ttsServices.map((s) => s.toJson());
    Map<String, String> keys(Fields data) => {
      'type': search ? 'type' : 'kind',
      if (!search) 'name': 'name',
      if (data.containsKey('apiKey')) 'api-key': 'apiKey',
      if (data.containsKey('baseUrl'))
        'base-url': 'baseUrl'
      else if (data.containsKey('url'))
        'base-url': 'url'
      else if (data.containsKey('endpoint'))
        'base-url': 'endpoint',
      if (data.containsKey('voice'))
        'voice': 'voice'
      else if (data.containsKey('voiceId'))
        'voice': 'voiceId',
      if (data.containsKey('model')) 'model': 'model',
      if (data.containsKey('enabled')) 'enabled': 'enabled',
    };
    ControlRecord record(Fields data) => ControlRecord(
      data['id'],
      data['name'] ?? data['type'] ?? data['kind'],
      {for (final e in keys(data).entries) e.key: data[e.value]},
      revision: () => data,
    );
    Future<void> persist(List<Fields> rows) => search
        ? settings.setSearchServices(
            rows.map(SearchServiceOptions.fromJson).toList(),
          )
        : asr
        ? settings.setAsrServices(rows.map(AsrServiceOptions.fromJson).toList())
        : settings.setTtsServices(
            rows.map(TtsServiceOptions.fromJson).toList(),
          );
    return ControlResource(
      serialKey: object,
      records: () => all().map(record),
      consequences: (r) => [
        _selected(object, null) == r.id ? 'selected' : '',
      ].where((e) => e.isNotEmpty).toList(),
      save: (id, v, {required adding, required check}) async {
        check();
        final rows = all().toList();
        final index = rows.indexWhere((m) => m['id'] == id);
        Fields base;
        if (adding) {
          final type = v['type'] as String?;
          if (type == null) {
            throw const ControlError('Supply --type. See object help.');
          }
          base = search
              ? defaultSearchService(type, id).toJson()
              : asr
              ? AsrServiceOptions.fromJson({
                  'id': id,
                  'kind': type,
                  'name': v['name'],
                }).toJson()
              : TtsServiceOptions.fromJson({
                  'id': id,
                  'kind': type,
                  'name': v['name'],
                  'enabled': true,
                }).toJson();
          if ((base['type'] ?? base['kind']) != type ||
              search && type == 'kelivo') {
            throw const ControlError(
              'Unknown or built-in-only service type. Check object help.',
            );
          }
        } else {
          base = rows[index];
          if (v.containsKey('type')) {
            throw const ControlError('Add a new service to change its type.');
          }
        }
        final map = keys(base);
        for (final e in v.entries) {
          if (map[e.key] == null) {
            throw ControlError(
              'This service supports: ${map.keys.join(", ")}.',
            );
          }
        }
        final next = {...base, for (final e in v.entries) map[e.key]!: e.value};
        final normalized = search
            ? SearchServiceOptions.fromJson(next).toJson()
            : asr
            ? AsrServiceOptions.fromJson(next).toJson()
            : TtsServiceOptions.fromJson(next).toJson();
        if (adding) {
          rows.add(normalized);
        } else {
          rows[index] = normalized;
        }
        await persist(rows);
        return record(normalized);
      },
      remove: (id, check) async {
        check();
        final rows = all().toList();
        if (search && rows.length == 1) {
          throw const ControlError(
            'Keep at least one configured search service.',
          );
        }
        await persist(rows.where((e) => e['id'] != id).toList());
      },
    );
  }

  String? _selected(String kind, String? owner) => switch (kind) {
    'tag' => read<TagProvider>().tagOfAssistant(owner!),
    'voice' => settings.selectedTtsServiceId,
    'voice input' => settings.selectedAsrServiceId,
    'search' =>
      settings.searchServices
          .elementAtOrNull(settings.searchServiceSelected)
          ?.id,
    _ => null,
  };
  Future<void> _setSelected(String kind, String? owner, String? id) async {
    if (kind == 'tag') {
      final tags = read<TagProvider>();
      if (id != null && !tags.tags.any((t) => t.id == id) ||
          assistants.getById(owner!) == null) {
        throw staleControlTarget;
      }
      await tags.assignAssistantToTag(owner, id);
    } else if (kind == 'voice') {
      if (id != null &&
          !settings.ttsServices.any((s) => s.id == id && s.enabled)) {
        throw staleControlTarget;
      }
      await settings.setSelectedTtsServiceId(id);
    } else if (kind == 'voice input') {
      if (id != null && !settings.asrServices.any((s) => s.id == id)) {
        throw staleControlTarget;
      }
      await settings.setSelectedAsrServiceId(id);
    } else {
      final i = settings.searchServices.indexWhere((s) => s.id == id);
      if (i < 0) throw staleControlTarget;
      await settings.setSearchServiceSelected(i);
    }
  }

  Future<ClientToolResult> _selection(
    AppCommand c,
    ToolCallPermission permission,
  ) async {
    final kind = c.spec.object;
    final owner = kind == 'tag' ? _assistantId(c.options['assistant']) : null;
    final selected = resolveRecord(_resourceFor(kind, {}).records(), c.target);
    final signer = await ControlReceipts.signer(settings);
    return ControlWrites.run('select:$kind:$owner', () async {
      permission.checkAuthorized();
      final previous = _selected(kind, owner);
      if (previous == selected.id) {
        return _result(c, 'Already selected.', target: selected.name);
      }
      await _setSelected(kind, owner, selected.id);
      final payload = {
        'object': 'selection',
        'kind': kind,
        'owner': owner,
        'previous': previous,
        'expected': selected.id,
        'conversation': conversationId,
      };
      return _result(
        c,
        'Selected ${selected.name} [${selected.id}].',
        target: selected.name,
        facts: ['${previous ?? "—"} → ${selected.name}'],
        receipt: {
          'payload': payload,
          'signature': ControlReceipts.signature(signer, payload),
        },
      );
    });
  }

  Future<void> _undoSelection(Fields payload) async {
    final kind = payload['kind'], owner = payload['owner'];
    await _ready(kind);
    await ControlWrites.run('select:$kind:$owner', () async {
      if (_selected(kind, owner) != payload['expected']) {
        throw staleControlTarget;
      }
      await _setSelected(kind, owner, payload['previous']);
    });
  }

  Future<String> _manual(String path) async {
    await settings.loaded;
    final flags = switch (path) {
      'provider-routing' =>
        'Configured providers: ${settings.providerConfigs.length}',
      'subagent' => 'Calling assistant ID: $assistantId.',
      'regex' =>
        'Current assistant regex rules: ${assistants.getById(assistantId)?.regexRules.length ?? 0}',
      'message-style' =>
        'Bubble surface: ${settings.chatMessageBackgroundStyle.name}, separate tool card overrides: ${settings.customizeThinkingToolCards}',
      'rendering math' =>
        'Math rendering: ${settings.enableMathRendering}, inline dollar math: ${settings.enableDollarLatex}',
      'rendering code' =>
        'Registered block renderers: ${kelivoMarkdownExtensions.codeBlockBuilders.keys.join(", ")}',
      _ =>
        'Markdown: user ${settings.enableUserMarkdown}, assistant ${settings.enableAssistantMarkdown}, reasoning ${settings.enableReasoningMarkdown}',
    };
    final body = await rootBundle.loadString(
      'assets/app_control/manual/${path.replaceAll(" ", "-")}.md',
    );
    return 'Now: $flags\n\n$body';
  }
}
