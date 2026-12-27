import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:http/http.dart' as http;

import '../../models/model_spec.dart';
import '../../providers/settings_provider.dart';
import '../api/request_timeout.dart';
import '../api_key_manager.dart';
import '../custom_request_merger.dart';
import '../model_override_payload_parser.dart';
import '../network/inline_response.dart';
import '../network/provider_http_client.dart';

/// The same prefix serves both native and OpenAI-compatible routes.
String? llamaCppBaseUrl(String input) {
  var value = input.trim();
  if (value.isEmpty || RegExp(r'[\s\\]').hasMatch(value)) return null;
  if (!value.contains('://')) value = 'https://$value';
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.port < 1 ||
      uri.port > 65535 ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  var path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  path = path.replaceFirst(RegExp(r'/chat/completions$'), '');
  if (!path.endsWith('/v1')) path += '/v1';
  return uri.replace(path: path).toString();
}

Map _map(Object? value) => value is Map ? value : const {};
int? _limit(Object? value) => value is int && value > 0 ? value : null;
bool? _flag(Object? value) => value is bool ? value : null;

// Only these catalog facts affect the cached enrichment. Exclude private
// router arguments and other arbitrary model fields from change detection.
typedef _Facts = ({
  int? runtime,
  int? training,
  String? state,
  bool failed,
  bool? image,
  bool? video,
  bool? text,
});

_Facts _facts(Map row) {
  final meta = _map(row['meta']);
  final arch = _map(row['architecture']);
  final status = _map(row['status']);
  bool? supports(Object? values, String name) =>
      values is List && values.isNotEmpty && values.every((v) => v is String)
      ? values.contains(name)
      : null;
  return (
    runtime: _limit(meta['n_ctx']),
    training: _limit(meta['n_ctx_train']),
    state: status['value'] is String ? status['value'] as String : null,
    failed: status['failed'] == true,
    image: supports(arch['input_modalities'], 'image'),
    video: supports(arch['input_modalities'], 'video'),
    text: supports(arch['output_modalities'], 'text'),
  );
}

class LlamaCppModel {
  LlamaCppModel._(
    this.id,
    this._facts,
    Map props,
    bool? autoload, {
    required bool router,
  }) {
    final generation = _map(props['default_generation_settings']);
    final params = _map(generation['params']);
    final caps = _map(props['chat_template_caps']);
    final modalities = _map(props['modalities']);
    final state = _facts.state;
    _autoload = router && autoload == true;
    available =
        !_facts.failed &&
        !const ['incomplete', 'downloading', 'failed'].contains(state) &&
        !(autoload == false &&
            const ['unloaded', 'downloaded'].contains(state)) &&
        _facts.text != false;
    // Router context_length has meant both training and estimated context.
    runtime = state == null || state == 'loaded' || state == 'sleeping'
        ? _facts.runtime ?? _limit(generation['n_ctx'])
        : null;
    training = _facts.training;
    vision =
        _flag(modalities['vision']) ??
        (state == null || state == 'loaded' ? _facts.image : null);
    audio = _flag(modalities['audio']);
    video =
        _flag(modalities['video']) ??
        ((state == null && !router || state == 'loaded') && _facts.video == true
            ? true
            : null);
    tools = _flag(caps['supports_tools']);
    toolCalls = _flag(caps['supports_tool_calls']);
    final supported = _flag(caps['supports_reasoning_effort']);
    final levels = caps['reasoning_effort_levels'];
    final rejected = caps['reasoning_effort_rejected'];
    bool rejects(String value) => rejected is List && rejected.contains(value);
    bool accepted(String value) =>
        supported != false &&
        levels is List &&
        levels.contains(value) &&
        !rejects(value);
    efforts = List.unmodifiable([
      for (final level in ReasoningLevel.values)
        if (level.index >= ReasoningLevel.minimal.index && accepted(level.name))
          level,
    ]);
    reasoningEffort = supported ?? (efforts.isNotEmpty ? true : null);
    // The effort probe runs with thinking enabled, so a template with a
    // separate switch can omit "none". Keep only the hint, never the template.
    final template = props['chat_template'];
    thinkingSwitch = template is String && template.contains('enable_thinking');
    canDisable =
        accepted('none') ||
        accepted('off') ||
        (thinkingSwitch &&
            efforts.isNotEmpty &&
            !rejects('none') &&
            !rejects('off'));
    defaults = Map.unmodifiable({
      for (final name in const [
        'temperature',
        'top_p',
        'top_k',
        'min_p',
        'typical_p',
        'repeat_penalty',
        'presence_penalty',
        'frequency_penalty',
        'max_tokens',
        'n_predict',
      ])
        if (params[name] case final num value
            when value.isFinite &&
                (!const ['max_tokens', 'n_predict'].contains(name) ||
                    value > 0))
          name: value,
    });
  }

  final _Facts _facts;
  final String id;
  late final bool available, _autoload;
  bool get unloaded =>
      _facts.state == 'unloaded' || _facts.state == 'downloaded';
  late final int? runtime, training;
  late final bool? vision, audio, video, tools, toolCalls, reasoningEffort;
  late final List<ReasoningLevel> efforts;
  late final bool thinkingSwitch, canDisable;
  late final Map<String, num> defaults;

  // A refresh can replace the object without changing how a request is built.
  bool sameRequestAs(LlamaCppModel other) =>
      runtime == other.runtime &&
      unloaded == other.unloaded &&
      (!unloaded || _autoload == other._autoload) &&
      training == other.training &&
      _sameCapabilities(other);

  // Only an explicitly autoloading router may supply a previously unknown
  // window after the first successful POST. A known window cannot change.
  bool canAutoloadTo(LlamaCppModel live) =>
      unloaded &&
      _autoload &&
      live._autoload &&
      live._facts.state == 'loaded' &&
      live.runtime != null &&
      live.available &&
      (training == null || training == live.training) &&
      _sameCapabilities(live);

  bool _sameCapabilities(LlamaCppModel other) =>
      id == other.id &&
      vision == other.vision &&
      video == other.video &&
      supportsTools == other.supportsTools &&
      canDisable == other.canDisable &&
      thinkingSwitch == other.thinkingSwitch &&
      listEquals(efforts, other.efforts);

  bool? get supportsTools {
    if (tools == false || toolCalls == false) return false;
    return tools == true && toolCalls == true ? true : null;
  }
}

enum LlamaCppFailure implements Exception {
  connection,
  unauthorized,
  loading,
  invalid,
  unavailable,
  contextLimit,
  changed;

  @override
  String toString() => 'llama.cpp / $name';
}

/// One volatile session per configured connection. Never serialized or shared
/// across endpoints. Retiring a session also invalidates pending sends.
class LlamaCppCatalog {
  LlamaCppCatalog() : _probeHeaders = null;

  // A single-key connection test has no default group to discover with.
  // Its private catalog follows the selected logical route, even on refresh.
  LlamaCppCatalog.forProbe(this._probeHeaders);
  final Map<String, String>? _probeHeaders;

  CancelToken? _cancel;
  final _privateReads = <LlamaCppCatalog>{};
  bool _retired = false;
  Timer? _timer;
  void Function()? _notify;
  Future<bool>? _pending;
  bool _readingProps = false;
  DateTime? _enriched;
  Map<String, LlamaCppModel> _entries = const {};
  Map<String, LlamaCppModel> get entries => _entries;
  LlamaCppFailure? failure;
  bool partial = false;
  bool get busy => _pending != null;
  bool get retired => _retired;
  bool get stale =>
      failure != null ||
      _enriched == null ||
      DateTime.now().difference(_enriched!) >= const Duration(minutes: 2);

  void start(ProviderConfig config, void Function() notify) {
    if (retired) return;
    _notify = notify;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), () => refresh(config));
  }

  void retire() {
    _timer?.cancel();
    _notify = null;
    _retired = true;
    _cancel?.cancel();
    for (final read in _privateReads) {
      read.retire();
    }
  }

  // Cancel an individual waiter, never another caller's shared discovery.
  Future<bool> refresh(
    ProviderConfig config, {
    bool validate = false,
    CancelToken? cancelToken,
  }) {
    if (cancelToken != null) {
      if (cancelToken.isCancelled) {
        return Future.error(cancelToken.cancelError!);
      }
      return Future.any([
        _refresh(config, validate, cancelToken),
        cancelToken.whenCancel.then<bool>((error) => throw error),
      ]);
    }
    return _refresh(config, validate, null);
  }

  Future<bool> _refresh(
    ProviderConfig config,
    bool validate,
    CancelToken? waiter,
  ) {
    if (retired || config.llamaCatalog != this) return Future.value(false);
    _timer?.cancel();
    if (_pending case final pending?) {
      // A props read can outlive a restart. Never reuse its earlier GET for
      // a send that started after catalog validation had already finished.
      if (validate && _readingProps) {
        return pending.then((_) {
          // A canceled waiter can leave shared work running, but must
          // not start a new listing once that work finishes.
          if (waiter?.isCancelled == true) return false;
          return _refresh(config, true, waiter);
        });
      }
      return pending;
    }
    _pending = _read(config, validate).whenComplete(() {
      _readingProps = false;
      _pending = null;
      _notify?.call();
    });
    _notify?.call();
    return _pending!;
  }

  /// Resolve before selecting modalities, template controls or a context budget.
  Future<LlamaCppModel> prepare(
    ProviderConfig config,
    String id, {
    CancelToken? cancelToken,
  }) async {
    if (retired || !config.enabled) throw LlamaCppFailure.changed;
    // A previous chat can have autoloaded this router worker. Pick up its
    // runtime limits before shaping the next request.
    final cached = entries[id];
    final needsRefresh =
        stale || busy || cached == null || !cached.available || cached.unloaded;
    if (needsRefresh && !await refresh(config, cancelToken: cancelToken)) {
      throw failure ?? LlamaCppFailure.changed;
    }
    final model = entries[id];
    if (model == null || !model.available) throw LlamaCppFailure.unavailable;
    return model;
  }

  Map<String, String> _headers(ProviderConfig config, String key) =>
      CustomRequestMerger.mergeHeaders(
        base: {if (key.isNotEmpty) 'Authorization': 'Bearer $key'},
        provider: ModelOverridePayloadParser.customHeadersFromRows(
          config.customHeaders,
        ),
      );

  /// Request-specific credentials or routing headers can select a different
  /// catalog. Validate them in isolation without replacing the provider rows.
  Future<LlamaCppModel> validateModel(
    ProviderConfig config,
    String id,
    Map<String, String> headers, {
    LlamaCppModel? prepared,
    CancelToken? cancelToken,
  }) async {
    if (retired || !config.enabled) throw LlamaCppFailure.changed;
    // Kelivo adds a conversation ID to ordinary chat requests. It identifies
    // a thread, so it must neither split the catalog nor leak into discovery.
    const requestOnly = {'content-type', 'accept', 'x-conversation-id'};
    Map<String, String> route(Map<String, String> source) => {
      for (final entry in source.entries)
        if (!requestOnly.contains(entry.key.toLowerCase()))
          entry.key.toLowerCase(): entry.value,
    };
    final actual = route(headers);
    // A rotating or grouped key may equal the stored single key. Re-selecting
    // a key for validation could then check a different worker than the POST.
    final same =
        config.multiKeyEnabled != true &&
        mapEquals(actual, route(_headers(config, config.apiKey.trim())));
    final scope = same ? this : LlamaCppCatalog();
    if (!same) _privateReads.add(scope);
    try {
      final valid = same
          ? await refresh(config, validate: true, cancelToken: cancelToken)
          : await Future.any([
              scope._read(config, true, requestHeaders: actual),
              if (cancelToken != null)
                cancelToken.whenCancel.then<bool>((e) => throw e),
            ]);
      if (!valid || retired) throw scope.failure ?? LlamaCppFailure.changed;
      final live = scope.entries[id];
      if (live == null || !live.available) throw LlamaCppFailure.unavailable;
      if (prepared != null && !prepared.sameRequestAs(live)) {
        throw LlamaCppFailure.changed;
      }
      return live;
    } finally {
      if (!same) {
        _privateReads.remove(scope);
        scope.retire();
      }
    }
  }

  Future<bool> _read(
    ProviderConfig config,
    bool validate, {
    Map<String, String>? requestHeaders,
  }) async {
    final token = _cancel = CancelToken();
    final deadline = cancelOnRequestTimeout(token, const Duration(seconds: 16));
    final client = providerHttpClient(
      config,
      cancelToken: _cancel,
      timeout: const Duration(seconds: 8),
      logMode: HttpLogMode.disabled,
    );
    try {
      final base = llamaCppBaseUrl(config.baseUrl);
      if (base == null) throw LlamaCppFailure.invalid;
      final root = base.substring(0, base.length - 3);
      final headers =
          requestHeaders ??
          _probeHeaders ??
          _headers(
            config,
            ApiKeyManager().effectiveKeyForProvider(config).trim(),
          );

      Future<Map> get(String url) async {
        final request = http.Request('GET', Uri.parse(url))
          ..followRedirects = false
          ..headers.addAll(headers);
        final response = await client.send(request);
        if (response.statusCode != 200) {
          await response.stream.listen(null).cancel();
        }
        switch (response.statusCode) {
          case 200:
            // Large router catalogs and full chat templates are legitimate.
            final data = await decodeInlineResponseJson(
              response.stream,
              maxBytes: 8 * 1024 * 1024,
            );
            if (data is! Map) throw LlamaCppFailure.invalid;
            return data;
          case 401:
          case 403:
            throw LlamaCppFailure.unauthorized;
          case 503:
            throw LlamaCppFailure.loading;
          case 404:
          case 405:
            if (url == '$base/models') return get('$root/models');
        }
        throw LlamaCppFailure.connection;
      }

      final rows = (await get('$base/models'))['data'];
      if (rows is! List) throw LlamaCppFailure.invalid;
      final list = <String, _Facts>{};
      var router = rows.length > 1;
      for (final row in rows) {
        final id = _map(row)['id'];
        if (id is! String || id.trim().isEmpty || list.containsKey(id)) {
          throw LlamaCppFailure.invalid;
        }
        router |= (row as Map).containsKey('status');
        list[id] = _facts(row);
      }
      if (retired) return false;
      // Only retain allowlisted properties. A changed live limit or identity
      // invalidates enrichment even within its normal lifetime.
      // Only router enrichment is independent of the worker template.
      // A standalone worker can change its modalities under the very same ID.
      if (validate &&
          router &&
          !stale &&
          listEquals(list.keys.toList(), entries.keys.toList()) &&
          list.keys.every((id) => list[id] == entries[id]?._facts)) {
        return true;
      }
      _readingProps = true;
      Map props = const {};
      if (list.isNotEmpty) {
        try {
          props = await get('$root/props');
        } catch (_) {
          // A valid list is independently useful on restricted servers.
        }
      }
      if (retired) return false;
      checkRequestTimeout(token);
      router |= props['role'] == 'router';
      final matched =
          !router &&
          list.length == 1 &&
          props['model_alias'] == list.keys.single;
      final alias = props['model_alias'];
      if (!router &&
          list.isNotEmpty &&
          alias is String &&
          alias.isNotEmpty &&
          !matched) {
        throw LlamaCppFailure.changed;
      }
      partial = list.isNotEmpty && !router && !matched;
      _entries = Map.unmodifiable({
        for (final row in list.entries)
          row.key: LlamaCppModel._(
            row.key,
            row.value,
            matched ? props : const {},
            _flag(props['models_autoload']),
            router: router,
          ),
      });
      _enriched = DateTime.now();
      failure = null;
      return true;
    } on KeyGroupUnavailable {
      failure = LlamaCppFailure.invalid;
      return false;
    } catch (error) {
      if (!retired) {
        failure = error is LlamaCppFailure
            ? error
            : error is FormatException
            ? LlamaCppFailure.invalid
            : LlamaCppFailure.connection;
      }
      return false;
    } finally {
      deadline?.cancel();
      _cancel = null;
      client.close();
    }
  }
}
