import '../../../support/business_test_harness.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/usage_ledger_repository.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/models/context_price_tier.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/utils/model_cost.dart';
import 'package:Kelivo/features/chat/models/message_token_usage.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/chat/widgets/token_detail_popup.dart';
import 'package:Kelivo/features/chat/widgets/token_display_widget.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

class _PricedSettings extends SettingsProvider {
  _PricedSettings() : super(createBusinessTestPreferences());

  @override
  ProviderConfig getProviderConfig(String key, {String? defaultName}) {
    return ProviderConfig(
      id: key,
      enabled: true,
      name: key,
      apiKey: '',
      baseUrl: 'https://api.example.com/v1',
      modelOverrides: {
        'flat': const ModelSpecOverride(
          pricing: ModelPricing.perRequest(.5, currency: 'CNY'),
        ).toJson(),
        'tiered': const ModelSpecOverride(
          pricing: ModelPricing(
            input: 1,
            output: 5,
            tiers: [
              ContextPriceTier(
                threshold: 100000,
                input: 5,
                output: 25,
                cacheRead: .5,
              ),
            ],
          ),
        ).toJson(),
        'priced-model': const ModelSpecOverride(
          contextWindow: 200000,
          pricing: ModelPricing(input: 1, output: 5, currency: 'USD'),
        ).toJson(),
      },
    );
  }
}

class _PopupLedger extends Fake implements UsageLedgerRepository {
  final reads = <String>[];
  int backfills = 0;

  @override
  Future<void> priceBackfillOnce(UsagePriceLookup priceOf) async {
    backfills++;
  }

  @override
  Future<ConversationUsage> conversationUsage(
    String id, {
    bool includeTokens = true,
    UsageCurrency? currency,
  }) async {
    reads.add(id);
    return (
      tokens: includeTokens && id != 'empty'
          ? const TokenUsage(
              promptTokens: 240000,
              completionTokens: 46540,
              cachedTokens: 198000,
            )
          : null,
      cost: (
        micros: currency == null ? null : reads.length * 250000,
        partial: id == 'partly-priced',
      ),
    );
  }
}

class _ChatWithPopupLedger extends ChatService {
  final ledger = _PopupLedger();

  @override
  Conversation? getConversation(String id) => id == 'subtask'
      ? Conversation(
          id: id,
          title: 'Subtask',
          extras: const {
            'subagent': {'parent': 'displayed-topic'},
          },
        )
      : null;

  @override
  Future<UsageLedgerRepository> usageLedger() async => ledger;

  @override
  bool isTemporaryConversation(String? id) => id == 'temporary';
}

Widget _harness({
  required Widget child,
  SettingsProvider? settings,
  double textScale = 1,
  EdgeInsets? padding,
  EdgeInsets? viewInsets,
}) {
  return ChangeNotifierProvider<SettingsProvider>.value(
    value: settings ?? SettingsProvider(createBusinessTestPreferences()),
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          padding: padding,
          viewInsets: viewInsets,
        ),
        child: child!,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

const _fullStats = TokenDisplayWidget(
  data: MessageTokenUsage(
    turn: TokenUsage(
      totalTokens: 3000,
      promptTokens: 1000,
      completionTokens: 2000,
      cachedTokens: 100,
      reasoningTokens: 500,
      cacheWriteTokens: 100,
    ),
    requests: 1,
    durationMs: 5000,
    firstResponseMs: 500,
    firstTokenMs: 1250,
    providerId: 'openai',
    modelId: 'priced-model',
  ),
);

Future<void> _pumpChatTab(
  WidgetTester tester,
  SettingsProvider settings, {
  required bool visible,
}) => tester.pumpWidget(
  _harness(
    settings: settings,
    child: IndexedStack(
      index: visible ? 0 : 1,
      children: [
        TickerMode(
          enabled: visible,
          child: const Center(child: _fullStats),
        ),
        const SizedBox.expand(),
      ],
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'conversation totals are fetched only on opt-in and once per opening',
    (tester) async {
      final settings = _PricedSettings();
      await settings.loaded;
      final chat = _ChatWithPopupLedger();
      await tester.pumpWidget(
        ChangeNotifierProvider<ChatService>.value(
          value: chat,
          child: _harness(
            settings: settings,
            child: const Center(
              child: TokenDisplayWidget(
                data: MessageTokenUsage(
                  conversationId: 'displayed-topic',
                  turn: TokenUsage(promptTokens: 12, totalTokens: 12),
                ),
              ),
            ),
          ),
        ),
      );
      final trigger = find.byType(TokenDisplayWidget);
      final desktop = defaultTargetPlatform == TargetPlatform.macOS;
      final mouse = desktop
          ? await tester.createGesture(kind: PointerDeviceKind.mouse)
          : null;
      await mouse?.addPointer(location: Offset.zero);
      Future<void> open() async {
        if (mouse == null) {
          await tester.tap(trigger);
        } else {
          await mouse.moveTo(tester.getCenter(trigger));
          await tester.pump(const Duration(milliseconds: 220));
        }
        await tester.pumpAndSettle();
        expect(find.byType(TokenDetailPopup), findsOneWidget);
      }

      Future<void> close() async {
        if (mouse == null) {
          await tester.tapAt(const Offset(5, 5));
        } else {
          await mouse.moveTo(Offset.zero);
          await tester.pump(const Duration(milliseconds: 300));
        }
        await tester.pumpAndSettle();
        expect(find.byType(TokenDetailPopup), findsNothing);
      }

      await open();
      expect(chat.ledger.reads, isEmpty);
      await close();
      await settings.setShowConversationCost(true);
      await tester.pumpAndSettle();
      expect(chat.ledger.reads, isEmpty);
      await open();
      expect(settings.showConversationCost, isTrue);
      expect(find.text('Conversation total'), findsOneWidget);
      expect(find.text('Conversation totals'), findsNothing);
      expect(chat.ledger.reads, ['displayed-topic']);
      expect(find.text(r'$0.25'), findsOneWidget);
      await close();
      await open();
      expect(find.text(r'$0.5'), findsOneWidget);
      expect(chat.ledger.reads, ['displayed-topic', 'displayed-topic']);
      await close();
      await settings.setShowConversationTokens(true);
      await tester.pumpAndSettle();
      expect(chat.ledger.reads, hasLength(2));
      await open();
      expect(find.text('Conversation totals'), findsOneWidget);
      expect(find.text('286,540'), findsOneWidget);
      expect(find.text(r'$0.75'), findsOneWidget);
      expect(chat.ledger.reads, hasLength(3));
      await mouse?.removePointer();
      await tester.pumpWidget(const SizedBox());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }),
  );

  testWidgets('conversation tokens stay fixed across scopes without pricing', (
    tester,
  ) async {
    final settings = _PricedSettings();
    addTearDown(settings.dispose);
    await settings.loaded;
    await settings.setShowConversationTokens(true);
    final chat = _ChatWithPopupLedger();
    Future<void> show(String id) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<ChatService>.value(
          value: chat,
          child: _harness(
            settings: settings,
            child: TokenDetailPopup(
              data: MessageTokenUsage(
                conversationId: id,
                turn: const TokenUsage(promptTokens: 25),
                last: const TokenUsage(promptTokens: 10),
                requests: 2,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show('temporary');
    expect(find.text('Conversation totals'), findsNothing);
    expect(chat.ledger.reads, isEmpty);
    await show('empty');
    expect(find.text('—'), findsWidgets);
    await show('partly-priced');
    expect(find.text('10 tokens'), findsOneWidget);
    expect(find.text('286,540'), findsOneWidget);
    expect(find.text('240,000'), findsOneWidget);
    expect(find.text('46,540'), findsOneWidget);
    expect(find.text('82.5%'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
    await tester.tap(find.text('Whole turn'));
    await tester.pumpAndSettle();
    expect(find.text('25 tokens'), findsOneWidget);
    expect(find.text('286,540'), findsOneWidget);
    expect(chat.ledger.reads, ['empty', 'partly-priced']);
    expect(chat.ledger.backfills, 0);

    await settings.setShowConversationCost(true);
    await tester.pumpAndSettle();
    expect(find.text('Cost (priced only)'), findsOneWidget);
    expect(find.text(r'$0.75'), findsOneWidget);
    expect(find.text('286,540'), findsOneWidget);
    expect(chat.ledger.backfills, 1);

    await show('subtask');
    expect(chat.ledger.reads.last, 'displayed-topic');
    expect(find.text('286,540'), findsOneWidget);
  });

  for (final top in [32.0, 830.0]) {
    testWidgets(
      'stationary mouse keeps its click cursor as the usage popup opens at $top',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(800, 900);
        addTearDown(tester.view.reset);
        final settings = _PricedSettings();
        addTearDown(settings.dispose);
        await tester.pumpWidget(
          _harness(
            settings: settings,
            child: Stack(
              children: [Positioned(top: top, right: 16, child: _fullStats)],
            ),
          ),
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        final footer = tester.getRect(find.byType(TokenDisplayWidget));
        // Hover the edge nearest the opening card on each side of the screen.
        final y = top < 450 ? footer.bottom - 1 : footer.top + 1;
        await mouse.moveTo(Offset(footer.center.dx, y));
        final tracker = tester.binding.mouseTracker;
        expect(tracker.debugDeviceActiveCursor(1), SystemMouseCursors.click);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(TokenDetailPopup), findsOneWidget);
        for (var frame = 0; frame < 14; frame++) {
          expect(
            tracker.debugDeviceActiveCursor(1),
            SystemMouseCursors.click,
            reason: 'The pointer stayed on the footer at frame $frame',
          );
          await tester.pump(const Duration(milliseconds: 16));
        }
        await mouse.moveTo(tester.getCenter(find.byType(TokenDetailPopup)));
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(TokenDetailPopup), findsOneWidget);
        await mouse.moveTo(Offset.zero);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(find.byType(TokenDetailPopup), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  }

  for (final dwellMs in [30, 190, 210]) {
    testWidgets(
      'click after ${dwellMs}ms of hover keeps the desktop popup open until dismissed',
      (tester) async {
        final settings = _PricedSettings();
        addTearDown(settings.dispose);
        await tester.pumpWidget(
          _harness(
            settings: settings,
            child: const Align(
              alignment: Alignment.bottomRight,
              child: _fullStats,
            ),
          ),
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        final footer = tester.getCenter(find.byType(TokenDisplayWidget));
        final popup = find.byType(TokenDetailPopup);
        Future<void> click(Offset point, {bool hold = false}) async {
          await mouse.down(point);
          if (hold) await tester.pump(const Duration(milliseconds: 20));
          await mouse.up();
          await tester.pump();
        }

        await mouse.moveTo(footer);
        await tester.pump(Duration(milliseconds: dwellMs));
        // At 190ms the hover opens between pointer down and up.
        await click(footer, hold: true);
        final fade = find
            .ancestor(of: popup, matching: find.byType(FadeTransition))
            .first;
        var lastOpacity = 0.0;
        for (var frame = 0; frame < 20; frame++) {
          expect(popup, findsOneWidget);
          final opacity = tester.widget<FadeTransition>(fade).opacity.value;
          expect(opacity, greaterThanOrEqualTo(lastOpacity));
          lastOpacity = opacity;
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(lastOpacity, 1);
        await mouse.moveTo(Offset.zero);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(popup, findsOneWidget);

        await mouse.moveTo(footer);
        await click(footer);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 350));
        expect(popup, findsNothing);

        // Leaving and hovering again should still work. An outside click
        // dismisses a pinned popup without waiting for the hover timeout.
        await mouse.moveTo(Offset.zero);
        await mouse.moveTo(footer);
        await tester.pump(const Duration(milliseconds: 201));
        await tester.pumpAndSettle();
        expect(popup, findsOneWidget);
        await click(footer);
        await mouse.moveTo(Offset.zero);
        await click(Offset.zero);
        await tester.pumpAndSettle();
        expect(popup, findsNothing);

        // A second rapid click dismisses before the original hover delay ends.
        await mouse.moveTo(footer);
        await click(footer);
        await tester.pump(const Duration(milliseconds: 32));
        await click(footer);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 350));
        expect(popup, findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  }

  for (final closing in [false, true]) {
    testWidgets(
      'leaving the desktop chat clears a ${closing ? 'closing' : 'pinned'} token popup',
      (tester) async {
        final settings = _PricedSettings();
        addTearDown(settings.dispose);
        final footer = find.byType(TokenDisplayWidget);
        final popup = find.byType(TokenDetailPopup, skipOffstage: false);
        await _pumpChatTab(tester, settings, visible: true);
        await tester.tap(footer);
        await tester.pumpAndSettle();
        expect(popup.hitTestable(), findsOneWidget);
        if (closing) {
          await tester.tapAt(const Offset(8, 8));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 45));
          expect(popup, findsOneWidget);
        }

        await _pumpChatTab(tester, settings, visible: false);
        await tester.pumpAndSettle();
        expect(popup, findsNothing);
        await _pumpChatTab(tester, settings, visible: true);
        expect(popup, findsNothing);
        await tester.tap(footer);
        await tester.pumpAndSettle();
        expect(popup.hitTestable(), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  testWidgets(
    'releasing a token click after switching tabs keeps the popup closed',
    (tester) async {
      final settings = _PricedSettings();
      addTearDown(settings.dispose);
      await _pumpChatTab(tester, settings, visible: true);
      final footer = tester.getCenter(find.byType(TokenDisplayWidget));
      final popup = find.byType(TokenDetailPopup, skipOffstage: false);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: footer);
      addTearDown(mouse.removePointer);
      await mouse.down(footer);
      await _pumpChatTab(tester, settings, visible: false);
      await mouse.up();
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 300));
      expect(popup, findsNothing);
      await _pumpChatTab(tester, settings, visible: true);
      await tester.pumpAndSettle();
      expect(popup, findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'iOS popup stays open across repeated window metrics notifications',
    (tester) async {
      final settings = _PricedSettings();
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const Center(child: _fullStats),
        ),
      );

      await tester.tap(find.byType(TokenDisplayWidget));
      await tester.pump();
      expect(find.byType(TokenDetailPopup), findsOneWidget);

      // iOS can send a metrics notification just after the opening tap,
      // without changing the window geometry.
      tester.binding.handleMetricsChanged();
      await tester.pumpAndSettle();
      expect(find.byType(TokenDetailPopup), findsOneWidget);

      tester.binding.handleMetricsChanged();
      await tester.pumpAndSettle();
      expect(find.byType(TokenDetailPopup), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(TokenDetailPopup), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('open popup adapts to window resize and keyboard insets', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 700);
    tester.view.padding = const FakeViewPadding(top: 30, bottom: 20);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewInsets);
    final settings = _PricedSettings();
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Align(alignment: Alignment.bottomRight, child: _fullStats),
        ),
      ),
    );
    await tester.tap(find.byType(TokenDisplayWidget));
    await tester.pumpAndSettle();
    final initialPopup = tester.getRect(find.byType(TokenDetailPopup));

    tester.view.physicalSize = const Size(700, 400);
    await tester.pumpAndSettle();
    expect(find.byType(TokenDetailPopup), findsOneWidget);
    final resizedPopup = tester.getRect(find.byType(TokenDetailPopup));
    final resizedAnchor = tester.getRect(find.byType(TokenDisplayWidget));
    expect(resizedPopup, isNot(initialPopup));
    expect(resizedAnchor.top - resizedPopup.bottom, closeTo(8, 0.01));
    expect(resizedPopup.top, greaterThanOrEqualTo(38));
    expect(resizedPopup.bottom, lessThanOrEqualTo(372));
    expect(resizedPopup.left, greaterThanOrEqualTo(8));
    expect(resizedPopup.right, lessThanOrEqualTo(692));

    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    await tester.pumpAndSettle();
    expect(find.byType(TokenDetailPopup), findsOneWidget);
    final keyboardPopup = tester.getRect(find.byType(TokenDetailPopup));
    expect(keyboardPopup.top, greaterThanOrEqualTo(38));
    expect(keyboardPopup.bottom, lessThanOrEqualTo(192));
    expect(keyboardPopup.left, greaterThanOrEqualTo(8));
    expect(keyboardPopup.right, lessThanOrEqualTo(692));
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('popup updates keyboard bounds without moving its anchor', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 700);
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    final settings = _PricedSettings();
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const Stack(
          children: [Positioned(top: 170, right: 16, child: _fullStats)],
        ),
      ),
    );
    await tester.tap(find.byType(TokenDisplayWidget));
    await tester.pumpAndSettle();
    final anchor = tester.getRect(find.byType(TokenDisplayWidget));
    final beforePopup = tester.getRect(find.byType(TokenDetailPopup));
    expect(beforePopup.bottom, greaterThan(332));

    tester.view.viewInsets = const FakeViewPadding(bottom: 360);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(TokenDisplayWidget)), anchor);
    expect(find.byType(TokenDetailPopup), findsOneWidget);
    final popup = tester.getRect(find.byType(TokenDetailPopup));
    expect(popup.top, greaterThanOrEqualTo(8));
    expect(popup.bottom, lessThanOrEqualTo(332));
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'popup follows message layout changes without rebuilding the token label',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1100);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final settings = _PricedSettings();
      final imageHeight = ValueNotifier<double>(610);
      addTearDown(settings.dispose);
      addTearDown(imageHeight.dispose);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          textScale: 1.2,
          child: Padding(
            padding: const EdgeInsets.only(top: 30, left: 16, right: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: imageHeight,
                  builder: (_, height, _) =>
                      SizedBox(width: double.infinity, height: height),
                ),
                _fullStats,
              ],
            ),
          ),
        ),
      );
      TestGesture? mouse;
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(find.byType(TokenDisplayWidget)));
        await tester.pump(const Duration(milliseconds: 201));
      } else {
        await tester.tap(find.byType(TokenDisplayWidget));
      }
      await tester.pumpAndSettle();
      final tokenWidget = tester.widget(find.byType(TokenDisplayWidget));
      final beforeAnchor = tester.getRect(find.byType(TokenDisplayWidget));
      final beforePopup = tester.getRect(find.byType(TokenDetailPopup));
      expect(beforeAnchor.top - beforePopup.bottom, closeTo(8, 0.01));

      // Only the preceding image's size changes, as when its bytes load.
      imageHeight.value += 100;
      await tester.pump();
      final afterAnchor = tester.getRect(find.byType(TokenDisplayWidget));
      final afterPopup = tester.getRect(find.byType(TokenDetailPopup));
      expect(tester.widget(find.byType(TokenDisplayWidget)), same(tokenWidget));
      expect(afterAnchor.top - beforeAnchor.top, closeTo(100, 0.01));
      expect(afterPopup.bottom - beforePopup.bottom, closeTo(100, 0.01));
      expect(afterAnchor.top - afterPopup.bottom, closeTo(8, 0.01));

      // Moving near the top must also re-evaluate the side and safe bounds.
      imageHeight.value = 0;
      await tester.pump();
      final topAnchor = tester.getRect(find.byType(TokenDisplayWidget));
      final topPopup = tester.getRect(find.byType(TokenDetailPopup));
      expect(topPopup.top - topAnchor.bottom, closeTo(8, 0.01));
      expect(topPopup.top, greaterThanOrEqualTo(8));
      expect(topPopup.bottom, lessThanOrEqualTo(1092));
      expect(tester.takeException(), isNull);
      await mouse?.removePointer();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}),
  );

  testWidgets('full popup with 1.2x text stays inside the viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final settings = _PricedSettings();
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      _harness(
        settings: settings,
        textScale: 1.2,
        child: const Stack(
          children: [Positioned(top: 197, right: 16, child: _fullStats)],
        ),
      ),
    );
    await tester.tap(find.byType(TokenDisplayWidget));
    await tester.pumpAndSettle();
    final popup = tester.getRect(find.byType(TokenDetailPopup));
    expect(popup.top, greaterThanOrEqualTo(0));
    expect(popup.bottom, lessThanOrEqualTo(700));
    expect(popup.left, greaterThanOrEqualTo(0));
    expect(popup.right, lessThanOrEqualTo(400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('popup dismisses on outside tap, scroll, and message removal', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final settings = _PricedSettings();
    final scroll = ScrollController();
    addTearDown(settings.dispose);
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: SingleChildScrollView(
          controller: scroll,
          child: const SizedBox(
            height: 1200,
            child: Stack(
              children: [Positioned(top: 300, right: 16, child: _fullStats)],
            ),
          ),
        ),
      ),
    );

    Future<void> openPopup() async {
      await tester.tap(find.byType(TokenDisplayWidget));
      await tester.pumpAndSettle();
      expect(find.byType(TokenDetailPopup), findsOneWidget);
    }

    await openPopup();
    await tester.tapAt(const Offset(20, 650));
    await tester.pumpAndSettle();
    expect(find.byType(TokenDetailPopup), findsNothing);

    await openPopup();
    scroll.jumpTo(50);
    await tester.pumpAndSettle();
    expect(find.byType(TokenDetailPopup), findsNothing);

    await openPopup();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(find.byType(TokenDetailPopup), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [
    (
      size: const Size(400, 400),
      top: 350.0,
      left: false,
      scale: 1.2,
      insets: 0.0,
    ),
    (
      size: const Size(320, 500),
      top: 200.0,
      left: true,
      scale: 2.0,
      insets: 0.0,
    ),
    (
      size: const Size(400, 180),
      top: 70.0,
      left: false,
      scale: 2.0,
      insets: 0.0,
    ),
    (
      size: const Size(400, 700),
      top: 197.0,
      left: false,
      scale: 1.2,
      insets: 280.0,
    ),
  ]) {
    testWidgets(
      'scaled popup fits safe viewport ${scenario.size} with inset ${scenario.insets}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = scenario.size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final settings = _PricedSettings();
        addTearDown(settings.dispose);
        const padding = EdgeInsets.symmetric(vertical: 16);
        await tester.pumpWidget(
          _harness(
            settings: settings,
            textScale: scenario.scale,
            padding: padding,
            viewInsets: EdgeInsets.only(bottom: scenario.insets),
            child: Stack(
              children: [
                Positioned(
                  top: scenario.top,
                  left: scenario.left ? 16 : null,
                  right: scenario.left ? null : 16,
                  child: _fullStats,
                ),
              ],
            ),
          ),
        );
        TestGesture? mouse;
        if (defaultTargetPlatform == TargetPlatform.macOS) {
          mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
          await mouse.addPointer(location: Offset.zero);
          await mouse.moveTo(tester.getCenter(find.byType(TokenDisplayWidget)));
          await tester.pump(const Duration(milliseconds: 201));
        } else {
          await tester.tap(find.byType(TokenDisplayWidget));
        }

        void expectInsideViewport() {
          final popup = tester.getRect(find.byType(TokenDetailPopup));
          expect(popup.top, greaterThanOrEqualTo(padding.top + 8));
          expect(
            popup.bottom,
            lessThanOrEqualTo(
              scenario.size.height - padding.bottom - scenario.insets - 8,
            ),
          );
          expect(popup.left, greaterThanOrEqualTo(8));
          expect(popup.right, lessThanOrEqualTo(scenario.size.width - 8));
        }

        await tester.pump();
        expectInsideViewport();
        await tester.pump(const Duration(milliseconds: 90));
        expectInsideViewport();
        await tester.pumpAndSettle();
        expectInsideViewport();

        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -2000),
        );
        await tester.pumpAndSettle();
        final popup = tester.getRect(find.byType(TokenDetailPopup));
        final cost = tester.getRect(find.textContaining(r'Cache savings'));
        expect(cost.top, greaterThanOrEqualTo(popup.top));
        expect(cost.bottom, lessThanOrEqualTo(popup.bottom));
        expect(tester.takeException(), isNull);
        await mouse?.removePointer();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
      },
      variant: TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.macOS,
      }),
    );
  }

  testWidgets(
    'shows distinct response and output latencies and generation speed',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const TokenDetailPopup(
            data: MessageTokenUsage(
              turn: TokenUsage(completionTokens: 50),
              last: TokenUsage(completionTokens: 30, reasoningTokens: 20),
              durationMs: 5000,
              firstResponseMs: 500,
              firstTokenMs: 1250,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('0.50s'), findsOneWidget);
      expect(find.text('1.25s'), findsOneWidget);
      expect(find.text('10.0 tok/s'), findsOneWidget);
      expect(find.text('5.0s'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('omits unknown latency and speed without positive duration', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const TokenDetailPopup(
          data: MessageTokenUsage(
            turn: TokenUsage(completionTokens: 30),
            durationMs: 0,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('First response'), findsNothing);
    expect(find.text('First output'), findsNothing);
    expect(find.textContaining('tok/s'), findsNothing);
    expect(find.text('30'), findsOneWidget);
  });

  testWidgets(
    'tap or hover opens the popup with only a zero-ms first response',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const Center(
            child: TokenDisplayWidget(
              data: MessageTokenUsage(
                turn: TokenUsage(totalTokens: 0),
                firstResponseMs: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(find.byType(TokenDisplayWidget)));
        await tester.pump(const Duration(milliseconds: 201));
        addTearDown(mouse.removePointer);
      } else {
        await tester.tap(find.byType(TokenDisplayWidget));
      }
      await tester.pumpAndSettle();

      expect(find.text('0.00s'), findsOneWidget);
      expect(find.text('First output'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}),
  );

  testWidgets('shows reasoning and cache write rows when non-zero', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);

    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const TokenDetailPopup(
          data: MessageTokenUsage(
            turn: TokenUsage(
              promptTokens: 10,
              completionTokens: 4,
              reasoningTokens: 7,
              cacheWriteTokens: 3,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Reasoning'), findsOneWidget);
    expect(find.text('7'), findsNWidgets(2));
    expect(find.text('3'), findsOneWidget);
    expect(find.text(r'$0'), findsNothing);
  });

  testWidgets(
    'tiered whole-turn cost sums the requests and their cache savings',
    (tester) async {
      final settings = _PricedSettings();
      await settings.loaded;
      addTearDown(settings.dispose);
      const data = MessageTokenUsage(
        turn: TokenUsage(promptTokens: 180000, cachedTokens: 60000),
        last: TokenUsage(promptTokens: 120000, cachedTokens: 40000),
        requestUsages: [
          TokenUsage(promptTokens: 60000, cachedTokens: 20000),
          TokenUsage(promptTokens: 120000, cachedTokens: 40000),
        ],
        requests: 2,
        providerId: 'openai',
        modelId: 'tiered',
      );
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const TokenDetailPopup(data: data),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(r'$0.42'), findsOneWidget);
      expect(find.text('> 100,000'), findsOneWidget);
      expect(find.text(r'Cache savings $0.18'), findsOneWidget);
      await tester.tap(find.text('Whole turn'));
      await tester.pumpAndSettle();
      expect(find.text('Base · > 100,000'), findsOneWidget);
      expect(find.text(r'$0.462'), findsOneWidget);
      expect(find.text(r'Cache savings $0.198'), findsOneWidget);
      await settings.setShowTotalTokens(true);
      await settings.toggleTokenFooterItem(TokenFooterItem.cost);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const TokenDisplayWidget(data: data),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(r'$0.462', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets('fixed cost counts model calls without cache savings or tiers', (
    tester,
  ) async {
    final settings = _PricedSettings();
    await settings.loaded;
    addTearDown(settings.dispose);
    const last = TokenUsage(promptTokens: 1000, cachedTokens: 990);
    const data = MessageTokenUsage(
      turn: TokenUsage(
        promptTokens: 1400,
        cachedTokens: 990,
        totalTokens: 1420,
      ),
      last: last,
      requests: 3,
      requestUsages: [
        TokenUsage(totalTokens: 20),
        TokenUsage(promptTokens: 400),
        last,
      ],
      providerId: 'openai',
      modelId: 'flat',
    );
    final price = data.resolveModel(settings).price;
    expect(data.needsRequests(price), isFalse);
    expect(data.costForScope(true, price)!.thresholds, isEmpty);
    expect(data.costForScope(true, price)!.savings, isNull);
    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const TokenDetailPopup(data: data),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('¥0.5'), findsOneWidget);
    await tester.tap(find.text('Whole turn'));
    await tester.pumpAndSettle();
    expect(find.text('¥1.5'), findsOneWidget);
  });

  test('dispatches alone cannot distinguish retries from unreported calls', () {
    const price = UsagePrice.perRequest(micros: 500000, currency: 'CNY');
    const usage = TokenUsage(promptTokens: 100);
    const data = MessageTokenUsage(turn: usage, last: usage, requests: 2);
    expect(data.needsRequests(price), isTrue);
    expect(data.costForScope(true, price), isNull);
    expect(
      data.costForScope(true, price, history: const [usage])!.amount,
      '¥0.5',
    );
    expect(
      data.costForScope(true, price, history: const [usage, usage])!.amount,
      '¥1',
    );
    const empty = MessageTokenUsage(turn: TokenUsage(), requests: 1);
    expect(empty.costForScope(true, price), isNull);
    expect(
      empty.costForScope(true, price, history: const [usage])!.amount,
      '¥0.5',
    );
    const totalOnly = MessageTokenUsage(
      turn: TokenUsage(totalTokens: 50),
      requests: 1,
    );
    expect(totalOnly.costForScope(true, price)!.amount, '¥0.5');
  });

  test('fixed costs survive different adapter and ledger token estimates', () {
    const price = UsagePrice.perRequest(micros: 500000, currency: 'CNY');
    const data = MessageTokenUsage(
      turn: TokenUsage(totalTokens: 107),
      last: TokenUsage(totalTokens: 107),
      requests: 3,
    );
    const history = [
      TokenUsage(promptTokens: 38, completionTokens: 1),
      TokenUsage(promptTokens: 40, completionTokens: 3),
    ];
    expect(data.costForScope(true, price, history: history)!.amount, '¥1');
    const resumed = MessageTokenUsage(
      turn: TokenUsage(totalTokens: 107),
      requests: 3,
      requestUsages: [TokenUsage(totalTokens: 50), TokenUsage(totalTokens: 57)],
    );
    expect(resumed.costForScope(true, price, history: [history.last]), isNull);
  });

  test('two reported requests can be separated without reading the ledger', () {
    const data = MessageTokenUsage(
      turn: TokenUsage(promptTokens: 130000),
      last: TokenUsage(promptTokens: 70000),
      requests: 2,
    );
    final price = resolveUsagePrice(
      const ModelPricing(
        input: 1,
        output: 5,
        tiers: [ContextPriceTier(threshold: 100000, input: 5, output: 25)],
      ),
    )!;
    expect(data.needsRequests(price), isFalse);
    expect(data.costForScope(true, price)!.amount, r'$0.13');
  });

  test(
    'incomplete reports use full ledger counts and reject partial charges',
    () {
      final price = resolveUsagePrice(
        const ModelPricing(
          input: 1,
          output: 5,
          tiers: [ContextPriceTier(threshold: 100000, input: 5, output: 25)],
        ),
      )!;
      const first = TokenUsage(promptTokens: 120000);
      const total = TokenUsage(totalTokens: 130000);
      const data = MessageTokenUsage(
        turn: TokenUsage(promptTokens: 120000, totalTokens: 250000),
        last: total,
        requests: 2,
        requestUsages: [first, total],
      );
      expect(data.needsRequests(price), isTrue);
      expect(data.costForScope(true, price), isNull);
      expect(data.costForScope(true, price, history: const [first]), isNull);
      final cost = data.costForScope(
        true,
        price,
        history: const [
          first,
          TokenUsage(promptTokens: 129000, completionTokens: 1000),
        ],
      );
      expect(cost!.amount, r'$1.27');
      expect(cost.thresholds, {100000});
    },
  );

  test(
    'an unreported round and an unbilled retry use the recorded charges',
    () {
      final price = resolveUsagePrice(
        const ModelPricing(
          input: 1,
          output: 5,
          tiers: [ContextPriceTier(threshold: 100000, input: 5, output: 25)],
        ),
      )!;
      const short = TokenUsage(promptTokens: 60000);
      const long = TokenUsage(promptTokens: 120000);
      for (final last in [null, short]) {
        final partial = MessageTokenUsage(turn: short, last: last, requests: 2);
        expect(partial.needsRequests(price), isTrue);
        expect(
          partial
              .costForScope(true, price, history: const [short, long])!
              .amount,
          r'$0.66',
        );
      }
      const retried = MessageTokenUsage(turn: long, last: long, requests: 2);
      expect(
        retried.costForScope(true, price, history: const [long])!.amount,
        r'$0.6',
      );
    },
  );

  test('resumed replies do not show a partial history as the full charge', () {
    final price = resolveUsagePrice(
      const ModelPricing(
        input: 1,
        output: 5,
        tiers: [ContextPriceTier(threshold: 100000, input: 5, output: 25)],
      ),
    )!;
    const data = MessageTokenUsage(
      turn: TokenUsage(promptTokens: 250000),
      last: TokenUsage(promptTokens: 120000),
      requests: 3,
      requestUsages: [
        TokenUsage(promptTokens: 60000),
        TokenUsage(promptTokens: 120000),
      ],
    );
    const previous = [
      TokenUsage(promptTokens: 60000),
      TokenUsage(promptTokens: 70000),
    ];
    expect(data.needsRequests(price), isTrue);
    expect(data.costForScope(true, price, history: previous), isNull);
    expect(
      data
          .costForScope(true, price, history: [...previous, data.last!])!
          .amount,
      r'$0.73',
    );
  });

  testWidgets('shows a formatted cost row when the model has pricing', (
    tester,
  ) async {
    final settings = _PricedSettings();
    addTearDown(settings.dispose);

    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const TokenDetailPopup(
          data: MessageTokenUsage(
            turn: TokenUsage(promptTokens: 1000, completionTokens: 2000),
            providerId: 'openai',
            modelId: 'priced-model',
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text(r'$0.011'), findsOneWidget);
  });

  testWidgets('omits the cost row without provider, model, or pricing', (
    tester,
  ) async {
    final settings = _PricedSettings();
    addTearDown(settings.dispose);

    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const TokenDetailPopup(
          data: MessageTokenUsage(
            turn: TokenUsage(promptTokens: 1000, completionTokens: 2000),
            providerId: 'openai',
            modelId: 'unknown-model',
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining(r'$'), findsNothing);

    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const TokenDetailPopup(
          data: MessageTokenUsage(
            turn: TokenUsage(promptTokens: 1000, completionTokens: 2000),
            modelId: 'priced-model',
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining(r'$'), findsNothing);
  });
  testWidgets(
    'scope changes counts and costs while the final context and turn speed stay fixed',
    (tester) async {
      final settings = _PricedSettings();
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const TokenDetailPopup(
            data: MessageTokenUsage(
              turn: TokenUsage(
                promptTokens: 20000,
                completionTokens: 5000,
                cachedTokens: 5000,
              ),
              last: TokenUsage(
                promptTokens: 8000,
                completionTokens: 2000,
                cachedTokens: 1000,
              ),
              requests: 3,
              durationMs: 10000,
              providerId: 'openai',
              modelId: 'priced-model',
            ),
          ),
        ),
      );
      expect(find.text('10,000 tokens'), findsOneWidget);
      expect(find.text(r'$0.0171'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('5% of context window · 200k'), findsOneWidget);
      await tester.tap(find.text('Whole turn'));
      await tester.pumpAndSettle();
      expect(find.text('25,000 tokens'), findsOneWidget);
      expect(find.text(r'$0.0405'), findsOneWidget);
      expect(find.text(r'Cache savings $0.0045'), findsOneWidget);
      expect(find.text('5% of context window · 200k'), findsOneWidget);
      expect(find.text('500.0 tok/s'), findsOneWidget);
      expect(settings.showTotalTokens, isFalse);
    },
  );

  testWidgets('uses the reported final total when the token split is missing', (
    tester,
  ) async {
    final settings = _PricedSettings();
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      _harness(
        settings: settings,
        child: const TokenDetailPopup(
          data: MessageTokenUsage(
            turn: TokenUsage(totalTokens: 30000),
            last: TokenUsage(totalTokens: 10000),
            requests: 2,
            providerId: 'openai',
            modelId: 'priced-model',
          ),
        ),
      ),
    );
    expect(find.text('5% of context window · 200k'), findsOneWidget);
    await tester.tap(find.text('Whole turn'));
    await tester.pumpAndSettle();
    expect(find.text('30,000 tokens'), findsOneWidget);
    expect(find.text('5% of context window · 200k'), findsOneWidget);
  });

  testWidgets(
    'the footer charges the recoverable output when only input and total are reported',
    (tester) async {
      final settings = _PricedSettings();
      addTearDown(settings.dispose);
      await settings.loaded;
      await settings.toggleTokenFooterItem(TokenFooterItem.inputOutput);
      await settings.toggleTokenFooterItem(TokenFooterItem.cost);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const TokenDisplayWidget(
            data: MessageTokenUsage(
              turn: TokenUsage(promptTokens: 900, totalTokens: 1000),
              requests: 1,
              providerId: 'openai',
              modelId: 'priced-model',
            ),
          ),
        ),
      );
      expect(find.textContaining('↑900 ↓100'), findsOneWidget);
      expect(find.textContaining(r'$0.0014'), findsOneWidget);
    },
  );

  testWidgets(
    'English footer switches live without changing Chinese usage details',
    (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('zh')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;
      await settings.toggleTokenFooterItem(TokenFooterItem.cache);
      await settings.toggleTokenFooterItem(TokenFooterItem.requests);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const Center(
            child: TokenDisplayWidget(
              data: MessageTokenUsage(
                turn: TokenUsage(promptTokens: 100, cachedTokens: 99),
                requests: 4,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('缓存 99%'), findsOneWidget);
      expect(find.textContaining('4 次请求'), findsOneWidget);

      await settings.setUseEnglishTokenFooter(true);
      await tester.pump();
      expect(find.textContaining('Cache 99%'), findsOneWidget);
      expect(find.textContaining('4 requests'), findsOneWidget);
      await tester.tap(find.byType(TokenFooterLabel));
      await tester.pumpAndSettle();
      expect(find.text('请求次数'), findsOneWidget);
      expect(find.textContaining('缓存命中'), findsOneWidget);

      await settings.setUseEnglishTokenFooter(false);
      await tester.pump();
      expect(find.textContaining('缓存 99%'), findsOneWidget);
      expect(find.textContaining('4 次请求'), findsOneWidget);
      expect(find.byType(TokenDetailPopup), findsOneWidget);
    },
  );

  testWidgets(
    'priced footers rebuild only when their selected settings change',
    (tester) async {
      final settings = _PricedSettings();
      addTearDown(settings.dispose);
      await settings.loaded;
      await settings.toggleTokenFooterItem(TokenFooterItem.cost);
      await tester.pumpWidget(_harness(settings: settings, child: _fullStats));
      final footer = find.byType(TokenFooterLabel);
      final before = tester.widget<TokenFooterLabel>(footer);
      expect(find.textContaining(r'$'), findsOneWidget);
      await settings.setShowReasoningLevelBadge(true);
      await tester.pump();
      expect(tester.widget<TokenFooterLabel>(footer), same(before));
      await settings.setUsageCurrency(
        const UsageCurrency(display: 'CNY', cnyPerUsd: 7),
      );
      await tester.pump();
      expect(find.textContaining('¥'), findsOneWidget);
    },
  );

  testWidgets(
    'Escape dismisses a mouse-pinned popup while composing a message',
    (tester) async {
      await tester.pumpWidget(
        _harness(
          child: const Column(
            children: [TextField(autofocus: true), _fullStats],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final editor = tester.widget<EditableText>(find.byType(EditableText));
      expect(editor.focusNode.hasPrimaryFocus, isTrue);
      await tester.tap(
        find.byType(TokenDisplayWidget),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.byType(TokenDetailPopup), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TokenDetailPopup), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
  testWidgets(
    'a single request without selected metrics retains a keyboard-accessible total',
    (tester) async {
      final settings = _PricedSettings();
      addTearDown(settings.dispose);
      await settings.loaded;
      await settings.toggleTokenFooterItem(TokenFooterItem.requests);
      await settings.toggleTokenFooterItem(TokenFooterItem.total);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const Center(
            child: TokenDisplayWidget(
              data: MessageTokenUsage(turn: TokenUsage(totalTokens: 3180)),
            ),
          ),
        ),
      );
      expect(find.text('3.2k tokens'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('3,180 tokens'), findsOneWidget);
      expect(find.text('Request count'), findsNothing);
      expect(find.text('Whole turn'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TokenDetailPopup), findsNothing);

      tester.platformDispatcher.localesTestValue = const [Locale('ko')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpAndSettle();
      expect(find.text('3.2k 토큰'), findsOneWidget);
      await settings.setUseEnglishTokenFooter(true);
      await tester.pump();
      expect(find.text('3.2k tokens'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('the footer and popup distinguish partial cache hits', (
    tester,
  ) async {
    final settings = _PricedSettings();
    addTearDown(settings.dispose);
    await settings.loaded;
    await settings.toggleTokenFooterItem(TokenFooterItem.cache);
    Future<void> showUsage(int hits) => tester.pumpWidget(
      _harness(
        settings: settings,
        child: Center(
          child: TokenDisplayWidget(
            data: MessageTokenUsage(
              turn: TokenUsage(promptTokens: 10000, cachedTokens: hits),
            ),
          ),
        ),
      ),
    );

    await showUsage(0);
    expect(find.textContaining('Cache'), findsNothing);
    await showUsage(1);
    expect(find.textContaining('Cache <0.1%'), findsOneWidget);
    await showUsage(9999);
    expect(find.textContaining('Cache >99.9%'), findsOneWidget);
    await tester.tap(find.byType(TokenDisplayWidget));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(TokenDetailPopup),
        matching: find.textContaining('>99.9%'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'cache writes without hits show the breakdown and cost without savings',
    (tester) async {
      final settings = _PricedSettings();
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          child: const TokenDetailPopup(
            data: MessageTokenUsage(
              turn: TokenUsage(
                promptTokens: 8640,
                cacheWriteTokens: 6144,
                completionTokens: 1120,
              ),
              providerId: 'openai',
              modelId: 'priced-model',
            ),
          ),
        ),
      );
      expect(find.text('6,144'), findsOneWidget);
      expect(find.text('2,496'), findsOneWidget);
      expect(find.textContaining('Cache hit'), findsNothing);
      expect(find.text('Cost'), findsOneWidget);
      expect(find.textContaining('Cache savings'), findsNothing);
    },
  );
}
