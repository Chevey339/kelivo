import 'dart:io';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import '../../models/provider_usage.dart';
import '../../providers/settings_provider.dart';
import '../api/provider_request_headers.dart';
import '../auth/provider_oauth_adapter.dart' show parseKimiUsage;
import '../network/provider_http_client.dart';
import '../provider_balance_service.dart';
import 'balances.dart';
import 'minimax.dart';
import 'opencode.dart';
import 'relay.dart';
import 'values.dart';
import 'zhipu.dart';

export 'values.dart' show QuotaException, QuotaFailure;

bool canQueryUsage(ProviderConfig config) {
  if (!config.balanceEnabled) return false;
  if (config.isOAuth) return config.oauthCredentials?.requiresLogin == false;
  return config.balanceMode == BalanceMode.custom ||
      ProviderBalanceService.effectiveApiKey(config).trim().isNotEmpty;
}

ProviderUsageSnapshot parseVendorUsage(
  QuotaVendor vendor,
  String host,
  Map<String, dynamic> body,
) {
  final meta = body['base_resp'];
  final code = body['code'];
  if (code == 401 ||
      code == '401' ||
      meta is Map && meta['status_code'] == 1004) {
    throw const QuotaException(QuotaFailure.invalidKey);
  }
  if (body['success'] == false ||
      body['status'] == false ||
      body['error'] != null ||
      (code != null &&
          !const {0, 200, '0', '200', '00000'}.contains(code) &&
          !(vendor == QuotaVendor.siliconFlow && '$code' == '20000')) ||
      (meta is Map && meta['status_code'] != 0)) {
    throw const QuotaException(QuotaFailure.invalidResponse);
  }
  final data = body['data'];
  switch (vendor) {
    case QuotaVendor.openCode:
      return parseOpenCode(body);
    case QuotaVendor.kimi:
      final result = parseKimiUsage(body);
      if (result.tightest == null) throw const FormatException();
      return result;
    case QuotaVendor.zhipu:
      return parseZhipu(body);
    case QuotaVendor.miniMax:
      return parseMiniMax(body);
    default:
      if (vendor != QuotaVendor.deepSeek && data is! Map) {
        throw const FormatException();
      }
      return ProviderUsageSnapshot(
        fetchedAt: DateTime.now(),
        balance: switch (vendor) {
          QuotaVendor.deepSeek => parseDeepSeek(body),
          QuotaVendor.moonshot => parseMoonshot(data, host),
          QuotaVendor.openRouter => parseOpenRouter(data),
          QuotaVendor.siliconFlow => parseSiliconFlow(data, host),
          _ => throw const FormatException(),
        },
      );
  }
}

Future<ProviderUsageSnapshot> fetchProviderUsage(
  ProviderConfig config, {
  CancelToken? cancelToken,
  String? approvedBalanceScope,
  @visibleForTesting http.Client? clientOverride,
}) async {
  if (!canQueryUsage(config)) {
    throw const QuotaException(QuotaFailure.invalidKey);
  }
  if (config.isOAuth) throw StateError('Use the signed-in account service');
  if (config.balanceMode == BalanceMode.custom) {
    final text = await ProviderBalanceService.fetchBalance(
      config,
      cancelToken: cancelToken,
      approvedBalanceScope: approvedBalanceScope,
      clientOverride: clientOverride,
    );
    return ProviderUsageSnapshot(
      balance: ProviderBalance.custom(text),
      fetchedAt: DateTime.now(),
    );
  }

  final base = Uri.tryParse(config.baseUrl.trim());
  if (base == null ||
      base.scheme != 'https' ||
      base.host.isEmpty ||
      base.userInfo.isNotEmpty) {
    throw const QuotaException(QuotaFailure.unsafeAddress);
  }
  final vendor = config.balanceMode == BalanceMode.automatic
      ? config.quotaVendor
      : null;
  final client =
      clientOverride ??
      providerHttpClient(
        config,
        cancelToken: cancelToken,
        timeout: const Duration(seconds: 10),
        logMode: HttpLogMode.disabled,
      );
  Future<Map<String, dynamic>> get(Uri uri) async {
    final key = ProviderBalanceService.effectiveApiKey(config).trim();
    final request = http.Request('GET', uri)..followRedirects = false;
    request.headers.addAll({
      'Authorization': vendor == QuotaVendor.zhipu ? key : 'Bearer $key',
      'Accept': 'application/json',
      if (vendor == QuotaVendor.openCode) ...?providerSessionHeaders(config),
      if (vendor == QuotaVendor.openRouter) ...providerDefaultHeaders(config),
    });
    final response = await client.send(request);
    if (response.statusCode != 200) {
      await response.stream.listen(null).cancel();
      throw QuotaException(switch (response.statusCode) {
        401 => QuotaFailure.invalidKey,
        403 when vendor == QuotaVendor.openCode => QuotaFailure.noSubscription,
        403 => QuotaFailure.forbidden,
        _ => QuotaFailure.noApi,
      });
    }
    return readQuotaBody(response);
  }

  try {
    if (vendor != null) {
      return parseVendorUsage(
        vendor,
        base.host,
        await get(vendor.endpoint(base)),
      );
    }
    final balance = await config.balanceMode.readRelay(
      (path) => get(Uri.parse(base.origin + path)),
    );
    return ProviderUsageSnapshot(balance: balance, fetchedAt: DateTime.now());
  } on QuotaException {
    rethrow;
  } on IOException {
    throw const QuotaException(QuotaFailure.offline);
  } on http.ClientException {
    throw const QuotaException(QuotaFailure.offline);
  } catch (_) {
    throw const QuotaException(QuotaFailure.invalidResponse);
  } finally {
    client.close();
  }
}

Future<({BalanceMode mode, ProviderUsageSnapshot usage})> detectRelay(
  ProviderConfig config,
  CancelToken cancelToken,
) async {
  for (final mode in BalanceMode.values.where((mode) => mode.relay)) {
    if (cancelToken.isCancelled) break;
    try {
      final usage = await fetchProviderUsage(
        config.copyWith(balanceMode: mode),
        cancelToken: cancelToken,
      );
      return (mode: mode, usage: usage);
    } on QuotaException catch (e) {
      if (e.reason == QuotaFailure.unsafeAddress ||
          e.reason == QuotaFailure.offline) {
        rethrow;
      }
    }
  }
  throw const QuotaException(QuotaFailure.noApi);
}
