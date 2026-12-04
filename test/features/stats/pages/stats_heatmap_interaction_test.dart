import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/usage_ledger_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/models/usage_event.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/stats/models/stats_models.dart';
import 'package:Kelivo/features/stats/pages/stats_page.dart';
import 'package:Kelivo/features/stats/widgets/stats_heatmap.dart';
import 'package:Kelivo/features/stats/widgets/stats_segmented.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

import '../../../support/business_test_harness.dart';

class _LedgerChatService extends ChatService {
  _LedgerChatService(this.ledger);

  final UsageLedgerRepository ledger;

  @override
  Future<UsageLedgerRepository> usageLedger() async => ledger;
}

void main() {
  late UsageLedgerRepository ledger;
  late SettingsProvider settings;
  late AssistantProvider assistants;
  late DateTime today;
  late DateTime past;

  setUp(() async {
    final harness = await createBusinessTestHarness();
    settings = SettingsProvider(harness.preferences);
    assistants = AssistantProvider(preferences: harness.preferences);
    await Future.wait([settings.loaded, assistants.loaded]);
    addTearDown(settings.dispose);
    addTearDown(assistants.dispose);
    final repository = ChatDatabaseRepository(harness.database);
    ledger = repository.usageLedger;
    today = DateUtils.dateOnly(DateTime.now());
    past = StatsDateRange.addCalendarDays(today, -240);
    await repository.putMigrationBatch(
      conversations: [
        Conversation(id: 'c1', title: 'Chat', createdAt: past, updatedAt: past),
      ],
      messages: [
        (
          message: ChatMessage(
            role: 'user',
            content: 'Hello',
            timestamp: past,
            conversationId: 'c1',
          ),
          messageOrder: 0,
        ),
      ],
      toolEventsByMessageId: const {},
      geminiSignaturesByMessageId: const {},
    );
    await ledger.insertAll([
      for (final (date, model, cost) in [
        (past, 'historical-model', 2500000),
        (today, 'recent-model', 1000000),
      ])
        UsageEvent(
          timestamp: date,
          purpose: UsagePurpose.chat,
          providerId: 'p1',
          modelId: model,
          usage: const TokenUsage(promptTokens: 12000, completionTokens: 345),
          costMicros: cost,
          currency: 'USD',
        ),
    ]);
  });

  Future<void> openStats(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: assistants),
          ChangeNotifierProvider<ChatService>(
            create: (_) => _LedgerChatService(ledger),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: width < 820
              ? const StatsPage()
              : const Scaffold(body: StatsPage(showAppBar: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder cell(DateTime day) => find.byKey(
    ValueKey('stats-heatmap-day-${day.year}-${day.month}-${day.day}'),
  );

  Finder details(WidgetTester tester) {
    final date = MaterialLocalizations.of(
      tester.element(cell(past)),
    ).formatFullDate(past);
    return find.text(
      '$date\nMessages: 1\nTokens: 12,345\nCost: \$2.50',
      findRichText: true,
    );
  }

  String? totalCost(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('stats-cost-total'))).data;

  testWidgets('hover shows all daily totals without applying a date filter', (
    tester,
  ) async {
    await openStats(tester, 1200);
    final metrics = find.byType(StatsSegmented<StatsHeatMetric>);
    await tester.tap(
      find.descendant(of: metrics, matching: find.text('Tokens')),
    );
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final tooltips = find.descendant(
      of: find.byType(StatsHeatmap),
      matching: find.byType(Tooltip),
    );
    expect(tooltips, findsNothing);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(cell(past)));
    await tester.pumpAndSettle();
    expect(details(tester), findsOneWidget);
    expect(tooltips, findsOneWidget);
    expect(totalCost(tester), r'$1.00');
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(details(tester), findsNothing);
    expect(tooltips, findsNothing);
    await tester.tap(cell(past));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(
      find.text(past.toIso8601String().split('T').first),
      findsNWidgets(2),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('a system-cancelled long press dismisses the day details', (
    tester,
  ) async {
    await openStats(tester, 1200);
    final touch = await tester.startGesture(tester.getCenter(cell(past)));
    await tester.pump(kLongPressTimeout);
    await tester.pumpAndSettle();
    expect(details(tester), findsOneWidget);
    await touch.cancel();
    await tester.pumpAndSettle();
    expect(details(tester), findsNothing);
    expect(totalCost(tester), r'$1.00');
  });

  testWidgets(
    'long press inspects and tap filters both tabs at the same scroll position',
    (tester) async {
      await openStats(tester, 390);
      expect(cell(today).hitTestable(), findsOneWidget);
      expect(cell(past).hitTestable(), findsNothing);
      final scroll = find.descendant(
        of: find.byType(StatsHeatmap),
        matching: find.byType(SingleChildScrollView),
      );
      await tester.drag(scroll, const Offset(340, 0));
      await tester.pumpAndSettle();
      expect(cell(past).hitTestable(), findsOneWidget);
      final before = tester.getCenter(cell(past)).dx;

      await tester.longPress(cell(past));
      await tester.pumpAndSettle();
      expect(details(tester), findsOneWidget);
      expect(totalCost(tester), r'$1.00');

      await tester.tap(cell(past));
      await tester.pumpAndSettle();
      expect(totalCost(tester), r'$2.50');
      expect(tester.widget<Semantics>(cell(past)).properties.selected, isTrue);
      expect(tester.getCenter(cell(past)).dx, before);

      await tester.tap(find.text('Requests').first);
      await tester.pumpAndSettle();
      expect(find.text('historical-model'), findsOneWidget);
      expect(find.text('recent-model'), findsNothing);

      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      expect(tester.getCenter(cell(past)).dx, before);
      final emptyDay = StatsDateRange.addCalendarDays(past, 1);
      await tester.tap(cell(emptyDay));
      await tester.pumpAndSettle();
      expect(find.text('No usage recorded'), findsOneWidget);
      expect(find.byType(StatsHeatmap), findsOneWidget);
      await tester.tap(find.text('7 Days'));
      await tester.pumpAndSettle();
      expect(totalCost(tester), r'$1.00');
      expect(
        tester.widget<Semantics>(cell(emptyDay)).properties.selected,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
