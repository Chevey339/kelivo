import 'dart:convert';
import 'dart:io' show InternetAddress;

import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:http/http.dart' as http;

import '../models/api_keys.dart';
import '../providers/settings_provider.dart';
import 'api/provider_request_headers.dart';
import 'network/provider_http_client.dart';
import 'quota/values.dart';

class ProviderBalanceException implements Exception {
  const ProviderBalanceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ProviderBalanceValueParser {
  const ProviderBalanceValueParser._();

  static String format(dynamic json, String expression) {
    final expr = expression.trim();
    if (expr.isEmpty) {
      throw const ProviderBalanceException('Balance result path is empty');
    }

    final minus = RegExp(r'\s-\s').firstMatch(expr);
    if (minus != null) {
      final left = _readNumber(json, expr.substring(0, minus.start));
      final right = _readNumber(json, expr.substring(minus.end));
      return _formatValue(left - right);
    }

    try {
      return _formatValue(_readPath(json, expr));
    } on ProviderBalanceException {
      // Give literal JSON keys containing "/" precedence over division.
      final slash = expr.lastIndexOf('/');
      if (slash < 0) rethrow;
      final divisor = double.tryParse(expr.substring(slash + 1));
      if (divisor == null) rethrow;
      if (!divisor.isFinite || divisor <= 0) {
        throw const ProviderBalanceException(
          'Balance divisor must be a finite number greater than zero',
        );
      }
      final balance = _readNumber(json, expr.substring(0, slash)) / divisor;
      if (!balance.isFinite) {
        throw const ProviderBalanceException(
          'Balance division is out of range',
        );
      }
      return _formatValue(balance);
    }
  }

  static num _readNumber(dynamic json, String path) {
    final value = _readPath(json, path);
    if (value is num) return value;
    final parsed = num.tryParse(value.toString());
    if (parsed == null) {
      throw ProviderBalanceException(
        'Balance value at "${path.trim()}" is not numeric',
      );
    }
    return parsed;
  }

  static dynamic _readPath(dynamic json, String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      throw const ProviderBalanceException('Balance result path is empty');
    }

    dynamic current = json;
    for (final part in trimmed.split('.')) {
      if (part.trim().isEmpty) {
        throw ProviderBalanceException('Invalid balance result path: $path');
      }
      current = _readPart(current, part.trim(), path);
    }
    return current;
  }

  static dynamic _readPart(dynamic current, String part, String fullPath) {
    final match = RegExp(r'^([^\[\]]+)((?:\[\d+\])*)$').firstMatch(part);
    if (match == null) {
      throw ProviderBalanceException('Invalid balance result path: $fullPath');
    }

    final key = match.group(1)!;
    if (current is! Map || !current.containsKey(key)) {
      throw ProviderBalanceException('Balance path not found: $fullPath');
    }
    current = current[key];

    final indexes = RegExp(r'\[(\d+)\]').allMatches(match.group(2) ?? '');
    for (final indexMatch in indexes) {
      final index = int.parse(indexMatch.group(1)!);
      if (current is! List || index < 0 || index >= current.length) {
        throw ProviderBalanceException('Balance path not found: $fullPath');
      }
      current = current[index];
    }

    return current;
  }

  static String _formatValue(dynamic value) {
    if (value is! num && value is! String || value.toString().trim().isEmpty) {
      throw const ProviderBalanceException('Invalid balance value');
    }
    final parsed = num.tryParse(value.toString());
    if (parsed != null && !parsed.isFinite) {
      throw const ProviderBalanceException('Invalid balance value');
    }
    if (parsed != null) return parsed.toStringAsFixed(2);
    return value.toString();
  }
}

class ProviderBalanceService {
  const ProviderBalanceService._();

  static bool sameRequest(ProviderConfig previous, ProviderConfig current) =>
      const DeepCollectionEquality().equals(
        _requestSettings(previous),
        _requestSettings(current),
      );

  static List<Object?> _requestSettings(ProviderConfig config) => [
    config.isFal,
    config.balanceMode,
    config.oauthProvider,
    config.oauthCredentials?.sessionId,
    config.oauthCredentials?.requiresLogin,
    config.baseUrl,
    config.balanceApiPath,
    config.balanceResultPath,
    config.balanceMethod,
    config.balanceHeaders,
    config.balanceBody,
    effectiveApiKey(config),
    providerDefaultHeaders(config),
    config.proxyEnabled,
    config.proxyType,
    config.proxyHost,
    config.proxyPort,
    config.proxyUsername,
    config.proxyPassword,
    config.clientCertificateId,
  ];

  static Uri balanceUri(ProviderConfig config) {
    if (config.isFal) {
      // The official account API lives on a different origin than inference.
      // Custom queue deployments keep their credentials on their own origin.
      return _balanceUri(
        config.usesOfficialFalQueue ? 'https://api.fal.ai' : config.baseUrl,
        '/v1/account/billing?expand=credits',
      );
    }
    return _balanceUri(
      config.baseUrl,
      (config.balanceApiPath ?? '/credits').trim(),
    );
  }

  static Future<String> fetchBalance(
    ProviderConfig config, {
    CancelToken? cancelToken,
    String? approvedBalanceScope,
    http.Client? clientOverride,
  }) async {
    if (!config.balanceEnabled || config.balanceMode != BalanceMode.custom) {
      throw const ProviderBalanceException('Balance query is disabled');
    }

    final uri = balanceUri(config);
    final base = balanceOrigin(Uri.tryParse(config.baseUrl));
    final origin = balanceOrigin(uri);
    final gateway = config.balanceGateway;
    final approved =
        gateway != null &&
        gateway.scope == approvedBalanceScope &&
        origin == gateway.origin;
    final local =
        uri.host == 'localhost' ||
        InternetAddress.tryParse(uri.host)?.isLoopback == true;
    if (base == null ||
        origin == null ||
        (uri.scheme != 'https' && !local) ||
        (base != origin && !config.usesOfficialFalQueue && !approved)) {
      throw const QuotaException(QuotaFailure.unsafeAddress);
    }
    final method = config.isFal ? 'GET' : config.balanceMethod;
    if (method != 'GET' && method != 'POST') {
      throw ProviderBalanceException(
        'Unsupported balance HTTP method: $method',
      );
    }
    // Custom balance payloads can contain credentials under arbitrary names.
    final client =
        clientOverride ??
        providerHttpClient(
          config,
          cancelToken: cancelToken,
          logMode: HttpLogMode.disabled,
        );
    try {
      final apiKey = effectiveApiKey(config);
      final request = http.Request(method, uri)..followRedirects = false;
      final hasBody = method == 'POST' && config.balanceBody.trim().isNotEmpty;
      request.headers.addAll({
        if (apiKey.isNotEmpty)
          'Authorization': config.isFal ? 'Key $apiKey' : 'Bearer $apiKey',
        ...providerDefaultHeaders(config),
        if (hasBody) 'Content-Type': 'application/json',
      });
      for (final header in config.balanceHeaders) {
        final name = (header['name'] ?? '').trim();
        if (name.isEmpty || name.toLowerCase() == 'host') continue;
        final value = (header['value'] ?? '')
            .replaceAll('{{apiKey}}', apiKey)
            .trim();
        // http.Request headers are case insensitive, including removals.
        if (value.isEmpty) {
          request.headers.remove(name);
        } else {
          request.headers[name] = value;
        }
      }
      if (hasBody) {
        request.bodyBytes = utf8.encode(
          config.balanceBody.replaceAll('{{apiKey}}', apiKey),
        );
      }
      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.stream.listen(null).cancel();
        throw ProviderBalanceException('HTTP ${response.statusCode}');
      }
      final decoded = await readQuotaBody(response);
      if (config.isFal) {
        if (decoded case {
          'credits': {
            'current_balance': final num amount,
            'currency': final String currency,
          },
        } when currency.trim().isNotEmpty) {
          return '${amount.toStringAsFixed(2)} ${currency.trim()}';
        }
        throw const ProviderBalanceException('Invalid fal credit balance');
      }
      final value = ProviderBalanceValueParser.format(
        decoded,
        config.balanceResultPath ?? 'data.total_usage',
      );
      if (apiKey.isNotEmpty && value.contains(apiKey)) {
        throw const ProviderBalanceException('Unexpected balance response');
      }
      return value;
    } on ProviderBalanceException {
      rethrow;
    } on FormatException {
      throw const ProviderBalanceException('Invalid balance response JSON');
    } catch (_) {
      throw const ProviderBalanceException('Balance request failed');
    } finally {
      client.close();
    }
  }

  static Uri _balanceUri(String baseUrl, String apiPath) {
    if (apiPath.isEmpty) {
      throw const ProviderBalanceException('Balance API path is empty');
    }
    final address = Uri.tryParse(apiPath);
    // Never turn a malformed gateway URL into a path on the provider.
    if (address == null || (address.hasAuthority && !address.hasScheme)) {
      throw const QuotaException(QuotaFailure.unsafeAddress);
    }
    if (address.hasScheme) return address;

    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final path = apiPath.startsWith('/') ? apiPath : '/$apiPath';
    return Uri.parse('$base$path');
  }

  static String effectiveApiKey(ProviderConfig config) {
    if (config.multiKeyEnabled == true) {
      // Polling should show one account consistently and leave chat key
      // rotation alone. Prefer the first active key at the highest priority.
      ApiKeyConfig? selected;
      for (final key in config.apiKeys ?? const <ApiKeyConfig>[]) {
        if (config.groupsById[key.groupId]?.enabled == true &&
            key.isEnabled &&
            key.status == ApiKeyStatus.active &&
            (selected == null || key.priority < selected.priority)) {
          selected = key;
        }
      }
      if (selected != null) return selected.key;
    }
    return config.apiKey;
  }
}
