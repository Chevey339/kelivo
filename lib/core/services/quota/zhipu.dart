import '../../models/provider_usage.dart';
import 'values.dart';

ProviderUsageSnapshot parseZhipu(Map body) {
  final data = body['data'];
  if (data is! Map || data['limits'] is! List) throw const FormatException();
  final windows = <ProviderUsageWindow>[];
  for (final row in (data['limits'] as List).whereType<Map>()) {
    final type = row['type'];
    if (type != 'TOKENS_LIMIT' &&
        type != 'CREDIT_LIMIT' &&
        type != 'TIME_LIMIT') {
      continue;
    }
    final used = amount(row['percentage']);
    final n = number(row['number'])?.toInt();
    final unit = row['unit'];
    final tools = type == 'TIME_LIMIT';
    windows.add(
      ProviderUsageWindow(
        id: unit == 5 ? 'monthly' : '$type-$unit',
        label: tools ? 'MCP' : null,
        duration: n == null || n <= 0
            ? null
            : switch (unit) {
                3 => Duration(hours: n),
                4 => Duration(days: n),
                6 => Duration(days: 7 * n),
                _ => null,
              },
        usedPercent: used,
        resetsAt: resetTime(row['nextResetTime']),
        advisory: tools,
      ),
    );
  }
  return subscription(
    windows,
    plan: data['level'] is String ? data['level'] : null,
  );
}
