part of 'app_database.dart';

/// One row per upstream model request. Append-only: rows outlive the
/// conversation and message they came from, so deleting chats never rewrites
/// what was spent.
@TableIndex(name: 'idx_usage_events_day', columns: {#localDay})
@TableIndex(
  name: 'idx_usage_media_request',
  columns: {#mediaRequestId},
  unique: true,
)
class UsageEventRows extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get timestamp =>
      integer().map(const MicrosecondDateTimeConverter())();
  // The local calendar day as yyyymmdd, fixed when the request ran.
  IntColumn get localDay => integer()();
  TextColumn get purpose => text()();
  TextColumn get providerId => text()();
  TextColumn get modelId => text()();
  TextColumn get assistantId => text().withDefault(const Constant(''))();
  // Plain values, not foreign keys: the ledger must survive chat deletion.
  TextColumn get conversationId => text().nullable()();
  TextColumn get messageId => text().nullable()();
  // Input includes cache reads and writes; output includes reasoning.
  IntColumn get inputTokens => integer().withDefault(const Constant(0))();
  IntColumn get outputTokens => integer().withDefault(const Constant(0))();
  IntColumn get cacheReadTokens => integer().withDefault(const Constant(0))();
  IntColumn get cacheWriteTokens => integer().withDefault(const Constant(0))();
  IntColumn get reasoningTokens => integer().withDefault(const Constant(0))();
  // The provider reported no usage; counts were estimated locally.
  BoolColumn get estimated => boolean().withDefault(const Constant(false))();
  TextColumn get status => text().withDefault(const Constant('ok'))();
  IntColumn get durationMs => integer().nullable()();
  IntColumn get ttftMs => integer().nullable()();
  // Priced when the request finished. Null means no price was known.
  IntColumn get costMicros => integer().nullable()();
  TextColumn get currency => text().nullable()();
  // 'live' for a recorded request, 'backfill' for one imported from a
  // message that predates the ledger.
  TextColumn get source => text().withDefault(const Constant('live'))();
  TextColumn get mediaRequestId => text().nullable()();
  TextColumn get mediaUsageJson => text().nullable()();
}

/// Per-day totals of [UsageEventRows], maintained in the same transaction.
/// The statistics page reads this instead of scanning requests.
class UsageDayRows extends Table {
  IntColumn get localDay => integer()();
  TextColumn get providerId => text()();
  TextColumn get modelId => text()();
  TextColumn get purpose => text()();
  TextColumn get assistantId => text()();
  // '' groups requests without a price.
  TextColumn get currency => text()();
  IntColumn get requests => integer().withDefault(const Constant(0))();
  IntColumn get estimatedRequests => integer().withDefault(const Constant(0))();
  IntColumn get inputTokens => integer().withDefault(const Constant(0))();
  IntColumn get outputTokens => integer().withDefault(const Constant(0))();
  IntColumn get cacheReadTokens => integer().withDefault(const Constant(0))();
  IntColumn get cacheWriteTokens => integer().withDefault(const Constant(0))();
  IntColumn get reasoningTokens => integer().withDefault(const Constant(0))();
  IntColumn get costMicros => integer().withDefault(const Constant(0))();
  // Output tokens and generation time of requests whose speed is known.
  IntColumn get speedTokens => integer().withDefault(const Constant(0))();
  IntColumn get speedMs => integer().withDefault(const Constant(0))();
  IntColumn get imageCount => integer().withDefault(const Constant(0))();
  IntColumn get videoCount => integer().withDefault(const Constant(0))();
  RealColumn get videoSeconds => real().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {
    localDay,
    providerId,
    modelId,
    purpose,
    assistantId,
    currency,
  };
}
