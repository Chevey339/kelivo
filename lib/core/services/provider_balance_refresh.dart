import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/widgets.dart';
import 'package:pool/pool.dart';

import '../providers/settings_provider.dart';
import 'auth/provider_oauth_service.dart';
import 'provider_balance_service.dart';
import 'quota/query.dart';

typedef ProviderBalanceSnapshot = ({
  ProviderUsageSnapshot? usage,
  Object? error,
  bool loading,
});

/// Owns balance results and scheduling for all surfaces using these settings.
class ProviderBalanceRefresh {
  ProviderBalanceRefresh(
    this._settings, {
    @visibleForTesting
    Future<ProviderUsageSnapshot> Function(
      ProviderConfig, {
      CancelToken? cancelToken,
    })?
    fetch,
    @visibleForTesting
    Future<bool> Function(ProviderConfig) hasNetwork = _hasNetwork,
  }) : _fetch =
           fetch ??
           ((config, {cancelToken}) => fetchProviderUsage(
             config,
             cancelToken: cancelToken,
             approvedBalanceScope: _settings.approvedBalanceScope(config),
           )),
       _networkAvailable = hasNetwork {
    _settings.addListener(_syncSettings);
    _lifecycle = AppLifecycleListener(
      onStateChange: (_) {
        for (final entry in _entries.values) {
          if (_appVisible) entry._refreshStale();
          entry._schedule();
        }
      },
    );
  }

  final SettingsProvider _settings;
  final Future<ProviderUsageSnapshot> Function(
    ProviderConfig, {
    CancelToken? cancelToken,
  })
  _fetch;
  final Future<bool> Function(ProviderConfig) _networkAvailable;
  // Opening statistics can expose every provider at once. Bound background
  // probes without making a single manual check wait for the whole list.
  final _probes = Pool(4);
  final _entries = <String, ProviderBalanceEntry>{};
  late final AppLifecycleListener _lifecycle;

  bool get _appVisible => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
    _ => true,
  };

  ProviderBalanceEntry forProvider(
    String key, {
    ProviderOAuthService? oauthService,
  }) => _entries.putIfAbsent(
    key,
    () => ProviderBalanceEntry._(
      this,
      _settings.getProviderConfig(key),
      oauthService ?? ProviderOAuthService.instance,
    ),
  );

  /// A rotating chat key may belong to a different account than the key
  /// chosen for read-only polling. Never assign it the polled deadline.
  ProviderUsageSnapshot? cachedForRequest(String key, ProviderConfig sent) {
    final entry = _entries[key];
    if (entry == null ||
        sent.multiKeyEnabled == true ||
        entry.value.error != null ||
        !ProviderBalanceService.sameRequest(entry._config, sent)) {
      return null;
    }
    return entry.value.usage;
  }

  void remove(String key) => _entries.remove(key)?.dispose();

  void replyFinished(String key) {
    final entry = forProvider(key);
    entry._replyDue = clock.now().add(ProviderBalanceEntry._debounce);
    entry._schedule();
  }

  void _syncSettings() {
    for (final entry in _entries.entries) {
      entry.value._applySettings(_settings.getProviderConfig(entry.key));
    }
  }

  void dispose() {
    _settings.removeListener(_syncSettings);
    _lifecycle.dispose();
    for (final entry in _entries.values) {
      entry.dispose();
    }
    _entries.clear();
    unawaited(_probes.close());
  }

  static Future<bool> _hasNetwork(ProviderConfig config) async {
    // Local endpoints can work even while the device is disconnected.
    try {
      final host = ProviderBalanceService.balanceUri(config).host;
      if (host == 'localhost' ||
          InternetAddress.tryParse(host)?.isLoopback == true) {
        return true;
      }
    } on FormatException {
      return true;
    } on ProviderBalanceException {
      return true;
    } on QuotaException {
      return true;
    }
    final connectivity = await Connectivity().checkConnectivity();
    return !connectivity.contains(ConnectivityResult.none);
  }
}

class ProviderBalanceEntry extends ValueNotifier<ProviderBalanceSnapshot> {
  ProviderBalanceEntry._(this._owner, this._config, this._oauthService)
    : super(_empty) {
    _interval = _owner._settings.balanceRefreshIntervalFor(_config);
    _onReply = _owner._settings.balanceRefreshOnReplyFor(_config);
    final cached = _config.isOAuth && canQueryUsage(_config)
        ? _oauthService.cachedUsage(_config)
        : null;
    if (cached != null) _publish(cached);
    if (cached == null) _initialDue = clock.now().add(_debounce);
  }

  static const ProviderBalanceSnapshot _empty = (
    usage: null,
    loading: false,
    error: null,
  );
  static const _debounce = Duration(milliseconds: 500);
  static const _timeout = Duration(seconds: 20);
  static const _offlineDelay = Duration(seconds: 30);
  final ProviderBalanceRefresh _owner;
  final ProviderOAuthService _oauthService;
  ProviderConfig _config;
  late int _interval;
  late bool _onReply;
  int _visibleBadges = 0;
  bool _checkingNetwork = false;
  bool _disposed = false;
  Timer? _timer;
  DateTime? _initialDue;
  DateTime? _replyDue;
  DateTime? _lastAttempt;
  DateTime? _retryAt;
  DateTime? _offlineUntil;
  int _failures = 0;
  CancelToken? _cancelToken;
  Future<ProviderUsageSnapshot>? _inFlight;

  DateTime? _resetDue;
  (String, DateTime?)? _dismissed;
  bool get warningDismissed {
    final previous = _dismissed;
    final current = _warningKey;
    if (previous == null || current == null || previous.$1 != current.$1) {
      return false;
    }
    final oldTime = previous.$2;
    final newTime = current.$2;
    if (oldTime == null || newTime == null) return oldTime == newTime;
    // Some accounts return whole seconds relative to each fetch. Account
    // for rounding and request latency when identifying the same window.
    return oldTime.difference(newTime).abs() < const Duration(minutes: 1);
  }

  (String, DateTime?)? get _warningKey {
    final usage = value.usage;
    if (usage == null || !usage.low) return null;
    return (usage.tightest?.id ?? 'balance', usage.tightest?.resetsAt);
  }

  void dismissWarning() {
    _dismissed = _warningKey;
    notifyListeners();
  }

  void _publish(ProviderUsageSnapshot usage) {
    _resetDue = null;
    for (final window in usage.windows) {
      final reset = window.resetsAt;
      if (reset != null &&
          reset.isAfter(clock.now()) &&
          (_resetDue == null || reset.isBefore(_resetDue!))) {
        _resetDue = reset;
      }
    }
    if (!usage.low) _dismissed = null;
    value = (usage: usage, loading: false, error: null);
  }

  void acceptDetection(ProviderUsageSnapshot usage) {
    _initialDue = null;
    _retryAt = null;
    _failures = 0;
    _lastAttempt = clock.now();
    _publish(usage);
    _schedule();
  }

  void _refreshStale() {
    final at = value.usage?.fetchedAt;
    if (_inFlight == null &&
        _initialDue == null &&
        (at == null ||
            clock.now().difference(at) >= const Duration(minutes: 1))) {
      _initialDue = clock.now().add(_debounce);
    }
  }

  VoidCallback attachVisibleBadge() {
    if (_visibleBadges == 0) _refreshStale();
    _visibleBadges++;
    _schedule();
    return () {
      _visibleBadges--;
      _schedule();
    };
  }

  void _applySettings(ProviderConfig config) {
    final interval = _owner._settings.balanceRefreshIntervalFor(config);
    final onReply = _owner._settings.balanceRefreshOnReplyFor(config);
    if (identical(_config, config) &&
        _interval == interval &&
        _onReply == onReply) {
      return;
    }
    final reset =
        _config.balanceDisabled != config.balanceDisabled ||
        (!identical(_config, config) &&
            !ProviderBalanceService.sameRequest(_config, config));
    _config = config;
    _interval = interval;
    _onReply = onReply;
    if (!onReply) _replyDue = null;
    if (reset) {
      _cancelRequest();
      _initialDue = clock.now().add(_debounce);
      _replyDue = null;
      _lastAttempt = null;
      _retryAt = null;
      _offlineUntil = null;
      _failures = 0;
      _resetDue = null;
      _dismissed = null;
      value = _empty;
    }
    _schedule();
  }

  DateTime? get _nextRefresh {
    if (_disposed ||
        !_config.enabled ||
        !canQueryUsage(_config) ||
        _visibleBadges == 0 ||
        _owner._settings.needsBalanceApproval(_config) ||
        !_owner._appVisible ||
        _inFlight != null ||
        _checkingNetwork) {
      return null;
    }

    // A failed request has its own deadline, independent of normal polling.
    if (_retryAt != null) return _later(_retryAt, _offlineUntil);

    // A burst of replies can move the debounce but not the periodic deadline.
    // Starting a query consumes the pending reply refresh.
    var due = _replyDue;
    for (final next in [_initialDue, _resetDue]) {
      if (next != null && (due == null || next.isBefore(due))) due = next;
    }
    final lastAttempt = _lastAttempt;
    if (_interval > 0 && lastAttempt != null) {
      final periodic = lastAttempt.add(Duration(minutes: _interval));
      if (due == null || periodic.isBefore(due)) due = periodic;
    }
    return due == null ? null : _later(due, _offlineUntil);
  }

  static DateTime? _later(DateTime? first, DateTime? second) =>
      first == null || (second != null && second.isAfter(first))
      ? second
      : first;

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    final due = _nextRefresh;
    // Relative reset labels tick only on a visible surface. Use the same
    // timer as the next network deadline and never poll just to update text.
    final now = clock.now();
    if (_visibleBadges > 0 &&
        !_disposed &&
        _owner._appVisible &&
        (due == null || due.difference(now) > const Duration(minutes: 1)) &&
        _resetDue != null &&
        _resetDue!.difference(now).inDays < 1) {
      _timer = Timer(const Duration(minutes: 1), () {
        notifyListeners();
        _schedule();
      });
    } else if (due != null) {
      _timer = Timer(due.difference(now), _refreshIfDue);
    }
  }

  void requestRefresh() {
    if (_inFlight != null || _disposed) return;
    _retryAt = null;
    _offlineUntil = null;
    _initialDue = clock.now();
    _schedule();
  }

  Future<void> _refreshIfDue() {
    _timer = null;
    _checkingNetwork = true;
    return _owner._probes.withResource(_checkVisible);
  }

  Future<void> _checkVisible() async {
    _checkingNetwork = false;
    if (_nextRefresh == null) return;
    final config = _config;
    _checkingNetwork = true;
    var online = true;
    try {
      online = await _owner
          ._networkAvailable(config)
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Some hosts do not provide a connectivity service (e.g. NetworkManager
      // on Linux). In that case let the HTTP request detect network errors.
    } finally {
      _checkingNetwork = false;
    }
    final now = clock.now();
    final due = _nextRefresh;
    if (identical(config, _config) && due != null && !due.isAfter(now)) {
      if (online) {
        await refresh();
        return;
      }
      _offlineUntil = now.add(_offlineDelay);
      _initialDue = _offlineUntil;
      value = (
        usage: value.usage,
        loading: false,
        error: const QuotaException(QuotaFailure.offline),
      );
    }
    _schedule();
  }

  Future<void> refreshIfStale() async {
    final at = value.usage?.fetchedAt;
    if (!_owner._appVisible ||
        _disposed ||
        !canQueryUsage(_config) ||
        _owner._settings.needsBalanceApproval(_config) ||
        (_retryAt?.isAfter(clock.now()) ?? false) ||
        at != null && clock.now().difference(at) < const Duration(minutes: 1)) {
      return;
    }
    await refresh();
  }

  Future<void> refresh() async {
    try {
      await query();
    } catch (_) {
      // The entry publishes the failure alongside the previous reading.
    }
  }

  Future<ProviderUsageSnapshot> query() {
    final current = _inFlight;
    if (current != null) return current;
    _timer?.cancel();
    _timer = null;
    _initialDue = null;
    _resetDue = null;
    _replyDue = null;
    _offlineUntil = null;
    final token = CancelToken();
    _cancelToken = token;
    final request = _inFlight = _runQuery(_config, token);
    value = (usage: value.usage, error: value.error, loading: true);
    return request;
  }

  Future<ProviderUsageSnapshot> _runQuery(
    ProviderConfig config,
    CancelToken token,
  ) async {
    try {
      final usage =
          await Future<ProviderUsageSnapshot>.sync(
            () => config.isOAuth
                ? _oauthService.fetchUsage(config)
                : _owner._fetch(config, cancelToken: token),
          ).timeout(
            _timeout,
            onTimeout: () {
              token.cancel();
              throw const ProviderBalanceException('Balance request timed out');
            },
          );
      if (!identical(_cancelToken, token)) {
        throw const ProviderBalanceException('Balance request was cancelled');
      }
      _failures = 0;
      _retryAt = null;
      _publish(usage);
      return usage;
    } catch (error) {
      if (identical(_cancelToken, token)) {
        final seconds = math.min(30 << math.min(_failures++, 4), 300);
        _retryAt = clock.now().add(Duration(seconds: seconds));
        value = (usage: value.usage, loading: false, error: error);
      }
      rethrow;
    } finally {
      if (identical(_cancelToken, token)) {
        _inFlight = null;
        _cancelToken = null;
        _lastAttempt = clock.now();
        _schedule();
      }
    }
  }

  void _cancelRequest() {
    final token = _cancelToken;
    _cancelToken = null;
    _inFlight = null;
    token?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _cancelRequest();
    super.dispose();
  }
}
