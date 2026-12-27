class ProviderUsageWindow {
  const ProviderUsageWindow({
    required this.id,
    this.label,
    this.usedPercent,
    this.used,
    this.limit,
    this.remaining,
    this.resetsAt,
    this.duration,
    this.unit,
    this.advisory = false,
  });
  final String id;
  final String? label;
  final double? usedPercent;
  final double? used;
  final double? limit;
  final double? remaining;
  final DateTime? resetsAt;
  final Duration? duration;
  final String? unit;
  final bool advisory;

  bool get exhausted => !advisory && (usedPercent ?? 0) >= 100;
  bool get low => !advisory && (usedPercent ?? 0) >= 90;

  int? percent(bool remaining) {
    final used = usedPercent;
    if (used == null || !used.isFinite) return null;
    final rounded = used.round().clamp(0, 100);
    return remaining ? 100 - rounded : rounded;
  }
}

class ProviderUsageSnapshot {
  const ProviderUsageSnapshot({
    this.windows = const [],
    this.balance,
    required this.fetchedAt,
    this.plan,
    this.allowed,
    this.limitReached,
    this.resetCredits,
  });
  final List<ProviderUsageWindow> windows;
  final ProviderBalance? balance;

  ProviderUsageWindow? get tightest {
    ProviderUsageWindow? result;
    for (final window in windows) {
      if (window.advisory || window.usedPercent == null) continue;
      // When multiple windows block a request, it cannot resume before
      // the last of the known blocking deadlines.
      if (result == null ||
          window.usedPercent! > result.usedPercent! ||
          (result.exhausted &&
              window.exhausted &&
              window.resetsAt != null &&
              (result.resetsAt == null ||
                  window.resetsAt!.isAfter(result.resetsAt!)))) {
        result = window;
      }
    }
    return result;
  }

  bool get low => tightest?.low == true || balance?.low == true;

  final DateTime fetchedAt;
  final String? plan;
  final bool? allowed;
  final bool? limitReached;
  final int? resetCredits;

  ProviderUsageSnapshot withPlan(String plan) => ProviderUsageSnapshot(
    windows: windows,
    balance: balance,
    fetchedAt: fetchedAt,
    plan: plan,
    allowed: allowed,
    limitReached: limitReached,
    resetCredits: resetCredits,
  );

  bool get hasData =>
      balance != null ||
      windows.isNotEmpty ||
      allowed != null ||
      limitReached != null ||
      resetCredits != null;
}

/// Only a known currency has a warning threshold. A custom response can
/// contain a unit or text that must be shown verbatim.
class ProviderBalance {
  const ProviderBalance(double value, this.currency, {this.paid, this.bonus})
    : amount = value,
      text = null;
  const ProviderBalance.custom(String value)
    : text = value,
      amount = null,
      currency = null,
      paid = null,
      bonus = null;

  final double? amount;
  final String? currency;
  final double? paid;
  final double? bonus;
  final String? text;

  bool get low => switch (currency) {
    'CNY' => amount! < 5,
    'USD' => amount! < 1,
    _ => false,
  };

  String format(double value) {
    final n = value.toStringAsFixed(2);
    return switch (currency) {
      'CNY' => '¥$n',
      'USD' => '\$$n',
      null => n,
      _ => '$n $currency',
    };
  }

  String get display => text ?? format(amount!);
}
