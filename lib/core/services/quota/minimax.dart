import '../../models/provider_usage.dart';
import 'values.dart';

ProviderUsageSnapshot parseMiniMax(Map body) {
  final rows = body['model_remains'];
  if (rows is! List) throw const FormatException();
  final hasGeneral = rows.any(
    (item) => item is Map && item['model_name'] == 'general',
  );
  final windows = <ProviderUsageWindow>[];
  for (final row in rows.whereType<Map>()) {
    final model = row['model_name'];
    final general = model == null || model == 'general';
    for (final period in ['interval', 'weekly']) {
      // Older count fields have no reliable used/remaining direction.
      final left = number(row['current_${period}_remaining_percent']);
      if (left == null || left < 0 || left > 100) continue;
      final weekly = period == 'weekly';
      windows.add(
        ProviderUsageWindow(
          id: '$model-$period',
          label: general ? null : '$model',
          duration: weekly ? const Duration(days: 7) : const Duration(hours: 5),
          usedPercent: 100 - left,
          resetsAt: resetTime(row[weekly ? 'weekly_end_time' : 'end_time']),
          advisory: !general && hasGeneral,
        ),
      );
    }
  }
  return subscription(windows);
}
