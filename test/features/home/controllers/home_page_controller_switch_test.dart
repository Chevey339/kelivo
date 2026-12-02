import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../support/business_test_harness.dart';
import 'package:Kelivo/core/database/composer_draft_store.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/composer_draft.dart';
import 'package:Kelivo/core/models/chat_input_data.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/notification_service.dart';
import 'package:Kelivo/features/home/controllers/home_page_controller.dart';
import 'package:Kelivo/features/home/controllers/scroll_controller.dart';
import 'package:Kelivo/features/home/controllers/stream_controller.dart'
    show ReasoningData, ReasoningSegmentData;
import 'package:Kelivo/features/home/widgets/chat_input_bar.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/source_rect_scroll.dart';

class _PageRequest {
  _PageRequest({required this.conversationId, required this.completer});

  final String conversationId;
  final Completer<LoadedTimelinePage?> completer;
}

class _ControlledChatService extends ChatService {
  _ControlledChatService(this._messagesByConversation);

  final Map<String, List<ChatMessage>> _messagesByConversation;
  final Map<String, Conversation> _draftConversations =
      <String, Conversation>{};
  final List<_PageRequest> pageRequests = <_PageRequest>[];
  final List<String?> setCurrentCalls = <String?>[];
  String? _trackedCurrentConversationId;
  final temporary = <String>{};
  @override
  bool isTemporaryConversation(String? id) =>
      temporary.contains(id) || super.isTemporaryConversation(id);
  int messageBodyReads = 0;
  int checkpointWrites = 0;
  Future<void>? checkpointHold;
  ComposerDraftStore? controlledDrafts;

  @override
  ComposerDraftStore? get composerDrafts => controlledDrafts;

  List<ChatMessage> messagesOf(String id) =>
      _messagesByConversation[id] ?? const <ChatMessage>[];

  @override
  Future<List<ChatMessage>> loadMessagesByIds(List<String> ids) async {
    messageBodyReads++;
    return _messagesByConversation.values
        .expand((messages) => messages)
        .where((message) => ids.contains(message.id))
        .toList();
  }

  @override
  String? get currentConversationId => _trackedCurrentConversationId;

  @override
  Future<LoadedTimelinePage?> loadTimelinePage(
    String conversationId, {
    String? beforeRevisionId,
    String? afterRevisionId,
    String? aroundRevisionId,
    bool fromStart = false,
    int limit = 40,
  }) {
    final completer = Completer<LoadedTimelinePage?>();
    pageRequests.add(
      _PageRequest(conversationId: conversationId, completer: completer),
    );
    return completer.future;
  }

  void completePage(
    _PageRequest request,
    List<ChatMessage> messages, {
    required int startIndex,
    int? totalSlotCount,
  }) {
    final timestamp = DateTime(2026, 7, 11);
    request.completer.complete(
      LoadedTimelinePage(
        conversationId: request.conversationId,
        stateRevision: 0,
        contextStartRevisionId: null,
        slots: [
          for (final (offset, message) in messages.indexed)
            LoadedTimelineSlot(
              identity: ActiveTimelineSlot(
                slotId: message.groupId ?? message.id,
                revisionId: message.id,
                parentRevisionId: null,
                role: message.role,
                createdAt: timestamp,
                updatedAt: timestamp,
                finalizedAt: timestamp,
                versionCount: 1,
                logicalIndex: startIndex + offset,
              ),
              message: message,
            ),
        ],
        hasMoreBefore: startIndex > 0,
        hasMoreAfter: false,
        totalSlotCount: totalSlotCount ?? startIndex + messages.length,
      ),
    );
  }

  @override
  Conversation? getConversation(String id) {
    final draft = _draftConversations[id];
    if (draft != null) return draft;
    final messages = _messagesByConversation[id];
    if (messages == null) return null;
    return Conversation(
      id: id,
      title: 'Conversation $id',
      messageIds: messages.map((message) => message.id).toList(),
    );
  }

  @override
  Future<Conversation> createDraftConversation({
    String? title,
    String? assistantId,
    bool temporary = false,
    bool reuseNewEntry = false,
  }) async {
    final conversation = Conversation(
      title: title ?? 'Draft',
      assistantId: assistantId,
    );
    _draftConversations[conversation.id] = conversation;
    _messagesByConversation[conversation.id] = <ChatMessage>[];
    return conversation;
  }

  @override
  int getMessageCount(String conversationId) =>
      _messagesByConversation[conversationId]?.length ?? 0;

  @override
  Map<String, int> getVersionSelections(String conversationId) =>
      const <String, int>{};

  @override
  void setCurrentConversation(String? id) {
    setCurrentCalls.add(id);
    _trackedCurrentConversationId = id;
  }

  @override
  Future<void> updateStreamingCheckpointSilent(
    ChatMessage message,
    List<Map<String, dynamic>> toolEvents, {
    String? generationRunId,
    int? checkpointSeq,
  }) async {
    checkpointWrites++;
    await checkpointHold;
  }

  @override
  List<ChatMessage> getMessagesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) => const <ChatMessage>[];

  @override
  Future<List<ChatMessage>> loadMessagesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) async => const <ChatMessage>[];

  @override
  Map<String, int> getFirstMessageIndicesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) => const <String, int>{};

  @override
  Future<Map<String, int>> loadFirstMessageIndicesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) async => const <String, int>{};
}

class _StartupControlledChatService extends _ControlledChatService {
  _StartupControlledChatService(super.messagesByConversation);

  @override
  Future<void> init() async {}

  @override
  List<Conversation> getAllConversations() => [
    for (final id in _messagesByConversation.keys) getConversation(id)!,
  ];
}

class _StartupSettingsProvider extends SettingsProvider {
  _StartupSettingsProvider() : super(createBusinessTestPreferences());

  @override
  bool get newChatOnLaunch => false;
}

class _StartupAssistantProvider extends AssistantProvider {
  _StartupAssistantProvider()
    : super(preferences: createBusinessTestPreferences());

  @override
  Future<void> get loaded => Future<void>.value();

  @override
  Assistant? resolveConversationAssistant(String? assistantId) => null;
}

class _DelayedComposerDrafts extends ChangeNotifier
    implements ComposerDraftStore {
  final firstLoad = Completer<ComposerDraft>();
  final entries = {
    'conv-a': ComposerDraft(
      conversationId: 'conv-a',
      compose: const ComposerDraftInput(text: 'Existing A draft'),
    ),
    'conv-b': ComposerDraft(
      conversationId: 'conv-b',
      compose: const ComposerDraftInput(text: 'Existing B draft'),
    ),
  };

  @override
  bool get suspended => false;
  @override
  int get resetRevision => 0;
  @override
  int get externalRevision => 0;
  @override
  String? get externalOwner => null;
  @override
  Future<void> flush() async {}
  @override
  Future<ComposerDraft> load(String id, {String? assistantId}) =>
      id == 'conv-a' && !firstLoad.isCompleted
      ? firstLoad.future
      : Future.value(entries[id]!);
  @override
  ComposerDraft? peek(String id) => entries[id];
  @override
  int inputEpoch(String id, {required String? editMessageId}) => 0;
  @override
  void setInput(String id, ComposerDraftInput input) {
    entries[id]!.compose = input;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ChatMessage _message(String conversationId, int index) {
  return ChatMessage(
    id: '$conversationId-message-$index',
    role: index.isEven ? 'user' : 'assistant',
    content: '$conversationId message $index',
    conversationId: conversationId,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Runs [body] with the platform overridden to Android so the mobile
  /// (animated) switching pipeline is exercised. The override must be reset
  /// before the test body ends, so it cannot live in setUp/tearDown.
  Future<void> runAsMobile(
    Future<void> Function() body, {
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  /// Runs [body] with the platform overridden to macOS so the desktop
  /// (prepare/commit, no fade) switching pipeline is exercised.
  Future<void> runAsDesktop(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<HomePageController> pumpHarness(
    WidgetTester tester,
    _ControlledChatService service, {
    Widget Function(HomePageController)? timeline,
    SettingsProvider? settingsProvider,
    AssistantProvider? assistantProvider,
    bool? isAndroidOverride,
  }) async {
    HomePageController? controller;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          if (settingsProvider != null)
            ChangeNotifierProvider<SettingsProvider>.value(
              value: settingsProvider,
            )
          else
            ChangeNotifierProvider(
              create: (_) => SettingsProvider(createBusinessTestPreferences()),
            ),
          ChangeNotifierProvider<ChatService>.value(value: service),
          if (assistantProvider != null)
            ChangeNotifierProvider<AssistantProvider>.value(
              value: assistantProvider,
            )
          else
            ChangeNotifierProvider(
              create: (_) => AssistantProvider(
                preferences: createBusinessTestPreferences(),
              ),
            ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: _ControllerHarness(
            onCreated: (value) => controller = value,
            timeline: timeline,
            isAndroidOverride: isAndroidOverride,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    return controller!;
  }

  /// Pumps frames until every future in [futures] completes (bounded so a
  /// stuck transition fails the test instead of hanging it).
  Future<void> pumpUntilDone(
    WidgetTester tester,
    List<Future<void>> futures,
  ) async {
    var pending = futures.length;
    for (final future in futures) {
      unawaited(future.then((_) => pending--, onError: (_) => pending--));
    }
    for (var i = 0; i < 40 && pending > 0; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await Future.wait(futures);
  }

  /// Drives a switch to [id] to completion: resolves the pending window
  /// fetch and pumps through fade-out, commit, settle, and fade-in.
  Future<void> switchAndSettle(
    WidgetTester tester,
    HomePageController controller,
    _ControlledChatService service,
    String id,
  ) async {
    final before = service.pageRequests.length;
    final future = controller.switchConversationAnimated(id);
    for (var i = 0; i < 40 && service.pageRequests.length <= before; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(
      service.pageRequests.length,
      greaterThan(before),
      reason: 'expected a timeline page fetch for $id',
    );
    service.completePage(
      service.pageRequests.last,
      service.messagesOf(id),
      startIndex: 0,
    );
    await pumpUntilDone(tester, [future]);
  }

  for (final action in ['same conversation', 'return to bottom']) {
    testWidgets('$action preserves a pending initial window', (tester) async {
      await runAsMobile(() async {
        final service = _ControlledChatService({
          'conv-a': [_message('conv-a', 0)],
        });
        final controller = await pumpHarness(tester, service);
        final initial = controller.chatController.setCurrentConversationAndLoad(
          service.getConversation('conv-a')!,
        );
        expect(controller.currentConversation?.id, 'conv-a');
        expect(controller.messages, isEmpty);
        expect(controller.isLoadingWindow, isTrue);
        if (action == 'same conversation') {
          await controller.switchConversationAnimated('conv-a');
        } else {
          await controller.forceScrollToBottom();
        }
        service.completePage(
          service.pageRequests.single,
          service.messagesOf('conv-a'),
          startIndex: 0,
        );
        await initial;
        expect(controller.messages.map((message) => message.id), [
          'conv-a-message-0',
        ]);
      }, platform: TargetPlatform.iOS);
    });
  }

  for (final returnToBottom in [false, true]) {
    testWidgets(
      'deleting the active chat reveals a pending jump (bottom=$returnToBottom)',
      (tester) async {
        await runAsMobile(() async {
          final conversations = {
            'conv-a': [_message('conv-a', 0)],
          };
          final service = _ControlledChatService(conversations);
          final controller = await pumpHarness(tester, service);
          final open = controller.switchConversationAnimated('conv-a');
          service.completePage(
            service.pageRequests.single,
            service.messagesOf('conv-a'),
            startIndex: 0,
            totalSlotCount: 3,
          );
          await pumpUntilDone(tester, [open]);
          final jump = returnToBottom
              ? controller.forceScrollToBottom()
              : controller.scrollToMessageId(
                  'conv-a-message-10',
                  useRikkaTransition: true,
                );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(controller.messageJumpOpacity.value, 0.0);
          final pendingPage = service.pageRequests.last;
          // History-page deletion notifies after removing the service cache row.
          conversations.remove('conv-a');
          service.notifyListeners();
          expect(controller.currentConversation, isNull);
          pendingPage.completer.complete(null);
          await pumpUntilDone(tester, [jump]);
          await controller.debugViewModel.createNewConversation();
          expect(controller.currentConversation, isNotNull);
          expect(controller.messageJumpOpacity.value, 1.0);
        }, platform: TargetPlatform.iOS);
      },
    );
  }

  testWidgets('artwork and storage jumps highlight the target', (tester) async {
    final message = _message('conv-a', 1);
    final service = _ControlledChatService({
      'conv-a': [message],
      'conv-b': [_message('conv-b', 0)],
    });
    final controller = await pumpHarness(
      tester,
      service,
      timeline: (c) => SuperListView.builder(
        controller: c.scrollController,
        listController: c.scrollCtrl.messageListController,
        itemCount: c.messages.length,
        itemBuilder: (_, i) =>
            SizedBox(height: 80, child: Text(c.messages[i].content)),
      ),
    );
    await switchAndSettle(tester, controller, service, 'conv-b');
    Future<void> openSource({required bool selectVersion}) async {
      final switching = controller.currentConversation?.id != 'conv-a';
      final pages = service.pageRequests.length;
      final opened = controller.openMessageSource(
        selectVersion: selectVersion,
        conversationId: 'conv-a',
        messageId: message.id,
        stillCurrent: () => true,
      );
      if (switching) {
        for (var i = 0; i < 40 && service.pageRequests.length == pages; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        service.completePage(service.pageRequests.last, [
          message,
        ], startIndex: 0);
      }
      await pumpUntilDone(tester, [opened.then<void>((_) {})]);
      expect(await opened, isTrue);
      expect(controller.spotlightMessageId, message.id);
    }

    await openSource(selectVersion: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(controller.spotlightOpacity.value, inExclusiveRange(0.0, 1.0));
    await tester.pump(const Duration(seconds: 1));
    expect(controller.spotlightMessageId, isNull);
    await switchAndSettle(tester, controller, service, 'conv-b');
    await switchAndSettle(tester, controller, service, 'conv-a');
    expect(controller.spotlightMessageId, isNull);
    await switchAndSettle(tester, controller, service, 'conv-b');
    service.temporary.add('conv-b');
    expect(
      await controller.openMessageSource(
        conversationId: 'conv-a',
        messageId: message.id,
        stillCurrent: () => true,
        selectVersion: false,
      ),
      isFalse,
    );
    expect(controller.currentConversation?.id, 'conv-b');
    service.temporary.clear();
    final readsBeforeStorageJump = service.messageBodyReads;
    await openSource(selectVersion: false);
    expect(service.messageBodyReads, readsBeforeStorageJump);
    await switchAndSettle(tester, controller, service, 'conv-b');
    expect(controller.spotlightMessageId, isNull);
  });

  testWidgets('switching conversations reveals a pending message jump', (
    tester,
  ) async {
    await runAsMobile(() async {
      final service = _ControlledChatService({
        'conv-a': [_message('conv-a', 0)],
        'conv-b': [_message('conv-b', 0)],
      });
      final controller = await pumpHarness(tester, service);
      await switchAndSettle(tester, controller, service, 'conv-a');

      final jump = controller.scrollToMessageId(
        'conv-a-older-message',
        useRikkaTransition: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(service.pageRequests, hasLength(2));
      final pendingPage = service.pageRequests.last;
      try {
        await switchAndSettle(tester, controller, service, 'conv-b');
        expect(controller.currentConversation?.id, 'conv-b');
        expect(controller.messages.single.conversationId, 'conv-b');
        expect(controller.messageJumpOpacity.value, 1.0);
      } finally {
        pendingPage.completer.complete(null);
        await pumpUntilDone(tester, [jump]);
      }
    }, platform: TargetPlatform.iOS);
  });

  testWidgets('leaving an artwork jump cancels its outstanding history page', (
    tester,
  ) async {
    final previous = _message('conv-a', 1);
    final current = _message('conv-a', 2);
    final service = _ControlledChatService({
      'conv-a': [previous, current],
    });
    final controller = await pumpHarness(tester, service);
    final switching = controller.switchConversationAnimated('conv-a');
    for (var i = 0; i < 40 && service.pageRequests.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    service.completePage(
      service.pageRequests.single,
      [current],
      startIndex: 1,
      totalSlotCount: 2,
    );
    await pumpUntilDone(tester, [switching]);
    final jump = controller.openMessageSource(
      selectVersion: true,
      conversationId: 'conv-a',
      messageId: previous.id,
      stillCurrent: () => true,
    );
    for (var i = 0; i < 40 && service.pageRequests.length == 1; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(service.pageRequests, hasLength(2));
    await controller.switchConversationAnimated('conv-a');
    service.completePage(
      service.pageRequests.last,
      [previous],
      startIndex: 0,
      totalSlotCount: 2,
    );
    await pumpUntilDone(tester, [jump.then<void>((_) {})]);
    expect(await jump, isFalse);
    expect(controller.messages.single.id, current.id);
    expect(controller.spotlightMessageId, isNull);
  });

  testWidgets(
    'find jumps between laid-out lines without visiting the message header',
    (tester) async {
      final message = _message('conv-a', 0);
      final service = _ControlledChatService({
        'conv-a': [message],
      });
      final first = GlobalKey();
      final last = GlobalKey();
      final controller = await pumpHarness(
        tester,
        service,
        timeline: (c) => SuperListView.builder(
          controller: c.scrollController,
          listController: c.scrollCtrl.messageListController,
          itemCount: c.messages.length,
          itemBuilder: (_, _) => Column(
            children: [
              const SizedBox(height: 1400),
              Text('first occurrence', key: first),
              const SizedBox(height: 2300),
              Text('last occurrence', key: last),
              const SizedBox(height: 800),
            ],
          ),
        ),
      );
      await switchAndSettle(tester, controller, service, 'conv-a');
      Future<void> jump(GlobalKey key) => controller.scrollToMessageId(
        message.id,
        revealMatch: (current, {required waitForMount}) =>
            scrollToSourceGeometry(
              locate: () {
                final box =
                    key.currentContext!.findRenderObject()! as RenderBox;
                return box.localToGlobal(Offset.zero) & box.size;
              },
              scrollToRect: controller.scrollToSourceRect,
              isCurrent: current,
              waitForMount: waitForMount,
            ),
      );
      await pumpUntilDone(tester, [jump(first)]);
      final firstOffset = controller.scrollController.offset;
      expect(firstOffset, greaterThan(900));
      final offsets = <double>[];
      void record() => offsets.add(controller.scrollController.offset);
      controller.scrollController.addListener(record);
      await pumpUntilDone(tester, [jump(last)]);
      final lastOffset = controller.scrollController.offset;
      expect(lastOffset, greaterThan(firstOffset + 2200));
      expect(offsets, everyElement(greaterThanOrEqualTo(firstOffset)));
      offsets.clear();
      await pumpUntilDone(tester, [jump(first)]);
      expect(controller.scrollController.offset, closeTo(firstOffset, 0.5));
      expect(
        offsets,
        everyElement(inInclusiveRange(firstOffset - .5, lastOffset + .5)),
      );
      controller.scrollController.removeListener(record);
    },
  );

  testWidgets(
    'find presents a distant window only after its target is positioned',
    (tester) async {
      final recent = _message('conv-a', 84);
      final older = _message('conv-a', 9);
      final service = _ControlledChatService({
        'conv-a': [recent],
      });
      final controller = await pumpHarness(tester, service);
      await switchAndSettle(tester, controller, service, 'conv-a');
      final positioned = Completer<bool>();
      var locatingOlder = false;
      final jump = controller.scrollToMessageId(
        older.id,
        revealMatch: (valid, {required waitForMount}) {
          locatingOlder = valid() && waitForMount;
          return positioned.future;
        },
      );
      await tester.pump();
      expect(controller.findViewportSnapshot.allowSnapshotting, isTrue);
      service.completePage(service.pageRequests.last, [older], startIndex: 9);
      for (var i = 0; i < 8; i++) {
        await tester.pump();
      }
      expect(controller.messages.single.id, older.id);
      expect(locatingOlder, isTrue);
      expect(controller.findViewportSnapshot.allowSnapshotting, isTrue);
      positioned.complete(true);
      await pumpUntilDone(tester, [jump]);
      expect(controller.findViewportSnapshot.allowSnapshotting, isFalse);

      final cancelled = controller.scrollToMessageId(
        recent.id,
        revealMatch: (_, {required waitForMount}) =>
            throw StateError('stale hit'),
      );
      await tester.pump();
      expect(controller.findViewportSnapshot.allowSnapshotting, isTrue);
      controller.cancelFindJump();
      expect(controller.findViewportSnapshot.allowSnapshotting, isFalse);
      service.completePage(service.pageRequests.last, [recent], startIndex: 84);
      await pumpUntilDone(tester, [cancelled]);
      expect(controller.messages.single.id, older.id);
    },
  );

  testWidgets('superseded conversation fade completes its switch future', (
    tester,
  ) async {
    await runAsMobile(() async {
      final service = _ControlledChatService({
        'conv-a': [_message('conv-a', 0)],
        'conv-b': [_message('conv-b', 0)],
        'conv-c': [_message('conv-c', 0)],
      });
      final controller = await pumpHarness(tester, service);
      await switchAndSettle(tester, controller, service, 'conv-a');
      var firstFinished = false;
      final first = controller.switchConversationAnimated('conv-b').then((_) {
        firstFinished = true;
      });
      service.completePage(
        service.pageRequests.last,
        service.messagesOf('conv-b'),
        startIndex: 0,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await switchAndSettle(tester, controller, service, 'conv-c');

      expect(controller.currentConversation?.id, 'conv-c');
      expect(controller.convoFade.value, 1.0);
      expect(firstFinished, isTrue);
      await first;
    }, platform: TargetPlatform.iOS);
  });

  testWidgets('old message jump cannot replace a reopened conversation', (
    tester,
  ) async {
    await runAsMobile(() async {
      final service = _ControlledChatService({
        'conv-a': [_message('conv-a', 0)],
        'conv-b': [_message('conv-b', 0)],
      });
      final controller = await pumpHarness(tester, service);
      await switchAndSettle(tester, controller, service, 'conv-a');
      final older = _message('conv-a', 10);
      final jump = controller.scrollToMessageId(
        older.id,
        useRikkaTransition: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final pendingPage = service.pageRequests.last;
      await switchAndSettle(tester, controller, service, 'conv-b');
      await switchAndSettle(tester, controller, service, 'conv-a');
      service.completePage(pendingPage, [older], startIndex: 10);
      await pumpUntilDone(tester, [jump]);

      expect(controller.messages.single.id, 'conv-a-message-0');
      expect(controller.messageJumpOpacity.value, 1.0);
    }, platform: TargetPlatform.iOS);
  });

  testWidgets('older page completion cannot reveal a newer message jump', (
    tester,
  ) async {
    await runAsMobile(() async {
      final service = _ControlledChatService({
        'conv-a': [_message('conv-a', 0)],
      });
      final controller = await pumpHarness(tester, service);
      await switchAndSettle(tester, controller, service, 'conv-a');
      final first = controller.scrollToMessageId(
        'conv-a-message-10',
        useRikkaTransition: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final firstPage = service.pageRequests.last;
      final second = controller.scrollToMessageId(
        'conv-a-message-20',
        useRikkaTransition: true,
      );
      await tester.pump();
      final secondPage = service.pageRequests.last;
      expect(service.pageRequests, hasLength(3));
      service.completePage(firstPage, [_message('conv-a', 10)], startIndex: 10);
      await pumpUntilDone(tester, [first]);
      try {
        expect(controller.messages.single.id, 'conv-a-message-0');
        expect(controller.messageJumpOpacity.value, 0.0);
      } finally {
        service.completePage(secondPage, [
          _message('conv-a', 20),
        ], startIndex: 20);
        await pumpUntilDone(tester, [second]);
      }
      expect(controller.messages.single.id, 'conv-a-message-20');
      expect(controller.messageJumpOpacity.value, 1.0);
    }, platform: TargetPlatform.iOS);
  });

  testWidgets('same conversation tap cancels an unfinished jump fade', (
    tester,
  ) async {
    await runAsMobile(() async {
      final service = _ControlledChatService({
        'conv-a': [_message('conv-a', 0)],
      });
      final controller = await pumpHarness(tester, service);
      await switchAndSettle(tester, controller, service, 'conv-a');
      var jumpFinished = false;
      final jump = controller
          .scrollToMessageId('conv-a-message-10', useRikkaTransition: true)
          .then((_) => jumpFinished = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await controller.switchConversationAnimated('conv-a');
      await tester.pump(const Duration(milliseconds: 300));

      expect(jumpFinished, isTrue);
      expect(service.pageRequests, hasLength(1));
      expect(controller.messageJumpOpacity.value, 1.0);
      await jump;
    }, platform: TargetPlatform.iOS);
  });

  testWidgets('same conversation tap discards a pending jump page', (
    tester,
  ) async {
    await runAsMobile(() async {
      final service = _ControlledChatService({
        'conv-a': [_message('conv-a', 0)],
      });
      final controller = await pumpHarness(tester, service);
      await switchAndSettle(tester, controller, service, 'conv-a');
      final jump = controller.scrollToMessageId(
        'conv-a-message-10',
        useRikkaTransition: true,
        spotlight: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final pendingPage = service.pageRequests.last;
      await controller.switchConversationAnimated('conv-a');
      expect(controller.messageJumpOpacity.value, 1.0);
      service.completePage(pendingPage, [
        _message('conv-a', 10),
      ], startIndex: 10);
      await pumpUntilDone(tester, [jump]);
      expect(controller.messages.single.id, 'conv-a-message-0');
      expect(controller.spotlightMessageId, isNull);
    }, platform: TargetPlatform.iOS);
  });

  testWidgets('switching conversations cancels a pending return to bottom', (
    tester,
  ) async {
    await runAsMobile(() async {
      final service = _ControlledChatService({
        'conv-a': [_message('conv-a', 0)],
        'conv-b': [_message('conv-b', 0)],
      });
      final controller = await pumpHarness(tester, service);
      final open = controller.switchConversationAnimated('conv-a');
      service.completePage(
        service.pageRequests.last,
        service.messagesOf('conv-a'),
        startIndex: 0,
        totalSlotCount: 3,
      );
      await pumpUntilDone(tester, [open]);
      final jump = controller.forceScrollToBottom();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final pendingPage = service.pageRequests.last;
      expect(service.pageRequests, hasLength(2));
      try {
        await switchAndSettle(tester, controller, service, 'conv-b');
        expect(controller.messageJumpOpacity.value, 1.0);
      } finally {
        service.completePage(pendingPage, [
          _message('conv-a', 2),
        ], startIndex: 2);
        await pumpUntilDone(tester, [jump]);
      }
      expect(controller.messages.single.id, 'conv-b-message-0');
    }, platform: TargetPlatform.iOS);
  });

  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    for (final temporary in [false, true]) {
      testWidgets(
        '$platform new conversation (temporary=$temporary) preserves ongoing reasoning',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          try {
            final startAt = DateTime.now().subtract(
              const Duration(seconds: 10),
            );
            final message = _message('conv-a', 1).copyWith(
              isStreaming: true,
              reasoningText: 'thinking',
              reasoningStartAt: startAt,
            );
            final service = _ControlledChatService({
              'conv-a': [_message('conv-a', 0), message],
              'empty': [],
            });
            final controller = await pumpHarness(tester, service);
            await switchAndSettle(tester, controller, service, 'conv-a');
            controller.debugViewModel.debugChatActions.debugTrackActiveMessage(
              message,
            );
            final reasoning = ReasoningData()
              ..text = 'thinking'
              ..startAt = startAt;
            final segment = ReasoningSegmentData()
              ..text = 'thinking'
              ..startAt = startAt;
            controller.reasoning[message.id] = reasoning;
            controller.reasoningSegments[message.id] = [segment];
            final notifier = controller.streamingContentNotifier.getNotifier(
              message.id,
            );
            controller.streamingContentNotifier.updateReasoning(
              message.id,
              reasoningText: reasoning.text,
              reasoningStartAt: startAt,
            );

            if (temporary) {
              // The temporary toggle is available only in an empty chat.
              await switchAndSettle(tester, controller, service, 'empty');
              await controller.toggleTemporaryConversation();
            } else {
              await pumpUntilDone(tester, [
                controller.createNewConversationAnimated(),
              ]);
            }
            expect(controller.messages, isEmpty);
            expect(controller.currentConversation?.id, isNot('conv-a'));
            expect(controller.reasoning[message.id], same(reasoning));
            expect(
              controller.reasoningSegments[message.id]?.single,
              same(segment),
            );
            expect(
              controller.streamingContentNotifier.getNotifier(message.id),
              same(notifier),
            );

            await switchAndSettle(tester, controller, service, 'conv-a');
            expect(controller.reasoning[message.id]?.text, 'thinking');
            expect(controller.reasoning[message.id]?.startAt, startAt);
            expect(controller.reasoning[message.id]?.finishedAt, isNull);
            expect(notifier.value.reasoningStartAt, startAt);
            expect(notifier.value.reasoningFinishedAt, isNull);
            await tester.pumpWidget(const SizedBox());
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );
    }
  }

  for (final temporary in [false, true]) {
    testWidgets(
      'new chat releases completed reasoning (temporary=$temporary)',
      (tester) async {
        await runAsDesktop(() async {
          final service = _ControlledChatService({
            'empty': [],
            for (var i = 0; i < 5; i++)
              'done-$i': [
                _message('done-$i', 1).copyWith(
                  reasoningText: 'r' * 100000,
                  reasoningStartAt: DateTime(2026),
                  reasoningFinishedAt: DateTime(2026, 1, 1, 0, 1),
                ),
              ],
          });
          final controller = await pumpHarness(tester, service);
          for (var i = 0; i < 5; i++) {
            await switchAndSettle(tester, controller, service, 'done-$i');
            expect(controller.reasoning, hasLength(1));
            if (temporary) {
              await switchAndSettle(tester, controller, service, 'empty');
              await controller.toggleTemporaryConversation();
            } else {
              await pumpUntilDone(tester, [
                controller.createNewConversationAnimated(),
              ]);
            }
            expect(controller.reasoning, isEmpty);
          }
          await tester.pump(const Duration(milliseconds: 200));
          await tester.pumpWidget(const SizedBox());
        });
      },
    );
  }

  group('HomePageController conversation switch pipeline', () {
    testWidgets('browser task leaves an existing message edit untouched', (
      tester,
    ) async {
      await runAsDesktop(() async {
        final message = _message('conv-a', 0);
        final service = _ControlledChatService({
          'conv-a': [message],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');
        await controller.startUserMessageEdit(message);
        await tester.pump();
        final before = controller.inputController.text;
        expect(controller.isUserMessageEditActive, isTrue);
        expect(
          await controller.appendBrowserTaskDraft(
            'Browser page context',
            expectedConversationId: 'conv-a',
          ),
          isFalse,
        );
        expect(controller.inputController.text, before);
        expect(controller.userMessageEditState?.messageId, message.id);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpWidget(const SizedBox());
      });
    });
    testWidgets(
      'browser task stays with its owner when a chat switch wins the draft await',
      (tester) async {
        await runAsDesktop(() async {
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
          });
          final drafts = _DelayedComposerDrafts();
          service.controlledDrafts = drafts;
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          expect(controller.mediaController.restoringDraft, isTrue);
          final appending = controller.appendBrowserTaskDraft(
            'Page task for A',
            expectedConversationId: 'conv-a',
          );
          await switchAndSettle(tester, controller, service, 'conv-b');
          drafts.firstLoad.complete(drafts.entries['conv-a']);
          expect(await appending, isFalse);
          expect(controller.currentConversation?.id, 'conv-b');
          expect(controller.inputController.text, 'Existing B draft');
          expect(drafts.entries['conv-b']!.compose.text, 'Existing B draft');
          await switchAndSettle(tester, controller, service, 'conv-a');
          expect(
            controller.inputController.text,
            'Existing A draft\n\nPage task for A',
          );
          expect(
            drafts.entries['conv-a']!.compose.text,
            'Existing A draft\n\nPage task for A',
          );
          expect(NotificationService.takePendingComposerText('conv-a'), isNull);
          expect(NotificationService.takePendingComposerText('conv-b'), isNull);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          drafts.dispose();
        });
      },
    );
    testWidgets(
      'browser entry appends a draft without sending or replacing existing text',
      (tester) async {
        await runAsDesktop(() async {
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
          });
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          controller.inputController.text = 'Existing request';
          controller.mediaController.restoreDraft(
            const ComposerDraftInput(
              text: 'Existing request',
              documents: [
                DocumentAttachment(
                  path: '/draft/notes.txt',
                  fileName: 'notes.txt',
                  mime: 'text/plain',
                ),
              ],
            ),
          );
          controller.debugSetChatInitialized();
          final before = service.messagesOf('conv-a').length;
          NotificationService.openConversation(
            'conv-a',
            composerText: 'Browser page context',
          );
          for (
            var i = 0;
            i < 20 &&
                !controller.inputController.text.contains(
                  'Browser page context',
                );
            i++
          ) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(
            controller.inputController.text,
            'Existing request\n\nBrowser page context',
          );
          expect(service.messagesOf('conv-a'), hasLength(before));
          expect(
            controller.mediaController
                .snapshotDraft(controller.inputController.text)
                .documents
                .single
                .path,
            '/draft/notes.txt',
          );
          expect(
            controller.inputController.selection.extentOffset,
            controller.inputController.text.length,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        });
      },
    );
    testWidgets(
      'desktop task history opens the saved conversation through the bus',
      (tester) async {
        await runAsDesktop(() async {
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
          });
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          controller.debugSetChatInitialized();
          NotificationService.openConversation('conv-b');
          for (var i = 0; i < 40 && service.pageRequests.length < 2; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests, hasLength(2));
          service.completePage(
            service.pageRequests.last,
            service.messagesOf('conv-b'),
            startIndex: 0,
          );
          for (
            var i = 0;
            i < 40 && controller.currentConversation?.id != 'conv-b';
            i++
          ) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(controller.currentConversation?.id, 'conv-b');
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        });
      },
    );

    testWidgets(
      'notification tap closes settings and opens the saved conversation',
      (tester) async {
        await runAsMobile(() async {
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
          });
          final controller = await pumpHarness(tester, service);
          var revealed = false;
          controller.onRevealConversation = () => revealed = true;
          await switchAndSettle(tester, controller, service, 'conv-a');
          controller.debugSetChatInitialized();
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator),
          );
          unawaited(
            navigator
                .push<void>(
                  MaterialPageRoute(
                    builder: (_) => const Scaffold(body: Text('Settings page')),
                  ),
                )
                .then((_) => controller.onDidPopNext()),
          );
          controller.onDidPushNext();
          await tester.pumpAndSettle();
          expect(find.text('Settings page'), findsOneWidget);
          controller.debugHandleNotificationConversationTap('conv-b');
          for (var i = 0; i < 40 && service.pageRequests.length < 2; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests, hasLength(2));
          service.completePage(
            service.pageRequests.last,
            service.messagesOf('conv-b'),
            startIndex: 0,
          );
          for (
            var i = 0;
            i < 40 &&
                (controller.currentConversation?.id != 'conv-b' ||
                    controller.convoFadeController.value != 1.0 ||
                    find.text('Settings page').evaluate().isNotEmpty);
            i++
          ) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.text('Settings page'), findsNothing);
          expect(controller.currentConversation?.id, 'conv-b');
          expect(revealed, isTrue);
        });
      },
    );

    testWidgets(
      'notification target waits until the Home route is visible again',
      (tester) async {
        await runAsMobile(() async {
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
          });
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          controller.debugSetChatInitialized();

          controller.onDidPushNext();
          controller.debugHandleNotificationConversationTap('conv-b');
          await tester.pump();

          expect(controller.currentConversation?.id, 'conv-a');
          expect(service.pageRequests, hasLength(1));

          controller.onDidPopNext();
          for (var i = 0; i < 40 && service.pageRequests.length < 2; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests, hasLength(2));
          service.completePage(
            service.pageRequests.last,
            service.messagesOf('conv-b'),
            startIndex: 0,
          );
          for (
            var i = 0;
            i < 40 &&
                (controller.currentConversation?.id != 'conv-b' ||
                    controller.convoFadeController.value != 1.0);
            i++
          ) {
            await tester.pump(const Duration(milliseconds: 100));
          }

          expect(controller.currentConversation?.id, 'conv-b');
        });
      },
    );

    testWidgets('same-id tap short-circuits before flush and fetch', (
      tester,
    ) async {
      await runAsMobile(() async {
        final service = _ControlledChatService({
          // A streaming assistant message makes a flush observable: it would
          // trigger a streaming checkpoint write if it ran.
          'conv-a': [
            _message('conv-a', 0),
            ChatMessage(
              id: 'conv-a-streaming',
              role: 'assistant',
              content: 'streaming reply',
              conversationId: 'conv-a',
              isStreaming: true,
            ),
          ],
          'conv-b': [_message('conv-b', 0)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');
        expect(controller.currentConversation?.id, 'conv-a');
        expect(service.pageRequests, hasLength(1));

        await controller.switchConversationAnimated('conv-a');
        await tester.pump();

        expect(service.pageRequests, hasLength(1));
        expect(service.checkpointWrites, 0);
        expect(controller.convoFadeController.value, 1.0);
      });
    });

    for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
      testWidgets('$platform opens the target while the old reply is saving', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        final releaseWrite = Completer<void>();
        try {
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 1).copyWith(isStreaming: true)],
            'conv-b': [_message('conv-b', 0)],
          })..checkpointHold = releaseWrite.future;
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          final switching = controller.switchConversationAnimated('conv-b');
          await tester.pump();
          final request = service.pageRequests.last;
          expect(request.conversationId, 'conv-b');
          service.completePage(
            request,
            service.messagesOf('conv-b'),
            startIndex: 0,
          );
          await tester.pumpAndSettle();
          expect(controller.currentConversation?.id, 'conv-b');
          expect(service.checkpointWrites, 1);
          await switching;
        } finally {
          releaseWrite.complete();
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    testWidgets('tap A then B then A during fetch discards B and stays on A', (
      tester,
    ) async {
      await runAsMobile(() async {
        final service = _ControlledChatService({
          'conv-a': [for (var i = 0; i < 3; i++) _message('conv-a', i)],
          'conv-b': [_message('conv-b', 0)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');

        final switchB = controller.switchConversationAnimated('conv-b');
        expect(service.pageRequests, hasLength(2));
        await tester.pump(const Duration(milliseconds: 60));

        // conv-a is still current (nothing committed yet): the same-id branch
        // cancels the in-flight switch and reveals the list again.
        final backToA = controller.switchConversationAnimated('conv-a');
        service.completePage(
          service.pageRequests.last,
          service.messagesOf('conv-b'),
          startIndex: 0,
        );
        await pumpUntilDone(tester, [switchB, backToA]);
        // The same-id branch reveals the list with a fire-and-forget fade-in.
        await tester.pump(const Duration(milliseconds: 300));

        expect(controller.currentConversation?.id, 'conv-a');
        expect(service.setCurrentCalls, isNot(contains('conv-b')));
        expect(controller.messages.map((m) => m.conversationId).toSet(), {
          'conv-a',
        });
        expect(controller.convoFadeController.value, 1.0);
      });
    });

    testWidgets('tap A then B then C: only C commits', (tester) async {
      await runAsMobile(() async {
        final service = _ControlledChatService({
          'conv-a': [for (var i = 0; i < 3; i++) _message('conv-a', i)],
          'conv-b': [_message('conv-b', 0)],
          'conv-c': [_message('conv-c', 0), _message('conv-c', 1)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');

        final switchB = controller.switchConversationAnimated('conv-b');
        expect(service.pageRequests, hasLength(2));
        await tester.pump(const Duration(milliseconds: 60));
        final switchC = controller.switchConversationAnimated('conv-c');
        expect(service.pageRequests, hasLength(3));

        // B's fetch resolves after being superseded; it must not commit.
        service.completePage(
          service.pageRequests[1],
          service.messagesOf('conv-b'),
          startIndex: 0,
        );
        await tester.pump();
        expect(controller.currentConversation?.id, 'conv-a');

        service.completePage(
          service.pageRequests[2],
          service.messagesOf('conv-c'),
          startIndex: 0,
        );
        await pumpUntilDone(tester, [switchB, switchC]);

        expect(controller.currentConversation?.id, 'conv-c');
        expect(service.setCurrentCalls, isNot(contains('conv-b')));
        expect(controller.messages.map((m) => m.conversationId).toSet(), {
          'conv-c',
        });
        expect(controller.messages, hasLength(2));
        expect(controller.convoFadeController.value, 1.0);
      });
    });
  });

  group('selection clears only after successful conversation change', () {
    void enterSelection(HomePageController controller) {
      final messages = controller.messages.toList();
      expect(messages, isNotEmpty);
      controller.startMessageSelection(messageIndex: 0, messageList: messages);
      expect(controller.selecting, isTrue);
      expect(controller.selectedItems, isNotEmpty);
    }

    testWidgets('successful switch clears selection UI and old ids', (
      tester,
    ) async {
      await runAsMobile(() async {
        final service = _ControlledChatService({
          'conv-a': [_message('conv-a', 0), _message('conv-a', 1)],
          'conv-b': [_message('conv-b', 0)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');
        enterSelection(controller);
        final previousSelected = Set<String>.of(controller.selectedItems);

        await switchAndSettle(tester, controller, service, 'conv-b');

        expect(controller.currentConversation?.id, 'conv-b');
        expect(controller.selecting, isFalse);
        expect(controller.selectedItems, isEmpty);
        expect(
          previousSelected.intersection(controller.selectedItems),
          isEmpty,
        );
      });
    });

    testWidgets('missing target keeps prior selection', (tester) async {
      await runAsMobile(() async {
        final service = _ControlledChatService({
          'conv-a': [_message('conv-a', 0), _message('conv-a', 1)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');
        enterSelection(controller);
        final selectedBefore = Set<String>.of(controller.selectedItems);

        final future = controller.switchConversationAnimated('missing');
        // prepare returns null when the conversation is gone; still need to
        // complete any queued page request if one was issued.
        if (service.pageRequests.length > 1) {
          service.pageRequests.last.completer.complete(null);
        }
        await pumpUntilDone(tester, [future]);

        expect(controller.currentConversation?.id, 'conv-a');
        expect(controller.selecting, isTrue);
        expect(controller.selectedItems, selectedBefore);
      });
    });

    testWidgets('same-conversation no-op keeps selection', (tester) async {
      await runAsMobile(() async {
        final service = _ControlledChatService({
          'conv-a': [_message('conv-a', 0), _message('conv-a', 1)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');
        enterSelection(controller);
        final selectedBefore = Set<String>.of(controller.selectedItems);

        await controller.switchConversationAnimated('conv-a');
        await tester.pump();

        expect(controller.currentConversation?.id, 'conv-a');
        expect(controller.selecting, isTrue);
        expect(controller.selectedItems, selectedBefore);
      });
    });

    testWidgets('successful new conversation clears selection', (tester) async {
      await runAsMobile(() async {
        final service = _ControlledChatService({
          'conv-a': [_message('conv-a', 0), _message('conv-a', 1)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');
        enterSelection(controller);

        final future = controller.createNewConversationAnimated();
        await pumpUntilDone(tester, [future]);

        expect(controller.currentConversation?.id, isNot('conv-a'));
        expect(controller.selecting, isFalse);
        expect(controller.selectedItems, isEmpty);
      });
    });
  });

  group('desktop conversation switch is atomic (macOS path)', () {
    void enterSelection(HomePageController controller) {
      final messages = controller.messages.toList();
      expect(messages, isNotEmpty);
      controller.startMessageSelection(messageIndex: 0, messageList: messages);
      expect(controller.selecting, isTrue);
      expect(controller.selectedItems, isNotEmpty);
    }

    testWidgets('successful switch clears selection', (tester) async {
      await runAsDesktop(() async {
        final service = _ControlledChatService({
          'conv-a': [_message('conv-a', 0), _message('conv-a', 1)],
          'conv-b': [_message('conv-b', 0)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');
        enterSelection(controller);
        final previousSelected = Set<String>.of(controller.selectedItems);

        await switchAndSettle(tester, controller, service, 'conv-b');

        expect(controller.currentConversation?.id, 'conv-b');
        expect(service.currentConversationId, 'conv-b');
        expect(controller.selecting, isFalse);
        expect(controller.selectedItems, isEmpty);
        expect(
          previousSelected.intersection(controller.selectedItems),
          isEmpty,
        );
      });
    });

    testWidgets(
      'loadTimelinePage error keeps conversation, messages, and selection',
      (tester) async {
        await runAsDesktop(() async {
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0), _message('conv-a', 1)],
            'conv-b': [_message('conv-b', 0)],
          });
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          enterSelection(controller);
          final selectedBefore = Set<String>.of(controller.selectedItems);
          final messagesBefore = controller.messages
              .map((m) => m.id)
              .toList(growable: false);

          final before = service.pageRequests.length;
          final future = controller.switchConversationAnimated('conv-b');
          for (
            var i = 0;
            i < 40 && service.pageRequests.length <= before;
            i++
          ) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests.length, greaterThan(before));
          service.pageRequests.last.completer.completeError(
            StateError('desktop_load_failed'),
          );
          await expectLater(future, throwsA(isA<StateError>()));
          await tester.pump();

          expect(controller.currentConversation?.id, 'conv-a');
          expect(service.currentConversationId, 'conv-a');
          expect(service.setCurrentCalls, isNot(contains('conv-b')));
          expect(controller.messages.map((m) => m.id), messagesBefore);
          expect(controller.selecting, isTrue);
          expect(controller.selectedItems, selectedBefore);
        });
      },
    );

    testWidgets(
      'missing target keeps ChatService and ChatController on prior conversation',
      (tester) async {
        await runAsDesktop(() async {
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0), _message('conv-a', 1)],
          });
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          expect(service.currentConversationId, 'conv-a');
          expect(controller.currentConversation?.id, 'conv-a');

          final future = controller.switchConversationAnimated('missing');
          await pumpUntilDone(tester, [future]);

          expect(controller.currentConversation?.id, 'conv-a');
          expect(service.currentConversationId, 'conv-a');
          expect(service.setCurrentCalls, isNot(contains('missing')));
          expect(controller.messages.map((m) => m.conversationId).toSet(), {
            'conv-a',
          });
        });
      },
    );

    testWidgets('tap A then B then C: only C commits', (tester) async {
      await runAsDesktop(() async {
        final service = _ControlledChatService({
          'conv-a': [for (var i = 0; i < 3; i++) _message('conv-a', i)],
          'conv-b': [_message('conv-b', 0)],
          'conv-c': [_message('conv-c', 0), _message('conv-c', 1)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');

        final afterA = service.pageRequests.length;
        final switchB = controller.switchConversationAnimated('conv-b');
        for (var i = 0; i < 40 && service.pageRequests.length <= afterA; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(service.pageRequests.length, afterA + 1);
        final requestB = service.pageRequests.last;

        final switchC = controller.switchConversationAnimated('conv-c');
        for (
          var i = 0;
          i < 40 && service.pageRequests.length <= afterA + 1;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(service.pageRequests.length, afterA + 2);
        final requestC = service.pageRequests.last;

        service.completePage(
          requestB,
          service.messagesOf('conv-b'),
          startIndex: 0,
        );
        await tester.pump();
        expect(controller.currentConversation?.id, 'conv-a');
        expect(service.currentConversationId, 'conv-a');
        expect(service.setCurrentCalls, isNot(contains('conv-b')));

        service.completePage(
          requestC,
          service.messagesOf('conv-c'),
          startIndex: 0,
        );
        await pumpUntilDone(tester, [switchB, switchC]);

        expect(controller.currentConversation?.id, 'conv-c');
        expect(service.currentConversationId, 'conv-c');
        expect(service.setCurrentCalls, isNot(contains('conv-b')));
        expect(controller.messages.map((m) => m.conversationId).toSet(), {
          'conv-c',
        });
        expect(controller.messages, hasLength(2));
      });
    });
  });

  group('chat completion notification clearing', () {
    testWidgets(
      'switching conversations clears only the entered conversation notification',
      (tester) async {
        await runAsMobile(() async {
          addTearDown(NotificationService.debugReset);
          final cancelled = <(String, int)>[];
          NotificationService.debugCancelChatCompleted = (id, notificationId) {
            cancelled.add((id, notificationId));
          };
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
            'conv-c': [_message('conv-c', 0)],
          });
          final controller = await pumpHarness(tester, service);

          await switchAndSettle(tester, controller, service, 'conv-a');
          expect(cancelled, [
            (
              'conv-a',
              NotificationService.notificationIdForConversation('conv-a'),
            ),
          ]);

          await switchAndSettle(tester, controller, service, 'conv-b');
          expect(cancelled, [
            (
              'conv-a',
              NotificationService.notificationIdForConversation('conv-a'),
            ),
            (
              'conv-b',
              NotificationService.notificationIdForConversation('conv-b'),
            ),
          ]);
          expect(cancelled.where((entry) => entry.$1 == 'conv-c'), isEmpty);
          await tester.pumpWidget(const SizedBox());
        });
      },
    );

    testWidgets('re-entering current conversation clears its notification', (
      tester,
    ) async {
      await runAsMobile(() async {
        addTearDown(NotificationService.debugReset);
        final cancelled = <String>[];
        NotificationService.debugCancelChatCompleted = (id, _) {
          cancelled.add(id);
        };
        final service = _ControlledChatService({
          'conv-a': [_message('conv-a', 0)],
          'conv-b': [_message('conv-b', 0)],
        });
        final controller = await pumpHarness(tester, service);
        await switchAndSettle(tester, controller, service, 'conv-a');
        cancelled.clear();

        await controller.switchConversationAnimated('conv-a');
        await tester.pump();

        expect(cancelled, ['conv-a']);
        await tester.pumpWidget(const SizedBox());
      });
    });

    testWidgets(
      'superseded switch A -> B -> C and missing target never clear B or missing',
      (tester) async {
        await runAsMobile(() async {
          addTearDown(NotificationService.debugReset);
          final cancelled = <String>[];
          NotificationService.debugCancelChatCompleted = (id, _) {
            cancelled.add(id);
          };
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
            'conv-c': [_message('conv-c', 0)],
          });
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          cancelled.clear();

          final switchB = controller.switchConversationAnimated('conv-b');
          for (var i = 0; i < 40 && service.pageRequests.length < 2; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests, hasLength(2));
          final requestB = service.pageRequests.last;

          final switchC = controller.switchConversationAnimated('conv-c');
          for (var i = 0; i < 40 && service.pageRequests.length < 3; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests, hasLength(3));
          final requestC = service.pageRequests.last;

          service.completePage(
            requestB,
            service.messagesOf('conv-b'),
            startIndex: 0,
          );
          await tester.pump();
          expect(cancelled, isEmpty);

          service.completePage(
            requestC,
            service.messagesOf('conv-c'),
            startIndex: 0,
          );
          await pumpUntilDone(tester, [switchB, switchC]);
          expect(cancelled, ['conv-c']);

          cancelled.clear();
          await pumpUntilDone(tester, [
            controller.switchConversationAnimated('missing'),
          ]);
          expect(cancelled, isEmpty);
          await tester.pumpWidget(const SizedBox());
        });
      },
    );

    testWidgets(
      'resume clears active conversation only when visible and not covered',
      (tester) async {
        await runAsMobile(() async {
          addTearDown(NotificationService.debugReset);
          final cancelled = <String>[];
          NotificationService.debugCancelChatCompleted = (id, _) {
            cancelled.add(id);
          };
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
          });
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          cancelled.clear();

          controller.onAppLifecycleStateChanged(AppLifecycleState.inactive);
          controller.onAppLifecycleStateChanged(AppLifecycleState.hidden);
          controller.onAppLifecycleStateChanged(AppLifecycleState.paused);
          expect(cancelled, isEmpty);

          controller.onAppLifecycleStateChanged(AppLifecycleState.resumed);
          expect(cancelled, ['conv-a']);
          cancelled.clear();

          controller.onDidPushNext();
          controller.onAppLifecycleStateChanged(AppLifecycleState.paused);
          controller.onAppLifecycleStateChanged(AppLifecycleState.resumed);
          expect(cancelled, isEmpty);

          controller.onDidPopNext();
          expect(cancelled, ['conv-a']);
          cancelled.clear();

          controller.onHomeVisibilityChanged(false);
          controller.onAppLifecycleStateChanged(AppLifecycleState.resumed);
          expect(cancelled, isEmpty);
          controller.onHomeVisibilityChanged(true);
          expect(cancelled, ['conv-a']);
          await tester.pumpWidget(const SizedBox());
        });
      },
    );

    testWidgets(
      'tapping notification for conv-b while covered pops without clearing conv-a and clears conv-b on commit',
      (tester) async {
        await runAsMobile(() async {
          addTearDown(NotificationService.debugReset);
          final cancelled = <String>[];
          NotificationService.debugCancelChatCompleted = (id, _) {
            cancelled.add(id);
          };
          final service = _ControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
          });
          final controller = await pumpHarness(tester, service);
          await switchAndSettle(tester, controller, service, 'conv-a');
          controller.debugSetChatInitialized();
          cancelled.clear();

          controller.onDidPushNext();
          controller.debugHandleNotificationConversationTap('conv-b');
          await tester.pump();
          expect(cancelled, isEmpty);

          controller.onDidPopNext();
          expect(cancelled, isEmpty);
          for (var i = 0; i < 40 && service.pageRequests.length < 2; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests, hasLength(2));
          service.completePage(
            service.pageRequests.last,
            service.messagesOf('conv-b'),
            startIndex: 0,
          );
          for (
            var i = 0;
            i < 40 && controller.currentConversation?.id != 'conv-b';
            i++
          ) {
            await tester.pump(const Duration(milliseconds: 10));
          }

          expect(controller.currentConversation?.id, 'conv-b');
          expect(cancelled, ['conv-b']);
          await tester.pumpWidget(const SizedBox());
        });
      },
    );

    testWidgets(
      'initChat clears restored recent conversation when no pending notification exists',
      (tester) async {
        await runAsMobile(() async {
          const scheduledTasksChannel = MethodChannel('app.scheduled_tasks');
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            scheduledTasksChannel,
            (call) async => call.method == 'list'
                ? <String, Object?>{'tasks': <String>[], 'exactAlarms': false}
                : null,
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(scheduledTasksChannel, null),
          );
          addTearDown(NotificationService.debugReset);
          final cancelled = <String>[];
          NotificationService.debugCancelChatCompleted = (id, _) {
            cancelled.add(id);
          };
          final settings = _StartupSettingsProvider();
          final assistants = _StartupAssistantProvider();

          final service = _StartupControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
          });
          final controller = await pumpHarness(
            tester,
            service,
            settingsProvider: settings,
            assistantProvider: assistants,
            isAndroidOverride: true,
          );

          final initFuture = controller.initChat();
          for (var i = 0; i < 40 && service.pageRequests.isEmpty; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests, hasLength(1));
          service.completePage(
            service.pageRequests.single,
            service.messagesOf('conv-a'),
            startIndex: 0,
          );
          var initDone = false;
          unawaited(initFuture.whenComplete(() => initDone = true));
          for (var i = 0; i < 40 && !initDone; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(initDone, isTrue);
          await initFuture;

          expect(controller.currentConversation?.id, 'conv-a');
          expect(cancelled, ['conv-a']);
          await tester.pumpWidget(const SizedBox());
          settings.dispose();
          assistants.dispose();
        });
      },
    );

    testWidgets(
      'initChat skips clearing recent conversation when cold-start notification targets another conversation',
      (tester) async {
        await runAsMobile(() async {
          const scheduledTasksChannel = MethodChannel('app.scheduled_tasks');
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            scheduledTasksChannel,
            (call) async => call.method == 'list'
                ? <String, Object?>{'tasks': <String>[], 'exactAlarms': false}
                : null,
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(scheduledTasksChannel, null),
          );
          addTearDown(NotificationService.debugReset);
          addTearDown(NotificationService.takePendingConversationId);
          final cancelled = <String>[];
          NotificationService.debugCancelChatCompleted = (id, _) {
            cancelled.add(id);
          };
          NotificationService.openConversation('conv-b');
          final settings = _StartupSettingsProvider();
          final assistants = _StartupAssistantProvider();

          final service = _StartupControlledChatService({
            'conv-a': [_message('conv-a', 0)],
            'conv-b': [_message('conv-b', 0)],
          });
          final controller = await pumpHarness(
            tester,
            service,
            settingsProvider: settings,
            assistantProvider: assistants,
            isAndroidOverride: true,
          );

          final initFuture = controller.initChat();
          for (var i = 0; i < 40 && service.pageRequests.isEmpty; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(service.pageRequests, hasLength(1));
          service.completePage(
            service.pageRequests.single,
            service.messagesOf('conv-a'),
            startIndex: 0,
          );
          var initDone = false;
          unawaited(initFuture.whenComplete(() => initDone = true));
          for (var i = 0; i < 40 && !initDone; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(initDone, isTrue);
          await initFuture;
          expect(cancelled, isEmpty);

          for (
            var i = 0;
            i < 40 && controller.currentConversation?.id != 'conv-b';
            i++
          ) {
            for (final req in service.pageRequests) {
              if (!req.completer.isCompleted &&
                  req.conversationId == 'conv-b') {
                service.completePage(
                  req,
                  service.messagesOf('conv-b'),
                  startIndex: 0,
                );
              }
            }
            await tester.pump(const Duration(milliseconds: 100));
          }

          expect(controller.currentConversation?.id, 'conv-b');
          expect(cancelled, ['conv-b']);
          await tester.pumpWidget(const SizedBox());
          settings.dispose();
          assistants.dispose();
        });
      },
    );
  });
}

class _ControllerHarness extends StatefulWidget {
  const _ControllerHarness({
    required this.onCreated,
    this.timeline,
    this.isAndroidOverride,
  });

  final ValueChanged<HomePageController> onCreated;
  final Widget Function(HomePageController)? timeline;
  final bool? isAndroidOverride;

  @override
  State<_ControllerHarness> createState() => _ControllerHarnessState();
}

class _ControllerHarnessState extends State<_ControllerHarness>
    with TickerProviderStateMixin {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _inputBarKey = GlobalKey();
  final _inputFocus = FocusNode();
  final _inputController = TextEditingController();
  final _mediaController = ChatInputBarController();
  final _scrollController = ChatAutoFollowScrollController();
  late final HomePageController _controller;

  @override
  void initState() {
    super.initState();
    _controller = HomePageController(
      context: context,
      vsync: this,
      scaffoldKey: _scaffoldKey,
      inputBarKey: _inputBarKey,
      inputFocus: _inputFocus,
      inputController: _inputController,
      mediaController: _mediaController,
      scrollController: _scrollController,
      isAndroidOverride: widget.isAndroidOverride,
    );
    widget.onCreated(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    _inputFocus.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: _scaffoldKey,
    body: widget.timeline == null
        ? null
        : ListenableBuilder(
            listenable: _controller,
            builder: (_, _) => widget.timeline!(_controller),
          ),
  );
}
