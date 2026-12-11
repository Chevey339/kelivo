import 'token_usage.dart';
import 'media_pricing.dart';

/// Why a model request was made. Stored by name in the usage ledger.
enum UsagePurpose {
  chat,
  toolRound,
  title,
  summary,
  translate,
  ocr,
  suggestion,
  memory,
  compression,
  scheduled,
  subagent,
  media,
  other;

  static UsagePurpose parse(String name) =>
      values.asNameMap()[name] ?? UsagePurpose.other;
}

enum UsageStatus { ok, cancelled, error }

/// Who a model request is charged to in the statistics.
final class UsageAttribution {
  const UsageAttribution(
    this.purpose, {
    this.conversationId,
    this.assistantId,
    this.messageId,
  });

  final UsagePurpose purpose;
  final String? conversationId;
  final String? assistantId;
  final String? messageId;
}

/// One upstream model request, as written to the usage ledger.
final class UsageEvent {
  const UsageEvent({
    required this.timestamp,
    required this.purpose,
    required this.providerId,
    required this.modelId,
    required this.usage,
    this.assistantId,
    this.conversationId,
    this.messageId,
    this.estimated = false,
    this.status = UsageStatus.ok,
    this.durationMs,
    this.ttftMs,
    this.mediaRequestId,
    this.media,
    this.costMicros,
    this.currency,
  });

  final DateTime timestamp;
  final UsagePurpose purpose;
  final String providerId;
  final String modelId;
  final TokenUsage usage;
  final String? assistantId;
  final String? conversationId;
  final String? messageId;
  final bool estimated;
  final UsageStatus status;
  final int? durationMs;
  final int? ttftMs;
  final String? mediaRequestId;
  final MediaUsage? media;
  final int? costMicros;
  final String? currency;

  /// The local calendar day as yyyymmdd.
  int get localDay => usageLocalDay(timestamp);

  /// The same request, tied to no conversation or message.
  UsageEvent unlinked() => UsageEvent(
    timestamp: timestamp,
    purpose: purpose,
    providerId: providerId,
    modelId: modelId,
    usage: usage,
    assistantId: assistantId,
    estimated: estimated,
    status: status,
    durationMs: durationMs,
    ttftMs: ttftMs,
    mediaRequestId: mediaRequestId,
    media: media,
    costMicros: costMicros,
    currency: currency,
  );
}

int usageLocalDay(DateTime time) {
  final local = time.toLocal();
  return local.year * 10000 + local.month * 100 + local.day;
}

DateTime usageDayDate(int localDay) =>
    DateTime(localDay ~/ 10000, localDay ~/ 100 % 100, localDay % 100);
