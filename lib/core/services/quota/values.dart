import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../models/provider_usage.dart';

double? number(Object? value) {
  final n = value is num
      ? value.toDouble()
      : value is String
      ? double.tryParse(value)
      : null;
  return n != null && n.isFinite ? n : null;
}

double amount(Object? value) =>
    number(value) ?? (throw const FormatException());

DateTime? resetTime(Object? value) {
  if (value == null) return null;
  final epoch = number(value);
  if (epoch == null) return DateTime.tryParse('$value')?.toLocal();
  if (epoch <= 0 || epoch > 8640000000000000) return null;
  return DateTime.fromMillisecondsSinceEpoch(
    (epoch < 100000000000 ? epoch * 1000 : epoch).round(),
  );
}

ProviderUsageSnapshot subscription(
  List<ProviderUsageWindow> windows, {
  String? plan,
}) {
  if (windows.isEmpty) throw const FormatException();
  return ProviderUsageSnapshot(
    windows: windows,
    plan: plan,
    fetchedAt: DateTime.now(),
  );
}

enum QuotaFailure {
  invalidKey,
  noSubscription,
  forbidden,
  offline,
  invalidResponse,
  unsafeAddress,
  noApi,
}

class QuotaException implements Exception {
  const QuotaException(this.reason);
  final QuotaFailure reason;
}

Future<Map<String, dynamic>> readQuotaBody(
  http.StreamedResponse response,
) async {
  // Usage endpoints return small JSON objects. Bound untrusted relay replies.
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.stream) {
    if (bytes.length + chunk.length > 512 * 1024) throw const FormatException();
    bytes.add(chunk);
  }
  final decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
  if (decoded is! Map<String, dynamic>) throw const FormatException();
  return decoded;
}
