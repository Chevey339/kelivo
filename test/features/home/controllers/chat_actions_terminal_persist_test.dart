import 'dart:async';

import 'package:Kelivo/core/database/generation_run.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/models/image_context.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/api/response_incomplete_exception.dart';
import 'package:Kelivo/core/models/mobile_background_settings.dart';
import 'package:Kelivo/core/services/mobile_background.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/app_exit_flush.dart';
import 'package:Kelivo/features/home/controllers/chat_controller.dart';
import 'package:Kelivo/features/home/controllers/chat_actions.dart';
import 'package:Kelivo/features/home/controllers/generation_controller.dart';
import 'package:Kelivo/features/home/controllers/home_view_model.dart';
import 'package:Kelivo/features/home/controllers/stream_controller.dart';
import 'package:Kelivo/features/home/services/message_builder_service.dart';
import 'package:Kelivo/features/home/services/ask_user_interaction_service.dart';
import 'package:Kelivo/features/home/services/message_generation_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/business_test_harness.dart';

class _BalanceRecordingSettings extends SettingsProvider {
  _BalanceRecordingSettings() : super(createBusinessTestPreferences());

  final balanceReplies = <String>[];

  @override
  void refreshBalanceAfterReply(String providerKey) =>
      balanceReplies.add(providerKey);
}

class _ThrowingFinalizeChatService extends ChatService {
  _ThrowingFinalizeChatService({this.failCompletion = true});
  final bool failCompletion;
  final terminalStates = <GenerationRunState>[];
  ChatMessage? lastMessage;
  String? lastErrorCode;

  @override
  Future<GenerationRun?> finalizeGenerationRunSilent({
    required ChatMessage message,
    required List<Map<String, dynamic>> toolEvents,
    required String? generationRunId,
    required GenerationRunState? expectedState,
    required int? expectedStateRevision,
    required GenerationRunState terminalState,
    int? checkpointSeq,
    String? errorCode,
  }) async {
    terminalStates.add(terminalState);
    lastMessage = message;
    lastErrorCode = errorCode;
    if (failCompletion && terminalState == GenerationRunState.completed) {
      throw StateError('persist failed');
    }
    return null;
  }
}

({ChatActions actions, HomeViewModel viewModel}) _actionsFor(
  BuildContext context,
  ChatService service,
  SettingsProvider settings,
  MobileBackgroundCoordinator background,
) {
  final chatController = ChatController(chatService: service);
  final streamController = StreamController(
    onStateChanged: () {},
    getSettingsProvider: () => settings,
    getCurrentConversationId: () => 'conversation-1',
  );
  final messageBuilder = MessageBuilderService(
    chatService: service,
    contextProvider: context,
  );
  final generationController = GenerationController(
    chatService: service,
    chatController: chatController,
    streamController: streamController,
    messageBuilderService: messageBuilder,
    contextProvider: context,
    onStateChanged: () {},
    getTitleForLocale: (_) => 'title',
  );
  final messageGeneration = MessageGenerationService(
    chatService: service,
    messageBuilderService: messageBuilder,
    generationController: generationController,
    streamController: streamController,
    contextProvider: context,
  );
  final viewModel = HomeViewModel(
    chatService: service,
    messageBuilderService: messageBuilder,
    messageGenerationService: messageGeneration,
    generationController: generationController,
    streamController: streamController,
    chatController: chatController,
    contextProvider: context,
    getTitleForLocale: (_) => 'title',
  );
  final actions = ChatActions(
    chatService: service,
    chatController: chatController,
    streamController: streamController,
    generationController: generationController,
    messageGenerationService: messageGeneration,
    contextProvider: context,
    viewModel: viewModel,
    backgroundCoordinator: background,
  );
  return (actions: actions, viewModel: viewModel);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(const {});

  testWidgets('exit persists generations from every conversation', (
    tester,
  ) async {
    final service = _ThrowingFinalizeChatService(failCompletion: false);
    final settings = SettingsProvider(createBusinessTestPreferences());
    final background = MobileBackgroundCoordinator(
      platform: TargetPlatform.linux,
    );
    addTearDown(settings.dispose);
    addTearDown(background.dispose);
    addTearDown(AppExitFlush.debugReset);
    late ChatActions actions;
    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              actions = _actionsFor(
                context,
                service,
                settings,
                background,
              ).actions;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    addTearDown(actions.streamController.dispose);
    for (final id in ['visible', 'background']) {
      actions.debugTrackActiveMessage(
        ChatMessage(
          id: '$id-reply',
          role: 'assistant',
          content: '$id partial response',
          conversationId: id,
          isStreaming: true,
        ),
      );
    }
    var closed = false;
    AppExitFlush.configureShutdown(
      prepare: ChatActions.prepareForExit,
      close: () async {
        expect(service.terminalStates, [
          GenerationRunState.cancelled,
          GenerationRunState.cancelled,
        ]);
        expect(actions.activeStreamingMessageIds, isEmpty);
        closed = true;
      },
    );
    final exit = AppExitFlush.shutdown();
    expect(actions.isSendInFlight('another-conversation'), isTrue);
    await exit;
    expect(closed, isTrue);
  });

  for (final terminal in [
    'complete',
    'error',
    'cancel',
    'cancel before request',
  ]) {
    testWidgets('empty reasoning stops on $terminal without an end event', (
      tester,
    ) async {
      final service = _ThrowingFinalizeChatService(failCompletion: false);
      final settings = _BalanceRecordingSettings();
      final background = MobileBackgroundCoordinator(
        platform: TargetPlatform.linux,
      );
      addTearDown(settings.dispose);
      addTearDown(background.dispose);
      late ChatActions actions;
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) {
                actions = _actionsFor(
                  context,
                  service,
                  settings,
                  background,
                ).actions;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      addTearDown(actions.streamController.dispose);
      final state = StreamingState(
        GenerationContext(
          assistantMessage: ChatMessage(
            id: 'empty-reasoning',
            role: 'assistant',
            conversationId: 'conversation-1',
            isStreaming: true,
          ),
          apiMessages: const [],
          userImagePaths: const [],
          providerKey: 'test',
          modelId: 'test',
          assistant: null,
          settings: settings,
          config: ProviderConfig(
            id: 'test',
            enabled: true,
            name: 'test',
            apiKey: '',
            baseUrl: '',
          ),
          toolDefs: const [],
          supportsReasoning: true,
          enableReasoning: true,
          streamOutput: true,
          generateTitleOnFinish: false,
        ),
      )..requestStartedAt = DateTime.now();
      if (terminal != 'cancel before request') state.recordRequestDispatch();
      actions.streamController.markStreamingStarted(state.messageId);
      // Exercise multiple open items so terminal cleanup cannot leave an older
      // item active just because the last one was closed.
      for (final id in ['first', 'second']) {
        await actions.debugHandleStreamChunk(ReasoningStart(id: id), state);
      }
      await tester.pump(const Duration(milliseconds: 50));
      final segments = actions.streamController.getReasoningSegments(
        state.messageId,
      )!;
      expect(segments, hasLength(2));
      expect(segments.every((segment) => segment.finishedAt == null), isTrue);
      expect(state.firstTokenMs, isNull);
      expect(state.firstResponseMs, isNotNull);
      switch (terminal) {
        case 'complete':
          await actions.debugFinishStreaming(state);
        case 'error':
          await actions.debugHandleStreamError(
            StateError('stream failed'),
            state,
          );
        case 'cancel' || 'cancel before request':
          actions.debugTrackActiveMessage(
            state.ctx.assistantMessage.copyWith(
              parts: state.partsHandler.parts,
            ),
            state: state,
          );
          await actions.cancelStreamingById(
            state.conversationId,
            userRequested: true,
          );
      }
      expect(
        settings.balanceReplies,
        terminal == 'complete' || terminal == 'cancel' ? ['test'] : isEmpty,
      );
      expect(segments.every((segment) => segment.finishedAt != null), isTrue);
      final saved = service.lastMessage!;
      expect(saved.isStreaming, isFalse);
      expect(saved.reasoningText, isEmpty);
      expect(saved.reasoningFinishedAt, isNotNull);
      expect(saved.firstTokenMs, isNull);
      expect(saved.firstResponseMs, state.firstResponseMs);
      expect(
        actions.streamController.streamingContentNotifier.hasNotifier(
          state.messageId,
        ),
        isFalse,
      );
    });
  }

  for (final (terminal, finalUsageReported) in [
    ('finish', true),
    ('error', true),
    ('finish', false),
    ('error', false),
    ('cancel', false),
  ]) {
    testWidgets(
      'terminal persistence keeps usage and timing ($terminal, reported=$finalUsageReported)',
      (tester) async {
        final service = _ThrowingFinalizeChatService(failCompletion: false);
        final settings = SettingsProvider(createBusinessTestPreferences());
        final background = MobileBackgroundCoordinator(
          platform: TargetPlatform.linux,
        );
        addTearDown(settings.dispose);
        addTearDown(background.dispose);
        late ChatActions actions;
        await tester.pumpWidget(
          ChangeNotifierProvider<SettingsProvider>.value(
            value: settings,
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                builder: (context) {
                  actions = _actionsFor(
                    context,
                    service,
                    settings,
                    background,
                  ).actions;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );
        addTearDown(actions.streamController.dispose);
        final state = StreamingState(
          GenerationContext(
            assistantMessage: ChatMessage(
              id: 'assistant-usage',
              role: 'assistant',
              conversationId: 'conversation-1',
              isStreaming: true,
              // A tool answer can resume a message that already incurred usage.
              requestCount: 1,
              finishUsage: const TokenUsage(totalTokens: 60),
              totalTokens: 60,
              promptTokens: 50,
              completionTokens: 10,
            ),
            apiMessages: const [],
            userImagePaths: const [],
            providerKey: 'test',
            modelId: 'test',
            assistant: null,
            settings: settings,
            config: ProviderConfig(
              id: 'test',
              enabled: true,
              name: 'test',
              apiKey: '',
              baseUrl: '',
            ),
            toolDefs: const [],
            supportsReasoning: false,
            enableReasoning: false,
            streamOutput: true,
            generateTitleOnFinish: false,
          ),
        );
        state.recordRequestDispatch();
        state.requestStartedAt = DateTime.now().subtract(
          const Duration(seconds: 30),
        );
        await actions.debugHandleStreamChunk(
          const ReasoningDelta(id: 'reasoning', text: 'thinking'),
          state,
        );
        final firstTokenMs = state.firstTokenMs;
        expect(firstTokenMs, inInclusiveRange(30000, 31000));
        await actions.debugHandleStreamChunk(
          const TextDelta(id: 'text', text: 'done'),
          state,
        );
        expect(state.firstTokenMs, firstTokenMs);
        await tester.pump(const Duration(milliseconds: 500));
        await actions.debugHandleStreamChunk(
          const Usage(
            TokenUsage(
              promptTokens: 100,
              completionTokens: 20,
              cacheWriteTokens: 30,
              reasoningTokens: 5,
            ),
          ),
          state,
        );
        state.recordRequestDispatch();
        if (finalUsageReported || terminal == 'finish') {
          await actions.debugHandleStreamChunk(
            Usage(
              finalUsageReported
                  ? const TokenUsage(promptTokens: 200, completionTokens: 30)
                  : const TokenUsage(),
              startsRequest: true,
            ),
            state,
          );
        }
        switch (terminal) {
          case 'finish':
            await actions.debugFinishStreaming(state);
          case 'error':
            await actions.debugHandleStreamError(
              StateError('request failed'),
              state,
            );
          case 'cancel':
            actions.debugTrackActiveMessage(
              state.ctx.assistantMessage,
              state: state,
            );
            await actions.cancelStreamingById(
              state.conversationId,
              userRequested: true,
            );
        }
        final saved = service.lastMessage!;
        expect(saved.requestCount, 3);
        expect(saved.totalTokens, finalUsageReported ? 410 : 180);
        expect(saved.promptTokens, finalUsageReported ? 350 : 150);
        expect(saved.requestUsages.map((usage) => usage.promptTokens), [
          50,
          100,
          if (finalUsageReported) 200,
        ]);
        expect(saved.completionTokens, finalUsageReported ? 60 : 30);
        expect(saved.reasoningTokens, 5);
        expect(saved.cacheWriteTokens, 30);
        expect(saved.finishUsage?.totalTokens, finalUsageReported ? 230 : null);
        expect(
          saved.finishUsage?.reasoningTokens,
          finalUsageReported ? 0 : null,
        );
        expect(saved.isStreaming, isFalse);
        expect(saved.firstResponseMs, firstTokenMs);
        expect(saved.firstTokenMs, firstTokenMs);
        expect(saved.durationMs, inInclusiveRange(30000, 31000));
        expect(state.durationMs, saved.durationMs);
        expect(state.usage?.totalTokens, finalUsageReported ? 230 : null);
      },
    );
  }

  testWidgets('a failed reply withdraws the approvals it was waiting for', (
    tester,
  ) async {
    final service = _ThrowingFinalizeChatService(failCompletion: false);
    final settings = SettingsProvider(createBusinessTestPreferences());
    final background = MobileBackgroundCoordinator(
      platform: TargetPlatform.linux,
    );
    final approvals = ToolApprovalService();
    final questions = AskUserInteractionService();
    addTearDown(background.dispose);
    addTearDown(settings.dispose);
    late ChatActions actions;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ChatService>.value(value: service),
          ChangeNotifierProvider<ToolApprovalService>.value(value: approvals),
          ChangeNotifierProvider<AskUserInteractionService>.value(
            value: questions,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              actions = _actionsFor(
                context,
                service,
                settings,
                background,
              ).actions;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    final state = StreamingState(
      GenerationContext(
        assistantMessage: ChatMessage(
          id: 'assistant-1',
          role: 'assistant',
          content: '',
          conversationId: 'conversation-1',
          isStreaming: true,
        ),
        apiMessages: const [],
        userImagePaths: const [],
        providerKey: 'test',
        modelId: 'test',
        assistant: null,
        settings: settings,
        config: ProviderConfig(
          id: 'test',
          enabled: true,
          name: 'Test',
          apiKey: '',
          baseUrl: '',
        ),
        toolDefs: const [],
        supportsReasoning: false,
        enableReasoning: false,
        streamOutput: true,
      ),
    );
    // A write of this reply is waiting for the user, and so is one of a
    // reply in another conversation.
    Future<ToolApprovalResult> ask(String conversationId) =>
        approvals.requestApproval(
          toolCallId: 'write-1',
          toolName: 'write_file',
          arguments: const {'path': 'notes.txt'},
          conversationId: conversationId,
        );
    final mine = ask('conversation-1');
    final other = ask('conversation-2');
    var otherAnswered = false;
    unawaited(other.then((_) => otherAnswered = true));

    await actions.debugHandleStreamError(StateError('server failed'), state);

    // Nothing would carry the write's result back, so Allow must be gone.
    expect(
      approvals.isPending('write-1', conversationId: 'conversation-1'),
      isFalse,
    );
    final result = await mine;
    expect(result.approved, isFalse);
    expect(result.denyReason, 'cancelled');
    expect(
      approvals.isPending('write-1', conversationId: 'conversation-2'),
      isTrue,
    );
    expect(otherAnswered, isFalse);
    approvals.deny('write-1', conversationId: 'conversation-2');
  });

  for (final exhausted in [true, false]) {
    testWidgets(
      'OAuth 失效或额度耗尽保留部分回复并持久化恢复入口，不触发普通错误提示 (exhausted=$exhausted)',
      (tester) async {
        final service = _ThrowingFinalizeChatService(failCompletion: false);
        final settings = SettingsProvider(createBusinessTestPreferences());
        final background = MobileBackgroundCoordinator(
          platform: TargetPlatform.linux,
        );
        addTearDown(background.dispose);
        addTearDown(settings.dispose);
        final errors = <String>[];
        late ChatActions actions;
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<ChatService>.value(value: service),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                builder: (context) {
                  actions = _actionsFor(
                    context,
                    service,
                    settings,
                    background,
                  ).actions;
                  actions.onStreamError = errors.add;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );
        final state = StreamingState(
          GenerationContext(
            assistantMessage: ChatMessage(
              id: 'assistant-1',
              role: 'assistant',
              content: '',
              providerId: 'account',
              conversationId: 'conversation-1',
              isStreaming: true,
            ),
            apiMessages: const [],
            userImagePaths: const [],
            providerKey: 'account',
            modelId: 'test',
            assistant: null,
            settings: settings,
            config: ProviderConfig(
              id: 'account',
              enabled: true,
              name: 'ChatGPT',
              apiKey: '',
              baseUrl: '',
            ),
            toolDefs: const [],
            supportsReasoning: false,
            enableReasoning: false,
            streamOutput: true,
          ),
        );
        state.fullContentRaw = 'Partial reply';
        await actions.debugHandleStreamError(
          ProviderOAuthException(
            exhausted
                ? ProviderOAuthFailure.quotaExceeded
                : ProviderOAuthFailure.loginRequired,
            providerId: 'account',
          ),
          state,
        );
        expect(state.terminalPersisted, true);
        expect(
          service.lastErrorCode,
          exhausted ? 'provider_quota_exhausted' : 'oauth_login_required',
        );
        expect(service.terminalStates, [GenerationRunState.failed]);
        expect(service.lastMessage!.content, 'Partial reply');
        if (exhausted) {
          expect(
            service.lastMessage!.parts
                .whereType<ProviderQuotaErrorPart>()
                .single
                .providerName,
            'ChatGPT',
          );
        } else {
          expect(
            service.lastMessage!.parts
                .whereType<ProviderAuthErrorPart>()
                .single
                .providerId,
            'account',
          );
        }
        expect(service.lastMessage!.isStreaming, false);
        expect(errors, isEmpty);
      },
    );
  }
  testWidgets('输出截断保留正文、推理、最终用量及持久恢复入口', (tester) async {
    final service = _ThrowingFinalizeChatService(failCompletion: false);
    final settings = SettingsProvider(createBusinessTestPreferences());
    final background = MobileBackgroundCoordinator(
      platform: TargetPlatform.linux,
    );
    addTearDown(background.dispose);
    addTearDown(settings.dispose);
    final errors = <String>[];
    late ChatActions actions;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ChatService>.value(value: service),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              actions = _actionsFor(
                context,
                service,
                settings,
                background,
              ).actions;
              actions.onStreamError = errors.add;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    final images = RequestImageContext(
      settings: const ImageContextSettings(),
      images: [],
    );
    await images.project({
      'input': [
        {
          'role': 'user',
          'content': [
            {'type': 'input_image', 'image_url': 'data:image/png;base64,YWJj'},
          ],
        },
      ],
    });
    final state = StreamingState(
      GenerationContext(
        assistantMessage: ChatMessage(
          id: 'assistant-1',
          role: 'assistant',
          content: '',
          providerId: 'account',
          conversationId: 'conversation-1',
          isStreaming: true,
        ),
        apiMessages: const [],
        imageContext: images,
        userImagePaths: const [],
        providerKey: 'account',
        modelId: 'test',
        assistant: null,
        settings: settings,
        config: ProviderConfig(
          id: 'account',
          enabled: true,
          name: 'ChatGPT',
          apiKey: '',
          baseUrl: '',
        ),
        toolDefs: const [],
        supportsReasoning: false,
        enableReasoning: false,
        streamOutput: true,
      ),
    );
    await actions.debugHandleStreamChunk(
      const ReasoningDelta(id: 'reasoning', text: 'Thinking'),
      state,
    );
    await actions.debugHandleStreamChunk(
      const TextDelta(id: 'text', text: 'Partial reply'),
      state,
    );
    await actions.debugHandleStreamChunk(
      const Usage(TokenUsage(promptTokens: 100, completionTokens: 10)),
      state,
    );
    await actions.debugHandleStreamChunk(
      const Usage(
        TokenUsage(
          promptTokens: 1042909,
          completionTokens: 596,
          reasoningTokens: 590,
        ),
        startsRequest: true,
      ),
      state,
    );
    await actions.debugHandleStreamError(
      ResponseIncompleteException(
        reason: 'max_output_tokens',
        inputTokens: 1042909,
      ),
      state,
    );
    expect(state.terminalPersisted, true);
    expect(service.lastErrorCode, 'response_output_limit');
    expect(service.terminalStates, [GenerationRunState.failed]);
    expect(service.lastMessage!.content, 'Partial reply');
    final saved = service.lastMessage!;
    final notice = saved.parts.whereType<ResponseTruncationPart>().single;
    expect(notice.inputTokens, 1042909);
    expect(notice.hadImages, true);
    expect(saved.parts.whereType<ReasoningPart>().single.text, 'Thinking');
    expect(saved.promptTokens, 1043009);
    expect(saved.finishUsage!.promptTokens, 1042909);
    expect(saved.finishUsage!.reasoningTokens, 590);
    expect(MessagePart.fromRow(notice.kind, notice.encodePayload()), notice);
    expect(service.lastMessage!.isStreaming, false);
    expect(errors, isEmpty);
  });

  testWidgets('终态写库失败仍走 failed 收尾并通知 onStreamError', (tester) async {
    final service = _ThrowingFinalizeChatService();
    final settings = SettingsProvider(createBusinessTestPreferences());
    final streamErrors = <String>[];
    var assistantFinishedCount = 0;
    late ChatActions actions;
    const channel = MethodChannel('test.chat_actions.background');
    final notifications = <String?>[];
    final notifying = Completer<void>();
    final releaseNotification = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => call.method == 'sync' ? <String, dynamic>{} : null,
        );
    final background = MobileBackgroundCoordinator(
      platform: TargetPlatform.iOS,
      channel: channel,
      notificationSender: ({required conversationId, title, body}) async {
        expect(service.terminalStates.last, GenerationRunState.failed);
        notifications.add(body);
        notifying.complete();
        await releaseNotification.future;
      },
    );
    addTearDown(background.dispose);
    await background.configure(
      const MobileBackgroundSettings(notificationsEnabled: true),
      await AppLocalizations.delegate.load(const Locale('en')),
    );
    await background.start(
      id: 'assistant-1',
      conversationId: 'conversation-1',
      title: 'Test',
      cancel: () async {},
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ChatService>.value(value: service),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              final graph = _actionsFor(context, service, settings, background);
              actions = graph.actions;
              actions.onStreamError = streamErrors.add;
              actions.onAssistantMessageFinished = (_) {
                assistantFinishedCount++;
              };
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final state = StreamingState(
      GenerationContext(
        assistantMessage: ChatMessage(
          id: 'assistant-1',
          role: 'assistant',
          content: 'partial',
          conversationId: 'conversation-1',
          isStreaming: true,
        ),
        apiMessages: const [],
        userImagePaths: const [],
        providerKey: 'test',
        modelId: 'test-model',
        assistant: null,
        settings: settings,
        config: ProviderConfig(
          id: 'test',
          enabled: true,
          name: 'Test',
          apiKey: '',
          baseUrl: '',
        ),
        toolDefs: const [],
        supportsReasoning: true,
        enableReasoning: true,
        streamOutput: true,
      ),
    );
    state.fullContentRaw = 'partial';
    actions.debugTrackActiveMessage(state.ctx.assistantMessage, state: state);

    await expectLater(
      actions.debugFinishStreaming(state),
      throwsA(isA<StateError>()),
    );
    expect(state.finishHandled, isTrue);
    expect(state.terminalPersisted, isFalse);
    expect(service.terminalStates, [GenerationRunState.completed]);
    expect(background.activeTaskIds, {'assistant-1'});
    expect(notifications, isEmpty);

    final finishing = actions.debugHandleStreamError(
      StateError('persist failed'),
      state,
    );
    await notifying.future;
    try {
      expect(
        actions.activeStreamingMessageId(state.conversationId),
        state.messageId,
      );
      expect(streamErrors, isEmpty);
    } finally {
      releaseNotification.complete();
      await finishing;
    }
    expect(actions.activeStreamingMessageId(state.conversationId), isNull);

    expect(state.terminalPersisted, isTrue);
    expect(service.terminalStates, [
      GenerationRunState.completed,
      GenerationRunState.failed,
    ]);
    expect(streamErrors, ['Bad state: persist failed']);
    expect(assistantFinishedCount, 0);
    expect(background.activeTaskIds, isEmpty);
    expect(notifications, ['Generation failed. Open the chat for details.']);
  });

  testWidgets(
    'generation waits for narration handoff through the ViewModel callback',
    (tester) async {
      final service = _ThrowingFinalizeChatService(failCompletion: false);
      final settings = SettingsProvider(createBusinessTestPreferences());
      const channel = MethodChannel('test.chat_actions.handoff');
      final owners = <String>{};
      final terminalOwners = <Set<String>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        final args = call.arguments;
        if (call.method == 'audioOwner') {
          final map = args as Map;
          if (map['active'] == true) {
            owners.add(map['owner'] as String);
          } else {
            owners.remove(map['owner']);
          }
        } else if (call.method == 'sync' && (args as Map)['terminal'] != null) {
          terminalOwners.add(Set.of(owners));
        }
        return call.method == 'sync' ? <String, dynamic>{} : null;
      });
      final background = MobileBackgroundCoordinator(
        platform: TargetPlatform.iOS,
        channel: channel,
      );
      addTearDown(background.dispose);
      addTearDown(settings.dispose);
      await background.configure(
        const MobileBackgroundSettings(
          iosEnabled: true,
          backgroundSpeechEnabled: true,
        ),
        await AppLocalizations.delegate.load(const Locale('en')),
      );
      await background.start(
        id: 'assistant-1',
        conversationId: 'conversation-1',
        title: 'Test',
        cancel: () async {},
      );
      final preparing = Completer<void>();
      final ready = Completer<void>();
      late ChatActions actions;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider<ChatService>.value(value: service),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) {
                final graph = _actionsFor(
                  context,
                  service,
                  settings,
                  background,
                );
                actions = graph.actions;
                actions.onAssistantMessageFinished =
                    graph.viewModel.debugChatActions.onAssistantMessageFinished;
                graph.viewModel.onAssistantMessageFinished = (_) async {
                  expect(service.terminalStates, [
                    GenerationRunState.completed,
                  ]);
                  preparing.complete();
                  await ready.future;
                  await background.setAudioOwner('speechBuffering', true);
                };
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      final state = StreamingState(
        GenerationContext(
          assistantMessage: ChatMessage(
            id: 'assistant-1',
            role: 'assistant',
            content: 'reply',
            conversationId: 'conversation-1',
            isStreaming: true,
          ),
          apiMessages: const [],
          userImagePaths: const [],
          providerKey: 'test',
          modelId: 'test-model',
          assistant: null,
          settings: settings,
          config: ProviderConfig(
            id: 'test',
            enabled: true,
            name: 'Test',
            apiKey: '',
            baseUrl: '',
          ),
          toolDefs: const [],
          supportsReasoning: true,
          enableReasoning: true,
          streamOutput: true,
        ),
      )..fullContentRaw = 'reply';
      final finished = actions.debugFinishStreaming(state);
      await preparing.future;
      await tester.pump(const Duration(milliseconds: 40));
      await background.flush();
      expect(background.activeTaskIds, {'assistant-1'});
      expect(terminalOwners, isEmpty);
      ready.complete();
      await finished;
      await background.flush();
      expect(background.activeTaskIds, isEmpty);
      expect(terminalOwners, [
        {'speechBuffering'},
      ]);
      await background.setAudioOwner('speechBuffering', false);
    },
  );
}
