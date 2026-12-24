part of 'app_control_service.dart';

String _taskMode(ScheduledTaskMode mode) => switch (mode) {
  ScheduledTaskMode.newChat => 'new',
  ScheduledTaskMode.followUp => 'followup',
  ScheduledTaskMode.regenerate => 'rerun',
};

ControlRecord _taskRecord(ScheduledTask t) => ControlRecord(
  t.id,
  t.name,
  {
    'name': t.name,
    'mode': _taskMode(t.mode),
    'conversationId': t.conversationId,
    'messageId': t.messageId,
    'time': t.timeLabel,
    'weekdays': t.weekdays.map((d) => '$d').toList(),
    'date': ScheduledTask.dateKey(t.onceDate),
    'enabled': t.enabled,
    'assistant': t.assistantId,
    'model': t.modelProvider == null ? '' : '${t.modelProvider}::${t.modelId}',
    'allowPreparation': t.allowPreparation,
    'unavailablePolicy': t.unavailablePolicy.name,
    'notify': t.notify,
    'showPreview': t.showPreview,
    'prompt': t.prompt,
  },
  revision: () => t.toJson()
    ..remove('revision')
    ..remove('scheduleRevision'),
);

extension _TaskCommands on AppControlService {
  String _taskList(List<ControlRecord> tasks, String owner) => [
    if (owner == assistantId) 'Calling conversationId=$conversationId',
    for (final task in tasks)
      [
        '${task.name} [${task.id}]',
        for (final key in ['mode', 'conversationId', 'messageId'])
          if (task.fields[key] != null) '$key=${task.fields[key]}',
      ].join(' '),
  ].join('\n');

  // Include implicit edits in the approval, result and undo receipt together.
  void _prepareTaskChanges(Fields changes, ControlRecord? old) {
    final previous = old?.fields;
    final mode = changes['mode'] ?? previous?['mode'] ?? 'new';
    if (old == null) changes['mode'] = mode;
    if (mode == 'new') {
      if (changes.containsKey('conversationId')) {
        throw const ControlError('Use --target-chat with followup or rerun.');
      }
      if (previous?['conversationId'] != null) changes['conversationId'] = null;
    } else {
      final String? chat =
          changes['conversationId'] ?? previous?['conversationId'];
      if (chat == null || chat.isEmpty) {
        changes['conversationId'] = conversationId;
      }
    }
    if (mode == 'rerun') {
      if (changes['allowPreparation'] == true) {
        throw const ControlError('Rerun cannot prepare an answer in advance.');
      }
      if (previous?['allowPreparation'] == true) {
        changes['allowPreparation'] = false;
      }
      if ((changes['prompt'] as String? ?? '').trim().isNotEmpty) {
        throw const ControlError(
          'Rerun uses --target-message instead of --prompt.',
        );
      }
      if (previous?['mode'] != 'rerun' && previous?['prompt'] != null) {
        changes['prompt'] = '';
      }
    } else {
      if (changes.containsKey('messageId')) {
        throw const ControlError('Use --target-message only with rerun.');
      }
      if (previous?['messageId'] != null) changes['messageId'] = null;
      final String prompt = changes['prompt'] ?? previous?['prompt'] ?? '';
      if (prompt.trim().isEmpty) throw const ControlError('Supply --prompt.');
    }
    if (changes['model'] case final String model when model.isNotEmpty) {
      final (provider, id) = _resolveModel(model, restoring: false);
      changes['model'] = '$provider::$id';
    }
  }

  // Resolve the same schedule for approval and again just before saving (or
  // undoing). A missing target must never prevent disabling or deleting a task.
  Future<Fields> _taskSchedule(
    String owner,
    ControlRecord? old,
    Fields changes,
  ) async {
    final fields = {...?old?.fields, ...changes, 'assistant': owner};
    // Keep targets ahead of long prompts in the clipped approval preview.
    final prompt = fields.remove('prompt');
    fields['prompt'] = prompt ?? '';
    final checkTarget =
        fields['enabled'] != false ||
        changes.keys.any(
          const {'mode', 'conversationId', 'messageId'}.contains,
        );
    if (changes.isEmpty || !checkTarget || fields['mode'] == 'new') {
      return fields;
    }
    final chat = read<ChatService>();
    final String id = fields['conversationId'];
    void checkChat() {
      final target = chat.getListedConversation(id);
      if (target == null ||
          target.assistantId != owner ||
          chat.isTemporaryConversation(id)) {
        throw const ControlError(
          'Choose a saved --target-chat belonging to the task assistant.',
        );
      }
    }

    checkChat();
    if (fields['mode'] != 'rerun') return fields;
    final String? message = fields['messageId'];
    if (message == null || message.trim().isEmpty) {
      throw const ControlError('Supply --target-message for rerun.');
    }
    if (!await chat.isScheduledRerunTarget(id, message)) {
      throw const ControlError(
        'Choose a selected user --target-message in the target chat at or after its fixed context start.',
      );
    }
    checkChat();
    return fields;
  }

  ControlResource _tasks(String? owner, {required bool restoring}) {
    final svc = ScheduledTasksService.instance;
    final aid = _assistantId(owner);
    return ControlResource(
      scope: {'assistant': aid},
      serialKey: 'tasks:$aid',
      records: () =>
          svc.tasks.where((t) => t.assistantId == aid).map(_taskRecord),
      save: (id, v, {required adding, required check}) async {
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
        final fields = await _taskSchedule(
          aid,
          old == null ? null : _taskRecord(old),
          v,
        );
        check();
        if (assistants.getById(aid) == null) throw staleControlTarget;
        final modelKey = fields['enabled'] == false
            ? v['model']
            : fields['model'];
        final model = modelKey == null || modelKey == ''
            ? null
            : _resolveModel(modelKey, restoring: restoring);
        if (model != null && '${model.$1}::${model.$2}' != modelKey) {
          throw staleControlTarget;
        }
        final next = ScheduledTask.fromJson({
          ...?old?.toJson(),
          ...v,
          'id': id,
          'name': fields['name'],
          'prompt': fields['prompt'],
          'assistantId': aid,
          'mode': ScheduledTaskMode.values
              .firstWhere((m) => _taskMode(m) == fields['mode'])
              .name,
          if (v.containsKey('model')) ...{
            'modelProvider': model?.$1,
            'modelId': model?.$2,
          },
          'hour': int.parse(t[0]),
          'minute': int.parse(t[1]),
          'weekdays': days,
          'onceDate': date == '' ? null : date,
          'enabled': fields['enabled'] ?? true,
        });
        await svc.save(next, enabled: next.enabled);
        return _taskRecord(next);
      },
      remove: (id, check) {
        check();
        return svc.delete(id);
      },
    );
  }
}
