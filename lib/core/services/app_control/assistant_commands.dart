part of 'app_control_service.dart';

extension _AssistantCommands on AppControlService {
  Fields _delegationInfo(Assistant a) => {
    'delegationEnabled': a.delegationEnabled,
    'availableAsSubagent': a.availableAsSubagent,
    'subagentDescription': a.subagentDescription,
    if (a.delegationEnabled)
      'subagents': {
        for (final entry in Delegation.roster(a, assistants.assistants).entries)
          entry.key: entry.key == Delegation.general
              ? 'Uses the current model and tools by default.'
              : entry.value.subagentDescription,
      },
  };

  ControlRecord _assistantRecord(Assistant a) => ControlRecord(a.id, a.name, {
    'name': a.name,
    'temperature': a.temperature,
    'topP': a.topP,
    'maxTokens': a.maxTokens,
    'systemPrompt': a.systemPrompt,
    'contextMessageSize': a.contextMessageSize,
    'limitContextMessages': a.limitContextMessages,
    'streamOutput': a.streamOutput,
    'model': a.chatModelProvider == null
        ? ''
        : '${a.chatModelProvider}::${a.chatModelId}',
  }, revision: a.toJson);
  ControlResource _assistants({bool restoring = false}) => ControlResource(
    records: () => assistants.assistants.map(_assistantRecord),
    save: (id, v, {required adding, required check}) async {
      check();
      final old = assistants.getById(id)!;
      final model = v['model'] == null || v['model'] == ''
          ? null
          : _resolveModel(v['model'], restoring: restoring);
      final next = old.copyWith(
        name: v['name'],
        temperature: v['temperature'],
        topP: v['topP'],
        maxTokens: v['maxTokens'],
        clearTemperature:
            v.containsKey('temperature') && v['temperature'] == null,
        clearTopP: v.containsKey('topP') && v['topP'] == null,
        clearMaxTokens: v.containsKey('maxTokens') && v['maxTokens'] == null,
        systemPrompt: v['systemPrompt'],
        contextMessageSize: v['contextMessageSize'],
        limitContextMessages: v['limitContextMessages'],
        streamOutput: v['streamOutput'],
        clearChatModel: v.containsKey('model') && model == null,
        chatModelProvider: model?.$1,
        chatModelId: model?.$2,
      );
      await assistants.updateAssistant(next);
      return _assistantRecord(next);
    },
  );
  (String, String) _resolveModel(String input, {required bool restoring}) {
    final split = input.indexOf('::');
    if (split < 1) {
      throw const ControlError(
        'Supply provider-id::model-id. Use kelivo provider models list --provider <id>.',
      );
    }
    final provider = resolveRecord(
      _providers().records(),
      input.substring(0, split),
    );
    final id = input.substring(split + 2);
    final cfg = settings.getProviderConfig(provider.id);
    if (!cfg.enabled || !cfg.isModelEnabled(id)) {
      throw const ControlError('Choose an enabled provider and model.');
    }
    // The regular model picker also offers embeddings. Allow restoring a
    // previously selected one, but never replace a chat model with it.
    final type = ModelSpecResolver.instance.spec(cfg, id).type;
    if (type != ModelType.chat && !(restoring && type == ModelType.embedding)) {
      throw const ControlError('Choose a chat model for this setting.');
    }
    return (provider.id, id);
  }

  String _assistantId(String? target) =>
      resolveRecord(_assistants().records(), target ?? assistantId).id;
  ControlResource _regex(String? target) {
    final aid = _assistantId(target);
    ControlRecord record(AssistantRegex r) =>
        ControlRecord(r.id, r.name, r.toJson());
    return ControlResource(
      scope: {'assistant': aid},
      serialKey: 'assistant:$aid',
      records: () => (assistants.getById(aid)?.regexRules ?? []).map(record),
      save: (id, v, {required adding, required check}) async {
        check();
        final owner = assistants.getById(aid)!;
        final old = owner.regexRules.firstWhereOrNull((r) => r.id == id);
        final data = {
          'id': id,
          'scopes': ['assistant'],
          ...?old?.toJson(),
          ...v,
        };
        if ((data['pattern'] ?? '').toString().isEmpty) {
          throw const ControlError('Supply --pattern.');
        }
        try {
          RegExp(data['pattern']);
        } on FormatException {
          throw const ControlError('Invalid regex pattern.');
        }
        if (data['visualOnly'] == true && data['replaceOnly'] == true ||
            (data['scopes'] as List).any(
              (s) => !['user', 'assistant'].contains(s),
            )) {
          throw const ControlError(
            'Choose valid scopes and at most one limiting mode.',
          );
        }
        final next = AssistantRegex.fromJson(data);
        await assistants.updateAssistant(
          owner.copyWith(
            regexRules: [
              for (final r in owner.regexRules) r.id == id ? next : r,
              if (adding) next,
            ],
          ),
        );
        return record(next);
      },
      remove: (id, check) async {
        check();
        final owner = assistants.getById(aid)!;
        await assistants.updateAssistant(
          owner.copyWith(
            regexRules: owner.regexRules.where((r) => r.id != id).toList(),
          ),
        );
      },
    );
  }

  ControlResource _phrases(String? target) {
    final phrases = read<QuickPhraseProvider>();
    final aid = target == null ? null : _assistantId(target);
    ControlRecord record(QuickPhrase q) => ControlRecord(q.id, q.title, {
      'name': q.title,
      'content': q.content,
    }, revision: q.toJson);
    return ControlResource(
      scope: {if (aid != null) 'assistant': aid},
      serialKey: 'phrases',
      records: () =>
          (aid == null ? phrases.globalPhrases : phrases.getForAssistant(aid))
              .map(record),
      save: (id, v, {required adding, required check}) async {
        check();
        final old = phrases.phrases.firstWhereOrNull((e) => e.id == id);
        final next = QuickPhrase(
          id: id,
          title: v['name'] ?? old?.title,
          content: v['content'] ?? old?.content ?? '',
          isGlobal: aid == null,
          assistantId: aid,
        );
        if (next.content.trim().isEmpty) {
          throw const ControlError('Supply nonempty --content.');
        }
        if (adding) {
          await phrases.add(next);
        } else {
          await phrases.update(next);
        }
        return record(next);
      },
      remove: (id, check) {
        check();
        return phrases.delete(id);
      },
    );
  }

  ControlResource _injections(String owner) {
    final injections = read<InstructionInjectionProvider>();
    ControlRecord record(InstructionInjection item, {bool? active}) =>
        ControlRecord(item.id, item.title, {
          'name': item.title,
          'content': item.prompt,
          'group': item.group,
          'enabled': active ?? injections.isActive(item.id, assistantId: owner),
        });
    return ControlResource(
      serialKey: 'injections',
      consequences: (r) => [
        for (final id in injections.bindingsUsing(r.id))
          'assistant ${assistants.getById(id)?.name ?? id}',
      ],
      scope: {'assistant': owner},
      records: () => injections.items.map((i) => record(i)),
      save: (id, v, {required adding, required check}) async {
        check();
        final old = injections.items.firstWhereOrNull((e) => e.id == id);
        if (v.containsKey('enabled')) {
          await injections.setActiveIds([
            ...injections.activeIdsFor(owner).where((i) => i != id),
            if (v['enabled'] == true) id,
          ], assistantId: owner);
          return record(old!, active: v['enabled']);
        }
        final next = InstructionInjection(
          id: id,
          title: v['name'] ?? old?.title,
          prompt: v['content'] ?? old?.prompt ?? '',
          group: v['group'] ?? old?.group ?? '',
        );
        if (next.prompt.trim().isEmpty) {
          throw const ControlError('Supply nonempty --content.');
        }
        if (adding) {
          await injections.add(next);
        } else {
          await injections.update(next);
        }
        return record(next);
      },
      remove: (id, check) {
        check();
        return injections.delete(id);
      },
    );
  }

  ControlResource _tags() {
    final tags = read<TagProvider>();
    ControlRecord record(String id, String name) =>
        ControlRecord(id, name, {'name': name});
    return ControlResource(
      records: () => tags.tags.map((t) => record(t.id, t.name)),
      consequences: (r) => [
        for (final e in tags.assignment.entries)
          if (e.value == r.id)
            'assistant ${assistants.getById(e.key)?.name ?? e.key}',
      ],
      save: (id, v, {required adding, required check}) async {
        check();
        final name = v['name'] as String;
        if (adding) {
          return record(await tags.createTag(name), name);
        }
        await tags.renameTag(id, name);
        return record(id, name);
      },
      remove: (id, check) {
        check();
        return tags.deleteTag(id);
      },
    );
  }

  ControlResource _skills() {
    final svc = read<SkillsService>();
    return ControlResource(
      records: () => svc.skills.map(
        (s) => ControlRecord(s.record.id, s.name, {
          'description': s.description,
          'enabled': s.record.enabled,
        }),
      ),
      save: (id, v, {required adding, required check}) async {
        await svc.setEnabled(id, v['enabled'], beforeCommit: check);
        final skill = svc.skills.firstWhere((e) => e.record.id == id);
        return ControlRecord(id, skill.name, {
          'description': skill.description,
          'enabled': v['enabled'],
        });
      },
    );
  }

  static const _targetKeys = {'runMode', 'targetChat', 'targetMessage'};
  static const _taskModes = {
    'new': ScheduledTaskMode.newChat,
    'followup': ScheduledTaskMode.followUp,
    'rerun': ScheduledTaskMode.regenerate,
  };

  // Resolve defaults before approval so the preview and undo receipt include
  // implicit target changes as well as the explicit command options.
  void _resolveTaskTarget(Fields changes, Fields? old) {
    if (old != null && !changes.keys.any(_targetKeys.contains)) {
      return;
    }
    final mode = changes['runMode'] ?? old?['runMode'] ?? 'new';
    final chat = changes['targetChat'] ?? old?['targetChat'] ?? conversationId;
    if (mode == 'new' && changes.containsKey('targetChat')) {
      throw const ControlError('--target-chat requires followup or rerun.');
    }
    if (mode != 'rerun' && changes.containsKey('targetMessage')) {
      throw const ControlError('--target-message requires rerun.');
    }
    final message =
        changes['targetMessage'] ??
        (old != null && chat == old['targetChat']
            ? old['targetMessage']
            : null);
    if (mode == 'rerun' && !AppControlService._hasValue(message)) {
      throw const ControlError('Supply --target-message for rerun.');
    }
    changes['runMode'] = mode;
    changes['targetChat'] = mode == 'new' ? null : chat;
    changes['targetMessage'] = mode == 'rerun' ? message : null;
  }

  Future<void> _checkTaskTarget(ScheduledTask task) async {
    if (task.mode == ScheduledTaskMode.newChat) return;
    final chat = read<ChatService>();
    final target = chat.getConversation(task.conversationId ?? '');
    if (target == null ||
        chat.isTemporaryConversation(target.id) ||
        target.assistantId != task.assistantId) {
      throw const ControlError(
        'Choose a saved --target-chat belonging to this assistant.',
      );
    }
    if (task.mode == ScheduledTaskMode.regenerate) {
      final message = await chat.chatRepositoryOrNull?.getMessage(
        task.messageId ?? '',
      );
      if (message == null ||
          message.conversationId != target.id ||
          message.role != 'user') {
        throw const ControlError(
          'Choose a user --target-message in the target chat.',
        );
      }
    }
  }

  ControlResource _tasks(String? owner) {
    final svc = ScheduledTasksService.instance;
    final aid = _assistantId(owner);
    ControlRecord record(ScheduledTask t) => ControlRecord(
      t.id,
      t.name,
      {
        'name': t.name,
        'runMode': _taskModes.keys.firstWhere((k) => _taskModes[k] == t.mode),
        'targetChat': t.conversationId,
        'targetMessage': t.messageId,
        'prompt': t.prompt,
        'time': t.timeLabel,
        'weekdays': t.weekdays.map((d) => '$d').toList(),
        'date': ScheduledTask.dateKey(t.onceDate),
        'enabled': t.enabled,
        'assistant': t.assistantId,
      },
      revision: () => t.toJson()
        ..remove('revision')
        ..remove('scheduleRevision'),
    );
    return ControlResource(
      scope: {'assistant': aid},
      serialKey: 'tasks:$aid',
      records: () => svc.tasks.where((t) => t.assistantId == aid).map(record),
      save: (id, v, {required adding, required check}) async {
        check();
        final old = svc.tasks.firstWhereOrNull((t) => t.id == id);
        final time = v['time'] ?? old?.timeLabel;
        if (time is! String ||
            !RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(time)) {
          throw const ControlError('Supply local --time HH:mm.');
        }
        final t = time.split(':');
        final days =
            (v['weekdays'] as List?)
                ?.map((e) => int.tryParse(e.toString()) ?? 0)
                .toSet()
                .toList() ??
            old?.weekdays ??
            [1, 2, 3, 4, 5, 6, 7];
        if (days.isEmpty || days.any((d) => d < 1 || d > 7)) {
          throw const ControlError('Weekdays are 1–7.');
        }
        final date = v.containsKey('date')
            ? v['date']
            : ScheduledTask.dateKey(old?.onceDate);
        if (date != null &&
            date != '' &&
            (DateTime.tryParse(date) == null ||
                ScheduledTask.dateKey(DateTime.parse(date)) != date)) {
          throw const ControlError('Use YYYY-MM-DD.');
        }
        final prompt = v['prompt'] ?? old?.prompt ?? '';
        final mode =
            _taskModes[v['runMode']] ?? old?.mode ?? ScheduledTaskMode.newChat;
        if (mode != ScheduledTaskMode.regenerate && prompt.trim().isEmpty) {
          throw const ControlError('Supply --prompt.');
        }
        final next = ScheduledTask.fromJson({
          ...?old?.toStoredJson(),
          'id': id,
          'name': v['name'] ?? old?.name,
          'prompt': prompt,
          'mode': mode.name,
          if (v.containsKey('targetChat')) 'conversationId': v['targetChat'],
          if (v.containsKey('targetMessage')) 'messageId': v['targetMessage'],
          'assistantId': aid,
          'hour': int.parse(t[0]),
          'minute': int.parse(t[1]),
          'weekdays': days,
          'onceDate': date == '' ? null : date,
          'enabled': v['enabled'] ?? old?.enabled ?? true,
        });
        if (adding || v.keys.any(_targetKeys.contains)) {
          await _checkTaskTarget(next);
          check();
        }
        await svc.save(next, enabled: next.enabled);
        return record(next);
      },
      remove: (id, check) {
        check();
        return svc.delete(id);
      },
    );
  }
}
