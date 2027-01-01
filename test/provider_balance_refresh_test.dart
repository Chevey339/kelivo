import 'dart:async';

import 'package:Kelivo/core/models/provider_usage.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/provider_balance_refresh.dart';
import 'package:Kelivo/core/services/provider_balance_service.dart';
import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/business_test_harness.dart';

const _provider = 'BalanceRefresh';

Future<SettingsProvider> _settings(WidgetTester tester) async {
  final settings = (await tester.runAsync(() async {
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    await settings.loaded;
    await settings.setProviderConfig(
      _provider,
      ProviderConfig(
        id: _provider,
        enabled: true,
        name: _provider,
        apiKey: 'balance-key',
        baseUrl: 'https://example.test',
        balanceMode: BalanceMode.custom,
        balanceRefreshInterval: 1,
        balanceRefreshOnReply: true,
      ),
    );
    return settings;
  }))!;
  addTearDown(settings.dispose);
  return settings;
}

ProviderUsageSnapshot _result(String text) => ProviderUsageSnapshot(
  balance: ProviderBalance.custom(text),
  fetchedAt: clock.now(),
);

void main() {
  testWidgets('no automatic balance probes until the gateway is approved', (
    tester,
  ) async {
    final settings = await _settings(tester);
    final config = settings
        .getProviderConfig(_provider)
        .copyWith(balanceApiPath: 'https://gateway.test/balance');
    await tester.runAsync(() => settings.setProviderConfig(_provider, config));
    var probes = 0;
    var queries = 0;
    final refresh = ProviderBalanceRefresh(
      settings,
      hasNetwork: (_) async {
        probes++;
        return true;
      },
      fetch: (_, {cancelToken}) async {
        queries++;
        return _result('8');
      },
    );
    addTearDown(refresh.dispose);
    final entry = refresh.forProvider(_provider);
    final detach = entry.attachVisibleBadge();
    refresh.replyFinished(_provider);
    await entry.refreshIfStale();
    await tester.pump(const Duration(minutes: 3));
    expect((probes, queries), (0, 0));
    await settings.approveBalanceGateway(config);
    await entry.query();
    refresh.replyFinished(_provider);
    await tester.pump(const Duration(seconds: 1));
    expect((probes, queries), (1, 2));
    await tester.runAsync(
      () => settings.setProviderConfig(
        _provider,
        config.copyWith(balanceApiPath: 'https://another.test/balance'),
      ),
    );
    expect(entry.value.usage, isNull);
    await tester.pump(const Duration(minutes: 3));
    expect((probes, queries), (1, 2));
    detach();
  });

  testWidgets(
    'a page of providers bounds concurrent lookups and skips queued hidden entries',
    (tester) async {
      final settings = await _settings(tester);
      final cfg = settings.getProviderConfig(_provider);
      await tester.runAsync(() async {
        for (var i = 0; i < 12; i++) {
          await settings.setProviderConfig('p$i', cfg.copyWith(id: 'p$i'));
        }
      });
      final pending = Completer<void>();
      final calls = <String>[];
      final refresh = ProviderBalanceRefresh(
        settings,
        hasNetwork: (_) async => true,
        fetch: (config, {cancelToken}) async {
          calls.add(config.id);
          await pending.future;
          return _result(config.id);
        },
      );
      addTearDown(refresh.dispose);
      final stops = [
        for (var i = 0; i < 12; i++)
          refresh.forProvider('p$i').attachVisibleBadge(),
      ];
      await tester.pump(const Duration(seconds: 1));
      expect(calls, hasLength(4));
      for (final stop in stops.skip(8)) {
        stop();
      }
      pending.complete();
      await tester.pump();
      expect(calls, hasLength(8));
      expect(calls, isNot(contains('p11')));
      for (final stop in stops.take(8)) {
        stop();
      }
      await tester.pump(const Duration(minutes: 2));
      expect(calls, hasLength(8));
    },
  );

  testWidgets(
    'dismissal tolerates countdown jitter and resets in a new window',
    (tester) async {
      final settings = await _settings(tester);
      final entry = settings.balanceRefresh.forProvider(_provider);
      void publish(Duration offset) => entry.acceptDetection(
        ProviderUsageSnapshot(
          fetchedAt: clock.now(),
          windows: [
            ProviderUsageWindow(
              id: 'weekly',
              usedPercent: 92,
              resetsAt: clock.now().add(offset),
            ),
          ],
        ),
      );
      publish(const Duration(hours: 1));
      entry.dismissWarning();
      await tester.pump(const Duration(milliseconds: 10300));
      publish(const Duration(seconds: 3590));
      expect(entry.warningDismissed, isTrue);
      publish(const Duration(days: 7));
      expect(entry.warningDismissed, isFalse);
    },
  );

  testWidgets(
    'a long periodic interval cannot delay a retry and backoff caps at five minutes',
    (tester) async {
      final settings = await _settings(tester);
      await tester.runAsync(
        () => settings.setProviderConfig(
          _provider,
          settings
              .getProviderConfig(_provider)
              .copyWith(balanceRefreshInterval: 60),
        ),
      );
      var calls = 0;
      final refresh = ProviderBalanceRefresh(
        settings,
        hasNetwork: (_) async => true,
        fetch: (_, {cancelToken}) async {
          calls++;
          throw const ProviderBalanceException('temporary');
        },
      );
      addTearDown(refresh.dispose);
      final entry = refresh.forProvider(_provider);
      final detach = entry.attachVisibleBadge();
      await tester.pump(const Duration(milliseconds: 500));
      expect(calls, 1);
      for (final seconds in [30, 60, 120, 240, 300, 300]) {
        final before = calls;
        await tester.pump(Duration(seconds: seconds - 1));
        expect(calls, before);
        await tester.pump(const Duration(seconds: 1));
        expect(calls, before + 1);
      }
      detach();
      final done = calls;
      await tester.pump(const Duration(hours: 2));
      expect(calls, done);
    },
  );

  testWidgets(
    'credentials isolate cached deadlines including multi-key rotation',
    (tester) async {
      final settings = await _settings(tester);
      final config = settings.getProviderConfig(_provider);
      final refresh = settings.balanceRefresh;
      final result = _result('old balance');
      refresh.forProvider(_provider).acceptDetection(result);
      expect(refresh.cachedForRequest(_provider, config), same(result));
      expect(
        refresh.cachedForRequest(_provider, config.copyWith(apiKey: 'other')),
        isNull,
      );
      expect(
        refresh.cachedForRequest(
          _provider,
          config.copyWith(multiKeyEnabled: true),
        ),
        isNull,
      );
      refresh.remove(_provider);
      expect(refresh.cachedForRequest(_provider, config), isNull);
    },
  );

  testWidgets(
    'reopening shares fresh data, reset runs once, and a past reset cannot loop',
    (tester) async {
      final settings = await _settings(tester);
      await tester.runAsync(
        () => settings.setProviderConfig(
          _provider,
          settings
              .getProviderConfig(_provider)
              .copyWith(balanceRefreshInterval: 0),
        ),
      );
      var calls = 0;
      final reset = clock.now().add(const Duration(seconds: 10));
      final refresh = ProviderBalanceRefresh(
        settings,
        hasNetwork: (_) async => true,
        fetch: (_, {cancelToken}) async {
          calls++;
          return ProviderUsageSnapshot(
            fetchedAt: clock.now(),
            windows: [
              ProviderUsageWindow(
                id: 'weekly',
                usedPercent: 92,
                resetsAt: reset,
              ),
            ],
          );
        },
      );
      addTearDown(refresh.dispose);
      final entry = refresh.forProvider(_provider);
      var detach = entry.attachVisibleBadge();
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 1);
      detach();
      detach = entry.attachVisibleBadge();
      await tester.pump(const Duration(seconds: 8));
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 2);
      await tester.pump(const Duration(minutes: 3));
      expect(calls, 2);
      detach();
      entry.attachVisibleBadge();
      await tester.pump(const Duration(milliseconds: 500));
      expect(calls, 3);
    },
  );

  testWidgets(
    'visible badges share queries and replies reset the periodic interval',
    (tester) async {
      final settings = await _settings(tester);
      var requests = 0;
      final refresh = ProviderBalanceRefresh(
        settings,
        hasNetwork: (_) async => true,
        fetch: (_, {cancelToken}) async => _result((++requests).toString()),
      );
      try {
        final entry = refresh.forProvider(_provider);
        final detachFirst = entry.attachVisibleBadge();
        final detachSecond = entry.attachVisibleBadge();
        await tester.pump(const Duration(milliseconds: 500));
        expect(entry.value.usage?.balance?.display, '1');

        await tester.pump(const Duration(seconds: 45));
        refresh.replyFinished(_provider);
        await tester.pump(const Duration(milliseconds: 400));
        refresh.replyFinished(_provider);
        await tester.pump(const Duration(milliseconds: 499));
        expect(requests, 1);
        await tester.pump(const Duration(milliseconds: 1));
        expect(entry.value.usage?.balance?.display, '2');

        await tester.pump(const Duration(seconds: 15));
        expect(requests, 2);
        await tester.pump(const Duration(seconds: 45));
        expect(entry.value.usage?.balance?.display, '3');

        await tester.pump(const Duration(milliseconds: 59800));
        refresh.replyFinished(_provider);
        await tester.pump(const Duration(milliseconds: 200));
        expect(entry.value.usage?.balance?.display, '4');
        await tester.pump(const Duration(milliseconds: 500));
        expect(requests, 4);

        detachFirst();
        detachSecond();
        refresh.replyFinished(_provider);
        await tester.pump(const Duration(minutes: 5));
        expect(requests, 4);
        entry.attachVisibleBadge();
        await tester.pump(Duration.zero);
        expect(entry.value.usage?.balance?.display, '5');
      } finally {
        refresh.dispose();
      }
    },
  );

  testWidgets(
    'offline and hidden ticks are skipped and failed refresh keeps balance',
    (tester) async {
      final settings = await _settings(tester);
      var requests = 0;
      var online = true;
      final refresh = ProviderBalanceRefresh(
        settings,
        hasNetwork: (_) async => online,
        fetch: (_, {cancelToken}) async {
          requests++;
          if (requests == 2) throw StateError('temporary failure');
          return _result(requests.toString());
        },
      );
      void lifecycle(AppLifecycleState state) =>
          tester.binding.handleAppLifecycleStateChanged(state);
      try {
        lifecycle(AppLifecycleState.resumed);
        final entry = refresh.forProvider(_provider);
        entry.attachVisibleBadge();
        await tester.pump(const Duration(milliseconds: 500));
        final successful = entry.value;
        expect(successful.usage?.balance?.display, '1');

        online = false;
        await tester.pump(const Duration(minutes: 1));
        expect(requests, 1);
        lifecycle(AppLifecycleState.inactive);
        lifecycle(AppLifecycleState.hidden);
        online = true;
        await tester.pump(const Duration(minutes: 3));
        expect(requests, 1);

        lifecycle(AppLifecycleState.inactive);
        lifecycle(AppLifecycleState.resumed);
        await tester.pump(Duration.zero);
        expect(requests, 2);
        expect(
          entry.value.usage?.balance?.display,
          successful.usage?.balance?.display,
        );
        expect(entry.value.usage?.fetchedAt, successful.usage?.fetchedAt);
        expect(entry.value.error.toString(), contains('temporary failure'));

        await tester.pump(const Duration(minutes: 1));
        expect(entry.value.usage?.balance?.display, '3');
        expect(entry.value.error, isNull);
      } finally {
        refresh.dispose();
      }
    },
  );

  testWidgets(
    'manual callers join one query and old credentials cannot publish a result',
    (tester) async {
      final settings = await _settings(tester);
      final oldResponse = Completer<ProviderUsageSnapshot>();
      final newResponse = Completer<ProviderUsageSnapshot>();
      final credentials = <String>[];
      final refresh = ProviderBalanceRefresh(
        settings,
        fetch: (config, {cancelToken}) {
          credentials.add(config.apiKey);
          return config.apiKey == 'balance-key'
              ? oldResponse.future
              : newResponse.future;
        },
      );
      try {
        final entry = refresh.forProvider(_provider);
        final previous = entry.query();
        expect(entry.query(), same(previous));
        final cancelled = expectLater(
          previous,
          throwsA(isA<ProviderBalanceException>()),
        );
        await tester.runAsync(
          () => settings.setProviderConfig(
            _provider,
            settings.getProviderConfig(_provider).copyWith(apiKey: 'new-key'),
          ),
        );
        final current = entry.query();
        newResponse.complete(_result('new balance'));
        expect((await current).balance?.display, 'new balance');
        oldResponse.complete(_result('old balance'));
        await cancelled;
        expect(entry.value.usage?.balance?.display, 'new balance');
        expect(credentials, ['balance-key', 'new-key']);
      } finally {
        refresh.dispose();
      }
    },
  );
}
