import '../models/message_part.dart';
import '../models/media_creation.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show RootIsolateToken;

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/common.dart' show AllowedArgumentCount, CommonDatabase;
import 'package:sqlite3/sqlite3.dart'
    as sqlite
    show Database, OpenMode, sqlite3;

import '../../features/intelligent_ui/catalog/ui_budgets.dart';
import '../../features/search/utils/searchable_text.dart';
import '../../utils/app_directories.dart';
import '../../utils/utf16_safe_cut.dart';
import 'schema_versions.dart';
import 'gen_ui_derived_schema.dart';

part 'app_database.g.dart';
part 'generation_tables.dart';
part 'usage_tables.dart';

typedef SqliteExecutionIsolateProbeResult = ({
  int samples,
  int openingIsolateCalls,
  int backgroundIsolateCalls,
});

class MicrosecondDateTimeConverter extends TypeConverter<DateTime, int> {
  const MicrosecondDateTimeConverter();

  @override
  DateTime fromSql(int fromDb) => DateTime.fromMicrosecondsSinceEpoch(fromDb);

  @override
  int toSql(DateTime value) => value.microsecondsSinceEpoch;
}

@TableIndex(
  name: 'idx_conversations_updated_at',
  columns: {
    IndexedColumn(#updatedAt, orderBy: OrderingMode.desc),
    IndexedColumn(#id, orderBy: OrderingMode.asc),
  },
)
@TableIndex(name: 'idx_conversations_assistant', columns: {#assistantId})
class ConversationRows extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  IntColumn get createdAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  TextColumn get assistantId => text().nullable()();
  IntColumn get truncateIndex => integer()
      // ignore: recursive_getters
      .check(truncateIndex.isBiggerOrEqualValue(-1))
      .withDefault(const Constant(-1))();
  TextColumn get versionSelectionsJson =>
      text().withDefault(const Constant('{}'))();
  TextColumn get summary => text().nullable()();
  IntColumn get lastSummarizedMessageCount => integer()
      // ignore: recursive_getters
      .check(lastSummarizedMessageCount.isBiggerOrEqualValue(0))
      .withDefault(const Constant(0))();
  TextColumn get chatSuggestionsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get injectedMemoryHash => text().nullable()();
  IntColumn get lastMemoryExtractedOrder => integer()
      // ignore: recursive_getters
      .check(lastMemoryExtractedOrder.isBiggerOrEqualValue(-1))
      .withDefault(const Constant(-1))();
  // Columns below are grouped by the schema version that appended them. New
  // columns must always be appended at the end of the table: only that makes
  // ALTER TABLE ADD COLUMN on a migrated database yield the same column order
  // as createAll on a fresh one — ChatDatabaseRepository validates column
  // order exactly.
  //
  // v2: per-conversation model override; null means inherit from the
  // assistant, then from the global default.
  TextColumn get chatModelProvider => text().nullable()();
  TextColumn get chatModelId => text().nullable()();
  // v3: schema-less extension point for conversation-scoped feature fields
  // (workspace binding, subagent parentage, group-chat participants, ...).
  // Keys must be feature-prefixed (e.g. "workspace.cwd"). A field that ever
  // needs an index, foreign key, or CHECK must be promoted to a real column
  // in a later additive migration instead of living here forever.
  TextColumn get extrasJson => text().withDefault(const Constant('{}'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(
  name: 'idx_messages_conversation_order',
  columns: {#conversationId, #messageOrder, #id},
)
@TableIndex(
  name: 'idx_messages_conversation_timestamp',
  columns: {#conversationId, #timestamp, #id},
)
// Day-bucketed statistics read message times without the row payload.
@TableIndex(name: 'idx_messages_timestamp', columns: {#timestamp})
@TableIndex(
  name: 'idx_messages_group',
  columns: {#conversationId, #groupId, #version, #id},
)
@TableIndex.sql(
  'CREATE INDEX idx_message_rows_streaming '
  'ON message_rows (id) WHERE is_streaming = 1',
)
class MessageRows extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId =>
      text().references(ConversationRows, #id, onDelete: KeyAction.cascade)();
  TextColumn get role =>
      text()
      // ignore: recursive_getters
      .check(role.isNotValue(''))();
  IntColumn get timestamp =>
      integer().map(const MicrosecondDateTimeConverter())();
  TextColumn get modelId => text().nullable()();
  TextColumn get providerId => text().nullable()();
  IntColumn get totalTokens => integer()
      // ignore: recursive_getters
      .check(totalTokens.isBiggerOrEqualValue(0))
      .nullable()();
  BoolColumn get isStreaming => boolean().withDefault(const Constant(false))();
  IntColumn get reasoningStartAt =>
      integer().map(const MicrosecondDateTimeConverter()).nullable()();
  IntColumn get reasoningFinishedAt =>
      integer().map(const MicrosecondDateTimeConverter()).nullable()();
  TextColumn get translation => text().nullable()();
  TextColumn get reasoningSegmentsJson => text().nullable()();
  TextColumn get groupId => text().nullable()();
  IntColumn get version => integer()
      // ignore: recursive_getters
      .check(version.isBiggerOrEqualValue(0))
      .withDefault(const Constant(0))();
  IntColumn get promptTokens => integer()
      // ignore: recursive_getters
      .check(promptTokens.isBiggerOrEqualValue(0))
      .nullable()();
  IntColumn get completionTokens => integer()
      // ignore: recursive_getters
      .check(completionTokens.isBiggerOrEqualValue(0))
      .nullable()();
  IntColumn get cachedTokens => integer()
      // ignore: recursive_getters
      .check(cachedTokens.isBiggerOrEqualValue(0))
      .nullable()();
  IntColumn get durationMs => integer()
      // ignore: recursive_getters
      .check(durationMs.isBiggerOrEqualValue(0))
      .nullable()();
  IntColumn get messageOrder =>
      integer()
      // ignore: recursive_getters
      .check(messageOrder.isBiggerOrEqualValue(0))();
  // v3: last row mutation, in support of sync/LWW. Null means "never updated
  // since insert" — readers must treat the effective value as
  // COALESCE(updated_at, timestamp). Every UPDATE path in
  // ChatDatabaseRepository is responsible for bumping it; inserts leave it
  // null on purpose so the migration needs no backfill rewrite.
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter()).nullable()();
  // v3: authoring identity when the role alone is ambiguous (group chat,
  // multi-agent, proactive letters). Null = implied by role, i.e. the
  // conversation's single assistant or the user.
  TextColumn get senderId => text().nullable()();
  // v3: schema-less extension point for message-scoped feature fields. Same
  // discipline as ConversationRows.extrasJson.
  TextColumn get extrasJson => text().withDefault(const Constant('{}'))();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {conversationId, messageOrder},
    {conversationId, groupId, version},
  ];
}

class ConversationMcpServerRows extends Table {
  TextColumn get conversationId =>
      text().references(ConversationRows, #id, onDelete: KeyAction.cascade)();
  TextColumn get serverId => text()();
  IntColumn get ordinal =>
      integer()
      // ignore: recursive_getters
      .check(ordinal.isBiggerOrEqualValue(0))();

  @override
  Set<Column<Object>> get primaryKey => {conversationId, serverId};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {conversationId, ordinal},
  ];
}

class ChatStorageMetaRows extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@TableIndex(
  name: 'idx_message_parts_revision_ordinal',
  columns: {#conversationId, #revisionId, #ordinal},
)
class MessagePartRows extends Table {
  IntColumn get partId => integer().autoIncrement()();
  TextColumn get conversationId => text()();
  TextColumn get revisionId => text()();
  IntColumn get ordinal =>
      integer()
      // ignore: recursive_getters
      .check(ordinal.isBiggerOrEqualValue(0))();
  TextColumn get kind => text().check(
    // Forward-compat: unknown future kinds persist as UnknownPart.
    // ignore: recursive_getters
    kind.isNotValue(''),
  )();
  TextColumn get payload => text()();
  IntColumn get createdAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {revisionId, ordinal},
  ];

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (revision_id) '
        'REFERENCES message_rows (id) '
        'ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED',
    'CHECK (updated_at >= created_at)',
  ];
}

@TableIndex(
  name: 'idx_provider_artifacts_revision_kind',
  columns: {#conversationId, #revisionId, #kind},
)
class ProviderArtifactRows extends Table {
  TextColumn get conversationId => text()();
  TextColumn get revisionId => text()();
  TextColumn get kind => text().check(
    // ignore: recursive_getters
    kind.isNotValue(''),
  )();
  TextColumn get payload => text()();
  IntColumn get createdAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {revisionId, kind};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (revision_id) '
        'REFERENCES message_rows (id) '
        'ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED',
    'CHECK (updated_at >= created_at)',
  ];
}

class AssetRows extends Table {
  TextColumn get id => text()();
  TextColumn get contentHash => text().unique()();
  TextColumn get path => text()();
  IntColumn get byteSize =>
      integer()
      // ignore: recursive_getters
      .check(byteSize.isBiggerOrEqualValue(0))();
  IntColumn get width => integer()
      // ignore: recursive_getters
      .check(width.isBiggerThanValue(0))
      .nullable()();
  IntColumn get height => integer()
      // ignore: recursive_getters
      .check(height.isBiggerThanValue(0))
      .nullable()();
  TextColumn get thumbnailPath => text().nullable()();
  IntColumn get createdAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  IntColumn get lastReferencedAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  // v3: schema-less extension point for asset-intrinsic metadata that later
  // media kinds need (mime type, video duration, ...). Same discipline as
  // ConversationRows.extrasJson.
  TextColumn get extrasJson => text().withDefault(const Constant('{}'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_message_assets_asset', columns: {#assetId, #revisionId})
class MessageAssetRows extends Table {
  TextColumn get conversationId => text()();
  TextColumn get revisionId =>
      text().references(MessageRows, #id, onDelete: KeyAction.cascade)();
  TextColumn get assetId =>
      text().references(AssetRows, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind =>
      text()
      // ignore: recursive_getters
      .check(kind.isNotValue(''))();

  @override
  Set<Column<Object>> get primaryKey => {revisionId, assetId, kind};
}

class AssetGcRows extends Table {
  TextColumn get assetId =>
      text().references(AssetRows, #id, onDelete: KeyAction.cascade)();
  IntColumn get notBefore =>
      integer().map(const MicrosecondDateTimeConverter())();
  IntColumn get attempts => integer()
      // ignore: recursive_getters
      .check(attempts.isBiggerOrEqualValue(0))
      .withDefault(const Constant(0))();
  IntColumn get generation => integer()
      // ignore: recursive_getters
      .check(generation.isBiggerOrEqualValue(0))
      .withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {assetId};
}

class GcAuditRows extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()();
  TextColumn get entityId => text()();
  IntColumn get completedAt =>
      integer().map(const MicrosecondDateTimeConverter())();
}

class AssetReferenceDirtyRows extends Table {
  TextColumn get revisionId =>
      text().references(MessageRows, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column<Object>> get primaryKey => {revisionId};
}

@TableIndex.sql(
  'CREATE UNIQUE INDEX idx_generation_runs_active_target '
  'ON generation_run_rows (conversation_id, target_revision_id) '
  "WHERE state IN ('preparing', 'requesting', 'streaming', 'waiting_tool')",
)
@TableIndex(
  name: 'idx_generation_runs_state_updated',
  columns: {#state, #updatedAt, #id},
)
// Cascading message deletes check references from runs in every state.
@TableIndex(
  name: 'idx_timeline_generation_target',
  columns: {#targetRevisionId},
)
class GenerationRunRows extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId =>
      text().references(ConversationRows, #id, onDelete: KeyAction.cascade)();
  TextColumn get targetRevisionId => text()();
  TextColumn get state => text().check(
    // ignore: recursive_getters
    state.isIn(const [
      'preparing',
      'requesting',
      'streaming',
      'waiting_tool',
      'completed',
      'failed',
      'cancelled',
      'interrupted',
    ]),
  )();
  IntColumn get stateRevision => integer()
      // ignore: recursive_getters
      .check(stateRevision.isBiggerOrEqualValue(0))
      .withDefault(const Constant(0))();
  IntColumn get checkpointSeq => integer()
      // ignore: recursive_getters
      .check(checkpointSeq.isBiggerOrEqualValue(0))
      .withDefault(const Constant(0))();
  TextColumn get errorCode => text().nullable()();
  IntColumn get createdAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  IntColumn get terminalAt =>
      integer().map(const MicrosecondDateTimeConverter()).nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (target_revision_id) '
        'REFERENCES message_rows (id) '
        'DEFERRABLE INITIALLY DEFERRED',
    'CHECK (updated_at >= created_at)',
    'CHECK (terminal_at IS NULL OR terminal_at >= created_at)',
    "CHECK ((state IN ('preparing', 'requesting', 'streaming', "
        "'waiting_tool') AND terminal_at IS NULL) OR "
        "(state IN ('completed', 'failed', 'cancelled', 'interrupted') "
        'AND terminal_at IS NOT NULL))',
    "CHECK (error_code IS NULL OR (length(error_code) BETWEEN 1 AND 128 "
        "AND state IN ('failed', 'cancelled', 'interrupted')))",
  ];
}

class AssistantRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ProviderRows extends Table {
  TextColumn get providerKey => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {providerKey};
}

class ProviderGroupRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class McpServerRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class WorldBookRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(
  name: 'idx_assistant_memories_assistant',
  columns: {#assistantId, #id},
)
class AssistantMemoryRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get assistantId => text()();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class QuickPhraseRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SearchServiceRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class TtsServiceRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class InstructionInjectionRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AssistantTagRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PreferenceRows extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@TableIndex(
  name: 'idx_memory_entries_visible',
  columns: {#status, #type, #scope, #assistantId},
)
@TableIndex(
  name: 'idx_memory_entries_recent',
  columns: {#status, #type, #entryUpdatedAt, #id},
)
@TableIndex(
  name: 'idx_memory_entries_dedupe',
  columns: {#scope, #assistantId, #type, #contentNormalized},
)
class MemoryEntryRows extends Table {
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get scope => text().check(
    // ignore: recursive_getters
    scope.isIn(const ['global', 'assistant']),
  )();
  TextColumn get assistantId => text().nullable()();
  TextColumn get type => text().check(
    // ignore: recursive_getters
    type.isIn(const ['identity', 'workflow', 'voice', 'instruction']),
  )();
  TextColumn get status => text().check(
    // ignore: recursive_getters
    status.isIn(const ['active', 'archived']),
  )();
  TextColumn get content => text()();
  TextColumn get contentNormalized => text()();
  IntColumn get entryCreatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  IntColumn get entryUpdatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    "CHECK ((scope = 'global' AND assistant_id IS NULL) OR "
        "(scope = 'assistant' AND assistant_id IS NOT NULL))",
    'CHECK (entry_updated_at >= entry_created_at)',
  ];
}

class UserProfileFieldRows extends Table {
  TextColumn get id => text()(); // = field key, e.g. preferred_name
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(
  name: 'idx_message_prompts_conversation_snapshot',
  columns: {#conversationId, #carriesMemorySnapshot},
)
class MessagePromptRows extends Table {
  TextColumn get revisionId => text()();
  TextColumn get conversationId => text()();
  TextColumn get payload => text()();
  BoolColumn get carriesMemorySnapshot =>
      boolean().withDefault(const Constant(false))();
  IntColumn get createdAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {revisionId};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (revision_id) '
        'REFERENCES message_rows (id) '
        'ON DELETE CASCADE',
  ];
}

/// v3: generic deletion log, written so multi-device sync can propagate
/// deletes long after they happened.
///
/// Only `scope = 'conversation'` is written today (inside
/// `ChatDatabaseRepository.deleteConversation`'s transaction, pruned at 90
/// days). Other scopes are reserved for future entity kinds. Bulk resets
/// (`clearAllData`, overwrite restore) clear this table instead of writing to
/// it: replacing the whole local state is not a cross-device deletion intent.
class TombstoneRows extends Table {
  TextColumn get scope =>
      text()
      // ignore: recursive_getters
      .check(scope.isNotValue(''))();
  TextColumn get entityId =>
      text()
      // ignore: recursive_getters
      .check(entityId.isNotValue(''))();
  IntColumn get deletedAt =>
      integer().map(const MicrosecondDateTimeConverter())();
  TextColumn get payload => text().withDefault(const Constant('{}'))();

  @override
  Set<Column<Object>> get primaryKey => {scope, entityId};
}

/// v3: shared host for future entity kinds, so a new kind of user-managed
/// entity (theme, plugin, workspace, ssh profile, generation job, ...) does
/// not require a new table and therefore no schema migration.
///
/// Structurally this is the generalisation of the thirteen per-kind business
/// tables (`assistant_rows` etc.): string id + sort_order + JSON payload +
/// updated_at, plus a `kind` discriminator and an optional `owner_id` for
/// entities scoped to another entity (mirrors
/// `assistant_memory_rows.assistant_id`). Existing kinds stay in their own
/// tables; only kinds introduced after schema 3 live here.
@TableIndex(
  name: 'idx_extension_entities_kind_order',
  columns: {#kind, #sortOrder},
)
class ExtensionEntityRows extends Table {
  TextColumn get kind =>
      text()
      // ignore: recursive_getters
      .check(kind.isNotValue(''))();
  TextColumn get id => text()();
  IntColumn get sortOrder =>
      integer()
      // ignore: recursive_getters
      .check(sortOrder.isBiggerOrEqualValue(0))();
  TextColumn get ownerId => text().nullable()();
  TextColumn get payload => text()();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {kind, id};
}

/// Per-revision UI overrides; the composite primary-key index also serves
/// owner lookups. The FTS rowid is derived and never part of durable identity.
class GenUiSurfaceStateRows extends Table {
  TextColumn get revisionId =>
      text().references(MessageRows, #id, onDelete: KeyAction.cascade)();
  TextColumn get surfaceKey =>
      text()
      // ignore: recursive_getters
      .check(surfaceKey.isNotValue(''))();
  TextColumn get sourceHash =>
      text()
      // ignore: recursive_getters
      .check(sourceHash.isNotValue(''))();
  IntColumn get stateVersion => integer()
      .check(
        const CustomExpression<bool>(
          "typeof(state_version) = 'integer' AND state_version > 0",
        ),
      )
      .withDefault(const Constant(1))();
  TextColumn get stateJson => text()
      // IS rejects missing keys instead of NULL, which SQLite CHECK accepts.
      // CASE prevents JSON functions from inspecting malformed input.
      .check(
        const CustomExpression<bool>(
          'length(CAST(state_json AS BLOB)) <= ${UiBudgets.stateBytes} AND '
          'CASE WHEN json_valid(state_json) THEN '
          "json_type(state_json) IS 'object' AND "
          "json_type(state_json, '\$.inputs') IS 'object' AND "
          "json_type(state_json, '\$.view') IS 'object' ELSE 0 END",
        ),
      )
      .withDefault(const Constant('{"inputs":{},"view":{}}'))();
  TextColumn get searchText => text()
      .check(
        const CustomExpression<bool>(
          'length(CAST(search_text AS BLOB)) <= ${UiBudgets.searchTextBytes}',
        ),
      )
      .withDefault(const Constant(''))();
  IntColumn get updatedAt =>
      integer().map(const MicrosecondDateTimeConverter())();

  @override
  Set<Column<Object>> get primaryKey => {revisionId, surfaceKey};
}

@DriftDatabase(
  include: {'gen_ui_search.drift'},
  tables: [
    ConversationRows,
    MessageRows,
    ConversationMcpServerRows,
    ChatStorageMetaRows,
    MessagePartRows,
    ProviderArtifactRows,
    AssetRows,
    MessageAssetRows,
    AssetGcRows,
    GcAuditRows,
    AssetReferenceDirtyRows,
    GenerationRunRows,
    AssistantRows,
    ProviderRows,
    ProviderGroupRows,
    McpServerRows,
    WorldBookRows,
    AssistantMemoryRows,
    QuickPhraseRows,
    SearchServiceRows,
    TtsServiceRows,
    InstructionInjectionRows,
    AssistantTagRows,
    PreferenceRows,
    MemoryEntryRows,
    UserProfileFieldRows,
    MessagePromptRows,
    TombstoneRows,
    ExtensionEntityRows,
    GenUiSurfaceStateRows,
    GenerationTopicRows,
    GenerationBatchRows,
    GenerationItemRows,
    UsageEventRows,
    UsageDayRows,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor) : _validateUpgrade = null;

  /// The upgrade worker owns this connection and its exclusive file lock.
  AppDatabase.lockedUpgrade(
    sqlite.Database database, {
    required void Function() validate,
  }) : _validateUpgrade = validate,
       super(
         NativeDatabase.opened(
           database,
           setup: _migrationSetup,
           closeUnderlyingOnClose: false,
         ),
       );

  final void Function()? _validateUpgrade;

  static const databaseFileName = 'kelivo.db';

  // Schema 1 is the first published SQLite contract; schema 2 adds the
  // per-conversation model override; schema 3 lays the extension groundwork
  // (extras_json columns, message updated_at/sender_id, tombstone_rows,
  // extension_entity_rows) so later features can ship without further
  // migrations. Schema 5 adds isolated GenUI state and its derived search index;
  // schema 4 was never published. Schema 6 adds media creation records.
  // Schema 7 indexes generation runs by target revision. Schema 8 adds the
  // usage ledger and a message time index. Schema 9 records media generation usage.
  // Every version outside
  // [publishedSchemaVersions] belongs to an unpublished or future format and
  // is rejected.
  static const currentSchemaVersion = 9;

  /// Every schema that has ever shipped. A file at any of these can be
  /// upgraded by `SchemaMigrations`; anything else is rejected outright.
  static const publishedSchemaVersions = <int>{1, 2, 3, 5, 6, 7, 8, 9};

  /// Whether a live application connection may use a file as-is: either freshly
  /// created (0) or already at the current schema.
  ///
  /// Upgrades never happen implicitly on an ordinary open — they are performed
  /// through [lockedUpgrade] for an installation or [upgradeExecutor] for a snapshot.
  static bool acceptsLiveSchema(int userVersion) =>
      userVersion == 0 || userVersion == currentSchemaVersion;
  // Keep SQLite's established 1000-page cadence explicit. At the usual 4 KiB
  // page size this starts a checkpoint around 4 MiB, but page size remains the
  // source of truth.
  static const walAutoCheckpointPages = 1000;
  // This limits retained journal/WAL storage after reset/checkpoint; it is not
  // a promise that an active WAL can never temporarily exceed 16 MiB.
  static const journalSizeLimitBytes = 16 << 20;
  static const busyTimeoutMillis = 5000;
  // Under WAL, NORMAL still guarantees crash consistency; a power loss can
  // only drop transactions since the last checkpoint, which the
  // generation-run recovery path already tolerates. FULL would add an fsync
  // per write transaction on the streaming hot path.
  static const synchronousNormal = 1;
  static const _executionIsolateProbeFunction =
      'kelivo_sqlite_on_opening_isolate';
  static const _maxExecutionIsolateProbeSamples = 1000;

  factory AppDatabase.open({File? file, bool requireExisting = false}) {
    final databaseFile = file;
    if (databaseFile != null) {
      return AppDatabase(
        _openExecutor(databaseFile, requireExisting: requireExisting),
      );
    }
    return AppDatabase(
      LazyDatabase(() async {
        final dir = await AppDirectories.getAppDataDirectory();
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        return _openExecutor(
          File('${dir.path}/$databaseFileName'),
          requireExisting: requireExisting,
        );
      }),
    );
  }

  /// A private candidate on an existing restore isolate can execute SQLite
  /// locally, without copying its message batches to a second worker.
  factory AppDatabase.onRestoreWorker(File file) =>
      AppDatabase(_openExecutor(file, onRestoreWorker: true));

  static QueryExecutor _openExecutor(
    File file, {
    bool requireExisting = false,
    bool onRestoreWorker = false,
  }) {
    if (requireExisting &&
        FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file) {
      throw StateError('database_missing_with_prior_data');
    }
    final openingIsolatePort = Isolate.current.controlPort;
    void setup(sqlite.Database database) {
      if (requireExisting && database.userVersion == 0) {
        throw StateError('database_missing_with_prior_data');
      }
      if (!AppDatabase.acceptsLiveSchema(database.userVersion)) {
        throw StateError('database_schema_version');
      }
      // This callback is registered and invoked by SQLite on drift's worker
      // isolate. Keep it non-deterministic so a multi-row profile query
      // cannot be folded into a single callback by SQLite.
      database.createFunction(
        functionName: _executionIsolateProbeFunction,
        argumentCount: const AllowedArgumentCount(0),
        deterministic: false,
        directOnly: true,
        function: (_) =>
            Isolate.current.controlPort == openingIsolatePort ? 1 : 0,
      );
      // Range previews receive lengths and presence flags, never text bodies.
      // Dart's UTF-16 length and trim semantics match in-memory selection.
      database.createFunction(
        functionName: 'kelivo_text_length',
        argumentCount: const AllowedArgumentCount(1),
        deterministic: true,
        directOnly: true,
        function: (args) => (args.single as String).length,
      );
      // Background prompts consume a trimmed prefix. Clip on this worker
      // before transferring text and keep the last Unicode scalar intact.
      database.createFunction(
        functionName: 'kelivo_trimmed_prefix',
        argumentCount: const AllowedArgumentCount(2),
        deterministic: true,
        directOnly: true,
        function: (args) {
          final text = (args[0] as String? ?? '').trim();
          final limit = args[1] as int;
          return text.length <= limit
              ? text
              : text.substring(0, utf16SafeTailStart(text, limit));
        },
      );
      database.createFunction(
        functionName: 'kelivo_timestamp_micros',
        argumentCount: const AllowedArgumentCount(1),
        deterministic: true,
        directOnly: true,
        function: (args) =>
            DateTime.parse(args.single as String).microsecondsSinceEpoch,
      );
      database.createFunction(
        functionName: 'kelivo_has_context_content',
        argumentCount: const AllowedArgumentCount(2),
        deterministic: true,
        directOnly: true,
        function: (args) {
          final kind = args[0] as String;
          final payload = args[1] as String;
          if (kind == 'text') return payload.trim().isNotEmpty ? 1 : 0;
          if (kind != 'image' && kind != 'file') return 0;
          try {
            MessagePart.fromRow(kind, payload);
            return 1;
          } on FormatException {
            return 0;
          }
        },
      );
      installSearchFunctions(database);
      database.execute('PRAGMA journal_mode = WAL;');
      database.execute('PRAGMA foreign_keys = ON;');
      database.execute('PRAGMA busy_timeout = $busyTimeoutMillis;');
      database.execute('PRAGMA synchronous = NORMAL;');
      database.execute('PRAGMA wal_autocheckpoint = $walAutoCheckpointPages;');
      database.execute('PRAGMA journal_size_limit = $journalSizeLimitBytes;');
    }

    return onRestoreWorker
        ? NativeDatabase(file, setup: setup)
        : NativeDatabase.createInBackground(file, setup: setup);
  }

  /// Registers the functions that read message text on the database worker.
  ///
  /// The search index, its excerpts and list previews are derived there, so
  /// message bodies never cross to the UI isolate to be searched or listed.
  static void installSearchFunctions(CommonDatabase database) {
    database.createFunction(
      functionName: 'kelivo_search_text',
      argumentCount: const AllowedArgumentCount(1),
      deterministic: true,
      directOnly: true,
      function: (args) => searchIndexText(args.single as String? ?? ''),
    );
    database.createFunction(
      functionName: 'kelivo_search_snippet',
      argumentCount: const AllowedArgumentCount(2),
      deterministic: true,
      directOnly: true,
      function: (args) => searchSnippet(
        args[0] as String? ?? '',
        (jsonDecode(args[1] as String) as List).cast<String>(),
      ),
    );
    database.createFunction(
      functionName: 'kelivo_preview_text',
      argumentCount: const AllowedArgumentCount(1),
      deterministic: true,
      directOnly: true,
      function: (args) => messagePreviewText(args.single as String? ?? ''),
    );
  }

  /// An executor that admits any published schema so drift's migrator can run.
  ///
  /// Only `SchemaMigrations` may use this. Every other connection goes through
  /// [_openExecutor], which rejects a file that is not already current.
  static QueryExecutor upgradeExecutor(File file) {
    // A backup worker owns its staged files until that isolate exits. Keep
    // migration on that worker so cancelling it cannot orphan another writer.
    if (RootIsolateToken.instance == null) {
      return NativeDatabase(file, setup: _migrationSetup);
    }
    return NativeDatabase.createInBackground(file, setup: _migrationSetup);
  }

  /// Setup for [upgradeExecutor].
  ///
  /// Must stay a capture-free static tear-off: `createInBackground` sends this
  /// closure to drift's worker isolate.
  ///
  /// Deliberately does not set `journal_mode = WAL`. A backup snapshot arrives
  /// in DELETE mode and has to leave in DELETE mode, and `synchronous = FULL`
  /// is the right trade for a one-shot structural rewrite.
  static void _migrationSetup(CommonDatabase database) {
    final installedSchema = database.userVersion;
    if (installedSchema != 0 &&
        !AppDatabase.publishedSchemaVersions.contains(installedSchema)) {
      throw StateError('database_schema_version');
    }
    database.execute('PRAGMA foreign_keys = ON;');
    database.execute('PRAGMA busy_timeout = $busyTimeoutMillis;');
    database.execute('PRAGMA synchronous = FULL;');
  }

  /// Samples the isolate executing callbacks on the live SQLite connection.
  ///
  /// The opening isolate is the Flutter UI isolate in the profile harness.
  Future<SqliteExecutionIsolateProbeResult> probeExecutionIsolate({
    int samples = 64,
  }) async {
    RangeError.checkValueInInterval(
      samples,
      1,
      _maxExecutionIsolateProbeSamples,
      'samples',
    );
    final row = await customSelect(
      '''
WITH RECURSIVE probe(sample) AS (
  VALUES (1)
  UNION ALL
  SELECT sample + 1 FROM probe WHERE sample < ?
)
SELECT
  COUNT(*) AS sample_count,
  COALESCE(SUM($_executionIsolateProbeFunction()), 0)
    AS opening_isolate_calls
FROM probe;
''',
      variables: [Variable.withInt(samples)],
    ).getSingle();
    final sampleCount = row.read<int>('sample_count');
    final openingIsolateCalls = row.read<int>('opening_isolate_calls');
    return (
      samples: sampleCount,
      openingIsolateCalls: openingIsolateCalls,
      backgroundIsolateCalls: sampleCount - openingIsolateCalls,
    );
  }

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // Only explicit upgrade executors admit an older file.
    onUpgrade: (m, from, to) => transaction(() async {
      await _upgrade(m, from, to);
      _validateUpgrade?.call();
    }),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
      await customStatement('PRAGMA busy_timeout = 5000;');
    },
  );

  // Older builds could stop between a DDL statement and its user_version
  // update. Resume those files without discarding any newer chat rows.
  Future<void> _addMissingColumn(
    Migrator m,
    TableInfo table,
    GeneratedColumn column,
  ) async {
    final existing = await customSelect(
      'SELECT type, "notnull", dflt_value FROM pragma_table_info(?) WHERE name = ?',
      variables: [
        Variable.withString(table.actualTableName),
        Variable.withString(column.$name),
      ],
    ).getSingleOrNull();
    if (existing == null) {
      await m.addColumn(table, column);
      return;
    }
    final context = GenerationContext.fromDb(this);
    final defaultValue = column.defaultValue;
    defaultValue?.writeInto(context);
    if (existing.read<String>('type').toUpperCase() !=
            column.type.sqlTypeName(context).toUpperCase() ||
        existing.read<int>('notnull') != (column.$nullable ? 0 : 1) ||
        existing.readNullable<String>('dflt_value') !=
            (defaultValue == null ? null : context.sql)) {
      throw StateError('database_migration_column_mismatch');
    }
  }

  Future<void> _recreateDerivedObjects(
    Migrator m,
    List<DatabaseSchemaEntity> objects,
  ) async {
    for (final object in objects) {
      if (object is Index || object is Trigger) await m.drop(object);
      await m.create(object);
    }
  }

  OnUpgrade get _upgrade => stepByStep(
    from1To2: (m, schema) async {
      await _addMissingColumn(
        m,
        schema.conversationRows,
        schema.conversationRows.chatModelProvider,
      );
      await _addMissingColumn(
        m,
        schema.conversationRows,
        schema.conversationRows.chatModelId,
      );
    },
    // Purely additive; no data rewrite. message_rows.updated_at is nullable
    // by design so no backfill is needed (null reads as "= timestamp").
    from2To3: (m, schema) async {
      await _addMissingColumn(
        m,
        schema.conversationRows,
        schema.conversationRows.extrasJson,
      );
      await _addMissingColumn(
        m,
        schema.messageRows,
        schema.messageRows.updatedAt,
      );
      await _addMissingColumn(
        m,
        schema.messageRows,
        schema.messageRows.senderId,
      );
      await _addMissingColumn(
        m,
        schema.messageRows,
        schema.messageRows.extrasJson,
      );
      await _addMissingColumn(m, schema.assetRows, schema.assetRows.extrasJson);
      await m.createTable(schema.tombstoneRows);
      await m.createTable(schema.extensionEntityRows);
      // stepByStep does not create new indexes automatically.
      await _recreateDerivedObjects(m, [schema.idxExtensionEntitiesKindOrder]);
    },
    // v4 was never published: migrate directly between the frozen snapshots.
    from3To5: (m, schema) async {
      await m.createTable(schema.genUiSurfaceStateRows);
      await customStatement(
        'DELETE FROM chat_storage_meta_rows WHERE key = ?',
        [GenUiDerivedSchema.searchBackfillKey],
      );
      // The composite PK creates the ordinary owner index with the table.
      await m.create(schema.genUiSurfaceSearch);
      await _recreateDerivedObjects(m, [
        schema.genUiStateSearchInsert,
        schema.genUiStateSearchUpdate,
        schema.genUiStateSearchDelete,
      ]);
    },
    from5To6: (m, schema) async {
      await m.createTable(schema.generationTopicRows);
      await m.createTable(schema.generationBatchRows);
      await m.createTable(schema.generationItemRows);
      await _recreateDerivedObjects(m, [
        schema.idxGenerationTopicsUpdated,
        schema.idxGenerationBatchesTopicCreated,
        schema.idxGenerationBatchesCreated,
        schema.idxGenerationBatchesStatus,
        schema.idxGenerationItemsBatchOrdinal,
        schema.idxGenerationItemsFavorite,
        schema.idxGenerationItemsModeCreated,
      ]);
    },
    from6To7: (m, schema) async {
      // An older install may have built this index lazily or kept a
      // different same-name definition from a forward-compatible backup.
      await _recreateDerivedObjects(m, [schema.idxTimelineGenerationTarget]);
    },
    from7To8: (m, schema) async {
      await m.createTable(schema.usageEventRows);
      await m.createTable(schema.usageDayRows);
      await _recreateDerivedObjects(m, [
        schema.idxUsageEventsDay,
        schema.idxMessagesTimestamp,
      ]);
      await customStatement(usageLedgerBackfillSql());
      await customStatement(usageDayRebuildSql('', false));
    },
    from8To9: (m, schema) async {
      await _addMissingColumn(
        m,
        schema.usageEventRows,
        schema.usageEventRows.mediaRequestId,
      );
      await _addMissingColumn(
        m,
        schema.usageEventRows,
        schema.usageEventRows.mediaUsageJson,
      );
      await _addMissingColumn(
        m,
        schema.usageDayRows,
        schema.usageDayRows.imageCount,
      );
      await _addMissingColumn(
        m,
        schema.usageDayRows,
        schema.usageDayRows.videoCount,
      );
      await _addMissingColumn(
        m,
        schema.usageDayRows,
        schema.usageDayRows.videoSeconds,
      );
      await _recreateDerivedObjects(m, [schema.idxUsageMediaRequest]);
    },
  );

  /// Gives the ledger the messages it has no request for: those written
  /// before it existed, and those an import brought in. Requests that never
  /// became a message (titles, translation, compression) left no trace and
  /// cannot be recovered. Costs stay null until the backfill is priced.
  /// [scope] narrows the messages with further `AND` conditions on `m`.
  static String usageLedgerBackfillSql([String scope = '']) =>
      '''
    WITH requests AS (
      SELECT m.id, COALESCE(
        CASE WHEN r.key IS NOT NULL THEN json_extract(r.value, '\$.dispatchedAtMicros')
          WHEN COALESCE(json_extract(m.extras_json, '\$."tokens.requests"'), 1) = 1
          THEN json_extract(m.extras_json, '\$."tokens.finish".dispatchedAtMicros') END,
        m.timestamp) AS timestamp, m.provider_id, m.model_id, c.assistant_id,
        m.conversation_id, r.key AS round_index,
        CASE WHEN json_valid(c.extras_json)
          THEN json_extract(c.extras_json, '\$.subagent.parent') END AS parent_id,
        CASE WHEN r.key IS NULL THEN m.duration_ms END AS duration_ms,
        COALESCE(CASE WHEN r.key IS NULL THEN m.prompt_tokens
          ELSE json_extract(r.value, '\$.promptTokens') END, 0) AS prompt,
        COALESCE(CASE WHEN r.key IS NULL THEN m.completion_tokens
          ELSE json_extract(r.value, '\$.completionTokens') END, 0) AS completion,
        COALESCE(CASE WHEN r.key IS NULL THEN m.total_tokens
          ELSE json_extract(r.value, '\$.totalTokens') END, 0) AS total,
        COALESCE(CASE WHEN r.key IS NULL THEN m.cached_tokens
          ELSE json_extract(r.value, '\$.cachedTokens') END, 0) AS cached,
        COALESCE(CASE WHEN r.key IS NULL
          THEN CAST(json_extract(m.extras_json, '\$."tokens.cacheWrite"') AS INTEGER)
          ELSE json_extract(r.value, '\$.cacheWriteTokens') END, 0) AS written,
        COALESCE(CASE WHEN r.key IS NULL
          THEN CAST(json_extract(m.extras_json, '\$."tokens.reasoning"') AS INTEGER)
          ELSE json_extract(r.value, '\$.reasoningTokens') END, 0) AS reasoning
      FROM message_rows m
      JOIN conversation_rows c ON c.id = m.conversation_id
      LEFT JOIN json_each(m.extras_json, '\$."tokens.byRequest"') r
        ON r.type = 'object' AND typeof(r.key) = 'integer'
      WHERE (COALESCE(m.prompt_tokens, 0) + COALESCE(m.completion_tokens, 0)
        + COALESCE(m.total_tokens, 0) > 0
        -- A per-request relay may explicitly report zero tokens. A dispatch
        -- count alone could also describe an unserved attempt.
        OR (m.role = 'assistant' AND (r.key IS NOT NULL
          OR json_type(m.extras_json, '\$."tokens.finish"') = 'object')))
        AND m.id NOT IN (SELECT message_id FROM usage_event_rows
          WHERE message_id IS NOT NULL)
        $scope
    )
    INSERT INTO usage_event_rows (timestamp, local_day, purpose, provider_id,
      model_id, assistant_id, conversation_id, message_id, input_tokens,
      output_tokens, cache_read_tokens, cache_write_tokens, reasoning_tokens,
      estimated, duration_ms, source)
    SELECT timestamp,
      CAST(strftime('%Y%m%d', timestamp / 1000000.0, 'unixepoch',
        'localtime') AS INTEGER),
      CASE WHEN parent_id IS NOT NULL THEN 'subagent'
        WHEN round_index > 0 THEN 'toolRound' ELSE 'chat' END,
      COALESCE(NULLIF(TRIM(provider_id), ''), ''),
      COALESCE(NULLIF(TRIM(model_id), ''), ''),
      COALESCE(NULLIF(TRIM(assistant_id), ''), ''),
      COALESCE(parent_id, conversation_id), id,
      -- A total alone is estimated input, even in a zero-filled snapshot.
      CASE WHEN prompt > 0 THEN prompt ELSE MAX(total - completion, 0) END,
      completion, cached, written, reasoning,
      prompt = 0 AND total > completion, duration_ms, 'backfill'
    FROM requests
    ORDER BY timestamp, round_index;
  ''';

  /// Derives day rows from the requests matching [where]. Callers delete the
  /// same day rows first.
  static String usageDayRebuildSql([String where = '', bool media = true]) =>
      '''
    INSERT INTO usage_day_rows (local_day, provider_id, model_id, purpose,
      assistant_id, currency, requests, estimated_requests, input_tokens,
      output_tokens, cache_read_tokens, cache_write_tokens, reasoning_tokens,
      cost_micros, speed_tokens, speed_ms
      ${media ? ', image_count, video_count, video_seconds' : ''})
    SELECT local_day, provider_id, model_id, purpose, assistant_id,
      COALESCE(currency, ''), COUNT(*), SUM(estimated), SUM(input_tokens),
      SUM(output_tokens), SUM(cache_read_tokens), SUM(cache_write_tokens),
      SUM(reasoning_tokens), SUM(COALESCE(cost_micros, 0)),
      SUM(CASE WHEN ${media ? 'media_usage_json IS NULL AND' : ''} $usageSpeedKnownSql THEN output_tokens ELSE 0 END),
      SUM(CASE WHEN ${media ? 'media_usage_json IS NULL AND' : ''} $usageSpeedKnownSql
        THEN duration_ms - COALESCE(ttft_ms, 0) ELSE 0 END)
      ${media ? r'''
      , SUM(CASE WHEN json_extract(media_usage_json, '$.mode') = 'image' THEN json_extract(media_usage_json, '$.count') ELSE 0 END)
      , SUM(CASE WHEN json_extract(media_usage_json, '$.mode') = 'video' THEN json_extract(media_usage_json, '$.count') ELSE 0 END)
      , SUM(COALESCE(json_extract(media_usage_json, '$.seconds'), 0))
      ''' : ''}
    FROM usage_event_rows $where
    GROUP BY local_day, provider_id, model_id, purpose, assistant_id,
      COALESCE(currency, '');
  ''';

  /// A request tells a speed only when it streamed output over measured time.
  static const usageSpeedKnownSql =
      "(status = 'ok' AND source = 'live' AND output_tokens > 0 "
      'AND duration_ms - COALESCE(ttft_ms, 0) > 0)';
}

/// Displays committed history on its own WAL connection and worker while the
/// primary worker is waiting for a write lock.
final class TimelineReadDatabase extends AppDatabase {
  TimelineReadDatabase(String path, {DatabaseSetup? setup})
    : super(
        DatabaseConnection.delayed(
          DriftIsolate.spawn(
            () => LazyDatabase(
              () async => NativeDatabase.opened(
                sqlite.sqlite3.open(path, mode: sqlite.OpenMode.readOnly),
                setup: setup,
                enableMigrations: false,
              ),
            ),
          ).then((worker) => worker.connect(singleClientMode: true)),
        ),
      );
}
