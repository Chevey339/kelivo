import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../database/usage_ledger_repository.dart';
import '../../models/media_pricing.dart';
import '../../models/usage_event.dart';
import '../../utils/model_cost.dart';

/// Queues finished model requests and writes them to the usage ledger in
/// batches, so recording never sits on a request's path.
///
/// Nothing is recorded until a ledger is attached: detached requests (tests,
/// tools that run before the database opens) cost no work at all.
final class UsageRecorder {
  UsageRecorder._();

  static final UsageRecorder instance = UsageRecorder._();

  static const _flushDelay = Duration(seconds: 2);
  static const _maxPending = 5000;

  UsageLedgerRepository? _ledger;
  final List<UsageEvent> _pending = [];
  Timer? _timer;
  Future<void> _writing = Future.value();

  /// How prices are converted for the statistics. Set from the settings.
  UsageCurrency currency = const UsageCurrency();

  /// Whether a conversation is temporary. Its requests are counted, but
  /// nothing may tie them to each other once it is gone.
  bool Function(String conversationId)? isTemporaryConversation;

  /// Bumps after each write so the statistics page knows to reload.
  final ValueNotifier<int> revision = ValueNotifier(0);

  bool get isAttached => _ledger != null;

  void attach(UsageLedgerRepository ledger) => _ledger = ledger;

  Future<bool> recoverMediaReceipt(
    String id,
    MediaUsage usage,
    ModelCost? Function(MediaUsage) priceOf,
  ) async {
    final ledger = _ledger;
    if (ledger == null) return false;
    await flush();
    if (!identical(ledger, _ledger)) return false;
    final found = await ledger.recoverMediaReceipt(id, usage, priceOf);
    if (found) revision.value++;
    return found;
  }

  /// Writes what is queued, then stops recording. Call before the database
  /// closes or is replaced.
  Future<void> detach() async {
    await flush();
    _ledger = null;
  }

  void record(UsageEvent event) {
    if (_ledger == null) return;
    final conversationId = event.conversationId;
    final temporary =
        conversationId != null &&
        (isTemporaryConversation?.call(conversationId) ?? false);
    _pending.add(temporary ? event.unlinked() : event);
    _timer ??= Timer(_flushDelay, flush);
  }

  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    final ledger = _ledger;
    if (ledger == null || _pending.isEmpty) return _writing;
    final events = List<UsageEvent>.of(_pending);
    _pending.clear();
    return _writing = _writing.then((_) async {
      try {
        await ledger.insertAll(events);
        revision.value++;
      } catch (error) {
        // Statistics must never fail a request or block shutdown. The batch
        // goes back in line for the next write, short of piling up forever.
        debugPrint('[UsageRecorder] $error');
        if (_pending.length + events.length <= _maxPending) {
          _pending.insertAll(0, events);
        }
      }
    });
  }
}
