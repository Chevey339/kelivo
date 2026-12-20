import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/provider_oauth.dart';
import '../logging/log_redactor.dart';
import '../model_spec/model_list_metadata_cache.dart';
import '../network/provider_http_exception.dart';
import 'codex_client_version.dart';
import 'oauth_callback.dart';
import 'oauth_cancellation.dart';
import 'oauth_failure.dart';
import 'oauth_pkce.dart';
import 'claude_oauth_request.dart';

part 'claude_oauth_adapter.dart';

class OAuthLoginPrompt {
  const OAuthLoginPrompt({
    required this.url,
    this.userCode,
    this.browserAuthorization = false,
    this.submitAuthorizationCode,
  });
  final Uri url;
  final String? userCode;
  final bool browserAuthorization;
  final bool Function(String input)? submitAuthorizationCode;
}

typedef OAuthPromptHandler = Future<void> Function(OAuthLoginPrompt prompt);

class OAuthWireResponse {
  const OAuthWireResponse(
    this.status,
    this.data, {
    this.headers = const {},
    this.errorText,
  });
  final int status;
  final Map<String, dynamic> data;
  final Map<String, String> headers;

  /// A non-object error body, for adapters that recognize a provider refusal.
  final String? errorText;
  bool get ok => status >= 200 && status < 300;
}

/// Form encoding, bounded requests and redirect handling shared by adapters.
class OAuthWire {
  OAuthWire(this.client, {this.onUnauthorized});
  final http.Client client;
  final void Function()? onUnauthorized;

  Future<OAuthWireResponse> request(
    String url, {
    Map<String, String> headers = const {},
    Map<String, String>? form,
    Map<String, dynamic>? json,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final request =
        http.Request(
            form == null && json == null ? 'GET' : 'POST',
            Uri.parse(url),
          )
          ..followRedirects = false
          ..headers.addAll({'Accept': 'application/json', ...headers});
    if (form != null) request.bodyFields = form;
    if (json != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(json);
    }
    try {
      final response = await (() async {
        final streamed = await client.send(request);
        if (streamed.statusCode == 401) onUnauthorized?.call();
        return http.Response.fromStream(streamed);
      })().timeout(timeout);
      final ok = response.statusCode >= 200 && response.statusCode < 300;
      Map<String, dynamic> data = const {};
      String? errorText;
      String? body;
      try {
        body = response.body;
        final decoded = jsonDecode(body);
        if (decoded is Map) data = decoded.cast<String, dynamic>();
        if (!ok && decoded is String) errorText = decoded;
      } catch (_) {
        if (ok) {
          throw ProviderOAuthException(
            ProviderOAuthFailure.invalidResponse,
            statusCode: response.statusCode,
          );
        }
        errorText = body;
      }
      return OAuthWireResponse(
        response.statusCode,
        data,
        headers: response.headers,
        errorText: errorText,
      );
    } catch (error) {
      if (error is ProviderHttpException && error.statusCode == 401) {
        onUnauthorized?.call();
      }
      throw oauthFailure(error);
    }
  }
}

double? oauthNumber(Object? value) {
  final result = value is num ? value.toDouble() : double.tryParse('$value');
  return result?.isFinite == true ? result : null;
}

Map<String, dynamic> oauthMap(Object? value) =>
    value is Map ? value.cast<String, dynamic>() : const {};
String? oauthString(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

ProviderOAuthException _requestFailure(
  OAuthWireResponse response,
  ProviderOAuthCredentials? credentials, {
  List<String> secrets = const [],
  bool? loginRequired,
  String? textMessage,
}) {
  final data = response.data;
  final error = oauthMap(data['error']);
  final code =
      oauthString(data['code']) ??
      oauthString(error['code']) ??
      oauthString(error['type']) ??
      oauthString(data['error']);
  final messages = <String>{
    if (oauthString(textMessage) case final value?) value,
    if (oauthString(data['message']) case final value?) value,
    if (oauthString(error['message']) case final value?) value,
    if (oauthString(error['error_description']) case final value?) value,
    if (oauthString(data['detail']) case final value?) value,
    if (oauthString(data['error_description']) case final value?) value,
  };
  var quotaExceeded = {
    'insufficient_quota',
    'insufficient_balance',
    'quota_exceeded',
  }.contains(code);
  final details = data['details'];
  for (final detail
      in (details is List ? details : const []).whereType<Map>()) {
    final debug = oauthMap(detail['debug']);
    quotaExceeded |= debug['reason'] == 'REASON_QUOTA_EXCEEDED';
    if (oauthString(oauthMap(debug['localizedMessage'])['message'])
        case final value?) {
      messages.add(value);
    }
  }
  quotaExceeded |= messages.any(
    (text) => {
      'insufficient balance',
      'credits used up.',
    }.contains(text.trim().toLowerCase()),
  );

  String? sanitized(String? text) {
    if (text == null || text.isEmpty) return null;
    var value = text;
    for (final secret in [
      if (credentials != null) ...[
        credentials.accessToken,
        credentials.refreshToken,
      ],
      ...secrets,
      if (oauthString(data['access_token']) case final token?) token,
      if (oauthString(data['refresh_token']) case final token?) token,
      if (oauthString(data['id_token']) case final token?) token,
    ]) {
      if (secret.isNotEmpty) value = value.replaceAll(secret, '[redacted]');
    }
    value = LogRedactor.redactText(value)
        .replaceAll(
          RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
          '[redacted]',
        )
        .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
        .trim();
    return value.length > 400 ? '${value.substring(0, 400)}…' : value;
  }

  return ProviderOAuthException(
    (loginRequired ?? response.status == 401)
        ? ProviderOAuthFailure.loginRequired
        : quotaExceeded
        ? ProviderOAuthFailure.quotaExceeded
        : ProviderOAuthFailure.requestRejected,
    statusCode: response.status,
    code: sanitized(code),
    message: sanitized(messages.join(' · ')),
  );
}

abstract class ProviderOAuthAdapter {
  OAuthProvider get provider;
  Duration get tokenRequestTimeout => const Duration(seconds: 30);

  static ProviderOAuthAdapter forProvider(
    OAuthProvider provider, {
    String? codexVersion,
  }) => switch (provider) {
    OAuthProvider.chatgpt => ChatGptOAuthAdapter(
      clientVersion: codexVersion ?? defaultCodexClientVersion,
    ),
    OAuthProvider.grok => GrokOAuthAdapter(),
    OAuthProvider.kimi => KimiOAuthAdapter(),
    OAuthProvider.claude => ClaudeOAuthAdapter(),
  };

  Map<String, String> headers(ProviderOAuthCredentials credentials) => {
    'Authorization': 'Bearer ${credentials.accessToken}',
  };

  Future<ProviderOAuthCredentials> login(
    OAuthWire wire,
    OAuthCancellation cancellation,
    OAuthPromptHandler onPrompt, {
    bool deviceCode = true,
    OAuthUrlLauncher? launcher,
  });

  Future<String> tokenEndpoint(OAuthWire wire) async => provider.tokenEndpoint;

  Future<ProviderOAuthCredentials> refresh(
    OAuthWire wire,
    ProviderOAuthCredentials stored,
  ) => oauthAtStage(ProviderOAuthStage.refreshToken, () async {
    final response = await wire.request(
      await tokenEndpoint(wire),
      form: {
        'grant_type': 'refresh_token',
        'client_id': provider.clientId,
        'refresh_token': stored.refreshToken,
      },
      headers: tokenHeaders(stored.deviceId),
      timeout: tokenRequestTimeout,
    );
    if (!response.ok) {
      final error =
          oauthString(response.data['error']) ??
          oauthString(oauthMap(response.data['error'])['code']);
      final invalid =
          response.status == 401 ||
          {
            'invalid_grant',
            'invalid_token',
            'refresh_token_reused',
            'refresh_token_expired',
            'refresh_token_invalid',
          }.contains(error);
      final failure = _requestFailure(response, stored);
      throw ProviderOAuthException(
        invalid ? ProviderOAuthFailure.loginRequired : failure.kind,
        statusCode: response.status,
        code: failure.code,
        message: failure.message,
      );
    }
    return credentials(response.data, stored: stored);
  });

  Map<String, String> tokenHeaders(String? deviceId) => const {};

  ProviderOAuthCredentials credentials(
    Map<String, dynamic> data, {
    ProviderOAuthCredentials? stored,
    String? deviceId,
  }) {
    final access = oauthString(data['access_token']);
    final refresh = oauthString(data['refresh_token']) ?? stored?.refreshToken;
    final claims = oauthTokenClaims(access ?? '');
    final idClaims = oauthTokenClaims(oauthString(data['id_token']) ?? '');
    final auth = oauthMap(claims['https://api.openai.com/auth']);
    final idAuth = oauthMap(idClaims['https://api.openai.com/auth']);
    final profile = oauthMap(claims['https://api.openai.com/profile']);
    final idProfile = oauthMap(idClaims['https://api.openai.com/profile']);
    final expires = oauthNumber(data['expires_in']);
    final jwtExpiry = oauthNumber(claims['exp']);
    if (access == null ||
        refresh == null ||
        (expires == null &&
            (provider == OAuthProvider.chatgpt || jwtExpiry == null))) {
      throw const ProviderOAuthException(ProviderOAuthFailure.invalidResponse);
    }
    final accountId =
        oauthString(auth['chatgpt_account_id']) ??
        oauthString(idAuth['chatgpt_account_id']) ??
        (provider == OAuthProvider.chatgpt
            ? null
            : oauthString(claims['user_id']) ?? oauthString(claims['sub'])) ??
        stored?.accountId;
    var email =
        oauthString(profile['email']) ??
        oauthString(idProfile['email']) ??
        oauthString(idClaims['email']) ??
        oauthString(claims['email']) ??
        stored?.email;
    var plan =
        oauthString(auth['chatgpt_plan_type']) ??
        oauthString(idAuth['chatgpt_plan_type']) ??
        stored?.plan;
    if (provider == OAuthProvider.chatgpt) {
      email = email?.trim().toLowerCase();
      plan = plan?.trim().toLowerCase();
    }
    if (provider == OAuthProvider.chatgpt &&
        stored == null &&
        accountId == null &&
        email == null) {
      throw const ProviderOAuthException(ProviderOAuthFailure.invalidResponse);
    }
    return ProviderOAuthCredentials(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expires != null
          ? DateTime.now().add(Duration(seconds: expires.toInt()))
          : DateTime.fromMillisecondsSinceEpoch((jwtExpiry! * 1000).toInt()),
      sessionId: stored?.sessionId ?? const Uuid().v4(),
      accountId: accountId,
      email: email,
      plan: plan,
      deviceId: deviceId ?? stored?.deviceId,
    );
  }

  Future<ProviderOAuthCredentials> deviceLogin(
    OAuthWire wire,
    OAuthCancellation cancellation,
    OAuthPromptHandler onPrompt,
    String deviceUrl, {
    String? deviceId,
  }) => oauthAtStage(ProviderOAuthStage.requestDeviceCode, () async {
    final tokenUrl = await tokenEndpoint(wire);
    cancellation.check();
    final init = await wire.request(
      deviceUrl,
      form: {
        'client_id': provider.clientId,
        if (provider.scope.isNotEmpty) 'scope': provider.scope,
      },
      headers: tokenHeaders(deviceId),
    );
    final device = oauthString(init.data['device_code']);
    final userCode = oauthString(init.data['user_code']);
    final url =
        oauthString(init.data['verification_uri_complete']) ??
        oauthString(init.data['verification_uri']);
    if (!init.ok ||
        device == null ||
        userCode == null ||
        url == null ||
        Uri.tryParse(url)?.scheme != 'https') {
      throw ProviderOAuthException(
        ProviderOAuthFailure.invalidResponse,
        statusCode: init.status,
      );
    }
    cancellation.check();
    final deadline = DateTime.now().add(
      Duration(
        seconds: (oauthNumber(init.data['expires_in']) ?? 600)
            .clamp(1, 1800)
            .toInt(),
      ),
    );
    var interval = Duration(
      seconds: (oauthNumber(init.data['interval']) ?? 5).clamp(1, 60).toInt(),
    );
    await onPrompt(OAuthLoginPrompt(url: Uri.parse(url), userCode: userCode));
    return oauthAtStage(ProviderOAuthStage.waitDeviceAuthorization, () async {
      while (DateTime.now().isBefore(deadline)) {
        await cancellation.wait(interval);
        if (!DateTime.now().isBefore(deadline)) break;
        final response = await wire.request(
          tokenUrl,
          form: {
            'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
            'client_id': provider.clientId,
            'device_code': device,
          },
          headers: tokenHeaders(deviceId),
        );
        cancellation.check();
        if (response.ok && response.data['access_token'] != null) {
          return credentials(response.data, deviceId: deviceId);
        }
        final error = response.data['error'];
        if (error == 'authorization_pending') continue;
        if (error == 'slow_down') {
          interval += const Duration(seconds: 5);
          continue;
        }
        throw ProviderOAuthException(
          error == 'access_denied'
              ? ProviderOAuthFailure.denied
              : error == 'expired_token'
              ? ProviderOAuthFailure.timeout
              : ProviderOAuthFailure.invalidResponse,
          statusCode: response.status,
        );
      }
      throw const ProviderOAuthException(ProviderOAuthFailure.timeout);
    });
  });

  Future<Map<String, dynamic>> get(
    OAuthWire wire,
    String url,
    ProviderOAuthCredentials credentials,
  ) async {
    final result = await wire.request(url, headers: headers(credentials));
    if (!result.ok) {
      throw _requestFailure(result, credentials);
    }
    return result.data;
  }

  Future<List<Map<String, dynamic>>> models(
    OAuthWire wire,
    ProviderOAuthCredentials credentials,
  ) async {
    final result = await get(wire, '${provider.baseUrl}/models', credentials);
    if (result['data'] is! List) {
      throw const ProviderOAuthException(ProviderOAuthFailure.invalidResponse);
    }
    return (result['data'] as List)
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
  }

  Future<ProviderUsageSnapshot> usage(
    OAuthWire wire,
    ProviderOAuthCredentials credentials, {
    ProviderUsageSnapshot? previous,
  });
}

class ChatGptOAuthAdapter extends ProviderOAuthAdapter {
  ChatGptOAuthAdapter({this.clientVersion = defaultCodexClientVersion});

  final String clientVersion;

  @override
  OAuthProvider get provider => OAuthProvider.chatgpt;

  @override
  Duration get tokenRequestTimeout => const Duration(seconds: 15);

  @override
  Map<String, String> headers(ProviderOAuthCredentials credentials) => {
    ...super.headers(credentials),
    if (credentials.accountId case final accountId?)
      'chatgpt-account-id': accountId,
    'originator': 'kelivo',
    'version': clientVersion,
    'User-Agent': 'Kelivo',
  };

  @override
  Future<ProviderOAuthCredentials> login(
    OAuthWire wire,
    OAuthCancellation cancellation,
    OAuthPromptHandler onPrompt, {
    bool deviceCode = true,
    OAuthUrlLauncher? launcher,
  }) async {
    if (!deviceCode) {
      return _browserLogin(
        wire,
        cancellation,
        onPrompt,
        launcher ??
            (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
      );
    }
    return oauthAtStage(ProviderOAuthStage.requestDeviceCode, () async {
      final init = await wire.request(
        'https://auth.openai.com/api/accounts/deviceauth/usercode',
        json: {'client_id': provider.clientId},
        timeout: tokenRequestTimeout,
      );
      if (!init.ok) throw _requestFailure(init, null);
      final id = oauthString(init.data['device_auth_id']);
      final code = oauthString(init.data['user_code']);
      if (!init.ok || id == null || code == null) {
        throw ProviderOAuthException(
          ProviderOAuthFailure.invalidResponse,
          statusCode: init.status,
        );
      }
      cancellation.check();
      await onPrompt(
        OAuthLoginPrompt(
          url: Uri.parse('https://auth.openai.com/codex/device'),
          userCode: code,
        ),
      );
      return oauthAtStage(ProviderOAuthStage.waitDeviceAuthorization, () async {
        final interval = Duration(
          seconds:
              (oauthNumber(init.data['interval']) ?? 5).clamp(1, 60).toInt() +
              3,
        );
        // Match OMP: a quick first poll, then the advertised interval plus margin.
        for (var poll = 0; poll < 120; poll++) {
          await cancellation.wait(
            poll == 0 && interval > const Duration(seconds: 5)
                ? const Duration(seconds: 5)
                : interval,
          );
          final response = await wire.request(
            'https://auth.openai.com/api/accounts/deviceauth/token',
            json: {'device_auth_id': id, 'user_code': code},
            timeout: tokenRequestTimeout,
          );
          cancellation.check();
          if (response.status == 403 || response.status == 404) continue;
          if (!response.ok) {
            throw _requestFailure(response, null, secrets: [id, code]);
          }
          final authCode = oauthString(response.data['authorization_code']);
          final verifier = oauthString(response.data['code_verifier']);
          if (!response.ok || authCode == null || verifier == null) {
            throw ProviderOAuthException(
              ProviderOAuthFailure.invalidResponse,
              statusCode: response.status,
            );
          }
          return _exchange(
            wire,
            authCode,
            verifier,
            'https://auth.openai.com/deviceauth/callback',
          );
        }
        throw const ProviderOAuthException(ProviderOAuthFailure.timeout);
      });
    });
  }

  Future<ProviderOAuthCredentials> _browserLogin(
    OAuthWire wire,
    OAuthCancellation cancellation,
    OAuthPromptHandler onPrompt,
    OAuthUrlLauncher launcher,
  ) => oauthAtStage(ProviderOAuthStage.prepareBrowser, () async {
    final authority = Uri.parse('https://auth.openai.com');
    final preferred = Uri.parse('http://localhost:1455/auth/callback');
    OAuthCallback callback;
    try {
      callback = await openOAuthCallback(
        authority,
        loopbackRedirect: preferred,
      );
    } on SocketException {
      // Only try the second registered loopback URI, never a random port.
      callback = await openOAuthCallback(
        authority,
        loopbackRedirect: preferred.replace(port: 1457),
      );
    }
    final redirect = callback.redirectUri;
    unawaited(cancellation.whenCancelled.then((_) => callback.close()));
    return oauthAtStage(ProviderOAuthStage.browserAuthorization, () async {
      try {
        final verifier = oauthRandomString(32);
        final state = oauthRandomString(24);
        final url = Uri.https('auth.openai.com', '/oauth/authorize', {
          'response_type': 'code',
          'client_id': provider.clientId,
          'redirect_uri': redirect.toString(),
          'scope': provider.scope,
          'code_challenge': oauthPkceChallenge(verifier),
          'code_challenge_method': 'S256',
          'state': state,
          'id_token_add_organizations': 'true',
          'codex_cli_simplified_flow': 'true',
          'originator': 'kelivo',
        });
        cancellation.check();
        await onPrompt(OAuthLoginPrompt(url: url, browserAuthorization: true));
        cancellation.check();
        final received = await Future.any<Uri>([
          callback.authorize(url, const Duration(minutes: 10), launcher),
          cancellation.whenCancelled.then(
            (_) => throw const ProviderOAuthException(
              ProviderOAuthFailure.cancelled,
            ),
          ),
        ]);
        cancellation.check();
        if (received.queryParameters['state'] != state) {
          throw const ProviderOAuthException(
            ProviderOAuthFailure.invalidResponse,
          );
        }
        final code = oauthString(received.queryParameters['code']);
        if (code == null) {
          throw const ProviderOAuthException(ProviderOAuthFailure.denied);
        }
        return await _exchange(wire, code, verifier, redirect.toString());
      } on OAuthCallbackException catch (error) {
        throw ProviderOAuthException(
          error.cancelled
              ? ProviderOAuthFailure.cancelled
              : ProviderOAuthFailure.invalidResponse,
        );
      } on TimeoutException {
        throw const ProviderOAuthException(ProviderOAuthFailure.timeout);
      } finally {
        await callback.close();
      }
    });
  });

  Future<ProviderOAuthCredentials> _exchange(
    OAuthWire wire,
    String code,
    String verifier,
    String redirect,
  ) => oauthAtStage(ProviderOAuthStage.exchangeToken, () async {
    final result = await wire.request(
      provider.tokenEndpoint,
      form: {
        'grant_type': 'authorization_code',
        'client_id': provider.clientId,
        'code': code,
        'code_verifier': verifier,
        'redirect_uri': redirect,
      },
      timeout: tokenRequestTimeout,
    );
    if (!result.ok) {
      throw _requestFailure(result, null, secrets: [code, verifier]);
    }
    return credentials(result.data);
  });

  @override
  Future<List<Map<String, dynamic>>> models(
    OAuthWire wire,
    ProviderOAuthCredentials credentials,
  ) async {
    final data = await get(
      wire,
      '${provider.baseUrl}/models?client_version=$clientVersion',
      credentials,
    );
    final entries = data['models'] ?? data['data'];
    if (entries is! List) {
      throw const ProviderOAuthException(ProviderOAuthFailure.invalidResponse);
    }
    final models = <Map<String, dynamic>>[];
    for (final row in entries.whereType<Map>()) {
      final id = oauthString(row['slug']) ?? oauthString(row['id']);
      final visibility = oauthString(row['visibility'])?.trim().toLowerCase();
      if (id == null || visibility == 'hide' || visibility == 'hidden') {
        continue;
      }
      // supported_in_api describes API-key availability, not the subscription.
      models.add({...row.cast<String, dynamic>(), 'id': id});
    }
    models.sort((a, b) {
      final priority = (oauthNumber(a['priority']) ?? double.maxFinite)
          .compareTo(oauthNumber(b['priority']) ?? double.maxFinite);
      return priority != 0
          ? priority
          : (a['id'] as String).compareTo(b['id'] as String);
    });
    return models;
  }

  @override
  Future<ProviderUsageSnapshot> usage(
    OAuthWire wire,
    ProviderOAuthCredentials credentials, {
    ProviderUsageSnapshot? previous,
  }) async {
    final data = await get(
      wire,
      'https://chatgpt.com/backend-api/wham/usage',
      credentials,
    );
    final available = oauthNumber(
      oauthMap(data['rate_limit_reset_credits'])['available_count'],
    );
    if (available != null && available > 0) {
      // OMP checks the detail endpoint because /usage can retain a stale count.
      // This is read-only: never redeem a reset while querying usage.
      try {
        final detail = await get(
          wire,
          'https://chatgpt.com/backend-api/wham/rate-limit-reset-credits',
          credentials,
        );
        final reported = oauthNumber(detail['available_count']);
        final credits = detail['credits'];
        final count =
            reported?.clamp(0, double.maxFinite).toInt() ??
            (credits is List
                ? credits
                      .whereType<Map>()
                      .where(
                        (credit) =>
                            oauthString(credit['id']) != null &&
                            (credit['status'] ?? 'available') == 'available',
                      )
                      .length
                : null);
        if (count != null) {
          data['rate_limit_reset_credits'] = {'available_count': count};
        }
      } on ProviderOAuthException {
        // An optional detail failure must not hide the usage windows.
      }
    }
    return parseChatGptUsage(data);
  }
}

class GrokOAuthAdapter extends ProviderOAuthAdapter {
  @override
  OAuthProvider get provider => OAuthProvider.grok;

  @override
  Map<String, String> headers(ProviderOAuthCredentials credentials) => {
    ...super.headers(credentials),
    'X-XAI-Token-Auth': 'xai-grok-cli',
  };

  @override
  Future<String> tokenEndpoint(OAuthWire wire) async {
    final response = await wire.request(
      'https://auth.x.ai/.well-known/openid-configuration',
    );
    final endpoint = Uri.tryParse(
      oauthString(response.data['token_endpoint']) ?? '',
    );
    if (!response.ok ||
        endpoint == null ||
        endpoint.scheme != 'https' ||
        endpoint.host != 'auth.x.ai' ||
        endpoint.userInfo.isNotEmpty) {
      throw const ProviderOAuthException(ProviderOAuthFailure.invalidResponse);
    }
    return endpoint.toString();
  }

  @override
  Future<ProviderOAuthCredentials> login(
    OAuthWire wire,
    OAuthCancellation cancellation,
    OAuthPromptHandler onPrompt, {
    bool deviceCode = true,
    OAuthUrlLauncher? launcher,
  }) async {
    var value = await deviceLogin(
      wire,
      cancellation,
      onPrompt,
      'https://auth.x.ai/oauth2/device/code',
    );
    try {
      final profile = await get(
        wire,
        'https://auth.x.ai/oauth2/userinfo',
        value,
      );
      value = value.copyWith(
        email: oauthString(profile['email']),
        accountId: oauthString(profile['sub']),
      );
    } on ProviderOAuthException {
      // Userinfo is optional; a successfully exchanged token remains usable.
    }
    return value;
  }

  @override
  Future<List<Map<String, dynamic>>> models(
    OAuthWire wire,
    ProviderOAuthCredentials credentials,
  ) async {
    final catalogs = await Future.wait([
      get(wire, 'https://cli-chat-proxy.grok.com/v1/models-v2', credentials),
      get(wire, '${provider.baseUrl}/models', credentials),
    ]);
    final models = <String, Map<String, dynamic>>{};
    for (final catalog in catalogs) {
      final rows = catalog['data'];
      if (rows is! List) {
        throw const ProviderOAuthException(
          ProviderOAuthFailure.invalidResponse,
        );
      }
      for (final row in rows.whereType<Map>()) {
        final meta = oauthMap(row['_meta']);
        // Grok Build's catalog id can differ from the inference model id.
        final id =
            oauthString(row['model']) ??
            oauthString(row['modelId']) ??
            oauthString(row['id']) ??
            oauthString(meta['model']) ??
            oauthString(meta['modelId']);
        if (id == null || (row['hidden'] ?? meta['hidden']) == true) continue;
        final efforts =
            row['reasoningEfforts'] ??
            row['reasoning_efforts'] ??
            meta['reasoningEfforts'];
        final contextWindow =
            parseModelListTokenLimit(row['context_window']) ??
            parseModelListTokenLimit(row['contextWindow']) ??
            parseModelListTokenLimit(meta['contextWindow']) ??
            parseModelListTokenLimit(meta['totalContextTokens']);
        final levels = <String>[
          if (efforts is List)
            for (final effort in efforts)
              if (oauthString(effort is Map ? effort['value'] : effort)
                  case final value?)
                value,
        ];
        final model = <String, dynamic>{
          ...row.cast<String, dynamic>(),
          'id': id,
          if (contextWindow != null) 'context_window': contextWindow,
          if (levels.isNotEmpty) 'supported_reasoning_levels': levels,
        };
        final preferred = models[id];
        if (preferred == null) {
          models[id] = model;
        } else {
          _fillMissingNumbers(preferred, model);
        }
      }
    }
    final composer = models[grokComposerFastModelId];
    if (composer != null &&
        oauthString(composer['display_name']) == null &&
        oauthString(composer['name']) == null) {
      composer['display_name'] = 'Grok Composer 2.5 Fast';
    }
    return models.values.toList();
  }

  // Build owns the model row. The API list can fill gaps in its numeric data.
  static void _fillMissingNumbers(
    Map<String, dynamic> preferred,
    Map<String, dynamic> candidate,
  ) {
    final fallback = parseModelListMetadata(candidate);
    if (fallback == null) return;
    final current = parseModelListMetadata(preferred);
    if (current?.contextWindow == null && fallback.contextWindow != null) {
      preferred['context_window'] = fallback.contextWindow;
    }
    if (current?.maxOutput == null && fallback.maxOutput != null) {
      preferred['max_output'] = fallback.maxOutput;
    }
    final price = fallback.pricing;
    if (price != null) {
      preferred['cost'] = {
        if (preferred['cost'] case final Map cost) ...cost,
        'input': current?.pricing?.input ?? price.input,
        'output': current?.pricing?.output ?? price.output,
      };
    }
  }

  @override
  Future<ProviderUsageSnapshot> usage(
    OAuthWire wire,
    ProviderOAuthCredentials credentials, {
    ProviderUsageSnapshot? previous,
  }) async {
    final data = await get(
      wire,
      'https://cli-chat-proxy.grok.com/v1/billing?format=credits',
      credentials,
    );
    final weekly = parseGrokUsage(data);
    if (weekly.windows.isNotEmpty &&
        oauthMap(data['config'])['isUnifiedBillingUser'] != true) {
      return weekly;
    }
    final monthlyData = await get(
      wire,
      'https://cli-chat-proxy.grok.com/v1/billing',
      credentials,
    );
    return parseGrokUsage(data, monthlyData: monthlyData);
  }
}

class KimiOAuthAdapter extends ProviderOAuthAdapter {
  @override
  OAuthProvider get provider => OAuthProvider.kimi;

  @override
  Map<String, String> tokenHeaders(String? deviceId) => {
    'User-Agent': 'KimiCLI/1.0',
    'X-Msh-Platform': 'kimi_cli',
    'X-Msh-Version': '1.0',
    'X-Msh-Device-Name': 'Kelivo',
    'X-Msh-Device-Model': Platform.operatingSystem,
    if (deviceId != null) 'X-Msh-Device-Id': deviceId,
  };

  @override
  Map<String, String> headers(ProviderOAuthCredentials credentials) => {
    ...super.headers(credentials),
    ...tokenHeaders(credentials.deviceId),
  };

  @override
  Future<ProviderOAuthCredentials> login(
    OAuthWire wire,
    OAuthCancellation cancellation,
    OAuthPromptHandler onPrompt, {
    bool deviceCode = true,
    OAuthUrlLauncher? launcher,
  }) => deviceLogin(
    wire,
    cancellation,
    onPrompt,
    'https://auth.kimi.com/api/oauth/device_authorization',
    deviceId: const Uuid().v4().replaceAll('-', ''),
  );

  @override
  Future<ProviderUsageSnapshot> usage(
    OAuthWire wire,
    ProviderOAuthCredentials credentials, {
    ProviderUsageSnapshot? previous,
  }) async => parseKimiUsage(
    await get(wire, '${provider.baseUrl}/usages', credentials),
  );
}

DateTime? _reset(Object? value) {
  if (value is String) {
    final iso = DateTime.tryParse(value);
    if (iso != null) return iso;
  }
  final n = oauthNumber(value);
  return n == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(
          (n > 1000000000000 ? n : n * 1000).toInt(),
        );
}

ProviderUsageSnapshot parseChatGptUsage(Map<String, dynamic> data) {
  final now = DateTime.now();
  final windows = <ProviderUsageWindow>[];
  void add(Object? raw, String prefix) {
    final limits = oauthMap(raw);
    for (final key in ['primary_window', 'secondary_window']) {
      final row = oauthMap(limits[key]);
      final duration = oauthNumber(row['limit_window_seconds']);
      final usedPercent = oauthNumber(row['used_percent']);
      final resetAt = _reset(row['reset_at']);
      final resetAfter = oauthNumber(row['reset_after_seconds']);
      if (duration == null &&
          usedPercent == null &&
          resetAt == null &&
          resetAfter == null) {
        continue;
      }
      windows.add(
        ProviderUsageWindow(
          id: '$prefix$key',
          label: prefix.isEmpty ? null : prefix,
          usedPercent: usedPercent?.clamp(0, 100),
          duration: duration == null
              ? null
              : Duration(seconds: duration.toInt()),
          resetsAt:
              resetAt ??
              (resetAfter == null
                  ? null
                  : now.add(Duration(seconds: resetAfter.toInt()))),
        ),
      );
    }
  }

  add(data['rate_limit'], '');
  final additional = data['additional_rate_limits'];
  for (final row
      in (additional is List ? additional : const []).whereType<Map>()) {
    add(
      row['rate_limit'],
      oauthString(row['limit_name']) ??
          oauthString(row['metered_feature']) ??
          '',
    );
  }
  final limits = oauthMap(data['rate_limit']);
  final resetCredits = oauthNumber(
    oauthMap(data['rate_limit_reset_credits'])['available_count'],
  );
  final spendControl = oauthMap(data['spend_control']);
  final spend = oauthMap(spendControl['individual_limit']);
  final used = oauthNumber(spend['used']);
  final limit = oauthNumber(spend['limit']);
  final remaining = oauthNumber(spend['remaining']);
  final percent = used != null && limit != null && limit > 0
      ? used / limit * 100
      : oauthNumber(spend['used_percent']) ??
            (remaining != null && remaining <= 0 ? 100.0 : null);
  final hasSpendCap =
      used != null || limit != null || remaining != null || percent != null;
  final reached = spendControl['reached'] is bool
      ? spendControl['reached'] as bool
      : null;
  if (hasSpendCap) {
    final resetAfter = oauthNumber(spend['reset_after_seconds']);
    windows.add(
      ProviderUsageWindow(
        id: 'spend-cap',
        unit: 'credits',
        used: used,
        limit: limit,
        remaining: remaining,
        usedPercent: percent?.clamp(0, 100),
        resetsAt:
            _reset(spend['reset_at']) ??
            (resetAfter == null
                ? null
                : now.add(Duration(seconds: resetAfter.toInt()))),
      ),
    );
  }
  var allowed = limits['allowed'] is bool ? limits['allowed'] as bool : null;
  var limitReached = limits['limit_reached'] is bool
      ? limits['limit_reached'] as bool
      : null;
  if (data['rate_limit'] is! Map && hasSpendCap) {
    // Credit-billed seats have no plan windows. Do not infer an explicit
    // backend verdict from a rounded percentage when that verdict is absent.
    allowed = reached == null ? null : !reached;
    limitReached = reached;
  }
  final credits = oauthMap(data['credits']);
  if (limitReached == true &&
      (credits['unlimited'] == true || credits['has_credits'] == true) &&
      credits['overage_limit_reached'] != true &&
      reached != true &&
      !(reached == null && hasSpendCap && percent != null && percent >= 100)) {
    // Paid credits can cover exhausted plan windows, but not separate meters.
    allowed = true;
    limitReached = false;
  }
  return ProviderUsageSnapshot(
    windows: windows,
    fetchedAt: now,
    plan: oauthString(data['plan_type']),
    allowed: allowed,
    limitReached: limitReached,
    resetCredits: resetCredits?.clamp(0, double.maxFinite).toInt(),
  );
}

ProviderUsageSnapshot parseGrokUsage(
  Map<String, dynamic> data, {
  Map<String, dynamic>? monthlyData,
}) {
  data = oauthMap(data['config']);
  final monthly = monthlyData == null ? data : oauthMap(monthlyData['config']);
  final windows = <ProviderUsageWindow>[];
  final period = oauthMap(data['currentPeriod']);
  final start = _reset(period['start']);
  final end = _reset(period['end']);
  final validWeekly =
      start != null &&
      end != null &&
      end.isAfter(start) &&
      '${period['type']}'.toUpperCase().contains('WEEK');
  final inferred = data['creditUsagePercent'] == null;
  final rawPercent = oauthNumber(data['creditUsagePercent']);
  double? weeklyPercent;
  if (validWeekly) {
    if (inferred) {
      if (end.isAfter(DateTime.now())) weeklyPercent = 0;
    } else if (rawPercent != null && rawPercent >= 0 && rawPercent <= 100) {
      weeklyPercent = rawPercent;
    }
  }
  final monthlyLimit = oauthNumber(oauthMap(monthly['monthlyLimit'])['val']);
  final monthlyUsed = oauthNumber(oauthMap(monthly['used'])['val']);
  final hasMonthly =
      monthlyLimit != null &&
      monthlyLimit > 0 &&
      monthlyUsed != null &&
      monthlyUsed >= 0;
  final unified = data['isUnifiedBillingUser'] == true;
  final advisory =
      unified &&
      inferred &&
      weeklyPercent != null &&
      hasMonthly &&
      monthlyUsed >= monthlyLimit;
  final showWeekly =
      weeklyPercent != null &&
      (!inferred || !unified || (!hasMonthly && monthlyLimit == 0));
  void addOnDemand(Map<String, dynamic> config) {
    if (windows.any((window) => window.id == 'on-demand')) return;
    final cap = oauthNumber(oauthMap(config['onDemandCap'])['val']);
    final used = oauthNumber(oauthMap(config['onDemandUsed'])['val']);
    if (cap == null || cap <= 0 || used == null || used < 0) return;
    windows.add(
      ProviderUsageWindow(
        id: 'on-demand',
        used: used,
        limit: cap,
        usedPercent: (used / cap * 100).clamp(0, 100),
      ),
    );
  }

  if (showWeekly) {
    windows.add(
      ProviderUsageWindow(
        id: 'weekly',
        usedPercent: weeklyPercent,
        duration: const Duration(days: 7),
        resetsAt: _reset(period['end']),
      ),
    );
    for (final row
        in (data['productUsage'] as List? ?? const []).whereType<Map>()) {
      final p = oauthNumber(row['usagePercent']);
      if (p != null && p >= 0 && p <= 100) {
        windows.add(
          ProviderUsageWindow(
            id: '${row['product']}',
            label: oauthString(row['product']),
            usedPercent: p,
            resetsAt: _reset(period['end']),
          ),
        );
      }
    }
    addOnDemand(data);
  }
  if (hasMonthly) {
    windows.add(
      ProviderUsageWindow(
        id: 'monthly',
        used: monthlyUsed,
        limit: monthlyLimit,
        usedPercent: (monthlyUsed / monthlyLimit * 100).clamp(0, 100),
        resetsAt: _reset(monthly['billingPeriodEnd']),
        advisory: advisory,
      ),
    );
    addOnDemand(monthly);
  }
  final mainWindows = windows.where(
    (window) => window.id == 'weekly' || window.id == 'monthly',
  );
  final onDemandHeadroom = windows.any(
    (window) => window.id == 'on-demand' && window.used! < window.limit!,
  );
  final bool? exhausted = advisory || mainWindows.isEmpty
      ? null
      : !onDemandHeadroom &&
            mainWindows.any((window) => window.usedPercent! >= 100);
  return ProviderUsageSnapshot(
    windows: windows,
    fetchedAt: DateTime.now(),
    plan: oauthString(data['planName']) ?? oauthString(data['plan']),
    allowed: exhausted == null ? null : !exhausted,
    limitReached: exhausted,
  );
}

ProviderUsageSnapshot parseKimiUsage(Map<String, dynamic> data) {
  final windows = <ProviderUsageWindow>[];
  void add(
    Map<String, dynamic> row,
    String id, {
    Duration? duration,
    String? label,
    DateTime? resetsAt,
  }) {
    if (row.isEmpty) return;
    final limit = oauthNumber(row['limit']);
    final used =
        oauthNumber(row['used']) ??
        (limit != null && oauthNumber(row['remaining']) != null
            ? limit - oauthNumber(row['remaining'])!
            : null);
    windows.add(
      ProviderUsageWindow(
        id: id,
        label: label,
        used: used,
        limit: limit,
        usedPercent: used != null && limit != null && limit > 0
            ? used / limit * 100
            : null,
        duration: duration,
        resetsAt:
            resetsAt ??
            _reset(row['resetTime'] ?? row['reset_at'] ?? row['reset_time']),
      ),
    );
  }

  add(oauthMap(data['usage']), 'weekly', duration: const Duration(days: 7));
  add(oauthMap(data['totalQuota']), 'total');
  var i = 0;
  for (final row in (data['limits'] as List? ?? const []).whereType<Map>()) {
    final window = oauthMap(row['window']);
    final count = oauthNumber(window['duration']);
    final unit = '${window['timeUnit']}'.toUpperCase();
    final multiplier = unit.contains('MINUTE')
        ? 60
        : unit.contains('HOUR')
        ? 3600
        : unit.contains('DAY')
        ? 86400
        : unit.contains('WEEK')
        ? 604800
        : 1;
    add(
      oauthMap(row['detail'] ?? row),
      'limit-${i++}',
      duration: count == null
          ? null
          : Duration(seconds: (count * multiplier).toInt()),
      label: oauthString(row['name']),
      resetsAt: _reset(
        window['resetTime'] ?? window['reset_at'] ?? window['reset_time'],
      ),
    );
  }
  for (final entry in oauthMap(data['usages']).entries) {
    // The detailed five-hour window above is authoritative.
    if (entry.key == 'limit_5h') continue;
    final row = oauthMap(entry.value);
    final ratio = oauthNumber(row['used_ratio']);
    if (ratio == null) continue;
    windows.add(
      ProviderUsageWindow(
        id: entry.key,
        label:
            const {'limit_month_total', 'limit_month_code'}.contains(entry.key)
            ? null
            : entry.key,
        unit: 'percent',
        used: ratio.clamp(0, 1) * 100,
        limit: 100,
        usedPercent: ratio.clamp(0, 1) * 100,
        resetsAt: _reset(
          row['reset_time'] ?? row['resetTime'] ?? row['reset_at'],
        ),
      ),
    );
  }
  return ProviderUsageSnapshot(windows: windows, fetchedAt: DateTime.now());
}
