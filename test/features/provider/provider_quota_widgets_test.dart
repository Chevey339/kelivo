import 'dart:io';

import 'package:clock/clock.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/provider_usage.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/quota/query.dart';
import 'package:Kelivo/features/chat/widgets/quota_notice.dart';
import 'package:Kelivo/features/provider/pages/provider_balance_page.dart';
import 'package:Kelivo/features/provider/widgets/oauth_account_card.dart';
import 'package:Kelivo/features/provider/widgets/provider_balance_badge.dart';
import 'package:Kelivo/features/provider/widgets/quota_usage.dart';
import 'package:Kelivo/features/stats/widgets/stats_quota_card.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/theme/theme_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../support/business_test_harness.dart';

class _BalanceRequests extends HttpOverrides {
  int count = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    count++;
    throw const HttpException('Intercepted balance query');
  }
}

const _badge = ProviderBalanceBadge(
  providerKey: 'go',
  displayName: 'OpenCode Go',
);
const _row = ProviderBalanceBadge(
  providerKey: 'go',
  displayName: 'OpenCode Go',
  layout: ProviderBalanceLayout.detail,
);

ProviderUsageSnapshot _usage({double weekly = 93}) => ProviderUsageSnapshot(
  fetchedAt: clock.now(),
  windows: [
    ProviderUsageWindow(
      id: 'rolling',
      usedPercent: 28,
      duration: const Duration(hours: 5),
      resetsAt: clock.now().add(const Duration(hours: 3, minutes: 12)),
    ),
    ProviderUsageWindow(
      id: 'weekly',
      usedPercent: weekly,
      resetsAt: clock.now().add(const Duration(days: 3)),
    ),
    ProviderUsageWindow(
      id: 'monthly',
      usedPercent: 37,
      resetsAt: clock.now().add(const Duration(days: 15)),
    ),
  ],
);

Future<SettingsProvider> _mount(
  WidgetTester tester,
  Widget child, {
  double width = 390,
  double scale = 1,
  bool dark = false,
}) async {
  final visibility = VisibilityDetectorController.instance;
  final old = visibility.updateInterval;
  visibility.updateInterval = Duration.zero;
  addTearDown(() => visibility.updateInterval = old);
  tester.view.physicalSize = Size(width, 920);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final settings = SettingsProvider(createBusinessTestPreferences());
  await tester.runAsync(() => settings.loaded);
  addTearDown(settings.dispose);
  await settings.setProviderConfig(
    'go',
    ProviderConfig(
      id: 'go',
      name: 'OpenCode Go',
      enabled: true,
      apiKey: 'fixture-token',
      baseUrl: 'https://opencode.ai/zen/go/v1',
    ),
  );
  settings.balanceRefresh.forProvider('go').acceptDetection(_usage());
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: settings,
      child: MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: dark ? buildDarkTheme(null) : buildLightTheme(null),
        builder: (context, body) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: body!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}

void main() {
  testWidgets(
    'external balance queries require confirmation of the current origin',
    (tester) async {
      final requests = _BalanceRequests();
      final old = HttpOverrides.current;
      HttpOverrides.global = requests;
      addTearDown(() => HttpOverrides.global = old);
      final settings = await _mount(
        tester,
        const ProviderBalanceForm(
          providerKey: 'go',
          providerDisplayName: 'OpenCode Go',
        ),
        width: 340,
      );
      ProviderConfig current() => settings.getProviderConfig('go');
      await settings.setProviderConfig(
        'go',
        current().copyWith(balanceMode: BalanceMode.custom),
      );
      await tester.pump();
      final path = find.byKey(const ValueKey('provider-balance-api-path'));
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pump();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tester.enterText(
        path,
        'https://gateway.test:9443/account?private=value',
      );
      await tester.pumpAndSettle();
      expect(find.text('需确认外部地址'), findsOneWidget);
      expect(find.text('允许并查询'), findsNothing);
      await tap('查询余额');
      final warning = tester.widget<Text>(find.textContaining('以下地址')).data!;
      expect(warning, endsWith('https://gateway.test:9443'));
      expect(warning, isNot(contains('private')));
      expect(warning, isNot(contains('fixture-token')));
      await tap('取消');
      expect(settings.needsBalanceApproval(current()), isTrue);
      expect(requests.count, 0);
      expect(settings.balanceRefresh.forProvider('go').value.error, isNull);
      await tap('查询余额');
      await tap('允许并查询');
      expect(requests.count, 1);
      expect(settings.needsBalanceApproval(current()), isFalse);
      expect(find.text('需确认外部地址'), findsNothing);
      await tap('查询余额');
      expect(find.text('允许并查询'), findsNothing);
      expect(requests.count, 2);

      await tester.enterText(path, 'https://other.test/balance');
      await tester.pumpAndSettle();
      await tap('查询余额');
      expect(find.textContaining('以下地址'), findsOneWidget);
      await settings.setProviderConfig(
        'go',
        current().copyWith(balanceApiPath: 'https://changed.test/balance'),
      );
      await tap('允许并查询');
      expect(requests.count, 2);
      expect(settings.needsBalanceApproval(current()), isTrue);
      expect(settings.balanceRefresh.forProvider('go').value.error, isNull);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'stats place a low balance before a healthy subscription and keep the Grok advisory',
    (tester) async {
      final settings = await _mount(tester, const StatsQuotaCard(), width: 850);
      settings.balanceRefresh
          .forProvider('go')
          .acceptDetection(
            ProviderUsageSnapshot(
              fetchedAt: clock.now(),
              windows: const [
                ProviderUsageWindow(id: 'weekly', usedPercent: 2),
                ProviderUsageWindow(
                  id: 'monthly',
                  usedPercent: 100,
                  advisory: true,
                ),
              ],
            ),
          );
      final deep = ProviderConfig.defaultsFor(
        'DeepSeek',
      ).copyWith(apiKey: 'fixture', enabled: true);
      await settings.setProviderConfig(deep.id, deep);
      settings.balanceRefresh
          .forProvider(deep.id)
          .acceptDetection(
            ProviderUsageSnapshot(
              fetchedAt: clock.now(),
              balance: const ProviderBalance(0, 'CNY'),
            ),
          );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('DeepSeek')).dy,
        lessThan(tester.getTopLeft(find.text('OpenCode Go')).dy),
      );
      expect(find.textContaining('仅供参考'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final narrow in [false, true]) {
    testWidgets(
      'usage toggle synchronizes provider, picker, account, stats and chat, narrow=$narrow',
      (tester) async {
        final settings = await _mount(
          tester,
          Column(
            children: [
              _row,
              _badge,
              QuotaWarning(providerKey: 'go', onSwitch: () {}),
              OAuthAccountCard(
                name: 'ChatGPT',
                avatar: const SizedBox(width: 36),
                usage: _usage(),
              ),
              const StatsQuotaCard(),
            ],
          ),
          width: narrow ? 320 : 390,
          scale: narrow ? 1.3 : 1,
          dark: narrow,
        );
        expect(find.text('93%'), findsNWidgets(3));
        expect(find.textContaining('已用 93%'), findsNWidgets(2));
        expect(find.textContaining('3 小时 12 分后恢复'), findsNWidgets(3));
        await tester.tap(find.byType(QuotaToggle).first);
        await tester.pumpAndSettle();
        expect(settings.quotaRemaining, isTrue);
        expect(find.textContaining('剩余 7%'), findsNWidgets(2));
        expect(find.text('7%'), findsNWidgets(3));
        expect(tester.takeException(), isNull);
        final entry = settings.balanceRefresh.forProvider('go');
        entry.dismissWarning();
        await tester.pumpAndSettle();
        expect(find.text('换模型'), findsNothing);
        entry.acceptDetection(_usage(weekly: 45));
        await tester.pumpAndSettle();
        expect(find.text('换模型'), findsNothing);
        entry.acceptDetection(_usage());
        await tester.pumpAndSettle();
        expect(find.text('换模型'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('stale usage stays visible with a timestamp, and no false zero', (
    tester,
  ) async {
    final settings = await _mount(tester, _row);
    final entry = settings.balanceRefresh.forProvider('go');
    entry.value = (
      usage: entry.value.usage,
      loading: false,
      error: const QuotaException(QuotaFailure.offline),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('没连上网络'), findsOneWidget);
    expect(find.textContaining('的数据'), findsOneWidget);
    expect(find.text('93%'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets(
      'tap a picker number for full quota and query settings on $platform',
      (tester) async {
        final settings = await _mount(
          tester,
          _badge,
          width: platform == TargetPlatform.macOS ? 850 : 320,
          scale: 1.3,
        );
        await tester.tap(find.textContaining('已用 93%'));
        await tester.pumpAndSettle();
        expect(find.byType(ProviderQuotaDetail), findsOneWidget);
        expect(
          find.byType(BottomSheet),
          platform == TargetPlatform.macOS ? findsNothing : findsOneWidget,
        );
        expect(find.byType(QuotaWindowRow), findsNWidgets(3));
        await tester.tap(find.byTooltip('设置'));
        await tester.pumpAndSettle();
        expect(find.byType(ProviderBalancePage), findsOneWidget);
        expect(find.textContaining('opencode.ai'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('provider-balance-enabled')),
        );
        await tester.pumpAndSettle();
        expect(settings.getProviderConfig('go').balanceEnabled, isFalse);
        expect(find.byType(ProviderQuotaDetail), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'low balance is always money and the error card waits for a user action',
    (tester) async {
      var switches = 0;
      var retries = 0;
      final settings = await _mount(
        tester,
        Column(
          children: [
            _row,
            _badge,
            QuotaWarning(providerKey: 'go', onSwitch: () {}),
            QuotaErrorCard(
              failure: const ProviderQuotaErrorPart(
                providerName: 'Go',
                raw: 'HTTP 429',
                balance: true,
              ),
              onSwitch: () => switches++,
              onRetry: () => retries++,
            ),
          ],
        ),
        width: 320,
        scale: 1.3,
      );
      settings.balanceRefresh
          .forProvider('go')
          .acceptDetection(
            ProviderUsageSnapshot(
              balance: const ProviderBalance(.86, 'CNY'),
              fetchedAt: clock.now(),
            ),
          );
      await settings.setQuotaRemaining(true);
      await tester.pumpAndSettle();
      expect(find.textContaining('¥0.86'), findsNWidgets(3));
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('HTTP 429'), findsNothing);
      await tester.tap(find.text('报错原文'));
      await tester.pumpAndSettle();
      expect(find.text('HTTP 429'), findsOneWidget);
      expect((switches, retries), (0, 0));
      await tester.tap(find.text('换个模型继续'));
      expect((switches, retries), (1, 0));
      await tester.tap(find.text('重试'));
      expect((switches, retries), (1, 1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
