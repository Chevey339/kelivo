import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/message_favorites_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/message_favorites_provider.dart';
import 'package:Kelivo/desktop/hotkeys/chat_action_bus.dart';
import 'package:Kelivo/desktop/message_favorites_dialog.dart';
import 'package:Kelivo/features/chat/widgets/message_more_sheet.dart';
import 'package:Kelivo/features/favorites/message_favorite_actions.dart';
import 'package:Kelivo/features/favorites/pages/message_favorites_page.dart';
import 'package:Kelivo/features/favorites/widgets/message_favorite_star.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/utils/safe_resize_image.dart';

import '../../support/business_test_harness.dart';

final _day = DateTime(2026, 11, 28, 9);
const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==';

class _Fixture {
  late final AppDatabase database;
  late final ChatDatabaseRepository repository;
  late final MessageFavoritesProvider favorites;
  late final AssistantProvider assistants;
  late final File cover;

  static Future<_Fixture> open(
    WidgetTester tester, {
    List<String> starred = const ['a1b', 'b1', 'c1'],
  }) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final fixture = _Fixture();
    await tester.runAsync(() async {
      fixture.database = AppDatabase(
        NativeDatabase.memory(setup: AppDatabase.installSearchFunctions),
      );
      final repository = fixture.repository = ChatDatabaseRepository(
        fixture.database,
      );
      await repository.ensureReady();
      ChatMessage message(
        String id,
        String conversationId,
        String content, {
        String role = 'assistant',
        String? groupId,
        int version = 0,
      }) => ChatMessage(
        id: id,
        role: role,
        content: content,
        conversationId: conversationId,
        timestamp: _day,
        groupId: groupId,
        version: version,
      );
      Future<void> put(String id, String title, List<ChatMessage> messages) =>
          repository.putMigrationBatch(
            conversations: [
              Conversation(
                id: id,
                title: title,
                createdAt: _day,
                updatedAt: _day,
                messageIds: [for (final message in messages) message.id],
              ),
            ],
            messages: [
              for (final (index, message) in messages.indexed)
                (message: message, messageOrder: index),
            ],
            toolEventsByMessageId: const {},
            geminiSignaturesByMessageId: const {},
          );
      await put('a', 'Linear algebra', [
        message('u1', 'a', 'What is an eigenvector?', role: 'user'),
        message('a1', 'a', 'First attempt.', groupId: 'a1'),
        message(
          'a1b',
          'a',
          'A **direction** the matrix only stretches.',
          groupId: 'a1',
          version: 1,
        ),
      ]);
      await put('b', 'Compose file', [
        message('u2', 'b', 'Postgres with pgvector', role: 'user'),
        message('b1', 'b', 'Use the pgvector image.'),
      ]);
      await put('c', 'Untitled trip', [
        message('c1', 'c', 'Day one: Asakusa.'),
      ]);
      final directory = Directory.systemTemp.createTempSync('favorites_');
      addTearDown(() => directory.deleteSync(recursive: true));
      fixture.cover = File('${directory.path}/cover.png')
        ..writeAsBytesSync(base64Decode(_onePixelPng));
      await put('d', 'Weekly report', [
        ChatMessage(
          id: 'd1',
          role: 'assistant',
          parts: [
            const TextPart('Two covers.'),
            ImagePart(uri: fixture.cover.path),
            const ImagePart(uri: '/missing/cover.png'),
          ],
          conversationId: 'd',
          timestamp: _day,
        ),
      ]);
      for (final (index, id) in starred.indexed) {
        await repository.favorites.add(
          id,
          at: _day.add(Duration(minutes: index)),
        );
      }
      fixture.assistants = AssistantProvider(
        preferences: createBusinessTestPreferences(),
      );
      await fixture.assistants.loaded;
    });
    fixture.favorites = MessageFavoritesProvider(fixture.repository.favorites);
    addTearDown(() async {
      fixture.favorites.dispose();
      fixture.assistants.dispose();
      await fixture.database.close();
    });
    return fixture;
  }

  /// Lets the database answer and the widgets that listen to it rebuild.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Widget app(Widget home) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: favorites),
      ChangeNotifierProvider.value(value: assistants),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (_, child) => AppSnackBarOverlay(child: child!),
      home: home,
    ),
  );
}

class _DelayedPages extends MessageFavoritesProvider {
  _DelayedPages(super.repository);

  final replies = List.generate(
    65,
    (i) => MessageFavorite(
      messageId: 'm$i',
      conversationId: 'c',
      conversationTitle: 'Chat $i',
      assistantId: null,
      favoritedAt: _day.subtract(Duration(minutes: i)),
      versionIndex: 0,
      versionCount: 1,
      question: null,
      excerpt: 'Reply $i',
      imageUri: null,
    ),
  );
  final pending = <Completer<void>>[];

  @override
  Future<List<MessageFavorite>> page({
    MessageFavorite? after,
    int limit = 30,
  }) async {
    final start = after == null ? 0 : replies.indexOf(after) + 1;
    final result = replies.skip(start).take(limit).toList();
    if (after != null) {
      final gate = Completer<void>();
      pending.add(gate);
      await gate.future;
    }
    return result;
  }

  void unstar(String id) {
    replies.removeWhere((reply) => reply.messageId == id);
    notifyListeners();
  }
}

/// Top to bottom, the question or conversation each row is titled with.
List<String> _titles(WidgetTester tester) {
  const known = [
    'What is an eigenvector?',
    'Postgres with pgvector',
    'Untitled trip',
  ];
  final found = [
    for (final title in known)
      if (find.text(title).evaluate().isNotEmpty) title,
  ];
  return found..sort(
    (a, b) => tester
        .getTopLeft(find.text(a))
        .dy
        .compareTo(tester.getTopLeft(find.text(b)).dy),
  );
}

void main() {
  final mobile = TargetPlatformVariant.only(TargetPlatform.android);
  final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('the page lists starred replies and returns to the one chosen', (
    tester,
  ) async {
    final fixture = await _Fixture.open(tester);
    final opened = <ChatNavigationAction>[];
    final navigation = ChatActionBus.instance.navigationStream.listen(
      opened.add,
    );
    addTearDown(navigation.cancel);
    await tester.pumpWidget(
      fixture.app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openMessageFavorites(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await fixture.settle(tester);

    expect(find.byType(MessageFavoritesPage), findsOneWidget);
    // Newest star first; a reply without a question is named by its topic.
    expect(_titles(tester), [
      'Untitled trip',
      'Postgres with pgvector',
      'What is an eigenvector?',
    ]);
    expect(find.text('A direction the matrix only stretches.'), findsOneWidget);
    expect(find.text('Linear algebra'), findsOneWidget);
    expect(find.text('Version 2/2'), findsOneWidget);
    expect(find.text('Compose file'), findsOneWidget);
    expect(find.textContaining('Version 1'), findsNothing);

    await tester.tap(find.text('What is an eigenvector?'));
    await fixture.settle(tester);
    expect(find.byType(MessageFavoritesPage), findsNothing);
    final target = opened.single as OpenConversationMessage;
    expect((target.conversationId, target.messageId), ('a', 'a1b'));
    expect(target.selectVersion, isTrue);
  }, variant: mobile);

  testWidgets('removing a star from the list can be undone into its place', (
    tester,
  ) async {
    final fixture = await _Fixture.open(tester);
    await tester.pumpWidget(fixture.app(const MessageFavoritesPage()));
    await fixture.settle(tester);

    await tester.longPress(find.text('Postgres with pgvector'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unfavorite'));
    await fixture.settle(tester);

    expect(_titles(tester), ['Untitled trip', 'What is an eigenvector?']);
    expect(fixture.favorites.isFavorite('b1'), isFalse);
    expect(find.text('Removed from favorites'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await fixture.settle(tester);
    expect(_titles(tester), [
      'Untitled trip',
      'Postgres with pgvector',
      'What is an eigenvector?',
    ]);
    expect(fixture.favorites.isFavorite('b1'), isTrue);
  }, variant: mobile);

  testWidgets('a reply with a picture shows the first one that still exists', (
    tester,
  ) async {
    final fixture = await _Fixture.open(tester, starred: const ['d1', 'b1']);
    await tester.pumpWidget(fixture.app(const MessageFavoritesPage()));
    await fixture.settle(tester);
    final thumbnail = tester.widget<Image>(find.byType(Image));
    final provider = thumbnail.image as SafeResizeImage;
    expect((provider.imageProvider as FileImage).file.path, fixture.cover.path);
    expect((thumbnail.width, thumbnail.height), (57, 57));
    // Decoded at the size it is shown, not at the size of the picture.
    final pixels = (57 * tester.view.devicePixelRatio).round();
    expect((provider.width, provider.height), (pixels, pixels));
  }, variant: mobile);

  testWidgets('a delayed next page preserves a completed removal', (
    tester,
  ) async {
    final fixture = await _Fixture.open(tester, starred: []);
    final pages = _DelayedPages(fixture.repository.favorites);
    addTearDown(pages.dispose);
    await tester.pumpWidget(
      fixture.app(
        ChangeNotifierProvider<MessageFavoritesProvider>.value(
          value: pages,
          child: const MessageFavoritesPage(),
        ),
      ),
    );
    await fixture.settle(tester);
    ListView list() => tester.widget<ListView>(find.byType(ListView));
    final scroll = list().controller!;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(pages.pending, hasLength(1));

    pages.unstar('m29');
    await tester.pump();
    await tester.pump();
    scroll.jumpTo(scroll.position.maxScrollExtent - 1);
    await tester.pump();
    expect(pages.pending, hasLength(2));
    await tester.pumpAndSettle();
    expect(find.text('Reply 29'), findsNothing);
    final before = list().childrenDelegate.estimatedChildCount!;

    for (final request in pages.pending) {
      request.complete();
    }
    await tester.pumpAndSettle();
    expect(list().childrenDelegate.estimatedChildCount, before + 30);
    expect(find.text('Reply 29'), findsNothing);
  }, variant: mobile);

  testWidgets('an empty list shows where favorites come from', (tester) async {
    final fixture = await _Fixture.open(tester, starred: const []);
    await tester.pumpWidget(fixture.app(const MessageFavoritesPage()));
    await fixture.settle(tester);
    expect(find.text('No favorites yet'), findsOneWidget);
    expect(find.textContaining('choose Favorite'), findsOneWidget);
  }, variant: mobile);

  testWidgets('the desktop panel is driven from the keyboard', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = await _Fixture.open(tester);
    MessageFavorite? chosen;
    await tester.pumpWidget(
      fixture.app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  chosen = await showMessageFavoritesDialog(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await fixture.settle(tester);
    expect(find.text('3 replies'), findsOneWidget);
    expect(find.text('Open in chat'), findsOneWidget);

    // The first row is selected; Backspace removes its star and the
    // selection lands on the row that took its place.
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await fixture.settle(tester);
    expect(_titles(tester), [
      'Postgres with pgvector',
      'What is an eigenvector?',
    ]);
    expect(find.text('2 replies'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await fixture.settle(tester);
    expect(chosen?.messageId, 'a1b');
    expect(find.text('Open in chat'), findsNothing);
    // The toast for the removed star outlives the panel.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }, variant: desktop);

  testWidgets('a reply shows its star only while it is starred', (
    tester,
  ) async {
    final fixture = await _Fixture.open(tester, starred: const []);
    await tester.pumpWidget(
      fixture.app(
        Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => toggleMessageFavorite(context, 'a1'),
                  child: const Text('toggle'),
                ),
                MessageFavoriteStar(
                  messageId: 'a1',
                  onTap: () => toggleMessageFavorite(context, 'a1'),
                ),
                // Another version of the same reply is starred on its own.
                MessageFavoriteStar(messageId: 'a1b', onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    await fixture.settle(tester);
    expect(find.byTooltip('Unfavorite'), findsNothing);

    await tester.tap(find.text('toggle'));
    await fixture.settle(tester);
    expect(find.byTooltip('Unfavorite'), findsOneWidget);
    expect(find.text('Added to favorites'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);

    await tester.tap(find.byTooltip('Unfavorite'));
    await fixture.settle(tester);
    expect(find.byTooltip('Unfavorite'), findsNothing);
    expect(find.text('Removed from favorites'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }, variant: mobile);

  testWidgets('deleting starred versions says what happens to the stars', (
    tester,
  ) async {
    final fixture = await _Fixture.open(tester);
    await fixture.settle(tester);
    late BuildContext context;
    await tester.pumpWidget(
      fixture.app(
        Builder(
          builder: (value) {
            context = value;
            return const Scaffold();
          },
        ),
      ),
    );
    final starred = await fixture.favorites.countAmong({'a1', 'a1b'});
    expect(starred, 1);
    expect(await fixture.favorites.countInConversations(['a', 'b']), 2);

    unawaited(
      confirmMessageVersionDeletion(
        context,
        MessageVersionDeleteScope.all,
        2,
        favorites: starred,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1 favorited reply'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    unawaited(
      confirmMessageVersionDeletion(
        context,
        MessageVersionDeleteScope.current,
        1,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('favorited'), findsNothing);
  }, variant: mobile);
}
