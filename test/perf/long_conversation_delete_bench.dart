// Run with: flutter test test/perf/long_conversation_delete_bench.dart
// Times version lookup, persistence and publication of the visible window.
// For a single deletion, the app looks up version headers before confirmation.
// Dialogs, favorite counts, animation, painting and fixture setup are excluded.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_observer.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/home/controllers/home_page_controller.dart';
import 'package:Kelivo/features/home/controllers/scroll_controller.dart';
import 'package:Kelivo/features/home/widgets/chat_input_bar.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';
import '../support/business_test_harness.dart';
import '../support/claude_test_api.dart' show FakePathProviderPlatform;

String _medianMs(List<int> samples) {
  samples.sort();
  return (samples[samples.length ~/ 2] / 1000).toStringAsFixed(2);
}

void main() {
  for (final count in [1000, 10000, 50000, 100000]) {
    testWidgets('delete from a conversation of $count messages', (
      tester,
    ) async {
      final root = Directory.systemTemp.createTempSync('kelivo_delete_bench_');
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = FakePathProviderPlatform(root.path);
      SandboxPathResolver.debugSetDirs(
        docsDir: root.path,
        supportDir: root.path,
      );
      final file = File('${root.path}/chat.sqlite');
      final observer = ChatDatabaseObserver(maxSamplesPerOperation: 1);
      late ChatDatabaseRepository repo;
      late ChatService service;
      addTearDown(() async {
        await service.close();
        await repo.close();
        PathProviderPlatform.instance = paths;
        SandboxPathResolver.debugSetDirs();
        await root.delete(recursive: true);
      });
      await tester.runAsync(() async {
        final db = AppDatabase.open(file: file);
        repo = ChatDatabaseRepository(
          db,
          databaseFile: file,
          observer: observer,
        );
        service = ChatService(existingRepository: repo, safeLaunch: true);
        await repo.ensureReady();
        await db.transaction(() async {
          await db.customStatement(
            "INSERT INTO conversation_rows(id,title,created_at,updated_at) VALUES ('chat','Chat',0,0)",
          );
          await db.customStatement(
            '''
WITH RECURSIVE seq(i) AS (VALUES(0) UNION ALL SELECT i+1 FROM seq WHERE i+1<?)
INSERT INTO message_rows(id,conversation_id,role,timestamp,message_order)
SELECT 'm'||i,'chat',CASE i%2 WHEN 0 THEN 'user' ELSE 'assistant' END,i+1,i FROM seq
''',
            [count],
          );
          await db.customStatement('''
INSERT INTO message_part_rows(conversation_id,revision_id,ordinal,kind,payload,created_at,updated_at)
SELECT conversation_id,id,0,'text','Message '||message_order,timestamp,timestamp FROM message_rows
''');
        });
        await service.init();
      });
      final focus = FocusNode();
      final input = TextEditingController();
      final scroll = ChatAutoFollowScrollController();
      final contextKey = GlobalKey();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ChatService>.value(value: service),
            ChangeNotifierProvider(
              create: (_) => SettingsProvider(createBusinessTestPreferences()),
            ),
          ],
          child: MaterialApp(home: SizedBox(key: contextKey)),
        ),
      );
      final controller = (await tester.runAsync(
        () async => HomePageController(
          context: contextKey.currentContext!,
          vsync: tester,
          scaffoldKey: GlobalKey<ScaffoldState>(),
          inputBarKey: GlobalKey(),
          inputFocus: focus,
          inputController: input,
          mediaController: ChatInputBarController(),
          scrollController: scroll,
        ),
      ))!;
      try {
        await tester.runAsync(() async {
          await controller.chatController.setCurrentConversationAndLoad(
            service.getConversation('chat'),
          );
          for (final batch in [false, true]) {
            int orderReads() =>
                observer
                    .snapshot()
                    .operations[ChatDatabaseOperation.queryMessageIds]
                    ?.totalCount ??
                0;
            final initialOrderReads = orderReads();
            final times = <int>[];
            final databaseTimes = <int>[];
            for (var i = 0; i < 8; i++) {
              final messages = controller.messages;
              final target = messages.lastWhere((m) => m.role == 'assistant');
              final size = messages.length;
              if (batch) {
                controller.startMessageSelection(
                  messageIndex: messages.indexOf(target),
                  messageList: messages,
                );
              }
              final clock = Stopwatch()..start();
              if (batch) {
                await controller.deleteSelectedMessages(
                  deleteAllVersions: false,
                );
              } else {
                final versions = await service.loadMessageVersionHeaders(
                  'chat',
                  [target.groupId ?? target.id],
                );
                final context = await service.loadContextMutationState('chat');
                await controller.debugViewModel.deleteMessageVersions(
                  message: target,
                  versionsBefore: versions,
                  deletedMessageIds: {target.id},
                  expectedContextState: context.revision,
                );
              }
              clock.stop();
              if (controller.messages.length != size - (batch ? 2 : 1)) {
                throw StateError('Deletion did not update the visible window');
              }
              if (i > 0) {
                times.add(clock.elapsedMicroseconds);
                databaseTimes.add(
                  observer
                      .snapshot()
                      .operations[ChatDatabaseOperation.commandDeleteMessages]!
                      .p50Micros,
                );
              }
            }
            // ignore: avoid_print
            print(
              'history=$count delete=${batch ? 'pair' : 'single'} '
              'controllerMedianMs=${_medianMs(times)} databaseMedianMs=${_medianMs(databaseTimes)} '
              'fullOrderReads=${orderReads() - initialOrderReads}',
            );
          }
          final original = controller.messages.lastWhere(
            (m) => m.role == 'assistant',
          );
          final edited = (await service.appendMessageVersion(
            messageId: original.id,
            content: 'Edited reply',
          ))!;
          await controller.chatController.setCurrentConversationAndLoad(
            service.getConversation('chat'),
          );
          final versionTimes = <int>[];
          for (var i = 0; i < 8; i++) {
            final target = i.isEven ? original : edited;
            final clock = Stopwatch()..start();
            await controller.setSelectedVersion(original.id, target.version);
            clock.stop();
            if (!controller.messages.any(
              (m) => m.id == target.id && m.content == target.content,
            )) {
              throw StateError(
                'Version switch did not update the visible message',
              );
            }
            if (i > 0) versionTimes.add(clock.elapsedMicroseconds);
          }
          // ignore: avoid_print
          print(
            'history=$count switchVersionMedianMs=${_medianMs(versionTimes)}',
          );
        });
      } finally {
        controller.dispose();
        input.dispose();
        focus.dispose();
        scroll.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
