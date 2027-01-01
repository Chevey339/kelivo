import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/models/api_keys.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/provider_usage.dart';
import 'package:Kelivo/core/services/network/provider_http_exception.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/chat_api_helpers.dart';
import 'package:Kelivo/core/services/provider_balance_service.dart';
import 'package:Kelivo/core/services/quota/exhaustion.dart';
import 'package:Kelivo/core/services/quota/query.dart';
import 'package:Kelivo/core/services/quota/relay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ProviderConfig _config(String base) => ProviderConfig(
  id: 'custom',
  name: 'Renamed',
  enabled: true,
  baseUrl: base,
  apiKey: 'fixture-token',
);

const _go = 'https://opencode.ai/inference/go/v1';
const _time = '2026-11-21T15:00:00.000Z';
// Public response shapes and synthetic values. No account data.
const _windows = {
  'usage': {
    'rolling': {'percent': 0, 'resetsAt': _time, 'status': 'ok'},
    'weekly': {'percent': 92, 'resetsAt': _time, 'status': 'ok'},
    'monthly': {'percent': 50, 'resetsAt': _time, 'status': 'ok'},
  },
};

void main() {
  test(
    'overridden chat credentials never inherit a different account reset or leak into the card',
    () {
      final usage = ProviderUsageSnapshot(
        fetchedAt: DateTime.now(),
        windows: [
          ProviderUsageWindow(
            id: 'weekly',
            usedPercent: 100,
            resetsAt: DateTime.now().add(const Duration(days: 1)),
          ),
        ],
      );
      const failure = HttpException('HTTP 429: quota_exceeded for other-key');
      const headers = [
        {'name': 'Authorization', 'value': 'Bearer other-key'},
      ];
      for (final override in [
        _config(_go).copyWith(customHeaders: headers),
        _config(_go).copyWith(
          modelOverrides: const {
            'model': {'headers': headers},
          },
        ),
        _config(_go),
      ]) {
        final part = quotaFailurePart(
          failure,
          override,
          usage,
          modelId: 'model',
          assistantHeaders:
              override.customHeaders.isEmpty && override.modelOverrides.isEmpty
              ? const {'X-API-KEY': 'other-key'}
              : null,
        )!;
        expect(part.resetsAt, isNull);
        expect(part.raw, isNot(contains('other-key')));
      }
    },
  );

  test(
    'HTTP reset metadata wins over local estimates and simultaneous limits use the later deadline',
    () {
      final now = DateTime.now();
      final first = now.add(const Duration(hours: 1));
      final last = now.add(const Duration(days: 2));
      final usage = ProviderUsageSnapshot(
        fetchedAt: now,
        windows: [
          ProviderUsageWindow(id: 'rolling', usedPercent: 100, resetsAt: first),
          ProviderUsageWindow(id: 'weekly', usedPercent: 100, resetsAt: last),
        ],
      );
      expect(usage.tightest!.id, 'weekly');
      expect(
        quotaFailurePart(
          const HttpException('HTTP 429: GoUsageLimitError'),
          _config(_go),
          usage,
        )!.resetsAt,
        last,
      );
      final seconds = first.millisecondsSinceEpoch ~/ 1000;
      final error = ProviderHttpException(
        http.Response('', 429),
        jsonEncode({
          'error': {'type': 'usage_limit_reached', 'resets_at': seconds},
        }),
      );
      expect(
        quotaFailurePart(
          error,
          _config(_go),
          usage,
        )!.resetsAt!.millisecondsSinceEpoch,
        seconds * 1000,
      );
    },
  );

  for (final base in [
    _go,
    'https://opencode.ai/zen/go',
    'https://opencode.ai/zen/go/v1/',
  ]) {
    test(
      'Go uses the official endpoint and a non-rotating key for $base',
      () async {
        final config = _config(base).copyWith(
          multiKeyEnabled: true,
          apiKeys: const [
            ApiKeyConfig(
              id: 'a',
              key: 'first',
              priority: 3,
              createdAt: 0,
              updatedAt: 0,
            ),
            ApiKeyConfig(
              id: 'b',
              key: 'preferred',
              priority: 1,
              createdAt: 0,
              updatedAt: 0,
            ),
            ApiKeyConfig(
              id: 'c',
              key: 'disabled',
              priority: 0,
              isEnabled: false,
              createdAt: 0,
              updatedAt: 0,
            ),
          ],
          customHeaders: const [
            {'name': 'x-chat-only', 'value': 'private'},
          ],
        );
        expect(config.balanceEnabled, isTrue);
        final usage = await fetchProviderUsage(
          config,
          clientOverride: MockClient((req) async {
            expect(req.url.toString(), '$_go/usage');
            expect(req.followRedirects, isFalse);
            expect(req.headers['authorization'], 'Bearer preferred');
            expect(req.headers['x-opencode-session'], isNotEmpty);
            expect(req.headers['x-chat-only'], isNull);
            return http.Response(jsonEncode(_windows), 200);
          }),
        );
        expect(usage.windows, hasLength(3));
        expect(usage.windows.first.resetsAt, isNull);
        expect(usage.tightest!.id, 'weekly');
        expect(usage.tightest!.resetsAt!.toUtc(), DateTime.parse(_time));
        expect(usage.tightest!.percent(true), 8);
        expect(usage.low, isTrue);
      },
    );
  }

  test(
    'No name-based auto query, no implicit relay or credential forwarding',
    () async {
      for (final base in [
        'https://opencode.ai/zen/v1',
        'https://opencode.ai.invalid/zen/go',
        'https://opencode.ai@relay.test/zen/go',
        'https://opencode.ai:8080/zen/go',
        'http://opencode.ai/zen/go',
        'https://other.test/v1',
        'https://api.deepseek.com/other',
      ]) {
        expect(
          canQueryUsage(_config(base).copyWith(name: 'DeepSeek')),
          isFalse,
        );
      }
      expect(canQueryUsage(_config(_go).copyWith(apiKey: '')), isFalse);
      for (final path in [
        'https://other.test/value',
        'http://opencode.ai/value',
        'https://opencode.ai:4434/value',
      ]) {
        await expectLater(
          ProviderBalanceService.fetchBalance(
            _config(
              _go,
            ).copyWith(balanceMode: BalanceMode.custom, balanceApiPath: path),
          ),
          throwsA(
            isA<QuotaException>().having(
              (e) => e.reason,
              'reason',
              QuotaFailure.unsafeAddress,
            ),
          ),
        );
      }
    },
  );

  test(
    'only the approved custom HTTPS gateway receives the balance key',
    () async {
      final config = _config('https://api.deepseek.com/v1').copyWith(
        balanceMode: BalanceMode.custom,
        balanceApiPath: 'https://gateway.test:9443/balance?account=one',
        balanceResultPath: 'balance',
        balanceHeaders: const [
          {'name': 'X-Token', 'value': '{{apiKey}}'},
          {'name': 'Host', 'value': 'different.test'},
        ],
      );
      final scope = config.balanceGateway!.scope;
      final sent = <http.Request>[];
      Future<ProviderUsageSnapshot> query(
        ProviderConfig c, {
        String? approval,
      }) => fetchProviderUsage(
        c,
        approvedBalanceScope: approval,
        clientOverride: MockClient((request) async {
          sent.add(request);
          return http.Response('{"balance":10}', 200);
        }),
      );
      final blocked = throwsA(
        isA<QuotaException>().having(
          (e) => e.reason,
          'reason',
          QuotaFailure.unsafeAddress,
        ),
      );
      await expectLater(query(config), blocked);
      for (final port in [
        '0',
        '-1',
        '65536',
        '8O80',
        '99999999999999999999999999999',
      ]) {
        final invalid = config.copyWith(
          balanceApiPath: 'https://gateway.test:$port/balance',
        );
        expect(invalid.balanceGateway, isNull);
        await expectLater(query(invalid), blocked);
      }
      for (final changed in [
        config.copyWith(id: 'another'),
        config.copyWith(baseUrl: 'https://other.test'),
        config.copyWith(balanceApiPath: 'https://other.test:9443/balance'),
        config.copyWith(balanceApiPath: 'https://gateway.test/balance'),
        config.copyWith(balanceApiPath: '//gateway.test/balance'),
        config.copyWith(balanceApiPath: 'http://gateway.test:9443/balance'),
        config.copyWith(balanceApiPath: 'http://127.0.0.1:9443/balance'),
        config.copyWith(
          balanceApiPath: 'https://user@gateway.test:9443/balance',
        ),
      ]) {
        await expectLater(query(changed, approval: scope), blocked);
      }
      expect(sent, isEmpty);
      final result = await query(config, approval: scope);
      expect(result.balance!.text, '10.00');
      expect(sent.single.url.toString(), config.balanceApiPath);
      expect(sent.single.headers['Authorization'], 'Bearer fixture-token');
      expect(sent.single.headers['X-Token'], 'fixture-token');
      expect(sent.single.headers['Host'], isNull);
      expect(sent.single.followRedirects, isFalse);
    },
  );

  test(
    'Old custom queries survive, old defaults become automatic and explicit off sticks',
    () {
      final legacy = _config(_go).toJson()..remove('balanceMode');
      final custom = ProviderConfig.fromJson({
        ...legacy,
        'balanceEnabled': true,
        'balanceBody': 'preserved',
      });
      expect(custom.balanceMode, BalanceMode.custom);
      expect(custom.balanceBody, 'preserved');
      final automatic = ProviderConfig.fromJson({
        ...legacy,
        'balanceEnabled': false,
      });
      expect(automatic.balanceMode, BalanceMode.automatic);
      expect(canQueryUsage(automatic), isTrue);
      final off = ProviderConfig.fromJson(
        custom.copyWith(balanceDisabled: true).toJson(),
      );
      expect(canQueryUsage(off), isFalse);
      expect(
        off.copyWith(balanceDisabled: false).balanceMode,
        BalanceMode.custom,
      );
    },
  );

  test(
    '401, 403, schema changes and disconnection are distinct, redirects not followed',
    () async {
      for (final (code, reason) in [
        (401, QuotaFailure.invalidKey),
        (403, QuotaFailure.noSubscription),
        (200, QuotaFailure.invalidResponse),
        (302, QuotaFailure.noApi),
        (0, QuotaFailure.offline),
      ]) {
        var calls = 0;
        await expectLater(
          fetchProviderUsage(
            _config(_go),
            clientOverride: MockClient((req) async {
              calls++;
              if (code == 0) throw const SocketException('offline');
              return http.Response(
                '{"error":"fixture-token"}',
                code,
                headers: {'location': 'https://relay.test'},
              );
            }),
          ),
          throwsA(
            isA<QuotaException>().having((e) => e.reason, 'reason', reason),
          ),
        );
        expect(calls, 1);
      }
    },
  );

  test('Balances keep the reported currency, total, and breakdown', () {
    final deep = parseVendorUsage(QuotaVendor.deepSeek, 'api.deepseek.com', {
      'balance_infos': [
        {
          'currency': 'CNY',
          'total_balance': '110.00',
          'granted_balance': '10.00',
          'topped_up_balance': '100.00',
        },
      ],
    }).balance!;
    expect(deep.display, '¥110.00');
    expect(deep.bonus, 10);
    expect(deep.paid, 100);
    final moon = parseVendorUsage(QuotaVendor.moonshot, 'api.moonshot.ai', {
      'code': 0,
      'status': true,
      'data': {
        'available_balance': 0.86,
        'cash_balance': -1,
        'voucher_balance': 1,
      },
    }).balance!;
    expect(moon.display, r'$0.86');
    expect(moon.low, isTrue);
    expect(
      parseVendorUsage(QuotaVendor.openRouter, 'openrouter.ai', {
        'data': {'total_credits': 100.50, 'total_usage': 25.75},
      }).balance!.display,
      r'$74.75',
    );
    final silicon = parseVendorUsage(
      QuotaVendor.siliconFlow,
      'api.siliconflow.cn',
      {
        'code': 20000,
        'status': true,
        'data': {'totalBalance': '5', 'balance': '3', 'chargeBalance': '2'},
      },
    ).balance!;
    expect(silicon.paid, 2);
    expect(silicon.low, isFalse);
    expect(
      () => parseVendorUsage(QuotaVendor.openRouter, 'openrouter.ai', {
        'data': {},
      }),
      throwsFormatException,
    );
  });

  test(
    'Subscription values use explicit units and discard advisory limits when ranking',
    () {
      final kimi = parseVendorUsage(QuotaVendor.kimi, 'api.kimi.com', {
        'usage': {'limit': 100, 'remaining': 77},
        'limits': [
          {
            'window': {'duration': 5, 'timeUnit': 'HOUR'},
            'detail': {'limit': 100, 'used': 90},
          },
        ],
      });
      expect(kimi.tightest!.duration, const Duration(hours: 5));
      expect(kimi.low, isTrue);
      final glm = parseVendorUsage(QuotaVendor.zhipu, 'open.bigmodel.cn', {
        'success': true,
        'data': {
          'level': 'pro',
          'limits': [
            {
              'type': 'CREDIT_LIMIT',
              'unit': 3,
              'number': 5,
              'percentage': 59.5,
              'nextResetTime': 1800000000000,
            },
            {'type': 'TIME_LIMIT', 'unit': 5, 'number': 1, 'percentage': 100},
          ],
        },
      });
      expect(glm.tightest!.percent(false), 60);
      expect(glm.tightest!.percent(true), 40);
      expect(glm.low, isFalse);
      final mini = parseVendorUsage(QuotaVendor.miniMax, 'api.minimaxi.com', {
        'base_resp': {'status_code': 0},
        'model_remains': [
          {
            'model_name': 'general',
            'current_interval_remaining_percent': 89,
            'current_weekly_remaining_percent': 5,
          },
        ],
      });
      expect(mini.tightest!.usedPercent, 95);
      expect(mini.tightest!.duration, const Duration(days: 7));
      for (final vendor in [QuotaVendor.zhipu, QuotaVendor.miniMax]) {
        expect(
          () => parseVendorUsage(vendor, 'host', {
            'code': 1000,
            'success': false,
          }),
          throwsA(isA<QuotaException>()),
        );
      }
    },
  );

  test(
    'Relay detection is scoped to its base and never guesses points as currency',
    () async {
      final cfg = _config('https://relay.test/v1');
      expect(canQueryUsage(cfg), isFalse);
      final detected = cfg.copyWith(balanceMode: BalanceMode.newApi);
      final usage = await fetchProviderUsage(
        detected,
        clientOverride: MockClient((req) async {
          expect(req.url.toString(), 'https://relay.test/api/usage/token');
          return http.Response('{"data":{"total_available":1500}}', 200);
        }),
      );
      expect(usage.balance!.display, '1500.00');
      expect(
        detected.copyWith(baseUrl: 'https://other.test/v1').balanceEnabled,
        isFalse,
      );
      expect(
        (await BalanceMode.sub2api.readRelay(
          (_) async => {
            'isValid': true,
            'quota': {'remaining': 2},
          },
        )).display,
        r'$2.00',
      );
      expect(
        (await BalanceMode.openAiBilling.readRelay(
          (path) async => path.endsWith('usage')
              ? {'total_usage': 250}
              : {'hard_limit_usd': 10},
        )).display,
        r'$7.50',
      );
    },
  );

  test(
    'Quota errors survive storage, scrub keys and never become assistant text',
    () {
      final config = _config(_go);
      final reset = DateTime.now().add(const Duration(hours: 1));
      final part = quotaFailurePart(
        UsageLimitException('limit fixture-token', reset),
        config,
        null,
      )!;
      expect(part.raw, isNot(contains(config.apiKey)));
      expect(part.resetsAt, reset);
      expect(MessagePart.fromRow(part.kind, part.encodePayload()), part);
      final msg = ChatMessage(
        role: 'assistant',
        conversationId: 'test',
        parts: [const TextPart('partial'), part],
      );
      expect(ChatMessage.fromJson(msg.toJson()).content, 'partial');
      expect(
        knownQuotaFailure(
          const HttpException('HTTP 429: temporarily throttled'),
        ),
        isFalse,
      );
      expect(
        knownQuotaFailure(const HttpException('HTTP 429: insufficient_quota')),
        isTrue,
      );
      expect(
        quotaFailurePart(
          const HttpException('HTTP 402: insufficient balance'),
          config,
          null,
        )!.balance,
        isTrue,
      );
    },
  );
}
