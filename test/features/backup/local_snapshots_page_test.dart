import 'dart:io';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/quote_ref.dart';
import 'package:Kelivo/core/providers/local_snapshot_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/backup/backup_cancel_token.dart';
import 'package:Kelivo/core/services/backup/backup_task_progress.dart';
import 'package:Kelivo/core/services/backup/local_copy_catalog.dart';
import 'package:Kelivo/core/services/backup/local_copy_preview.dart';
import 'package:Kelivo/core/services/backup/local_snapshot_settings.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/backup/pages/local_snapshots_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_tile_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/business_test_harness.dart';

class _CopiesProvider extends LocalSnapshotProvider {
  _CopiesProvider(Directory root, BusinessTestHarness business, this.entries)
    : super(
        appDataDirectory: root,
        chatService: ChatService(),
        businessRepository: business.repository,
        businessPreferences: business.preferences,
        autoLoad: false,
      );

  final List<LocalCopy> entries;
  final List<LocalCopy> deleted = [];
  final preview = _Preview();
  final List<LocalCopy> opened = [];
  bool busy = false;

  void showBusyCopy(LocalCopy copy) {
    entries[0] = copy;
    busy = true;
    notifyListeners();
  }

  @override
  List<LocalCopy> get copies => entries;

  @override
  bool get working => busy;

  @override
  LocalSnapshotSettings get settings =>
      const LocalSnapshotSettings(enabled: false);

  @override
  Future<void> refresh() async {}

  @override
  Future<LocalCopyPreview> openPreview(
    LocalCopy copy, {
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    opened.add(copy);
    return preview;
  }

  @override
  Future<void> delete(LocalCopy copy) async {
    deleted.add(copy);
    entries.remove(copy);
    notifyListeners();
  }
}

class _Preview extends Fake implements LocalCopyPreview {
  bool closed = false;
  int messageCount = 1;
  bool failReadingNewest = false;
  final messageRequests = <String?>[];
  @override
  ChatDatabaseSnapshotInfo get info =>
      (schemaVersion: 1, conversationCount: 2, messageCount: messageCount);
  @override
  Future<PreviewPage<PreviewChat>> conversations(
    String query,
    int offset, {
    required String untitledTitle,
  }) async {
    return (
      items: [
        for (final title in ['旅行清单', '工作安排'])
          if (title.contains(query))
            (
              id: title,
              title: title,
              updatedAt: DateTime(2026, 11, 28),
              excerpt: '首条提问',
            ),
      ],
      hasMore: false,
    );
  }

  @override
  Future<PreviewPage<PreviewMessage>> messages(
    String chatId,
    String? before,
  ) async {
    messageRequests.add(before);
    if (before == null && failReadingNewest) {
      throw const FormatException('preview_test');
    }
    final start = before == null ? 0 : int.parse(before) + 1;
    final end = (start + 40).clamp(0, messageCount);
    return (
      items: [
        for (var i = start; i < end; i++)
          (
            id: '$i',
            role: 'assistant',
            time: DateTime(2026, 11, 28),
            quoteTexts: ['原话'],
            parts: i == 0
                ? [
                    (kind: 'text', text: '副本中'),
                    (kind: 'text', text: '的答复$quotePlaceholder'),
                  ]
                : [(kind: 'text', text: '历史消息 $i')],
          ),
      ],
      hasMore: end < messageCount,
    );
  }

  @override
  Future<void> close() async => closed = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late BusinessTestHarness business;
  late SettingsProvider settings;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('local_snapshots_page_');
    business = await createBusinessTestHarness();
    settings = SettingsProvider(business.preferences);
    await settings.loaded;
    addTearDown(settings.dispose);
  });
  tearDown(() => root.delete(recursive: true));

  LocalCopy retained({required bool canDelete}) => LocalCopy(
    kind: LocalCopyKind.displaced,
    id: 'retained',
    file: File('${root.path}/Documents/kelivo.db'),
    createdAt: DateTime(2026, 10, 28),
    bytes: 1700000000,
    discovered: true,
    canDelete: canDelete,
  );

  Future<AppLocalizations> pump(WidgetTester tester, _CopiesProvider vm) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<LocalSnapshotProvider>.value(value: vm),
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ],
        child: MaterialApp(
          theme: ThemeData(
            platform: tester.view.physicalSize.width < 900
                ? TargetPlatform.iOS
                : TargetPlatform.macOS,
          ),
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const LocalSnapshotsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(
      tester.element(find.byType(LocalSnapshotsPage)),
    )!;
  }

  for (final width in [390.0, 1000.0]) {
    testWidgets(
      'browse a copy without counts, find a chat and read it at width $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final copy = retained(canDelete: false);
        final vm = _CopiesProvider(root, business, [copy]);
        addTearDown(vm.dispose);
        final l10n = await pump(tester, vm);
        final view = find.text(l10n.localSnapshotViewChats);
        await tester.ensureVisible(view);
        await tester.tap(view);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();
        expect(vm.opened, [copy]);
        expect(find.text('工作安排'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '旅行');
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(find.text('工作安排'), findsNothing);
        await tester.tap(find.text('旅行清单'));
        await tester.pumpAndSettle();
        final marker = l10n.selectionQuoteMarker(1);
        final body = '> $marker 原话\n\n副本中的答复$marker';
        expect(find.text(body), findsOneWidget);
        expect(vm.preview.closed, isFalse);
        tester.view.physicalSize = Size(width < 900 ? 1000 : 390, 1100);
        await tester.pumpAndSettle();
        expect(find.text(body), findsOneWidget);
        expect(
          find.byType(TextField),
          width < 900 ? findsOneWidget : findsNothing,
        );
        tester.view.physicalSize = Size(width, 1100);
        await tester.pumpAndSettle();
        expect(find.text(body), findsOneWidget);
        expect(
          find.byType(TextField),
          width < 900 ? findsNothing : findsOneWidget,
        );
        if (width < 900) {
          await tester.timedDragFrom(
            const Offset(2, 320),
            const Offset(320, 0),
            const Duration(milliseconds: 350),
          );
          await tester.pumpAndSettle();
          expect(find.text(body), findsNothing);
          expect(find.text('旅行清单'), findsOneWidget);
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(vm.preview.closed, isTrue);
        expect(find.text(l10n.localSnapshotRestoreAll), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('retained deletion requires confirmation at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final copy = retained(canDelete: true);
      final vm = _CopiesProvider(root, business, [copy]);
      addTearDown(vm.dispose);
      final l10n = await pump(tester, vm);
      final delete = find.text(l10n.localSnapshotActionDelete);
      await tester.ensureVisible(delete);
      await tester.tap(delete);
      await tester.pumpAndSettle();

      expect(find.text(l10n.localSnapshotDeleteTitle), findsOneWidget);
      expect(
        find.textContaining(l10n.localSnapshotDeleteLastWarning),
        findsOneWidget,
      );
      expect(vm.deleted, isEmpty);
      await tester.tap(find.text(l10n.backupPageCancel));
      await tester.pumpAndSettle();
      expect(vm.deleted, isEmpty);
      expect(find.text(copy.file.path), findsOneWidget);

      await tester.tap(delete);
      await tester.pumpAndSettle();
      await tester.tap(delete.last);
      await tester.pumpAndSettle();
      expect(vm.deleted, [copy]);
      expect(find.text(copy.file.path), findsNothing);
      expect(tester.takeException(), isNull);
      // Let the success toast finish before disposing its navigator.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'long transcript keeps its position across layouts and reloads evicted pages when revisited',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final vm = _CopiesProvider(root, business, [retained(canDelete: false)]);
      vm.preview.messageCount = 200;
      addTearDown(vm.dispose);
      final l10n = await pump(tester, vm);
      final view = find.text(l10n.localSnapshotViewChats);
      await tester.ensureVisible(view);
      await tester.tap(view);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      await tester.tap(find.text('旅行清单'));
      await tester.pumpAndSettle();
      ScrollPosition position() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byWidgetPredicate(
                    (w) => w is BoxScrollView && w.reverse,
                  ),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      for (var i = 0; i < 4; i++) {
        position().jumpTo(position().maxScrollExtent);
        await tester.pumpAndSettle();
      }
      const forward = [null, '39', '79', '119', '159'];
      expect(vm.preview.messageRequests, forward);
      position().jumpTo(position().pixels - 120);
      await tester.pumpAndSettle();
      final offset = position().pixels;
      expect(offset, greaterThan(2000));
      for (final width in [390.0, 1000.0]) {
        tester.view.physicalSize = Size(width, 740);
        await tester.pumpAndSettle();
        expect(position().pixels, closeTo(offset, 1));
        expect(vm.preview.messageRequests, forward);
        expect(tester.takeException(), isNull);
      }
      vm.preview.failReadingNewest = true;
      position().jumpTo(0);
      await tester.pumpAndSettle();
      final retry = find.text(l10n.retry);
      expect(retry, findsOneWidget);
      expect(vm.preview.messageRequests, [...forward, null]);
      vm.preview.failReadingNewest = false;
      await tester.tap(retry);
      await tester.pumpAndSettle();
      final marker = l10n.selectionQuoteMarker(1);
      expect(find.text('> $marker 原话\n\n副本中的答复$marker'), findsOneWidget);
      expect(vm.preview.messageRequests, [...forward, null, null]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('unverified copies hide delete and busy copies disable actions', (
    tester,
  ) async {
    final vm = _CopiesProvider(root, business, [retained(canDelete: false)]);
    addTearDown(vm.dispose);
    final l10n = await pump(tester, vm);
    expect(find.text(l10n.localSnapshotActionDelete), findsNothing);
    vm.showBusyCopy(retained(canDelete: true));
    await tester.pump();
    for (final label in [
      l10n.localSnapshotRestoreAll,
      l10n.localSnapshotActionExport,
      l10n.localSnapshotActionDelete,
    ]) {
      final button = tester.widget<IosTileButton>(
        find.widgetWithText(IosTileButton, label),
      );
      expect(button.enabled, isFalse);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
