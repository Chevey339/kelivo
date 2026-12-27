import '../../models/provider_usage.dart';
import 'values.dart';

ProviderUsageSnapshot parseOpenCode(Map body) {
  final usage = body['usage'];
  if (usage is! Map) throw const FormatException();
  final windows = <ProviderUsageWindow>[];
  for (final id in ['rolling', 'weekly', 'monthly']) {
    final row = usage[id];
    if (row is! Map) throw const FormatException();
    final used = amount(row['percent']);
    final reset = resetTime(row['resetsAt']);
    if (used < 0 || used > 100 || reset == null) throw const FormatException();
    windows.add(
      ProviderUsageWindow(
        id: id,
        duration: id == 'rolling' ? const Duration(hours: 5) : null,
        usedPercent: used,
        // Before the first call the server reports now + 5h on every read.
        resetsAt: id == 'rolling' && used == 0 ? null : reset,
      ),
    );
  }
  return subscription(windows);
}
