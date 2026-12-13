part of 'chat_actions.dart';

extension SubagentChatActions on ChatActions {
  Assistant _assistantForDelegatedRequest(
    Assistant target,
    SubagentModel route, {
    String? parentId,
    bool isolate = false,
    bool selectedModel = false,
  }) {
    if (target.customHeaders.isEmpty && target.customBody.isEmpty) {
      return target;
    }

    final settings = contextProvider.read<SettingsProvider>();
    final current = messageGenerationService.getModelConfig(
      settings,
      target,
      conversation: parentId == null
          ? null
          : chatService.getConversation(parentId),
    );
    // A conversation pin can hide a change to the assistant's own provider.
    final provider = target.chatModelProvider ?? settings.currentModelProvider;
    if (isolate ||
        route.providerKey != current.providerKey ||
        (provider != null && route.providerKey != provider)) {
      // Assistant overrides may carry credentials under arbitrary field names.
      // A different provider must use its own request configuration.
      return target.copyWith(customHeaders: const [], customBody: const []);
    }
    if (!selectedModel && route.modelId == current.modelId) return target;
    return target.copyWith(
      customBody: [
        for (final row in target.customBody)
          if (row['key']?.trim() != 'model') row,
      ],
    );
  }

  Future<ChatMessage> _sendSubtask(SubagentJob job, ChatInputData input) async {
    final child = chatService.getConversation(job.child.id);
    final target = contextProvider.read<AssistantProvider>().getById(
      job.child.assistantId ?? '',
    );
    if (child?.subagent == null || target == null) {
      throw StateError('Subagent unavailable');
    }
    if (job.stopped) throw StateError('Subtask stopped');
    final id = child!.id;
    final provider = child.chatModelProvider;
    final model = child.chatModelId;
    if (provider == null || model == null) throw StateError('no_model');
    final route = (providerKey: provider, modelId: model);
    final data = child.subagent!;
    final brief = data['brief'];
    if (brief is String &&
        !input.text.startsWith(brief) &&
        await chatService.resolveMessageCount(id) == 0) {
      input = joinSubagentInputs(ChatInputData(text: brief), input);
    }
    final idle = Completer<void>();
    _subtaskWaiters[id] = idle;
    try {
      final result = await sendMessage(
        input: input,
        conversation: child,
        scheduled: data['unattended'] == true,
        scheduledNotify: false,
        assistantOverride: _assistantForDelegatedRequest(
          target,
          route,
          parentId: data['agent'] == Delegation.general
              ? data['parent'] as String?
              : null,
          isolate: data['isolateAssistantRequest'] == true,
          selectedModel: data['selectedModel'] != null,
        ),
        modelOverride: route,
        onGenerationStarted: (messageId) {
          job.messageId = messageId;
          // Stop/steer may arrive while the initial pair is being committed.
          if (job.stopped || job.steering != null) {
            job.cancelling ??= cancelStreamingById(
              id,
            ).whenComplete(() => job.cancelling = null);
          }
        },
      );
      if (!result.success) {
        throw StateError(result.errorMessage ?? 'generation_failed');
      }
      await idle.future;
      final messageId = result.assistantMessage!.id;
      final message = chatService.isTemporaryConversation(id)
          ? chatService
                .getMessages(id)
                .where((m) => m.id == messageId)
                .firstOrNull
          : await chatService.chatRepositoryOrNull?.getMessage(messageId);
      if (message == null || message.isStreaming) {
        throw StateError('Subtask ended without a saved result');
      }
      return message;
    } finally {
      if (identical(_subtaskWaiters[id], idle)) _subtaskWaiters.remove(id);
      job.messageId = null;
    }
  }

  Future<bool> _deliverSubagentReport(
    String id,
    String messageId,
    String call,
    String report,
  ) async {
    bool busy() =>
        isSendInFlight(id) ||
        chatController.isConversationLoading(id) ||
        activeStreamingMessageId(id) != null ||
        chatService.contextCompression.blocksSending(id);
    if (busy()) return false;
    final origin = chatService.isTemporaryConversation(id)
        ? chatService
              .getMessages(id)
              .where((m) => m.id == messageId)
              .firstOrNull
        : await chatService.chatRepositoryOrNull?.getMessage(messageId);
    final parent = chatService.getConversation(id);
    if (parent == null ||
        origin == null ||
        (parent.versionSelections[origin.groupId ?? origin.id] ??
                origin.version) !=
            origin.version ||
        !subagents.shouldDeliver(id, messageId, call)) {
      return true;
    }
    final children = chatService.subtasksFor(
      id,
      messageId: messageId,
      callId: call,
    );
    if (children.isEmpty ||
        children.first.subagent?['parentAssistant'] != parent.assistantId) {
      return true;
    }
    if (!contextProvider.mounted) return true;
    final source = children.first.subagent!;
    final caller = contextProvider.read<AssistantProvider>().getById(
      source['caller'] as String? ?? '',
    );
    if (caller == null) return true;
    if (busy()) return false;
    final route = (
      providerKey: source['parentProvider'] as String,
      modelId: source['parentModel'] as String,
    );
    final result = await sendMessage(
      input: ChatInputData(
        text: report,
        subagentReport: source['batch'] as String,
      ),
      conversation: parent,
      onGenerationStarted: (_) {
        if (!subagents.shouldDeliver(id, messageId, call)) {
          unawaited(cancelStreamingById(id));
        }
      },
      assistantOverride: _assistantForDelegatedRequest(
        caller,
        route,
        parentId: parent.id,
      ),
      modelOverride: route,
    );
    return result.success || result.errorMessage != 'in_flight';
  }
}
