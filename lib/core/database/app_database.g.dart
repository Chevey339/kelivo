// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class GenUiSurfaceSearch extends Table
    with
        TableInfo<GenUiSurfaceSearch, GenUiSurfaceSearchData>,
        VirtualTableInfo<GenUiSurfaceSearch, GenUiSurfaceSearchData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  GenUiSurfaceSearch(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _searchTextMeta = const VerificationMeta(
    'searchText',
  );
  late final GeneratedColumn<String> searchText = GeneratedColumn<String>(
    'search_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [searchText];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'gen_ui_surface_search';
  @override
  VerificationContext validateIntegrity(
    Insertable<GenUiSurfaceSearchData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('search_text')) {
      context.handle(
        _searchTextMeta,
        searchText.isAcceptableOrUnknown(data['search_text']!, _searchTextMeta),
      );
    } else if (isInserting) {
      context.missing(_searchTextMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  GenUiSurfaceSearchData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GenUiSurfaceSearchData(
      searchText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}search_text'],
      )!,
    );
  }

  @override
  GenUiSurfaceSearch createAlias(String alias) {
    return GenUiSurfaceSearch(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
  @override
  String get moduleAndArgs => 'fts5(search_text)';
}

class GenUiSurfaceSearchData extends DataClass
    implements Insertable<GenUiSurfaceSearchData> {
  final String searchText;
  const GenUiSurfaceSearchData({required this.searchText});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['search_text'] = Variable<String>(searchText);
    return map;
  }

  GenUiSurfaceSearchCompanion toCompanion(bool nullToAbsent) {
    return GenUiSurfaceSearchCompanion(searchText: Value(searchText));
  }

  factory GenUiSurfaceSearchData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GenUiSurfaceSearchData(
      searchText: serializer.fromJson<String>(json['search_text']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'search_text': serializer.toJson<String>(searchText),
    };
  }

  GenUiSurfaceSearchData copyWith({String? searchText}) =>
      GenUiSurfaceSearchData(searchText: searchText ?? this.searchText);
  GenUiSurfaceSearchData copyWithCompanion(GenUiSurfaceSearchCompanion data) {
    return GenUiSurfaceSearchData(
      searchText: data.searchText.present
          ? data.searchText.value
          : this.searchText,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GenUiSurfaceSearchData(')
          ..write('searchText: $searchText')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => searchText.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GenUiSurfaceSearchData && other.searchText == this.searchText);
}

class GenUiSurfaceSearchCompanion
    extends UpdateCompanion<GenUiSurfaceSearchData> {
  final Value<String> searchText;
  final Value<int> rowid;
  const GenUiSurfaceSearchCompanion({
    this.searchText = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GenUiSurfaceSearchCompanion.insert({
    required String searchText,
    this.rowid = const Value.absent(),
  }) : searchText = Value(searchText);
  static Insertable<GenUiSurfaceSearchData> custom({
    Expression<String>? searchText,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (searchText != null) 'search_text': searchText,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GenUiSurfaceSearchCompanion copyWith({
    Value<String>? searchText,
    Value<int>? rowid,
  }) {
    return GenUiSurfaceSearchCompanion(
      searchText: searchText ?? this.searchText,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (searchText.present) {
      map['search_text'] = Variable<String>(searchText.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GenUiSurfaceSearchCompanion(')
          ..write('searchText: $searchText, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ConversationRowsTable extends ConversationRows
    with TableInfo<$ConversationRowsTable, ConversationRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ConversationRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($ConversationRowsTable.$convertercreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($ConversationRowsTable.$converterupdatedAt);
  static const VerificationMeta _isPinnedMeta = const VerificationMeta(
    'isPinned',
  );
  @override
  late final GeneratedColumn<bool> isPinned = GeneratedColumn<bool>(
    'is_pinned',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_pinned" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _assistantIdMeta = const VerificationMeta(
    'assistantId',
  );
  @override
  late final GeneratedColumn<String> assistantId = GeneratedColumn<String>(
    'assistant_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _truncateIndexMeta = const VerificationMeta(
    'truncateIndex',
  );
  @override
  late final GeneratedColumn<int> truncateIndex = GeneratedColumn<int>(
    'truncate_index',
    aliasedName,
    false,
    check: () => ComparableExpr(truncateIndex).isBiggerOrEqualValue(-1),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(-1),
  );
  static const VerificationMeta _versionSelectionsJsonMeta =
      const VerificationMeta('versionSelectionsJson');
  @override
  late final GeneratedColumn<String> versionSelectionsJson =
      GeneratedColumn<String>(
        'version_selections_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('{}'),
      );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSummarizedMessageCountMeta =
      const VerificationMeta('lastSummarizedMessageCount');
  @override
  late final GeneratedColumn<int> lastSummarizedMessageCount =
      GeneratedColumn<int>(
        'last_summarized_message_count',
        aliasedName,
        false,
        check: () =>
            ComparableExpr(lastSummarizedMessageCount).isBiggerOrEqualValue(0),
        type: DriftSqlType.int,
        requiredDuringInsert: false,
        defaultValue: const Constant(0),
      );
  static const VerificationMeta _chatSuggestionsJsonMeta =
      const VerificationMeta('chatSuggestionsJson');
  @override
  late final GeneratedColumn<String> chatSuggestionsJson =
      GeneratedColumn<String>(
        'chat_suggestions_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('[]'),
      );
  static const VerificationMeta _injectedMemoryHashMeta =
      const VerificationMeta('injectedMemoryHash');
  @override
  late final GeneratedColumn<String> injectedMemoryHash =
      GeneratedColumn<String>(
        'injected_memory_hash',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lastMemoryExtractedOrderMeta =
      const VerificationMeta('lastMemoryExtractedOrder');
  @override
  late final GeneratedColumn<int> lastMemoryExtractedOrder =
      GeneratedColumn<int>(
        'last_memory_extracted_order',
        aliasedName,
        false,
        check: () =>
            ComparableExpr(lastMemoryExtractedOrder).isBiggerOrEqualValue(-1),
        type: DriftSqlType.int,
        requiredDuringInsert: false,
        defaultValue: const Constant(-1),
      );
  static const VerificationMeta _chatModelProviderMeta = const VerificationMeta(
    'chatModelProvider',
  );
  @override
  late final GeneratedColumn<String> chatModelProvider =
      GeneratedColumn<String>(
        'chat_model_provider',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _chatModelIdMeta = const VerificationMeta(
    'chatModelId',
  );
  @override
  late final GeneratedColumn<String> chatModelId = GeneratedColumn<String>(
    'chat_model_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _extrasJsonMeta = const VerificationMeta(
    'extrasJson',
  );
  @override
  late final GeneratedColumn<String> extrasJson = GeneratedColumn<String>(
    'extras_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    createdAt,
    updatedAt,
    isPinned,
    assistantId,
    truncateIndex,
    versionSelectionsJson,
    summary,
    lastSummarizedMessageCount,
    chatSuggestionsJson,
    injectedMemoryHash,
    lastMemoryExtractedOrder,
    chatModelProvider,
    chatModelId,
    extrasJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'conversation_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ConversationRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('is_pinned')) {
      context.handle(
        _isPinnedMeta,
        isPinned.isAcceptableOrUnknown(data['is_pinned']!, _isPinnedMeta),
      );
    }
    if (data.containsKey('assistant_id')) {
      context.handle(
        _assistantIdMeta,
        assistantId.isAcceptableOrUnknown(
          data['assistant_id']!,
          _assistantIdMeta,
        ),
      );
    }
    if (data.containsKey('truncate_index')) {
      context.handle(
        _truncateIndexMeta,
        truncateIndex.isAcceptableOrUnknown(
          data['truncate_index']!,
          _truncateIndexMeta,
        ),
      );
    }
    if (data.containsKey('version_selections_json')) {
      context.handle(
        _versionSelectionsJsonMeta,
        versionSelectionsJson.isAcceptableOrUnknown(
          data['version_selections_json']!,
          _versionSelectionsJsonMeta,
        ),
      );
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    }
    if (data.containsKey('last_summarized_message_count')) {
      context.handle(
        _lastSummarizedMessageCountMeta,
        lastSummarizedMessageCount.isAcceptableOrUnknown(
          data['last_summarized_message_count']!,
          _lastSummarizedMessageCountMeta,
        ),
      );
    }
    if (data.containsKey('chat_suggestions_json')) {
      context.handle(
        _chatSuggestionsJsonMeta,
        chatSuggestionsJson.isAcceptableOrUnknown(
          data['chat_suggestions_json']!,
          _chatSuggestionsJsonMeta,
        ),
      );
    }
    if (data.containsKey('injected_memory_hash')) {
      context.handle(
        _injectedMemoryHashMeta,
        injectedMemoryHash.isAcceptableOrUnknown(
          data['injected_memory_hash']!,
          _injectedMemoryHashMeta,
        ),
      );
    }
    if (data.containsKey('last_memory_extracted_order')) {
      context.handle(
        _lastMemoryExtractedOrderMeta,
        lastMemoryExtractedOrder.isAcceptableOrUnknown(
          data['last_memory_extracted_order']!,
          _lastMemoryExtractedOrderMeta,
        ),
      );
    }
    if (data.containsKey('chat_model_provider')) {
      context.handle(
        _chatModelProviderMeta,
        chatModelProvider.isAcceptableOrUnknown(
          data['chat_model_provider']!,
          _chatModelProviderMeta,
        ),
      );
    }
    if (data.containsKey('chat_model_id')) {
      context.handle(
        _chatModelIdMeta,
        chatModelId.isAcceptableOrUnknown(
          data['chat_model_id']!,
          _chatModelIdMeta,
        ),
      );
    }
    if (data.containsKey('extras_json')) {
      context.handle(
        _extrasJsonMeta,
        extrasJson.isAcceptableOrUnknown(data['extras_json']!, _extrasJsonMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ConversationRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ConversationRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      createdAt: $ConversationRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      updatedAt: $ConversationRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
      isPinned: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_pinned'],
      )!,
      assistantId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}assistant_id'],
      ),
      truncateIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}truncate_index'],
      )!,
      versionSelectionsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}version_selections_json'],
      )!,
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      ),
      lastSummarizedMessageCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_summarized_message_count'],
      )!,
      chatSuggestionsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_suggestions_json'],
      )!,
      injectedMemoryHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}injected_memory_hash'],
      ),
      lastMemoryExtractedOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_memory_extracted_order'],
      )!,
      chatModelProvider: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_model_provider'],
      ),
      chatModelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_model_id'],
      ),
      extrasJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extras_json'],
      )!,
    );
  }

  @override
  $ConversationRowsTable createAlias(String alias) {
    return $ConversationRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class ConversationRow extends DataClass implements Insertable<ConversationRow> {
  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isPinned;
  final String? assistantId;
  final int truncateIndex;
  final String versionSelectionsJson;
  final String? summary;
  final int lastSummarizedMessageCount;
  final String chatSuggestionsJson;
  final String? injectedMemoryHash;
  final int lastMemoryExtractedOrder;
  final String? chatModelProvider;
  final String? chatModelId;
  final String extrasJson;
  const ConversationRow({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.isPinned,
    this.assistantId,
    required this.truncateIndex,
    required this.versionSelectionsJson,
    this.summary,
    required this.lastSummarizedMessageCount,
    required this.chatSuggestionsJson,
    this.injectedMemoryHash,
    required this.lastMemoryExtractedOrder,
    this.chatModelProvider,
    this.chatModelId,
    required this.extrasJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    {
      map['created_at'] = Variable<int>(
        $ConversationRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    {
      map['updated_at'] = Variable<int>(
        $ConversationRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    map['is_pinned'] = Variable<bool>(isPinned);
    if (!nullToAbsent || assistantId != null) {
      map['assistant_id'] = Variable<String>(assistantId);
    }
    map['truncate_index'] = Variable<int>(truncateIndex);
    map['version_selections_json'] = Variable<String>(versionSelectionsJson);
    if (!nullToAbsent || summary != null) {
      map['summary'] = Variable<String>(summary);
    }
    map['last_summarized_message_count'] = Variable<int>(
      lastSummarizedMessageCount,
    );
    map['chat_suggestions_json'] = Variable<String>(chatSuggestionsJson);
    if (!nullToAbsent || injectedMemoryHash != null) {
      map['injected_memory_hash'] = Variable<String>(injectedMemoryHash);
    }
    map['last_memory_extracted_order'] = Variable<int>(
      lastMemoryExtractedOrder,
    );
    if (!nullToAbsent || chatModelProvider != null) {
      map['chat_model_provider'] = Variable<String>(chatModelProvider);
    }
    if (!nullToAbsent || chatModelId != null) {
      map['chat_model_id'] = Variable<String>(chatModelId);
    }
    map['extras_json'] = Variable<String>(extrasJson);
    return map;
  }

  ConversationRowsCompanion toCompanion(bool nullToAbsent) {
    return ConversationRowsCompanion(
      id: Value(id),
      title: Value(title),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isPinned: Value(isPinned),
      assistantId: assistantId == null && nullToAbsent
          ? const Value.absent()
          : Value(assistantId),
      truncateIndex: Value(truncateIndex),
      versionSelectionsJson: Value(versionSelectionsJson),
      summary: summary == null && nullToAbsent
          ? const Value.absent()
          : Value(summary),
      lastSummarizedMessageCount: Value(lastSummarizedMessageCount),
      chatSuggestionsJson: Value(chatSuggestionsJson),
      injectedMemoryHash: injectedMemoryHash == null && nullToAbsent
          ? const Value.absent()
          : Value(injectedMemoryHash),
      lastMemoryExtractedOrder: Value(lastMemoryExtractedOrder),
      chatModelProvider: chatModelProvider == null && nullToAbsent
          ? const Value.absent()
          : Value(chatModelProvider),
      chatModelId: chatModelId == null && nullToAbsent
          ? const Value.absent()
          : Value(chatModelId),
      extrasJson: Value(extrasJson),
    );
  }

  factory ConversationRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ConversationRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      isPinned: serializer.fromJson<bool>(json['isPinned']),
      assistantId: serializer.fromJson<String?>(json['assistantId']),
      truncateIndex: serializer.fromJson<int>(json['truncateIndex']),
      versionSelectionsJson: serializer.fromJson<String>(
        json['versionSelectionsJson'],
      ),
      summary: serializer.fromJson<String?>(json['summary']),
      lastSummarizedMessageCount: serializer.fromJson<int>(
        json['lastSummarizedMessageCount'],
      ),
      chatSuggestionsJson: serializer.fromJson<String>(
        json['chatSuggestionsJson'],
      ),
      injectedMemoryHash: serializer.fromJson<String?>(
        json['injectedMemoryHash'],
      ),
      lastMemoryExtractedOrder: serializer.fromJson<int>(
        json['lastMemoryExtractedOrder'],
      ),
      chatModelProvider: serializer.fromJson<String?>(
        json['chatModelProvider'],
      ),
      chatModelId: serializer.fromJson<String?>(json['chatModelId']),
      extrasJson: serializer.fromJson<String>(json['extrasJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'isPinned': serializer.toJson<bool>(isPinned),
      'assistantId': serializer.toJson<String?>(assistantId),
      'truncateIndex': serializer.toJson<int>(truncateIndex),
      'versionSelectionsJson': serializer.toJson<String>(versionSelectionsJson),
      'summary': serializer.toJson<String?>(summary),
      'lastSummarizedMessageCount': serializer.toJson<int>(
        lastSummarizedMessageCount,
      ),
      'chatSuggestionsJson': serializer.toJson<String>(chatSuggestionsJson),
      'injectedMemoryHash': serializer.toJson<String?>(injectedMemoryHash),
      'lastMemoryExtractedOrder': serializer.toJson<int>(
        lastMemoryExtractedOrder,
      ),
      'chatModelProvider': serializer.toJson<String?>(chatModelProvider),
      'chatModelId': serializer.toJson<String?>(chatModelId),
      'extrasJson': serializer.toJson<String>(extrasJson),
    };
  }

  ConversationRow copyWith({
    String? id,
    String? title,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isPinned,
    Value<String?> assistantId = const Value.absent(),
    int? truncateIndex,
    String? versionSelectionsJson,
    Value<String?> summary = const Value.absent(),
    int? lastSummarizedMessageCount,
    String? chatSuggestionsJson,
    Value<String?> injectedMemoryHash = const Value.absent(),
    int? lastMemoryExtractedOrder,
    Value<String?> chatModelProvider = const Value.absent(),
    Value<String?> chatModelId = const Value.absent(),
    String? extrasJson,
  }) => ConversationRow(
    id: id ?? this.id,
    title: title ?? this.title,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isPinned: isPinned ?? this.isPinned,
    assistantId: assistantId.present ? assistantId.value : this.assistantId,
    truncateIndex: truncateIndex ?? this.truncateIndex,
    versionSelectionsJson: versionSelectionsJson ?? this.versionSelectionsJson,
    summary: summary.present ? summary.value : this.summary,
    lastSummarizedMessageCount:
        lastSummarizedMessageCount ?? this.lastSummarizedMessageCount,
    chatSuggestionsJson: chatSuggestionsJson ?? this.chatSuggestionsJson,
    injectedMemoryHash: injectedMemoryHash.present
        ? injectedMemoryHash.value
        : this.injectedMemoryHash,
    lastMemoryExtractedOrder:
        lastMemoryExtractedOrder ?? this.lastMemoryExtractedOrder,
    chatModelProvider: chatModelProvider.present
        ? chatModelProvider.value
        : this.chatModelProvider,
    chatModelId: chatModelId.present ? chatModelId.value : this.chatModelId,
    extrasJson: extrasJson ?? this.extrasJson,
  );
  ConversationRow copyWithCompanion(ConversationRowsCompanion data) {
    return ConversationRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isPinned: data.isPinned.present ? data.isPinned.value : this.isPinned,
      assistantId: data.assistantId.present
          ? data.assistantId.value
          : this.assistantId,
      truncateIndex: data.truncateIndex.present
          ? data.truncateIndex.value
          : this.truncateIndex,
      versionSelectionsJson: data.versionSelectionsJson.present
          ? data.versionSelectionsJson.value
          : this.versionSelectionsJson,
      summary: data.summary.present ? data.summary.value : this.summary,
      lastSummarizedMessageCount: data.lastSummarizedMessageCount.present
          ? data.lastSummarizedMessageCount.value
          : this.lastSummarizedMessageCount,
      chatSuggestionsJson: data.chatSuggestionsJson.present
          ? data.chatSuggestionsJson.value
          : this.chatSuggestionsJson,
      injectedMemoryHash: data.injectedMemoryHash.present
          ? data.injectedMemoryHash.value
          : this.injectedMemoryHash,
      lastMemoryExtractedOrder: data.lastMemoryExtractedOrder.present
          ? data.lastMemoryExtractedOrder.value
          : this.lastMemoryExtractedOrder,
      chatModelProvider: data.chatModelProvider.present
          ? data.chatModelProvider.value
          : this.chatModelProvider,
      chatModelId: data.chatModelId.present
          ? data.chatModelId.value
          : this.chatModelId,
      extrasJson: data.extrasJson.present
          ? data.extrasJson.value
          : this.extrasJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ConversationRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isPinned: $isPinned, ')
          ..write('assistantId: $assistantId, ')
          ..write('truncateIndex: $truncateIndex, ')
          ..write('versionSelectionsJson: $versionSelectionsJson, ')
          ..write('summary: $summary, ')
          ..write('lastSummarizedMessageCount: $lastSummarizedMessageCount, ')
          ..write('chatSuggestionsJson: $chatSuggestionsJson, ')
          ..write('injectedMemoryHash: $injectedMemoryHash, ')
          ..write('lastMemoryExtractedOrder: $lastMemoryExtractedOrder, ')
          ..write('chatModelProvider: $chatModelProvider, ')
          ..write('chatModelId: $chatModelId, ')
          ..write('extrasJson: $extrasJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    createdAt,
    updatedAt,
    isPinned,
    assistantId,
    truncateIndex,
    versionSelectionsJson,
    summary,
    lastSummarizedMessageCount,
    chatSuggestionsJson,
    injectedMemoryHash,
    lastMemoryExtractedOrder,
    chatModelProvider,
    chatModelId,
    extrasJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ConversationRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isPinned == this.isPinned &&
          other.assistantId == this.assistantId &&
          other.truncateIndex == this.truncateIndex &&
          other.versionSelectionsJson == this.versionSelectionsJson &&
          other.summary == this.summary &&
          other.lastSummarizedMessageCount == this.lastSummarizedMessageCount &&
          other.chatSuggestionsJson == this.chatSuggestionsJson &&
          other.injectedMemoryHash == this.injectedMemoryHash &&
          other.lastMemoryExtractedOrder == this.lastMemoryExtractedOrder &&
          other.chatModelProvider == this.chatModelProvider &&
          other.chatModelId == this.chatModelId &&
          other.extrasJson == this.extrasJson);
}

class ConversationRowsCompanion extends UpdateCompanion<ConversationRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<bool> isPinned;
  final Value<String?> assistantId;
  final Value<int> truncateIndex;
  final Value<String> versionSelectionsJson;
  final Value<String?> summary;
  final Value<int> lastSummarizedMessageCount;
  final Value<String> chatSuggestionsJson;
  final Value<String?> injectedMemoryHash;
  final Value<int> lastMemoryExtractedOrder;
  final Value<String?> chatModelProvider;
  final Value<String?> chatModelId;
  final Value<String> extrasJson;
  final Value<int> rowid;
  const ConversationRowsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isPinned = const Value.absent(),
    this.assistantId = const Value.absent(),
    this.truncateIndex = const Value.absent(),
    this.versionSelectionsJson = const Value.absent(),
    this.summary = const Value.absent(),
    this.lastSummarizedMessageCount = const Value.absent(),
    this.chatSuggestionsJson = const Value.absent(),
    this.injectedMemoryHash = const Value.absent(),
    this.lastMemoryExtractedOrder = const Value.absent(),
    this.chatModelProvider = const Value.absent(),
    this.chatModelId = const Value.absent(),
    this.extrasJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ConversationRowsCompanion.insert({
    required String id,
    required String title,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.isPinned = const Value.absent(),
    this.assistantId = const Value.absent(),
    this.truncateIndex = const Value.absent(),
    this.versionSelectionsJson = const Value.absent(),
    this.summary = const Value.absent(),
    this.lastSummarizedMessageCount = const Value.absent(),
    this.chatSuggestionsJson = const Value.absent(),
    this.injectedMemoryHash = const Value.absent(),
    this.lastMemoryExtractedOrder = const Value.absent(),
    this.chatModelProvider = const Value.absent(),
    this.chatModelId = const Value.absent(),
    this.extrasJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ConversationRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isPinned,
    Expression<String>? assistantId,
    Expression<int>? truncateIndex,
    Expression<String>? versionSelectionsJson,
    Expression<String>? summary,
    Expression<int>? lastSummarizedMessageCount,
    Expression<String>? chatSuggestionsJson,
    Expression<String>? injectedMemoryHash,
    Expression<int>? lastMemoryExtractedOrder,
    Expression<String>? chatModelProvider,
    Expression<String>? chatModelId,
    Expression<String>? extrasJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isPinned != null) 'is_pinned': isPinned,
      if (assistantId != null) 'assistant_id': assistantId,
      if (truncateIndex != null) 'truncate_index': truncateIndex,
      if (versionSelectionsJson != null)
        'version_selections_json': versionSelectionsJson,
      if (summary != null) 'summary': summary,
      if (lastSummarizedMessageCount != null)
        'last_summarized_message_count': lastSummarizedMessageCount,
      if (chatSuggestionsJson != null)
        'chat_suggestions_json': chatSuggestionsJson,
      if (injectedMemoryHash != null)
        'injected_memory_hash': injectedMemoryHash,
      if (lastMemoryExtractedOrder != null)
        'last_memory_extracted_order': lastMemoryExtractedOrder,
      if (chatModelProvider != null) 'chat_model_provider': chatModelProvider,
      if (chatModelId != null) 'chat_model_id': chatModelId,
      if (extrasJson != null) 'extras_json': extrasJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ConversationRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<bool>? isPinned,
    Value<String?>? assistantId,
    Value<int>? truncateIndex,
    Value<String>? versionSelectionsJson,
    Value<String?>? summary,
    Value<int>? lastSummarizedMessageCount,
    Value<String>? chatSuggestionsJson,
    Value<String?>? injectedMemoryHash,
    Value<int>? lastMemoryExtractedOrder,
    Value<String?>? chatModelProvider,
    Value<String?>? chatModelId,
    Value<String>? extrasJson,
    Value<int>? rowid,
  }) {
    return ConversationRowsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isPinned: isPinned ?? this.isPinned,
      assistantId: assistantId ?? this.assistantId,
      truncateIndex: truncateIndex ?? this.truncateIndex,
      versionSelectionsJson:
          versionSelectionsJson ?? this.versionSelectionsJson,
      summary: summary ?? this.summary,
      lastSummarizedMessageCount:
          lastSummarizedMessageCount ?? this.lastSummarizedMessageCount,
      chatSuggestionsJson: chatSuggestionsJson ?? this.chatSuggestionsJson,
      injectedMemoryHash: injectedMemoryHash ?? this.injectedMemoryHash,
      lastMemoryExtractedOrder:
          lastMemoryExtractedOrder ?? this.lastMemoryExtractedOrder,
      chatModelProvider: chatModelProvider ?? this.chatModelProvider,
      chatModelId: chatModelId ?? this.chatModelId,
      extrasJson: extrasJson ?? this.extrasJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $ConversationRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $ConversationRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (isPinned.present) {
      map['is_pinned'] = Variable<bool>(isPinned.value);
    }
    if (assistantId.present) {
      map['assistant_id'] = Variable<String>(assistantId.value);
    }
    if (truncateIndex.present) {
      map['truncate_index'] = Variable<int>(truncateIndex.value);
    }
    if (versionSelectionsJson.present) {
      map['version_selections_json'] = Variable<String>(
        versionSelectionsJson.value,
      );
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (lastSummarizedMessageCount.present) {
      map['last_summarized_message_count'] = Variable<int>(
        lastSummarizedMessageCount.value,
      );
    }
    if (chatSuggestionsJson.present) {
      map['chat_suggestions_json'] = Variable<String>(
        chatSuggestionsJson.value,
      );
    }
    if (injectedMemoryHash.present) {
      map['injected_memory_hash'] = Variable<String>(injectedMemoryHash.value);
    }
    if (lastMemoryExtractedOrder.present) {
      map['last_memory_extracted_order'] = Variable<int>(
        lastMemoryExtractedOrder.value,
      );
    }
    if (chatModelProvider.present) {
      map['chat_model_provider'] = Variable<String>(chatModelProvider.value);
    }
    if (chatModelId.present) {
      map['chat_model_id'] = Variable<String>(chatModelId.value);
    }
    if (extrasJson.present) {
      map['extras_json'] = Variable<String>(extrasJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ConversationRowsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isPinned: $isPinned, ')
          ..write('assistantId: $assistantId, ')
          ..write('truncateIndex: $truncateIndex, ')
          ..write('versionSelectionsJson: $versionSelectionsJson, ')
          ..write('summary: $summary, ')
          ..write('lastSummarizedMessageCount: $lastSummarizedMessageCount, ')
          ..write('chatSuggestionsJson: $chatSuggestionsJson, ')
          ..write('injectedMemoryHash: $injectedMemoryHash, ')
          ..write('lastMemoryExtractedOrder: $lastMemoryExtractedOrder, ')
          ..write('chatModelProvider: $chatModelProvider, ')
          ..write('chatModelId: $chatModelId, ')
          ..write('extrasJson: $extrasJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MessageRowsTable extends MessageRows
    with TableInfo<$MessageRowsTable, MessageRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessageRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES conversation_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    check: () => role.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> timestamp =
      GeneratedColumn<int>(
        'timestamp',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($MessageRowsTable.$convertertimestamp);
  static const VerificationMeta _modelIdMeta = const VerificationMeta(
    'modelId',
  );
  @override
  late final GeneratedColumn<String> modelId = GeneratedColumn<String>(
    'model_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _providerIdMeta = const VerificationMeta(
    'providerId',
  );
  @override
  late final GeneratedColumn<String> providerId = GeneratedColumn<String>(
    'provider_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _totalTokensMeta = const VerificationMeta(
    'totalTokens',
  );
  @override
  late final GeneratedColumn<int> totalTokens = GeneratedColumn<int>(
    'total_tokens',
    aliasedName,
    true,
    check: () => ComparableExpr(totalTokens).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isStreamingMeta = const VerificationMeta(
    'isStreaming',
  );
  @override
  late final GeneratedColumn<bool> isStreaming = GeneratedColumn<bool>(
    'is_streaming',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_streaming" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, int> reasoningStartAt =
      GeneratedColumn<int>(
        'reasoning_start_at',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      ).withConverter<DateTime?>($MessageRowsTable.$converterreasoningStartAtn);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, int>
  reasoningFinishedAt = GeneratedColumn<int>(
    'reasoning_finished_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  ).withConverter<DateTime?>($MessageRowsTable.$converterreasoningFinishedAtn);
  static const VerificationMeta _translationMeta = const VerificationMeta(
    'translation',
  );
  @override
  late final GeneratedColumn<String> translation = GeneratedColumn<String>(
    'translation',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reasoningSegmentsJsonMeta =
      const VerificationMeta('reasoningSegmentsJson');
  @override
  late final GeneratedColumn<String> reasoningSegmentsJson =
      GeneratedColumn<String>(
        'reasoning_segments_json',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    check: () => ComparableExpr(version).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _promptTokensMeta = const VerificationMeta(
    'promptTokens',
  );
  @override
  late final GeneratedColumn<int> promptTokens = GeneratedColumn<int>(
    'prompt_tokens',
    aliasedName,
    true,
    check: () => ComparableExpr(promptTokens).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _completionTokensMeta = const VerificationMeta(
    'completionTokens',
  );
  @override
  late final GeneratedColumn<int> completionTokens = GeneratedColumn<int>(
    'completion_tokens',
    aliasedName,
    true,
    check: () => ComparableExpr(completionTokens).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _cachedTokensMeta = const VerificationMeta(
    'cachedTokens',
  );
  @override
  late final GeneratedColumn<int> cachedTokens = GeneratedColumn<int>(
    'cached_tokens',
    aliasedName,
    true,
    check: () => ComparableExpr(cachedTokens).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    true,
    check: () => ComparableExpr(durationMs).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _messageOrderMeta = const VerificationMeta(
    'messageOrder',
  );
  @override
  late final GeneratedColumn<int> messageOrder = GeneratedColumn<int>(
    'message_order',
    aliasedName,
    false,
    check: () => ComparableExpr(messageOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      ).withConverter<DateTime?>($MessageRowsTable.$converterupdatedAtn);
  static const VerificationMeta _senderIdMeta = const VerificationMeta(
    'senderId',
  );
  @override
  late final GeneratedColumn<String> senderId = GeneratedColumn<String>(
    'sender_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _extrasJsonMeta = const VerificationMeta(
    'extrasJson',
  );
  @override
  late final GeneratedColumn<String> extrasJson = GeneratedColumn<String>(
    'extras_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    conversationId,
    role,
    timestamp,
    modelId,
    providerId,
    totalTokens,
    isStreaming,
    reasoningStartAt,
    reasoningFinishedAt,
    translation,
    reasoningSegmentsJson,
    groupId,
    version,
    promptTokens,
    completionTokens,
    cachedTokens,
    durationMs,
    messageOrder,
    updatedAt,
    senderId,
    extrasJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'message_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<MessageRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('model_id')) {
      context.handle(
        _modelIdMeta,
        modelId.isAcceptableOrUnknown(data['model_id']!, _modelIdMeta),
      );
    }
    if (data.containsKey('provider_id')) {
      context.handle(
        _providerIdMeta,
        providerId.isAcceptableOrUnknown(data['provider_id']!, _providerIdMeta),
      );
    }
    if (data.containsKey('total_tokens')) {
      context.handle(
        _totalTokensMeta,
        totalTokens.isAcceptableOrUnknown(
          data['total_tokens']!,
          _totalTokensMeta,
        ),
      );
    }
    if (data.containsKey('is_streaming')) {
      context.handle(
        _isStreamingMeta,
        isStreaming.isAcceptableOrUnknown(
          data['is_streaming']!,
          _isStreamingMeta,
        ),
      );
    }
    if (data.containsKey('translation')) {
      context.handle(
        _translationMeta,
        translation.isAcceptableOrUnknown(
          data['translation']!,
          _translationMeta,
        ),
      );
    }
    if (data.containsKey('reasoning_segments_json')) {
      context.handle(
        _reasoningSegmentsJsonMeta,
        reasoningSegmentsJson.isAcceptableOrUnknown(
          data['reasoning_segments_json']!,
          _reasoningSegmentsJsonMeta,
        ),
      );
    }
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('prompt_tokens')) {
      context.handle(
        _promptTokensMeta,
        promptTokens.isAcceptableOrUnknown(
          data['prompt_tokens']!,
          _promptTokensMeta,
        ),
      );
    }
    if (data.containsKey('completion_tokens')) {
      context.handle(
        _completionTokensMeta,
        completionTokens.isAcceptableOrUnknown(
          data['completion_tokens']!,
          _completionTokensMeta,
        ),
      );
    }
    if (data.containsKey('cached_tokens')) {
      context.handle(
        _cachedTokensMeta,
        cachedTokens.isAcceptableOrUnknown(
          data['cached_tokens']!,
          _cachedTokensMeta,
        ),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('message_order')) {
      context.handle(
        _messageOrderMeta,
        messageOrder.isAcceptableOrUnknown(
          data['message_order']!,
          _messageOrderMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_messageOrderMeta);
    }
    if (data.containsKey('sender_id')) {
      context.handle(
        _senderIdMeta,
        senderId.isAcceptableOrUnknown(data['sender_id']!, _senderIdMeta),
      );
    }
    if (data.containsKey('extras_json')) {
      context.handle(
        _extrasJsonMeta,
        extrasJson.isAcceptableOrUnknown(data['extras_json']!, _extrasJsonMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {conversationId, messageOrder},
    {conversationId, groupId, version},
  ];
  @override
  MessageRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MessageRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      timestamp: $MessageRowsTable.$convertertimestamp.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}timestamp'],
        )!,
      ),
      modelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_id'],
      ),
      providerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_id'],
      ),
      totalTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_tokens'],
      ),
      isStreaming: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_streaming'],
      )!,
      reasoningStartAt: $MessageRowsTable.$converterreasoningStartAtn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}reasoning_start_at'],
        ),
      ),
      reasoningFinishedAt: $MessageRowsTable.$converterreasoningFinishedAtn
          .fromSql(
            attachedDatabase.typeMapping.read(
              DriftSqlType.int,
              data['${effectivePrefix}reasoning_finished_at'],
            ),
          ),
      translation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translation'],
      ),
      reasoningSegmentsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reasoning_segments_json'],
      ),
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      promptTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}prompt_tokens'],
      ),
      completionTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}completion_tokens'],
      ),
      cachedTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cached_tokens'],
      ),
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      ),
      messageOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}message_order'],
      )!,
      updatedAt: $MessageRowsTable.$converterupdatedAtn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        ),
      ),
      senderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sender_id'],
      ),
      extrasJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extras_json'],
      )!,
    );
  }

  @override
  $MessageRowsTable createAlias(String alias) {
    return $MessageRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertertimestamp =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterreasoningStartAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime?, int?> $converterreasoningStartAtn =
      NullAwareTypeConverter.wrap($converterreasoningStartAt);
  static TypeConverter<DateTime, int> $converterreasoningFinishedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime?, int?> $converterreasoningFinishedAtn =
      NullAwareTypeConverter.wrap($converterreasoningFinishedAt);
  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime?, int?> $converterupdatedAtn =
      NullAwareTypeConverter.wrap($converterupdatedAt);
}

class MessageRow extends DataClass implements Insertable<MessageRow> {
  final String id;
  final String conversationId;
  final String role;
  final DateTime timestamp;
  final String? modelId;
  final String? providerId;
  final int? totalTokens;
  final bool isStreaming;
  final DateTime? reasoningStartAt;
  final DateTime? reasoningFinishedAt;
  final String? translation;
  final String? reasoningSegmentsJson;
  final String? groupId;
  final int version;
  final int? promptTokens;
  final int? completionTokens;
  final int? cachedTokens;
  final int? durationMs;
  final int messageOrder;
  final DateTime? updatedAt;
  final String? senderId;
  final String extrasJson;
  const MessageRow({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.timestamp,
    this.modelId,
    this.providerId,
    this.totalTokens,
    required this.isStreaming,
    this.reasoningStartAt,
    this.reasoningFinishedAt,
    this.translation,
    this.reasoningSegmentsJson,
    this.groupId,
    required this.version,
    this.promptTokens,
    this.completionTokens,
    this.cachedTokens,
    this.durationMs,
    required this.messageOrder,
    this.updatedAt,
    this.senderId,
    required this.extrasJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['conversation_id'] = Variable<String>(conversationId);
    map['role'] = Variable<String>(role);
    {
      map['timestamp'] = Variable<int>(
        $MessageRowsTable.$convertertimestamp.toSql(timestamp),
      );
    }
    if (!nullToAbsent || modelId != null) {
      map['model_id'] = Variable<String>(modelId);
    }
    if (!nullToAbsent || providerId != null) {
      map['provider_id'] = Variable<String>(providerId);
    }
    if (!nullToAbsent || totalTokens != null) {
      map['total_tokens'] = Variable<int>(totalTokens);
    }
    map['is_streaming'] = Variable<bool>(isStreaming);
    if (!nullToAbsent || reasoningStartAt != null) {
      map['reasoning_start_at'] = Variable<int>(
        $MessageRowsTable.$converterreasoningStartAtn.toSql(reasoningStartAt),
      );
    }
    if (!nullToAbsent || reasoningFinishedAt != null) {
      map['reasoning_finished_at'] = Variable<int>(
        $MessageRowsTable.$converterreasoningFinishedAtn.toSql(
          reasoningFinishedAt,
        ),
      );
    }
    if (!nullToAbsent || translation != null) {
      map['translation'] = Variable<String>(translation);
    }
    if (!nullToAbsent || reasoningSegmentsJson != null) {
      map['reasoning_segments_json'] = Variable<String>(reasoningSegmentsJson);
    }
    if (!nullToAbsent || groupId != null) {
      map['group_id'] = Variable<String>(groupId);
    }
    map['version'] = Variable<int>(version);
    if (!nullToAbsent || promptTokens != null) {
      map['prompt_tokens'] = Variable<int>(promptTokens);
    }
    if (!nullToAbsent || completionTokens != null) {
      map['completion_tokens'] = Variable<int>(completionTokens);
    }
    if (!nullToAbsent || cachedTokens != null) {
      map['cached_tokens'] = Variable<int>(cachedTokens);
    }
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    map['message_order'] = Variable<int>(messageOrder);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(
        $MessageRowsTable.$converterupdatedAtn.toSql(updatedAt),
      );
    }
    if (!nullToAbsent || senderId != null) {
      map['sender_id'] = Variable<String>(senderId);
    }
    map['extras_json'] = Variable<String>(extrasJson);
    return map;
  }

  MessageRowsCompanion toCompanion(bool nullToAbsent) {
    return MessageRowsCompanion(
      id: Value(id),
      conversationId: Value(conversationId),
      role: Value(role),
      timestamp: Value(timestamp),
      modelId: modelId == null && nullToAbsent
          ? const Value.absent()
          : Value(modelId),
      providerId: providerId == null && nullToAbsent
          ? const Value.absent()
          : Value(providerId),
      totalTokens: totalTokens == null && nullToAbsent
          ? const Value.absent()
          : Value(totalTokens),
      isStreaming: Value(isStreaming),
      reasoningStartAt: reasoningStartAt == null && nullToAbsent
          ? const Value.absent()
          : Value(reasoningStartAt),
      reasoningFinishedAt: reasoningFinishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(reasoningFinishedAt),
      translation: translation == null && nullToAbsent
          ? const Value.absent()
          : Value(translation),
      reasoningSegmentsJson: reasoningSegmentsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(reasoningSegmentsJson),
      groupId: groupId == null && nullToAbsent
          ? const Value.absent()
          : Value(groupId),
      version: Value(version),
      promptTokens: promptTokens == null && nullToAbsent
          ? const Value.absent()
          : Value(promptTokens),
      completionTokens: completionTokens == null && nullToAbsent
          ? const Value.absent()
          : Value(completionTokens),
      cachedTokens: cachedTokens == null && nullToAbsent
          ? const Value.absent()
          : Value(cachedTokens),
      durationMs: durationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMs),
      messageOrder: Value(messageOrder),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
      senderId: senderId == null && nullToAbsent
          ? const Value.absent()
          : Value(senderId),
      extrasJson: Value(extrasJson),
    );
  }

  factory MessageRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MessageRow(
      id: serializer.fromJson<String>(json['id']),
      conversationId: serializer.fromJson<String>(json['conversationId']),
      role: serializer.fromJson<String>(json['role']),
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
      modelId: serializer.fromJson<String?>(json['modelId']),
      providerId: serializer.fromJson<String?>(json['providerId']),
      totalTokens: serializer.fromJson<int?>(json['totalTokens']),
      isStreaming: serializer.fromJson<bool>(json['isStreaming']),
      reasoningStartAt: serializer.fromJson<DateTime?>(
        json['reasoningStartAt'],
      ),
      reasoningFinishedAt: serializer.fromJson<DateTime?>(
        json['reasoningFinishedAt'],
      ),
      translation: serializer.fromJson<String?>(json['translation']),
      reasoningSegmentsJson: serializer.fromJson<String?>(
        json['reasoningSegmentsJson'],
      ),
      groupId: serializer.fromJson<String?>(json['groupId']),
      version: serializer.fromJson<int>(json['version']),
      promptTokens: serializer.fromJson<int?>(json['promptTokens']),
      completionTokens: serializer.fromJson<int?>(json['completionTokens']),
      cachedTokens: serializer.fromJson<int?>(json['cachedTokens']),
      durationMs: serializer.fromJson<int?>(json['durationMs']),
      messageOrder: serializer.fromJson<int>(json['messageOrder']),
      updatedAt: serializer.fromJson<DateTime?>(json['updatedAt']),
      senderId: serializer.fromJson<String?>(json['senderId']),
      extrasJson: serializer.fromJson<String>(json['extrasJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'conversationId': serializer.toJson<String>(conversationId),
      'role': serializer.toJson<String>(role),
      'timestamp': serializer.toJson<DateTime>(timestamp),
      'modelId': serializer.toJson<String?>(modelId),
      'providerId': serializer.toJson<String?>(providerId),
      'totalTokens': serializer.toJson<int?>(totalTokens),
      'isStreaming': serializer.toJson<bool>(isStreaming),
      'reasoningStartAt': serializer.toJson<DateTime?>(reasoningStartAt),
      'reasoningFinishedAt': serializer.toJson<DateTime?>(reasoningFinishedAt),
      'translation': serializer.toJson<String?>(translation),
      'reasoningSegmentsJson': serializer.toJson<String?>(
        reasoningSegmentsJson,
      ),
      'groupId': serializer.toJson<String?>(groupId),
      'version': serializer.toJson<int>(version),
      'promptTokens': serializer.toJson<int?>(promptTokens),
      'completionTokens': serializer.toJson<int?>(completionTokens),
      'cachedTokens': serializer.toJson<int?>(cachedTokens),
      'durationMs': serializer.toJson<int?>(durationMs),
      'messageOrder': serializer.toJson<int>(messageOrder),
      'updatedAt': serializer.toJson<DateTime?>(updatedAt),
      'senderId': serializer.toJson<String?>(senderId),
      'extrasJson': serializer.toJson<String>(extrasJson),
    };
  }

  MessageRow copyWith({
    String? id,
    String? conversationId,
    String? role,
    DateTime? timestamp,
    Value<String?> modelId = const Value.absent(),
    Value<String?> providerId = const Value.absent(),
    Value<int?> totalTokens = const Value.absent(),
    bool? isStreaming,
    Value<DateTime?> reasoningStartAt = const Value.absent(),
    Value<DateTime?> reasoningFinishedAt = const Value.absent(),
    Value<String?> translation = const Value.absent(),
    Value<String?> reasoningSegmentsJson = const Value.absent(),
    Value<String?> groupId = const Value.absent(),
    int? version,
    Value<int?> promptTokens = const Value.absent(),
    Value<int?> completionTokens = const Value.absent(),
    Value<int?> cachedTokens = const Value.absent(),
    Value<int?> durationMs = const Value.absent(),
    int? messageOrder,
    Value<DateTime?> updatedAt = const Value.absent(),
    Value<String?> senderId = const Value.absent(),
    String? extrasJson,
  }) => MessageRow(
    id: id ?? this.id,
    conversationId: conversationId ?? this.conversationId,
    role: role ?? this.role,
    timestamp: timestamp ?? this.timestamp,
    modelId: modelId.present ? modelId.value : this.modelId,
    providerId: providerId.present ? providerId.value : this.providerId,
    totalTokens: totalTokens.present ? totalTokens.value : this.totalTokens,
    isStreaming: isStreaming ?? this.isStreaming,
    reasoningStartAt: reasoningStartAt.present
        ? reasoningStartAt.value
        : this.reasoningStartAt,
    reasoningFinishedAt: reasoningFinishedAt.present
        ? reasoningFinishedAt.value
        : this.reasoningFinishedAt,
    translation: translation.present ? translation.value : this.translation,
    reasoningSegmentsJson: reasoningSegmentsJson.present
        ? reasoningSegmentsJson.value
        : this.reasoningSegmentsJson,
    groupId: groupId.present ? groupId.value : this.groupId,
    version: version ?? this.version,
    promptTokens: promptTokens.present ? promptTokens.value : this.promptTokens,
    completionTokens: completionTokens.present
        ? completionTokens.value
        : this.completionTokens,
    cachedTokens: cachedTokens.present ? cachedTokens.value : this.cachedTokens,
    durationMs: durationMs.present ? durationMs.value : this.durationMs,
    messageOrder: messageOrder ?? this.messageOrder,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
    senderId: senderId.present ? senderId.value : this.senderId,
    extrasJson: extrasJson ?? this.extrasJson,
  );
  MessageRow copyWithCompanion(MessageRowsCompanion data) {
    return MessageRow(
      id: data.id.present ? data.id.value : this.id,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      role: data.role.present ? data.role.value : this.role,
      timestamp: data.timestamp.present ? data.timestamp.value : this.timestamp,
      modelId: data.modelId.present ? data.modelId.value : this.modelId,
      providerId: data.providerId.present
          ? data.providerId.value
          : this.providerId,
      totalTokens: data.totalTokens.present
          ? data.totalTokens.value
          : this.totalTokens,
      isStreaming: data.isStreaming.present
          ? data.isStreaming.value
          : this.isStreaming,
      reasoningStartAt: data.reasoningStartAt.present
          ? data.reasoningStartAt.value
          : this.reasoningStartAt,
      reasoningFinishedAt: data.reasoningFinishedAt.present
          ? data.reasoningFinishedAt.value
          : this.reasoningFinishedAt,
      translation: data.translation.present
          ? data.translation.value
          : this.translation,
      reasoningSegmentsJson: data.reasoningSegmentsJson.present
          ? data.reasoningSegmentsJson.value
          : this.reasoningSegmentsJson,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      version: data.version.present ? data.version.value : this.version,
      promptTokens: data.promptTokens.present
          ? data.promptTokens.value
          : this.promptTokens,
      completionTokens: data.completionTokens.present
          ? data.completionTokens.value
          : this.completionTokens,
      cachedTokens: data.cachedTokens.present
          ? data.cachedTokens.value
          : this.cachedTokens,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      messageOrder: data.messageOrder.present
          ? data.messageOrder.value
          : this.messageOrder,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      senderId: data.senderId.present ? data.senderId.value : this.senderId,
      extrasJson: data.extrasJson.present
          ? data.extrasJson.value
          : this.extrasJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MessageRow(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('role: $role, ')
          ..write('timestamp: $timestamp, ')
          ..write('modelId: $modelId, ')
          ..write('providerId: $providerId, ')
          ..write('totalTokens: $totalTokens, ')
          ..write('isStreaming: $isStreaming, ')
          ..write('reasoningStartAt: $reasoningStartAt, ')
          ..write('reasoningFinishedAt: $reasoningFinishedAt, ')
          ..write('translation: $translation, ')
          ..write('reasoningSegmentsJson: $reasoningSegmentsJson, ')
          ..write('groupId: $groupId, ')
          ..write('version: $version, ')
          ..write('promptTokens: $promptTokens, ')
          ..write('completionTokens: $completionTokens, ')
          ..write('cachedTokens: $cachedTokens, ')
          ..write('durationMs: $durationMs, ')
          ..write('messageOrder: $messageOrder, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('senderId: $senderId, ')
          ..write('extrasJson: $extrasJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    conversationId,
    role,
    timestamp,
    modelId,
    providerId,
    totalTokens,
    isStreaming,
    reasoningStartAt,
    reasoningFinishedAt,
    translation,
    reasoningSegmentsJson,
    groupId,
    version,
    promptTokens,
    completionTokens,
    cachedTokens,
    durationMs,
    messageOrder,
    updatedAt,
    senderId,
    extrasJson,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MessageRow &&
          other.id == this.id &&
          other.conversationId == this.conversationId &&
          other.role == this.role &&
          other.timestamp == this.timestamp &&
          other.modelId == this.modelId &&
          other.providerId == this.providerId &&
          other.totalTokens == this.totalTokens &&
          other.isStreaming == this.isStreaming &&
          other.reasoningStartAt == this.reasoningStartAt &&
          other.reasoningFinishedAt == this.reasoningFinishedAt &&
          other.translation == this.translation &&
          other.reasoningSegmentsJson == this.reasoningSegmentsJson &&
          other.groupId == this.groupId &&
          other.version == this.version &&
          other.promptTokens == this.promptTokens &&
          other.completionTokens == this.completionTokens &&
          other.cachedTokens == this.cachedTokens &&
          other.durationMs == this.durationMs &&
          other.messageOrder == this.messageOrder &&
          other.updatedAt == this.updatedAt &&
          other.senderId == this.senderId &&
          other.extrasJson == this.extrasJson);
}

class MessageRowsCompanion extends UpdateCompanion<MessageRow> {
  final Value<String> id;
  final Value<String> conversationId;
  final Value<String> role;
  final Value<DateTime> timestamp;
  final Value<String?> modelId;
  final Value<String?> providerId;
  final Value<int?> totalTokens;
  final Value<bool> isStreaming;
  final Value<DateTime?> reasoningStartAt;
  final Value<DateTime?> reasoningFinishedAt;
  final Value<String?> translation;
  final Value<String?> reasoningSegmentsJson;
  final Value<String?> groupId;
  final Value<int> version;
  final Value<int?> promptTokens;
  final Value<int?> completionTokens;
  final Value<int?> cachedTokens;
  final Value<int?> durationMs;
  final Value<int> messageOrder;
  final Value<DateTime?> updatedAt;
  final Value<String?> senderId;
  final Value<String> extrasJson;
  final Value<int> rowid;
  const MessageRowsCompanion({
    this.id = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.role = const Value.absent(),
    this.timestamp = const Value.absent(),
    this.modelId = const Value.absent(),
    this.providerId = const Value.absent(),
    this.totalTokens = const Value.absent(),
    this.isStreaming = const Value.absent(),
    this.reasoningStartAt = const Value.absent(),
    this.reasoningFinishedAt = const Value.absent(),
    this.translation = const Value.absent(),
    this.reasoningSegmentsJson = const Value.absent(),
    this.groupId = const Value.absent(),
    this.version = const Value.absent(),
    this.promptTokens = const Value.absent(),
    this.completionTokens = const Value.absent(),
    this.cachedTokens = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.messageOrder = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.senderId = const Value.absent(),
    this.extrasJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MessageRowsCompanion.insert({
    required String id,
    required String conversationId,
    required String role,
    required DateTime timestamp,
    this.modelId = const Value.absent(),
    this.providerId = const Value.absent(),
    this.totalTokens = const Value.absent(),
    this.isStreaming = const Value.absent(),
    this.reasoningStartAt = const Value.absent(),
    this.reasoningFinishedAt = const Value.absent(),
    this.translation = const Value.absent(),
    this.reasoningSegmentsJson = const Value.absent(),
    this.groupId = const Value.absent(),
    this.version = const Value.absent(),
    this.promptTokens = const Value.absent(),
    this.completionTokens = const Value.absent(),
    this.cachedTokens = const Value.absent(),
    this.durationMs = const Value.absent(),
    required int messageOrder,
    this.updatedAt = const Value.absent(),
    this.senderId = const Value.absent(),
    this.extrasJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       conversationId = Value(conversationId),
       role = Value(role),
       timestamp = Value(timestamp),
       messageOrder = Value(messageOrder);
  static Insertable<MessageRow> custom({
    Expression<String>? id,
    Expression<String>? conversationId,
    Expression<String>? role,
    Expression<int>? timestamp,
    Expression<String>? modelId,
    Expression<String>? providerId,
    Expression<int>? totalTokens,
    Expression<bool>? isStreaming,
    Expression<int>? reasoningStartAt,
    Expression<int>? reasoningFinishedAt,
    Expression<String>? translation,
    Expression<String>? reasoningSegmentsJson,
    Expression<String>? groupId,
    Expression<int>? version,
    Expression<int>? promptTokens,
    Expression<int>? completionTokens,
    Expression<int>? cachedTokens,
    Expression<int>? durationMs,
    Expression<int>? messageOrder,
    Expression<int>? updatedAt,
    Expression<String>? senderId,
    Expression<String>? extrasJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (conversationId != null) 'conversation_id': conversationId,
      if (role != null) 'role': role,
      if (timestamp != null) 'timestamp': timestamp,
      if (modelId != null) 'model_id': modelId,
      if (providerId != null) 'provider_id': providerId,
      if (totalTokens != null) 'total_tokens': totalTokens,
      if (isStreaming != null) 'is_streaming': isStreaming,
      if (reasoningStartAt != null) 'reasoning_start_at': reasoningStartAt,
      if (reasoningFinishedAt != null)
        'reasoning_finished_at': reasoningFinishedAt,
      if (translation != null) 'translation': translation,
      if (reasoningSegmentsJson != null)
        'reasoning_segments_json': reasoningSegmentsJson,
      if (groupId != null) 'group_id': groupId,
      if (version != null) 'version': version,
      if (promptTokens != null) 'prompt_tokens': promptTokens,
      if (completionTokens != null) 'completion_tokens': completionTokens,
      if (cachedTokens != null) 'cached_tokens': cachedTokens,
      if (durationMs != null) 'duration_ms': durationMs,
      if (messageOrder != null) 'message_order': messageOrder,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (senderId != null) 'sender_id': senderId,
      if (extrasJson != null) 'extras_json': extrasJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MessageRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? conversationId,
    Value<String>? role,
    Value<DateTime>? timestamp,
    Value<String?>? modelId,
    Value<String?>? providerId,
    Value<int?>? totalTokens,
    Value<bool>? isStreaming,
    Value<DateTime?>? reasoningStartAt,
    Value<DateTime?>? reasoningFinishedAt,
    Value<String?>? translation,
    Value<String?>? reasoningSegmentsJson,
    Value<String?>? groupId,
    Value<int>? version,
    Value<int?>? promptTokens,
    Value<int?>? completionTokens,
    Value<int?>? cachedTokens,
    Value<int?>? durationMs,
    Value<int>? messageOrder,
    Value<DateTime?>? updatedAt,
    Value<String?>? senderId,
    Value<String>? extrasJson,
    Value<int>? rowid,
  }) {
    return MessageRowsCompanion(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      role: role ?? this.role,
      timestamp: timestamp ?? this.timestamp,
      modelId: modelId ?? this.modelId,
      providerId: providerId ?? this.providerId,
      totalTokens: totalTokens ?? this.totalTokens,
      isStreaming: isStreaming ?? this.isStreaming,
      reasoningStartAt: reasoningStartAt ?? this.reasoningStartAt,
      reasoningFinishedAt: reasoningFinishedAt ?? this.reasoningFinishedAt,
      translation: translation ?? this.translation,
      reasoningSegmentsJson:
          reasoningSegmentsJson ?? this.reasoningSegmentsJson,
      groupId: groupId ?? this.groupId,
      version: version ?? this.version,
      promptTokens: promptTokens ?? this.promptTokens,
      completionTokens: completionTokens ?? this.completionTokens,
      cachedTokens: cachedTokens ?? this.cachedTokens,
      durationMs: durationMs ?? this.durationMs,
      messageOrder: messageOrder ?? this.messageOrder,
      updatedAt: updatedAt ?? this.updatedAt,
      senderId: senderId ?? this.senderId,
      extrasJson: extrasJson ?? this.extrasJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<int>(
        $MessageRowsTable.$convertertimestamp.toSql(timestamp.value),
      );
    }
    if (modelId.present) {
      map['model_id'] = Variable<String>(modelId.value);
    }
    if (providerId.present) {
      map['provider_id'] = Variable<String>(providerId.value);
    }
    if (totalTokens.present) {
      map['total_tokens'] = Variable<int>(totalTokens.value);
    }
    if (isStreaming.present) {
      map['is_streaming'] = Variable<bool>(isStreaming.value);
    }
    if (reasoningStartAt.present) {
      map['reasoning_start_at'] = Variable<int>(
        $MessageRowsTable.$converterreasoningStartAtn.toSql(
          reasoningStartAt.value,
        ),
      );
    }
    if (reasoningFinishedAt.present) {
      map['reasoning_finished_at'] = Variable<int>(
        $MessageRowsTable.$converterreasoningFinishedAtn.toSql(
          reasoningFinishedAt.value,
        ),
      );
    }
    if (translation.present) {
      map['translation'] = Variable<String>(translation.value);
    }
    if (reasoningSegmentsJson.present) {
      map['reasoning_segments_json'] = Variable<String>(
        reasoningSegmentsJson.value,
      );
    }
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (promptTokens.present) {
      map['prompt_tokens'] = Variable<int>(promptTokens.value);
    }
    if (completionTokens.present) {
      map['completion_tokens'] = Variable<int>(completionTokens.value);
    }
    if (cachedTokens.present) {
      map['cached_tokens'] = Variable<int>(cachedTokens.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (messageOrder.present) {
      map['message_order'] = Variable<int>(messageOrder.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $MessageRowsTable.$converterupdatedAtn.toSql(updatedAt.value),
      );
    }
    if (senderId.present) {
      map['sender_id'] = Variable<String>(senderId.value);
    }
    if (extrasJson.present) {
      map['extras_json'] = Variable<String>(extrasJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessageRowsCompanion(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('role: $role, ')
          ..write('timestamp: $timestamp, ')
          ..write('modelId: $modelId, ')
          ..write('providerId: $providerId, ')
          ..write('totalTokens: $totalTokens, ')
          ..write('isStreaming: $isStreaming, ')
          ..write('reasoningStartAt: $reasoningStartAt, ')
          ..write('reasoningFinishedAt: $reasoningFinishedAt, ')
          ..write('translation: $translation, ')
          ..write('reasoningSegmentsJson: $reasoningSegmentsJson, ')
          ..write('groupId: $groupId, ')
          ..write('version: $version, ')
          ..write('promptTokens: $promptTokens, ')
          ..write('completionTokens: $completionTokens, ')
          ..write('cachedTokens: $cachedTokens, ')
          ..write('durationMs: $durationMs, ')
          ..write('messageOrder: $messageOrder, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('senderId: $senderId, ')
          ..write('extrasJson: $extrasJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GenUiSurfaceStateRowsTable extends GenUiSurfaceStateRows
    with TableInfo<$GenUiSurfaceStateRowsTable, GenUiSurfaceStateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GenUiSurfaceStateRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _revisionIdMeta = const VerificationMeta(
    'revisionId',
  );
  @override
  late final GeneratedColumn<String> revisionId = GeneratedColumn<String>(
    'revision_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES message_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _surfaceKeyMeta = const VerificationMeta(
    'surfaceKey',
  );
  @override
  late final GeneratedColumn<String> surfaceKey = GeneratedColumn<String>(
    'surface_key',
    aliasedName,
    false,
    check: () => surfaceKey.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceHashMeta = const VerificationMeta(
    'sourceHash',
  );
  @override
  late final GeneratedColumn<String> sourceHash = GeneratedColumn<String>(
    'source_hash',
    aliasedName,
    false,
    check: () => sourceHash.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateVersionMeta = const VerificationMeta(
    'stateVersion',
  );
  @override
  late final GeneratedColumn<int> stateVersion = GeneratedColumn<int>(
    'state_version',
    aliasedName,
    false,
    check: () => const CustomExpression<bool>(
      "typeof(state_version) = 'integer' AND state_version > 0",
    ),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _stateJsonMeta = const VerificationMeta(
    'stateJson',
  );
  @override
  late final GeneratedColumn<String> stateJson = GeneratedColumn<String>(
    'state_json',
    aliasedName,
    false,
    check: () => const CustomExpression<bool>(
      'length(CAST(state_json AS BLOB)) <= ${UiBudgets.stateBytes} AND '
      'CASE WHEN json_valid(state_json) THEN '
      "json_type(state_json) IS 'object' AND "
      "json_type(state_json, '\$.inputs') IS 'object' AND "
      "json_type(state_json, '\$.view') IS 'object' ELSE 0 END",
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{"inputs":{},"view":{}}'),
  );
  static const VerificationMeta _searchTextMeta = const VerificationMeta(
    'searchText',
  );
  @override
  late final GeneratedColumn<String> searchText = GeneratedColumn<String>(
    'search_text',
    aliasedName,
    false,
    check: () => const CustomExpression<bool>(
      'length(CAST(search_text AS BLOB)) <= ${UiBudgets.searchTextBytes}',
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>(
        $GenUiSurfaceStateRowsTable.$converterupdatedAt,
      );
  @override
  List<GeneratedColumn> get $columns => [
    revisionId,
    surfaceKey,
    sourceHash,
    stateVersion,
    stateJson,
    searchText,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'gen_ui_surface_state_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<GenUiSurfaceStateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('revision_id')) {
      context.handle(
        _revisionIdMeta,
        revisionId.isAcceptableOrUnknown(data['revision_id']!, _revisionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionIdMeta);
    }
    if (data.containsKey('surface_key')) {
      context.handle(
        _surfaceKeyMeta,
        surfaceKey.isAcceptableOrUnknown(data['surface_key']!, _surfaceKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_surfaceKeyMeta);
    }
    if (data.containsKey('source_hash')) {
      context.handle(
        _sourceHashMeta,
        sourceHash.isAcceptableOrUnknown(data['source_hash']!, _sourceHashMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceHashMeta);
    }
    if (data.containsKey('state_version')) {
      context.handle(
        _stateVersionMeta,
        stateVersion.isAcceptableOrUnknown(
          data['state_version']!,
          _stateVersionMeta,
        ),
      );
    }
    if (data.containsKey('state_json')) {
      context.handle(
        _stateJsonMeta,
        stateJson.isAcceptableOrUnknown(data['state_json']!, _stateJsonMeta),
      );
    }
    if (data.containsKey('search_text')) {
      context.handle(
        _searchTextMeta,
        searchText.isAcceptableOrUnknown(data['search_text']!, _searchTextMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {revisionId, surfaceKey};
  @override
  GenUiSurfaceStateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GenUiSurfaceStateRow(
      revisionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revision_id'],
      )!,
      surfaceKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}surface_key'],
      )!,
      sourceHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_hash'],
      )!,
      stateVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}state_version'],
      )!,
      stateJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state_json'],
      )!,
      searchText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}search_text'],
      )!,
      updatedAt: $GenUiSurfaceStateRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $GenUiSurfaceStateRowsTable createAlias(String alias) {
    return $GenUiSurfaceStateRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class GenUiSurfaceStateRow extends DataClass
    implements Insertable<GenUiSurfaceStateRow> {
  final String revisionId;
  final String surfaceKey;
  final String sourceHash;
  final int stateVersion;
  final String stateJson;
  final String searchText;
  final DateTime updatedAt;
  const GenUiSurfaceStateRow({
    required this.revisionId,
    required this.surfaceKey,
    required this.sourceHash,
    required this.stateVersion,
    required this.stateJson,
    required this.searchText,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['revision_id'] = Variable<String>(revisionId);
    map['surface_key'] = Variable<String>(surfaceKey);
    map['source_hash'] = Variable<String>(sourceHash);
    map['state_version'] = Variable<int>(stateVersion);
    map['state_json'] = Variable<String>(stateJson);
    map['search_text'] = Variable<String>(searchText);
    {
      map['updated_at'] = Variable<int>(
        $GenUiSurfaceStateRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  GenUiSurfaceStateRowsCompanion toCompanion(bool nullToAbsent) {
    return GenUiSurfaceStateRowsCompanion(
      revisionId: Value(revisionId),
      surfaceKey: Value(surfaceKey),
      sourceHash: Value(sourceHash),
      stateVersion: Value(stateVersion),
      stateJson: Value(stateJson),
      searchText: Value(searchText),
      updatedAt: Value(updatedAt),
    );
  }

  factory GenUiSurfaceStateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GenUiSurfaceStateRow(
      revisionId: serializer.fromJson<String>(json['revisionId']),
      surfaceKey: serializer.fromJson<String>(json['surfaceKey']),
      sourceHash: serializer.fromJson<String>(json['sourceHash']),
      stateVersion: serializer.fromJson<int>(json['stateVersion']),
      stateJson: serializer.fromJson<String>(json['stateJson']),
      searchText: serializer.fromJson<String>(json['searchText']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'revisionId': serializer.toJson<String>(revisionId),
      'surfaceKey': serializer.toJson<String>(surfaceKey),
      'sourceHash': serializer.toJson<String>(sourceHash),
      'stateVersion': serializer.toJson<int>(stateVersion),
      'stateJson': serializer.toJson<String>(stateJson),
      'searchText': serializer.toJson<String>(searchText),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  GenUiSurfaceStateRow copyWith({
    String? revisionId,
    String? surfaceKey,
    String? sourceHash,
    int? stateVersion,
    String? stateJson,
    String? searchText,
    DateTime? updatedAt,
  }) => GenUiSurfaceStateRow(
    revisionId: revisionId ?? this.revisionId,
    surfaceKey: surfaceKey ?? this.surfaceKey,
    sourceHash: sourceHash ?? this.sourceHash,
    stateVersion: stateVersion ?? this.stateVersion,
    stateJson: stateJson ?? this.stateJson,
    searchText: searchText ?? this.searchText,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  GenUiSurfaceStateRow copyWithCompanion(GenUiSurfaceStateRowsCompanion data) {
    return GenUiSurfaceStateRow(
      revisionId: data.revisionId.present
          ? data.revisionId.value
          : this.revisionId,
      surfaceKey: data.surfaceKey.present
          ? data.surfaceKey.value
          : this.surfaceKey,
      sourceHash: data.sourceHash.present
          ? data.sourceHash.value
          : this.sourceHash,
      stateVersion: data.stateVersion.present
          ? data.stateVersion.value
          : this.stateVersion,
      stateJson: data.stateJson.present ? data.stateJson.value : this.stateJson,
      searchText: data.searchText.present
          ? data.searchText.value
          : this.searchText,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GenUiSurfaceStateRow(')
          ..write('revisionId: $revisionId, ')
          ..write('surfaceKey: $surfaceKey, ')
          ..write('sourceHash: $sourceHash, ')
          ..write('stateVersion: $stateVersion, ')
          ..write('stateJson: $stateJson, ')
          ..write('searchText: $searchText, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    revisionId,
    surfaceKey,
    sourceHash,
    stateVersion,
    stateJson,
    searchText,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GenUiSurfaceStateRow &&
          other.revisionId == this.revisionId &&
          other.surfaceKey == this.surfaceKey &&
          other.sourceHash == this.sourceHash &&
          other.stateVersion == this.stateVersion &&
          other.stateJson == this.stateJson &&
          other.searchText == this.searchText &&
          other.updatedAt == this.updatedAt);
}

class GenUiSurfaceStateRowsCompanion
    extends UpdateCompanion<GenUiSurfaceStateRow> {
  final Value<String> revisionId;
  final Value<String> surfaceKey;
  final Value<String> sourceHash;
  final Value<int> stateVersion;
  final Value<String> stateJson;
  final Value<String> searchText;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const GenUiSurfaceStateRowsCompanion({
    this.revisionId = const Value.absent(),
    this.surfaceKey = const Value.absent(),
    this.sourceHash = const Value.absent(),
    this.stateVersion = const Value.absent(),
    this.stateJson = const Value.absent(),
    this.searchText = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GenUiSurfaceStateRowsCompanion.insert({
    required String revisionId,
    required String surfaceKey,
    required String sourceHash,
    this.stateVersion = const Value.absent(),
    this.stateJson = const Value.absent(),
    this.searchText = const Value.absent(),
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : revisionId = Value(revisionId),
       surfaceKey = Value(surfaceKey),
       sourceHash = Value(sourceHash),
       updatedAt = Value(updatedAt);
  static Insertable<GenUiSurfaceStateRow> custom({
    Expression<String>? revisionId,
    Expression<String>? surfaceKey,
    Expression<String>? sourceHash,
    Expression<int>? stateVersion,
    Expression<String>? stateJson,
    Expression<String>? searchText,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (revisionId != null) 'revision_id': revisionId,
      if (surfaceKey != null) 'surface_key': surfaceKey,
      if (sourceHash != null) 'source_hash': sourceHash,
      if (stateVersion != null) 'state_version': stateVersion,
      if (stateJson != null) 'state_json': stateJson,
      if (searchText != null) 'search_text': searchText,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GenUiSurfaceStateRowsCompanion copyWith({
    Value<String>? revisionId,
    Value<String>? surfaceKey,
    Value<String>? sourceHash,
    Value<int>? stateVersion,
    Value<String>? stateJson,
    Value<String>? searchText,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return GenUiSurfaceStateRowsCompanion(
      revisionId: revisionId ?? this.revisionId,
      surfaceKey: surfaceKey ?? this.surfaceKey,
      sourceHash: sourceHash ?? this.sourceHash,
      stateVersion: stateVersion ?? this.stateVersion,
      stateJson: stateJson ?? this.stateJson,
      searchText: searchText ?? this.searchText,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (revisionId.present) {
      map['revision_id'] = Variable<String>(revisionId.value);
    }
    if (surfaceKey.present) {
      map['surface_key'] = Variable<String>(surfaceKey.value);
    }
    if (sourceHash.present) {
      map['source_hash'] = Variable<String>(sourceHash.value);
    }
    if (stateVersion.present) {
      map['state_version'] = Variable<int>(stateVersion.value);
    }
    if (stateJson.present) {
      map['state_json'] = Variable<String>(stateJson.value);
    }
    if (searchText.present) {
      map['search_text'] = Variable<String>(searchText.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $GenUiSurfaceStateRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GenUiSurfaceStateRowsCompanion(')
          ..write('revisionId: $revisionId, ')
          ..write('surfaceKey: $surfaceKey, ')
          ..write('sourceHash: $sourceHash, ')
          ..write('stateVersion: $stateVersion, ')
          ..write('stateJson: $stateJson, ')
          ..write('searchText: $searchText, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ConversationMcpServerRowsTable extends ConversationMcpServerRows
    with TableInfo<$ConversationMcpServerRowsTable, ConversationMcpServerRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ConversationMcpServerRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES conversation_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<String> serverId = GeneratedColumn<String>(
    'server_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ordinalMeta = const VerificationMeta(
    'ordinal',
  );
  @override
  late final GeneratedColumn<int> ordinal = GeneratedColumn<int>(
    'ordinal',
    aliasedName,
    false,
    check: () => ComparableExpr(ordinal).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [conversationId, serverId, ordinal];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'conversation_mcp_server_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ConversationMcpServerRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    } else if (isInserting) {
      context.missing(_serverIdMeta);
    }
    if (data.containsKey('ordinal')) {
      context.handle(
        _ordinalMeta,
        ordinal.isAcceptableOrUnknown(data['ordinal']!, _ordinalMeta),
      );
    } else if (isInserting) {
      context.missing(_ordinalMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {conversationId, serverId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {conversationId, ordinal},
  ];
  @override
  ConversationMcpServerRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ConversationMcpServerRow(
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_id'],
      )!,
      ordinal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ordinal'],
      )!,
    );
  }

  @override
  $ConversationMcpServerRowsTable createAlias(String alias) {
    return $ConversationMcpServerRowsTable(attachedDatabase, alias);
  }
}

class ConversationMcpServerRow extends DataClass
    implements Insertable<ConversationMcpServerRow> {
  final String conversationId;
  final String serverId;
  final int ordinal;
  const ConversationMcpServerRow({
    required this.conversationId,
    required this.serverId,
    required this.ordinal,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['conversation_id'] = Variable<String>(conversationId);
    map['server_id'] = Variable<String>(serverId);
    map['ordinal'] = Variable<int>(ordinal);
    return map;
  }

  ConversationMcpServerRowsCompanion toCompanion(bool nullToAbsent) {
    return ConversationMcpServerRowsCompanion(
      conversationId: Value(conversationId),
      serverId: Value(serverId),
      ordinal: Value(ordinal),
    );
  }

  factory ConversationMcpServerRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ConversationMcpServerRow(
      conversationId: serializer.fromJson<String>(json['conversationId']),
      serverId: serializer.fromJson<String>(json['serverId']),
      ordinal: serializer.fromJson<int>(json['ordinal']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'conversationId': serializer.toJson<String>(conversationId),
      'serverId': serializer.toJson<String>(serverId),
      'ordinal': serializer.toJson<int>(ordinal),
    };
  }

  ConversationMcpServerRow copyWith({
    String? conversationId,
    String? serverId,
    int? ordinal,
  }) => ConversationMcpServerRow(
    conversationId: conversationId ?? this.conversationId,
    serverId: serverId ?? this.serverId,
    ordinal: ordinal ?? this.ordinal,
  );
  ConversationMcpServerRow copyWithCompanion(
    ConversationMcpServerRowsCompanion data,
  ) {
    return ConversationMcpServerRow(
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      ordinal: data.ordinal.present ? data.ordinal.value : this.ordinal,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ConversationMcpServerRow(')
          ..write('conversationId: $conversationId, ')
          ..write('serverId: $serverId, ')
          ..write('ordinal: $ordinal')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(conversationId, serverId, ordinal);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ConversationMcpServerRow &&
          other.conversationId == this.conversationId &&
          other.serverId == this.serverId &&
          other.ordinal == this.ordinal);
}

class ConversationMcpServerRowsCompanion
    extends UpdateCompanion<ConversationMcpServerRow> {
  final Value<String> conversationId;
  final Value<String> serverId;
  final Value<int> ordinal;
  final Value<int> rowid;
  const ConversationMcpServerRowsCompanion({
    this.conversationId = const Value.absent(),
    this.serverId = const Value.absent(),
    this.ordinal = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ConversationMcpServerRowsCompanion.insert({
    required String conversationId,
    required String serverId,
    required int ordinal,
    this.rowid = const Value.absent(),
  }) : conversationId = Value(conversationId),
       serverId = Value(serverId),
       ordinal = Value(ordinal);
  static Insertable<ConversationMcpServerRow> custom({
    Expression<String>? conversationId,
    Expression<String>? serverId,
    Expression<int>? ordinal,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (conversationId != null) 'conversation_id': conversationId,
      if (serverId != null) 'server_id': serverId,
      if (ordinal != null) 'ordinal': ordinal,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ConversationMcpServerRowsCompanion copyWith({
    Value<String>? conversationId,
    Value<String>? serverId,
    Value<int>? ordinal,
    Value<int>? rowid,
  }) {
    return ConversationMcpServerRowsCompanion(
      conversationId: conversationId ?? this.conversationId,
      serverId: serverId ?? this.serverId,
      ordinal: ordinal ?? this.ordinal,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<String>(serverId.value);
    }
    if (ordinal.present) {
      map['ordinal'] = Variable<int>(ordinal.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ConversationMcpServerRowsCompanion(')
          ..write('conversationId: $conversationId, ')
          ..write('serverId: $serverId, ')
          ..write('ordinal: $ordinal, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChatStorageMetaRowsTable extends ChatStorageMetaRows
    with TableInfo<$ChatStorageMetaRowsTable, ChatStorageMetaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChatStorageMetaRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chat_storage_meta_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChatStorageMetaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  ChatStorageMetaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChatStorageMetaRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $ChatStorageMetaRowsTable createAlias(String alias) {
    return $ChatStorageMetaRowsTable(attachedDatabase, alias);
  }
}

class ChatStorageMetaRow extends DataClass
    implements Insertable<ChatStorageMetaRow> {
  final String key;
  final String value;
  const ChatStorageMetaRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  ChatStorageMetaRowsCompanion toCompanion(bool nullToAbsent) {
    return ChatStorageMetaRowsCompanion(key: Value(key), value: Value(value));
  }

  factory ChatStorageMetaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChatStorageMetaRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  ChatStorageMetaRow copyWith({String? key, String? value}) =>
      ChatStorageMetaRow(key: key ?? this.key, value: value ?? this.value);
  ChatStorageMetaRow copyWithCompanion(ChatStorageMetaRowsCompanion data) {
    return ChatStorageMetaRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChatStorageMetaRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChatStorageMetaRow &&
          other.key == this.key &&
          other.value == this.value);
}

class ChatStorageMetaRowsCompanion extends UpdateCompanion<ChatStorageMetaRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const ChatStorageMetaRowsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChatStorageMetaRowsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<ChatStorageMetaRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChatStorageMetaRowsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return ChatStorageMetaRowsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChatStorageMetaRowsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MessagePartRowsTable extends MessagePartRows
    with TableInfo<$MessagePartRowsTable, MessagePartRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessagePartRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _partIdMeta = const VerificationMeta('partId');
  @override
  late final GeneratedColumn<int> partId = GeneratedColumn<int>(
    'part_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revisionIdMeta = const VerificationMeta(
    'revisionId',
  );
  @override
  late final GeneratedColumn<String> revisionId = GeneratedColumn<String>(
    'revision_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ordinalMeta = const VerificationMeta(
    'ordinal',
  );
  @override
  late final GeneratedColumn<int> ordinal = GeneratedColumn<int>(
    'ordinal',
    aliasedName,
    false,
    check: () => ComparableExpr(ordinal).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    check: () => kind.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($MessagePartRowsTable.$convertercreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($MessagePartRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    partId,
    conversationId,
    revisionId,
    ordinal,
    kind,
    payload,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'message_part_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<MessagePartRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('part_id')) {
      context.handle(
        _partIdMeta,
        partId.isAcceptableOrUnknown(data['part_id']!, _partIdMeta),
      );
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('revision_id')) {
      context.handle(
        _revisionIdMeta,
        revisionId.isAcceptableOrUnknown(data['revision_id']!, _revisionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionIdMeta);
    }
    if (data.containsKey('ordinal')) {
      context.handle(
        _ordinalMeta,
        ordinal.isAcceptableOrUnknown(data['ordinal']!, _ordinalMeta),
      );
    } else if (isInserting) {
      context.missing(_ordinalMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {partId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {revisionId, ordinal},
  ];
  @override
  MessagePartRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MessagePartRow(
      partId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}part_id'],
      )!,
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      revisionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revision_id'],
      )!,
      ordinal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ordinal'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      createdAt: $MessagePartRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      updatedAt: $MessagePartRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $MessagePartRowsTable createAlias(String alias) {
    return $MessagePartRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class MessagePartRow extends DataClass implements Insertable<MessagePartRow> {
  final int partId;
  final String conversationId;
  final String revisionId;
  final int ordinal;
  final String kind;
  final String payload;
  final DateTime createdAt;
  final DateTime updatedAt;
  const MessagePartRow({
    required this.partId,
    required this.conversationId,
    required this.revisionId,
    required this.ordinal,
    required this.kind,
    required this.payload,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['part_id'] = Variable<int>(partId);
    map['conversation_id'] = Variable<String>(conversationId);
    map['revision_id'] = Variable<String>(revisionId);
    map['ordinal'] = Variable<int>(ordinal);
    map['kind'] = Variable<String>(kind);
    map['payload'] = Variable<String>(payload);
    {
      map['created_at'] = Variable<int>(
        $MessagePartRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    {
      map['updated_at'] = Variable<int>(
        $MessagePartRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  MessagePartRowsCompanion toCompanion(bool nullToAbsent) {
    return MessagePartRowsCompanion(
      partId: Value(partId),
      conversationId: Value(conversationId),
      revisionId: Value(revisionId),
      ordinal: Value(ordinal),
      kind: Value(kind),
      payload: Value(payload),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory MessagePartRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MessagePartRow(
      partId: serializer.fromJson<int>(json['partId']),
      conversationId: serializer.fromJson<String>(json['conversationId']),
      revisionId: serializer.fromJson<String>(json['revisionId']),
      ordinal: serializer.fromJson<int>(json['ordinal']),
      kind: serializer.fromJson<String>(json['kind']),
      payload: serializer.fromJson<String>(json['payload']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'partId': serializer.toJson<int>(partId),
      'conversationId': serializer.toJson<String>(conversationId),
      'revisionId': serializer.toJson<String>(revisionId),
      'ordinal': serializer.toJson<int>(ordinal),
      'kind': serializer.toJson<String>(kind),
      'payload': serializer.toJson<String>(payload),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  MessagePartRow copyWith({
    int? partId,
    String? conversationId,
    String? revisionId,
    int? ordinal,
    String? kind,
    String? payload,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => MessagePartRow(
    partId: partId ?? this.partId,
    conversationId: conversationId ?? this.conversationId,
    revisionId: revisionId ?? this.revisionId,
    ordinal: ordinal ?? this.ordinal,
    kind: kind ?? this.kind,
    payload: payload ?? this.payload,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  MessagePartRow copyWithCompanion(MessagePartRowsCompanion data) {
    return MessagePartRow(
      partId: data.partId.present ? data.partId.value : this.partId,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      revisionId: data.revisionId.present
          ? data.revisionId.value
          : this.revisionId,
      ordinal: data.ordinal.present ? data.ordinal.value : this.ordinal,
      kind: data.kind.present ? data.kind.value : this.kind,
      payload: data.payload.present ? data.payload.value : this.payload,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MessagePartRow(')
          ..write('partId: $partId, ')
          ..write('conversationId: $conversationId, ')
          ..write('revisionId: $revisionId, ')
          ..write('ordinal: $ordinal, ')
          ..write('kind: $kind, ')
          ..write('payload: $payload, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    partId,
    conversationId,
    revisionId,
    ordinal,
    kind,
    payload,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MessagePartRow &&
          other.partId == this.partId &&
          other.conversationId == this.conversationId &&
          other.revisionId == this.revisionId &&
          other.ordinal == this.ordinal &&
          other.kind == this.kind &&
          other.payload == this.payload &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class MessagePartRowsCompanion extends UpdateCompanion<MessagePartRow> {
  final Value<int> partId;
  final Value<String> conversationId;
  final Value<String> revisionId;
  final Value<int> ordinal;
  final Value<String> kind;
  final Value<String> payload;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const MessagePartRowsCompanion({
    this.partId = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.revisionId = const Value.absent(),
    this.ordinal = const Value.absent(),
    this.kind = const Value.absent(),
    this.payload = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  MessagePartRowsCompanion.insert({
    this.partId = const Value.absent(),
    required String conversationId,
    required String revisionId,
    required int ordinal,
    required String kind,
    required String payload,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : conversationId = Value(conversationId),
       revisionId = Value(revisionId),
       ordinal = Value(ordinal),
       kind = Value(kind),
       payload = Value(payload),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<MessagePartRow> custom({
    Expression<int>? partId,
    Expression<String>? conversationId,
    Expression<String>? revisionId,
    Expression<int>? ordinal,
    Expression<String>? kind,
    Expression<String>? payload,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (partId != null) 'part_id': partId,
      if (conversationId != null) 'conversation_id': conversationId,
      if (revisionId != null) 'revision_id': revisionId,
      if (ordinal != null) 'ordinal': ordinal,
      if (kind != null) 'kind': kind,
      if (payload != null) 'payload': payload,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  MessagePartRowsCompanion copyWith({
    Value<int>? partId,
    Value<String>? conversationId,
    Value<String>? revisionId,
    Value<int>? ordinal,
    Value<String>? kind,
    Value<String>? payload,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return MessagePartRowsCompanion(
      partId: partId ?? this.partId,
      conversationId: conversationId ?? this.conversationId,
      revisionId: revisionId ?? this.revisionId,
      ordinal: ordinal ?? this.ordinal,
      kind: kind ?? this.kind,
      payload: payload ?? this.payload,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (partId.present) {
      map['part_id'] = Variable<int>(partId.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (revisionId.present) {
      map['revision_id'] = Variable<String>(revisionId.value);
    }
    if (ordinal.present) {
      map['ordinal'] = Variable<int>(ordinal.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $MessagePartRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $MessagePartRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessagePartRowsCompanion(')
          ..write('partId: $partId, ')
          ..write('conversationId: $conversationId, ')
          ..write('revisionId: $revisionId, ')
          ..write('ordinal: $ordinal, ')
          ..write('kind: $kind, ')
          ..write('payload: $payload, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $ProviderArtifactRowsTable extends ProviderArtifactRows
    with TableInfo<$ProviderArtifactRowsTable, ProviderArtifactRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProviderArtifactRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revisionIdMeta = const VerificationMeta(
    'revisionId',
  );
  @override
  late final GeneratedColumn<String> revisionId = GeneratedColumn<String>(
    'revision_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    check: () => kind.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($ProviderArtifactRowsTable.$convertercreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($ProviderArtifactRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    conversationId,
    revisionId,
    kind,
    payload,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'provider_artifact_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProviderArtifactRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('revision_id')) {
      context.handle(
        _revisionIdMeta,
        revisionId.isAcceptableOrUnknown(data['revision_id']!, _revisionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {revisionId, kind};
  @override
  ProviderArtifactRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProviderArtifactRow(
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      revisionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revision_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      createdAt: $ProviderArtifactRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      updatedAt: $ProviderArtifactRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $ProviderArtifactRowsTable createAlias(String alias) {
    return $ProviderArtifactRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class ProviderArtifactRow extends DataClass
    implements Insertable<ProviderArtifactRow> {
  final String conversationId;
  final String revisionId;
  final String kind;
  final String payload;
  final DateTime createdAt;
  final DateTime updatedAt;
  const ProviderArtifactRow({
    required this.conversationId,
    required this.revisionId,
    required this.kind,
    required this.payload,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['conversation_id'] = Variable<String>(conversationId);
    map['revision_id'] = Variable<String>(revisionId);
    map['kind'] = Variable<String>(kind);
    map['payload'] = Variable<String>(payload);
    {
      map['created_at'] = Variable<int>(
        $ProviderArtifactRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    {
      map['updated_at'] = Variable<int>(
        $ProviderArtifactRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  ProviderArtifactRowsCompanion toCompanion(bool nullToAbsent) {
    return ProviderArtifactRowsCompanion(
      conversationId: Value(conversationId),
      revisionId: Value(revisionId),
      kind: Value(kind),
      payload: Value(payload),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory ProviderArtifactRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProviderArtifactRow(
      conversationId: serializer.fromJson<String>(json['conversationId']),
      revisionId: serializer.fromJson<String>(json['revisionId']),
      kind: serializer.fromJson<String>(json['kind']),
      payload: serializer.fromJson<String>(json['payload']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'conversationId': serializer.toJson<String>(conversationId),
      'revisionId': serializer.toJson<String>(revisionId),
      'kind': serializer.toJson<String>(kind),
      'payload': serializer.toJson<String>(payload),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ProviderArtifactRow copyWith({
    String? conversationId,
    String? revisionId,
    String? kind,
    String? payload,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => ProviderArtifactRow(
    conversationId: conversationId ?? this.conversationId,
    revisionId: revisionId ?? this.revisionId,
    kind: kind ?? this.kind,
    payload: payload ?? this.payload,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ProviderArtifactRow copyWithCompanion(ProviderArtifactRowsCompanion data) {
    return ProviderArtifactRow(
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      revisionId: data.revisionId.present
          ? data.revisionId.value
          : this.revisionId,
      kind: data.kind.present ? data.kind.value : this.kind,
      payload: data.payload.present ? data.payload.value : this.payload,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProviderArtifactRow(')
          ..write('conversationId: $conversationId, ')
          ..write('revisionId: $revisionId, ')
          ..write('kind: $kind, ')
          ..write('payload: $payload, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    conversationId,
    revisionId,
    kind,
    payload,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProviderArtifactRow &&
          other.conversationId == this.conversationId &&
          other.revisionId == this.revisionId &&
          other.kind == this.kind &&
          other.payload == this.payload &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ProviderArtifactRowsCompanion
    extends UpdateCompanion<ProviderArtifactRow> {
  final Value<String> conversationId;
  final Value<String> revisionId;
  final Value<String> kind;
  final Value<String> payload;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ProviderArtifactRowsCompanion({
    this.conversationId = const Value.absent(),
    this.revisionId = const Value.absent(),
    this.kind = const Value.absent(),
    this.payload = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProviderArtifactRowsCompanion.insert({
    required String conversationId,
    required String revisionId,
    required String kind,
    required String payload,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : conversationId = Value(conversationId),
       revisionId = Value(revisionId),
       kind = Value(kind),
       payload = Value(payload),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ProviderArtifactRow> custom({
    Expression<String>? conversationId,
    Expression<String>? revisionId,
    Expression<String>? kind,
    Expression<String>? payload,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (conversationId != null) 'conversation_id': conversationId,
      if (revisionId != null) 'revision_id': revisionId,
      if (kind != null) 'kind': kind,
      if (payload != null) 'payload': payload,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProviderArtifactRowsCompanion copyWith({
    Value<String>? conversationId,
    Value<String>? revisionId,
    Value<String>? kind,
    Value<String>? payload,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ProviderArtifactRowsCompanion(
      conversationId: conversationId ?? this.conversationId,
      revisionId: revisionId ?? this.revisionId,
      kind: kind ?? this.kind,
      payload: payload ?? this.payload,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (revisionId.present) {
      map['revision_id'] = Variable<String>(revisionId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $ProviderArtifactRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $ProviderArtifactRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProviderArtifactRowsCompanion(')
          ..write('conversationId: $conversationId, ')
          ..write('revisionId: $revisionId, ')
          ..write('kind: $kind, ')
          ..write('payload: $payload, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AssetRowsTable extends AssetRows
    with TableInfo<$AssetRowsTable, AssetRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AssetRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentHashMeta = const VerificationMeta(
    'contentHash',
  );
  @override
  late final GeneratedColumn<String> contentHash = GeneratedColumn<String>(
    'content_hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _byteSizeMeta = const VerificationMeta(
    'byteSize',
  );
  @override
  late final GeneratedColumn<int> byteSize = GeneratedColumn<int>(
    'byte_size',
    aliasedName,
    false,
    check: () => ComparableExpr(byteSize).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _widthMeta = const VerificationMeta('width');
  @override
  late final GeneratedColumn<int> width = GeneratedColumn<int>(
    'width',
    aliasedName,
    true,
    check: () => ComparableExpr(width).isBiggerThanValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _heightMeta = const VerificationMeta('height');
  @override
  late final GeneratedColumn<int> height = GeneratedColumn<int>(
    'height',
    aliasedName,
    true,
    check: () => ComparableExpr(height).isBiggerThanValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _thumbnailPathMeta = const VerificationMeta(
    'thumbnailPath',
  );
  @override
  late final GeneratedColumn<String> thumbnailPath = GeneratedColumn<String>(
    'thumbnail_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($AssetRowsTable.$convertercreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> lastReferencedAt =
      GeneratedColumn<int>(
        'last_referenced_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($AssetRowsTable.$converterlastReferencedAt);
  static const VerificationMeta _extrasJsonMeta = const VerificationMeta(
    'extrasJson',
  );
  @override
  late final GeneratedColumn<String> extrasJson = GeneratedColumn<String>(
    'extras_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    contentHash,
    path,
    byteSize,
    width,
    height,
    thumbnailPath,
    createdAt,
    lastReferencedAt,
    extrasJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'asset_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<AssetRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('content_hash')) {
      context.handle(
        _contentHashMeta,
        contentHash.isAcceptableOrUnknown(
          data['content_hash']!,
          _contentHashMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_contentHashMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('byte_size')) {
      context.handle(
        _byteSizeMeta,
        byteSize.isAcceptableOrUnknown(data['byte_size']!, _byteSizeMeta),
      );
    } else if (isInserting) {
      context.missing(_byteSizeMeta);
    }
    if (data.containsKey('width')) {
      context.handle(
        _widthMeta,
        width.isAcceptableOrUnknown(data['width']!, _widthMeta),
      );
    }
    if (data.containsKey('height')) {
      context.handle(
        _heightMeta,
        height.isAcceptableOrUnknown(data['height']!, _heightMeta),
      );
    }
    if (data.containsKey('thumbnail_path')) {
      context.handle(
        _thumbnailPathMeta,
        thumbnailPath.isAcceptableOrUnknown(
          data['thumbnail_path']!,
          _thumbnailPathMeta,
        ),
      );
    }
    if (data.containsKey('extras_json')) {
      context.handle(
        _extrasJsonMeta,
        extrasJson.isAcceptableOrUnknown(data['extras_json']!, _extrasJsonMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AssetRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AssetRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      contentHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_hash'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      byteSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}byte_size'],
      )!,
      width: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}width'],
      ),
      height: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}height'],
      ),
      thumbnailPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_path'],
      ),
      createdAt: $AssetRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      lastReferencedAt: $AssetRowsTable.$converterlastReferencedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}last_referenced_at'],
        )!,
      ),
      extrasJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extras_json'],
      )!,
    );
  }

  @override
  $AssetRowsTable createAlias(String alias) {
    return $AssetRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterlastReferencedAt =
      const MicrosecondDateTimeConverter();
}

class AssetRow extends DataClass implements Insertable<AssetRow> {
  final String id;
  final String contentHash;
  final String path;
  final int byteSize;
  final int? width;
  final int? height;
  final String? thumbnailPath;
  final DateTime createdAt;
  final DateTime lastReferencedAt;
  final String extrasJson;
  const AssetRow({
    required this.id,
    required this.contentHash,
    required this.path,
    required this.byteSize,
    this.width,
    this.height,
    this.thumbnailPath,
    required this.createdAt,
    required this.lastReferencedAt,
    required this.extrasJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['content_hash'] = Variable<String>(contentHash);
    map['path'] = Variable<String>(path);
    map['byte_size'] = Variable<int>(byteSize);
    if (!nullToAbsent || width != null) {
      map['width'] = Variable<int>(width);
    }
    if (!nullToAbsent || height != null) {
      map['height'] = Variable<int>(height);
    }
    if (!nullToAbsent || thumbnailPath != null) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath);
    }
    {
      map['created_at'] = Variable<int>(
        $AssetRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    {
      map['last_referenced_at'] = Variable<int>(
        $AssetRowsTable.$converterlastReferencedAt.toSql(lastReferencedAt),
      );
    }
    map['extras_json'] = Variable<String>(extrasJson);
    return map;
  }

  AssetRowsCompanion toCompanion(bool nullToAbsent) {
    return AssetRowsCompanion(
      id: Value(id),
      contentHash: Value(contentHash),
      path: Value(path),
      byteSize: Value(byteSize),
      width: width == null && nullToAbsent
          ? const Value.absent()
          : Value(width),
      height: height == null && nullToAbsent
          ? const Value.absent()
          : Value(height),
      thumbnailPath: thumbnailPath == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailPath),
      createdAt: Value(createdAt),
      lastReferencedAt: Value(lastReferencedAt),
      extrasJson: Value(extrasJson),
    );
  }

  factory AssetRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AssetRow(
      id: serializer.fromJson<String>(json['id']),
      contentHash: serializer.fromJson<String>(json['contentHash']),
      path: serializer.fromJson<String>(json['path']),
      byteSize: serializer.fromJson<int>(json['byteSize']),
      width: serializer.fromJson<int?>(json['width']),
      height: serializer.fromJson<int?>(json['height']),
      thumbnailPath: serializer.fromJson<String?>(json['thumbnailPath']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      lastReferencedAt: serializer.fromJson<DateTime>(json['lastReferencedAt']),
      extrasJson: serializer.fromJson<String>(json['extrasJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'contentHash': serializer.toJson<String>(contentHash),
      'path': serializer.toJson<String>(path),
      'byteSize': serializer.toJson<int>(byteSize),
      'width': serializer.toJson<int?>(width),
      'height': serializer.toJson<int?>(height),
      'thumbnailPath': serializer.toJson<String?>(thumbnailPath),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'lastReferencedAt': serializer.toJson<DateTime>(lastReferencedAt),
      'extrasJson': serializer.toJson<String>(extrasJson),
    };
  }

  AssetRow copyWith({
    String? id,
    String? contentHash,
    String? path,
    int? byteSize,
    Value<int?> width = const Value.absent(),
    Value<int?> height = const Value.absent(),
    Value<String?> thumbnailPath = const Value.absent(),
    DateTime? createdAt,
    DateTime? lastReferencedAt,
    String? extrasJson,
  }) => AssetRow(
    id: id ?? this.id,
    contentHash: contentHash ?? this.contentHash,
    path: path ?? this.path,
    byteSize: byteSize ?? this.byteSize,
    width: width.present ? width.value : this.width,
    height: height.present ? height.value : this.height,
    thumbnailPath: thumbnailPath.present
        ? thumbnailPath.value
        : this.thumbnailPath,
    createdAt: createdAt ?? this.createdAt,
    lastReferencedAt: lastReferencedAt ?? this.lastReferencedAt,
    extrasJson: extrasJson ?? this.extrasJson,
  );
  AssetRow copyWithCompanion(AssetRowsCompanion data) {
    return AssetRow(
      id: data.id.present ? data.id.value : this.id,
      contentHash: data.contentHash.present
          ? data.contentHash.value
          : this.contentHash,
      path: data.path.present ? data.path.value : this.path,
      byteSize: data.byteSize.present ? data.byteSize.value : this.byteSize,
      width: data.width.present ? data.width.value : this.width,
      height: data.height.present ? data.height.value : this.height,
      thumbnailPath: data.thumbnailPath.present
          ? data.thumbnailPath.value
          : this.thumbnailPath,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      lastReferencedAt: data.lastReferencedAt.present
          ? data.lastReferencedAt.value
          : this.lastReferencedAt,
      extrasJson: data.extrasJson.present
          ? data.extrasJson.value
          : this.extrasJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AssetRow(')
          ..write('id: $id, ')
          ..write('contentHash: $contentHash, ')
          ..write('path: $path, ')
          ..write('byteSize: $byteSize, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastReferencedAt: $lastReferencedAt, ')
          ..write('extrasJson: $extrasJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    contentHash,
    path,
    byteSize,
    width,
    height,
    thumbnailPath,
    createdAt,
    lastReferencedAt,
    extrasJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AssetRow &&
          other.id == this.id &&
          other.contentHash == this.contentHash &&
          other.path == this.path &&
          other.byteSize == this.byteSize &&
          other.width == this.width &&
          other.height == this.height &&
          other.thumbnailPath == this.thumbnailPath &&
          other.createdAt == this.createdAt &&
          other.lastReferencedAt == this.lastReferencedAt &&
          other.extrasJson == this.extrasJson);
}

class AssetRowsCompanion extends UpdateCompanion<AssetRow> {
  final Value<String> id;
  final Value<String> contentHash;
  final Value<String> path;
  final Value<int> byteSize;
  final Value<int?> width;
  final Value<int?> height;
  final Value<String?> thumbnailPath;
  final Value<DateTime> createdAt;
  final Value<DateTime> lastReferencedAt;
  final Value<String> extrasJson;
  final Value<int> rowid;
  const AssetRowsCompanion({
    this.id = const Value.absent(),
    this.contentHash = const Value.absent(),
    this.path = const Value.absent(),
    this.byteSize = const Value.absent(),
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.thumbnailPath = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.lastReferencedAt = const Value.absent(),
    this.extrasJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AssetRowsCompanion.insert({
    required String id,
    required String contentHash,
    required String path,
    required int byteSize,
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.thumbnailPath = const Value.absent(),
    required DateTime createdAt,
    required DateTime lastReferencedAt,
    this.extrasJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       contentHash = Value(contentHash),
       path = Value(path),
       byteSize = Value(byteSize),
       createdAt = Value(createdAt),
       lastReferencedAt = Value(lastReferencedAt);
  static Insertable<AssetRow> custom({
    Expression<String>? id,
    Expression<String>? contentHash,
    Expression<String>? path,
    Expression<int>? byteSize,
    Expression<int>? width,
    Expression<int>? height,
    Expression<String>? thumbnailPath,
    Expression<int>? createdAt,
    Expression<int>? lastReferencedAt,
    Expression<String>? extrasJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (contentHash != null) 'content_hash': contentHash,
      if (path != null) 'path': path,
      if (byteSize != null) 'byte_size': byteSize,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (thumbnailPath != null) 'thumbnail_path': thumbnailPath,
      if (createdAt != null) 'created_at': createdAt,
      if (lastReferencedAt != null) 'last_referenced_at': lastReferencedAt,
      if (extrasJson != null) 'extras_json': extrasJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AssetRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? contentHash,
    Value<String>? path,
    Value<int>? byteSize,
    Value<int?>? width,
    Value<int?>? height,
    Value<String?>? thumbnailPath,
    Value<DateTime>? createdAt,
    Value<DateTime>? lastReferencedAt,
    Value<String>? extrasJson,
    Value<int>? rowid,
  }) {
    return AssetRowsCompanion(
      id: id ?? this.id,
      contentHash: contentHash ?? this.contentHash,
      path: path ?? this.path,
      byteSize: byteSize ?? this.byteSize,
      width: width ?? this.width,
      height: height ?? this.height,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      createdAt: createdAt ?? this.createdAt,
      lastReferencedAt: lastReferencedAt ?? this.lastReferencedAt,
      extrasJson: extrasJson ?? this.extrasJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (contentHash.present) {
      map['content_hash'] = Variable<String>(contentHash.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (byteSize.present) {
      map['byte_size'] = Variable<int>(byteSize.value);
    }
    if (width.present) {
      map['width'] = Variable<int>(width.value);
    }
    if (height.present) {
      map['height'] = Variable<int>(height.value);
    }
    if (thumbnailPath.present) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $AssetRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (lastReferencedAt.present) {
      map['last_referenced_at'] = Variable<int>(
        $AssetRowsTable.$converterlastReferencedAt.toSql(
          lastReferencedAt.value,
        ),
      );
    }
    if (extrasJson.present) {
      map['extras_json'] = Variable<String>(extrasJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AssetRowsCompanion(')
          ..write('id: $id, ')
          ..write('contentHash: $contentHash, ')
          ..write('path: $path, ')
          ..write('byteSize: $byteSize, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastReferencedAt: $lastReferencedAt, ')
          ..write('extrasJson: $extrasJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MessageAssetRowsTable extends MessageAssetRows
    with TableInfo<$MessageAssetRowsTable, MessageAssetRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessageAssetRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revisionIdMeta = const VerificationMeta(
    'revisionId',
  );
  @override
  late final GeneratedColumn<String> revisionId = GeneratedColumn<String>(
    'revision_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES message_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _assetIdMeta = const VerificationMeta(
    'assetId',
  );
  @override
  late final GeneratedColumn<String> assetId = GeneratedColumn<String>(
    'asset_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES asset_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    check: () => kind.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    conversationId,
    revisionId,
    assetId,
    kind,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'message_asset_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<MessageAssetRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('revision_id')) {
      context.handle(
        _revisionIdMeta,
        revisionId.isAcceptableOrUnknown(data['revision_id']!, _revisionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionIdMeta);
    }
    if (data.containsKey('asset_id')) {
      context.handle(
        _assetIdMeta,
        assetId.isAcceptableOrUnknown(data['asset_id']!, _assetIdMeta),
      );
    } else if (isInserting) {
      context.missing(_assetIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {revisionId, assetId, kind};
  @override
  MessageAssetRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MessageAssetRow(
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      revisionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revision_id'],
      )!,
      assetId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}asset_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
    );
  }

  @override
  $MessageAssetRowsTable createAlias(String alias) {
    return $MessageAssetRowsTable(attachedDatabase, alias);
  }
}

class MessageAssetRow extends DataClass implements Insertable<MessageAssetRow> {
  final String conversationId;
  final String revisionId;
  final String assetId;
  final String kind;
  const MessageAssetRow({
    required this.conversationId,
    required this.revisionId,
    required this.assetId,
    required this.kind,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['conversation_id'] = Variable<String>(conversationId);
    map['revision_id'] = Variable<String>(revisionId);
    map['asset_id'] = Variable<String>(assetId);
    map['kind'] = Variable<String>(kind);
    return map;
  }

  MessageAssetRowsCompanion toCompanion(bool nullToAbsent) {
    return MessageAssetRowsCompanion(
      conversationId: Value(conversationId),
      revisionId: Value(revisionId),
      assetId: Value(assetId),
      kind: Value(kind),
    );
  }

  factory MessageAssetRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MessageAssetRow(
      conversationId: serializer.fromJson<String>(json['conversationId']),
      revisionId: serializer.fromJson<String>(json['revisionId']),
      assetId: serializer.fromJson<String>(json['assetId']),
      kind: serializer.fromJson<String>(json['kind']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'conversationId': serializer.toJson<String>(conversationId),
      'revisionId': serializer.toJson<String>(revisionId),
      'assetId': serializer.toJson<String>(assetId),
      'kind': serializer.toJson<String>(kind),
    };
  }

  MessageAssetRow copyWith({
    String? conversationId,
    String? revisionId,
    String? assetId,
    String? kind,
  }) => MessageAssetRow(
    conversationId: conversationId ?? this.conversationId,
    revisionId: revisionId ?? this.revisionId,
    assetId: assetId ?? this.assetId,
    kind: kind ?? this.kind,
  );
  MessageAssetRow copyWithCompanion(MessageAssetRowsCompanion data) {
    return MessageAssetRow(
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      revisionId: data.revisionId.present
          ? data.revisionId.value
          : this.revisionId,
      assetId: data.assetId.present ? data.assetId.value : this.assetId,
      kind: data.kind.present ? data.kind.value : this.kind,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MessageAssetRow(')
          ..write('conversationId: $conversationId, ')
          ..write('revisionId: $revisionId, ')
          ..write('assetId: $assetId, ')
          ..write('kind: $kind')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(conversationId, revisionId, assetId, kind);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MessageAssetRow &&
          other.conversationId == this.conversationId &&
          other.revisionId == this.revisionId &&
          other.assetId == this.assetId &&
          other.kind == this.kind);
}

class MessageAssetRowsCompanion extends UpdateCompanion<MessageAssetRow> {
  final Value<String> conversationId;
  final Value<String> revisionId;
  final Value<String> assetId;
  final Value<String> kind;
  final Value<int> rowid;
  const MessageAssetRowsCompanion({
    this.conversationId = const Value.absent(),
    this.revisionId = const Value.absent(),
    this.assetId = const Value.absent(),
    this.kind = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MessageAssetRowsCompanion.insert({
    required String conversationId,
    required String revisionId,
    required String assetId,
    required String kind,
    this.rowid = const Value.absent(),
  }) : conversationId = Value(conversationId),
       revisionId = Value(revisionId),
       assetId = Value(assetId),
       kind = Value(kind);
  static Insertable<MessageAssetRow> custom({
    Expression<String>? conversationId,
    Expression<String>? revisionId,
    Expression<String>? assetId,
    Expression<String>? kind,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (conversationId != null) 'conversation_id': conversationId,
      if (revisionId != null) 'revision_id': revisionId,
      if (assetId != null) 'asset_id': assetId,
      if (kind != null) 'kind': kind,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MessageAssetRowsCompanion copyWith({
    Value<String>? conversationId,
    Value<String>? revisionId,
    Value<String>? assetId,
    Value<String>? kind,
    Value<int>? rowid,
  }) {
    return MessageAssetRowsCompanion(
      conversationId: conversationId ?? this.conversationId,
      revisionId: revisionId ?? this.revisionId,
      assetId: assetId ?? this.assetId,
      kind: kind ?? this.kind,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (revisionId.present) {
      map['revision_id'] = Variable<String>(revisionId.value);
    }
    if (assetId.present) {
      map['asset_id'] = Variable<String>(assetId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessageAssetRowsCompanion(')
          ..write('conversationId: $conversationId, ')
          ..write('revisionId: $revisionId, ')
          ..write('assetId: $assetId, ')
          ..write('kind: $kind, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AssetGcRowsTable extends AssetGcRows
    with TableInfo<$AssetGcRowsTable, AssetGcRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AssetGcRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _assetIdMeta = const VerificationMeta(
    'assetId',
  );
  @override
  late final GeneratedColumn<String> assetId = GeneratedColumn<String>(
    'asset_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES asset_rows (id) ON DELETE CASCADE',
    ),
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> notBefore =
      GeneratedColumn<int>(
        'not_before',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($AssetGcRowsTable.$converternotBefore);
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    check: () => ComparableExpr(attempts).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _generationMeta = const VerificationMeta(
    'generation',
  );
  @override
  late final GeneratedColumn<int> generation = GeneratedColumn<int>(
    'generation',
    aliasedName,
    false,
    check: () => ComparableExpr(generation).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    assetId,
    notBefore,
    attempts,
    generation,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'asset_gc_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<AssetGcRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('asset_id')) {
      context.handle(
        _assetIdMeta,
        assetId.isAcceptableOrUnknown(data['asset_id']!, _assetIdMeta),
      );
    } else if (isInserting) {
      context.missing(_assetIdMeta);
    }
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('generation')) {
      context.handle(
        _generationMeta,
        generation.isAcceptableOrUnknown(data['generation']!, _generationMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {assetId};
  @override
  AssetGcRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AssetGcRow(
      assetId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}asset_id'],
      )!,
      notBefore: $AssetGcRowsTable.$converternotBefore.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}not_before'],
        )!,
      ),
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      generation: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}generation'],
      )!,
    );
  }

  @override
  $AssetGcRowsTable createAlias(String alias) {
    return $AssetGcRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converternotBefore =
      const MicrosecondDateTimeConverter();
}

class AssetGcRow extends DataClass implements Insertable<AssetGcRow> {
  final String assetId;
  final DateTime notBefore;
  final int attempts;
  final int generation;
  const AssetGcRow({
    required this.assetId,
    required this.notBefore,
    required this.attempts,
    required this.generation,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['asset_id'] = Variable<String>(assetId);
    {
      map['not_before'] = Variable<int>(
        $AssetGcRowsTable.$converternotBefore.toSql(notBefore),
      );
    }
    map['attempts'] = Variable<int>(attempts);
    map['generation'] = Variable<int>(generation);
    return map;
  }

  AssetGcRowsCompanion toCompanion(bool nullToAbsent) {
    return AssetGcRowsCompanion(
      assetId: Value(assetId),
      notBefore: Value(notBefore),
      attempts: Value(attempts),
      generation: Value(generation),
    );
  }

  factory AssetGcRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AssetGcRow(
      assetId: serializer.fromJson<String>(json['assetId']),
      notBefore: serializer.fromJson<DateTime>(json['notBefore']),
      attempts: serializer.fromJson<int>(json['attempts']),
      generation: serializer.fromJson<int>(json['generation']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'assetId': serializer.toJson<String>(assetId),
      'notBefore': serializer.toJson<DateTime>(notBefore),
      'attempts': serializer.toJson<int>(attempts),
      'generation': serializer.toJson<int>(generation),
    };
  }

  AssetGcRow copyWith({
    String? assetId,
    DateTime? notBefore,
    int? attempts,
    int? generation,
  }) => AssetGcRow(
    assetId: assetId ?? this.assetId,
    notBefore: notBefore ?? this.notBefore,
    attempts: attempts ?? this.attempts,
    generation: generation ?? this.generation,
  );
  AssetGcRow copyWithCompanion(AssetGcRowsCompanion data) {
    return AssetGcRow(
      assetId: data.assetId.present ? data.assetId.value : this.assetId,
      notBefore: data.notBefore.present ? data.notBefore.value : this.notBefore,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      generation: data.generation.present
          ? data.generation.value
          : this.generation,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AssetGcRow(')
          ..write('assetId: $assetId, ')
          ..write('notBefore: $notBefore, ')
          ..write('attempts: $attempts, ')
          ..write('generation: $generation')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(assetId, notBefore, attempts, generation);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AssetGcRow &&
          other.assetId == this.assetId &&
          other.notBefore == this.notBefore &&
          other.attempts == this.attempts &&
          other.generation == this.generation);
}

class AssetGcRowsCompanion extends UpdateCompanion<AssetGcRow> {
  final Value<String> assetId;
  final Value<DateTime> notBefore;
  final Value<int> attempts;
  final Value<int> generation;
  final Value<int> rowid;
  const AssetGcRowsCompanion({
    this.assetId = const Value.absent(),
    this.notBefore = const Value.absent(),
    this.attempts = const Value.absent(),
    this.generation = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AssetGcRowsCompanion.insert({
    required String assetId,
    required DateTime notBefore,
    this.attempts = const Value.absent(),
    this.generation = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : assetId = Value(assetId),
       notBefore = Value(notBefore);
  static Insertable<AssetGcRow> custom({
    Expression<String>? assetId,
    Expression<int>? notBefore,
    Expression<int>? attempts,
    Expression<int>? generation,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (assetId != null) 'asset_id': assetId,
      if (notBefore != null) 'not_before': notBefore,
      if (attempts != null) 'attempts': attempts,
      if (generation != null) 'generation': generation,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AssetGcRowsCompanion copyWith({
    Value<String>? assetId,
    Value<DateTime>? notBefore,
    Value<int>? attempts,
    Value<int>? generation,
    Value<int>? rowid,
  }) {
    return AssetGcRowsCompanion(
      assetId: assetId ?? this.assetId,
      notBefore: notBefore ?? this.notBefore,
      attempts: attempts ?? this.attempts,
      generation: generation ?? this.generation,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (assetId.present) {
      map['asset_id'] = Variable<String>(assetId.value);
    }
    if (notBefore.present) {
      map['not_before'] = Variable<int>(
        $AssetGcRowsTable.$converternotBefore.toSql(notBefore.value),
      );
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (generation.present) {
      map['generation'] = Variable<int>(generation.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AssetGcRowsCompanion(')
          ..write('assetId: $assetId, ')
          ..write('notBefore: $notBefore, ')
          ..write('attempts: $attempts, ')
          ..write('generation: $generation, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GcAuditRowsTable extends GcAuditRows
    with TableInfo<$GcAuditRowsTable, GcAuditRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GcAuditRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  @override
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> completedAt =
      GeneratedColumn<int>(
        'completed_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($GcAuditRowsTable.$convertercompletedAt);
  @override
  List<GeneratedColumn> get $columns => [id, kind, entityId, completedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'gc_audit_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<GcAuditRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GcAuditRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GcAuditRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      completedAt: $GcAuditRowsTable.$convertercompletedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}completed_at'],
        )!,
      ),
    );
  }

  @override
  $GcAuditRowsTable createAlias(String alias) {
    return $GcAuditRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercompletedAt =
      const MicrosecondDateTimeConverter();
}

class GcAuditRow extends DataClass implements Insertable<GcAuditRow> {
  final int id;
  final String kind;
  final String entityId;
  final DateTime completedAt;
  const GcAuditRow({
    required this.id,
    required this.kind,
    required this.entityId,
    required this.completedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['kind'] = Variable<String>(kind);
    map['entity_id'] = Variable<String>(entityId);
    {
      map['completed_at'] = Variable<int>(
        $GcAuditRowsTable.$convertercompletedAt.toSql(completedAt),
      );
    }
    return map;
  }

  GcAuditRowsCompanion toCompanion(bool nullToAbsent) {
    return GcAuditRowsCompanion(
      id: Value(id),
      kind: Value(kind),
      entityId: Value(entityId),
      completedAt: Value(completedAt),
    );
  }

  factory GcAuditRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GcAuditRow(
      id: serializer.fromJson<int>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      entityId: serializer.fromJson<String>(json['entityId']),
      completedAt: serializer.fromJson<DateTime>(json['completedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'kind': serializer.toJson<String>(kind),
      'entityId': serializer.toJson<String>(entityId),
      'completedAt': serializer.toJson<DateTime>(completedAt),
    };
  }

  GcAuditRow copyWith({
    int? id,
    String? kind,
    String? entityId,
    DateTime? completedAt,
  }) => GcAuditRow(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    entityId: entityId ?? this.entityId,
    completedAt: completedAt ?? this.completedAt,
  );
  GcAuditRow copyWithCompanion(GcAuditRowsCompanion data) {
    return GcAuditRow(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GcAuditRow(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('entityId: $entityId, ')
          ..write('completedAt: $completedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, kind, entityId, completedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GcAuditRow &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.entityId == this.entityId &&
          other.completedAt == this.completedAt);
}

class GcAuditRowsCompanion extends UpdateCompanion<GcAuditRow> {
  final Value<int> id;
  final Value<String> kind;
  final Value<String> entityId;
  final Value<DateTime> completedAt;
  const GcAuditRowsCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.entityId = const Value.absent(),
    this.completedAt = const Value.absent(),
  });
  GcAuditRowsCompanion.insert({
    this.id = const Value.absent(),
    required String kind,
    required String entityId,
    required DateTime completedAt,
  }) : kind = Value(kind),
       entityId = Value(entityId),
       completedAt = Value(completedAt);
  static Insertable<GcAuditRow> custom({
    Expression<int>? id,
    Expression<String>? kind,
    Expression<String>? entityId,
    Expression<int>? completedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (entityId != null) 'entity_id': entityId,
      if (completedAt != null) 'completed_at': completedAt,
    });
  }

  GcAuditRowsCompanion copyWith({
    Value<int>? id,
    Value<String>? kind,
    Value<String>? entityId,
    Value<DateTime>? completedAt,
  }) {
    return GcAuditRowsCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      entityId: entityId ?? this.entityId,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<int>(
        $GcAuditRowsTable.$convertercompletedAt.toSql(completedAt.value),
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GcAuditRowsCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('entityId: $entityId, ')
          ..write('completedAt: $completedAt')
          ..write(')'))
        .toString();
  }
}

class $AssetReferenceDirtyRowsTable extends AssetReferenceDirtyRows
    with TableInfo<$AssetReferenceDirtyRowsTable, AssetReferenceDirtyRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AssetReferenceDirtyRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _revisionIdMeta = const VerificationMeta(
    'revisionId',
  );
  @override
  late final GeneratedColumn<String> revisionId = GeneratedColumn<String>(
    'revision_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES message_rows (id) ON DELETE CASCADE',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [revisionId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'asset_reference_dirty_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<AssetReferenceDirtyRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('revision_id')) {
      context.handle(
        _revisionIdMeta,
        revisionId.isAcceptableOrUnknown(data['revision_id']!, _revisionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {revisionId};
  @override
  AssetReferenceDirtyRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AssetReferenceDirtyRow(
      revisionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revision_id'],
      )!,
    );
  }

  @override
  $AssetReferenceDirtyRowsTable createAlias(String alias) {
    return $AssetReferenceDirtyRowsTable(attachedDatabase, alias);
  }
}

class AssetReferenceDirtyRow extends DataClass
    implements Insertable<AssetReferenceDirtyRow> {
  final String revisionId;
  const AssetReferenceDirtyRow({required this.revisionId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['revision_id'] = Variable<String>(revisionId);
    return map;
  }

  AssetReferenceDirtyRowsCompanion toCompanion(bool nullToAbsent) {
    return AssetReferenceDirtyRowsCompanion(revisionId: Value(revisionId));
  }

  factory AssetReferenceDirtyRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AssetReferenceDirtyRow(
      revisionId: serializer.fromJson<String>(json['revisionId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'revisionId': serializer.toJson<String>(revisionId),
    };
  }

  AssetReferenceDirtyRow copyWith({String? revisionId}) =>
      AssetReferenceDirtyRow(revisionId: revisionId ?? this.revisionId);
  AssetReferenceDirtyRow copyWithCompanion(
    AssetReferenceDirtyRowsCompanion data,
  ) {
    return AssetReferenceDirtyRow(
      revisionId: data.revisionId.present
          ? data.revisionId.value
          : this.revisionId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AssetReferenceDirtyRow(')
          ..write('revisionId: $revisionId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => revisionId.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AssetReferenceDirtyRow && other.revisionId == this.revisionId);
}

class AssetReferenceDirtyRowsCompanion
    extends UpdateCompanion<AssetReferenceDirtyRow> {
  final Value<String> revisionId;
  final Value<int> rowid;
  const AssetReferenceDirtyRowsCompanion({
    this.revisionId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AssetReferenceDirtyRowsCompanion.insert({
    required String revisionId,
    this.rowid = const Value.absent(),
  }) : revisionId = Value(revisionId);
  static Insertable<AssetReferenceDirtyRow> custom({
    Expression<String>? revisionId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (revisionId != null) 'revision_id': revisionId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AssetReferenceDirtyRowsCompanion copyWith({
    Value<String>? revisionId,
    Value<int>? rowid,
  }) {
    return AssetReferenceDirtyRowsCompanion(
      revisionId: revisionId ?? this.revisionId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (revisionId.present) {
      map['revision_id'] = Variable<String>(revisionId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AssetReferenceDirtyRowsCompanion(')
          ..write('revisionId: $revisionId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GenerationRunRowsTable extends GenerationRunRows
    with TableInfo<$GenerationRunRowsTable, GenerationRunRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GenerationRunRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES conversation_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _targetRevisionIdMeta = const VerificationMeta(
    'targetRevisionId',
  );
  @override
  late final GeneratedColumn<String> targetRevisionId = GeneratedColumn<String>(
    'target_revision_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    check: () => state.isIn(const [
      'preparing',
      'requesting',
      'streaming',
      'waiting_tool',
      'completed',
      'failed',
      'cancelled',
      'interrupted',
    ]),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateRevisionMeta = const VerificationMeta(
    'stateRevision',
  );
  @override
  late final GeneratedColumn<int> stateRevision = GeneratedColumn<int>(
    'state_revision',
    aliasedName,
    false,
    check: () => ComparableExpr(stateRevision).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _checkpointSeqMeta = const VerificationMeta(
    'checkpointSeq',
  );
  @override
  late final GeneratedColumn<int> checkpointSeq = GeneratedColumn<int>(
    'checkpoint_seq',
    aliasedName,
    false,
    check: () => ComparableExpr(checkpointSeq).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _errorCodeMeta = const VerificationMeta(
    'errorCode',
  );
  @override
  late final GeneratedColumn<String> errorCode = GeneratedColumn<String>(
    'error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($GenerationRunRowsTable.$convertercreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($GenerationRunRowsTable.$converterupdatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, int> terminalAt =
      GeneratedColumn<int>(
        'terminal_at',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      ).withConverter<DateTime?>($GenerationRunRowsTable.$converterterminalAtn);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    conversationId,
    targetRevisionId,
    state,
    stateRevision,
    checkpointSeq,
    errorCode,
    createdAt,
    updatedAt,
    terminalAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'generation_run_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<GenerationRunRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('target_revision_id')) {
      context.handle(
        _targetRevisionIdMeta,
        targetRevisionId.isAcceptableOrUnknown(
          data['target_revision_id']!,
          _targetRevisionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_targetRevisionIdMeta);
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    } else if (isInserting) {
      context.missing(_stateMeta);
    }
    if (data.containsKey('state_revision')) {
      context.handle(
        _stateRevisionMeta,
        stateRevision.isAcceptableOrUnknown(
          data['state_revision']!,
          _stateRevisionMeta,
        ),
      );
    }
    if (data.containsKey('checkpoint_seq')) {
      context.handle(
        _checkpointSeqMeta,
        checkpointSeq.isAcceptableOrUnknown(
          data['checkpoint_seq']!,
          _checkpointSeqMeta,
        ),
      );
    }
    if (data.containsKey('error_code')) {
      context.handle(
        _errorCodeMeta,
        errorCode.isAcceptableOrUnknown(data['error_code']!, _errorCodeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GenerationRunRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GenerationRunRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      targetRevisionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_revision_id'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      stateRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}state_revision'],
      )!,
      checkpointSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}checkpoint_seq'],
      )!,
      errorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_code'],
      ),
      createdAt: $GenerationRunRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      updatedAt: $GenerationRunRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
      terminalAt: $GenerationRunRowsTable.$converterterminalAtn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}terminal_at'],
        ),
      ),
    );
  }

  @override
  $GenerationRunRowsTable createAlias(String alias) {
    return $GenerationRunRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterterminalAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime?, int?> $converterterminalAtn =
      NullAwareTypeConverter.wrap($converterterminalAt);
}

class GenerationRunRow extends DataClass
    implements Insertable<GenerationRunRow> {
  final String id;
  final String conversationId;
  final String targetRevisionId;
  final String state;
  final int stateRevision;
  final int checkpointSeq;
  final String? errorCode;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? terminalAt;
  const GenerationRunRow({
    required this.id,
    required this.conversationId,
    required this.targetRevisionId,
    required this.state,
    required this.stateRevision,
    required this.checkpointSeq,
    this.errorCode,
    required this.createdAt,
    required this.updatedAt,
    this.terminalAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['conversation_id'] = Variable<String>(conversationId);
    map['target_revision_id'] = Variable<String>(targetRevisionId);
    map['state'] = Variable<String>(state);
    map['state_revision'] = Variable<int>(stateRevision);
    map['checkpoint_seq'] = Variable<int>(checkpointSeq);
    if (!nullToAbsent || errorCode != null) {
      map['error_code'] = Variable<String>(errorCode);
    }
    {
      map['created_at'] = Variable<int>(
        $GenerationRunRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    {
      map['updated_at'] = Variable<int>(
        $GenerationRunRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    if (!nullToAbsent || terminalAt != null) {
      map['terminal_at'] = Variable<int>(
        $GenerationRunRowsTable.$converterterminalAtn.toSql(terminalAt),
      );
    }
    return map;
  }

  GenerationRunRowsCompanion toCompanion(bool nullToAbsent) {
    return GenerationRunRowsCompanion(
      id: Value(id),
      conversationId: Value(conversationId),
      targetRevisionId: Value(targetRevisionId),
      state: Value(state),
      stateRevision: Value(stateRevision),
      checkpointSeq: Value(checkpointSeq),
      errorCode: errorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(errorCode),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      terminalAt: terminalAt == null && nullToAbsent
          ? const Value.absent()
          : Value(terminalAt),
    );
  }

  factory GenerationRunRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GenerationRunRow(
      id: serializer.fromJson<String>(json['id']),
      conversationId: serializer.fromJson<String>(json['conversationId']),
      targetRevisionId: serializer.fromJson<String>(json['targetRevisionId']),
      state: serializer.fromJson<String>(json['state']),
      stateRevision: serializer.fromJson<int>(json['stateRevision']),
      checkpointSeq: serializer.fromJson<int>(json['checkpointSeq']),
      errorCode: serializer.fromJson<String?>(json['errorCode']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      terminalAt: serializer.fromJson<DateTime?>(json['terminalAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'conversationId': serializer.toJson<String>(conversationId),
      'targetRevisionId': serializer.toJson<String>(targetRevisionId),
      'state': serializer.toJson<String>(state),
      'stateRevision': serializer.toJson<int>(stateRevision),
      'checkpointSeq': serializer.toJson<int>(checkpointSeq),
      'errorCode': serializer.toJson<String?>(errorCode),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'terminalAt': serializer.toJson<DateTime?>(terminalAt),
    };
  }

  GenerationRunRow copyWith({
    String? id,
    String? conversationId,
    String? targetRevisionId,
    String? state,
    int? stateRevision,
    int? checkpointSeq,
    Value<String?> errorCode = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> terminalAt = const Value.absent(),
  }) => GenerationRunRow(
    id: id ?? this.id,
    conversationId: conversationId ?? this.conversationId,
    targetRevisionId: targetRevisionId ?? this.targetRevisionId,
    state: state ?? this.state,
    stateRevision: stateRevision ?? this.stateRevision,
    checkpointSeq: checkpointSeq ?? this.checkpointSeq,
    errorCode: errorCode.present ? errorCode.value : this.errorCode,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    terminalAt: terminalAt.present ? terminalAt.value : this.terminalAt,
  );
  GenerationRunRow copyWithCompanion(GenerationRunRowsCompanion data) {
    return GenerationRunRow(
      id: data.id.present ? data.id.value : this.id,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      targetRevisionId: data.targetRevisionId.present
          ? data.targetRevisionId.value
          : this.targetRevisionId,
      state: data.state.present ? data.state.value : this.state,
      stateRevision: data.stateRevision.present
          ? data.stateRevision.value
          : this.stateRevision,
      checkpointSeq: data.checkpointSeq.present
          ? data.checkpointSeq.value
          : this.checkpointSeq,
      errorCode: data.errorCode.present ? data.errorCode.value : this.errorCode,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      terminalAt: data.terminalAt.present
          ? data.terminalAt.value
          : this.terminalAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GenerationRunRow(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('targetRevisionId: $targetRevisionId, ')
          ..write('state: $state, ')
          ..write('stateRevision: $stateRevision, ')
          ..write('checkpointSeq: $checkpointSeq, ')
          ..write('errorCode: $errorCode, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('terminalAt: $terminalAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    conversationId,
    targetRevisionId,
    state,
    stateRevision,
    checkpointSeq,
    errorCode,
    createdAt,
    updatedAt,
    terminalAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GenerationRunRow &&
          other.id == this.id &&
          other.conversationId == this.conversationId &&
          other.targetRevisionId == this.targetRevisionId &&
          other.state == this.state &&
          other.stateRevision == this.stateRevision &&
          other.checkpointSeq == this.checkpointSeq &&
          other.errorCode == this.errorCode &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.terminalAt == this.terminalAt);
}

class GenerationRunRowsCompanion extends UpdateCompanion<GenerationRunRow> {
  final Value<String> id;
  final Value<String> conversationId;
  final Value<String> targetRevisionId;
  final Value<String> state;
  final Value<int> stateRevision;
  final Value<int> checkpointSeq;
  final Value<String?> errorCode;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> terminalAt;
  final Value<int> rowid;
  const GenerationRunRowsCompanion({
    this.id = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.targetRevisionId = const Value.absent(),
    this.state = const Value.absent(),
    this.stateRevision = const Value.absent(),
    this.checkpointSeq = const Value.absent(),
    this.errorCode = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.terminalAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GenerationRunRowsCompanion.insert({
    required String id,
    required String conversationId,
    required String targetRevisionId,
    required String state,
    this.stateRevision = const Value.absent(),
    this.checkpointSeq = const Value.absent(),
    this.errorCode = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.terminalAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       conversationId = Value(conversationId),
       targetRevisionId = Value(targetRevisionId),
       state = Value(state),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<GenerationRunRow> custom({
    Expression<String>? id,
    Expression<String>? conversationId,
    Expression<String>? targetRevisionId,
    Expression<String>? state,
    Expression<int>? stateRevision,
    Expression<int>? checkpointSeq,
    Expression<String>? errorCode,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? terminalAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (conversationId != null) 'conversation_id': conversationId,
      if (targetRevisionId != null) 'target_revision_id': targetRevisionId,
      if (state != null) 'state': state,
      if (stateRevision != null) 'state_revision': stateRevision,
      if (checkpointSeq != null) 'checkpoint_seq': checkpointSeq,
      if (errorCode != null) 'error_code': errorCode,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (terminalAt != null) 'terminal_at': terminalAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GenerationRunRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? conversationId,
    Value<String>? targetRevisionId,
    Value<String>? state,
    Value<int>? stateRevision,
    Value<int>? checkpointSeq,
    Value<String?>? errorCode,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? terminalAt,
    Value<int>? rowid,
  }) {
    return GenerationRunRowsCompanion(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      targetRevisionId: targetRevisionId ?? this.targetRevisionId,
      state: state ?? this.state,
      stateRevision: stateRevision ?? this.stateRevision,
      checkpointSeq: checkpointSeq ?? this.checkpointSeq,
      errorCode: errorCode ?? this.errorCode,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      terminalAt: terminalAt ?? this.terminalAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (targetRevisionId.present) {
      map['target_revision_id'] = Variable<String>(targetRevisionId.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (stateRevision.present) {
      map['state_revision'] = Variable<int>(stateRevision.value);
    }
    if (checkpointSeq.present) {
      map['checkpoint_seq'] = Variable<int>(checkpointSeq.value);
    }
    if (errorCode.present) {
      map['error_code'] = Variable<String>(errorCode.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $GenerationRunRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $GenerationRunRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (terminalAt.present) {
      map['terminal_at'] = Variable<int>(
        $GenerationRunRowsTable.$converterterminalAtn.toSql(terminalAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GenerationRunRowsCompanion(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('targetRevisionId: $targetRevisionId, ')
          ..write('state: $state, ')
          ..write('stateRevision: $stateRevision, ')
          ..write('checkpointSeq: $checkpointSeq, ')
          ..write('errorCode: $errorCode, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('terminalAt: $terminalAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AssistantRowsTable extends AssistantRows
    with TableInfo<$AssistantRowsTable, AssistantRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AssistantRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($AssistantRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'assistant_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<AssistantRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AssistantRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AssistantRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $AssistantRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $AssistantRowsTable createAlias(String alias) {
    return $AssistantRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class AssistantRow extends DataClass implements Insertable<AssistantRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const AssistantRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $AssistantRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  AssistantRowsCompanion toCompanion(bool nullToAbsent) {
    return AssistantRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory AssistantRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AssistantRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  AssistantRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => AssistantRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AssistantRow copyWithCompanion(AssistantRowsCompanion data) {
    return AssistantRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AssistantRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AssistantRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class AssistantRowsCompanion extends UpdateCompanion<AssistantRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const AssistantRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AssistantRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<AssistantRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AssistantRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return AssistantRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $AssistantRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AssistantRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ProviderRowsTable extends ProviderRows
    with TableInfo<$ProviderRowsTable, ProviderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProviderRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _providerKeyMeta = const VerificationMeta(
    'providerKey',
  );
  @override
  late final GeneratedColumn<String> providerKey = GeneratedColumn<String>(
    'provider_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($ProviderRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    providerKey,
    sortOrder,
    payload,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'provider_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProviderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('provider_key')) {
      context.handle(
        _providerKeyMeta,
        providerKey.isAcceptableOrUnknown(
          data['provider_key']!,
          _providerKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_providerKeyMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {providerKey};
  @override
  ProviderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProviderRow(
      providerKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_key'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $ProviderRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $ProviderRowsTable createAlias(String alias) {
    return $ProviderRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class ProviderRow extends DataClass implements Insertable<ProviderRow> {
  final String providerKey;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const ProviderRow({
    required this.providerKey,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['provider_key'] = Variable<String>(providerKey);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $ProviderRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  ProviderRowsCompanion toCompanion(bool nullToAbsent) {
    return ProviderRowsCompanion(
      providerKey: Value(providerKey),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory ProviderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProviderRow(
      providerKey: serializer.fromJson<String>(json['providerKey']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'providerKey': serializer.toJson<String>(providerKey),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ProviderRow copyWith({
    String? providerKey,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => ProviderRow(
    providerKey: providerKey ?? this.providerKey,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ProviderRow copyWithCompanion(ProviderRowsCompanion data) {
    return ProviderRow(
      providerKey: data.providerKey.present
          ? data.providerKey.value
          : this.providerKey,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProviderRow(')
          ..write('providerKey: $providerKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(providerKey, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProviderRow &&
          other.providerKey == this.providerKey &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class ProviderRowsCompanion extends UpdateCompanion<ProviderRow> {
  final Value<String> providerKey;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ProviderRowsCompanion({
    this.providerKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProviderRowsCompanion.insert({
    required String providerKey,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : providerKey = Value(providerKey),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<ProviderRow> custom({
    Expression<String>? providerKey,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (providerKey != null) 'provider_key': providerKey,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProviderRowsCompanion copyWith({
    Value<String>? providerKey,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ProviderRowsCompanion(
      providerKey: providerKey ?? this.providerKey,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (providerKey.present) {
      map['provider_key'] = Variable<String>(providerKey.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $ProviderRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProviderRowsCompanion(')
          ..write('providerKey: $providerKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ProviderGroupRowsTable extends ProviderGroupRows
    with TableInfo<$ProviderGroupRowsTable, ProviderGroupRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProviderGroupRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($ProviderGroupRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'provider_group_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProviderGroupRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ProviderGroupRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProviderGroupRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $ProviderGroupRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $ProviderGroupRowsTable createAlias(String alias) {
    return $ProviderGroupRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class ProviderGroupRow extends DataClass
    implements Insertable<ProviderGroupRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const ProviderGroupRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $ProviderGroupRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  ProviderGroupRowsCompanion toCompanion(bool nullToAbsent) {
    return ProviderGroupRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory ProviderGroupRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProviderGroupRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ProviderGroupRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => ProviderGroupRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ProviderGroupRow copyWithCompanion(ProviderGroupRowsCompanion data) {
    return ProviderGroupRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProviderGroupRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProviderGroupRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class ProviderGroupRowsCompanion extends UpdateCompanion<ProviderGroupRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ProviderGroupRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProviderGroupRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<ProviderGroupRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProviderGroupRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ProviderGroupRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $ProviderGroupRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProviderGroupRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $McpServerRowsTable extends McpServerRows
    with TableInfo<$McpServerRowsTable, McpServerRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $McpServerRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($McpServerRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'mcp_server_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<McpServerRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  McpServerRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return McpServerRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $McpServerRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $McpServerRowsTable createAlias(String alias) {
    return $McpServerRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class McpServerRow extends DataClass implements Insertable<McpServerRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const McpServerRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $McpServerRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  McpServerRowsCompanion toCompanion(bool nullToAbsent) {
    return McpServerRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory McpServerRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return McpServerRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  McpServerRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => McpServerRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  McpServerRow copyWithCompanion(McpServerRowsCompanion data) {
    return McpServerRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('McpServerRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is McpServerRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class McpServerRowsCompanion extends UpdateCompanion<McpServerRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const McpServerRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  McpServerRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<McpServerRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  McpServerRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return McpServerRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $McpServerRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('McpServerRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WorldBookRowsTable extends WorldBookRows
    with TableInfo<$WorldBookRowsTable, WorldBookRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WorldBookRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($WorldBookRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'world_book_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<WorldBookRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  WorldBookRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WorldBookRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $WorldBookRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $WorldBookRowsTable createAlias(String alias) {
    return $WorldBookRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class WorldBookRow extends DataClass implements Insertable<WorldBookRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const WorldBookRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $WorldBookRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  WorldBookRowsCompanion toCompanion(bool nullToAbsent) {
    return WorldBookRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory WorldBookRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WorldBookRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  WorldBookRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => WorldBookRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  WorldBookRow copyWithCompanion(WorldBookRowsCompanion data) {
    return WorldBookRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WorldBookRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WorldBookRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class WorldBookRowsCompanion extends UpdateCompanion<WorldBookRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const WorldBookRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WorldBookRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<WorldBookRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WorldBookRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return WorldBookRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $WorldBookRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WorldBookRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AssistantMemoryRowsTable extends AssistantMemoryRows
    with TableInfo<$AssistantMemoryRowsTable, AssistantMemoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AssistantMemoryRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _assistantIdMeta = const VerificationMeta(
    'assistantId',
  );
  @override
  late final GeneratedColumn<String> assistantId = GeneratedColumn<String>(
    'assistant_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($AssistantMemoryRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sortOrder,
    assistantId,
    payload,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'assistant_memory_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<AssistantMemoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('assistant_id')) {
      context.handle(
        _assistantIdMeta,
        assistantId.isAcceptableOrUnknown(
          data['assistant_id']!,
          _assistantIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_assistantIdMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AssistantMemoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AssistantMemoryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      assistantId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}assistant_id'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $AssistantMemoryRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $AssistantMemoryRowsTable createAlias(String alias) {
    return $AssistantMemoryRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class AssistantMemoryRow extends DataClass
    implements Insertable<AssistantMemoryRow> {
  final String id;
  final int sortOrder;
  final String assistantId;
  final String payload;
  final DateTime updatedAt;
  const AssistantMemoryRow({
    required this.id,
    required this.sortOrder,
    required this.assistantId,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['assistant_id'] = Variable<String>(assistantId);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $AssistantMemoryRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  AssistantMemoryRowsCompanion toCompanion(bool nullToAbsent) {
    return AssistantMemoryRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      assistantId: Value(assistantId),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory AssistantMemoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AssistantMemoryRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      assistantId: serializer.fromJson<String>(json['assistantId']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'assistantId': serializer.toJson<String>(assistantId),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  AssistantMemoryRow copyWith({
    String? id,
    int? sortOrder,
    String? assistantId,
    String? payload,
    DateTime? updatedAt,
  }) => AssistantMemoryRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    assistantId: assistantId ?? this.assistantId,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AssistantMemoryRow copyWithCompanion(AssistantMemoryRowsCompanion data) {
    return AssistantMemoryRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      assistantId: data.assistantId.present
          ? data.assistantId.value
          : this.assistantId,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AssistantMemoryRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('assistantId: $assistantId, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, sortOrder, assistantId, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AssistantMemoryRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.assistantId == this.assistantId &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class AssistantMemoryRowsCompanion extends UpdateCompanion<AssistantMemoryRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> assistantId;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const AssistantMemoryRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.assistantId = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AssistantMemoryRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String assistantId,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       assistantId = Value(assistantId),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<AssistantMemoryRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? assistantId,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (assistantId != null) 'assistant_id': assistantId,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AssistantMemoryRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? assistantId,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return AssistantMemoryRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      assistantId: assistantId ?? this.assistantId,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (assistantId.present) {
      map['assistant_id'] = Variable<String>(assistantId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $AssistantMemoryRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AssistantMemoryRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('assistantId: $assistantId, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $QuickPhraseRowsTable extends QuickPhraseRows
    with TableInfo<$QuickPhraseRowsTable, QuickPhraseRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QuickPhraseRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($QuickPhraseRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'quick_phrase_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<QuickPhraseRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  QuickPhraseRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QuickPhraseRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $QuickPhraseRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $QuickPhraseRowsTable createAlias(String alias) {
    return $QuickPhraseRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class QuickPhraseRow extends DataClass implements Insertable<QuickPhraseRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const QuickPhraseRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $QuickPhraseRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  QuickPhraseRowsCompanion toCompanion(bool nullToAbsent) {
    return QuickPhraseRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory QuickPhraseRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QuickPhraseRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  QuickPhraseRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => QuickPhraseRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  QuickPhraseRow copyWithCompanion(QuickPhraseRowsCompanion data) {
    return QuickPhraseRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QuickPhraseRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QuickPhraseRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class QuickPhraseRowsCompanion extends UpdateCompanion<QuickPhraseRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const QuickPhraseRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  QuickPhraseRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<QuickPhraseRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  QuickPhraseRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return QuickPhraseRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $QuickPhraseRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QuickPhraseRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SearchServiceRowsTable extends SearchServiceRows
    with TableInfo<$SearchServiceRowsTable, SearchServiceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SearchServiceRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($SearchServiceRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'search_service_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<SearchServiceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SearchServiceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SearchServiceRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $SearchServiceRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $SearchServiceRowsTable createAlias(String alias) {
    return $SearchServiceRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class SearchServiceRow extends DataClass
    implements Insertable<SearchServiceRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const SearchServiceRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $SearchServiceRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  SearchServiceRowsCompanion toCompanion(bool nullToAbsent) {
    return SearchServiceRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory SearchServiceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SearchServiceRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  SearchServiceRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => SearchServiceRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  SearchServiceRow copyWithCompanion(SearchServiceRowsCompanion data) {
    return SearchServiceRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SearchServiceRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SearchServiceRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class SearchServiceRowsCompanion extends UpdateCompanion<SearchServiceRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const SearchServiceRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SearchServiceRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<SearchServiceRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SearchServiceRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return SearchServiceRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $SearchServiceRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SearchServiceRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TtsServiceRowsTable extends TtsServiceRows
    with TableInfo<$TtsServiceRowsTable, TtsServiceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TtsServiceRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($TtsServiceRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tts_service_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<TtsServiceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TtsServiceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TtsServiceRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $TtsServiceRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $TtsServiceRowsTable createAlias(String alias) {
    return $TtsServiceRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class TtsServiceRow extends DataClass implements Insertable<TtsServiceRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const TtsServiceRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $TtsServiceRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  TtsServiceRowsCompanion toCompanion(bool nullToAbsent) {
    return TtsServiceRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory TtsServiceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TtsServiceRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  TtsServiceRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => TtsServiceRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  TtsServiceRow copyWithCompanion(TtsServiceRowsCompanion data) {
    return TtsServiceRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TtsServiceRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TtsServiceRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class TtsServiceRowsCompanion extends UpdateCompanion<TtsServiceRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const TtsServiceRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TtsServiceRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<TtsServiceRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TtsServiceRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return TtsServiceRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $TtsServiceRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TtsServiceRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $InstructionInjectionRowsTable extends InstructionInjectionRows
    with TableInfo<$InstructionInjectionRowsTable, InstructionInjectionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $InstructionInjectionRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>(
        $InstructionInjectionRowsTable.$converterupdatedAt,
      );
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'instruction_injection_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<InstructionInjectionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  InstructionInjectionRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return InstructionInjectionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $InstructionInjectionRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $InstructionInjectionRowsTable createAlias(String alias) {
    return $InstructionInjectionRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class InstructionInjectionRow extends DataClass
    implements Insertable<InstructionInjectionRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const InstructionInjectionRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $InstructionInjectionRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  InstructionInjectionRowsCompanion toCompanion(bool nullToAbsent) {
    return InstructionInjectionRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory InstructionInjectionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return InstructionInjectionRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  InstructionInjectionRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => InstructionInjectionRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  InstructionInjectionRow copyWithCompanion(
    InstructionInjectionRowsCompanion data,
  ) {
    return InstructionInjectionRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('InstructionInjectionRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InstructionInjectionRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class InstructionInjectionRowsCompanion
    extends UpdateCompanion<InstructionInjectionRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const InstructionInjectionRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  InstructionInjectionRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<InstructionInjectionRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  InstructionInjectionRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return InstructionInjectionRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $InstructionInjectionRowsTable.$converterupdatedAt.toSql(
          updatedAt.value,
        ),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('InstructionInjectionRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AssistantTagRowsTable extends AssistantTagRows
    with TableInfo<$AssistantTagRowsTable, AssistantTagRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AssistantTagRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($AssistantTagRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'assistant_tag_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<AssistantTagRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AssistantTagRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AssistantTagRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $AssistantTagRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $AssistantTagRowsTable createAlias(String alias) {
    return $AssistantTagRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class AssistantTagRow extends DataClass implements Insertable<AssistantTagRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const AssistantTagRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $AssistantTagRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  AssistantTagRowsCompanion toCompanion(bool nullToAbsent) {
    return AssistantTagRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory AssistantTagRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AssistantTagRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  AssistantTagRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => AssistantTagRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AssistantTagRow copyWithCompanion(AssistantTagRowsCompanion data) {
    return AssistantTagRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AssistantTagRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AssistantTagRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class AssistantTagRowsCompanion extends UpdateCompanion<AssistantTagRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const AssistantTagRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AssistantTagRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<AssistantTagRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AssistantTagRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return AssistantTagRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $AssistantTagRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AssistantTagRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PreferenceRowsTable extends PreferenceRows
    with TableInfo<$PreferenceRowsTable, PreferenceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PreferenceRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($PreferenceRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [key, value, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'preference_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<PreferenceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  PreferenceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PreferenceRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
      updatedAt: $PreferenceRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $PreferenceRowsTable createAlias(String alias) {
    return $PreferenceRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class PreferenceRow extends DataClass implements Insertable<PreferenceRow> {
  final String key;
  final String value;
  final DateTime updatedAt;
  const PreferenceRow({
    required this.key,
    required this.value,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    {
      map['updated_at'] = Variable<int>(
        $PreferenceRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  PreferenceRowsCompanion toCompanion(bool nullToAbsent) {
    return PreferenceRowsCompanion(
      key: Value(key),
      value: Value(value),
      updatedAt: Value(updatedAt),
    );
  }

  factory PreferenceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PreferenceRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  PreferenceRow copyWith({String? key, String? value, DateTime? updatedAt}) =>
      PreferenceRow(
        key: key ?? this.key,
        value: value ?? this.value,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  PreferenceRow copyWithCompanion(PreferenceRowsCompanion data) {
    return PreferenceRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PreferenceRow(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PreferenceRow &&
          other.key == this.key &&
          other.value == this.value &&
          other.updatedAt == this.updatedAt);
}

class PreferenceRowsCompanion extends UpdateCompanion<PreferenceRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const PreferenceRowsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PreferenceRowsCompanion.insert({
    required String key,
    required String value,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value),
       updatedAt = Value(updatedAt);
  static Insertable<PreferenceRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PreferenceRowsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return PreferenceRowsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $PreferenceRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PreferenceRowsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MemoryEntryRowsTable extends MemoryEntryRows
    with TableInfo<$MemoryEntryRowsTable, MemoryEntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MemoryEntryRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    check: () => scope.isIn(const ['global', 'assistant']),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _assistantIdMeta = const VerificationMeta(
    'assistantId',
  );
  @override
  late final GeneratedColumn<String> assistantId = GeneratedColumn<String>(
    'assistant_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    check: () =>
        type.isIn(const ['identity', 'workflow', 'voice', 'instruction']),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    check: () => status.isIn(const ['active', 'archived']),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentNormalizedMeta = const VerificationMeta(
    'contentNormalized',
  );
  @override
  late final GeneratedColumn<String> contentNormalized =
      GeneratedColumn<String>(
        'content_normalized',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> entryCreatedAt =
      GeneratedColumn<int>(
        'entry_created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($MemoryEntryRowsTable.$converterentryCreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> entryUpdatedAt =
      GeneratedColumn<int>(
        'entry_updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($MemoryEntryRowsTable.$converterentryUpdatedAt);
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($MemoryEntryRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sortOrder,
    scope,
    assistantId,
    type,
    status,
    content,
    contentNormalized,
    entryCreatedAt,
    entryUpdatedAt,
    payload,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'memory_entry_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<MemoryEntryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeMeta);
    }
    if (data.containsKey('assistant_id')) {
      context.handle(
        _assistantIdMeta,
        assistantId.isAcceptableOrUnknown(
          data['assistant_id']!,
          _assistantIdMeta,
        ),
      );
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('content_normalized')) {
      context.handle(
        _contentNormalizedMeta,
        contentNormalized.isAcceptableOrUnknown(
          data['content_normalized']!,
          _contentNormalizedMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_contentNormalizedMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MemoryEntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MemoryEntryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      assistantId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}assistant_id'],
      ),
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      contentNormalized: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_normalized'],
      )!,
      entryCreatedAt: $MemoryEntryRowsTable.$converterentryCreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}entry_created_at'],
        )!,
      ),
      entryUpdatedAt: $MemoryEntryRowsTable.$converterentryUpdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}entry_updated_at'],
        )!,
      ),
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $MemoryEntryRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $MemoryEntryRowsTable createAlias(String alias) {
    return $MemoryEntryRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterentryCreatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterentryUpdatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class MemoryEntryRow extends DataClass implements Insertable<MemoryEntryRow> {
  final String id;
  final int sortOrder;
  final String scope;
  final String? assistantId;
  final String type;
  final String status;
  final String content;
  final String contentNormalized;
  final DateTime entryCreatedAt;
  final DateTime entryUpdatedAt;
  final String payload;
  final DateTime updatedAt;
  const MemoryEntryRow({
    required this.id,
    required this.sortOrder,
    required this.scope,
    this.assistantId,
    required this.type,
    required this.status,
    required this.content,
    required this.contentNormalized,
    required this.entryCreatedAt,
    required this.entryUpdatedAt,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['scope'] = Variable<String>(scope);
    if (!nullToAbsent || assistantId != null) {
      map['assistant_id'] = Variable<String>(assistantId);
    }
    map['type'] = Variable<String>(type);
    map['status'] = Variable<String>(status);
    map['content'] = Variable<String>(content);
    map['content_normalized'] = Variable<String>(contentNormalized);
    {
      map['entry_created_at'] = Variable<int>(
        $MemoryEntryRowsTable.$converterentryCreatedAt.toSql(entryCreatedAt),
      );
    }
    {
      map['entry_updated_at'] = Variable<int>(
        $MemoryEntryRowsTable.$converterentryUpdatedAt.toSql(entryUpdatedAt),
      );
    }
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $MemoryEntryRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  MemoryEntryRowsCompanion toCompanion(bool nullToAbsent) {
    return MemoryEntryRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      scope: Value(scope),
      assistantId: assistantId == null && nullToAbsent
          ? const Value.absent()
          : Value(assistantId),
      type: Value(type),
      status: Value(status),
      content: Value(content),
      contentNormalized: Value(contentNormalized),
      entryCreatedAt: Value(entryCreatedAt),
      entryUpdatedAt: Value(entryUpdatedAt),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory MemoryEntryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MemoryEntryRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      scope: serializer.fromJson<String>(json['scope']),
      assistantId: serializer.fromJson<String?>(json['assistantId']),
      type: serializer.fromJson<String>(json['type']),
      status: serializer.fromJson<String>(json['status']),
      content: serializer.fromJson<String>(json['content']),
      contentNormalized: serializer.fromJson<String>(json['contentNormalized']),
      entryCreatedAt: serializer.fromJson<DateTime>(json['entryCreatedAt']),
      entryUpdatedAt: serializer.fromJson<DateTime>(json['entryUpdatedAt']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'scope': serializer.toJson<String>(scope),
      'assistantId': serializer.toJson<String?>(assistantId),
      'type': serializer.toJson<String>(type),
      'status': serializer.toJson<String>(status),
      'content': serializer.toJson<String>(content),
      'contentNormalized': serializer.toJson<String>(contentNormalized),
      'entryCreatedAt': serializer.toJson<DateTime>(entryCreatedAt),
      'entryUpdatedAt': serializer.toJson<DateTime>(entryUpdatedAt),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  MemoryEntryRow copyWith({
    String? id,
    int? sortOrder,
    String? scope,
    Value<String?> assistantId = const Value.absent(),
    String? type,
    String? status,
    String? content,
    String? contentNormalized,
    DateTime? entryCreatedAt,
    DateTime? entryUpdatedAt,
    String? payload,
    DateTime? updatedAt,
  }) => MemoryEntryRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    scope: scope ?? this.scope,
    assistantId: assistantId.present ? assistantId.value : this.assistantId,
    type: type ?? this.type,
    status: status ?? this.status,
    content: content ?? this.content,
    contentNormalized: contentNormalized ?? this.contentNormalized,
    entryCreatedAt: entryCreatedAt ?? this.entryCreatedAt,
    entryUpdatedAt: entryUpdatedAt ?? this.entryUpdatedAt,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  MemoryEntryRow copyWithCompanion(MemoryEntryRowsCompanion data) {
    return MemoryEntryRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      scope: data.scope.present ? data.scope.value : this.scope,
      assistantId: data.assistantId.present
          ? data.assistantId.value
          : this.assistantId,
      type: data.type.present ? data.type.value : this.type,
      status: data.status.present ? data.status.value : this.status,
      content: data.content.present ? data.content.value : this.content,
      contentNormalized: data.contentNormalized.present
          ? data.contentNormalized.value
          : this.contentNormalized,
      entryCreatedAt: data.entryCreatedAt.present
          ? data.entryCreatedAt.value
          : this.entryCreatedAt,
      entryUpdatedAt: data.entryUpdatedAt.present
          ? data.entryUpdatedAt.value
          : this.entryUpdatedAt,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MemoryEntryRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('scope: $scope, ')
          ..write('assistantId: $assistantId, ')
          ..write('type: $type, ')
          ..write('status: $status, ')
          ..write('content: $content, ')
          ..write('contentNormalized: $contentNormalized, ')
          ..write('entryCreatedAt: $entryCreatedAt, ')
          ..write('entryUpdatedAt: $entryUpdatedAt, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    sortOrder,
    scope,
    assistantId,
    type,
    status,
    content,
    contentNormalized,
    entryCreatedAt,
    entryUpdatedAt,
    payload,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MemoryEntryRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.scope == this.scope &&
          other.assistantId == this.assistantId &&
          other.type == this.type &&
          other.status == this.status &&
          other.content == this.content &&
          other.contentNormalized == this.contentNormalized &&
          other.entryCreatedAt == this.entryCreatedAt &&
          other.entryUpdatedAt == this.entryUpdatedAt &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class MemoryEntryRowsCompanion extends UpdateCompanion<MemoryEntryRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> scope;
  final Value<String?> assistantId;
  final Value<String> type;
  final Value<String> status;
  final Value<String> content;
  final Value<String> contentNormalized;
  final Value<DateTime> entryCreatedAt;
  final Value<DateTime> entryUpdatedAt;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const MemoryEntryRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.scope = const Value.absent(),
    this.assistantId = const Value.absent(),
    this.type = const Value.absent(),
    this.status = const Value.absent(),
    this.content = const Value.absent(),
    this.contentNormalized = const Value.absent(),
    this.entryCreatedAt = const Value.absent(),
    this.entryUpdatedAt = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MemoryEntryRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String scope,
    this.assistantId = const Value.absent(),
    required String type,
    required String status,
    required String content,
    required String contentNormalized,
    required DateTime entryCreatedAt,
    required DateTime entryUpdatedAt,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       scope = Value(scope),
       type = Value(type),
       status = Value(status),
       content = Value(content),
       contentNormalized = Value(contentNormalized),
       entryCreatedAt = Value(entryCreatedAt),
       entryUpdatedAt = Value(entryUpdatedAt),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<MemoryEntryRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? scope,
    Expression<String>? assistantId,
    Expression<String>? type,
    Expression<String>? status,
    Expression<String>? content,
    Expression<String>? contentNormalized,
    Expression<int>? entryCreatedAt,
    Expression<int>? entryUpdatedAt,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (scope != null) 'scope': scope,
      if (assistantId != null) 'assistant_id': assistantId,
      if (type != null) 'type': type,
      if (status != null) 'status': status,
      if (content != null) 'content': content,
      if (contentNormalized != null) 'content_normalized': contentNormalized,
      if (entryCreatedAt != null) 'entry_created_at': entryCreatedAt,
      if (entryUpdatedAt != null) 'entry_updated_at': entryUpdatedAt,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MemoryEntryRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? scope,
    Value<String?>? assistantId,
    Value<String>? type,
    Value<String>? status,
    Value<String>? content,
    Value<String>? contentNormalized,
    Value<DateTime>? entryCreatedAt,
    Value<DateTime>? entryUpdatedAt,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return MemoryEntryRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      scope: scope ?? this.scope,
      assistantId: assistantId ?? this.assistantId,
      type: type ?? this.type,
      status: status ?? this.status,
      content: content ?? this.content,
      contentNormalized: contentNormalized ?? this.contentNormalized,
      entryCreatedAt: entryCreatedAt ?? this.entryCreatedAt,
      entryUpdatedAt: entryUpdatedAt ?? this.entryUpdatedAt,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (assistantId.present) {
      map['assistant_id'] = Variable<String>(assistantId.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (contentNormalized.present) {
      map['content_normalized'] = Variable<String>(contentNormalized.value);
    }
    if (entryCreatedAt.present) {
      map['entry_created_at'] = Variable<int>(
        $MemoryEntryRowsTable.$converterentryCreatedAt.toSql(
          entryCreatedAt.value,
        ),
      );
    }
    if (entryUpdatedAt.present) {
      map['entry_updated_at'] = Variable<int>(
        $MemoryEntryRowsTable.$converterentryUpdatedAt.toSql(
          entryUpdatedAt.value,
        ),
      );
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $MemoryEntryRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MemoryEntryRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('scope: $scope, ')
          ..write('assistantId: $assistantId, ')
          ..write('type: $type, ')
          ..write('status: $status, ')
          ..write('content: $content, ')
          ..write('contentNormalized: $contentNormalized, ')
          ..write('entryCreatedAt: $entryCreatedAt, ')
          ..write('entryUpdatedAt: $entryUpdatedAt, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UserProfileFieldRowsTable extends UserProfileFieldRows
    with TableInfo<$UserProfileFieldRowsTable, UserProfileFieldRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UserProfileFieldRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($UserProfileFieldRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [id, sortOrder, payload, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'user_profile_field_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<UserProfileFieldRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  UserProfileFieldRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UserProfileFieldRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $UserProfileFieldRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $UserProfileFieldRowsTable createAlias(String alias) {
    return $UserProfileFieldRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class UserProfileFieldRow extends DataClass
    implements Insertable<UserProfileFieldRow> {
  final String id;
  final int sortOrder;
  final String payload;
  final DateTime updatedAt;
  const UserProfileFieldRow({
    required this.id,
    required this.sortOrder,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $UserProfileFieldRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  UserProfileFieldRowsCompanion toCompanion(bool nullToAbsent) {
    return UserProfileFieldRowsCompanion(
      id: Value(id),
      sortOrder: Value(sortOrder),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory UserProfileFieldRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UserProfileFieldRow(
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  UserProfileFieldRow copyWith({
    String? id,
    int? sortOrder,
    String? payload,
    DateTime? updatedAt,
  }) => UserProfileFieldRow(
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  UserProfileFieldRow copyWithCompanion(UserProfileFieldRowsCompanion data) {
    return UserProfileFieldRow(
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UserProfileFieldRow(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sortOrder, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UserProfileFieldRow &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class UserProfileFieldRowsCompanion
    extends UpdateCompanion<UserProfileFieldRow> {
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const UserProfileFieldRowsCompanion({
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UserProfileFieldRowsCompanion.insert({
    required String id,
    required int sortOrder,
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<UserProfileFieldRow> custom({
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UserProfileFieldRowsCompanion copyWith({
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return UserProfileFieldRowsCompanion(
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $UserProfileFieldRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UserProfileFieldRowsCompanion(')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MessagePromptRowsTable extends MessagePromptRows
    with TableInfo<$MessagePromptRowsTable, MessagePromptRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessagePromptRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _revisionIdMeta = const VerificationMeta(
    'revisionId',
  );
  @override
  late final GeneratedColumn<String> revisionId = GeneratedColumn<String>(
    'revision_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _carriesMemorySnapshotMeta =
      const VerificationMeta('carriesMemorySnapshot');
  @override
  late final GeneratedColumn<bool> carriesMemorySnapshot =
      GeneratedColumn<bool>(
        'carries_memory_snapshot',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("carries_memory_snapshot" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($MessagePromptRowsTable.$convertercreatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    revisionId,
    conversationId,
    payload,
    carriesMemorySnapshot,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'message_prompt_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<MessagePromptRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('revision_id')) {
      context.handle(
        _revisionIdMeta,
        revisionId.isAcceptableOrUnknown(data['revision_id']!, _revisionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionIdMeta);
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('carries_memory_snapshot')) {
      context.handle(
        _carriesMemorySnapshotMeta,
        carriesMemorySnapshot.isAcceptableOrUnknown(
          data['carries_memory_snapshot']!,
          _carriesMemorySnapshotMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {revisionId};
  @override
  MessagePromptRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MessagePromptRow(
      revisionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revision_id'],
      )!,
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      carriesMemorySnapshot: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}carries_memory_snapshot'],
      )!,
      createdAt: $MessagePromptRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
    );
  }

  @override
  $MessagePromptRowsTable createAlias(String alias) {
    return $MessagePromptRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
}

class MessagePromptRow extends DataClass
    implements Insertable<MessagePromptRow> {
  final String revisionId;
  final String conversationId;
  final String payload;
  final bool carriesMemorySnapshot;
  final DateTime createdAt;
  const MessagePromptRow({
    required this.revisionId,
    required this.conversationId,
    required this.payload,
    required this.carriesMemorySnapshot,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['revision_id'] = Variable<String>(revisionId);
    map['conversation_id'] = Variable<String>(conversationId);
    map['payload'] = Variable<String>(payload);
    map['carries_memory_snapshot'] = Variable<bool>(carriesMemorySnapshot);
    {
      map['created_at'] = Variable<int>(
        $MessagePromptRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    return map;
  }

  MessagePromptRowsCompanion toCompanion(bool nullToAbsent) {
    return MessagePromptRowsCompanion(
      revisionId: Value(revisionId),
      conversationId: Value(conversationId),
      payload: Value(payload),
      carriesMemorySnapshot: Value(carriesMemorySnapshot),
      createdAt: Value(createdAt),
    );
  }

  factory MessagePromptRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MessagePromptRow(
      revisionId: serializer.fromJson<String>(json['revisionId']),
      conversationId: serializer.fromJson<String>(json['conversationId']),
      payload: serializer.fromJson<String>(json['payload']),
      carriesMemorySnapshot: serializer.fromJson<bool>(
        json['carriesMemorySnapshot'],
      ),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'revisionId': serializer.toJson<String>(revisionId),
      'conversationId': serializer.toJson<String>(conversationId),
      'payload': serializer.toJson<String>(payload),
      'carriesMemorySnapshot': serializer.toJson<bool>(carriesMemorySnapshot),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  MessagePromptRow copyWith({
    String? revisionId,
    String? conversationId,
    String? payload,
    bool? carriesMemorySnapshot,
    DateTime? createdAt,
  }) => MessagePromptRow(
    revisionId: revisionId ?? this.revisionId,
    conversationId: conversationId ?? this.conversationId,
    payload: payload ?? this.payload,
    carriesMemorySnapshot: carriesMemorySnapshot ?? this.carriesMemorySnapshot,
    createdAt: createdAt ?? this.createdAt,
  );
  MessagePromptRow copyWithCompanion(MessagePromptRowsCompanion data) {
    return MessagePromptRow(
      revisionId: data.revisionId.present
          ? data.revisionId.value
          : this.revisionId,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      payload: data.payload.present ? data.payload.value : this.payload,
      carriesMemorySnapshot: data.carriesMemorySnapshot.present
          ? data.carriesMemorySnapshot.value
          : this.carriesMemorySnapshot,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MessagePromptRow(')
          ..write('revisionId: $revisionId, ')
          ..write('conversationId: $conversationId, ')
          ..write('payload: $payload, ')
          ..write('carriesMemorySnapshot: $carriesMemorySnapshot, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    revisionId,
    conversationId,
    payload,
    carriesMemorySnapshot,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MessagePromptRow &&
          other.revisionId == this.revisionId &&
          other.conversationId == this.conversationId &&
          other.payload == this.payload &&
          other.carriesMemorySnapshot == this.carriesMemorySnapshot &&
          other.createdAt == this.createdAt);
}

class MessagePromptRowsCompanion extends UpdateCompanion<MessagePromptRow> {
  final Value<String> revisionId;
  final Value<String> conversationId;
  final Value<String> payload;
  final Value<bool> carriesMemorySnapshot;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const MessagePromptRowsCompanion({
    this.revisionId = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.payload = const Value.absent(),
    this.carriesMemorySnapshot = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MessagePromptRowsCompanion.insert({
    required String revisionId,
    required String conversationId,
    required String payload,
    this.carriesMemorySnapshot = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : revisionId = Value(revisionId),
       conversationId = Value(conversationId),
       payload = Value(payload),
       createdAt = Value(createdAt);
  static Insertable<MessagePromptRow> custom({
    Expression<String>? revisionId,
    Expression<String>? conversationId,
    Expression<String>? payload,
    Expression<bool>? carriesMemorySnapshot,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (revisionId != null) 'revision_id': revisionId,
      if (conversationId != null) 'conversation_id': conversationId,
      if (payload != null) 'payload': payload,
      if (carriesMemorySnapshot != null)
        'carries_memory_snapshot': carriesMemorySnapshot,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MessagePromptRowsCompanion copyWith({
    Value<String>? revisionId,
    Value<String>? conversationId,
    Value<String>? payload,
    Value<bool>? carriesMemorySnapshot,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return MessagePromptRowsCompanion(
      revisionId: revisionId ?? this.revisionId,
      conversationId: conversationId ?? this.conversationId,
      payload: payload ?? this.payload,
      carriesMemorySnapshot:
          carriesMemorySnapshot ?? this.carriesMemorySnapshot,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (revisionId.present) {
      map['revision_id'] = Variable<String>(revisionId.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (carriesMemorySnapshot.present) {
      map['carries_memory_snapshot'] = Variable<bool>(
        carriesMemorySnapshot.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $MessagePromptRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessagePromptRowsCompanion(')
          ..write('revisionId: $revisionId, ')
          ..write('conversationId: $conversationId, ')
          ..write('payload: $payload, ')
          ..write('carriesMemorySnapshot: $carriesMemorySnapshot, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TombstoneRowsTable extends TombstoneRows
    with TableInfo<$TombstoneRowsTable, TombstoneRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TombstoneRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    check: () => scope.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  @override
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    check: () => entityId.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> deletedAt =
      GeneratedColumn<int>(
        'deleted_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($TombstoneRowsTable.$converterdeletedAt);
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [scope, entityId, deletedAt, payload];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tombstone_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<TombstoneRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {scope, entityId};
  @override
  TombstoneRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TombstoneRow(
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      deletedAt: $TombstoneRowsTable.$converterdeletedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}deleted_at'],
        )!,
      ),
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
    );
  }

  @override
  $TombstoneRowsTable createAlias(String alias) {
    return $TombstoneRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterdeletedAt =
      const MicrosecondDateTimeConverter();
}

class TombstoneRow extends DataClass implements Insertable<TombstoneRow> {
  final String scope;
  final String entityId;
  final DateTime deletedAt;
  final String payload;
  const TombstoneRow({
    required this.scope,
    required this.entityId,
    required this.deletedAt,
    required this.payload,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['scope'] = Variable<String>(scope);
    map['entity_id'] = Variable<String>(entityId);
    {
      map['deleted_at'] = Variable<int>(
        $TombstoneRowsTable.$converterdeletedAt.toSql(deletedAt),
      );
    }
    map['payload'] = Variable<String>(payload);
    return map;
  }

  TombstoneRowsCompanion toCompanion(bool nullToAbsent) {
    return TombstoneRowsCompanion(
      scope: Value(scope),
      entityId: Value(entityId),
      deletedAt: Value(deletedAt),
      payload: Value(payload),
    );
  }

  factory TombstoneRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TombstoneRow(
      scope: serializer.fromJson<String>(json['scope']),
      entityId: serializer.fromJson<String>(json['entityId']),
      deletedAt: serializer.fromJson<DateTime>(json['deletedAt']),
      payload: serializer.fromJson<String>(json['payload']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'scope': serializer.toJson<String>(scope),
      'entityId': serializer.toJson<String>(entityId),
      'deletedAt': serializer.toJson<DateTime>(deletedAt),
      'payload': serializer.toJson<String>(payload),
    };
  }

  TombstoneRow copyWith({
    String? scope,
    String? entityId,
    DateTime? deletedAt,
    String? payload,
  }) => TombstoneRow(
    scope: scope ?? this.scope,
    entityId: entityId ?? this.entityId,
    deletedAt: deletedAt ?? this.deletedAt,
    payload: payload ?? this.payload,
  );
  TombstoneRow copyWithCompanion(TombstoneRowsCompanion data) {
    return TombstoneRow(
      scope: data.scope.present ? data.scope.value : this.scope,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      payload: data.payload.present ? data.payload.value : this.payload,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TombstoneRow(')
          ..write('scope: $scope, ')
          ..write('entityId: $entityId, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('payload: $payload')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(scope, entityId, deletedAt, payload);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TombstoneRow &&
          other.scope == this.scope &&
          other.entityId == this.entityId &&
          other.deletedAt == this.deletedAt &&
          other.payload == this.payload);
}

class TombstoneRowsCompanion extends UpdateCompanion<TombstoneRow> {
  final Value<String> scope;
  final Value<String> entityId;
  final Value<DateTime> deletedAt;
  final Value<String> payload;
  final Value<int> rowid;
  const TombstoneRowsCompanion({
    this.scope = const Value.absent(),
    this.entityId = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.payload = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TombstoneRowsCompanion.insert({
    required String scope,
    required String entityId,
    required DateTime deletedAt,
    this.payload = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : scope = Value(scope),
       entityId = Value(entityId),
       deletedAt = Value(deletedAt);
  static Insertable<TombstoneRow> custom({
    Expression<String>? scope,
    Expression<String>? entityId,
    Expression<int>? deletedAt,
    Expression<String>? payload,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (scope != null) 'scope': scope,
      if (entityId != null) 'entity_id': entityId,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (payload != null) 'payload': payload,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TombstoneRowsCompanion copyWith({
    Value<String>? scope,
    Value<String>? entityId,
    Value<DateTime>? deletedAt,
    Value<String>? payload,
    Value<int>? rowid,
  }) {
    return TombstoneRowsCompanion(
      scope: scope ?? this.scope,
      entityId: entityId ?? this.entityId,
      deletedAt: deletedAt ?? this.deletedAt,
      payload: payload ?? this.payload,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(
        $TombstoneRowsTable.$converterdeletedAt.toSql(deletedAt.value),
      );
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TombstoneRowsCompanion(')
          ..write('scope: $scope, ')
          ..write('entityId: $entityId, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('payload: $payload, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ExtensionEntityRowsTable extends ExtensionEntityRows
    with TableInfo<$ExtensionEntityRowsTable, ExtensionEntityRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExtensionEntityRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    check: () => kind.isNotValue(''),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    check: () => ComparableExpr(sortOrder).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($ExtensionEntityRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    kind,
    id,
    sortOrder,
    ownerId,
    payload,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'extension_entity_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExtensionEntityRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {kind, id};
  @override
  ExtensionEntityRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExtensionEntityRow(
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      ),
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      updatedAt: $ExtensionEntityRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $ExtensionEntityRowsTable createAlias(String alias) {
    return $ExtensionEntityRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class ExtensionEntityRow extends DataClass
    implements Insertable<ExtensionEntityRow> {
  final String kind;
  final String id;
  final int sortOrder;
  final String? ownerId;
  final String payload;
  final DateTime updatedAt;
  const ExtensionEntityRow({
    required this.kind,
    required this.id,
    required this.sortOrder,
    this.ownerId,
    required this.payload,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['kind'] = Variable<String>(kind);
    map['id'] = Variable<String>(id);
    map['sort_order'] = Variable<int>(sortOrder);
    if (!nullToAbsent || ownerId != null) {
      map['owner_id'] = Variable<String>(ownerId);
    }
    map['payload'] = Variable<String>(payload);
    {
      map['updated_at'] = Variable<int>(
        $ExtensionEntityRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  ExtensionEntityRowsCompanion toCompanion(bool nullToAbsent) {
    return ExtensionEntityRowsCompanion(
      kind: Value(kind),
      id: Value(id),
      sortOrder: Value(sortOrder),
      ownerId: ownerId == null && nullToAbsent
          ? const Value.absent()
          : Value(ownerId),
      payload: Value(payload),
      updatedAt: Value(updatedAt),
    );
  }

  factory ExtensionEntityRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExtensionEntityRow(
      kind: serializer.fromJson<String>(json['kind']),
      id: serializer.fromJson<String>(json['id']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      ownerId: serializer.fromJson<String?>(json['ownerId']),
      payload: serializer.fromJson<String>(json['payload']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'kind': serializer.toJson<String>(kind),
      'id': serializer.toJson<String>(id),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'ownerId': serializer.toJson<String?>(ownerId),
      'payload': serializer.toJson<String>(payload),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ExtensionEntityRow copyWith({
    String? kind,
    String? id,
    int? sortOrder,
    Value<String?> ownerId = const Value.absent(),
    String? payload,
    DateTime? updatedAt,
  }) => ExtensionEntityRow(
    kind: kind ?? this.kind,
    id: id ?? this.id,
    sortOrder: sortOrder ?? this.sortOrder,
    ownerId: ownerId.present ? ownerId.value : this.ownerId,
    payload: payload ?? this.payload,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ExtensionEntityRow copyWithCompanion(ExtensionEntityRowsCompanion data) {
    return ExtensionEntityRow(
      kind: data.kind.present ? data.kind.value : this.kind,
      id: data.id.present ? data.id.value : this.id,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      payload: data.payload.present ? data.payload.value : this.payload,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExtensionEntityRow(')
          ..write('kind: $kind, ')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('ownerId: $ownerId, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(kind, id, sortOrder, ownerId, payload, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExtensionEntityRow &&
          other.kind == this.kind &&
          other.id == this.id &&
          other.sortOrder == this.sortOrder &&
          other.ownerId == this.ownerId &&
          other.payload == this.payload &&
          other.updatedAt == this.updatedAt);
}

class ExtensionEntityRowsCompanion extends UpdateCompanion<ExtensionEntityRow> {
  final Value<String> kind;
  final Value<String> id;
  final Value<int> sortOrder;
  final Value<String?> ownerId;
  final Value<String> payload;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ExtensionEntityRowsCompanion({
    this.kind = const Value.absent(),
    this.id = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.payload = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExtensionEntityRowsCompanion.insert({
    required String kind,
    required String id,
    required int sortOrder,
    this.ownerId = const Value.absent(),
    required String payload,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : kind = Value(kind),
       id = Value(id),
       sortOrder = Value(sortOrder),
       payload = Value(payload),
       updatedAt = Value(updatedAt);
  static Insertable<ExtensionEntityRow> custom({
    Expression<String>? kind,
    Expression<String>? id,
    Expression<int>? sortOrder,
    Expression<String>? ownerId,
    Expression<String>? payload,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (kind != null) 'kind': kind,
      if (id != null) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (ownerId != null) 'owner_id': ownerId,
      if (payload != null) 'payload': payload,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExtensionEntityRowsCompanion copyWith({
    Value<String>? kind,
    Value<String>? id,
    Value<int>? sortOrder,
    Value<String?>? ownerId,
    Value<String>? payload,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ExtensionEntityRowsCompanion(
      kind: kind ?? this.kind,
      id: id ?? this.id,
      sortOrder: sortOrder ?? this.sortOrder,
      ownerId: ownerId ?? this.ownerId,
      payload: payload ?? this.payload,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $ExtensionEntityRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExtensionEntityRowsCompanion(')
          ..write('kind: $kind, ')
          ..write('id: $id, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('ownerId: $ownerId, ')
          ..write('payload: $payload, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GenerationTopicRowsTable extends GenerationTopicRows
    with TableInfo<$GenerationTopicRowsTable, GenerationTopicRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GenerationTopicRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<GenerationTitleSource, String>
  titleSource =
      GeneratedColumn<String>(
        'title_source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<GenerationTitleSource>(
        $GenerationTopicRowsTable.$convertertitleSource,
      );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($GenerationTopicRowsTable.$convertercreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> updatedAt =
      GeneratedColumn<int>(
        'updated_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($GenerationTopicRowsTable.$converterupdatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    titleSource,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'generation_topic_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<GenerationTopicRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GenerationTopicRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GenerationTopicRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      titleSource: $GenerationTopicRowsTable.$convertertitleSource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}title_source'],
        )!,
      ),
      createdAt: $GenerationTopicRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      updatedAt: $GenerationTopicRowsTable.$converterupdatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}updated_at'],
        )!,
      ),
    );
  }

  @override
  $GenerationTopicRowsTable createAlias(String alias) {
    return $GenerationTopicRowsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<GenerationTitleSource, String, String>
  $convertertitleSource = const EnumNameConverter<GenerationTitleSource>(
    GenerationTitleSource.values,
  );
  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterupdatedAt =
      const MicrosecondDateTimeConverter();
}

class GenerationTopicRow extends DataClass
    implements Insertable<GenerationTopicRow> {
  final String id;
  final String title;
  final GenerationTitleSource titleSource;
  final DateTime createdAt;
  final DateTime updatedAt;
  const GenerationTopicRow({
    required this.id,
    required this.title,
    required this.titleSource,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    {
      map['title_source'] = Variable<String>(
        $GenerationTopicRowsTable.$convertertitleSource.toSql(titleSource),
      );
    }
    {
      map['created_at'] = Variable<int>(
        $GenerationTopicRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    {
      map['updated_at'] = Variable<int>(
        $GenerationTopicRowsTable.$converterupdatedAt.toSql(updatedAt),
      );
    }
    return map;
  }

  GenerationTopicRowsCompanion toCompanion(bool nullToAbsent) {
    return GenerationTopicRowsCompanion(
      id: Value(id),
      title: Value(title),
      titleSource: Value(titleSource),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory GenerationTopicRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GenerationTopicRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      titleSource: $GenerationTopicRowsTable.$convertertitleSource.fromJson(
        serializer.fromJson<String>(json['titleSource']),
      ),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'titleSource': serializer.toJson<String>(
        $GenerationTopicRowsTable.$convertertitleSource.toJson(titleSource),
      ),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  GenerationTopicRow copyWith({
    String? id,
    String? title,
    GenerationTitleSource? titleSource,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => GenerationTopicRow(
    id: id ?? this.id,
    title: title ?? this.title,
    titleSource: titleSource ?? this.titleSource,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  GenerationTopicRow copyWithCompanion(GenerationTopicRowsCompanion data) {
    return GenerationTopicRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      titleSource: data.titleSource.present
          ? data.titleSource.value
          : this.titleSource,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GenerationTopicRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('titleSource: $titleSource, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, title, titleSource, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GenerationTopicRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.titleSource == this.titleSource &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class GenerationTopicRowsCompanion extends UpdateCompanion<GenerationTopicRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<GenerationTitleSource> titleSource;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const GenerationTopicRowsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.titleSource = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GenerationTopicRowsCompanion.insert({
    required String id,
    required String title,
    required GenerationTitleSource titleSource,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       titleSource = Value(titleSource),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<GenerationTopicRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? titleSource,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (titleSource != null) 'title_source': titleSource,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GenerationTopicRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<GenerationTitleSource>? titleSource,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return GenerationTopicRowsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      titleSource: titleSource ?? this.titleSource,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (titleSource.present) {
      map['title_source'] = Variable<String>(
        $GenerationTopicRowsTable.$convertertitleSource.toSql(
          titleSource.value,
        ),
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $GenerationTopicRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(
        $GenerationTopicRowsTable.$converterupdatedAt.toSql(updatedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GenerationTopicRowsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('titleSource: $titleSource, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GenerationBatchRowsTable extends GenerationBatchRows
    with TableInfo<$GenerationBatchRowsTable, GenerationBatchRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GenerationBatchRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _topicIdMeta = const VerificationMeta(
    'topicId',
  );
  @override
  late final GeneratedColumn<String> topicId = GeneratedColumn<String>(
    'topic_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES generation_topic_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _providerIdMeta = const VerificationMeta(
    'providerId',
  );
  @override
  late final GeneratedColumn<String> providerId = GeneratedColumn<String>(
    'provider_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelIdMeta = const VerificationMeta(
    'modelId',
  );
  @override
  late final GeneratedColumn<String> modelId = GeneratedColumn<String>(
    'model_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<MediaMode, String> mode =
      GeneratedColumn<String>(
        'mode',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<MediaMode>($GenerationBatchRowsTable.$convertermode);
  static const VerificationMeta _promptMeta = const VerificationMeta('prompt');
  @override
  late final GeneratedColumn<String> prompt = GeneratedColumn<String>(
    'prompt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _negativePromptMeta = const VerificationMeta(
    'negativePrompt',
  );
  @override
  late final GeneratedColumn<String> negativePrompt = GeneratedColumn<String>(
    'negative_prompt',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _paramsJsonMeta = const VerificationMeta(
    'paramsJson',
  );
  @override
  late final GeneratedColumn<String> paramsJson = GeneratedColumn<String>(
    'params_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _referencesJsonMeta = const VerificationMeta(
    'referencesJson',
  );
  @override
  late final GeneratedColumn<String> referencesJson = GeneratedColumn<String>(
    'references_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<GenerationStatus, String> status =
      GeneratedColumn<String>(
        'status',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<GenerationStatus>(
        $GenerationBatchRowsTable.$converterstatus,
      );
  static const VerificationMeta _errorJsonMeta = const VerificationMeta(
    'errorJson',
  );
  @override
  late final GeneratedColumn<String> errorJson = GeneratedColumn<String>(
    'error_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<GenerationSource, String> source =
      GeneratedColumn<String>(
        'source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<GenerationSource>(
        $GenerationBatchRowsTable.$convertersource,
      );
  static const VerificationMeta _parentItemIdMeta = const VerificationMeta(
    'parentItemId',
  );
  @override
  late final GeneratedColumn<String> parentItemId = GeneratedColumn<String>(
    'parent_item_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($GenerationBatchRowsTable.$convertercreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, int> startedAt =
      GeneratedColumn<int>(
        'started_at',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      ).withConverter<DateTime?>(
        $GenerationBatchRowsTable.$converterstartedAtn,
      );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, int> finishedAt =
      GeneratedColumn<int>(
        'finished_at',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      ).withConverter<DateTime?>(
        $GenerationBatchRowsTable.$converterfinishedAtn,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    topicId,
    providerId,
    modelId,
    mode,
    prompt,
    negativePrompt,
    paramsJson,
    referencesJson,
    status,
    errorJson,
    source,
    parentItemId,
    conversationId,
    messageId,
    createdAt,
    startedAt,
    finishedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'generation_batch_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<GenerationBatchRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('topic_id')) {
      context.handle(
        _topicIdMeta,
        topicId.isAcceptableOrUnknown(data['topic_id']!, _topicIdMeta),
      );
    }
    if (data.containsKey('provider_id')) {
      context.handle(
        _providerIdMeta,
        providerId.isAcceptableOrUnknown(data['provider_id']!, _providerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_providerIdMeta);
    }
    if (data.containsKey('model_id')) {
      context.handle(
        _modelIdMeta,
        modelId.isAcceptableOrUnknown(data['model_id']!, _modelIdMeta),
      );
    } else if (isInserting) {
      context.missing(_modelIdMeta);
    }
    if (data.containsKey('prompt')) {
      context.handle(
        _promptMeta,
        prompt.isAcceptableOrUnknown(data['prompt']!, _promptMeta),
      );
    } else if (isInserting) {
      context.missing(_promptMeta);
    }
    if (data.containsKey('negative_prompt')) {
      context.handle(
        _negativePromptMeta,
        negativePrompt.isAcceptableOrUnknown(
          data['negative_prompt']!,
          _negativePromptMeta,
        ),
      );
    }
    if (data.containsKey('params_json')) {
      context.handle(
        _paramsJsonMeta,
        paramsJson.isAcceptableOrUnknown(data['params_json']!, _paramsJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_paramsJsonMeta);
    }
    if (data.containsKey('references_json')) {
      context.handle(
        _referencesJsonMeta,
        referencesJson.isAcceptableOrUnknown(
          data['references_json']!,
          _referencesJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_referencesJsonMeta);
    }
    if (data.containsKey('error_json')) {
      context.handle(
        _errorJsonMeta,
        errorJson.isAcceptableOrUnknown(data['error_json']!, _errorJsonMeta),
      );
    }
    if (data.containsKey('parent_item_id')) {
      context.handle(
        _parentItemIdMeta,
        parentItemId.isAcceptableOrUnknown(
          data['parent_item_id']!,
          _parentItemIdMeta,
        ),
      );
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GenerationBatchRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GenerationBatchRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      topicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}topic_id'],
      ),
      providerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_id'],
      )!,
      modelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_id'],
      )!,
      mode: $GenerationBatchRowsTable.$convertermode.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}mode'],
        )!,
      ),
      prompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}prompt'],
      )!,
      negativePrompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}negative_prompt'],
      ),
      paramsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}params_json'],
      )!,
      referencesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}references_json'],
      )!,
      status: $GenerationBatchRowsTable.$converterstatus.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}status'],
        )!,
      ),
      errorJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_json'],
      ),
      source: $GenerationBatchRowsTable.$convertersource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}source'],
        )!,
      ),
      parentItemId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_item_id'],
      ),
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      ),
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      ),
      createdAt: $GenerationBatchRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      startedAt: $GenerationBatchRowsTable.$converterstartedAtn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}started_at'],
        ),
      ),
      finishedAt: $GenerationBatchRowsTable.$converterfinishedAtn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}finished_at'],
        ),
      ),
    );
  }

  @override
  $GenerationBatchRowsTable createAlias(String alias) {
    return $GenerationBatchRowsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<MediaMode, String, String> $convertermode =
      const EnumNameConverter<MediaMode>(MediaMode.values);
  static JsonTypeConverter2<GenerationStatus, String, String> $converterstatus =
      const EnumNameConverter<GenerationStatus>(GenerationStatus.values);
  static JsonTypeConverter2<GenerationSource, String, String> $convertersource =
      const EnumNameConverter<GenerationSource>(GenerationSource.values);
  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime, int> $converterstartedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime?, int?> $converterstartedAtn =
      NullAwareTypeConverter.wrap($converterstartedAt);
  static TypeConverter<DateTime, int> $converterfinishedAt =
      const MicrosecondDateTimeConverter();
  static TypeConverter<DateTime?, int?> $converterfinishedAtn =
      NullAwareTypeConverter.wrap($converterfinishedAt);
}

class GenerationBatchRow extends DataClass
    implements Insertable<GenerationBatchRow> {
  final String id;
  final String? topicId;
  final String providerId;
  final String modelId;
  final MediaMode mode;
  final String prompt;
  final String? negativePrompt;
  final String paramsJson;
  final String referencesJson;
  final GenerationStatus status;
  final String? errorJson;
  final GenerationSource source;
  final String? parentItemId;
  final String? conversationId;
  final String? messageId;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  const GenerationBatchRow({
    required this.id,
    this.topicId,
    required this.providerId,
    required this.modelId,
    required this.mode,
    required this.prompt,
    this.negativePrompt,
    required this.paramsJson,
    required this.referencesJson,
    required this.status,
    this.errorJson,
    required this.source,
    this.parentItemId,
    this.conversationId,
    this.messageId,
    required this.createdAt,
    this.startedAt,
    this.finishedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || topicId != null) {
      map['topic_id'] = Variable<String>(topicId);
    }
    map['provider_id'] = Variable<String>(providerId);
    map['model_id'] = Variable<String>(modelId);
    {
      map['mode'] = Variable<String>(
        $GenerationBatchRowsTable.$convertermode.toSql(mode),
      );
    }
    map['prompt'] = Variable<String>(prompt);
    if (!nullToAbsent || negativePrompt != null) {
      map['negative_prompt'] = Variable<String>(negativePrompt);
    }
    map['params_json'] = Variable<String>(paramsJson);
    map['references_json'] = Variable<String>(referencesJson);
    {
      map['status'] = Variable<String>(
        $GenerationBatchRowsTable.$converterstatus.toSql(status),
      );
    }
    if (!nullToAbsent || errorJson != null) {
      map['error_json'] = Variable<String>(errorJson);
    }
    {
      map['source'] = Variable<String>(
        $GenerationBatchRowsTable.$convertersource.toSql(source),
      );
    }
    if (!nullToAbsent || parentItemId != null) {
      map['parent_item_id'] = Variable<String>(parentItemId);
    }
    if (!nullToAbsent || conversationId != null) {
      map['conversation_id'] = Variable<String>(conversationId);
    }
    if (!nullToAbsent || messageId != null) {
      map['message_id'] = Variable<String>(messageId);
    }
    {
      map['created_at'] = Variable<int>(
        $GenerationBatchRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    if (!nullToAbsent || startedAt != null) {
      map['started_at'] = Variable<int>(
        $GenerationBatchRowsTable.$converterstartedAtn.toSql(startedAt),
      );
    }
    if (!nullToAbsent || finishedAt != null) {
      map['finished_at'] = Variable<int>(
        $GenerationBatchRowsTable.$converterfinishedAtn.toSql(finishedAt),
      );
    }
    return map;
  }

  GenerationBatchRowsCompanion toCompanion(bool nullToAbsent) {
    return GenerationBatchRowsCompanion(
      id: Value(id),
      topicId: topicId == null && nullToAbsent
          ? const Value.absent()
          : Value(topicId),
      providerId: Value(providerId),
      modelId: Value(modelId),
      mode: Value(mode),
      prompt: Value(prompt),
      negativePrompt: negativePrompt == null && nullToAbsent
          ? const Value.absent()
          : Value(negativePrompt),
      paramsJson: Value(paramsJson),
      referencesJson: Value(referencesJson),
      status: Value(status),
      errorJson: errorJson == null && nullToAbsent
          ? const Value.absent()
          : Value(errorJson),
      source: Value(source),
      parentItemId: parentItemId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentItemId),
      conversationId: conversationId == null && nullToAbsent
          ? const Value.absent()
          : Value(conversationId),
      messageId: messageId == null && nullToAbsent
          ? const Value.absent()
          : Value(messageId),
      createdAt: Value(createdAt),
      startedAt: startedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(startedAt),
      finishedAt: finishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(finishedAt),
    );
  }

  factory GenerationBatchRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GenerationBatchRow(
      id: serializer.fromJson<String>(json['id']),
      topicId: serializer.fromJson<String?>(json['topicId']),
      providerId: serializer.fromJson<String>(json['providerId']),
      modelId: serializer.fromJson<String>(json['modelId']),
      mode: $GenerationBatchRowsTable.$convertermode.fromJson(
        serializer.fromJson<String>(json['mode']),
      ),
      prompt: serializer.fromJson<String>(json['prompt']),
      negativePrompt: serializer.fromJson<String?>(json['negativePrompt']),
      paramsJson: serializer.fromJson<String>(json['paramsJson']),
      referencesJson: serializer.fromJson<String>(json['referencesJson']),
      status: $GenerationBatchRowsTable.$converterstatus.fromJson(
        serializer.fromJson<String>(json['status']),
      ),
      errorJson: serializer.fromJson<String?>(json['errorJson']),
      source: $GenerationBatchRowsTable.$convertersource.fromJson(
        serializer.fromJson<String>(json['source']),
      ),
      parentItemId: serializer.fromJson<String?>(json['parentItemId']),
      conversationId: serializer.fromJson<String?>(json['conversationId']),
      messageId: serializer.fromJson<String?>(json['messageId']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      startedAt: serializer.fromJson<DateTime?>(json['startedAt']),
      finishedAt: serializer.fromJson<DateTime?>(json['finishedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'topicId': serializer.toJson<String?>(topicId),
      'providerId': serializer.toJson<String>(providerId),
      'modelId': serializer.toJson<String>(modelId),
      'mode': serializer.toJson<String>(
        $GenerationBatchRowsTable.$convertermode.toJson(mode),
      ),
      'prompt': serializer.toJson<String>(prompt),
      'negativePrompt': serializer.toJson<String?>(negativePrompt),
      'paramsJson': serializer.toJson<String>(paramsJson),
      'referencesJson': serializer.toJson<String>(referencesJson),
      'status': serializer.toJson<String>(
        $GenerationBatchRowsTable.$converterstatus.toJson(status),
      ),
      'errorJson': serializer.toJson<String?>(errorJson),
      'source': serializer.toJson<String>(
        $GenerationBatchRowsTable.$convertersource.toJson(source),
      ),
      'parentItemId': serializer.toJson<String?>(parentItemId),
      'conversationId': serializer.toJson<String?>(conversationId),
      'messageId': serializer.toJson<String?>(messageId),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'startedAt': serializer.toJson<DateTime?>(startedAt),
      'finishedAt': serializer.toJson<DateTime?>(finishedAt),
    };
  }

  GenerationBatchRow copyWith({
    String? id,
    Value<String?> topicId = const Value.absent(),
    String? providerId,
    String? modelId,
    MediaMode? mode,
    String? prompt,
    Value<String?> negativePrompt = const Value.absent(),
    String? paramsJson,
    String? referencesJson,
    GenerationStatus? status,
    Value<String?> errorJson = const Value.absent(),
    GenerationSource? source,
    Value<String?> parentItemId = const Value.absent(),
    Value<String?> conversationId = const Value.absent(),
    Value<String?> messageId = const Value.absent(),
    DateTime? createdAt,
    Value<DateTime?> startedAt = const Value.absent(),
    Value<DateTime?> finishedAt = const Value.absent(),
  }) => GenerationBatchRow(
    id: id ?? this.id,
    topicId: topicId.present ? topicId.value : this.topicId,
    providerId: providerId ?? this.providerId,
    modelId: modelId ?? this.modelId,
    mode: mode ?? this.mode,
    prompt: prompt ?? this.prompt,
    negativePrompt: negativePrompt.present
        ? negativePrompt.value
        : this.negativePrompt,
    paramsJson: paramsJson ?? this.paramsJson,
    referencesJson: referencesJson ?? this.referencesJson,
    status: status ?? this.status,
    errorJson: errorJson.present ? errorJson.value : this.errorJson,
    source: source ?? this.source,
    parentItemId: parentItemId.present ? parentItemId.value : this.parentItemId,
    conversationId: conversationId.present
        ? conversationId.value
        : this.conversationId,
    messageId: messageId.present ? messageId.value : this.messageId,
    createdAt: createdAt ?? this.createdAt,
    startedAt: startedAt.present ? startedAt.value : this.startedAt,
    finishedAt: finishedAt.present ? finishedAt.value : this.finishedAt,
  );
  GenerationBatchRow copyWithCompanion(GenerationBatchRowsCompanion data) {
    return GenerationBatchRow(
      id: data.id.present ? data.id.value : this.id,
      topicId: data.topicId.present ? data.topicId.value : this.topicId,
      providerId: data.providerId.present
          ? data.providerId.value
          : this.providerId,
      modelId: data.modelId.present ? data.modelId.value : this.modelId,
      mode: data.mode.present ? data.mode.value : this.mode,
      prompt: data.prompt.present ? data.prompt.value : this.prompt,
      negativePrompt: data.negativePrompt.present
          ? data.negativePrompt.value
          : this.negativePrompt,
      paramsJson: data.paramsJson.present
          ? data.paramsJson.value
          : this.paramsJson,
      referencesJson: data.referencesJson.present
          ? data.referencesJson.value
          : this.referencesJson,
      status: data.status.present ? data.status.value : this.status,
      errorJson: data.errorJson.present ? data.errorJson.value : this.errorJson,
      source: data.source.present ? data.source.value : this.source,
      parentItemId: data.parentItemId.present
          ? data.parentItemId.value
          : this.parentItemId,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      finishedAt: data.finishedAt.present
          ? data.finishedAt.value
          : this.finishedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GenerationBatchRow(')
          ..write('id: $id, ')
          ..write('topicId: $topicId, ')
          ..write('providerId: $providerId, ')
          ..write('modelId: $modelId, ')
          ..write('mode: $mode, ')
          ..write('prompt: $prompt, ')
          ..write('negativePrompt: $negativePrompt, ')
          ..write('paramsJson: $paramsJson, ')
          ..write('referencesJson: $referencesJson, ')
          ..write('status: $status, ')
          ..write('errorJson: $errorJson, ')
          ..write('source: $source, ')
          ..write('parentItemId: $parentItemId, ')
          ..write('conversationId: $conversationId, ')
          ..write('messageId: $messageId, ')
          ..write('createdAt: $createdAt, ')
          ..write('startedAt: $startedAt, ')
          ..write('finishedAt: $finishedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    topicId,
    providerId,
    modelId,
    mode,
    prompt,
    negativePrompt,
    paramsJson,
    referencesJson,
    status,
    errorJson,
    source,
    parentItemId,
    conversationId,
    messageId,
    createdAt,
    startedAt,
    finishedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GenerationBatchRow &&
          other.id == this.id &&
          other.topicId == this.topicId &&
          other.providerId == this.providerId &&
          other.modelId == this.modelId &&
          other.mode == this.mode &&
          other.prompt == this.prompt &&
          other.negativePrompt == this.negativePrompt &&
          other.paramsJson == this.paramsJson &&
          other.referencesJson == this.referencesJson &&
          other.status == this.status &&
          other.errorJson == this.errorJson &&
          other.source == this.source &&
          other.parentItemId == this.parentItemId &&
          other.conversationId == this.conversationId &&
          other.messageId == this.messageId &&
          other.createdAt == this.createdAt &&
          other.startedAt == this.startedAt &&
          other.finishedAt == this.finishedAt);
}

class GenerationBatchRowsCompanion extends UpdateCompanion<GenerationBatchRow> {
  final Value<String> id;
  final Value<String?> topicId;
  final Value<String> providerId;
  final Value<String> modelId;
  final Value<MediaMode> mode;
  final Value<String> prompt;
  final Value<String?> negativePrompt;
  final Value<String> paramsJson;
  final Value<String> referencesJson;
  final Value<GenerationStatus> status;
  final Value<String?> errorJson;
  final Value<GenerationSource> source;
  final Value<String?> parentItemId;
  final Value<String?> conversationId;
  final Value<String?> messageId;
  final Value<DateTime> createdAt;
  final Value<DateTime?> startedAt;
  final Value<DateTime?> finishedAt;
  final Value<int> rowid;
  const GenerationBatchRowsCompanion({
    this.id = const Value.absent(),
    this.topicId = const Value.absent(),
    this.providerId = const Value.absent(),
    this.modelId = const Value.absent(),
    this.mode = const Value.absent(),
    this.prompt = const Value.absent(),
    this.negativePrompt = const Value.absent(),
    this.paramsJson = const Value.absent(),
    this.referencesJson = const Value.absent(),
    this.status = const Value.absent(),
    this.errorJson = const Value.absent(),
    this.source = const Value.absent(),
    this.parentItemId = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.messageId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GenerationBatchRowsCompanion.insert({
    required String id,
    this.topicId = const Value.absent(),
    required String providerId,
    required String modelId,
    required MediaMode mode,
    required String prompt,
    this.negativePrompt = const Value.absent(),
    required String paramsJson,
    required String referencesJson,
    required GenerationStatus status,
    this.errorJson = const Value.absent(),
    required GenerationSource source,
    this.parentItemId = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.messageId = const Value.absent(),
    required DateTime createdAt,
    this.startedAt = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       providerId = Value(providerId),
       modelId = Value(modelId),
       mode = Value(mode),
       prompt = Value(prompt),
       paramsJson = Value(paramsJson),
       referencesJson = Value(referencesJson),
       status = Value(status),
       source = Value(source),
       createdAt = Value(createdAt);
  static Insertable<GenerationBatchRow> custom({
    Expression<String>? id,
    Expression<String>? topicId,
    Expression<String>? providerId,
    Expression<String>? modelId,
    Expression<String>? mode,
    Expression<String>? prompt,
    Expression<String>? negativePrompt,
    Expression<String>? paramsJson,
    Expression<String>? referencesJson,
    Expression<String>? status,
    Expression<String>? errorJson,
    Expression<String>? source,
    Expression<String>? parentItemId,
    Expression<String>? conversationId,
    Expression<String>? messageId,
    Expression<int>? createdAt,
    Expression<int>? startedAt,
    Expression<int>? finishedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (topicId != null) 'topic_id': topicId,
      if (providerId != null) 'provider_id': providerId,
      if (modelId != null) 'model_id': modelId,
      if (mode != null) 'mode': mode,
      if (prompt != null) 'prompt': prompt,
      if (negativePrompt != null) 'negative_prompt': negativePrompt,
      if (paramsJson != null) 'params_json': paramsJson,
      if (referencesJson != null) 'references_json': referencesJson,
      if (status != null) 'status': status,
      if (errorJson != null) 'error_json': errorJson,
      if (source != null) 'source': source,
      if (parentItemId != null) 'parent_item_id': parentItemId,
      if (conversationId != null) 'conversation_id': conversationId,
      if (messageId != null) 'message_id': messageId,
      if (createdAt != null) 'created_at': createdAt,
      if (startedAt != null) 'started_at': startedAt,
      if (finishedAt != null) 'finished_at': finishedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GenerationBatchRowsCompanion copyWith({
    Value<String>? id,
    Value<String?>? topicId,
    Value<String>? providerId,
    Value<String>? modelId,
    Value<MediaMode>? mode,
    Value<String>? prompt,
    Value<String?>? negativePrompt,
    Value<String>? paramsJson,
    Value<String>? referencesJson,
    Value<GenerationStatus>? status,
    Value<String?>? errorJson,
    Value<GenerationSource>? source,
    Value<String?>? parentItemId,
    Value<String?>? conversationId,
    Value<String?>? messageId,
    Value<DateTime>? createdAt,
    Value<DateTime?>? startedAt,
    Value<DateTime?>? finishedAt,
    Value<int>? rowid,
  }) {
    return GenerationBatchRowsCompanion(
      id: id ?? this.id,
      topicId: topicId ?? this.topicId,
      providerId: providerId ?? this.providerId,
      modelId: modelId ?? this.modelId,
      mode: mode ?? this.mode,
      prompt: prompt ?? this.prompt,
      negativePrompt: negativePrompt ?? this.negativePrompt,
      paramsJson: paramsJson ?? this.paramsJson,
      referencesJson: referencesJson ?? this.referencesJson,
      status: status ?? this.status,
      errorJson: errorJson ?? this.errorJson,
      source: source ?? this.source,
      parentItemId: parentItemId ?? this.parentItemId,
      conversationId: conversationId ?? this.conversationId,
      messageId: messageId ?? this.messageId,
      createdAt: createdAt ?? this.createdAt,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (topicId.present) {
      map['topic_id'] = Variable<String>(topicId.value);
    }
    if (providerId.present) {
      map['provider_id'] = Variable<String>(providerId.value);
    }
    if (modelId.present) {
      map['model_id'] = Variable<String>(modelId.value);
    }
    if (mode.present) {
      map['mode'] = Variable<String>(
        $GenerationBatchRowsTable.$convertermode.toSql(mode.value),
      );
    }
    if (prompt.present) {
      map['prompt'] = Variable<String>(prompt.value);
    }
    if (negativePrompt.present) {
      map['negative_prompt'] = Variable<String>(negativePrompt.value);
    }
    if (paramsJson.present) {
      map['params_json'] = Variable<String>(paramsJson.value);
    }
    if (referencesJson.present) {
      map['references_json'] = Variable<String>(referencesJson.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(
        $GenerationBatchRowsTable.$converterstatus.toSql(status.value),
      );
    }
    if (errorJson.present) {
      map['error_json'] = Variable<String>(errorJson.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(
        $GenerationBatchRowsTable.$convertersource.toSql(source.value),
      );
    }
    if (parentItemId.present) {
      map['parent_item_id'] = Variable<String>(parentItemId.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $GenerationBatchRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (startedAt.present) {
      map['started_at'] = Variable<int>(
        $GenerationBatchRowsTable.$converterstartedAtn.toSql(startedAt.value),
      );
    }
    if (finishedAt.present) {
      map['finished_at'] = Variable<int>(
        $GenerationBatchRowsTable.$converterfinishedAtn.toSql(finishedAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GenerationBatchRowsCompanion(')
          ..write('id: $id, ')
          ..write('topicId: $topicId, ')
          ..write('providerId: $providerId, ')
          ..write('modelId: $modelId, ')
          ..write('mode: $mode, ')
          ..write('prompt: $prompt, ')
          ..write('negativePrompt: $negativePrompt, ')
          ..write('paramsJson: $paramsJson, ')
          ..write('referencesJson: $referencesJson, ')
          ..write('status: $status, ')
          ..write('errorJson: $errorJson, ')
          ..write('source: $source, ')
          ..write('parentItemId: $parentItemId, ')
          ..write('conversationId: $conversationId, ')
          ..write('messageId: $messageId, ')
          ..write('createdAt: $createdAt, ')
          ..write('startedAt: $startedAt, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GenerationItemRowsTable extends GenerationItemRows
    with TableInfo<$GenerationItemRowsTable, GenerationItemRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GenerationItemRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _batchIdMeta = const VerificationMeta(
    'batchId',
  );
  @override
  late final GeneratedColumn<String> batchId = GeneratedColumn<String>(
    'batch_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES generation_batch_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _ordinalMeta = const VerificationMeta(
    'ordinal',
  );
  @override
  late final GeneratedColumn<int> ordinal = GeneratedColumn<int>(
    'ordinal',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<MediaMode, String> mode =
      GeneratedColumn<String>(
        'mode',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<MediaMode>($GenerationItemRowsTable.$convertermode);
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailPathMeta = const VerificationMeta(
    'thumbnailPath',
  );
  @override
  late final GeneratedColumn<String> thumbnailPath = GeneratedColumn<String>(
    'thumbnail_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _widthMeta = const VerificationMeta('width');
  @override
  late final GeneratedColumn<int> width = GeneratedColumn<int>(
    'width',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _heightMeta = const VerificationMeta('height');
  @override
  late final GeneratedColumn<int> height = GeneratedColumn<int>(
    'height',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mimeMeta = const VerificationMeta('mime');
  @override
  late final GeneratedColumn<String> mime = GeneratedColumn<String>(
    'mime',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _byteSizeMeta = const VerificationMeta(
    'byteSize',
  );
  @override
  late final GeneratedColumn<int> byteSize = GeneratedColumn<int>(
    'byte_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revisedPromptMeta = const VerificationMeta(
    'revisedPrompt',
  );
  @override
  late final GeneratedColumn<String> revisedPrompt = GeneratedColumn<String>(
    'revised_prompt',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _favoriteMeta = const VerificationMeta(
    'favorite',
  );
  @override
  late final GeneratedColumn<bool> favorite = GeneratedColumn<bool>(
    'favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  late final GeneratedColumnWithTypeConverter<GenerationItemStatus, String>
  status =
      GeneratedColumn<String>(
        'status',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<GenerationItemStatus>(
        $GenerationItemRowsTable.$converterstatus,
      );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($GenerationItemRowsTable.$convertercreatedAt);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    batchId,
    ordinal,
    mode,
    path,
    thumbnailPath,
    width,
    height,
    durationMs,
    mime,
    byteSize,
    revisedPrompt,
    favorite,
    status,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'generation_item_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<GenerationItemRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('batch_id')) {
      context.handle(
        _batchIdMeta,
        batchId.isAcceptableOrUnknown(data['batch_id']!, _batchIdMeta),
      );
    } else if (isInserting) {
      context.missing(_batchIdMeta);
    }
    if (data.containsKey('ordinal')) {
      context.handle(
        _ordinalMeta,
        ordinal.isAcceptableOrUnknown(data['ordinal']!, _ordinalMeta),
      );
    } else if (isInserting) {
      context.missing(_ordinalMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('thumbnail_path')) {
      context.handle(
        _thumbnailPathMeta,
        thumbnailPath.isAcceptableOrUnknown(
          data['thumbnail_path']!,
          _thumbnailPathMeta,
        ),
      );
    }
    if (data.containsKey('width')) {
      context.handle(
        _widthMeta,
        width.isAcceptableOrUnknown(data['width']!, _widthMeta),
      );
    }
    if (data.containsKey('height')) {
      context.handle(
        _heightMeta,
        height.isAcceptableOrUnknown(data['height']!, _heightMeta),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('mime')) {
      context.handle(
        _mimeMeta,
        mime.isAcceptableOrUnknown(data['mime']!, _mimeMeta),
      );
    } else if (isInserting) {
      context.missing(_mimeMeta);
    }
    if (data.containsKey('byte_size')) {
      context.handle(
        _byteSizeMeta,
        byteSize.isAcceptableOrUnknown(data['byte_size']!, _byteSizeMeta),
      );
    } else if (isInserting) {
      context.missing(_byteSizeMeta);
    }
    if (data.containsKey('revised_prompt')) {
      context.handle(
        _revisedPromptMeta,
        revisedPrompt.isAcceptableOrUnknown(
          data['revised_prompt']!,
          _revisedPromptMeta,
        ),
      );
    }
    if (data.containsKey('favorite')) {
      context.handle(
        _favoriteMeta,
        favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GenerationItemRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GenerationItemRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      batchId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}batch_id'],
      )!,
      ordinal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ordinal'],
      )!,
      mode: $GenerationItemRowsTable.$convertermode.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}mode'],
        )!,
      ),
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      thumbnailPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_path'],
      ),
      width: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}width'],
      ),
      height: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}height'],
      ),
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      ),
      mime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime'],
      )!,
      byteSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}byte_size'],
      )!,
      revisedPrompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revised_prompt'],
      ),
      favorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}favorite'],
      )!,
      status: $GenerationItemRowsTable.$converterstatus.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}status'],
        )!,
      ),
      createdAt: $GenerationItemRowsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
    );
  }

  @override
  $GenerationItemRowsTable createAlias(String alias) {
    return $GenerationItemRowsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<MediaMode, String, String> $convertermode =
      const EnumNameConverter<MediaMode>(MediaMode.values);
  static JsonTypeConverter2<GenerationItemStatus, String, String>
  $converterstatus = const EnumNameConverter<GenerationItemStatus>(
    GenerationItemStatus.values,
  );
  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MicrosecondDateTimeConverter();
}

class GenerationItemRow extends DataClass
    implements Insertable<GenerationItemRow> {
  final String id;
  final String batchId;
  final int ordinal;
  final MediaMode mode;
  final String path;
  final String? thumbnailPath;
  final int? width;
  final int? height;
  final int? durationMs;
  final String mime;
  final int byteSize;
  final String? revisedPrompt;
  final bool favorite;
  final GenerationItemStatus status;
  final DateTime createdAt;
  const GenerationItemRow({
    required this.id,
    required this.batchId,
    required this.ordinal,
    required this.mode,
    required this.path,
    this.thumbnailPath,
    this.width,
    this.height,
    this.durationMs,
    required this.mime,
    required this.byteSize,
    this.revisedPrompt,
    required this.favorite,
    required this.status,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['batch_id'] = Variable<String>(batchId);
    map['ordinal'] = Variable<int>(ordinal);
    {
      map['mode'] = Variable<String>(
        $GenerationItemRowsTable.$convertermode.toSql(mode),
      );
    }
    map['path'] = Variable<String>(path);
    if (!nullToAbsent || thumbnailPath != null) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath);
    }
    if (!nullToAbsent || width != null) {
      map['width'] = Variable<int>(width);
    }
    if (!nullToAbsent || height != null) {
      map['height'] = Variable<int>(height);
    }
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    map['mime'] = Variable<String>(mime);
    map['byte_size'] = Variable<int>(byteSize);
    if (!nullToAbsent || revisedPrompt != null) {
      map['revised_prompt'] = Variable<String>(revisedPrompt);
    }
    map['favorite'] = Variable<bool>(favorite);
    {
      map['status'] = Variable<String>(
        $GenerationItemRowsTable.$converterstatus.toSql(status),
      );
    }
    {
      map['created_at'] = Variable<int>(
        $GenerationItemRowsTable.$convertercreatedAt.toSql(createdAt),
      );
    }
    return map;
  }

  GenerationItemRowsCompanion toCompanion(bool nullToAbsent) {
    return GenerationItemRowsCompanion(
      id: Value(id),
      batchId: Value(batchId),
      ordinal: Value(ordinal),
      mode: Value(mode),
      path: Value(path),
      thumbnailPath: thumbnailPath == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailPath),
      width: width == null && nullToAbsent
          ? const Value.absent()
          : Value(width),
      height: height == null && nullToAbsent
          ? const Value.absent()
          : Value(height),
      durationMs: durationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMs),
      mime: Value(mime),
      byteSize: Value(byteSize),
      revisedPrompt: revisedPrompt == null && nullToAbsent
          ? const Value.absent()
          : Value(revisedPrompt),
      favorite: Value(favorite),
      status: Value(status),
      createdAt: Value(createdAt),
    );
  }

  factory GenerationItemRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GenerationItemRow(
      id: serializer.fromJson<String>(json['id']),
      batchId: serializer.fromJson<String>(json['batchId']),
      ordinal: serializer.fromJson<int>(json['ordinal']),
      mode: $GenerationItemRowsTable.$convertermode.fromJson(
        serializer.fromJson<String>(json['mode']),
      ),
      path: serializer.fromJson<String>(json['path']),
      thumbnailPath: serializer.fromJson<String?>(json['thumbnailPath']),
      width: serializer.fromJson<int?>(json['width']),
      height: serializer.fromJson<int?>(json['height']),
      durationMs: serializer.fromJson<int?>(json['durationMs']),
      mime: serializer.fromJson<String>(json['mime']),
      byteSize: serializer.fromJson<int>(json['byteSize']),
      revisedPrompt: serializer.fromJson<String?>(json['revisedPrompt']),
      favorite: serializer.fromJson<bool>(json['favorite']),
      status: $GenerationItemRowsTable.$converterstatus.fromJson(
        serializer.fromJson<String>(json['status']),
      ),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'batchId': serializer.toJson<String>(batchId),
      'ordinal': serializer.toJson<int>(ordinal),
      'mode': serializer.toJson<String>(
        $GenerationItemRowsTable.$convertermode.toJson(mode),
      ),
      'path': serializer.toJson<String>(path),
      'thumbnailPath': serializer.toJson<String?>(thumbnailPath),
      'width': serializer.toJson<int?>(width),
      'height': serializer.toJson<int?>(height),
      'durationMs': serializer.toJson<int?>(durationMs),
      'mime': serializer.toJson<String>(mime),
      'byteSize': serializer.toJson<int>(byteSize),
      'revisedPrompt': serializer.toJson<String?>(revisedPrompt),
      'favorite': serializer.toJson<bool>(favorite),
      'status': serializer.toJson<String>(
        $GenerationItemRowsTable.$converterstatus.toJson(status),
      ),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  GenerationItemRow copyWith({
    String? id,
    String? batchId,
    int? ordinal,
    MediaMode? mode,
    String? path,
    Value<String?> thumbnailPath = const Value.absent(),
    Value<int?> width = const Value.absent(),
    Value<int?> height = const Value.absent(),
    Value<int?> durationMs = const Value.absent(),
    String? mime,
    int? byteSize,
    Value<String?> revisedPrompt = const Value.absent(),
    bool? favorite,
    GenerationItemStatus? status,
    DateTime? createdAt,
  }) => GenerationItemRow(
    id: id ?? this.id,
    batchId: batchId ?? this.batchId,
    ordinal: ordinal ?? this.ordinal,
    mode: mode ?? this.mode,
    path: path ?? this.path,
    thumbnailPath: thumbnailPath.present
        ? thumbnailPath.value
        : this.thumbnailPath,
    width: width.present ? width.value : this.width,
    height: height.present ? height.value : this.height,
    durationMs: durationMs.present ? durationMs.value : this.durationMs,
    mime: mime ?? this.mime,
    byteSize: byteSize ?? this.byteSize,
    revisedPrompt: revisedPrompt.present
        ? revisedPrompt.value
        : this.revisedPrompt,
    favorite: favorite ?? this.favorite,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
  );
  GenerationItemRow copyWithCompanion(GenerationItemRowsCompanion data) {
    return GenerationItemRow(
      id: data.id.present ? data.id.value : this.id,
      batchId: data.batchId.present ? data.batchId.value : this.batchId,
      ordinal: data.ordinal.present ? data.ordinal.value : this.ordinal,
      mode: data.mode.present ? data.mode.value : this.mode,
      path: data.path.present ? data.path.value : this.path,
      thumbnailPath: data.thumbnailPath.present
          ? data.thumbnailPath.value
          : this.thumbnailPath,
      width: data.width.present ? data.width.value : this.width,
      height: data.height.present ? data.height.value : this.height,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      mime: data.mime.present ? data.mime.value : this.mime,
      byteSize: data.byteSize.present ? data.byteSize.value : this.byteSize,
      revisedPrompt: data.revisedPrompt.present
          ? data.revisedPrompt.value
          : this.revisedPrompt,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GenerationItemRow(')
          ..write('id: $id, ')
          ..write('batchId: $batchId, ')
          ..write('ordinal: $ordinal, ')
          ..write('mode: $mode, ')
          ..write('path: $path, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('durationMs: $durationMs, ')
          ..write('mime: $mime, ')
          ..write('byteSize: $byteSize, ')
          ..write('revisedPrompt: $revisedPrompt, ')
          ..write('favorite: $favorite, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    batchId,
    ordinal,
    mode,
    path,
    thumbnailPath,
    width,
    height,
    durationMs,
    mime,
    byteSize,
    revisedPrompt,
    favorite,
    status,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GenerationItemRow &&
          other.id == this.id &&
          other.batchId == this.batchId &&
          other.ordinal == this.ordinal &&
          other.mode == this.mode &&
          other.path == this.path &&
          other.thumbnailPath == this.thumbnailPath &&
          other.width == this.width &&
          other.height == this.height &&
          other.durationMs == this.durationMs &&
          other.mime == this.mime &&
          other.byteSize == this.byteSize &&
          other.revisedPrompt == this.revisedPrompt &&
          other.favorite == this.favorite &&
          other.status == this.status &&
          other.createdAt == this.createdAt);
}

class GenerationItemRowsCompanion extends UpdateCompanion<GenerationItemRow> {
  final Value<String> id;
  final Value<String> batchId;
  final Value<int> ordinal;
  final Value<MediaMode> mode;
  final Value<String> path;
  final Value<String?> thumbnailPath;
  final Value<int?> width;
  final Value<int?> height;
  final Value<int?> durationMs;
  final Value<String> mime;
  final Value<int> byteSize;
  final Value<String?> revisedPrompt;
  final Value<bool> favorite;
  final Value<GenerationItemStatus> status;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const GenerationItemRowsCompanion({
    this.id = const Value.absent(),
    this.batchId = const Value.absent(),
    this.ordinal = const Value.absent(),
    this.mode = const Value.absent(),
    this.path = const Value.absent(),
    this.thumbnailPath = const Value.absent(),
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.mime = const Value.absent(),
    this.byteSize = const Value.absent(),
    this.revisedPrompt = const Value.absent(),
    this.favorite = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GenerationItemRowsCompanion.insert({
    required String id,
    required String batchId,
    required int ordinal,
    required MediaMode mode,
    required String path,
    this.thumbnailPath = const Value.absent(),
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.durationMs = const Value.absent(),
    required String mime,
    required int byteSize,
    this.revisedPrompt = const Value.absent(),
    this.favorite = const Value.absent(),
    required GenerationItemStatus status,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       batchId = Value(batchId),
       ordinal = Value(ordinal),
       mode = Value(mode),
       path = Value(path),
       mime = Value(mime),
       byteSize = Value(byteSize),
       status = Value(status),
       createdAt = Value(createdAt);
  static Insertable<GenerationItemRow> custom({
    Expression<String>? id,
    Expression<String>? batchId,
    Expression<int>? ordinal,
    Expression<String>? mode,
    Expression<String>? path,
    Expression<String>? thumbnailPath,
    Expression<int>? width,
    Expression<int>? height,
    Expression<int>? durationMs,
    Expression<String>? mime,
    Expression<int>? byteSize,
    Expression<String>? revisedPrompt,
    Expression<bool>? favorite,
    Expression<String>? status,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (batchId != null) 'batch_id': batchId,
      if (ordinal != null) 'ordinal': ordinal,
      if (mode != null) 'mode': mode,
      if (path != null) 'path': path,
      if (thumbnailPath != null) 'thumbnail_path': thumbnailPath,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (durationMs != null) 'duration_ms': durationMs,
      if (mime != null) 'mime': mime,
      if (byteSize != null) 'byte_size': byteSize,
      if (revisedPrompt != null) 'revised_prompt': revisedPrompt,
      if (favorite != null) 'favorite': favorite,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GenerationItemRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? batchId,
    Value<int>? ordinal,
    Value<MediaMode>? mode,
    Value<String>? path,
    Value<String?>? thumbnailPath,
    Value<int?>? width,
    Value<int?>? height,
    Value<int?>? durationMs,
    Value<String>? mime,
    Value<int>? byteSize,
    Value<String?>? revisedPrompt,
    Value<bool>? favorite,
    Value<GenerationItemStatus>? status,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return GenerationItemRowsCompanion(
      id: id ?? this.id,
      batchId: batchId ?? this.batchId,
      ordinal: ordinal ?? this.ordinal,
      mode: mode ?? this.mode,
      path: path ?? this.path,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      width: width ?? this.width,
      height: height ?? this.height,
      durationMs: durationMs ?? this.durationMs,
      mime: mime ?? this.mime,
      byteSize: byteSize ?? this.byteSize,
      revisedPrompt: revisedPrompt ?? this.revisedPrompt,
      favorite: favorite ?? this.favorite,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (batchId.present) {
      map['batch_id'] = Variable<String>(batchId.value);
    }
    if (ordinal.present) {
      map['ordinal'] = Variable<int>(ordinal.value);
    }
    if (mode.present) {
      map['mode'] = Variable<String>(
        $GenerationItemRowsTable.$convertermode.toSql(mode.value),
      );
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (thumbnailPath.present) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath.value);
    }
    if (width.present) {
      map['width'] = Variable<int>(width.value);
    }
    if (height.present) {
      map['height'] = Variable<int>(height.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (mime.present) {
      map['mime'] = Variable<String>(mime.value);
    }
    if (byteSize.present) {
      map['byte_size'] = Variable<int>(byteSize.value);
    }
    if (revisedPrompt.present) {
      map['revised_prompt'] = Variable<String>(revisedPrompt.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(
        $GenerationItemRowsTable.$converterstatus.toSql(status.value),
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $GenerationItemRowsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GenerationItemRowsCompanion(')
          ..write('id: $id, ')
          ..write('batchId: $batchId, ')
          ..write('ordinal: $ordinal, ')
          ..write('mode: $mode, ')
          ..write('path: $path, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('durationMs: $durationMs, ')
          ..write('mime: $mime, ')
          ..write('byteSize: $byteSize, ')
          ..write('revisedPrompt: $revisedPrompt, ')
          ..write('favorite: $favorite, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UsageEventRowsTable extends UsageEventRows
    with TableInfo<$UsageEventRowsTable, UsageEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UsageEventRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> timestamp =
      GeneratedColumn<int>(
        'timestamp',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($UsageEventRowsTable.$convertertimestamp);
  static const VerificationMeta _localDayMeta = const VerificationMeta(
    'localDay',
  );
  @override
  late final GeneratedColumn<int> localDay = GeneratedColumn<int>(
    'local_day',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _purposeMeta = const VerificationMeta(
    'purpose',
  );
  @override
  late final GeneratedColumn<String> purpose = GeneratedColumn<String>(
    'purpose',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerIdMeta = const VerificationMeta(
    'providerId',
  );
  @override
  late final GeneratedColumn<String> providerId = GeneratedColumn<String>(
    'provider_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelIdMeta = const VerificationMeta(
    'modelId',
  );
  @override
  late final GeneratedColumn<String> modelId = GeneratedColumn<String>(
    'model_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _assistantIdMeta = const VerificationMeta(
    'assistantId',
  );
  @override
  late final GeneratedColumn<String> assistantId = GeneratedColumn<String>(
    'assistant_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _inputTokensMeta = const VerificationMeta(
    'inputTokens',
  );
  @override
  late final GeneratedColumn<int> inputTokens = GeneratedColumn<int>(
    'input_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _outputTokensMeta = const VerificationMeta(
    'outputTokens',
  );
  @override
  late final GeneratedColumn<int> outputTokens = GeneratedColumn<int>(
    'output_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _cacheReadTokensMeta = const VerificationMeta(
    'cacheReadTokens',
  );
  @override
  late final GeneratedColumn<int> cacheReadTokens = GeneratedColumn<int>(
    'cache_read_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _cacheWriteTokensMeta = const VerificationMeta(
    'cacheWriteTokens',
  );
  @override
  late final GeneratedColumn<int> cacheWriteTokens = GeneratedColumn<int>(
    'cache_write_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _reasoningTokensMeta = const VerificationMeta(
    'reasoningTokens',
  );
  @override
  late final GeneratedColumn<int> reasoningTokens = GeneratedColumn<int>(
    'reasoning_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _estimatedMeta = const VerificationMeta(
    'estimated',
  );
  @override
  late final GeneratedColumn<bool> estimated = GeneratedColumn<bool>(
    'estimated',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("estimated" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('ok'),
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ttftMsMeta = const VerificationMeta('ttftMs');
  @override
  late final GeneratedColumn<int> ttftMs = GeneratedColumn<int>(
    'ttft_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _costMicrosMeta = const VerificationMeta(
    'costMicros',
  );
  @override
  late final GeneratedColumn<int> costMicros = GeneratedColumn<int>(
    'cost_micros',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('live'),
  );
  static const VerificationMeta _mediaRequestIdMeta = const VerificationMeta(
    'mediaRequestId',
  );
  @override
  late final GeneratedColumn<String> mediaRequestId = GeneratedColumn<String>(
    'media_request_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mediaUsageJsonMeta = const VerificationMeta(
    'mediaUsageJson',
  );
  @override
  late final GeneratedColumn<String> mediaUsageJson = GeneratedColumn<String>(
    'media_usage_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    timestamp,
    localDay,
    purpose,
    providerId,
    modelId,
    assistantId,
    conversationId,
    messageId,
    inputTokens,
    outputTokens,
    cacheReadTokens,
    cacheWriteTokens,
    reasoningTokens,
    estimated,
    status,
    durationMs,
    ttftMs,
    costMicros,
    currency,
    source,
    mediaRequestId,
    mediaUsageJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'usage_event_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<UsageEventRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('local_day')) {
      context.handle(
        _localDayMeta,
        localDay.isAcceptableOrUnknown(data['local_day']!, _localDayMeta),
      );
    } else if (isInserting) {
      context.missing(_localDayMeta);
    }
    if (data.containsKey('purpose')) {
      context.handle(
        _purposeMeta,
        purpose.isAcceptableOrUnknown(data['purpose']!, _purposeMeta),
      );
    } else if (isInserting) {
      context.missing(_purposeMeta);
    }
    if (data.containsKey('provider_id')) {
      context.handle(
        _providerIdMeta,
        providerId.isAcceptableOrUnknown(data['provider_id']!, _providerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_providerIdMeta);
    }
    if (data.containsKey('model_id')) {
      context.handle(
        _modelIdMeta,
        modelId.isAcceptableOrUnknown(data['model_id']!, _modelIdMeta),
      );
    } else if (isInserting) {
      context.missing(_modelIdMeta);
    }
    if (data.containsKey('assistant_id')) {
      context.handle(
        _assistantIdMeta,
        assistantId.isAcceptableOrUnknown(
          data['assistant_id']!,
          _assistantIdMeta,
        ),
      );
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    }
    if (data.containsKey('input_tokens')) {
      context.handle(
        _inputTokensMeta,
        inputTokens.isAcceptableOrUnknown(
          data['input_tokens']!,
          _inputTokensMeta,
        ),
      );
    }
    if (data.containsKey('output_tokens')) {
      context.handle(
        _outputTokensMeta,
        outputTokens.isAcceptableOrUnknown(
          data['output_tokens']!,
          _outputTokensMeta,
        ),
      );
    }
    if (data.containsKey('cache_read_tokens')) {
      context.handle(
        _cacheReadTokensMeta,
        cacheReadTokens.isAcceptableOrUnknown(
          data['cache_read_tokens']!,
          _cacheReadTokensMeta,
        ),
      );
    }
    if (data.containsKey('cache_write_tokens')) {
      context.handle(
        _cacheWriteTokensMeta,
        cacheWriteTokens.isAcceptableOrUnknown(
          data['cache_write_tokens']!,
          _cacheWriteTokensMeta,
        ),
      );
    }
    if (data.containsKey('reasoning_tokens')) {
      context.handle(
        _reasoningTokensMeta,
        reasoningTokens.isAcceptableOrUnknown(
          data['reasoning_tokens']!,
          _reasoningTokensMeta,
        ),
      );
    }
    if (data.containsKey('estimated')) {
      context.handle(
        _estimatedMeta,
        estimated.isAcceptableOrUnknown(data['estimated']!, _estimatedMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('ttft_ms')) {
      context.handle(
        _ttftMsMeta,
        ttftMs.isAcceptableOrUnknown(data['ttft_ms']!, _ttftMsMeta),
      );
    }
    if (data.containsKey('cost_micros')) {
      context.handle(
        _costMicrosMeta,
        costMicros.isAcceptableOrUnknown(data['cost_micros']!, _costMicrosMeta),
      );
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('media_request_id')) {
      context.handle(
        _mediaRequestIdMeta,
        mediaRequestId.isAcceptableOrUnknown(
          data['media_request_id']!,
          _mediaRequestIdMeta,
        ),
      );
    }
    if (data.containsKey('media_usage_json')) {
      context.handle(
        _mediaUsageJsonMeta,
        mediaUsageJson.isAcceptableOrUnknown(
          data['media_usage_json']!,
          _mediaUsageJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  UsageEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UsageEventRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      timestamp: $UsageEventRowsTable.$convertertimestamp.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}timestamp'],
        )!,
      ),
      localDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_day'],
      )!,
      purpose: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}purpose'],
      )!,
      providerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_id'],
      )!,
      modelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_id'],
      )!,
      assistantId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}assistant_id'],
      )!,
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      ),
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      ),
      inputTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}input_tokens'],
      )!,
      outputTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}output_tokens'],
      )!,
      cacheReadTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cache_read_tokens'],
      )!,
      cacheWriteTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cache_write_tokens'],
      )!,
      reasoningTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reasoning_tokens'],
      )!,
      estimated: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}estimated'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      ),
      ttftMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ttft_ms'],
      ),
      costMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cost_micros'],
      ),
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      ),
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      mediaRequestId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_request_id'],
      ),
      mediaUsageJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_usage_json'],
      ),
    );
  }

  @override
  $UsageEventRowsTable createAlias(String alias) {
    return $UsageEventRowsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertertimestamp =
      const MicrosecondDateTimeConverter();
}

class UsageEventRow extends DataClass implements Insertable<UsageEventRow> {
  final int id;
  final DateTime timestamp;
  final int localDay;
  final String purpose;
  final String providerId;
  final String modelId;
  final String assistantId;
  final String? conversationId;
  final String? messageId;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;
  final int reasoningTokens;
  final bool estimated;
  final String status;
  final int? durationMs;
  final int? ttftMs;
  final int? costMicros;
  final String? currency;
  final String source;
  final String? mediaRequestId;
  final String? mediaUsageJson;
  const UsageEventRow({
    required this.id,
    required this.timestamp,
    required this.localDay,
    required this.purpose,
    required this.providerId,
    required this.modelId,
    required this.assistantId,
    this.conversationId,
    this.messageId,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheWriteTokens,
    required this.reasoningTokens,
    required this.estimated,
    required this.status,
    this.durationMs,
    this.ttftMs,
    this.costMicros,
    this.currency,
    required this.source,
    this.mediaRequestId,
    this.mediaUsageJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    {
      map['timestamp'] = Variable<int>(
        $UsageEventRowsTable.$convertertimestamp.toSql(timestamp),
      );
    }
    map['local_day'] = Variable<int>(localDay);
    map['purpose'] = Variable<String>(purpose);
    map['provider_id'] = Variable<String>(providerId);
    map['model_id'] = Variable<String>(modelId);
    map['assistant_id'] = Variable<String>(assistantId);
    if (!nullToAbsent || conversationId != null) {
      map['conversation_id'] = Variable<String>(conversationId);
    }
    if (!nullToAbsent || messageId != null) {
      map['message_id'] = Variable<String>(messageId);
    }
    map['input_tokens'] = Variable<int>(inputTokens);
    map['output_tokens'] = Variable<int>(outputTokens);
    map['cache_read_tokens'] = Variable<int>(cacheReadTokens);
    map['cache_write_tokens'] = Variable<int>(cacheWriteTokens);
    map['reasoning_tokens'] = Variable<int>(reasoningTokens);
    map['estimated'] = Variable<bool>(estimated);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    if (!nullToAbsent || ttftMs != null) {
      map['ttft_ms'] = Variable<int>(ttftMs);
    }
    if (!nullToAbsent || costMicros != null) {
      map['cost_micros'] = Variable<int>(costMicros);
    }
    if (!nullToAbsent || currency != null) {
      map['currency'] = Variable<String>(currency);
    }
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || mediaRequestId != null) {
      map['media_request_id'] = Variable<String>(mediaRequestId);
    }
    if (!nullToAbsent || mediaUsageJson != null) {
      map['media_usage_json'] = Variable<String>(mediaUsageJson);
    }
    return map;
  }

  UsageEventRowsCompanion toCompanion(bool nullToAbsent) {
    return UsageEventRowsCompanion(
      id: Value(id),
      timestamp: Value(timestamp),
      localDay: Value(localDay),
      purpose: Value(purpose),
      providerId: Value(providerId),
      modelId: Value(modelId),
      assistantId: Value(assistantId),
      conversationId: conversationId == null && nullToAbsent
          ? const Value.absent()
          : Value(conversationId),
      messageId: messageId == null && nullToAbsent
          ? const Value.absent()
          : Value(messageId),
      inputTokens: Value(inputTokens),
      outputTokens: Value(outputTokens),
      cacheReadTokens: Value(cacheReadTokens),
      cacheWriteTokens: Value(cacheWriteTokens),
      reasoningTokens: Value(reasoningTokens),
      estimated: Value(estimated),
      status: Value(status),
      durationMs: durationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMs),
      ttftMs: ttftMs == null && nullToAbsent
          ? const Value.absent()
          : Value(ttftMs),
      costMicros: costMicros == null && nullToAbsent
          ? const Value.absent()
          : Value(costMicros),
      currency: currency == null && nullToAbsent
          ? const Value.absent()
          : Value(currency),
      source: Value(source),
      mediaRequestId: mediaRequestId == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaRequestId),
      mediaUsageJson: mediaUsageJson == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaUsageJson),
    );
  }

  factory UsageEventRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UsageEventRow(
      id: serializer.fromJson<int>(json['id']),
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
      localDay: serializer.fromJson<int>(json['localDay']),
      purpose: serializer.fromJson<String>(json['purpose']),
      providerId: serializer.fromJson<String>(json['providerId']),
      modelId: serializer.fromJson<String>(json['modelId']),
      assistantId: serializer.fromJson<String>(json['assistantId']),
      conversationId: serializer.fromJson<String?>(json['conversationId']),
      messageId: serializer.fromJson<String?>(json['messageId']),
      inputTokens: serializer.fromJson<int>(json['inputTokens']),
      outputTokens: serializer.fromJson<int>(json['outputTokens']),
      cacheReadTokens: serializer.fromJson<int>(json['cacheReadTokens']),
      cacheWriteTokens: serializer.fromJson<int>(json['cacheWriteTokens']),
      reasoningTokens: serializer.fromJson<int>(json['reasoningTokens']),
      estimated: serializer.fromJson<bool>(json['estimated']),
      status: serializer.fromJson<String>(json['status']),
      durationMs: serializer.fromJson<int?>(json['durationMs']),
      ttftMs: serializer.fromJson<int?>(json['ttftMs']),
      costMicros: serializer.fromJson<int?>(json['costMicros']),
      currency: serializer.fromJson<String?>(json['currency']),
      source: serializer.fromJson<String>(json['source']),
      mediaRequestId: serializer.fromJson<String?>(json['mediaRequestId']),
      mediaUsageJson: serializer.fromJson<String?>(json['mediaUsageJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'timestamp': serializer.toJson<DateTime>(timestamp),
      'localDay': serializer.toJson<int>(localDay),
      'purpose': serializer.toJson<String>(purpose),
      'providerId': serializer.toJson<String>(providerId),
      'modelId': serializer.toJson<String>(modelId),
      'assistantId': serializer.toJson<String>(assistantId),
      'conversationId': serializer.toJson<String?>(conversationId),
      'messageId': serializer.toJson<String?>(messageId),
      'inputTokens': serializer.toJson<int>(inputTokens),
      'outputTokens': serializer.toJson<int>(outputTokens),
      'cacheReadTokens': serializer.toJson<int>(cacheReadTokens),
      'cacheWriteTokens': serializer.toJson<int>(cacheWriteTokens),
      'reasoningTokens': serializer.toJson<int>(reasoningTokens),
      'estimated': serializer.toJson<bool>(estimated),
      'status': serializer.toJson<String>(status),
      'durationMs': serializer.toJson<int?>(durationMs),
      'ttftMs': serializer.toJson<int?>(ttftMs),
      'costMicros': serializer.toJson<int?>(costMicros),
      'currency': serializer.toJson<String?>(currency),
      'source': serializer.toJson<String>(source),
      'mediaRequestId': serializer.toJson<String?>(mediaRequestId),
      'mediaUsageJson': serializer.toJson<String?>(mediaUsageJson),
    };
  }

  UsageEventRow copyWith({
    int? id,
    DateTime? timestamp,
    int? localDay,
    String? purpose,
    String? providerId,
    String? modelId,
    String? assistantId,
    Value<String?> conversationId = const Value.absent(),
    Value<String?> messageId = const Value.absent(),
    int? inputTokens,
    int? outputTokens,
    int? cacheReadTokens,
    int? cacheWriteTokens,
    int? reasoningTokens,
    bool? estimated,
    String? status,
    Value<int?> durationMs = const Value.absent(),
    Value<int?> ttftMs = const Value.absent(),
    Value<int?> costMicros = const Value.absent(),
    Value<String?> currency = const Value.absent(),
    String? source,
    Value<String?> mediaRequestId = const Value.absent(),
    Value<String?> mediaUsageJson = const Value.absent(),
  }) => UsageEventRow(
    id: id ?? this.id,
    timestamp: timestamp ?? this.timestamp,
    localDay: localDay ?? this.localDay,
    purpose: purpose ?? this.purpose,
    providerId: providerId ?? this.providerId,
    modelId: modelId ?? this.modelId,
    assistantId: assistantId ?? this.assistantId,
    conversationId: conversationId.present
        ? conversationId.value
        : this.conversationId,
    messageId: messageId.present ? messageId.value : this.messageId,
    inputTokens: inputTokens ?? this.inputTokens,
    outputTokens: outputTokens ?? this.outputTokens,
    cacheReadTokens: cacheReadTokens ?? this.cacheReadTokens,
    cacheWriteTokens: cacheWriteTokens ?? this.cacheWriteTokens,
    reasoningTokens: reasoningTokens ?? this.reasoningTokens,
    estimated: estimated ?? this.estimated,
    status: status ?? this.status,
    durationMs: durationMs.present ? durationMs.value : this.durationMs,
    ttftMs: ttftMs.present ? ttftMs.value : this.ttftMs,
    costMicros: costMicros.present ? costMicros.value : this.costMicros,
    currency: currency.present ? currency.value : this.currency,
    source: source ?? this.source,
    mediaRequestId: mediaRequestId.present
        ? mediaRequestId.value
        : this.mediaRequestId,
    mediaUsageJson: mediaUsageJson.present
        ? mediaUsageJson.value
        : this.mediaUsageJson,
  );
  UsageEventRow copyWithCompanion(UsageEventRowsCompanion data) {
    return UsageEventRow(
      id: data.id.present ? data.id.value : this.id,
      timestamp: data.timestamp.present ? data.timestamp.value : this.timestamp,
      localDay: data.localDay.present ? data.localDay.value : this.localDay,
      purpose: data.purpose.present ? data.purpose.value : this.purpose,
      providerId: data.providerId.present
          ? data.providerId.value
          : this.providerId,
      modelId: data.modelId.present ? data.modelId.value : this.modelId,
      assistantId: data.assistantId.present
          ? data.assistantId.value
          : this.assistantId,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      inputTokens: data.inputTokens.present
          ? data.inputTokens.value
          : this.inputTokens,
      outputTokens: data.outputTokens.present
          ? data.outputTokens.value
          : this.outputTokens,
      cacheReadTokens: data.cacheReadTokens.present
          ? data.cacheReadTokens.value
          : this.cacheReadTokens,
      cacheWriteTokens: data.cacheWriteTokens.present
          ? data.cacheWriteTokens.value
          : this.cacheWriteTokens,
      reasoningTokens: data.reasoningTokens.present
          ? data.reasoningTokens.value
          : this.reasoningTokens,
      estimated: data.estimated.present ? data.estimated.value : this.estimated,
      status: data.status.present ? data.status.value : this.status,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      ttftMs: data.ttftMs.present ? data.ttftMs.value : this.ttftMs,
      costMicros: data.costMicros.present
          ? data.costMicros.value
          : this.costMicros,
      currency: data.currency.present ? data.currency.value : this.currency,
      source: data.source.present ? data.source.value : this.source,
      mediaRequestId: data.mediaRequestId.present
          ? data.mediaRequestId.value
          : this.mediaRequestId,
      mediaUsageJson: data.mediaUsageJson.present
          ? data.mediaUsageJson.value
          : this.mediaUsageJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UsageEventRow(')
          ..write('id: $id, ')
          ..write('timestamp: $timestamp, ')
          ..write('localDay: $localDay, ')
          ..write('purpose: $purpose, ')
          ..write('providerId: $providerId, ')
          ..write('modelId: $modelId, ')
          ..write('assistantId: $assistantId, ')
          ..write('conversationId: $conversationId, ')
          ..write('messageId: $messageId, ')
          ..write('inputTokens: $inputTokens, ')
          ..write('outputTokens: $outputTokens, ')
          ..write('cacheReadTokens: $cacheReadTokens, ')
          ..write('cacheWriteTokens: $cacheWriteTokens, ')
          ..write('reasoningTokens: $reasoningTokens, ')
          ..write('estimated: $estimated, ')
          ..write('status: $status, ')
          ..write('durationMs: $durationMs, ')
          ..write('ttftMs: $ttftMs, ')
          ..write('costMicros: $costMicros, ')
          ..write('currency: $currency, ')
          ..write('source: $source, ')
          ..write('mediaRequestId: $mediaRequestId, ')
          ..write('mediaUsageJson: $mediaUsageJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    timestamp,
    localDay,
    purpose,
    providerId,
    modelId,
    assistantId,
    conversationId,
    messageId,
    inputTokens,
    outputTokens,
    cacheReadTokens,
    cacheWriteTokens,
    reasoningTokens,
    estimated,
    status,
    durationMs,
    ttftMs,
    costMicros,
    currency,
    source,
    mediaRequestId,
    mediaUsageJson,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UsageEventRow &&
          other.id == this.id &&
          other.timestamp == this.timestamp &&
          other.localDay == this.localDay &&
          other.purpose == this.purpose &&
          other.providerId == this.providerId &&
          other.modelId == this.modelId &&
          other.assistantId == this.assistantId &&
          other.conversationId == this.conversationId &&
          other.messageId == this.messageId &&
          other.inputTokens == this.inputTokens &&
          other.outputTokens == this.outputTokens &&
          other.cacheReadTokens == this.cacheReadTokens &&
          other.cacheWriteTokens == this.cacheWriteTokens &&
          other.reasoningTokens == this.reasoningTokens &&
          other.estimated == this.estimated &&
          other.status == this.status &&
          other.durationMs == this.durationMs &&
          other.ttftMs == this.ttftMs &&
          other.costMicros == this.costMicros &&
          other.currency == this.currency &&
          other.source == this.source &&
          other.mediaRequestId == this.mediaRequestId &&
          other.mediaUsageJson == this.mediaUsageJson);
}

class UsageEventRowsCompanion extends UpdateCompanion<UsageEventRow> {
  final Value<int> id;
  final Value<DateTime> timestamp;
  final Value<int> localDay;
  final Value<String> purpose;
  final Value<String> providerId;
  final Value<String> modelId;
  final Value<String> assistantId;
  final Value<String?> conversationId;
  final Value<String?> messageId;
  final Value<int> inputTokens;
  final Value<int> outputTokens;
  final Value<int> cacheReadTokens;
  final Value<int> cacheWriteTokens;
  final Value<int> reasoningTokens;
  final Value<bool> estimated;
  final Value<String> status;
  final Value<int?> durationMs;
  final Value<int?> ttftMs;
  final Value<int?> costMicros;
  final Value<String?> currency;
  final Value<String> source;
  final Value<String?> mediaRequestId;
  final Value<String?> mediaUsageJson;
  const UsageEventRowsCompanion({
    this.id = const Value.absent(),
    this.timestamp = const Value.absent(),
    this.localDay = const Value.absent(),
    this.purpose = const Value.absent(),
    this.providerId = const Value.absent(),
    this.modelId = const Value.absent(),
    this.assistantId = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.messageId = const Value.absent(),
    this.inputTokens = const Value.absent(),
    this.outputTokens = const Value.absent(),
    this.cacheReadTokens = const Value.absent(),
    this.cacheWriteTokens = const Value.absent(),
    this.reasoningTokens = const Value.absent(),
    this.estimated = const Value.absent(),
    this.status = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.ttftMs = const Value.absent(),
    this.costMicros = const Value.absent(),
    this.currency = const Value.absent(),
    this.source = const Value.absent(),
    this.mediaRequestId = const Value.absent(),
    this.mediaUsageJson = const Value.absent(),
  });
  UsageEventRowsCompanion.insert({
    this.id = const Value.absent(),
    required DateTime timestamp,
    required int localDay,
    required String purpose,
    required String providerId,
    required String modelId,
    this.assistantId = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.messageId = const Value.absent(),
    this.inputTokens = const Value.absent(),
    this.outputTokens = const Value.absent(),
    this.cacheReadTokens = const Value.absent(),
    this.cacheWriteTokens = const Value.absent(),
    this.reasoningTokens = const Value.absent(),
    this.estimated = const Value.absent(),
    this.status = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.ttftMs = const Value.absent(),
    this.costMicros = const Value.absent(),
    this.currency = const Value.absent(),
    this.source = const Value.absent(),
    this.mediaRequestId = const Value.absent(),
    this.mediaUsageJson = const Value.absent(),
  }) : timestamp = Value(timestamp),
       localDay = Value(localDay),
       purpose = Value(purpose),
       providerId = Value(providerId),
       modelId = Value(modelId);
  static Insertable<UsageEventRow> custom({
    Expression<int>? id,
    Expression<int>? timestamp,
    Expression<int>? localDay,
    Expression<String>? purpose,
    Expression<String>? providerId,
    Expression<String>? modelId,
    Expression<String>? assistantId,
    Expression<String>? conversationId,
    Expression<String>? messageId,
    Expression<int>? inputTokens,
    Expression<int>? outputTokens,
    Expression<int>? cacheReadTokens,
    Expression<int>? cacheWriteTokens,
    Expression<int>? reasoningTokens,
    Expression<bool>? estimated,
    Expression<String>? status,
    Expression<int>? durationMs,
    Expression<int>? ttftMs,
    Expression<int>? costMicros,
    Expression<String>? currency,
    Expression<String>? source,
    Expression<String>? mediaRequestId,
    Expression<String>? mediaUsageJson,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (timestamp != null) 'timestamp': timestamp,
      if (localDay != null) 'local_day': localDay,
      if (purpose != null) 'purpose': purpose,
      if (providerId != null) 'provider_id': providerId,
      if (modelId != null) 'model_id': modelId,
      if (assistantId != null) 'assistant_id': assistantId,
      if (conversationId != null) 'conversation_id': conversationId,
      if (messageId != null) 'message_id': messageId,
      if (inputTokens != null) 'input_tokens': inputTokens,
      if (outputTokens != null) 'output_tokens': outputTokens,
      if (cacheReadTokens != null) 'cache_read_tokens': cacheReadTokens,
      if (cacheWriteTokens != null) 'cache_write_tokens': cacheWriteTokens,
      if (reasoningTokens != null) 'reasoning_tokens': reasoningTokens,
      if (estimated != null) 'estimated': estimated,
      if (status != null) 'status': status,
      if (durationMs != null) 'duration_ms': durationMs,
      if (ttftMs != null) 'ttft_ms': ttftMs,
      if (costMicros != null) 'cost_micros': costMicros,
      if (currency != null) 'currency': currency,
      if (source != null) 'source': source,
      if (mediaRequestId != null) 'media_request_id': mediaRequestId,
      if (mediaUsageJson != null) 'media_usage_json': mediaUsageJson,
    });
  }

  UsageEventRowsCompanion copyWith({
    Value<int>? id,
    Value<DateTime>? timestamp,
    Value<int>? localDay,
    Value<String>? purpose,
    Value<String>? providerId,
    Value<String>? modelId,
    Value<String>? assistantId,
    Value<String?>? conversationId,
    Value<String?>? messageId,
    Value<int>? inputTokens,
    Value<int>? outputTokens,
    Value<int>? cacheReadTokens,
    Value<int>? cacheWriteTokens,
    Value<int>? reasoningTokens,
    Value<bool>? estimated,
    Value<String>? status,
    Value<int?>? durationMs,
    Value<int?>? ttftMs,
    Value<int?>? costMicros,
    Value<String?>? currency,
    Value<String>? source,
    Value<String?>? mediaRequestId,
    Value<String?>? mediaUsageJson,
  }) {
    return UsageEventRowsCompanion(
      id: id ?? this.id,
      timestamp: timestamp ?? this.timestamp,
      localDay: localDay ?? this.localDay,
      purpose: purpose ?? this.purpose,
      providerId: providerId ?? this.providerId,
      modelId: modelId ?? this.modelId,
      assistantId: assistantId ?? this.assistantId,
      conversationId: conversationId ?? this.conversationId,
      messageId: messageId ?? this.messageId,
      inputTokens: inputTokens ?? this.inputTokens,
      outputTokens: outputTokens ?? this.outputTokens,
      cacheReadTokens: cacheReadTokens ?? this.cacheReadTokens,
      cacheWriteTokens: cacheWriteTokens ?? this.cacheWriteTokens,
      reasoningTokens: reasoningTokens ?? this.reasoningTokens,
      estimated: estimated ?? this.estimated,
      status: status ?? this.status,
      durationMs: durationMs ?? this.durationMs,
      ttftMs: ttftMs ?? this.ttftMs,
      costMicros: costMicros ?? this.costMicros,
      currency: currency ?? this.currency,
      source: source ?? this.source,
      mediaRequestId: mediaRequestId ?? this.mediaRequestId,
      mediaUsageJson: mediaUsageJson ?? this.mediaUsageJson,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<int>(
        $UsageEventRowsTable.$convertertimestamp.toSql(timestamp.value),
      );
    }
    if (localDay.present) {
      map['local_day'] = Variable<int>(localDay.value);
    }
    if (purpose.present) {
      map['purpose'] = Variable<String>(purpose.value);
    }
    if (providerId.present) {
      map['provider_id'] = Variable<String>(providerId.value);
    }
    if (modelId.present) {
      map['model_id'] = Variable<String>(modelId.value);
    }
    if (assistantId.present) {
      map['assistant_id'] = Variable<String>(assistantId.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (inputTokens.present) {
      map['input_tokens'] = Variable<int>(inputTokens.value);
    }
    if (outputTokens.present) {
      map['output_tokens'] = Variable<int>(outputTokens.value);
    }
    if (cacheReadTokens.present) {
      map['cache_read_tokens'] = Variable<int>(cacheReadTokens.value);
    }
    if (cacheWriteTokens.present) {
      map['cache_write_tokens'] = Variable<int>(cacheWriteTokens.value);
    }
    if (reasoningTokens.present) {
      map['reasoning_tokens'] = Variable<int>(reasoningTokens.value);
    }
    if (estimated.present) {
      map['estimated'] = Variable<bool>(estimated.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (ttftMs.present) {
      map['ttft_ms'] = Variable<int>(ttftMs.value);
    }
    if (costMicros.present) {
      map['cost_micros'] = Variable<int>(costMicros.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (mediaRequestId.present) {
      map['media_request_id'] = Variable<String>(mediaRequestId.value);
    }
    if (mediaUsageJson.present) {
      map['media_usage_json'] = Variable<String>(mediaUsageJson.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UsageEventRowsCompanion(')
          ..write('id: $id, ')
          ..write('timestamp: $timestamp, ')
          ..write('localDay: $localDay, ')
          ..write('purpose: $purpose, ')
          ..write('providerId: $providerId, ')
          ..write('modelId: $modelId, ')
          ..write('assistantId: $assistantId, ')
          ..write('conversationId: $conversationId, ')
          ..write('messageId: $messageId, ')
          ..write('inputTokens: $inputTokens, ')
          ..write('outputTokens: $outputTokens, ')
          ..write('cacheReadTokens: $cacheReadTokens, ')
          ..write('cacheWriteTokens: $cacheWriteTokens, ')
          ..write('reasoningTokens: $reasoningTokens, ')
          ..write('estimated: $estimated, ')
          ..write('status: $status, ')
          ..write('durationMs: $durationMs, ')
          ..write('ttftMs: $ttftMs, ')
          ..write('costMicros: $costMicros, ')
          ..write('currency: $currency, ')
          ..write('source: $source, ')
          ..write('mediaRequestId: $mediaRequestId, ')
          ..write('mediaUsageJson: $mediaUsageJson')
          ..write(')'))
        .toString();
  }
}

class $UsageDayRowsTable extends UsageDayRows
    with TableInfo<$UsageDayRowsTable, UsageDayRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UsageDayRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _localDayMeta = const VerificationMeta(
    'localDay',
  );
  @override
  late final GeneratedColumn<int> localDay = GeneratedColumn<int>(
    'local_day',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerIdMeta = const VerificationMeta(
    'providerId',
  );
  @override
  late final GeneratedColumn<String> providerId = GeneratedColumn<String>(
    'provider_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelIdMeta = const VerificationMeta(
    'modelId',
  );
  @override
  late final GeneratedColumn<String> modelId = GeneratedColumn<String>(
    'model_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _purposeMeta = const VerificationMeta(
    'purpose',
  );
  @override
  late final GeneratedColumn<String> purpose = GeneratedColumn<String>(
    'purpose',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _assistantIdMeta = const VerificationMeta(
    'assistantId',
  );
  @override
  late final GeneratedColumn<String> assistantId = GeneratedColumn<String>(
    'assistant_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _requestsMeta = const VerificationMeta(
    'requests',
  );
  @override
  late final GeneratedColumn<int> requests = GeneratedColumn<int>(
    'requests',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _estimatedRequestsMeta = const VerificationMeta(
    'estimatedRequests',
  );
  @override
  late final GeneratedColumn<int> estimatedRequests = GeneratedColumn<int>(
    'estimated_requests',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _inputTokensMeta = const VerificationMeta(
    'inputTokens',
  );
  @override
  late final GeneratedColumn<int> inputTokens = GeneratedColumn<int>(
    'input_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _outputTokensMeta = const VerificationMeta(
    'outputTokens',
  );
  @override
  late final GeneratedColumn<int> outputTokens = GeneratedColumn<int>(
    'output_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _cacheReadTokensMeta = const VerificationMeta(
    'cacheReadTokens',
  );
  @override
  late final GeneratedColumn<int> cacheReadTokens = GeneratedColumn<int>(
    'cache_read_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _cacheWriteTokensMeta = const VerificationMeta(
    'cacheWriteTokens',
  );
  @override
  late final GeneratedColumn<int> cacheWriteTokens = GeneratedColumn<int>(
    'cache_write_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _reasoningTokensMeta = const VerificationMeta(
    'reasoningTokens',
  );
  @override
  late final GeneratedColumn<int> reasoningTokens = GeneratedColumn<int>(
    'reasoning_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _costMicrosMeta = const VerificationMeta(
    'costMicros',
  );
  @override
  late final GeneratedColumn<int> costMicros = GeneratedColumn<int>(
    'cost_micros',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _speedTokensMeta = const VerificationMeta(
    'speedTokens',
  );
  @override
  late final GeneratedColumn<int> speedTokens = GeneratedColumn<int>(
    'speed_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _speedMsMeta = const VerificationMeta(
    'speedMs',
  );
  @override
  late final GeneratedColumn<int> speedMs = GeneratedColumn<int>(
    'speed_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _imageCountMeta = const VerificationMeta(
    'imageCount',
  );
  @override
  late final GeneratedColumn<int> imageCount = GeneratedColumn<int>(
    'image_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _videoCountMeta = const VerificationMeta(
    'videoCount',
  );
  @override
  late final GeneratedColumn<int> videoCount = GeneratedColumn<int>(
    'video_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _videoSecondsMeta = const VerificationMeta(
    'videoSeconds',
  );
  @override
  late final GeneratedColumn<double> videoSeconds = GeneratedColumn<double>(
    'video_seconds',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    localDay,
    providerId,
    modelId,
    purpose,
    assistantId,
    currency,
    requests,
    estimatedRequests,
    inputTokens,
    outputTokens,
    cacheReadTokens,
    cacheWriteTokens,
    reasoningTokens,
    costMicros,
    speedTokens,
    speedMs,
    imageCount,
    videoCount,
    videoSeconds,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'usage_day_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<UsageDayRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('local_day')) {
      context.handle(
        _localDayMeta,
        localDay.isAcceptableOrUnknown(data['local_day']!, _localDayMeta),
      );
    } else if (isInserting) {
      context.missing(_localDayMeta);
    }
    if (data.containsKey('provider_id')) {
      context.handle(
        _providerIdMeta,
        providerId.isAcceptableOrUnknown(data['provider_id']!, _providerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_providerIdMeta);
    }
    if (data.containsKey('model_id')) {
      context.handle(
        _modelIdMeta,
        modelId.isAcceptableOrUnknown(data['model_id']!, _modelIdMeta),
      );
    } else if (isInserting) {
      context.missing(_modelIdMeta);
    }
    if (data.containsKey('purpose')) {
      context.handle(
        _purposeMeta,
        purpose.isAcceptableOrUnknown(data['purpose']!, _purposeMeta),
      );
    } else if (isInserting) {
      context.missing(_purposeMeta);
    }
    if (data.containsKey('assistant_id')) {
      context.handle(
        _assistantIdMeta,
        assistantId.isAcceptableOrUnknown(
          data['assistant_id']!,
          _assistantIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_assistantIdMeta);
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    } else if (isInserting) {
      context.missing(_currencyMeta);
    }
    if (data.containsKey('requests')) {
      context.handle(
        _requestsMeta,
        requests.isAcceptableOrUnknown(data['requests']!, _requestsMeta),
      );
    }
    if (data.containsKey('estimated_requests')) {
      context.handle(
        _estimatedRequestsMeta,
        estimatedRequests.isAcceptableOrUnknown(
          data['estimated_requests']!,
          _estimatedRequestsMeta,
        ),
      );
    }
    if (data.containsKey('input_tokens')) {
      context.handle(
        _inputTokensMeta,
        inputTokens.isAcceptableOrUnknown(
          data['input_tokens']!,
          _inputTokensMeta,
        ),
      );
    }
    if (data.containsKey('output_tokens')) {
      context.handle(
        _outputTokensMeta,
        outputTokens.isAcceptableOrUnknown(
          data['output_tokens']!,
          _outputTokensMeta,
        ),
      );
    }
    if (data.containsKey('cache_read_tokens')) {
      context.handle(
        _cacheReadTokensMeta,
        cacheReadTokens.isAcceptableOrUnknown(
          data['cache_read_tokens']!,
          _cacheReadTokensMeta,
        ),
      );
    }
    if (data.containsKey('cache_write_tokens')) {
      context.handle(
        _cacheWriteTokensMeta,
        cacheWriteTokens.isAcceptableOrUnknown(
          data['cache_write_tokens']!,
          _cacheWriteTokensMeta,
        ),
      );
    }
    if (data.containsKey('reasoning_tokens')) {
      context.handle(
        _reasoningTokensMeta,
        reasoningTokens.isAcceptableOrUnknown(
          data['reasoning_tokens']!,
          _reasoningTokensMeta,
        ),
      );
    }
    if (data.containsKey('cost_micros')) {
      context.handle(
        _costMicrosMeta,
        costMicros.isAcceptableOrUnknown(data['cost_micros']!, _costMicrosMeta),
      );
    }
    if (data.containsKey('speed_tokens')) {
      context.handle(
        _speedTokensMeta,
        speedTokens.isAcceptableOrUnknown(
          data['speed_tokens']!,
          _speedTokensMeta,
        ),
      );
    }
    if (data.containsKey('speed_ms')) {
      context.handle(
        _speedMsMeta,
        speedMs.isAcceptableOrUnknown(data['speed_ms']!, _speedMsMeta),
      );
    }
    if (data.containsKey('image_count')) {
      context.handle(
        _imageCountMeta,
        imageCount.isAcceptableOrUnknown(data['image_count']!, _imageCountMeta),
      );
    }
    if (data.containsKey('video_count')) {
      context.handle(
        _videoCountMeta,
        videoCount.isAcceptableOrUnknown(data['video_count']!, _videoCountMeta),
      );
    }
    if (data.containsKey('video_seconds')) {
      context.handle(
        _videoSecondsMeta,
        videoSeconds.isAcceptableOrUnknown(
          data['video_seconds']!,
          _videoSecondsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {
    localDay,
    providerId,
    modelId,
    purpose,
    assistantId,
    currency,
  };
  @override
  UsageDayRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UsageDayRow(
      localDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_day'],
      )!,
      providerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_id'],
      )!,
      modelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_id'],
      )!,
      purpose: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}purpose'],
      )!,
      assistantId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}assistant_id'],
      )!,
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      requests: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}requests'],
      )!,
      estimatedRequests: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}estimated_requests'],
      )!,
      inputTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}input_tokens'],
      )!,
      outputTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}output_tokens'],
      )!,
      cacheReadTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cache_read_tokens'],
      )!,
      cacheWriteTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cache_write_tokens'],
      )!,
      reasoningTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reasoning_tokens'],
      )!,
      costMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cost_micros'],
      )!,
      speedTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}speed_tokens'],
      )!,
      speedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}speed_ms'],
      )!,
      imageCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}image_count'],
      )!,
      videoCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}video_count'],
      )!,
      videoSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}video_seconds'],
      )!,
    );
  }

  @override
  $UsageDayRowsTable createAlias(String alias) {
    return $UsageDayRowsTable(attachedDatabase, alias);
  }
}

class UsageDayRow extends DataClass implements Insertable<UsageDayRow> {
  final int localDay;
  final String providerId;
  final String modelId;
  final String purpose;
  final String assistantId;
  final String currency;
  final int requests;
  final int estimatedRequests;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;
  final int reasoningTokens;
  final int costMicros;
  final int speedTokens;
  final int speedMs;
  final int imageCount;
  final int videoCount;
  final double videoSeconds;
  const UsageDayRow({
    required this.localDay,
    required this.providerId,
    required this.modelId,
    required this.purpose,
    required this.assistantId,
    required this.currency,
    required this.requests,
    required this.estimatedRequests,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheWriteTokens,
    required this.reasoningTokens,
    required this.costMicros,
    required this.speedTokens,
    required this.speedMs,
    required this.imageCount,
    required this.videoCount,
    required this.videoSeconds,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['local_day'] = Variable<int>(localDay);
    map['provider_id'] = Variable<String>(providerId);
    map['model_id'] = Variable<String>(modelId);
    map['purpose'] = Variable<String>(purpose);
    map['assistant_id'] = Variable<String>(assistantId);
    map['currency'] = Variable<String>(currency);
    map['requests'] = Variable<int>(requests);
    map['estimated_requests'] = Variable<int>(estimatedRequests);
    map['input_tokens'] = Variable<int>(inputTokens);
    map['output_tokens'] = Variable<int>(outputTokens);
    map['cache_read_tokens'] = Variable<int>(cacheReadTokens);
    map['cache_write_tokens'] = Variable<int>(cacheWriteTokens);
    map['reasoning_tokens'] = Variable<int>(reasoningTokens);
    map['cost_micros'] = Variable<int>(costMicros);
    map['speed_tokens'] = Variable<int>(speedTokens);
    map['speed_ms'] = Variable<int>(speedMs);
    map['image_count'] = Variable<int>(imageCount);
    map['video_count'] = Variable<int>(videoCount);
    map['video_seconds'] = Variable<double>(videoSeconds);
    return map;
  }

  UsageDayRowsCompanion toCompanion(bool nullToAbsent) {
    return UsageDayRowsCompanion(
      localDay: Value(localDay),
      providerId: Value(providerId),
      modelId: Value(modelId),
      purpose: Value(purpose),
      assistantId: Value(assistantId),
      currency: Value(currency),
      requests: Value(requests),
      estimatedRequests: Value(estimatedRequests),
      inputTokens: Value(inputTokens),
      outputTokens: Value(outputTokens),
      cacheReadTokens: Value(cacheReadTokens),
      cacheWriteTokens: Value(cacheWriteTokens),
      reasoningTokens: Value(reasoningTokens),
      costMicros: Value(costMicros),
      speedTokens: Value(speedTokens),
      speedMs: Value(speedMs),
      imageCount: Value(imageCount),
      videoCount: Value(videoCount),
      videoSeconds: Value(videoSeconds),
    );
  }

  factory UsageDayRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UsageDayRow(
      localDay: serializer.fromJson<int>(json['localDay']),
      providerId: serializer.fromJson<String>(json['providerId']),
      modelId: serializer.fromJson<String>(json['modelId']),
      purpose: serializer.fromJson<String>(json['purpose']),
      assistantId: serializer.fromJson<String>(json['assistantId']),
      currency: serializer.fromJson<String>(json['currency']),
      requests: serializer.fromJson<int>(json['requests']),
      estimatedRequests: serializer.fromJson<int>(json['estimatedRequests']),
      inputTokens: serializer.fromJson<int>(json['inputTokens']),
      outputTokens: serializer.fromJson<int>(json['outputTokens']),
      cacheReadTokens: serializer.fromJson<int>(json['cacheReadTokens']),
      cacheWriteTokens: serializer.fromJson<int>(json['cacheWriteTokens']),
      reasoningTokens: serializer.fromJson<int>(json['reasoningTokens']),
      costMicros: serializer.fromJson<int>(json['costMicros']),
      speedTokens: serializer.fromJson<int>(json['speedTokens']),
      speedMs: serializer.fromJson<int>(json['speedMs']),
      imageCount: serializer.fromJson<int>(json['imageCount']),
      videoCount: serializer.fromJson<int>(json['videoCount']),
      videoSeconds: serializer.fromJson<double>(json['videoSeconds']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'localDay': serializer.toJson<int>(localDay),
      'providerId': serializer.toJson<String>(providerId),
      'modelId': serializer.toJson<String>(modelId),
      'purpose': serializer.toJson<String>(purpose),
      'assistantId': serializer.toJson<String>(assistantId),
      'currency': serializer.toJson<String>(currency),
      'requests': serializer.toJson<int>(requests),
      'estimatedRequests': serializer.toJson<int>(estimatedRequests),
      'inputTokens': serializer.toJson<int>(inputTokens),
      'outputTokens': serializer.toJson<int>(outputTokens),
      'cacheReadTokens': serializer.toJson<int>(cacheReadTokens),
      'cacheWriteTokens': serializer.toJson<int>(cacheWriteTokens),
      'reasoningTokens': serializer.toJson<int>(reasoningTokens),
      'costMicros': serializer.toJson<int>(costMicros),
      'speedTokens': serializer.toJson<int>(speedTokens),
      'speedMs': serializer.toJson<int>(speedMs),
      'imageCount': serializer.toJson<int>(imageCount),
      'videoCount': serializer.toJson<int>(videoCount),
      'videoSeconds': serializer.toJson<double>(videoSeconds),
    };
  }

  UsageDayRow copyWith({
    int? localDay,
    String? providerId,
    String? modelId,
    String? purpose,
    String? assistantId,
    String? currency,
    int? requests,
    int? estimatedRequests,
    int? inputTokens,
    int? outputTokens,
    int? cacheReadTokens,
    int? cacheWriteTokens,
    int? reasoningTokens,
    int? costMicros,
    int? speedTokens,
    int? speedMs,
    int? imageCount,
    int? videoCount,
    double? videoSeconds,
  }) => UsageDayRow(
    localDay: localDay ?? this.localDay,
    providerId: providerId ?? this.providerId,
    modelId: modelId ?? this.modelId,
    purpose: purpose ?? this.purpose,
    assistantId: assistantId ?? this.assistantId,
    currency: currency ?? this.currency,
    requests: requests ?? this.requests,
    estimatedRequests: estimatedRequests ?? this.estimatedRequests,
    inputTokens: inputTokens ?? this.inputTokens,
    outputTokens: outputTokens ?? this.outputTokens,
    cacheReadTokens: cacheReadTokens ?? this.cacheReadTokens,
    cacheWriteTokens: cacheWriteTokens ?? this.cacheWriteTokens,
    reasoningTokens: reasoningTokens ?? this.reasoningTokens,
    costMicros: costMicros ?? this.costMicros,
    speedTokens: speedTokens ?? this.speedTokens,
    speedMs: speedMs ?? this.speedMs,
    imageCount: imageCount ?? this.imageCount,
    videoCount: videoCount ?? this.videoCount,
    videoSeconds: videoSeconds ?? this.videoSeconds,
  );
  UsageDayRow copyWithCompanion(UsageDayRowsCompanion data) {
    return UsageDayRow(
      localDay: data.localDay.present ? data.localDay.value : this.localDay,
      providerId: data.providerId.present
          ? data.providerId.value
          : this.providerId,
      modelId: data.modelId.present ? data.modelId.value : this.modelId,
      purpose: data.purpose.present ? data.purpose.value : this.purpose,
      assistantId: data.assistantId.present
          ? data.assistantId.value
          : this.assistantId,
      currency: data.currency.present ? data.currency.value : this.currency,
      requests: data.requests.present ? data.requests.value : this.requests,
      estimatedRequests: data.estimatedRequests.present
          ? data.estimatedRequests.value
          : this.estimatedRequests,
      inputTokens: data.inputTokens.present
          ? data.inputTokens.value
          : this.inputTokens,
      outputTokens: data.outputTokens.present
          ? data.outputTokens.value
          : this.outputTokens,
      cacheReadTokens: data.cacheReadTokens.present
          ? data.cacheReadTokens.value
          : this.cacheReadTokens,
      cacheWriteTokens: data.cacheWriteTokens.present
          ? data.cacheWriteTokens.value
          : this.cacheWriteTokens,
      reasoningTokens: data.reasoningTokens.present
          ? data.reasoningTokens.value
          : this.reasoningTokens,
      costMicros: data.costMicros.present
          ? data.costMicros.value
          : this.costMicros,
      speedTokens: data.speedTokens.present
          ? data.speedTokens.value
          : this.speedTokens,
      speedMs: data.speedMs.present ? data.speedMs.value : this.speedMs,
      imageCount: data.imageCount.present
          ? data.imageCount.value
          : this.imageCount,
      videoCount: data.videoCount.present
          ? data.videoCount.value
          : this.videoCount,
      videoSeconds: data.videoSeconds.present
          ? data.videoSeconds.value
          : this.videoSeconds,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UsageDayRow(')
          ..write('localDay: $localDay, ')
          ..write('providerId: $providerId, ')
          ..write('modelId: $modelId, ')
          ..write('purpose: $purpose, ')
          ..write('assistantId: $assistantId, ')
          ..write('currency: $currency, ')
          ..write('requests: $requests, ')
          ..write('estimatedRequests: $estimatedRequests, ')
          ..write('inputTokens: $inputTokens, ')
          ..write('outputTokens: $outputTokens, ')
          ..write('cacheReadTokens: $cacheReadTokens, ')
          ..write('cacheWriteTokens: $cacheWriteTokens, ')
          ..write('reasoningTokens: $reasoningTokens, ')
          ..write('costMicros: $costMicros, ')
          ..write('speedTokens: $speedTokens, ')
          ..write('speedMs: $speedMs, ')
          ..write('imageCount: $imageCount, ')
          ..write('videoCount: $videoCount, ')
          ..write('videoSeconds: $videoSeconds')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    localDay,
    providerId,
    modelId,
    purpose,
    assistantId,
    currency,
    requests,
    estimatedRequests,
    inputTokens,
    outputTokens,
    cacheReadTokens,
    cacheWriteTokens,
    reasoningTokens,
    costMicros,
    speedTokens,
    speedMs,
    imageCount,
    videoCount,
    videoSeconds,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UsageDayRow &&
          other.localDay == this.localDay &&
          other.providerId == this.providerId &&
          other.modelId == this.modelId &&
          other.purpose == this.purpose &&
          other.assistantId == this.assistantId &&
          other.currency == this.currency &&
          other.requests == this.requests &&
          other.estimatedRequests == this.estimatedRequests &&
          other.inputTokens == this.inputTokens &&
          other.outputTokens == this.outputTokens &&
          other.cacheReadTokens == this.cacheReadTokens &&
          other.cacheWriteTokens == this.cacheWriteTokens &&
          other.reasoningTokens == this.reasoningTokens &&
          other.costMicros == this.costMicros &&
          other.speedTokens == this.speedTokens &&
          other.speedMs == this.speedMs &&
          other.imageCount == this.imageCount &&
          other.videoCount == this.videoCount &&
          other.videoSeconds == this.videoSeconds);
}

class UsageDayRowsCompanion extends UpdateCompanion<UsageDayRow> {
  final Value<int> localDay;
  final Value<String> providerId;
  final Value<String> modelId;
  final Value<String> purpose;
  final Value<String> assistantId;
  final Value<String> currency;
  final Value<int> requests;
  final Value<int> estimatedRequests;
  final Value<int> inputTokens;
  final Value<int> outputTokens;
  final Value<int> cacheReadTokens;
  final Value<int> cacheWriteTokens;
  final Value<int> reasoningTokens;
  final Value<int> costMicros;
  final Value<int> speedTokens;
  final Value<int> speedMs;
  final Value<int> imageCount;
  final Value<int> videoCount;
  final Value<double> videoSeconds;
  final Value<int> rowid;
  const UsageDayRowsCompanion({
    this.localDay = const Value.absent(),
    this.providerId = const Value.absent(),
    this.modelId = const Value.absent(),
    this.purpose = const Value.absent(),
    this.assistantId = const Value.absent(),
    this.currency = const Value.absent(),
    this.requests = const Value.absent(),
    this.estimatedRequests = const Value.absent(),
    this.inputTokens = const Value.absent(),
    this.outputTokens = const Value.absent(),
    this.cacheReadTokens = const Value.absent(),
    this.cacheWriteTokens = const Value.absent(),
    this.reasoningTokens = const Value.absent(),
    this.costMicros = const Value.absent(),
    this.speedTokens = const Value.absent(),
    this.speedMs = const Value.absent(),
    this.imageCount = const Value.absent(),
    this.videoCount = const Value.absent(),
    this.videoSeconds = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UsageDayRowsCompanion.insert({
    required int localDay,
    required String providerId,
    required String modelId,
    required String purpose,
    required String assistantId,
    required String currency,
    this.requests = const Value.absent(),
    this.estimatedRequests = const Value.absent(),
    this.inputTokens = const Value.absent(),
    this.outputTokens = const Value.absent(),
    this.cacheReadTokens = const Value.absent(),
    this.cacheWriteTokens = const Value.absent(),
    this.reasoningTokens = const Value.absent(),
    this.costMicros = const Value.absent(),
    this.speedTokens = const Value.absent(),
    this.speedMs = const Value.absent(),
    this.imageCount = const Value.absent(),
    this.videoCount = const Value.absent(),
    this.videoSeconds = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : localDay = Value(localDay),
       providerId = Value(providerId),
       modelId = Value(modelId),
       purpose = Value(purpose),
       assistantId = Value(assistantId),
       currency = Value(currency);
  static Insertable<UsageDayRow> custom({
    Expression<int>? localDay,
    Expression<String>? providerId,
    Expression<String>? modelId,
    Expression<String>? purpose,
    Expression<String>? assistantId,
    Expression<String>? currency,
    Expression<int>? requests,
    Expression<int>? estimatedRequests,
    Expression<int>? inputTokens,
    Expression<int>? outputTokens,
    Expression<int>? cacheReadTokens,
    Expression<int>? cacheWriteTokens,
    Expression<int>? reasoningTokens,
    Expression<int>? costMicros,
    Expression<int>? speedTokens,
    Expression<int>? speedMs,
    Expression<int>? imageCount,
    Expression<int>? videoCount,
    Expression<double>? videoSeconds,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (localDay != null) 'local_day': localDay,
      if (providerId != null) 'provider_id': providerId,
      if (modelId != null) 'model_id': modelId,
      if (purpose != null) 'purpose': purpose,
      if (assistantId != null) 'assistant_id': assistantId,
      if (currency != null) 'currency': currency,
      if (requests != null) 'requests': requests,
      if (estimatedRequests != null) 'estimated_requests': estimatedRequests,
      if (inputTokens != null) 'input_tokens': inputTokens,
      if (outputTokens != null) 'output_tokens': outputTokens,
      if (cacheReadTokens != null) 'cache_read_tokens': cacheReadTokens,
      if (cacheWriteTokens != null) 'cache_write_tokens': cacheWriteTokens,
      if (reasoningTokens != null) 'reasoning_tokens': reasoningTokens,
      if (costMicros != null) 'cost_micros': costMicros,
      if (speedTokens != null) 'speed_tokens': speedTokens,
      if (speedMs != null) 'speed_ms': speedMs,
      if (imageCount != null) 'image_count': imageCount,
      if (videoCount != null) 'video_count': videoCount,
      if (videoSeconds != null) 'video_seconds': videoSeconds,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UsageDayRowsCompanion copyWith({
    Value<int>? localDay,
    Value<String>? providerId,
    Value<String>? modelId,
    Value<String>? purpose,
    Value<String>? assistantId,
    Value<String>? currency,
    Value<int>? requests,
    Value<int>? estimatedRequests,
    Value<int>? inputTokens,
    Value<int>? outputTokens,
    Value<int>? cacheReadTokens,
    Value<int>? cacheWriteTokens,
    Value<int>? reasoningTokens,
    Value<int>? costMicros,
    Value<int>? speedTokens,
    Value<int>? speedMs,
    Value<int>? imageCount,
    Value<int>? videoCount,
    Value<double>? videoSeconds,
    Value<int>? rowid,
  }) {
    return UsageDayRowsCompanion(
      localDay: localDay ?? this.localDay,
      providerId: providerId ?? this.providerId,
      modelId: modelId ?? this.modelId,
      purpose: purpose ?? this.purpose,
      assistantId: assistantId ?? this.assistantId,
      currency: currency ?? this.currency,
      requests: requests ?? this.requests,
      estimatedRequests: estimatedRequests ?? this.estimatedRequests,
      inputTokens: inputTokens ?? this.inputTokens,
      outputTokens: outputTokens ?? this.outputTokens,
      cacheReadTokens: cacheReadTokens ?? this.cacheReadTokens,
      cacheWriteTokens: cacheWriteTokens ?? this.cacheWriteTokens,
      reasoningTokens: reasoningTokens ?? this.reasoningTokens,
      costMicros: costMicros ?? this.costMicros,
      speedTokens: speedTokens ?? this.speedTokens,
      speedMs: speedMs ?? this.speedMs,
      imageCount: imageCount ?? this.imageCount,
      videoCount: videoCount ?? this.videoCount,
      videoSeconds: videoSeconds ?? this.videoSeconds,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (localDay.present) {
      map['local_day'] = Variable<int>(localDay.value);
    }
    if (providerId.present) {
      map['provider_id'] = Variable<String>(providerId.value);
    }
    if (modelId.present) {
      map['model_id'] = Variable<String>(modelId.value);
    }
    if (purpose.present) {
      map['purpose'] = Variable<String>(purpose.value);
    }
    if (assistantId.present) {
      map['assistant_id'] = Variable<String>(assistantId.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (requests.present) {
      map['requests'] = Variable<int>(requests.value);
    }
    if (estimatedRequests.present) {
      map['estimated_requests'] = Variable<int>(estimatedRequests.value);
    }
    if (inputTokens.present) {
      map['input_tokens'] = Variable<int>(inputTokens.value);
    }
    if (outputTokens.present) {
      map['output_tokens'] = Variable<int>(outputTokens.value);
    }
    if (cacheReadTokens.present) {
      map['cache_read_tokens'] = Variable<int>(cacheReadTokens.value);
    }
    if (cacheWriteTokens.present) {
      map['cache_write_tokens'] = Variable<int>(cacheWriteTokens.value);
    }
    if (reasoningTokens.present) {
      map['reasoning_tokens'] = Variable<int>(reasoningTokens.value);
    }
    if (costMicros.present) {
      map['cost_micros'] = Variable<int>(costMicros.value);
    }
    if (speedTokens.present) {
      map['speed_tokens'] = Variable<int>(speedTokens.value);
    }
    if (speedMs.present) {
      map['speed_ms'] = Variable<int>(speedMs.value);
    }
    if (imageCount.present) {
      map['image_count'] = Variable<int>(imageCount.value);
    }
    if (videoCount.present) {
      map['video_count'] = Variable<int>(videoCount.value);
    }
    if (videoSeconds.present) {
      map['video_seconds'] = Variable<double>(videoSeconds.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UsageDayRowsCompanion(')
          ..write('localDay: $localDay, ')
          ..write('providerId: $providerId, ')
          ..write('modelId: $modelId, ')
          ..write('purpose: $purpose, ')
          ..write('assistantId: $assistantId, ')
          ..write('currency: $currency, ')
          ..write('requests: $requests, ')
          ..write('estimatedRequests: $estimatedRequests, ')
          ..write('inputTokens: $inputTokens, ')
          ..write('outputTokens: $outputTokens, ')
          ..write('cacheReadTokens: $cacheReadTokens, ')
          ..write('cacheWriteTokens: $cacheWriteTokens, ')
          ..write('reasoningTokens: $reasoningTokens, ')
          ..write('costMicros: $costMicros, ')
          ..write('speedTokens: $speedTokens, ')
          ..write('speedMs: $speedMs, ')
          ..write('imageCount: $imageCount, ')
          ..write('videoCount: $videoCount, ')
          ..write('videoSeconds: $videoSeconds, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final GenUiSurfaceSearch genUiSurfaceSearch = GenUiSurfaceSearch(this);
  late final $ConversationRowsTable conversationRows = $ConversationRowsTable(
    this,
  );
  late final $MessageRowsTable messageRows = $MessageRowsTable(this);
  late final $GenUiSurfaceStateRowsTable genUiSurfaceStateRows =
      $GenUiSurfaceStateRowsTable(this);
  late final Trigger genUiStateSearchInsert = Trigger(
    'CREATE TRIGGER gen_ui_state_search_insert AFTER INSERT ON gen_ui_surface_state_rows BEGIN INSERT INTO gen_ui_surface_search ("rowid", search_text) VALUES (new."rowid", new.search_text);END',
    'gen_ui_state_search_insert',
  );
  late final Trigger genUiStateSearchUpdate = Trigger(
    'CREATE TRIGGER gen_ui_state_search_update AFTER UPDATE OF search_text ON gen_ui_surface_state_rows WHEN old.search_text != new.search_text BEGIN DELETE FROM gen_ui_surface_search WHERE "rowid" = old."rowid";INSERT INTO gen_ui_surface_search ("rowid", search_text) VALUES (new."rowid", new.search_text);END',
    'gen_ui_state_search_update',
  );
  late final Trigger genUiStateSearchDelete = Trigger(
    'CREATE TRIGGER gen_ui_state_search_delete AFTER DELETE ON gen_ui_surface_state_rows BEGIN DELETE FROM gen_ui_surface_search WHERE "rowid" = old."rowid";END',
    'gen_ui_state_search_delete',
  );
  late final $ConversationMcpServerRowsTable conversationMcpServerRows =
      $ConversationMcpServerRowsTable(this);
  late final $ChatStorageMetaRowsTable chatStorageMetaRows =
      $ChatStorageMetaRowsTable(this);
  late final $MessagePartRowsTable messagePartRows = $MessagePartRowsTable(
    this,
  );
  late final $ProviderArtifactRowsTable providerArtifactRows =
      $ProviderArtifactRowsTable(this);
  late final $AssetRowsTable assetRows = $AssetRowsTable(this);
  late final $MessageAssetRowsTable messageAssetRows = $MessageAssetRowsTable(
    this,
  );
  late final $AssetGcRowsTable assetGcRows = $AssetGcRowsTable(this);
  late final $GcAuditRowsTable gcAuditRows = $GcAuditRowsTable(this);
  late final $AssetReferenceDirtyRowsTable assetReferenceDirtyRows =
      $AssetReferenceDirtyRowsTable(this);
  late final $GenerationRunRowsTable generationRunRows =
      $GenerationRunRowsTable(this);
  late final $AssistantRowsTable assistantRows = $AssistantRowsTable(this);
  late final $ProviderRowsTable providerRows = $ProviderRowsTable(this);
  late final $ProviderGroupRowsTable providerGroupRows =
      $ProviderGroupRowsTable(this);
  late final $McpServerRowsTable mcpServerRows = $McpServerRowsTable(this);
  late final $WorldBookRowsTable worldBookRows = $WorldBookRowsTable(this);
  late final $AssistantMemoryRowsTable assistantMemoryRows =
      $AssistantMemoryRowsTable(this);
  late final $QuickPhraseRowsTable quickPhraseRows = $QuickPhraseRowsTable(
    this,
  );
  late final $SearchServiceRowsTable searchServiceRows =
      $SearchServiceRowsTable(this);
  late final $TtsServiceRowsTable ttsServiceRows = $TtsServiceRowsTable(this);
  late final $InstructionInjectionRowsTable instructionInjectionRows =
      $InstructionInjectionRowsTable(this);
  late final $AssistantTagRowsTable assistantTagRows = $AssistantTagRowsTable(
    this,
  );
  late final $PreferenceRowsTable preferenceRows = $PreferenceRowsTable(this);
  late final $MemoryEntryRowsTable memoryEntryRows = $MemoryEntryRowsTable(
    this,
  );
  late final $UserProfileFieldRowsTable userProfileFieldRows =
      $UserProfileFieldRowsTable(this);
  late final $MessagePromptRowsTable messagePromptRows =
      $MessagePromptRowsTable(this);
  late final $TombstoneRowsTable tombstoneRows = $TombstoneRowsTable(this);
  late final $ExtensionEntityRowsTable extensionEntityRows =
      $ExtensionEntityRowsTable(this);
  late final $GenerationTopicRowsTable generationTopicRows =
      $GenerationTopicRowsTable(this);
  late final $GenerationBatchRowsTable generationBatchRows =
      $GenerationBatchRowsTable(this);
  late final $GenerationItemRowsTable generationItemRows =
      $GenerationItemRowsTable(this);
  late final $UsageEventRowsTable usageEventRows = $UsageEventRowsTable(this);
  late final $UsageDayRowsTable usageDayRows = $UsageDayRowsTable(this);
  late final Index idxConversationsUpdatedAt = Index(
    'idx_conversations_updated_at',
    'CREATE INDEX idx_conversations_updated_at ON conversation_rows (updated_at DESC, id ASC)',
  );
  late final Index idxConversationsAssistant = Index(
    'idx_conversations_assistant',
    'CREATE INDEX idx_conversations_assistant ON conversation_rows (assistant_id)',
  );
  late final Index idxMessagesConversationOrder = Index(
    'idx_messages_conversation_order',
    'CREATE INDEX idx_messages_conversation_order ON message_rows (conversation_id, message_order, id)',
  );
  late final Index idxMessagesConversationTimestamp = Index(
    'idx_messages_conversation_timestamp',
    'CREATE INDEX idx_messages_conversation_timestamp ON message_rows (conversation_id, timestamp, id)',
  );
  late final Index idxMessagesTimestamp = Index(
    'idx_messages_timestamp',
    'CREATE INDEX idx_messages_timestamp ON message_rows (timestamp)',
  );
  late final Index idxMessagesGroup = Index(
    'idx_messages_group',
    'CREATE INDEX idx_messages_group ON message_rows (conversation_id, group_id, version, id)',
  );
  late final Index idxMessageRowsStreaming = Index(
    'idx_message_rows_streaming',
    'CREATE INDEX idx_message_rows_streaming ON message_rows (id) WHERE is_streaming = 1',
  );
  late final Index idxMessagePartsRevisionOrdinal = Index(
    'idx_message_parts_revision_ordinal',
    'CREATE INDEX idx_message_parts_revision_ordinal ON message_part_rows (conversation_id, revision_id, ordinal)',
  );
  late final Index idxProviderArtifactsRevisionKind = Index(
    'idx_provider_artifacts_revision_kind',
    'CREATE INDEX idx_provider_artifacts_revision_kind ON provider_artifact_rows (conversation_id, revision_id, kind)',
  );
  late final Index idxMessageAssetsAsset = Index(
    'idx_message_assets_asset',
    'CREATE INDEX idx_message_assets_asset ON message_asset_rows (asset_id, revision_id)',
  );
  late final Index idxGenerationRunsActiveTarget = Index(
    'idx_generation_runs_active_target',
    'CREATE UNIQUE INDEX idx_generation_runs_active_target ON generation_run_rows (conversation_id, target_revision_id) WHERE state IN (\'preparing\', \'requesting\', \'streaming\', \'waiting_tool\')',
  );
  late final Index idxGenerationRunsStateUpdated = Index(
    'idx_generation_runs_state_updated',
    'CREATE INDEX idx_generation_runs_state_updated ON generation_run_rows (state, updated_at, id)',
  );
  late final Index idxTimelineGenerationTarget = Index(
    'idx_timeline_generation_target',
    'CREATE INDEX idx_timeline_generation_target ON generation_run_rows (target_revision_id)',
  );
  late final Index idxAssistantMemoriesAssistant = Index(
    'idx_assistant_memories_assistant',
    'CREATE INDEX idx_assistant_memories_assistant ON assistant_memory_rows (assistant_id, id)',
  );
  late final Index idxMemoryEntriesVisible = Index(
    'idx_memory_entries_visible',
    'CREATE INDEX idx_memory_entries_visible ON memory_entry_rows (status, type, scope, assistant_id)',
  );
  late final Index idxMemoryEntriesRecent = Index(
    'idx_memory_entries_recent',
    'CREATE INDEX idx_memory_entries_recent ON memory_entry_rows (status, type, entry_updated_at, id)',
  );
  late final Index idxMemoryEntriesDedupe = Index(
    'idx_memory_entries_dedupe',
    'CREATE INDEX idx_memory_entries_dedupe ON memory_entry_rows (scope, assistant_id, type, content_normalized)',
  );
  late final Index idxMessagePromptsConversationSnapshot = Index(
    'idx_message_prompts_conversation_snapshot',
    'CREATE INDEX idx_message_prompts_conversation_snapshot ON message_prompt_rows (conversation_id, carries_memory_snapshot)',
  );
  late final Index idxExtensionEntitiesKindOrder = Index(
    'idx_extension_entities_kind_order',
    'CREATE INDEX idx_extension_entities_kind_order ON extension_entity_rows (kind, sort_order)',
  );
  late final Index idxGenerationTopicsUpdated = Index(
    'idx_generation_topics_updated',
    'CREATE INDEX idx_generation_topics_updated ON generation_topic_rows (updated_at)',
  );
  late final Index idxGenerationBatchesTopicCreated = Index(
    'idx_generation_batches_topic_created',
    'CREATE INDEX idx_generation_batches_topic_created ON generation_batch_rows (topic_id, created_at)',
  );
  late final Index idxGenerationBatchesCreated = Index(
    'idx_generation_batches_created',
    'CREATE INDEX idx_generation_batches_created ON generation_batch_rows (created_at)',
  );
  late final Index idxGenerationBatchesStatus = Index(
    'idx_generation_batches_status',
    'CREATE INDEX idx_generation_batches_status ON generation_batch_rows (status)',
  );
  late final Index idxGenerationItemsBatchOrdinal = Index(
    'idx_generation_items_batch_ordinal',
    'CREATE UNIQUE INDEX idx_generation_items_batch_ordinal ON generation_item_rows (batch_id, ordinal)',
  );
  late final Index idxGenerationItemsFavorite = Index(
    'idx_generation_items_favorite',
    'CREATE INDEX idx_generation_items_favorite ON generation_item_rows (favorite)',
  );
  late final Index idxGenerationItemsModeCreated = Index(
    'idx_generation_items_mode_created',
    'CREATE INDEX idx_generation_items_mode_created ON generation_item_rows (mode, created_at)',
  );
  late final Index idxUsageEventsDay = Index(
    'idx_usage_events_day',
    'CREATE INDEX idx_usage_events_day ON usage_event_rows (local_day)',
  );
  late final Index idxUsageMediaRequest = Index(
    'idx_usage_media_request',
    'CREATE UNIQUE INDEX idx_usage_media_request ON usage_event_rows (media_request_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    genUiSurfaceSearch,
    conversationRows,
    messageRows,
    genUiSurfaceStateRows,
    genUiStateSearchInsert,
    genUiStateSearchUpdate,
    genUiStateSearchDelete,
    conversationMcpServerRows,
    chatStorageMetaRows,
    messagePartRows,
    providerArtifactRows,
    assetRows,
    messageAssetRows,
    assetGcRows,
    gcAuditRows,
    assetReferenceDirtyRows,
    generationRunRows,
    assistantRows,
    providerRows,
    providerGroupRows,
    mcpServerRows,
    worldBookRows,
    assistantMemoryRows,
    quickPhraseRows,
    searchServiceRows,
    ttsServiceRows,
    instructionInjectionRows,
    assistantTagRows,
    preferenceRows,
    memoryEntryRows,
    userProfileFieldRows,
    messagePromptRows,
    tombstoneRows,
    extensionEntityRows,
    generationTopicRows,
    generationBatchRows,
    generationItemRows,
    usageEventRows,
    usageDayRows,
    idxConversationsUpdatedAt,
    idxConversationsAssistant,
    idxMessagesConversationOrder,
    idxMessagesConversationTimestamp,
    idxMessagesTimestamp,
    idxMessagesGroup,
    idxMessageRowsStreaming,
    idxMessagePartsRevisionOrdinal,
    idxProviderArtifactsRevisionKind,
    idxMessageAssetsAsset,
    idxGenerationRunsActiveTarget,
    idxGenerationRunsStateUpdated,
    idxTimelineGenerationTarget,
    idxAssistantMemoriesAssistant,
    idxMemoryEntriesVisible,
    idxMemoryEntriesRecent,
    idxMemoryEntriesDedupe,
    idxMessagePromptsConversationSnapshot,
    idxExtensionEntitiesKindOrder,
    idxGenerationTopicsUpdated,
    idxGenerationBatchesTopicCreated,
    idxGenerationBatchesCreated,
    idxGenerationBatchesStatus,
    idxGenerationItemsBatchOrdinal,
    idxGenerationItemsFavorite,
    idxGenerationItemsModeCreated,
    idxUsageEventsDay,
    idxUsageMediaRequest,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'conversation_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('message_rows', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'message_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [
        TableUpdate('gen_ui_surface_state_rows', kind: UpdateKind.delete),
      ],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'gen_ui_surface_state_rows',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [TableUpdate('gen_ui_surface_search', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'gen_ui_surface_state_rows',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [
        TableUpdate('gen_ui_surface_search', kind: UpdateKind.delete),
        TableUpdate('gen_ui_surface_search', kind: UpdateKind.insert),
      ],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'gen_ui_surface_state_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('gen_ui_surface_search', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'conversation_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [
        TableUpdate('conversation_mcp_server_rows', kind: UpdateKind.delete),
      ],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'message_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('message_asset_rows', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'asset_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('message_asset_rows', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'asset_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('asset_gc_rows', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'message_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [
        TableUpdate('asset_reference_dirty_rows', kind: UpdateKind.delete),
      ],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'conversation_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('generation_run_rows', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'generation_topic_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('generation_batch_rows', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'generation_batch_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('generation_item_rows', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $GenUiSurfaceSearchCreateCompanionBuilder =
    GenUiSurfaceSearchCompanion Function({
      required String searchText,
      Value<int> rowid,
    });
typedef $GenUiSurfaceSearchUpdateCompanionBuilder =
    GenUiSurfaceSearchCompanion Function({
      Value<String> searchText,
      Value<int> rowid,
    });

class $GenUiSurfaceSearchFilterComposer
    extends Composer<_$AppDatabase, GenUiSurfaceSearch> {
  $GenUiSurfaceSearchFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => ColumnFilters(column),
  );
}

class $GenUiSurfaceSearchOrderingComposer
    extends Composer<_$AppDatabase, GenUiSurfaceSearch> {
  $GenUiSurfaceSearchOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => ColumnOrderings(column),
  );
}

class $GenUiSurfaceSearchAnnotationComposer
    extends Composer<_$AppDatabase, GenUiSurfaceSearch> {
  $GenUiSurfaceSearchAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => column,
  );
}

class $GenUiSurfaceSearchTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          GenUiSurfaceSearch,
          GenUiSurfaceSearchData,
          $GenUiSurfaceSearchFilterComposer,
          $GenUiSurfaceSearchOrderingComposer,
          $GenUiSurfaceSearchAnnotationComposer,
          $GenUiSurfaceSearchCreateCompanionBuilder,
          $GenUiSurfaceSearchUpdateCompanionBuilder,
          (
            GenUiSurfaceSearchData,
            BaseReferences<
              _$AppDatabase,
              GenUiSurfaceSearch,
              GenUiSurfaceSearchData
            >,
          ),
          GenUiSurfaceSearchData,
          PrefetchHooks Function()
        > {
  $GenUiSurfaceSearchTableManager(_$AppDatabase db, GenUiSurfaceSearch table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $GenUiSurfaceSearchFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $GenUiSurfaceSearchOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $GenUiSurfaceSearchAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> searchText = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GenUiSurfaceSearchCompanion(
                searchText: searchText,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String searchText,
                Value<int> rowid = const Value.absent(),
              }) => GenUiSurfaceSearchCompanion.insert(
                searchText: searchText,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<GenUiSurfaceSearch, GenUiSurfaceSearchData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    GenUiSurfaceSearch,
                    GenUiSurfaceSearchData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $GenUiSurfaceSearchProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      GenUiSurfaceSearch,
      GenUiSurfaceSearchData,
      $GenUiSurfaceSearchFilterComposer,
      $GenUiSurfaceSearchOrderingComposer,
      $GenUiSurfaceSearchAnnotationComposer,
      $GenUiSurfaceSearchCreateCompanionBuilder,
      $GenUiSurfaceSearchUpdateCompanionBuilder,
      (
        GenUiSurfaceSearchData,
        BaseReferences<
          _$AppDatabase,
          GenUiSurfaceSearch,
          GenUiSurfaceSearchData
        >,
      ),
      GenUiSurfaceSearchData,
      PrefetchHooks Function()
    >;
typedef $$ConversationRowsTableCreateCompanionBuilder =
    ConversationRowsCompanion Function({
      required String id,
      required String title,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<bool> isPinned,
      Value<String?> assistantId,
      Value<int> truncateIndex,
      Value<String> versionSelectionsJson,
      Value<String?> summary,
      Value<int> lastSummarizedMessageCount,
      Value<String> chatSuggestionsJson,
      Value<String?> injectedMemoryHash,
      Value<int> lastMemoryExtractedOrder,
      Value<String?> chatModelProvider,
      Value<String?> chatModelId,
      Value<String> extrasJson,
      Value<int> rowid,
    });
typedef $$ConversationRowsTableUpdateCompanionBuilder =
    ConversationRowsCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<bool> isPinned,
      Value<String?> assistantId,
      Value<int> truncateIndex,
      Value<String> versionSelectionsJson,
      Value<String?> summary,
      Value<int> lastSummarizedMessageCount,
      Value<String> chatSuggestionsJson,
      Value<String?> injectedMemoryHash,
      Value<int> lastMemoryExtractedOrder,
      Value<String?> chatModelProvider,
      Value<String?> chatModelId,
      Value<String> extrasJson,
      Value<int> rowid,
    });

final class $$ConversationRowsTableReferences
    extends
        BaseReferences<_$AppDatabase, $ConversationRowsTable, ConversationRow> {
  $$ConversationRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$MessageRowsTable, List<MessageRow>>
  _messageRowsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.messageRows,
    aliasName: 'conversation_rows__id__message_rows__conversation_id',
  );

  $$MessageRowsTableProcessedTableManager get messageRowsRefs {
    final manager = $$MessageRowsTableTableManager(
      $_db,
      $_db.messageRows,
    ).filter((f) => f.conversationId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_messageRowsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $ConversationMcpServerRowsTable,
    List<ConversationMcpServerRow>
  >
  _conversationMcpServerRowsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.conversationMcpServerRows,
    aliasName:
        'conversation_rows__id__conversation_mcp_server_rows__conversation_id',
  );

  $$ConversationMcpServerRowsTableProcessedTableManager
  get conversationMcpServerRowsRefs {
    final manager = $$ConversationMcpServerRowsTableTableManager(
      $_db,
      $_db.conversationMcpServerRows,
    ).filter((f) => f.conversationId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _conversationMcpServerRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$GenerationRunRowsTable, List<GenerationRunRow>>
  _generationRunRowsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.generationRunRows,
        aliasName:
            'conversation_rows__id__generation_run_rows__conversation_id',
      );

  $$GenerationRunRowsTableProcessedTableManager get generationRunRowsRefs {
    final manager = $$GenerationRunRowsTableTableManager(
      $_db,
      $_db.generationRunRows,
    ).filter((f) => f.conversationId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _generationRunRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ConversationRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ConversationRowsTable> {
  $$ConversationRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<bool> get isPinned => $composableBuilder(
    column: $table.isPinned,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get truncateIndex => $composableBuilder(
    column: $table.truncateIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get versionSelectionsJson => $composableBuilder(
    column: $table.versionSelectionsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSummarizedMessageCount => $composableBuilder(
    column: $table.lastSummarizedMessageCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chatSuggestionsJson => $composableBuilder(
    column: $table.chatSuggestionsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get injectedMemoryHash => $composableBuilder(
    column: $table.injectedMemoryHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastMemoryExtractedOrder => $composableBuilder(
    column: $table.lastMemoryExtractedOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chatModelProvider => $composableBuilder(
    column: $table.chatModelProvider,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chatModelId => $composableBuilder(
    column: $table.chatModelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> messageRowsRefs(
    Expression<bool> Function($$MessageRowsTableFilterComposer f) f,
  ) {
    final $$MessageRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.conversationId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableFilterComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> conversationMcpServerRowsRefs(
    Expression<bool> Function($$ConversationMcpServerRowsTableFilterComposer f)
    f,
  ) {
    final $$ConversationMcpServerRowsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.conversationMcpServerRows,
          getReferencedColumn: (t) => t.conversationId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ConversationMcpServerRowsTableFilterComposer(
                $db: $db,
                $table: $db.conversationMcpServerRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<bool> generationRunRowsRefs(
    Expression<bool> Function($$GenerationRunRowsTableFilterComposer f) f,
  ) {
    final $$GenerationRunRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.generationRunRows,
      getReferencedColumn: (t) => t.conversationId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$GenerationRunRowsTableFilterComposer(
            $db: $db,
            $table: $db.generationRunRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ConversationRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ConversationRowsTable> {
  $$ConversationRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPinned => $composableBuilder(
    column: $table.isPinned,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get truncateIndex => $composableBuilder(
    column: $table.truncateIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get versionSelectionsJson => $composableBuilder(
    column: $table.versionSelectionsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSummarizedMessageCount => $composableBuilder(
    column: $table.lastSummarizedMessageCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chatSuggestionsJson => $composableBuilder(
    column: $table.chatSuggestionsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get injectedMemoryHash => $composableBuilder(
    column: $table.injectedMemoryHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastMemoryExtractedOrder => $composableBuilder(
    column: $table.lastMemoryExtractedOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chatModelProvider => $composableBuilder(
    column: $table.chatModelProvider,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chatModelId => $composableBuilder(
    column: $table.chatModelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ConversationRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ConversationRowsTable> {
  $$ConversationRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isPinned =>
      $composableBuilder(column: $table.isPinned, builder: (column) => column);

  GeneratedColumn<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get truncateIndex => $composableBuilder(
    column: $table.truncateIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get versionSelectionsJson => $composableBuilder(
    column: $table.versionSelectionsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<int> get lastSummarizedMessageCount => $composableBuilder(
    column: $table.lastSummarizedMessageCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chatSuggestionsJson => $composableBuilder(
    column: $table.chatSuggestionsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get injectedMemoryHash => $composableBuilder(
    column: $table.injectedMemoryHash,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastMemoryExtractedOrder => $composableBuilder(
    column: $table.lastMemoryExtractedOrder,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chatModelProvider => $composableBuilder(
    column: $table.chatModelProvider,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chatModelId => $composableBuilder(
    column: $table.chatModelId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => column,
  );

  Expression<T> messageRowsRefs<T extends Object>(
    Expression<T> Function($$MessageRowsTableAnnotationComposer a) f,
  ) {
    final $$MessageRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.conversationId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> conversationMcpServerRowsRefs<T extends Object>(
    Expression<T> Function($$ConversationMcpServerRowsTableAnnotationComposer a)
    f,
  ) {
    final $$ConversationMcpServerRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.conversationMcpServerRows,
          getReferencedColumn: (t) => t.conversationId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ConversationMcpServerRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.conversationMcpServerRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> generationRunRowsRefs<T extends Object>(
    Expression<T> Function($$GenerationRunRowsTableAnnotationComposer a) f,
  ) {
    final $$GenerationRunRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.generationRunRows,
          getReferencedColumn: (t) => t.conversationId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenerationRunRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.generationRunRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$ConversationRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ConversationRowsTable,
          ConversationRow,
          $$ConversationRowsTableFilterComposer,
          $$ConversationRowsTableOrderingComposer,
          $$ConversationRowsTableAnnotationComposer,
          $$ConversationRowsTableCreateCompanionBuilder,
          $$ConversationRowsTableUpdateCompanionBuilder,
          (ConversationRow, $$ConversationRowsTableReferences),
          ConversationRow,
          PrefetchHooks Function({
            bool messageRowsRefs,
            bool conversationMcpServerRowsRefs,
            bool generationRunRowsRefs,
          })
        > {
  $$ConversationRowsTableTableManager(
    _$AppDatabase db,
    $ConversationRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ConversationRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ConversationRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ConversationRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<bool> isPinned = const Value.absent(),
                Value<String?> assistantId = const Value.absent(),
                Value<int> truncateIndex = const Value.absent(),
                Value<String> versionSelectionsJson = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<int> lastSummarizedMessageCount = const Value.absent(),
                Value<String> chatSuggestionsJson = const Value.absent(),
                Value<String?> injectedMemoryHash = const Value.absent(),
                Value<int> lastMemoryExtractedOrder = const Value.absent(),
                Value<String?> chatModelProvider = const Value.absent(),
                Value<String?> chatModelId = const Value.absent(),
                Value<String> extrasJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConversationRowsCompanion(
                id: id,
                title: title,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isPinned: isPinned,
                assistantId: assistantId,
                truncateIndex: truncateIndex,
                versionSelectionsJson: versionSelectionsJson,
                summary: summary,
                lastSummarizedMessageCount: lastSummarizedMessageCount,
                chatSuggestionsJson: chatSuggestionsJson,
                injectedMemoryHash: injectedMemoryHash,
                lastMemoryExtractedOrder: lastMemoryExtractedOrder,
                chatModelProvider: chatModelProvider,
                chatModelId: chatModelId,
                extrasJson: extrasJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<bool> isPinned = const Value.absent(),
                Value<String?> assistantId = const Value.absent(),
                Value<int> truncateIndex = const Value.absent(),
                Value<String> versionSelectionsJson = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<int> lastSummarizedMessageCount = const Value.absent(),
                Value<String> chatSuggestionsJson = const Value.absent(),
                Value<String?> injectedMemoryHash = const Value.absent(),
                Value<int> lastMemoryExtractedOrder = const Value.absent(),
                Value<String?> chatModelProvider = const Value.absent(),
                Value<String?> chatModelId = const Value.absent(),
                Value<String> extrasJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConversationRowsCompanion.insert(
                id: id,
                title: title,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isPinned: isPinned,
                assistantId: assistantId,
                truncateIndex: truncateIndex,
                versionSelectionsJson: versionSelectionsJson,
                summary: summary,
                lastSummarizedMessageCount: lastSummarizedMessageCount,
                chatSuggestionsJson: chatSuggestionsJson,
                injectedMemoryHash: injectedMemoryHash,
                lastMemoryExtractedOrder: lastMemoryExtractedOrder,
                chatModelProvider: chatModelProvider,
                chatModelId: chatModelId,
                extrasJson: extrasJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ConversationRowsTable, ConversationRow>(table),
                  $$ConversationRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                messageRowsRefs = false,
                conversationMcpServerRowsRefs = false,
                generationRunRowsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (messageRowsRefs) db.messageRows,
                    if (conversationMcpServerRowsRefs)
                      db.conversationMcpServerRows,
                    if (generationRunRowsRefs) db.generationRunRows,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (messageRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConversationRow,
                          $ConversationRowsTable,
                          MessageRow,
                          $MessageRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConversationRowsTableReferences
                              ._messageRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConversationRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).messageRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'conversation_id',
                          typedResults: items,
                        ),
                      if (conversationMcpServerRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConversationRow,
                          $ConversationRowsTable,
                          ConversationMcpServerRow,
                          $ConversationMcpServerRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConversationRowsTableReferences
                              ._conversationMcpServerRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConversationRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).conversationMcpServerRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'conversation_id',
                          typedResults: items,
                        ),
                      if (generationRunRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          ConversationRow,
                          $ConversationRowsTable,
                          GenerationRunRow,
                          $GenerationRunRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ConversationRowsTableReferences
                              ._generationRunRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConversationRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).generationRunRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'conversation_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ConversationRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ConversationRowsTable,
      ConversationRow,
      $$ConversationRowsTableFilterComposer,
      $$ConversationRowsTableOrderingComposer,
      $$ConversationRowsTableAnnotationComposer,
      $$ConversationRowsTableCreateCompanionBuilder,
      $$ConversationRowsTableUpdateCompanionBuilder,
      (ConversationRow, $$ConversationRowsTableReferences),
      ConversationRow,
      PrefetchHooks Function({
        bool messageRowsRefs,
        bool conversationMcpServerRowsRefs,
        bool generationRunRowsRefs,
      })
    >;
typedef $$MessageRowsTableCreateCompanionBuilder =
    MessageRowsCompanion Function({
      required String id,
      required String conversationId,
      required String role,
      required DateTime timestamp,
      Value<String?> modelId,
      Value<String?> providerId,
      Value<int?> totalTokens,
      Value<bool> isStreaming,
      Value<DateTime?> reasoningStartAt,
      Value<DateTime?> reasoningFinishedAt,
      Value<String?> translation,
      Value<String?> reasoningSegmentsJson,
      Value<String?> groupId,
      Value<int> version,
      Value<int?> promptTokens,
      Value<int?> completionTokens,
      Value<int?> cachedTokens,
      Value<int?> durationMs,
      required int messageOrder,
      Value<DateTime?> updatedAt,
      Value<String?> senderId,
      Value<String> extrasJson,
      Value<int> rowid,
    });
typedef $$MessageRowsTableUpdateCompanionBuilder =
    MessageRowsCompanion Function({
      Value<String> id,
      Value<String> conversationId,
      Value<String> role,
      Value<DateTime> timestamp,
      Value<String?> modelId,
      Value<String?> providerId,
      Value<int?> totalTokens,
      Value<bool> isStreaming,
      Value<DateTime?> reasoningStartAt,
      Value<DateTime?> reasoningFinishedAt,
      Value<String?> translation,
      Value<String?> reasoningSegmentsJson,
      Value<String?> groupId,
      Value<int> version,
      Value<int?> promptTokens,
      Value<int?> completionTokens,
      Value<int?> cachedTokens,
      Value<int?> durationMs,
      Value<int> messageOrder,
      Value<DateTime?> updatedAt,
      Value<String?> senderId,
      Value<String> extrasJson,
      Value<int> rowid,
    });

final class $$MessageRowsTableReferences
    extends BaseReferences<_$AppDatabase, $MessageRowsTable, MessageRow> {
  $$MessageRowsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ConversationRowsTable _conversationIdTable(_$AppDatabase db) => db
      .conversationRows
      .createAlias('message_rows__conversation_id__conversation_rows__id');

  $$ConversationRowsTableProcessedTableManager get conversationId {
    final $_column = $_itemColumn<String>('conversation_id')!;

    final manager = $$ConversationRowsTableTableManager(
      $_db,
      $_db.conversationRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_conversationIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    $GenUiSurfaceStateRowsTable,
    List<GenUiSurfaceStateRow>
  >
  _genUiSurfaceStateRowsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.genUiSurfaceStateRows,
        aliasName: 'message_rows__id__gen_ui_surface_state_rows__revision_id',
      );

  $$GenUiSurfaceStateRowsTableProcessedTableManager
  get genUiSurfaceStateRowsRefs {
    final manager = $$GenUiSurfaceStateRowsTableTableManager(
      $_db,
      $_db.genUiSurfaceStateRows,
    ).filter((f) => f.revisionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _genUiSurfaceStateRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$MessageAssetRowsTable, List<MessageAssetRow>>
  _messageAssetRowsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.messageAssetRows,
    aliasName: 'message_rows__id__message_asset_rows__revision_id',
  );

  $$MessageAssetRowsTableProcessedTableManager get messageAssetRowsRefs {
    final manager = $$MessageAssetRowsTableTableManager(
      $_db,
      $_db.messageAssetRows,
    ).filter((f) => f.revisionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _messageAssetRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $AssetReferenceDirtyRowsTable,
    List<AssetReferenceDirtyRow>
  >
  _assetReferenceDirtyRowsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.assetReferenceDirtyRows,
        aliasName: 'message_rows__id__asset_reference_dirty_rows__revision_id',
      );

  $$AssetReferenceDirtyRowsTableProcessedTableManager
  get assetReferenceDirtyRowsRefs {
    final manager = $$AssetReferenceDirtyRowsTableTableManager(
      $_db,
      $_db.assetReferenceDirtyRows,
    ).filter((f) => f.revisionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _assetReferenceDirtyRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MessageRowsTableFilterComposer
    extends Composer<_$AppDatabase, $MessageRowsTable> {
  $$MessageRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get timestamp =>
      $composableBuilder(
        column: $table.timestamp,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalTokens => $composableBuilder(
    column: $table.totalTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isStreaming => $composableBuilder(
    column: $table.isStreaming,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime?, DateTime, int>
  get reasoningStartAt => $composableBuilder(
    column: $table.reasoningStartAt,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime?, DateTime, int>
  get reasoningFinishedAt => $composableBuilder(
    column: $table.reasoningFinishedAt,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reasoningSegmentsJson => $composableBuilder(
    column: $table.reasoningSegmentsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get promptTokens => $composableBuilder(
    column: $table.promptTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get completionTokens => $composableBuilder(
    column: $table.completionTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cachedTokens => $composableBuilder(
    column: $table.cachedTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get messageOrder => $composableBuilder(
    column: $table.messageOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime?, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get senderId => $composableBuilder(
    column: $table.senderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => ColumnFilters(column),
  );

  $$ConversationRowsTableFilterComposer get conversationId {
    final $$ConversationRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableFilterComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> genUiSurfaceStateRowsRefs(
    Expression<bool> Function($$GenUiSurfaceStateRowsTableFilterComposer f) f,
  ) {
    final $$GenUiSurfaceStateRowsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.genUiSurfaceStateRows,
          getReferencedColumn: (t) => t.revisionId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenUiSurfaceStateRowsTableFilterComposer(
                $db: $db,
                $table: $db.genUiSurfaceStateRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<bool> messageAssetRowsRefs(
    Expression<bool> Function($$MessageAssetRowsTableFilterComposer f) f,
  ) {
    final $$MessageAssetRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.messageAssetRows,
      getReferencedColumn: (t) => t.revisionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageAssetRowsTableFilterComposer(
            $db: $db,
            $table: $db.messageAssetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> assetReferenceDirtyRowsRefs(
    Expression<bool> Function($$AssetReferenceDirtyRowsTableFilterComposer f) f,
  ) {
    final $$AssetReferenceDirtyRowsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.assetReferenceDirtyRows,
          getReferencedColumn: (t) => t.revisionId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$AssetReferenceDirtyRowsTableFilterComposer(
                $db: $db,
                $table: $db.assetReferenceDirtyRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$MessageRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $MessageRowsTable> {
  $$MessageRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get timestamp => $composableBuilder(
    column: $table.timestamp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalTokens => $composableBuilder(
    column: $table.totalTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isStreaming => $composableBuilder(
    column: $table.isStreaming,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reasoningStartAt => $composableBuilder(
    column: $table.reasoningStartAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reasoningFinishedAt => $composableBuilder(
    column: $table.reasoningFinishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reasoningSegmentsJson => $composableBuilder(
    column: $table.reasoningSegmentsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get promptTokens => $composableBuilder(
    column: $table.promptTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get completionTokens => $composableBuilder(
    column: $table.completionTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cachedTokens => $composableBuilder(
    column: $table.cachedTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get messageOrder => $composableBuilder(
    column: $table.messageOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get senderId => $composableBuilder(
    column: $table.senderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => ColumnOrderings(column),
  );

  $$ConversationRowsTableOrderingComposer get conversationId {
    final $$ConversationRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableOrderingComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MessageRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MessageRowsTable> {
  $$MessageRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get timestamp =>
      $composableBuilder(column: $table.timestamp, builder: (column) => column);

  GeneratedColumn<String> get modelId =>
      $composableBuilder(column: $table.modelId, builder: (column) => column);

  GeneratedColumn<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalTokens => $composableBuilder(
    column: $table.totalTokens,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isStreaming => $composableBuilder(
    column: $table.isStreaming,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DateTime?, int> get reasoningStartAt =>
      $composableBuilder(
        column: $table.reasoningStartAt,
        builder: (column) => column,
      );

  GeneratedColumnWithTypeConverter<DateTime?, int> get reasoningFinishedAt =>
      $composableBuilder(
        column: $table.reasoningFinishedAt,
        builder: (column) => column,
      );

  GeneratedColumn<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get reasoningSegmentsJson => $composableBuilder(
    column: $table.reasoningSegmentsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get groupId =>
      $composableBuilder(column: $table.groupId, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<int> get promptTokens => $composableBuilder(
    column: $table.promptTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get completionTokens => $composableBuilder(
    column: $table.completionTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cachedTokens => $composableBuilder(
    column: $table.cachedTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get messageOrder => $composableBuilder(
    column: $table.messageOrder,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DateTime?, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get senderId =>
      $composableBuilder(column: $table.senderId, builder: (column) => column);

  GeneratedColumn<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => column,
  );

  $$ConversationRowsTableAnnotationComposer get conversationId {
    final $$ConversationRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> genUiSurfaceStateRowsRefs<T extends Object>(
    Expression<T> Function($$GenUiSurfaceStateRowsTableAnnotationComposer a) f,
  ) {
    final $$GenUiSurfaceStateRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.genUiSurfaceStateRows,
          getReferencedColumn: (t) => t.revisionId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenUiSurfaceStateRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.genUiSurfaceStateRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> messageAssetRowsRefs<T extends Object>(
    Expression<T> Function($$MessageAssetRowsTableAnnotationComposer a) f,
  ) {
    final $$MessageAssetRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.messageAssetRows,
      getReferencedColumn: (t) => t.revisionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageAssetRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.messageAssetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> assetReferenceDirtyRowsRefs<T extends Object>(
    Expression<T> Function($$AssetReferenceDirtyRowsTableAnnotationComposer a)
    f,
  ) {
    final $$AssetReferenceDirtyRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.assetReferenceDirtyRows,
          getReferencedColumn: (t) => t.revisionId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$AssetReferenceDirtyRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.assetReferenceDirtyRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$MessageRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MessageRowsTable,
          MessageRow,
          $$MessageRowsTableFilterComposer,
          $$MessageRowsTableOrderingComposer,
          $$MessageRowsTableAnnotationComposer,
          $$MessageRowsTableCreateCompanionBuilder,
          $$MessageRowsTableUpdateCompanionBuilder,
          (MessageRow, $$MessageRowsTableReferences),
          MessageRow,
          PrefetchHooks Function({
            bool conversationId,
            bool genUiSurfaceStateRowsRefs,
            bool messageAssetRowsRefs,
            bool assetReferenceDirtyRowsRefs,
          })
        > {
  $$MessageRowsTableTableManager(_$AppDatabase db, $MessageRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessageRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessageRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessageRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> conversationId = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<DateTime> timestamp = const Value.absent(),
                Value<String?> modelId = const Value.absent(),
                Value<String?> providerId = const Value.absent(),
                Value<int?> totalTokens = const Value.absent(),
                Value<bool> isStreaming = const Value.absent(),
                Value<DateTime?> reasoningStartAt = const Value.absent(),
                Value<DateTime?> reasoningFinishedAt = const Value.absent(),
                Value<String?> translation = const Value.absent(),
                Value<String?> reasoningSegmentsJson = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int?> promptTokens = const Value.absent(),
                Value<int?> completionTokens = const Value.absent(),
                Value<int?> cachedTokens = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<int> messageOrder = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<String?> senderId = const Value.absent(),
                Value<String> extrasJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MessageRowsCompanion(
                id: id,
                conversationId: conversationId,
                role: role,
                timestamp: timestamp,
                modelId: modelId,
                providerId: providerId,
                totalTokens: totalTokens,
                isStreaming: isStreaming,
                reasoningStartAt: reasoningStartAt,
                reasoningFinishedAt: reasoningFinishedAt,
                translation: translation,
                reasoningSegmentsJson: reasoningSegmentsJson,
                groupId: groupId,
                version: version,
                promptTokens: promptTokens,
                completionTokens: completionTokens,
                cachedTokens: cachedTokens,
                durationMs: durationMs,
                messageOrder: messageOrder,
                updatedAt: updatedAt,
                senderId: senderId,
                extrasJson: extrasJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String conversationId,
                required String role,
                required DateTime timestamp,
                Value<String?> modelId = const Value.absent(),
                Value<String?> providerId = const Value.absent(),
                Value<int?> totalTokens = const Value.absent(),
                Value<bool> isStreaming = const Value.absent(),
                Value<DateTime?> reasoningStartAt = const Value.absent(),
                Value<DateTime?> reasoningFinishedAt = const Value.absent(),
                Value<String?> translation = const Value.absent(),
                Value<String?> reasoningSegmentsJson = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int?> promptTokens = const Value.absent(),
                Value<int?> completionTokens = const Value.absent(),
                Value<int?> cachedTokens = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                required int messageOrder,
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<String?> senderId = const Value.absent(),
                Value<String> extrasJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MessageRowsCompanion.insert(
                id: id,
                conversationId: conversationId,
                role: role,
                timestamp: timestamp,
                modelId: modelId,
                providerId: providerId,
                totalTokens: totalTokens,
                isStreaming: isStreaming,
                reasoningStartAt: reasoningStartAt,
                reasoningFinishedAt: reasoningFinishedAt,
                translation: translation,
                reasoningSegmentsJson: reasoningSegmentsJson,
                groupId: groupId,
                version: version,
                promptTokens: promptTokens,
                completionTokens: completionTokens,
                cachedTokens: cachedTokens,
                durationMs: durationMs,
                messageOrder: messageOrder,
                updatedAt: updatedAt,
                senderId: senderId,
                extrasJson: extrasJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MessageRowsTable, MessageRow>(table),
                  $$MessageRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                conversationId = false,
                genUiSurfaceStateRowsRefs = false,
                messageAssetRowsRefs = false,
                assetReferenceDirtyRowsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (genUiSurfaceStateRowsRefs) db.genUiSurfaceStateRows,
                    if (messageAssetRowsRefs) db.messageAssetRows,
                    if (assetReferenceDirtyRowsRefs) db.assetReferenceDirtyRows,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (conversationId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.conversationId,
                                    referencedTable:
                                        $$MessageRowsTableReferences
                                            ._conversationIdTable(db),
                                    referencedColumn:
                                        $$MessageRowsTableReferences
                                            ._conversationIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (genUiSurfaceStateRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          MessageRow,
                          $MessageRowsTable,
                          GenUiSurfaceStateRow,
                          $GenUiSurfaceStateRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MessageRowsTableReferences
                              ._genUiSurfaceStateRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MessageRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).genUiSurfaceStateRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'revision_id',
                          typedResults: items,
                        ),
                      if (messageAssetRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          MessageRow,
                          $MessageRowsTable,
                          MessageAssetRow,
                          $MessageAssetRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MessageRowsTableReferences
                              ._messageAssetRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MessageRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).messageAssetRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'revision_id',
                          typedResults: items,
                        ),
                      if (assetReferenceDirtyRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          MessageRow,
                          $MessageRowsTable,
                          AssetReferenceDirtyRow,
                          $AssetReferenceDirtyRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MessageRowsTableReferences
                              ._assetReferenceDirtyRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MessageRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).assetReferenceDirtyRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'revision_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$MessageRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MessageRowsTable,
      MessageRow,
      $$MessageRowsTableFilterComposer,
      $$MessageRowsTableOrderingComposer,
      $$MessageRowsTableAnnotationComposer,
      $$MessageRowsTableCreateCompanionBuilder,
      $$MessageRowsTableUpdateCompanionBuilder,
      (MessageRow, $$MessageRowsTableReferences),
      MessageRow,
      PrefetchHooks Function({
        bool conversationId,
        bool genUiSurfaceStateRowsRefs,
        bool messageAssetRowsRefs,
        bool assetReferenceDirtyRowsRefs,
      })
    >;
typedef $$GenUiSurfaceStateRowsTableCreateCompanionBuilder =
    GenUiSurfaceStateRowsCompanion Function({
      required String revisionId,
      required String surfaceKey,
      required String sourceHash,
      Value<int> stateVersion,
      Value<String> stateJson,
      Value<String> searchText,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$GenUiSurfaceStateRowsTableUpdateCompanionBuilder =
    GenUiSurfaceStateRowsCompanion Function({
      Value<String> revisionId,
      Value<String> surfaceKey,
      Value<String> sourceHash,
      Value<int> stateVersion,
      Value<String> stateJson,
      Value<String> searchText,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

final class $$GenUiSurfaceStateRowsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $GenUiSurfaceStateRowsTable,
          GenUiSurfaceStateRow
        > {
  $$GenUiSurfaceStateRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $MessageRowsTable _revisionIdTable(_$AppDatabase db) => db.messageRows
      .createAlias('gen_ui_surface_state_rows__revision_id__message_rows__id');

  $$MessageRowsTableProcessedTableManager get revisionId {
    final $_column = $_itemColumn<String>('revision_id')!;

    final manager = $$MessageRowsTableTableManager(
      $_db,
      $_db.messageRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_revisionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$GenUiSurfaceStateRowsTableFilterComposer
    extends Composer<_$AppDatabase, $GenUiSurfaceStateRowsTable> {
  $$GenUiSurfaceStateRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get surfaceKey => $composableBuilder(
    column: $table.surfaceKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceHash => $composableBuilder(
    column: $table.sourceHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stateVersion => $composableBuilder(
    column: $table.stateVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stateJson => $composableBuilder(
    column: $table.stateJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  $$MessageRowsTableFilterComposer get revisionId {
    final $$MessageRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableFilterComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$GenUiSurfaceStateRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $GenUiSurfaceStateRowsTable> {
  $$GenUiSurfaceStateRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get surfaceKey => $composableBuilder(
    column: $table.surfaceKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceHash => $composableBuilder(
    column: $table.sourceHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stateVersion => $composableBuilder(
    column: $table.stateVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stateJson => $composableBuilder(
    column: $table.stateJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$MessageRowsTableOrderingComposer get revisionId {
    final $$MessageRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableOrderingComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$GenUiSurfaceStateRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $GenUiSurfaceStateRowsTable> {
  $$GenUiSurfaceStateRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get surfaceKey => $composableBuilder(
    column: $table.surfaceKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceHash => $composableBuilder(
    column: $table.sourceHash,
    builder: (column) => column,
  );

  GeneratedColumn<int> get stateVersion => $composableBuilder(
    column: $table.stateVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get stateJson =>
      $composableBuilder(column: $table.stateJson, builder: (column) => column);

  GeneratedColumn<String> get searchText => $composableBuilder(
    column: $table.searchText,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$MessageRowsTableAnnotationComposer get revisionId {
    final $$MessageRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$GenUiSurfaceStateRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $GenUiSurfaceStateRowsTable,
          GenUiSurfaceStateRow,
          $$GenUiSurfaceStateRowsTableFilterComposer,
          $$GenUiSurfaceStateRowsTableOrderingComposer,
          $$GenUiSurfaceStateRowsTableAnnotationComposer,
          $$GenUiSurfaceStateRowsTableCreateCompanionBuilder,
          $$GenUiSurfaceStateRowsTableUpdateCompanionBuilder,
          (GenUiSurfaceStateRow, $$GenUiSurfaceStateRowsTableReferences),
          GenUiSurfaceStateRow,
          PrefetchHooks Function({bool revisionId})
        > {
  $$GenUiSurfaceStateRowsTableTableManager(
    _$AppDatabase db,
    $GenUiSurfaceStateRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GenUiSurfaceStateRowsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$GenUiSurfaceStateRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$GenUiSurfaceStateRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> revisionId = const Value.absent(),
                Value<String> surfaceKey = const Value.absent(),
                Value<String> sourceHash = const Value.absent(),
                Value<int> stateVersion = const Value.absent(),
                Value<String> stateJson = const Value.absent(),
                Value<String> searchText = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GenUiSurfaceStateRowsCompanion(
                revisionId: revisionId,
                surfaceKey: surfaceKey,
                sourceHash: sourceHash,
                stateVersion: stateVersion,
                stateJson: stateJson,
                searchText: searchText,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String revisionId,
                required String surfaceKey,
                required String sourceHash,
                Value<int> stateVersion = const Value.absent(),
                Value<String> stateJson = const Value.absent(),
                Value<String> searchText = const Value.absent(),
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => GenUiSurfaceStateRowsCompanion.insert(
                revisionId: revisionId,
                surfaceKey: surfaceKey,
                sourceHash: sourceHash,
                stateVersion: stateVersion,
                stateJson: stateJson,
                searchText: searchText,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $GenUiSurfaceStateRowsTable,
                    GenUiSurfaceStateRow
                  >(table),
                  $$GenUiSurfaceStateRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({revisionId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (revisionId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.revisionId,
                                referencedTable:
                                    $$GenUiSurfaceStateRowsTableReferences
                                        ._revisionIdTable(db),
                                referencedColumn:
                                    $$GenUiSurfaceStateRowsTableReferences
                                        ._revisionIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$GenUiSurfaceStateRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $GenUiSurfaceStateRowsTable,
      GenUiSurfaceStateRow,
      $$GenUiSurfaceStateRowsTableFilterComposer,
      $$GenUiSurfaceStateRowsTableOrderingComposer,
      $$GenUiSurfaceStateRowsTableAnnotationComposer,
      $$GenUiSurfaceStateRowsTableCreateCompanionBuilder,
      $$GenUiSurfaceStateRowsTableUpdateCompanionBuilder,
      (GenUiSurfaceStateRow, $$GenUiSurfaceStateRowsTableReferences),
      GenUiSurfaceStateRow,
      PrefetchHooks Function({bool revisionId})
    >;
typedef $$ConversationMcpServerRowsTableCreateCompanionBuilder =
    ConversationMcpServerRowsCompanion Function({
      required String conversationId,
      required String serverId,
      required int ordinal,
      Value<int> rowid,
    });
typedef $$ConversationMcpServerRowsTableUpdateCompanionBuilder =
    ConversationMcpServerRowsCompanion Function({
      Value<String> conversationId,
      Value<String> serverId,
      Value<int> ordinal,
      Value<int> rowid,
    });

final class $$ConversationMcpServerRowsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ConversationMcpServerRowsTable,
          ConversationMcpServerRow
        > {
  $$ConversationMcpServerRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ConversationRowsTable _conversationIdTable(_$AppDatabase db) =>
      db.conversationRows.createAlias(
        'conversation_mcp_server_rows__conversation_id__conversation_rows__id',
      );

  $$ConversationRowsTableProcessedTableManager get conversationId {
    final $_column = $_itemColumn<String>('conversation_id')!;

    final manager = $$ConversationRowsTableTableManager(
      $_db,
      $_db.conversationRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_conversationIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ConversationMcpServerRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ConversationMcpServerRowsTable> {
  $$ConversationMcpServerRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ordinal => $composableBuilder(
    column: $table.ordinal,
    builder: (column) => ColumnFilters(column),
  );

  $$ConversationRowsTableFilterComposer get conversationId {
    final $$ConversationRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableFilterComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ConversationMcpServerRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ConversationMcpServerRowsTable> {
  $$ConversationMcpServerRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ordinal => $composableBuilder(
    column: $table.ordinal,
    builder: (column) => ColumnOrderings(column),
  );

  $$ConversationRowsTableOrderingComposer get conversationId {
    final $$ConversationRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableOrderingComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ConversationMcpServerRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ConversationMcpServerRowsTable> {
  $$ConversationMcpServerRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<int> get ordinal =>
      $composableBuilder(column: $table.ordinal, builder: (column) => column);

  $$ConversationRowsTableAnnotationComposer get conversationId {
    final $$ConversationRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ConversationMcpServerRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ConversationMcpServerRowsTable,
          ConversationMcpServerRow,
          $$ConversationMcpServerRowsTableFilterComposer,
          $$ConversationMcpServerRowsTableOrderingComposer,
          $$ConversationMcpServerRowsTableAnnotationComposer,
          $$ConversationMcpServerRowsTableCreateCompanionBuilder,
          $$ConversationMcpServerRowsTableUpdateCompanionBuilder,
          (
            ConversationMcpServerRow,
            $$ConversationMcpServerRowsTableReferences,
          ),
          ConversationMcpServerRow,
          PrefetchHooks Function({bool conversationId})
        > {
  $$ConversationMcpServerRowsTableTableManager(
    _$AppDatabase db,
    $ConversationMcpServerRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ConversationMcpServerRowsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ConversationMcpServerRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ConversationMcpServerRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> conversationId = const Value.absent(),
                Value<String> serverId = const Value.absent(),
                Value<int> ordinal = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConversationMcpServerRowsCompanion(
                conversationId: conversationId,
                serverId: serverId,
                ordinal: ordinal,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String conversationId,
                required String serverId,
                required int ordinal,
                Value<int> rowid = const Value.absent(),
              }) => ConversationMcpServerRowsCompanion.insert(
                conversationId: conversationId,
                serverId: serverId,
                ordinal: ordinal,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ConversationMcpServerRowsTable,
                    ConversationMcpServerRow
                  >(table),
                  $$ConversationMcpServerRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({conversationId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (conversationId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.conversationId,
                                referencedTable:
                                    $$ConversationMcpServerRowsTableReferences
                                        ._conversationIdTable(db),
                                referencedColumn:
                                    $$ConversationMcpServerRowsTableReferences
                                        ._conversationIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ConversationMcpServerRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ConversationMcpServerRowsTable,
      ConversationMcpServerRow,
      $$ConversationMcpServerRowsTableFilterComposer,
      $$ConversationMcpServerRowsTableOrderingComposer,
      $$ConversationMcpServerRowsTableAnnotationComposer,
      $$ConversationMcpServerRowsTableCreateCompanionBuilder,
      $$ConversationMcpServerRowsTableUpdateCompanionBuilder,
      (ConversationMcpServerRow, $$ConversationMcpServerRowsTableReferences),
      ConversationMcpServerRow,
      PrefetchHooks Function({bool conversationId})
    >;
typedef $$ChatStorageMetaRowsTableCreateCompanionBuilder =
    ChatStorageMetaRowsCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$ChatStorageMetaRowsTableUpdateCompanionBuilder =
    ChatStorageMetaRowsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$ChatStorageMetaRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ChatStorageMetaRowsTable> {
  $$ChatStorageMetaRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChatStorageMetaRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ChatStorageMetaRowsTable> {
  $$ChatStorageMetaRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChatStorageMetaRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ChatStorageMetaRowsTable> {
  $$ChatStorageMetaRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$ChatStorageMetaRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ChatStorageMetaRowsTable,
          ChatStorageMetaRow,
          $$ChatStorageMetaRowsTableFilterComposer,
          $$ChatStorageMetaRowsTableOrderingComposer,
          $$ChatStorageMetaRowsTableAnnotationComposer,
          $$ChatStorageMetaRowsTableCreateCompanionBuilder,
          $$ChatStorageMetaRowsTableUpdateCompanionBuilder,
          (
            ChatStorageMetaRow,
            BaseReferences<
              _$AppDatabase,
              $ChatStorageMetaRowsTable,
              ChatStorageMetaRow
            >,
          ),
          ChatStorageMetaRow,
          PrefetchHooks Function()
        > {
  $$ChatStorageMetaRowsTableTableManager(
    _$AppDatabase db,
    $ChatStorageMetaRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChatStorageMetaRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChatStorageMetaRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ChatStorageMetaRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChatStorageMetaRowsCompanion(
                key: key,
                value: value,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => ChatStorageMetaRowsCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChatStorageMetaRowsTable, ChatStorageMetaRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ChatStorageMetaRowsTable,
                    ChatStorageMetaRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChatStorageMetaRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ChatStorageMetaRowsTable,
      ChatStorageMetaRow,
      $$ChatStorageMetaRowsTableFilterComposer,
      $$ChatStorageMetaRowsTableOrderingComposer,
      $$ChatStorageMetaRowsTableAnnotationComposer,
      $$ChatStorageMetaRowsTableCreateCompanionBuilder,
      $$ChatStorageMetaRowsTableUpdateCompanionBuilder,
      (
        ChatStorageMetaRow,
        BaseReferences<
          _$AppDatabase,
          $ChatStorageMetaRowsTable,
          ChatStorageMetaRow
        >,
      ),
      ChatStorageMetaRow,
      PrefetchHooks Function()
    >;
typedef $$MessagePartRowsTableCreateCompanionBuilder =
    MessagePartRowsCompanion Function({
      Value<int> partId,
      required String conversationId,
      required String revisionId,
      required int ordinal,
      required String kind,
      required String payload,
      required DateTime createdAt,
      required DateTime updatedAt,
    });
typedef $$MessagePartRowsTableUpdateCompanionBuilder =
    MessagePartRowsCompanion Function({
      Value<int> partId,
      Value<String> conversationId,
      Value<String> revisionId,
      Value<int> ordinal,
      Value<String> kind,
      Value<String> payload,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

class $$MessagePartRowsTableFilterComposer
    extends Composer<_$AppDatabase, $MessagePartRowsTable> {
  $$MessagePartRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get partId => $composableBuilder(
    column: $table.partId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ordinal => $composableBuilder(
    column: $table.ordinal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$MessagePartRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $MessagePartRowsTable> {
  $$MessagePartRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get partId => $composableBuilder(
    column: $table.partId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ordinal => $composableBuilder(
    column: $table.ordinal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MessagePartRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MessagePartRowsTable> {
  $$MessagePartRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get partId =>
      $composableBuilder(column: $table.partId, builder: (column) => column);

  GeneratedColumn<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get ordinal =>
      $composableBuilder(column: $table.ordinal, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$MessagePartRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MessagePartRowsTable,
          MessagePartRow,
          $$MessagePartRowsTableFilterComposer,
          $$MessagePartRowsTableOrderingComposer,
          $$MessagePartRowsTableAnnotationComposer,
          $$MessagePartRowsTableCreateCompanionBuilder,
          $$MessagePartRowsTableUpdateCompanionBuilder,
          (
            MessagePartRow,
            BaseReferences<
              _$AppDatabase,
              $MessagePartRowsTable,
              MessagePartRow
            >,
          ),
          MessagePartRow,
          PrefetchHooks Function()
        > {
  $$MessagePartRowsTableTableManager(
    _$AppDatabase db,
    $MessagePartRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessagePartRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessagePartRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessagePartRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> partId = const Value.absent(),
                Value<String> conversationId = const Value.absent(),
                Value<String> revisionId = const Value.absent(),
                Value<int> ordinal = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => MessagePartRowsCompanion(
                partId: partId,
                conversationId: conversationId,
                revisionId: revisionId,
                ordinal: ordinal,
                kind: kind,
                payload: payload,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> partId = const Value.absent(),
                required String conversationId,
                required String revisionId,
                required int ordinal,
                required String kind,
                required String payload,
                required DateTime createdAt,
                required DateTime updatedAt,
              }) => MessagePartRowsCompanion.insert(
                partId: partId,
                conversationId: conversationId,
                revisionId: revisionId,
                ordinal: ordinal,
                kind: kind,
                payload: payload,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MessagePartRowsTable, MessagePartRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $MessagePartRowsTable,
                    MessagePartRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MessagePartRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MessagePartRowsTable,
      MessagePartRow,
      $$MessagePartRowsTableFilterComposer,
      $$MessagePartRowsTableOrderingComposer,
      $$MessagePartRowsTableAnnotationComposer,
      $$MessagePartRowsTableCreateCompanionBuilder,
      $$MessagePartRowsTableUpdateCompanionBuilder,
      (
        MessagePartRow,
        BaseReferences<_$AppDatabase, $MessagePartRowsTable, MessagePartRow>,
      ),
      MessagePartRow,
      PrefetchHooks Function()
    >;
typedef $$ProviderArtifactRowsTableCreateCompanionBuilder =
    ProviderArtifactRowsCompanion Function({
      required String conversationId,
      required String revisionId,
      required String kind,
      required String payload,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$ProviderArtifactRowsTableUpdateCompanionBuilder =
    ProviderArtifactRowsCompanion Function({
      Value<String> conversationId,
      Value<String> revisionId,
      Value<String> kind,
      Value<String> payload,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$ProviderArtifactRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ProviderArtifactRowsTable> {
  $$ProviderArtifactRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$ProviderArtifactRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProviderArtifactRowsTable> {
  $$ProviderArtifactRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProviderArtifactRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProviderArtifactRowsTable> {
  $$ProviderArtifactRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ProviderArtifactRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProviderArtifactRowsTable,
          ProviderArtifactRow,
          $$ProviderArtifactRowsTableFilterComposer,
          $$ProviderArtifactRowsTableOrderingComposer,
          $$ProviderArtifactRowsTableAnnotationComposer,
          $$ProviderArtifactRowsTableCreateCompanionBuilder,
          $$ProviderArtifactRowsTableUpdateCompanionBuilder,
          (
            ProviderArtifactRow,
            BaseReferences<
              _$AppDatabase,
              $ProviderArtifactRowsTable,
              ProviderArtifactRow
            >,
          ),
          ProviderArtifactRow,
          PrefetchHooks Function()
        > {
  $$ProviderArtifactRowsTableTableManager(
    _$AppDatabase db,
    $ProviderArtifactRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProviderArtifactRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProviderArtifactRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ProviderArtifactRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> conversationId = const Value.absent(),
                Value<String> revisionId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProviderArtifactRowsCompanion(
                conversationId: conversationId,
                revisionId: revisionId,
                kind: kind,
                payload: payload,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String conversationId,
                required String revisionId,
                required String kind,
                required String payload,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ProviderArtifactRowsCompanion.insert(
                conversationId: conversationId,
                revisionId: revisionId,
                kind: kind,
                payload: payload,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProviderArtifactRowsTable, ProviderArtifactRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ProviderArtifactRowsTable,
                    ProviderArtifactRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ProviderArtifactRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProviderArtifactRowsTable,
      ProviderArtifactRow,
      $$ProviderArtifactRowsTableFilterComposer,
      $$ProviderArtifactRowsTableOrderingComposer,
      $$ProviderArtifactRowsTableAnnotationComposer,
      $$ProviderArtifactRowsTableCreateCompanionBuilder,
      $$ProviderArtifactRowsTableUpdateCompanionBuilder,
      (
        ProviderArtifactRow,
        BaseReferences<
          _$AppDatabase,
          $ProviderArtifactRowsTable,
          ProviderArtifactRow
        >,
      ),
      ProviderArtifactRow,
      PrefetchHooks Function()
    >;
typedef $$AssetRowsTableCreateCompanionBuilder =
    AssetRowsCompanion Function({
      required String id,
      required String contentHash,
      required String path,
      required int byteSize,
      Value<int?> width,
      Value<int?> height,
      Value<String?> thumbnailPath,
      required DateTime createdAt,
      required DateTime lastReferencedAt,
      Value<String> extrasJson,
      Value<int> rowid,
    });
typedef $$AssetRowsTableUpdateCompanionBuilder =
    AssetRowsCompanion Function({
      Value<String> id,
      Value<String> contentHash,
      Value<String> path,
      Value<int> byteSize,
      Value<int?> width,
      Value<int?> height,
      Value<String?> thumbnailPath,
      Value<DateTime> createdAt,
      Value<DateTime> lastReferencedAt,
      Value<String> extrasJson,
      Value<int> rowid,
    });

final class $$AssetRowsTableReferences
    extends BaseReferences<_$AppDatabase, $AssetRowsTable, AssetRow> {
  $$AssetRowsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$MessageAssetRowsTable, List<MessageAssetRow>>
  _messageAssetRowsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.messageAssetRows,
    aliasName: 'asset_rows__id__message_asset_rows__asset_id',
  );

  $$MessageAssetRowsTableProcessedTableManager get messageAssetRowsRefs {
    final manager = $$MessageAssetRowsTableTableManager(
      $_db,
      $_db.messageAssetRows,
    ).filter((f) => f.assetId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _messageAssetRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$AssetGcRowsTable, List<AssetGcRow>>
  _assetGcRowsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.assetGcRows,
    aliasName: 'asset_rows__id__asset_gc_rows__asset_id',
  );

  $$AssetGcRowsTableProcessedTableManager get assetGcRowsRefs {
    final manager = $$AssetGcRowsTableTableManager(
      $_db,
      $_db.assetGcRows,
    ).filter((f) => f.assetId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_assetGcRowsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AssetRowsTableFilterComposer
    extends Composer<_$AppDatabase, $AssetRowsTable> {
  $$AssetRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentHash => $composableBuilder(
    column: $table.contentHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get width => $composableBuilder(
    column: $table.width,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get height => $composableBuilder(
    column: $table.height,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int>
  get lastReferencedAt => $composableBuilder(
    column: $table.lastReferencedAt,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> messageAssetRowsRefs(
    Expression<bool> Function($$MessageAssetRowsTableFilterComposer f) f,
  ) {
    final $$MessageAssetRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.messageAssetRows,
      getReferencedColumn: (t) => t.assetId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageAssetRowsTableFilterComposer(
            $db: $db,
            $table: $db.messageAssetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> assetGcRowsRefs(
    Expression<bool> Function($$AssetGcRowsTableFilterComposer f) f,
  ) {
    final $$AssetGcRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.assetGcRows,
      getReferencedColumn: (t) => t.assetId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AssetGcRowsTableFilterComposer(
            $db: $db,
            $table: $db.assetGcRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AssetRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $AssetRowsTable> {
  $$AssetRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentHash => $composableBuilder(
    column: $table.contentHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get width => $composableBuilder(
    column: $table.width,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get height => $composableBuilder(
    column: $table.height,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastReferencedAt => $composableBuilder(
    column: $table.lastReferencedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AssetRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AssetRowsTable> {
  $$AssetRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get contentHash => $composableBuilder(
    column: $table.contentHash,
    builder: (column) => column,
  );

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<int> get byteSize =>
      $composableBuilder(column: $table.byteSize, builder: (column) => column);

  GeneratedColumn<int> get width =>
      $composableBuilder(column: $table.width, builder: (column) => column);

  GeneratedColumn<int> get height =>
      $composableBuilder(column: $table.height, builder: (column) => column);

  GeneratedColumn<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get lastReferencedAt =>
      $composableBuilder(
        column: $table.lastReferencedAt,
        builder: (column) => column,
      );

  GeneratedColumn<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => column,
  );

  Expression<T> messageAssetRowsRefs<T extends Object>(
    Expression<T> Function($$MessageAssetRowsTableAnnotationComposer a) f,
  ) {
    final $$MessageAssetRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.messageAssetRows,
      getReferencedColumn: (t) => t.assetId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageAssetRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.messageAssetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> assetGcRowsRefs<T extends Object>(
    Expression<T> Function($$AssetGcRowsTableAnnotationComposer a) f,
  ) {
    final $$AssetGcRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.assetGcRows,
      getReferencedColumn: (t) => t.assetId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AssetGcRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.assetGcRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AssetRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AssetRowsTable,
          AssetRow,
          $$AssetRowsTableFilterComposer,
          $$AssetRowsTableOrderingComposer,
          $$AssetRowsTableAnnotationComposer,
          $$AssetRowsTableCreateCompanionBuilder,
          $$AssetRowsTableUpdateCompanionBuilder,
          (AssetRow, $$AssetRowsTableReferences),
          AssetRow,
          PrefetchHooks Function({
            bool messageAssetRowsRefs,
            bool assetGcRowsRefs,
          })
        > {
  $$AssetRowsTableTableManager(_$AppDatabase db, $AssetRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AssetRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AssetRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AssetRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> contentHash = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<int> byteSize = const Value.absent(),
                Value<int?> width = const Value.absent(),
                Value<int?> height = const Value.absent(),
                Value<String?> thumbnailPath = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> lastReferencedAt = const Value.absent(),
                Value<String> extrasJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AssetRowsCompanion(
                id: id,
                contentHash: contentHash,
                path: path,
                byteSize: byteSize,
                width: width,
                height: height,
                thumbnailPath: thumbnailPath,
                createdAt: createdAt,
                lastReferencedAt: lastReferencedAt,
                extrasJson: extrasJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String contentHash,
                required String path,
                required int byteSize,
                Value<int?> width = const Value.absent(),
                Value<int?> height = const Value.absent(),
                Value<String?> thumbnailPath = const Value.absent(),
                required DateTime createdAt,
                required DateTime lastReferencedAt,
                Value<String> extrasJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AssetRowsCompanion.insert(
                id: id,
                contentHash: contentHash,
                path: path,
                byteSize: byteSize,
                width: width,
                height: height,
                thumbnailPath: thumbnailPath,
                createdAt: createdAt,
                lastReferencedAt: lastReferencedAt,
                extrasJson: extrasJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AssetRowsTable, AssetRow>(table),
                  $$AssetRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({messageAssetRowsRefs = false, assetGcRowsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (messageAssetRowsRefs) db.messageAssetRows,
                    if (assetGcRowsRefs) db.assetGcRows,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (messageAssetRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          AssetRow,
                          $AssetRowsTable,
                          MessageAssetRow,
                          $MessageAssetRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AssetRowsTableReferences
                              ._messageAssetRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AssetRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).messageAssetRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'asset_id',
                          typedResults: items,
                        ),
                      if (assetGcRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          AssetRow,
                          $AssetRowsTable,
                          AssetGcRow,
                          $AssetGcRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AssetRowsTableReferences
                              ._assetGcRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AssetRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).assetGcRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'asset_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$AssetRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AssetRowsTable,
      AssetRow,
      $$AssetRowsTableFilterComposer,
      $$AssetRowsTableOrderingComposer,
      $$AssetRowsTableAnnotationComposer,
      $$AssetRowsTableCreateCompanionBuilder,
      $$AssetRowsTableUpdateCompanionBuilder,
      (AssetRow, $$AssetRowsTableReferences),
      AssetRow,
      PrefetchHooks Function({bool messageAssetRowsRefs, bool assetGcRowsRefs})
    >;
typedef $$MessageAssetRowsTableCreateCompanionBuilder =
    MessageAssetRowsCompanion Function({
      required String conversationId,
      required String revisionId,
      required String assetId,
      required String kind,
      Value<int> rowid,
    });
typedef $$MessageAssetRowsTableUpdateCompanionBuilder =
    MessageAssetRowsCompanion Function({
      Value<String> conversationId,
      Value<String> revisionId,
      Value<String> assetId,
      Value<String> kind,
      Value<int> rowid,
    });

final class $$MessageAssetRowsTableReferences
    extends
        BaseReferences<_$AppDatabase, $MessageAssetRowsTable, MessageAssetRow> {
  $$MessageAssetRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $MessageRowsTable _revisionIdTable(_$AppDatabase db) => db.messageRows
      .createAlias('message_asset_rows__revision_id__message_rows__id');

  $$MessageRowsTableProcessedTableManager get revisionId {
    final $_column = $_itemColumn<String>('revision_id')!;

    final manager = $$MessageRowsTableTableManager(
      $_db,
      $_db.messageRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_revisionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AssetRowsTable _assetIdTable(_$AppDatabase db) =>
      db.assetRows.createAlias('message_asset_rows__asset_id__asset_rows__id');

  $$AssetRowsTableProcessedTableManager get assetId {
    final $_column = $_itemColumn<String>('asset_id')!;

    final manager = $$AssetRowsTableTableManager(
      $_db,
      $_db.assetRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_assetIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MessageAssetRowsTableFilterComposer
    extends Composer<_$AppDatabase, $MessageAssetRowsTable> {
  $$MessageAssetRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  $$MessageRowsTableFilterComposer get revisionId {
    final $$MessageRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableFilterComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AssetRowsTableFilterComposer get assetId {
    final $$AssetRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.assetId,
      referencedTable: $db.assetRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AssetRowsTableFilterComposer(
            $db: $db,
            $table: $db.assetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MessageAssetRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $MessageAssetRowsTable> {
  $$MessageAssetRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  $$MessageRowsTableOrderingComposer get revisionId {
    final $$MessageRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableOrderingComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AssetRowsTableOrderingComposer get assetId {
    final $$AssetRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.assetId,
      referencedTable: $db.assetRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AssetRowsTableOrderingComposer(
            $db: $db,
            $table: $db.assetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MessageAssetRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MessageAssetRowsTable> {
  $$MessageAssetRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  $$MessageRowsTableAnnotationComposer get revisionId {
    final $$MessageRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AssetRowsTableAnnotationComposer get assetId {
    final $$AssetRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.assetId,
      referencedTable: $db.assetRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AssetRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.assetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MessageAssetRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MessageAssetRowsTable,
          MessageAssetRow,
          $$MessageAssetRowsTableFilterComposer,
          $$MessageAssetRowsTableOrderingComposer,
          $$MessageAssetRowsTableAnnotationComposer,
          $$MessageAssetRowsTableCreateCompanionBuilder,
          $$MessageAssetRowsTableUpdateCompanionBuilder,
          (MessageAssetRow, $$MessageAssetRowsTableReferences),
          MessageAssetRow,
          PrefetchHooks Function({bool revisionId, bool assetId})
        > {
  $$MessageAssetRowsTableTableManager(
    _$AppDatabase db,
    $MessageAssetRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessageAssetRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessageAssetRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessageAssetRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> conversationId = const Value.absent(),
                Value<String> revisionId = const Value.absent(),
                Value<String> assetId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MessageAssetRowsCompanion(
                conversationId: conversationId,
                revisionId: revisionId,
                assetId: assetId,
                kind: kind,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String conversationId,
                required String revisionId,
                required String assetId,
                required String kind,
                Value<int> rowid = const Value.absent(),
              }) => MessageAssetRowsCompanion.insert(
                conversationId: conversationId,
                revisionId: revisionId,
                assetId: assetId,
                kind: kind,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MessageAssetRowsTable, MessageAssetRow>(table),
                  $$MessageAssetRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({revisionId = false, assetId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (revisionId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.revisionId,
                                referencedTable:
                                    $$MessageAssetRowsTableReferences
                                        ._revisionIdTable(db),
                                referencedColumn:
                                    $$MessageAssetRowsTableReferences
                                        ._revisionIdTable(db)
                                        .id,
                              )
                              as T;
                    }
                    if (assetId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.assetId,
                                referencedTable:
                                    $$MessageAssetRowsTableReferences
                                        ._assetIdTable(db),
                                referencedColumn:
                                    $$MessageAssetRowsTableReferences
                                        ._assetIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MessageAssetRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MessageAssetRowsTable,
      MessageAssetRow,
      $$MessageAssetRowsTableFilterComposer,
      $$MessageAssetRowsTableOrderingComposer,
      $$MessageAssetRowsTableAnnotationComposer,
      $$MessageAssetRowsTableCreateCompanionBuilder,
      $$MessageAssetRowsTableUpdateCompanionBuilder,
      (MessageAssetRow, $$MessageAssetRowsTableReferences),
      MessageAssetRow,
      PrefetchHooks Function({bool revisionId, bool assetId})
    >;
typedef $$AssetGcRowsTableCreateCompanionBuilder =
    AssetGcRowsCompanion Function({
      required String assetId,
      required DateTime notBefore,
      Value<int> attempts,
      Value<int> generation,
      Value<int> rowid,
    });
typedef $$AssetGcRowsTableUpdateCompanionBuilder =
    AssetGcRowsCompanion Function({
      Value<String> assetId,
      Value<DateTime> notBefore,
      Value<int> attempts,
      Value<int> generation,
      Value<int> rowid,
    });

final class $$AssetGcRowsTableReferences
    extends BaseReferences<_$AppDatabase, $AssetGcRowsTable, AssetGcRow> {
  $$AssetGcRowsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $AssetRowsTable _assetIdTable(_$AppDatabase db) =>
      db.assetRows.createAlias('asset_gc_rows__asset_id__asset_rows__id');

  $$AssetRowsTableProcessedTableManager get assetId {
    final $_column = $_itemColumn<String>('asset_id')!;

    final manager = $$AssetRowsTableTableManager(
      $_db,
      $_db.assetRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_assetIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AssetGcRowsTableFilterComposer
    extends Composer<_$AppDatabase, $AssetGcRowsTable> {
  $$AssetGcRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get notBefore =>
      $composableBuilder(
        column: $table.notBefore,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => ColumnFilters(column),
  );

  $$AssetRowsTableFilterComposer get assetId {
    final $$AssetRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.assetId,
      referencedTable: $db.assetRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AssetRowsTableFilterComposer(
            $db: $db,
            $table: $db.assetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AssetGcRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $AssetGcRowsTable> {
  $$AssetGcRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get notBefore => $composableBuilder(
    column: $table.notBefore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => ColumnOrderings(column),
  );

  $$AssetRowsTableOrderingComposer get assetId {
    final $$AssetRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.assetId,
      referencedTable: $db.assetRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AssetRowsTableOrderingComposer(
            $db: $db,
            $table: $db.assetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AssetGcRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AssetGcRowsTable> {
  $$AssetGcRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumnWithTypeConverter<DateTime, int> get notBefore =>
      $composableBuilder(column: $table.notBefore, builder: (column) => column);

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<int> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => column,
  );

  $$AssetRowsTableAnnotationComposer get assetId {
    final $$AssetRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.assetId,
      referencedTable: $db.assetRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AssetRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.assetRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AssetGcRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AssetGcRowsTable,
          AssetGcRow,
          $$AssetGcRowsTableFilterComposer,
          $$AssetGcRowsTableOrderingComposer,
          $$AssetGcRowsTableAnnotationComposer,
          $$AssetGcRowsTableCreateCompanionBuilder,
          $$AssetGcRowsTableUpdateCompanionBuilder,
          (AssetGcRow, $$AssetGcRowsTableReferences),
          AssetGcRow,
          PrefetchHooks Function({bool assetId})
        > {
  $$AssetGcRowsTableTableManager(_$AppDatabase db, $AssetGcRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AssetGcRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AssetGcRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AssetGcRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> assetId = const Value.absent(),
                Value<DateTime> notBefore = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<int> generation = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AssetGcRowsCompanion(
                assetId: assetId,
                notBefore: notBefore,
                attempts: attempts,
                generation: generation,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String assetId,
                required DateTime notBefore,
                Value<int> attempts = const Value.absent(),
                Value<int> generation = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AssetGcRowsCompanion.insert(
                assetId: assetId,
                notBefore: notBefore,
                attempts: attempts,
                generation: generation,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AssetGcRowsTable, AssetGcRow>(table),
                  $$AssetGcRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({assetId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (assetId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.assetId,
                                referencedTable: $$AssetGcRowsTableReferences
                                    ._assetIdTable(db),
                                referencedColumn: $$AssetGcRowsTableReferences
                                    ._assetIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AssetGcRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AssetGcRowsTable,
      AssetGcRow,
      $$AssetGcRowsTableFilterComposer,
      $$AssetGcRowsTableOrderingComposer,
      $$AssetGcRowsTableAnnotationComposer,
      $$AssetGcRowsTableCreateCompanionBuilder,
      $$AssetGcRowsTableUpdateCompanionBuilder,
      (AssetGcRow, $$AssetGcRowsTableReferences),
      AssetGcRow,
      PrefetchHooks Function({bool assetId})
    >;
typedef $$GcAuditRowsTableCreateCompanionBuilder =
    GcAuditRowsCompanion Function({
      Value<int> id,
      required String kind,
      required String entityId,
      required DateTime completedAt,
    });
typedef $$GcAuditRowsTableUpdateCompanionBuilder =
    GcAuditRowsCompanion Function({
      Value<int> id,
      Value<String> kind,
      Value<String> entityId,
      Value<DateTime> completedAt,
    });

class $$GcAuditRowsTableFilterComposer
    extends Composer<_$AppDatabase, $GcAuditRowsTable> {
  $$GcAuditRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get completedAt =>
      $composableBuilder(
        column: $table.completedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$GcAuditRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $GcAuditRowsTable> {
  $$GcAuditRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$GcAuditRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $GcAuditRowsTable> {
  $$GcAuditRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get completedAt =>
      $composableBuilder(
        column: $table.completedAt,
        builder: (column) => column,
      );
}

class $$GcAuditRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $GcAuditRowsTable,
          GcAuditRow,
          $$GcAuditRowsTableFilterComposer,
          $$GcAuditRowsTableOrderingComposer,
          $$GcAuditRowsTableAnnotationComposer,
          $$GcAuditRowsTableCreateCompanionBuilder,
          $$GcAuditRowsTableUpdateCompanionBuilder,
          (
            GcAuditRow,
            BaseReferences<_$AppDatabase, $GcAuditRowsTable, GcAuditRow>,
          ),
          GcAuditRow,
          PrefetchHooks Function()
        > {
  $$GcAuditRowsTableTableManager(_$AppDatabase db, $GcAuditRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GcAuditRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GcAuditRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GcAuditRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<DateTime> completedAt = const Value.absent(),
              }) => GcAuditRowsCompanion(
                id: id,
                kind: kind,
                entityId: entityId,
                completedAt: completedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String kind,
                required String entityId,
                required DateTime completedAt,
              }) => GcAuditRowsCompanion.insert(
                id: id,
                kind: kind,
                entityId: entityId,
                completedAt: completedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GcAuditRowsTable, GcAuditRow>(table),
                  BaseReferences<_$AppDatabase, $GcAuditRowsTable, GcAuditRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$GcAuditRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $GcAuditRowsTable,
      GcAuditRow,
      $$GcAuditRowsTableFilterComposer,
      $$GcAuditRowsTableOrderingComposer,
      $$GcAuditRowsTableAnnotationComposer,
      $$GcAuditRowsTableCreateCompanionBuilder,
      $$GcAuditRowsTableUpdateCompanionBuilder,
      (
        GcAuditRow,
        BaseReferences<_$AppDatabase, $GcAuditRowsTable, GcAuditRow>,
      ),
      GcAuditRow,
      PrefetchHooks Function()
    >;
typedef $$AssetReferenceDirtyRowsTableCreateCompanionBuilder =
    AssetReferenceDirtyRowsCompanion Function({
      required String revisionId,
      Value<int> rowid,
    });
typedef $$AssetReferenceDirtyRowsTableUpdateCompanionBuilder =
    AssetReferenceDirtyRowsCompanion Function({
      Value<String> revisionId,
      Value<int> rowid,
    });

final class $$AssetReferenceDirtyRowsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $AssetReferenceDirtyRowsTable,
          AssetReferenceDirtyRow
        > {
  $$AssetReferenceDirtyRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $MessageRowsTable _revisionIdTable(_$AppDatabase db) => db.messageRows
      .createAlias('asset_reference_dirty_rows__revision_id__message_rows__id');

  $$MessageRowsTableProcessedTableManager get revisionId {
    final $_column = $_itemColumn<String>('revision_id')!;

    final manager = $$MessageRowsTableTableManager(
      $_db,
      $_db.messageRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_revisionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AssetReferenceDirtyRowsTableFilterComposer
    extends Composer<_$AppDatabase, $AssetReferenceDirtyRowsTable> {
  $$AssetReferenceDirtyRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$MessageRowsTableFilterComposer get revisionId {
    final $$MessageRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableFilterComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AssetReferenceDirtyRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $AssetReferenceDirtyRowsTable> {
  $$AssetReferenceDirtyRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$MessageRowsTableOrderingComposer get revisionId {
    final $$MessageRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableOrderingComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AssetReferenceDirtyRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AssetReferenceDirtyRowsTable> {
  $$AssetReferenceDirtyRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$MessageRowsTableAnnotationComposer get revisionId {
    final $$MessageRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.revisionId,
      referencedTable: $db.messageRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessageRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.messageRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AssetReferenceDirtyRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AssetReferenceDirtyRowsTable,
          AssetReferenceDirtyRow,
          $$AssetReferenceDirtyRowsTableFilterComposer,
          $$AssetReferenceDirtyRowsTableOrderingComposer,
          $$AssetReferenceDirtyRowsTableAnnotationComposer,
          $$AssetReferenceDirtyRowsTableCreateCompanionBuilder,
          $$AssetReferenceDirtyRowsTableUpdateCompanionBuilder,
          (AssetReferenceDirtyRow, $$AssetReferenceDirtyRowsTableReferences),
          AssetReferenceDirtyRow,
          PrefetchHooks Function({bool revisionId})
        > {
  $$AssetReferenceDirtyRowsTableTableManager(
    _$AppDatabase db,
    $AssetReferenceDirtyRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AssetReferenceDirtyRowsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$AssetReferenceDirtyRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AssetReferenceDirtyRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> revisionId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AssetReferenceDirtyRowsCompanion(
                revisionId: revisionId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String revisionId,
                Value<int> rowid = const Value.absent(),
              }) => AssetReferenceDirtyRowsCompanion.insert(
                revisionId: revisionId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $AssetReferenceDirtyRowsTable,
                    AssetReferenceDirtyRow
                  >(table),
                  $$AssetReferenceDirtyRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({revisionId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (revisionId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.revisionId,
                                referencedTable:
                                    $$AssetReferenceDirtyRowsTableReferences
                                        ._revisionIdTable(db),
                                referencedColumn:
                                    $$AssetReferenceDirtyRowsTableReferences
                                        ._revisionIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AssetReferenceDirtyRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AssetReferenceDirtyRowsTable,
      AssetReferenceDirtyRow,
      $$AssetReferenceDirtyRowsTableFilterComposer,
      $$AssetReferenceDirtyRowsTableOrderingComposer,
      $$AssetReferenceDirtyRowsTableAnnotationComposer,
      $$AssetReferenceDirtyRowsTableCreateCompanionBuilder,
      $$AssetReferenceDirtyRowsTableUpdateCompanionBuilder,
      (AssetReferenceDirtyRow, $$AssetReferenceDirtyRowsTableReferences),
      AssetReferenceDirtyRow,
      PrefetchHooks Function({bool revisionId})
    >;
typedef $$GenerationRunRowsTableCreateCompanionBuilder =
    GenerationRunRowsCompanion Function({
      required String id,
      required String conversationId,
      required String targetRevisionId,
      required String state,
      Value<int> stateRevision,
      Value<int> checkpointSeq,
      Value<String?> errorCode,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<DateTime?> terminalAt,
      Value<int> rowid,
    });
typedef $$GenerationRunRowsTableUpdateCompanionBuilder =
    GenerationRunRowsCompanion Function({
      Value<String> id,
      Value<String> conversationId,
      Value<String> targetRevisionId,
      Value<String> state,
      Value<int> stateRevision,
      Value<int> checkpointSeq,
      Value<String?> errorCode,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<DateTime?> terminalAt,
      Value<int> rowid,
    });

final class $$GenerationRunRowsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $GenerationRunRowsTable,
          GenerationRunRow
        > {
  $$GenerationRunRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ConversationRowsTable _conversationIdTable(_$AppDatabase db) =>
      db.conversationRows.createAlias(
        'generation_run_rows__conversation_id__conversation_rows__id',
      );

  $$ConversationRowsTableProcessedTableManager get conversationId {
    final $_column = $_itemColumn<String>('conversation_id')!;

    final manager = $$ConversationRowsTableTableManager(
      $_db,
      $_db.conversationRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_conversationIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$GenerationRunRowsTableFilterComposer
    extends Composer<_$AppDatabase, $GenerationRunRowsTable> {
  $$GenerationRunRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get targetRevisionId => $composableBuilder(
    column: $table.targetRevisionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stateRevision => $composableBuilder(
    column: $table.stateRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get checkpointSeq => $composableBuilder(
    column: $table.checkpointSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorCode => $composableBuilder(
    column: $table.errorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime?, DateTime, int> get terminalAt =>
      $composableBuilder(
        column: $table.terminalAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  $$ConversationRowsTableFilterComposer get conversationId {
    final $$ConversationRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableFilterComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$GenerationRunRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $GenerationRunRowsTable> {
  $$GenerationRunRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetRevisionId => $composableBuilder(
    column: $table.targetRevisionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stateRevision => $composableBuilder(
    column: $table.stateRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get checkpointSeq => $composableBuilder(
    column: $table.checkpointSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorCode => $composableBuilder(
    column: $table.errorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get terminalAt => $composableBuilder(
    column: $table.terminalAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ConversationRowsTableOrderingComposer get conversationId {
    final $$ConversationRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableOrderingComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$GenerationRunRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $GenerationRunRowsTable> {
  $$GenerationRunRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get targetRevisionId => $composableBuilder(
    column: $table.targetRevisionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<int> get stateRevision => $composableBuilder(
    column: $table.stateRevision,
    builder: (column) => column,
  );

  GeneratedColumn<int> get checkpointSeq => $composableBuilder(
    column: $table.checkpointSeq,
    builder: (column) => column,
  );

  GeneratedColumn<String> get errorCode =>
      $composableBuilder(column: $table.errorCode, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime?, int> get terminalAt =>
      $composableBuilder(
        column: $table.terminalAt,
        builder: (column) => column,
      );

  $$ConversationRowsTableAnnotationComposer get conversationId {
    final $$ConversationRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conversationId,
      referencedTable: $db.conversationRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConversationRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.conversationRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$GenerationRunRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $GenerationRunRowsTable,
          GenerationRunRow,
          $$GenerationRunRowsTableFilterComposer,
          $$GenerationRunRowsTableOrderingComposer,
          $$GenerationRunRowsTableAnnotationComposer,
          $$GenerationRunRowsTableCreateCompanionBuilder,
          $$GenerationRunRowsTableUpdateCompanionBuilder,
          (GenerationRunRow, $$GenerationRunRowsTableReferences),
          GenerationRunRow,
          PrefetchHooks Function({bool conversationId})
        > {
  $$GenerationRunRowsTableTableManager(
    _$AppDatabase db,
    $GenerationRunRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GenerationRunRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GenerationRunRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GenerationRunRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> conversationId = const Value.absent(),
                Value<String> targetRevisionId = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<int> stateRevision = const Value.absent(),
                Value<int> checkpointSeq = const Value.absent(),
                Value<String?> errorCode = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> terminalAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GenerationRunRowsCompanion(
                id: id,
                conversationId: conversationId,
                targetRevisionId: targetRevisionId,
                state: state,
                stateRevision: stateRevision,
                checkpointSeq: checkpointSeq,
                errorCode: errorCode,
                createdAt: createdAt,
                updatedAt: updatedAt,
                terminalAt: terminalAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String conversationId,
                required String targetRevisionId,
                required String state,
                Value<int> stateRevision = const Value.absent(),
                Value<int> checkpointSeq = const Value.absent(),
                Value<String?> errorCode = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> terminalAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GenerationRunRowsCompanion.insert(
                id: id,
                conversationId: conversationId,
                targetRevisionId: targetRevisionId,
                state: state,
                stateRevision: stateRevision,
                checkpointSeq: checkpointSeq,
                errorCode: errorCode,
                createdAt: createdAt,
                updatedAt: updatedAt,
                terminalAt: terminalAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GenerationRunRowsTable, GenerationRunRow>(table),
                  $$GenerationRunRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({conversationId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (conversationId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.conversationId,
                                referencedTable:
                                    $$GenerationRunRowsTableReferences
                                        ._conversationIdTable(db),
                                referencedColumn:
                                    $$GenerationRunRowsTableReferences
                                        ._conversationIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$GenerationRunRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $GenerationRunRowsTable,
      GenerationRunRow,
      $$GenerationRunRowsTableFilterComposer,
      $$GenerationRunRowsTableOrderingComposer,
      $$GenerationRunRowsTableAnnotationComposer,
      $$GenerationRunRowsTableCreateCompanionBuilder,
      $$GenerationRunRowsTableUpdateCompanionBuilder,
      (GenerationRunRow, $$GenerationRunRowsTableReferences),
      GenerationRunRow,
      PrefetchHooks Function({bool conversationId})
    >;
typedef $$AssistantRowsTableCreateCompanionBuilder =
    AssistantRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$AssistantRowsTableUpdateCompanionBuilder =
    AssistantRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$AssistantRowsTableFilterComposer
    extends Composer<_$AppDatabase, $AssistantRowsTable> {
  $$AssistantRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$AssistantRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $AssistantRowsTable> {
  $$AssistantRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AssistantRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AssistantRowsTable> {
  $$AssistantRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AssistantRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AssistantRowsTable,
          AssistantRow,
          $$AssistantRowsTableFilterComposer,
          $$AssistantRowsTableOrderingComposer,
          $$AssistantRowsTableAnnotationComposer,
          $$AssistantRowsTableCreateCompanionBuilder,
          $$AssistantRowsTableUpdateCompanionBuilder,
          (
            AssistantRow,
            BaseReferences<_$AppDatabase, $AssistantRowsTable, AssistantRow>,
          ),
          AssistantRow,
          PrefetchHooks Function()
        > {
  $$AssistantRowsTableTableManager(_$AppDatabase db, $AssistantRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AssistantRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AssistantRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AssistantRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AssistantRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AssistantRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AssistantRowsTable, AssistantRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AssistantRowsTable,
                    AssistantRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AssistantRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AssistantRowsTable,
      AssistantRow,
      $$AssistantRowsTableFilterComposer,
      $$AssistantRowsTableOrderingComposer,
      $$AssistantRowsTableAnnotationComposer,
      $$AssistantRowsTableCreateCompanionBuilder,
      $$AssistantRowsTableUpdateCompanionBuilder,
      (
        AssistantRow,
        BaseReferences<_$AppDatabase, $AssistantRowsTable, AssistantRow>,
      ),
      AssistantRow,
      PrefetchHooks Function()
    >;
typedef $$ProviderRowsTableCreateCompanionBuilder =
    ProviderRowsCompanion Function({
      required String providerKey,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$ProviderRowsTableUpdateCompanionBuilder =
    ProviderRowsCompanion Function({
      Value<String> providerKey,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$ProviderRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ProviderRowsTable> {
  $$ProviderRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get providerKey => $composableBuilder(
    column: $table.providerKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$ProviderRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProviderRowsTable> {
  $$ProviderRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get providerKey => $composableBuilder(
    column: $table.providerKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProviderRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProviderRowsTable> {
  $$ProviderRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get providerKey => $composableBuilder(
    column: $table.providerKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ProviderRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProviderRowsTable,
          ProviderRow,
          $$ProviderRowsTableFilterComposer,
          $$ProviderRowsTableOrderingComposer,
          $$ProviderRowsTableAnnotationComposer,
          $$ProviderRowsTableCreateCompanionBuilder,
          $$ProviderRowsTableUpdateCompanionBuilder,
          (
            ProviderRow,
            BaseReferences<_$AppDatabase, $ProviderRowsTable, ProviderRow>,
          ),
          ProviderRow,
          PrefetchHooks Function()
        > {
  $$ProviderRowsTableTableManager(_$AppDatabase db, $ProviderRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProviderRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProviderRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProviderRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> providerKey = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProviderRowsCompanion(
                providerKey: providerKey,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String providerKey,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ProviderRowsCompanion.insert(
                providerKey: providerKey,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProviderRowsTable, ProviderRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ProviderRowsTable,
                    ProviderRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ProviderRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProviderRowsTable,
      ProviderRow,
      $$ProviderRowsTableFilterComposer,
      $$ProviderRowsTableOrderingComposer,
      $$ProviderRowsTableAnnotationComposer,
      $$ProviderRowsTableCreateCompanionBuilder,
      $$ProviderRowsTableUpdateCompanionBuilder,
      (
        ProviderRow,
        BaseReferences<_$AppDatabase, $ProviderRowsTable, ProviderRow>,
      ),
      ProviderRow,
      PrefetchHooks Function()
    >;
typedef $$ProviderGroupRowsTableCreateCompanionBuilder =
    ProviderGroupRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$ProviderGroupRowsTableUpdateCompanionBuilder =
    ProviderGroupRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$ProviderGroupRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ProviderGroupRowsTable> {
  $$ProviderGroupRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$ProviderGroupRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProviderGroupRowsTable> {
  $$ProviderGroupRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProviderGroupRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProviderGroupRowsTable> {
  $$ProviderGroupRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ProviderGroupRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProviderGroupRowsTable,
          ProviderGroupRow,
          $$ProviderGroupRowsTableFilterComposer,
          $$ProviderGroupRowsTableOrderingComposer,
          $$ProviderGroupRowsTableAnnotationComposer,
          $$ProviderGroupRowsTableCreateCompanionBuilder,
          $$ProviderGroupRowsTableUpdateCompanionBuilder,
          (
            ProviderGroupRow,
            BaseReferences<
              _$AppDatabase,
              $ProviderGroupRowsTable,
              ProviderGroupRow
            >,
          ),
          ProviderGroupRow,
          PrefetchHooks Function()
        > {
  $$ProviderGroupRowsTableTableManager(
    _$AppDatabase db,
    $ProviderGroupRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProviderGroupRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProviderGroupRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProviderGroupRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProviderGroupRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ProviderGroupRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProviderGroupRowsTable, ProviderGroupRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ProviderGroupRowsTable,
                    ProviderGroupRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ProviderGroupRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProviderGroupRowsTable,
      ProviderGroupRow,
      $$ProviderGroupRowsTableFilterComposer,
      $$ProviderGroupRowsTableOrderingComposer,
      $$ProviderGroupRowsTableAnnotationComposer,
      $$ProviderGroupRowsTableCreateCompanionBuilder,
      $$ProviderGroupRowsTableUpdateCompanionBuilder,
      (
        ProviderGroupRow,
        BaseReferences<
          _$AppDatabase,
          $ProviderGroupRowsTable,
          ProviderGroupRow
        >,
      ),
      ProviderGroupRow,
      PrefetchHooks Function()
    >;
typedef $$McpServerRowsTableCreateCompanionBuilder =
    McpServerRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$McpServerRowsTableUpdateCompanionBuilder =
    McpServerRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$McpServerRowsTableFilterComposer
    extends Composer<_$AppDatabase, $McpServerRowsTable> {
  $$McpServerRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$McpServerRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $McpServerRowsTable> {
  $$McpServerRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$McpServerRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $McpServerRowsTable> {
  $$McpServerRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$McpServerRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $McpServerRowsTable,
          McpServerRow,
          $$McpServerRowsTableFilterComposer,
          $$McpServerRowsTableOrderingComposer,
          $$McpServerRowsTableAnnotationComposer,
          $$McpServerRowsTableCreateCompanionBuilder,
          $$McpServerRowsTableUpdateCompanionBuilder,
          (
            McpServerRow,
            BaseReferences<_$AppDatabase, $McpServerRowsTable, McpServerRow>,
          ),
          McpServerRow,
          PrefetchHooks Function()
        > {
  $$McpServerRowsTableTableManager(_$AppDatabase db, $McpServerRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$McpServerRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$McpServerRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$McpServerRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => McpServerRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => McpServerRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$McpServerRowsTable, McpServerRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $McpServerRowsTable,
                    McpServerRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$McpServerRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $McpServerRowsTable,
      McpServerRow,
      $$McpServerRowsTableFilterComposer,
      $$McpServerRowsTableOrderingComposer,
      $$McpServerRowsTableAnnotationComposer,
      $$McpServerRowsTableCreateCompanionBuilder,
      $$McpServerRowsTableUpdateCompanionBuilder,
      (
        McpServerRow,
        BaseReferences<_$AppDatabase, $McpServerRowsTable, McpServerRow>,
      ),
      McpServerRow,
      PrefetchHooks Function()
    >;
typedef $$WorldBookRowsTableCreateCompanionBuilder =
    WorldBookRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$WorldBookRowsTableUpdateCompanionBuilder =
    WorldBookRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$WorldBookRowsTableFilterComposer
    extends Composer<_$AppDatabase, $WorldBookRowsTable> {
  $$WorldBookRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$WorldBookRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $WorldBookRowsTable> {
  $$WorldBookRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WorldBookRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $WorldBookRowsTable> {
  $$WorldBookRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$WorldBookRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $WorldBookRowsTable,
          WorldBookRow,
          $$WorldBookRowsTableFilterComposer,
          $$WorldBookRowsTableOrderingComposer,
          $$WorldBookRowsTableAnnotationComposer,
          $$WorldBookRowsTableCreateCompanionBuilder,
          $$WorldBookRowsTableUpdateCompanionBuilder,
          (
            WorldBookRow,
            BaseReferences<_$AppDatabase, $WorldBookRowsTable, WorldBookRow>,
          ),
          WorldBookRow,
          PrefetchHooks Function()
        > {
  $$WorldBookRowsTableTableManager(_$AppDatabase db, $WorldBookRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WorldBookRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WorldBookRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WorldBookRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WorldBookRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => WorldBookRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WorldBookRowsTable, WorldBookRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $WorldBookRowsTable,
                    WorldBookRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WorldBookRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $WorldBookRowsTable,
      WorldBookRow,
      $$WorldBookRowsTableFilterComposer,
      $$WorldBookRowsTableOrderingComposer,
      $$WorldBookRowsTableAnnotationComposer,
      $$WorldBookRowsTableCreateCompanionBuilder,
      $$WorldBookRowsTableUpdateCompanionBuilder,
      (
        WorldBookRow,
        BaseReferences<_$AppDatabase, $WorldBookRowsTable, WorldBookRow>,
      ),
      WorldBookRow,
      PrefetchHooks Function()
    >;
typedef $$AssistantMemoryRowsTableCreateCompanionBuilder =
    AssistantMemoryRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String assistantId,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$AssistantMemoryRowsTableUpdateCompanionBuilder =
    AssistantMemoryRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> assistantId,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$AssistantMemoryRowsTableFilterComposer
    extends Composer<_$AppDatabase, $AssistantMemoryRowsTable> {
  $$AssistantMemoryRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$AssistantMemoryRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $AssistantMemoryRowsTable> {
  $$AssistantMemoryRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AssistantMemoryRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AssistantMemoryRowsTable> {
  $$AssistantMemoryRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AssistantMemoryRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AssistantMemoryRowsTable,
          AssistantMemoryRow,
          $$AssistantMemoryRowsTableFilterComposer,
          $$AssistantMemoryRowsTableOrderingComposer,
          $$AssistantMemoryRowsTableAnnotationComposer,
          $$AssistantMemoryRowsTableCreateCompanionBuilder,
          $$AssistantMemoryRowsTableUpdateCompanionBuilder,
          (
            AssistantMemoryRow,
            BaseReferences<
              _$AppDatabase,
              $AssistantMemoryRowsTable,
              AssistantMemoryRow
            >,
          ),
          AssistantMemoryRow,
          PrefetchHooks Function()
        > {
  $$AssistantMemoryRowsTableTableManager(
    _$AppDatabase db,
    $AssistantMemoryRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AssistantMemoryRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AssistantMemoryRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AssistantMemoryRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> assistantId = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AssistantMemoryRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                assistantId: assistantId,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String assistantId,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AssistantMemoryRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                assistantId: assistantId,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AssistantMemoryRowsTable, AssistantMemoryRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $AssistantMemoryRowsTable,
                    AssistantMemoryRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AssistantMemoryRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AssistantMemoryRowsTable,
      AssistantMemoryRow,
      $$AssistantMemoryRowsTableFilterComposer,
      $$AssistantMemoryRowsTableOrderingComposer,
      $$AssistantMemoryRowsTableAnnotationComposer,
      $$AssistantMemoryRowsTableCreateCompanionBuilder,
      $$AssistantMemoryRowsTableUpdateCompanionBuilder,
      (
        AssistantMemoryRow,
        BaseReferences<
          _$AppDatabase,
          $AssistantMemoryRowsTable,
          AssistantMemoryRow
        >,
      ),
      AssistantMemoryRow,
      PrefetchHooks Function()
    >;
typedef $$QuickPhraseRowsTableCreateCompanionBuilder =
    QuickPhraseRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$QuickPhraseRowsTableUpdateCompanionBuilder =
    QuickPhraseRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$QuickPhraseRowsTableFilterComposer
    extends Composer<_$AppDatabase, $QuickPhraseRowsTable> {
  $$QuickPhraseRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$QuickPhraseRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $QuickPhraseRowsTable> {
  $$QuickPhraseRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$QuickPhraseRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $QuickPhraseRowsTable> {
  $$QuickPhraseRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$QuickPhraseRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $QuickPhraseRowsTable,
          QuickPhraseRow,
          $$QuickPhraseRowsTableFilterComposer,
          $$QuickPhraseRowsTableOrderingComposer,
          $$QuickPhraseRowsTableAnnotationComposer,
          $$QuickPhraseRowsTableCreateCompanionBuilder,
          $$QuickPhraseRowsTableUpdateCompanionBuilder,
          (
            QuickPhraseRow,
            BaseReferences<
              _$AppDatabase,
              $QuickPhraseRowsTable,
              QuickPhraseRow
            >,
          ),
          QuickPhraseRow,
          PrefetchHooks Function()
        > {
  $$QuickPhraseRowsTableTableManager(
    _$AppDatabase db,
    $QuickPhraseRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QuickPhraseRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QuickPhraseRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QuickPhraseRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => QuickPhraseRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => QuickPhraseRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$QuickPhraseRowsTable, QuickPhraseRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $QuickPhraseRowsTable,
                    QuickPhraseRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$QuickPhraseRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $QuickPhraseRowsTable,
      QuickPhraseRow,
      $$QuickPhraseRowsTableFilterComposer,
      $$QuickPhraseRowsTableOrderingComposer,
      $$QuickPhraseRowsTableAnnotationComposer,
      $$QuickPhraseRowsTableCreateCompanionBuilder,
      $$QuickPhraseRowsTableUpdateCompanionBuilder,
      (
        QuickPhraseRow,
        BaseReferences<_$AppDatabase, $QuickPhraseRowsTable, QuickPhraseRow>,
      ),
      QuickPhraseRow,
      PrefetchHooks Function()
    >;
typedef $$SearchServiceRowsTableCreateCompanionBuilder =
    SearchServiceRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$SearchServiceRowsTableUpdateCompanionBuilder =
    SearchServiceRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$SearchServiceRowsTableFilterComposer
    extends Composer<_$AppDatabase, $SearchServiceRowsTable> {
  $$SearchServiceRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$SearchServiceRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $SearchServiceRowsTable> {
  $$SearchServiceRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SearchServiceRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SearchServiceRowsTable> {
  $$SearchServiceRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$SearchServiceRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SearchServiceRowsTable,
          SearchServiceRow,
          $$SearchServiceRowsTableFilterComposer,
          $$SearchServiceRowsTableOrderingComposer,
          $$SearchServiceRowsTableAnnotationComposer,
          $$SearchServiceRowsTableCreateCompanionBuilder,
          $$SearchServiceRowsTableUpdateCompanionBuilder,
          (
            SearchServiceRow,
            BaseReferences<
              _$AppDatabase,
              $SearchServiceRowsTable,
              SearchServiceRow
            >,
          ),
          SearchServiceRow,
          PrefetchHooks Function()
        > {
  $$SearchServiceRowsTableTableManager(
    _$AppDatabase db,
    $SearchServiceRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SearchServiceRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SearchServiceRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SearchServiceRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SearchServiceRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => SearchServiceRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SearchServiceRowsTable, SearchServiceRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SearchServiceRowsTable,
                    SearchServiceRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SearchServiceRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SearchServiceRowsTable,
      SearchServiceRow,
      $$SearchServiceRowsTableFilterComposer,
      $$SearchServiceRowsTableOrderingComposer,
      $$SearchServiceRowsTableAnnotationComposer,
      $$SearchServiceRowsTableCreateCompanionBuilder,
      $$SearchServiceRowsTableUpdateCompanionBuilder,
      (
        SearchServiceRow,
        BaseReferences<
          _$AppDatabase,
          $SearchServiceRowsTable,
          SearchServiceRow
        >,
      ),
      SearchServiceRow,
      PrefetchHooks Function()
    >;
typedef $$TtsServiceRowsTableCreateCompanionBuilder =
    TtsServiceRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$TtsServiceRowsTableUpdateCompanionBuilder =
    TtsServiceRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$TtsServiceRowsTableFilterComposer
    extends Composer<_$AppDatabase, $TtsServiceRowsTable> {
  $$TtsServiceRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$TtsServiceRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $TtsServiceRowsTable> {
  $$TtsServiceRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TtsServiceRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TtsServiceRowsTable> {
  $$TtsServiceRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TtsServiceRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TtsServiceRowsTable,
          TtsServiceRow,
          $$TtsServiceRowsTableFilterComposer,
          $$TtsServiceRowsTableOrderingComposer,
          $$TtsServiceRowsTableAnnotationComposer,
          $$TtsServiceRowsTableCreateCompanionBuilder,
          $$TtsServiceRowsTableUpdateCompanionBuilder,
          (
            TtsServiceRow,
            BaseReferences<_$AppDatabase, $TtsServiceRowsTable, TtsServiceRow>,
          ),
          TtsServiceRow,
          PrefetchHooks Function()
        > {
  $$TtsServiceRowsTableTableManager(
    _$AppDatabase db,
    $TtsServiceRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TtsServiceRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TtsServiceRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TtsServiceRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TtsServiceRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => TtsServiceRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TtsServiceRowsTable, TtsServiceRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $TtsServiceRowsTable,
                    TtsServiceRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TtsServiceRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TtsServiceRowsTable,
      TtsServiceRow,
      $$TtsServiceRowsTableFilterComposer,
      $$TtsServiceRowsTableOrderingComposer,
      $$TtsServiceRowsTableAnnotationComposer,
      $$TtsServiceRowsTableCreateCompanionBuilder,
      $$TtsServiceRowsTableUpdateCompanionBuilder,
      (
        TtsServiceRow,
        BaseReferences<_$AppDatabase, $TtsServiceRowsTable, TtsServiceRow>,
      ),
      TtsServiceRow,
      PrefetchHooks Function()
    >;
typedef $$InstructionInjectionRowsTableCreateCompanionBuilder =
    InstructionInjectionRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$InstructionInjectionRowsTableUpdateCompanionBuilder =
    InstructionInjectionRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$InstructionInjectionRowsTableFilterComposer
    extends Composer<_$AppDatabase, $InstructionInjectionRowsTable> {
  $$InstructionInjectionRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$InstructionInjectionRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $InstructionInjectionRowsTable> {
  $$InstructionInjectionRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$InstructionInjectionRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $InstructionInjectionRowsTable> {
  $$InstructionInjectionRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$InstructionInjectionRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $InstructionInjectionRowsTable,
          InstructionInjectionRow,
          $$InstructionInjectionRowsTableFilterComposer,
          $$InstructionInjectionRowsTableOrderingComposer,
          $$InstructionInjectionRowsTableAnnotationComposer,
          $$InstructionInjectionRowsTableCreateCompanionBuilder,
          $$InstructionInjectionRowsTableUpdateCompanionBuilder,
          (
            InstructionInjectionRow,
            BaseReferences<
              _$AppDatabase,
              $InstructionInjectionRowsTable,
              InstructionInjectionRow
            >,
          ),
          InstructionInjectionRow,
          PrefetchHooks Function()
        > {
  $$InstructionInjectionRowsTableTableManager(
    _$AppDatabase db,
    $InstructionInjectionRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$InstructionInjectionRowsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$InstructionInjectionRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$InstructionInjectionRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => InstructionInjectionRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => InstructionInjectionRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $InstructionInjectionRowsTable,
                    InstructionInjectionRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $InstructionInjectionRowsTable,
                    InstructionInjectionRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$InstructionInjectionRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $InstructionInjectionRowsTable,
      InstructionInjectionRow,
      $$InstructionInjectionRowsTableFilterComposer,
      $$InstructionInjectionRowsTableOrderingComposer,
      $$InstructionInjectionRowsTableAnnotationComposer,
      $$InstructionInjectionRowsTableCreateCompanionBuilder,
      $$InstructionInjectionRowsTableUpdateCompanionBuilder,
      (
        InstructionInjectionRow,
        BaseReferences<
          _$AppDatabase,
          $InstructionInjectionRowsTable,
          InstructionInjectionRow
        >,
      ),
      InstructionInjectionRow,
      PrefetchHooks Function()
    >;
typedef $$AssistantTagRowsTableCreateCompanionBuilder =
    AssistantTagRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$AssistantTagRowsTableUpdateCompanionBuilder =
    AssistantTagRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$AssistantTagRowsTableFilterComposer
    extends Composer<_$AppDatabase, $AssistantTagRowsTable> {
  $$AssistantTagRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$AssistantTagRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $AssistantTagRowsTable> {
  $$AssistantTagRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AssistantTagRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AssistantTagRowsTable> {
  $$AssistantTagRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AssistantTagRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AssistantTagRowsTable,
          AssistantTagRow,
          $$AssistantTagRowsTableFilterComposer,
          $$AssistantTagRowsTableOrderingComposer,
          $$AssistantTagRowsTableAnnotationComposer,
          $$AssistantTagRowsTableCreateCompanionBuilder,
          $$AssistantTagRowsTableUpdateCompanionBuilder,
          (
            AssistantTagRow,
            BaseReferences<
              _$AppDatabase,
              $AssistantTagRowsTable,
              AssistantTagRow
            >,
          ),
          AssistantTagRow,
          PrefetchHooks Function()
        > {
  $$AssistantTagRowsTableTableManager(
    _$AppDatabase db,
    $AssistantTagRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AssistantTagRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AssistantTagRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AssistantTagRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AssistantTagRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AssistantTagRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AssistantTagRowsTable, AssistantTagRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AssistantTagRowsTable,
                    AssistantTagRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AssistantTagRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AssistantTagRowsTable,
      AssistantTagRow,
      $$AssistantTagRowsTableFilterComposer,
      $$AssistantTagRowsTableOrderingComposer,
      $$AssistantTagRowsTableAnnotationComposer,
      $$AssistantTagRowsTableCreateCompanionBuilder,
      $$AssistantTagRowsTableUpdateCompanionBuilder,
      (
        AssistantTagRow,
        BaseReferences<_$AppDatabase, $AssistantTagRowsTable, AssistantTagRow>,
      ),
      AssistantTagRow,
      PrefetchHooks Function()
    >;
typedef $$PreferenceRowsTableCreateCompanionBuilder =
    PreferenceRowsCompanion Function({
      required String key,
      required String value,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$PreferenceRowsTableUpdateCompanionBuilder =
    PreferenceRowsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$PreferenceRowsTableFilterComposer
    extends Composer<_$AppDatabase, $PreferenceRowsTable> {
  $$PreferenceRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$PreferenceRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $PreferenceRowsTable> {
  $$PreferenceRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PreferenceRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PreferenceRowsTable> {
  $$PreferenceRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$PreferenceRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PreferenceRowsTable,
          PreferenceRow,
          $$PreferenceRowsTableFilterComposer,
          $$PreferenceRowsTableOrderingComposer,
          $$PreferenceRowsTableAnnotationComposer,
          $$PreferenceRowsTableCreateCompanionBuilder,
          $$PreferenceRowsTableUpdateCompanionBuilder,
          (
            PreferenceRow,
            BaseReferences<_$AppDatabase, $PreferenceRowsTable, PreferenceRow>,
          ),
          PreferenceRow,
          PrefetchHooks Function()
        > {
  $$PreferenceRowsTableTableManager(
    _$AppDatabase db,
    $PreferenceRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PreferenceRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PreferenceRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PreferenceRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PreferenceRowsCompanion(
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => PreferenceRowsCompanion.insert(
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PreferenceRowsTable, PreferenceRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $PreferenceRowsTable,
                    PreferenceRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PreferenceRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PreferenceRowsTable,
      PreferenceRow,
      $$PreferenceRowsTableFilterComposer,
      $$PreferenceRowsTableOrderingComposer,
      $$PreferenceRowsTableAnnotationComposer,
      $$PreferenceRowsTableCreateCompanionBuilder,
      $$PreferenceRowsTableUpdateCompanionBuilder,
      (
        PreferenceRow,
        BaseReferences<_$AppDatabase, $PreferenceRowsTable, PreferenceRow>,
      ),
      PreferenceRow,
      PrefetchHooks Function()
    >;
typedef $$MemoryEntryRowsTableCreateCompanionBuilder =
    MemoryEntryRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String scope,
      Value<String?> assistantId,
      required String type,
      required String status,
      required String content,
      required String contentNormalized,
      required DateTime entryCreatedAt,
      required DateTime entryUpdatedAt,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$MemoryEntryRowsTableUpdateCompanionBuilder =
    MemoryEntryRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> scope,
      Value<String?> assistantId,
      Value<String> type,
      Value<String> status,
      Value<String> content,
      Value<String> contentNormalized,
      Value<DateTime> entryCreatedAt,
      Value<DateTime> entryUpdatedAt,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$MemoryEntryRowsTableFilterComposer
    extends Composer<_$AppDatabase, $MemoryEntryRowsTable> {
  $$MemoryEntryRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentNormalized => $composableBuilder(
    column: $table.contentNormalized,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get entryCreatedAt =>
      $composableBuilder(
        column: $table.entryCreatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get entryUpdatedAt =>
      $composableBuilder(
        column: $table.entryUpdatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$MemoryEntryRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $MemoryEntryRowsTable> {
  $$MemoryEntryRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentNormalized => $composableBuilder(
    column: $table.contentNormalized,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get entryCreatedAt => $composableBuilder(
    column: $table.entryCreatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get entryUpdatedAt => $composableBuilder(
    column: $table.entryUpdatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MemoryEntryRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MemoryEntryRowsTable> {
  $$MemoryEntryRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get contentNormalized => $composableBuilder(
    column: $table.contentNormalized,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DateTime, int> get entryCreatedAt =>
      $composableBuilder(
        column: $table.entryCreatedAt,
        builder: (column) => column,
      );

  GeneratedColumnWithTypeConverter<DateTime, int> get entryUpdatedAt =>
      $composableBuilder(
        column: $table.entryUpdatedAt,
        builder: (column) => column,
      );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$MemoryEntryRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MemoryEntryRowsTable,
          MemoryEntryRow,
          $$MemoryEntryRowsTableFilterComposer,
          $$MemoryEntryRowsTableOrderingComposer,
          $$MemoryEntryRowsTableAnnotationComposer,
          $$MemoryEntryRowsTableCreateCompanionBuilder,
          $$MemoryEntryRowsTableUpdateCompanionBuilder,
          (
            MemoryEntryRow,
            BaseReferences<
              _$AppDatabase,
              $MemoryEntryRowsTable,
              MemoryEntryRow
            >,
          ),
          MemoryEntryRow,
          PrefetchHooks Function()
        > {
  $$MemoryEntryRowsTableTableManager(
    _$AppDatabase db,
    $MemoryEntryRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MemoryEntryRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MemoryEntryRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MemoryEntryRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> scope = const Value.absent(),
                Value<String?> assistantId = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> contentNormalized = const Value.absent(),
                Value<DateTime> entryCreatedAt = const Value.absent(),
                Value<DateTime> entryUpdatedAt = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MemoryEntryRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                scope: scope,
                assistantId: assistantId,
                type: type,
                status: status,
                content: content,
                contentNormalized: contentNormalized,
                entryCreatedAt: entryCreatedAt,
                entryUpdatedAt: entryUpdatedAt,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String scope,
                Value<String?> assistantId = const Value.absent(),
                required String type,
                required String status,
                required String content,
                required String contentNormalized,
                required DateTime entryCreatedAt,
                required DateTime entryUpdatedAt,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => MemoryEntryRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                scope: scope,
                assistantId: assistantId,
                type: type,
                status: status,
                content: content,
                contentNormalized: contentNormalized,
                entryCreatedAt: entryCreatedAt,
                entryUpdatedAt: entryUpdatedAt,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MemoryEntryRowsTable, MemoryEntryRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $MemoryEntryRowsTable,
                    MemoryEntryRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MemoryEntryRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MemoryEntryRowsTable,
      MemoryEntryRow,
      $$MemoryEntryRowsTableFilterComposer,
      $$MemoryEntryRowsTableOrderingComposer,
      $$MemoryEntryRowsTableAnnotationComposer,
      $$MemoryEntryRowsTableCreateCompanionBuilder,
      $$MemoryEntryRowsTableUpdateCompanionBuilder,
      (
        MemoryEntryRow,
        BaseReferences<_$AppDatabase, $MemoryEntryRowsTable, MemoryEntryRow>,
      ),
      MemoryEntryRow,
      PrefetchHooks Function()
    >;
typedef $$UserProfileFieldRowsTableCreateCompanionBuilder =
    UserProfileFieldRowsCompanion Function({
      required String id,
      required int sortOrder,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$UserProfileFieldRowsTableUpdateCompanionBuilder =
    UserProfileFieldRowsCompanion Function({
      Value<String> id,
      Value<int> sortOrder,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$UserProfileFieldRowsTableFilterComposer
    extends Composer<_$AppDatabase, $UserProfileFieldRowsTable> {
  $$UserProfileFieldRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$UserProfileFieldRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $UserProfileFieldRowsTable> {
  $$UserProfileFieldRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UserProfileFieldRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $UserProfileFieldRowsTable> {
  $$UserProfileFieldRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$UserProfileFieldRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $UserProfileFieldRowsTable,
          UserProfileFieldRow,
          $$UserProfileFieldRowsTableFilterComposer,
          $$UserProfileFieldRowsTableOrderingComposer,
          $$UserProfileFieldRowsTableAnnotationComposer,
          $$UserProfileFieldRowsTableCreateCompanionBuilder,
          $$UserProfileFieldRowsTableUpdateCompanionBuilder,
          (
            UserProfileFieldRow,
            BaseReferences<
              _$AppDatabase,
              $UserProfileFieldRowsTable,
              UserProfileFieldRow
            >,
          ),
          UserProfileFieldRow,
          PrefetchHooks Function()
        > {
  $$UserProfileFieldRowsTableTableManager(
    _$AppDatabase db,
    $UserProfileFieldRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UserProfileFieldRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UserProfileFieldRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$UserProfileFieldRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UserProfileFieldRowsCompanion(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sortOrder,
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => UserProfileFieldRowsCompanion.insert(
                id: id,
                sortOrder: sortOrder,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UserProfileFieldRowsTable, UserProfileFieldRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $UserProfileFieldRowsTable,
                    UserProfileFieldRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UserProfileFieldRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $UserProfileFieldRowsTable,
      UserProfileFieldRow,
      $$UserProfileFieldRowsTableFilterComposer,
      $$UserProfileFieldRowsTableOrderingComposer,
      $$UserProfileFieldRowsTableAnnotationComposer,
      $$UserProfileFieldRowsTableCreateCompanionBuilder,
      $$UserProfileFieldRowsTableUpdateCompanionBuilder,
      (
        UserProfileFieldRow,
        BaseReferences<
          _$AppDatabase,
          $UserProfileFieldRowsTable,
          UserProfileFieldRow
        >,
      ),
      UserProfileFieldRow,
      PrefetchHooks Function()
    >;
typedef $$MessagePromptRowsTableCreateCompanionBuilder =
    MessagePromptRowsCompanion Function({
      required String revisionId,
      required String conversationId,
      required String payload,
      Value<bool> carriesMemorySnapshot,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$MessagePromptRowsTableUpdateCompanionBuilder =
    MessagePromptRowsCompanion Function({
      Value<String> revisionId,
      Value<String> conversationId,
      Value<String> payload,
      Value<bool> carriesMemorySnapshot,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$MessagePromptRowsTableFilterComposer
    extends Composer<_$AppDatabase, $MessagePromptRowsTable> {
  $$MessagePromptRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get carriesMemorySnapshot => $composableBuilder(
    column: $table.carriesMemorySnapshot,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$MessagePromptRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $MessagePromptRowsTable> {
  $$MessagePromptRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get carriesMemorySnapshot => $composableBuilder(
    column: $table.carriesMemorySnapshot,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MessagePromptRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MessagePromptRowsTable> {
  $$MessagePromptRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get revisionId => $composableBuilder(
    column: $table.revisionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<bool> get carriesMemorySnapshot => $composableBuilder(
    column: $table.carriesMemorySnapshot,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$MessagePromptRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MessagePromptRowsTable,
          MessagePromptRow,
          $$MessagePromptRowsTableFilterComposer,
          $$MessagePromptRowsTableOrderingComposer,
          $$MessagePromptRowsTableAnnotationComposer,
          $$MessagePromptRowsTableCreateCompanionBuilder,
          $$MessagePromptRowsTableUpdateCompanionBuilder,
          (
            MessagePromptRow,
            BaseReferences<
              _$AppDatabase,
              $MessagePromptRowsTable,
              MessagePromptRow
            >,
          ),
          MessagePromptRow,
          PrefetchHooks Function()
        > {
  $$MessagePromptRowsTableTableManager(
    _$AppDatabase db,
    $MessagePromptRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessagePromptRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessagePromptRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessagePromptRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> revisionId = const Value.absent(),
                Value<String> conversationId = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<bool> carriesMemorySnapshot = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MessagePromptRowsCompanion(
                revisionId: revisionId,
                conversationId: conversationId,
                payload: payload,
                carriesMemorySnapshot: carriesMemorySnapshot,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String revisionId,
                required String conversationId,
                required String payload,
                Value<bool> carriesMemorySnapshot = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => MessagePromptRowsCompanion.insert(
                revisionId: revisionId,
                conversationId: conversationId,
                payload: payload,
                carriesMemorySnapshot: carriesMemorySnapshot,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MessagePromptRowsTable, MessagePromptRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $MessagePromptRowsTable,
                    MessagePromptRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MessagePromptRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MessagePromptRowsTable,
      MessagePromptRow,
      $$MessagePromptRowsTableFilterComposer,
      $$MessagePromptRowsTableOrderingComposer,
      $$MessagePromptRowsTableAnnotationComposer,
      $$MessagePromptRowsTableCreateCompanionBuilder,
      $$MessagePromptRowsTableUpdateCompanionBuilder,
      (
        MessagePromptRow,
        BaseReferences<
          _$AppDatabase,
          $MessagePromptRowsTable,
          MessagePromptRow
        >,
      ),
      MessagePromptRow,
      PrefetchHooks Function()
    >;
typedef $$TombstoneRowsTableCreateCompanionBuilder =
    TombstoneRowsCompanion Function({
      required String scope,
      required String entityId,
      required DateTime deletedAt,
      Value<String> payload,
      Value<int> rowid,
    });
typedef $$TombstoneRowsTableUpdateCompanionBuilder =
    TombstoneRowsCompanion Function({
      Value<String> scope,
      Value<String> entityId,
      Value<DateTime> deletedAt,
      Value<String> payload,
      Value<int> rowid,
    });

class $$TombstoneRowsTableFilterComposer
    extends Composer<_$AppDatabase, $TombstoneRowsTable> {
  $$TombstoneRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get deletedAt =>
      $composableBuilder(
        column: $table.deletedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TombstoneRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $TombstoneRowsTable> {
  $$TombstoneRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TombstoneRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TombstoneRowsTable> {
  $$TombstoneRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);
}

class $$TombstoneRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TombstoneRowsTable,
          TombstoneRow,
          $$TombstoneRowsTableFilterComposer,
          $$TombstoneRowsTableOrderingComposer,
          $$TombstoneRowsTableAnnotationComposer,
          $$TombstoneRowsTableCreateCompanionBuilder,
          $$TombstoneRowsTableUpdateCompanionBuilder,
          (
            TombstoneRow,
            BaseReferences<_$AppDatabase, $TombstoneRowsTable, TombstoneRow>,
          ),
          TombstoneRow,
          PrefetchHooks Function()
        > {
  $$TombstoneRowsTableTableManager(_$AppDatabase db, $TombstoneRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TombstoneRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TombstoneRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TombstoneRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> scope = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<DateTime> deletedAt = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TombstoneRowsCompanion(
                scope: scope,
                entityId: entityId,
                deletedAt: deletedAt,
                payload: payload,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String scope,
                required String entityId,
                required DateTime deletedAt,
                Value<String> payload = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TombstoneRowsCompanion.insert(
                scope: scope,
                entityId: entityId,
                deletedAt: deletedAt,
                payload: payload,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TombstoneRowsTable, TombstoneRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $TombstoneRowsTable,
                    TombstoneRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TombstoneRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TombstoneRowsTable,
      TombstoneRow,
      $$TombstoneRowsTableFilterComposer,
      $$TombstoneRowsTableOrderingComposer,
      $$TombstoneRowsTableAnnotationComposer,
      $$TombstoneRowsTableCreateCompanionBuilder,
      $$TombstoneRowsTableUpdateCompanionBuilder,
      (
        TombstoneRow,
        BaseReferences<_$AppDatabase, $TombstoneRowsTable, TombstoneRow>,
      ),
      TombstoneRow,
      PrefetchHooks Function()
    >;
typedef $$ExtensionEntityRowsTableCreateCompanionBuilder =
    ExtensionEntityRowsCompanion Function({
      required String kind,
      required String id,
      required int sortOrder,
      Value<String?> ownerId,
      required String payload,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$ExtensionEntityRowsTableUpdateCompanionBuilder =
    ExtensionEntityRowsCompanion Function({
      Value<String> kind,
      Value<String> id,
      Value<int> sortOrder,
      Value<String?> ownerId,
      Value<String> payload,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$ExtensionEntityRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ExtensionEntityRowsTable> {
  $$ExtensionEntityRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$ExtensionEntityRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ExtensionEntityRowsTable> {
  $$ExtensionEntityRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ExtensionEntityRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExtensionEntityRowsTable> {
  $$ExtensionEntityRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ExtensionEntityRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExtensionEntityRowsTable,
          ExtensionEntityRow,
          $$ExtensionEntityRowsTableFilterComposer,
          $$ExtensionEntityRowsTableOrderingComposer,
          $$ExtensionEntityRowsTableAnnotationComposer,
          $$ExtensionEntityRowsTableCreateCompanionBuilder,
          $$ExtensionEntityRowsTableUpdateCompanionBuilder,
          (
            ExtensionEntityRow,
            BaseReferences<
              _$AppDatabase,
              $ExtensionEntityRowsTable,
              ExtensionEntityRow
            >,
          ),
          ExtensionEntityRow,
          PrefetchHooks Function()
        > {
  $$ExtensionEntityRowsTableTableManager(
    _$AppDatabase db,
    $ExtensionEntityRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExtensionEntityRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExtensionEntityRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ExtensionEntityRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> kind = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String?> ownerId = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExtensionEntityRowsCompanion(
                kind: kind,
                id: id,
                sortOrder: sortOrder,
                ownerId: ownerId,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String kind,
                required String id,
                required int sortOrder,
                Value<String?> ownerId = const Value.absent(),
                required String payload,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ExtensionEntityRowsCompanion.insert(
                kind: kind,
                id: id,
                sortOrder: sortOrder,
                ownerId: ownerId,
                payload: payload,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ExtensionEntityRowsTable, ExtensionEntityRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ExtensionEntityRowsTable,
                    ExtensionEntityRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ExtensionEntityRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExtensionEntityRowsTable,
      ExtensionEntityRow,
      $$ExtensionEntityRowsTableFilterComposer,
      $$ExtensionEntityRowsTableOrderingComposer,
      $$ExtensionEntityRowsTableAnnotationComposer,
      $$ExtensionEntityRowsTableCreateCompanionBuilder,
      $$ExtensionEntityRowsTableUpdateCompanionBuilder,
      (
        ExtensionEntityRow,
        BaseReferences<
          _$AppDatabase,
          $ExtensionEntityRowsTable,
          ExtensionEntityRow
        >,
      ),
      ExtensionEntityRow,
      PrefetchHooks Function()
    >;
typedef $$GenerationTopicRowsTableCreateCompanionBuilder =
    GenerationTopicRowsCompanion Function({
      required String id,
      required String title,
      required GenerationTitleSource titleSource,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$GenerationTopicRowsTableUpdateCompanionBuilder =
    GenerationTopicRowsCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<GenerationTitleSource> titleSource,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

final class $$GenerationTopicRowsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $GenerationTopicRowsTable,
          GenerationTopicRow
        > {
  $$GenerationTopicRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<
    $GenerationBatchRowsTable,
    List<GenerationBatchRow>
  >
  _generationBatchRowsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.generationBatchRows,
        aliasName: 'generation_topic_rows__id__generation_batch_rows__topic_id',
      );

  $$GenerationBatchRowsTableProcessedTableManager get generationBatchRowsRefs {
    final manager = $$GenerationBatchRowsTableTableManager(
      $_db,
      $_db.generationBatchRows,
    ).filter((f) => f.topicId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _generationBatchRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$GenerationTopicRowsTableFilterComposer
    extends Composer<_$AppDatabase, $GenerationTopicRowsTable> {
  $$GenerationTopicRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<
    GenerationTitleSource,
    GenerationTitleSource,
    String
  >
  get titleSource => $composableBuilder(
    column: $table.titleSource,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get updatedAt =>
      $composableBuilder(
        column: $table.updatedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  Expression<bool> generationBatchRowsRefs(
    Expression<bool> Function($$GenerationBatchRowsTableFilterComposer f) f,
  ) {
    final $$GenerationBatchRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.generationBatchRows,
      getReferencedColumn: (t) => t.topicId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$GenerationBatchRowsTableFilterComposer(
            $db: $db,
            $table: $db.generationBatchRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$GenerationTopicRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $GenerationTopicRowsTable> {
  $$GenerationTopicRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get titleSource => $composableBuilder(
    column: $table.titleSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$GenerationTopicRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $GenerationTopicRowsTable> {
  $$GenerationTopicRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumnWithTypeConverter<GenerationTitleSource, String>
  get titleSource => $composableBuilder(
    column: $table.titleSource,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> generationBatchRowsRefs<T extends Object>(
    Expression<T> Function($$GenerationBatchRowsTableAnnotationComposer a) f,
  ) {
    final $$GenerationBatchRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.generationBatchRows,
          getReferencedColumn: (t) => t.topicId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenerationBatchRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.generationBatchRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$GenerationTopicRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $GenerationTopicRowsTable,
          GenerationTopicRow,
          $$GenerationTopicRowsTableFilterComposer,
          $$GenerationTopicRowsTableOrderingComposer,
          $$GenerationTopicRowsTableAnnotationComposer,
          $$GenerationTopicRowsTableCreateCompanionBuilder,
          $$GenerationTopicRowsTableUpdateCompanionBuilder,
          (GenerationTopicRow, $$GenerationTopicRowsTableReferences),
          GenerationTopicRow,
          PrefetchHooks Function({bool generationBatchRowsRefs})
        > {
  $$GenerationTopicRowsTableTableManager(
    _$AppDatabase db,
    $GenerationTopicRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GenerationTopicRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GenerationTopicRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$GenerationTopicRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<GenerationTitleSource> titleSource = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GenerationTopicRowsCompanion(
                id: id,
                title: title,
                titleSource: titleSource,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required GenerationTitleSource titleSource,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => GenerationTopicRowsCompanion.insert(
                id: id,
                title: title,
                titleSource: titleSource,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GenerationTopicRowsTable, GenerationTopicRow>(
                    table,
                  ),
                  $$GenerationTopicRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({generationBatchRowsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (generationBatchRowsRefs) db.generationBatchRows,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (generationBatchRowsRefs)
                    await $_getPrefetchedDataByColumns<
                      GenerationTopicRow,
                      $GenerationTopicRowsTable,
                      GenerationBatchRow,
                      $GenerationBatchRowsTable
                    >(
                      currentTable: table,
                      referencedTable: $$GenerationTopicRowsTableReferences
                          ._generationBatchRowsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$GenerationTopicRowsTableReferences(
                            db,
                            table,
                            p0,
                          ).generationBatchRowsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'topic_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$GenerationTopicRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $GenerationTopicRowsTable,
      GenerationTopicRow,
      $$GenerationTopicRowsTableFilterComposer,
      $$GenerationTopicRowsTableOrderingComposer,
      $$GenerationTopicRowsTableAnnotationComposer,
      $$GenerationTopicRowsTableCreateCompanionBuilder,
      $$GenerationTopicRowsTableUpdateCompanionBuilder,
      (GenerationTopicRow, $$GenerationTopicRowsTableReferences),
      GenerationTopicRow,
      PrefetchHooks Function({bool generationBatchRowsRefs})
    >;
typedef $$GenerationBatchRowsTableCreateCompanionBuilder =
    GenerationBatchRowsCompanion Function({
      required String id,
      Value<String?> topicId,
      required String providerId,
      required String modelId,
      required MediaMode mode,
      required String prompt,
      Value<String?> negativePrompt,
      required String paramsJson,
      required String referencesJson,
      required GenerationStatus status,
      Value<String?> errorJson,
      required GenerationSource source,
      Value<String?> parentItemId,
      Value<String?> conversationId,
      Value<String?> messageId,
      required DateTime createdAt,
      Value<DateTime?> startedAt,
      Value<DateTime?> finishedAt,
      Value<int> rowid,
    });
typedef $$GenerationBatchRowsTableUpdateCompanionBuilder =
    GenerationBatchRowsCompanion Function({
      Value<String> id,
      Value<String?> topicId,
      Value<String> providerId,
      Value<String> modelId,
      Value<MediaMode> mode,
      Value<String> prompt,
      Value<String?> negativePrompt,
      Value<String> paramsJson,
      Value<String> referencesJson,
      Value<GenerationStatus> status,
      Value<String?> errorJson,
      Value<GenerationSource> source,
      Value<String?> parentItemId,
      Value<String?> conversationId,
      Value<String?> messageId,
      Value<DateTime> createdAt,
      Value<DateTime?> startedAt,
      Value<DateTime?> finishedAt,
      Value<int> rowid,
    });

final class $$GenerationBatchRowsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $GenerationBatchRowsTable,
          GenerationBatchRow
        > {
  $$GenerationBatchRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $GenerationTopicRowsTable _topicIdTable(_$AppDatabase db) =>
      db.generationTopicRows.createAlias(
        'generation_batch_rows__topic_id__generation_topic_rows__id',
      );

  $$GenerationTopicRowsTableProcessedTableManager? get topicId {
    final $_column = $_itemColumn<String>('topic_id');
    if ($_column == null) return null;
    final manager = $$GenerationTopicRowsTableTableManager(
      $_db,
      $_db.generationTopicRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_topicIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$GenerationItemRowsTable, List<GenerationItemRow>>
  _generationItemRowsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.generationItemRows,
        aliasName: 'generation_batch_rows__id__generation_item_rows__batch_id',
      );

  $$GenerationItemRowsTableProcessedTableManager get generationItemRowsRefs {
    final manager = $$GenerationItemRowsTableTableManager(
      $_db,
      $_db.generationItemRows,
    ).filter((f) => f.batchId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _generationItemRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$GenerationBatchRowsTableFilterComposer
    extends Composer<_$AppDatabase, $GenerationBatchRowsTable> {
  $$GenerationBatchRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<MediaMode, MediaMode, String> get mode =>
      $composableBuilder(
        column: $table.mode,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get prompt => $composableBuilder(
    column: $table.prompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get negativePrompt => $composableBuilder(
    column: $table.negativePrompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paramsJson => $composableBuilder(
    column: $table.paramsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get referencesJson => $composableBuilder(
    column: $table.referencesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<GenerationStatus, GenerationStatus, String>
  get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get errorJson => $composableBuilder(
    column: $table.errorJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<GenerationSource, GenerationSource, String>
  get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get parentItemId => $composableBuilder(
    column: $table.parentItemId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime?, DateTime, int> get startedAt =>
      $composableBuilder(
        column: $table.startedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<DateTime?, DateTime, int> get finishedAt =>
      $composableBuilder(
        column: $table.finishedAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  $$GenerationTopicRowsTableFilterComposer get topicId {
    final $$GenerationTopicRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.topicId,
      referencedTable: $db.generationTopicRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$GenerationTopicRowsTableFilterComposer(
            $db: $db,
            $table: $db.generationTopicRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> generationItemRowsRefs(
    Expression<bool> Function($$GenerationItemRowsTableFilterComposer f) f,
  ) {
    final $$GenerationItemRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.generationItemRows,
      getReferencedColumn: (t) => t.batchId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$GenerationItemRowsTableFilterComposer(
            $db: $db,
            $table: $db.generationItemRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$GenerationBatchRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $GenerationBatchRowsTable> {
  $$GenerationBatchRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mode => $composableBuilder(
    column: $table.mode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get prompt => $composableBuilder(
    column: $table.prompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get negativePrompt => $composableBuilder(
    column: $table.negativePrompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paramsJson => $composableBuilder(
    column: $table.paramsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get referencesJson => $composableBuilder(
    column: $table.referencesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorJson => $composableBuilder(
    column: $table.errorJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentItemId => $composableBuilder(
    column: $table.parentItemId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$GenerationTopicRowsTableOrderingComposer get topicId {
    final $$GenerationTopicRowsTableOrderingComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.topicId,
          referencedTable: $db.generationTopicRows,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenerationTopicRowsTableOrderingComposer(
                $db: $db,
                $table: $db.generationTopicRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$GenerationBatchRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $GenerationBatchRowsTable> {
  $$GenerationBatchRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get modelId =>
      $composableBuilder(column: $table.modelId, builder: (column) => column);

  GeneratedColumnWithTypeConverter<MediaMode, String> get mode =>
      $composableBuilder(column: $table.mode, builder: (column) => column);

  GeneratedColumn<String> get prompt =>
      $composableBuilder(column: $table.prompt, builder: (column) => column);

  GeneratedColumn<String> get negativePrompt => $composableBuilder(
    column: $table.negativePrompt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get paramsJson => $composableBuilder(
    column: $table.paramsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get referencesJson => $composableBuilder(
    column: $table.referencesJson,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<GenerationStatus, String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get errorJson =>
      $composableBuilder(column: $table.errorJson, builder: (column) => column);

  GeneratedColumnWithTypeConverter<GenerationSource, String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get parentItemId => $composableBuilder(
    column: $table.parentItemId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime?, int> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime?, int> get finishedAt =>
      $composableBuilder(
        column: $table.finishedAt,
        builder: (column) => column,
      );

  $$GenerationTopicRowsTableAnnotationComposer get topicId {
    final $$GenerationTopicRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.topicId,
          referencedTable: $db.generationTopicRows,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenerationTopicRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.generationTopicRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }

  Expression<T> generationItemRowsRefs<T extends Object>(
    Expression<T> Function($$GenerationItemRowsTableAnnotationComposer a) f,
  ) {
    final $$GenerationItemRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.generationItemRows,
          getReferencedColumn: (t) => t.batchId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenerationItemRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.generationItemRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$GenerationBatchRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $GenerationBatchRowsTable,
          GenerationBatchRow,
          $$GenerationBatchRowsTableFilterComposer,
          $$GenerationBatchRowsTableOrderingComposer,
          $$GenerationBatchRowsTableAnnotationComposer,
          $$GenerationBatchRowsTableCreateCompanionBuilder,
          $$GenerationBatchRowsTableUpdateCompanionBuilder,
          (GenerationBatchRow, $$GenerationBatchRowsTableReferences),
          GenerationBatchRow,
          PrefetchHooks Function({bool topicId, bool generationItemRowsRefs})
        > {
  $$GenerationBatchRowsTableTableManager(
    _$AppDatabase db,
    $GenerationBatchRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GenerationBatchRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GenerationBatchRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$GenerationBatchRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> topicId = const Value.absent(),
                Value<String> providerId = const Value.absent(),
                Value<String> modelId = const Value.absent(),
                Value<MediaMode> mode = const Value.absent(),
                Value<String> prompt = const Value.absent(),
                Value<String?> negativePrompt = const Value.absent(),
                Value<String> paramsJson = const Value.absent(),
                Value<String> referencesJson = const Value.absent(),
                Value<GenerationStatus> status = const Value.absent(),
                Value<String?> errorJson = const Value.absent(),
                Value<GenerationSource> source = const Value.absent(),
                Value<String?> parentItemId = const Value.absent(),
                Value<String?> conversationId = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime?> startedAt = const Value.absent(),
                Value<DateTime?> finishedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GenerationBatchRowsCompanion(
                id: id,
                topicId: topicId,
                providerId: providerId,
                modelId: modelId,
                mode: mode,
                prompt: prompt,
                negativePrompt: negativePrompt,
                paramsJson: paramsJson,
                referencesJson: referencesJson,
                status: status,
                errorJson: errorJson,
                source: source,
                parentItemId: parentItemId,
                conversationId: conversationId,
                messageId: messageId,
                createdAt: createdAt,
                startedAt: startedAt,
                finishedAt: finishedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> topicId = const Value.absent(),
                required String providerId,
                required String modelId,
                required MediaMode mode,
                required String prompt,
                Value<String?> negativePrompt = const Value.absent(),
                required String paramsJson,
                required String referencesJson,
                required GenerationStatus status,
                Value<String?> errorJson = const Value.absent(),
                required GenerationSource source,
                Value<String?> parentItemId = const Value.absent(),
                Value<String?> conversationId = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                required DateTime createdAt,
                Value<DateTime?> startedAt = const Value.absent(),
                Value<DateTime?> finishedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GenerationBatchRowsCompanion.insert(
                id: id,
                topicId: topicId,
                providerId: providerId,
                modelId: modelId,
                mode: mode,
                prompt: prompt,
                negativePrompt: negativePrompt,
                paramsJson: paramsJson,
                referencesJson: referencesJson,
                status: status,
                errorJson: errorJson,
                source: source,
                parentItemId: parentItemId,
                conversationId: conversationId,
                messageId: messageId,
                createdAt: createdAt,
                startedAt: startedAt,
                finishedAt: finishedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GenerationBatchRowsTable, GenerationBatchRow>(
                    table,
                  ),
                  $$GenerationBatchRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({topicId = false, generationItemRowsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (generationItemRowsRefs) db.generationItemRows,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (topicId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.topicId,
                                    referencedTable:
                                        $$GenerationBatchRowsTableReferences
                                            ._topicIdTable(db),
                                    referencedColumn:
                                        $$GenerationBatchRowsTableReferences
                                            ._topicIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (generationItemRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          GenerationBatchRow,
                          $GenerationBatchRowsTable,
                          GenerationItemRow,
                          $GenerationItemRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$GenerationBatchRowsTableReferences
                              ._generationItemRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$GenerationBatchRowsTableReferences(
                                db,
                                table,
                                p0,
                              ).generationItemRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'batch_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$GenerationBatchRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $GenerationBatchRowsTable,
      GenerationBatchRow,
      $$GenerationBatchRowsTableFilterComposer,
      $$GenerationBatchRowsTableOrderingComposer,
      $$GenerationBatchRowsTableAnnotationComposer,
      $$GenerationBatchRowsTableCreateCompanionBuilder,
      $$GenerationBatchRowsTableUpdateCompanionBuilder,
      (GenerationBatchRow, $$GenerationBatchRowsTableReferences),
      GenerationBatchRow,
      PrefetchHooks Function({bool topicId, bool generationItemRowsRefs})
    >;
typedef $$GenerationItemRowsTableCreateCompanionBuilder =
    GenerationItemRowsCompanion Function({
      required String id,
      required String batchId,
      required int ordinal,
      required MediaMode mode,
      required String path,
      Value<String?> thumbnailPath,
      Value<int?> width,
      Value<int?> height,
      Value<int?> durationMs,
      required String mime,
      required int byteSize,
      Value<String?> revisedPrompt,
      Value<bool> favorite,
      required GenerationItemStatus status,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$GenerationItemRowsTableUpdateCompanionBuilder =
    GenerationItemRowsCompanion Function({
      Value<String> id,
      Value<String> batchId,
      Value<int> ordinal,
      Value<MediaMode> mode,
      Value<String> path,
      Value<String?> thumbnailPath,
      Value<int?> width,
      Value<int?> height,
      Value<int?> durationMs,
      Value<String> mime,
      Value<int> byteSize,
      Value<String?> revisedPrompt,
      Value<bool> favorite,
      Value<GenerationItemStatus> status,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

final class $$GenerationItemRowsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $GenerationItemRowsTable,
          GenerationItemRow
        > {
  $$GenerationItemRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $GenerationBatchRowsTable _batchIdTable(_$AppDatabase db) => db
      .generationBatchRows
      .createAlias('generation_item_rows__batch_id__generation_batch_rows__id');

  $$GenerationBatchRowsTableProcessedTableManager get batchId {
    final $_column = $_itemColumn<String>('batch_id')!;

    final manager = $$GenerationBatchRowsTableTableManager(
      $_db,
      $_db.generationBatchRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_batchIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$GenerationItemRowsTableFilterComposer
    extends Composer<_$AppDatabase, $GenerationItemRowsTable> {
  $$GenerationItemRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ordinal => $composableBuilder(
    column: $table.ordinal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<MediaMode, MediaMode, String> get mode =>
      $composableBuilder(
        column: $table.mode,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get width => $composableBuilder(
    column: $table.width,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get height => $composableBuilder(
    column: $table.height,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mime => $composableBuilder(
    column: $table.mime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get revisedPrompt => $composableBuilder(
    column: $table.revisedPrompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<
    GenerationItemStatus,
    GenerationItemStatus,
    String
  >
  get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  $$GenerationBatchRowsTableFilterComposer get batchId {
    final $$GenerationBatchRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.batchId,
      referencedTable: $db.generationBatchRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$GenerationBatchRowsTableFilterComposer(
            $db: $db,
            $table: $db.generationBatchRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$GenerationItemRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $GenerationItemRowsTable> {
  $$GenerationItemRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ordinal => $composableBuilder(
    column: $table.ordinal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mode => $composableBuilder(
    column: $table.mode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get width => $composableBuilder(
    column: $table.width,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get height => $composableBuilder(
    column: $table.height,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mime => $composableBuilder(
    column: $table.mime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get revisedPrompt => $composableBuilder(
    column: $table.revisedPrompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$GenerationBatchRowsTableOrderingComposer get batchId {
    final $$GenerationBatchRowsTableOrderingComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.batchId,
          referencedTable: $db.generationBatchRows,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenerationBatchRowsTableOrderingComposer(
                $db: $db,
                $table: $db.generationBatchRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$GenerationItemRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $GenerationItemRowsTable> {
  $$GenerationItemRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get ordinal =>
      $composableBuilder(column: $table.ordinal, builder: (column) => column);

  GeneratedColumnWithTypeConverter<MediaMode, String> get mode =>
      $composableBuilder(column: $table.mode, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => column,
  );

  GeneratedColumn<int> get width =>
      $composableBuilder(column: $table.width, builder: (column) => column);

  GeneratedColumn<int> get height =>
      $composableBuilder(column: $table.height, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mime =>
      $composableBuilder(column: $table.mime, builder: (column) => column);

  GeneratedColumn<int> get byteSize =>
      $composableBuilder(column: $table.byteSize, builder: (column) => column);

  GeneratedColumn<String> get revisedPrompt => $composableBuilder(
    column: $table.revisedPrompt,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => column);

  GeneratedColumnWithTypeConverter<GenerationItemStatus, String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$GenerationBatchRowsTableAnnotationComposer get batchId {
    final $$GenerationBatchRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.batchId,
          referencedTable: $db.generationBatchRows,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$GenerationBatchRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.generationBatchRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$GenerationItemRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $GenerationItemRowsTable,
          GenerationItemRow,
          $$GenerationItemRowsTableFilterComposer,
          $$GenerationItemRowsTableOrderingComposer,
          $$GenerationItemRowsTableAnnotationComposer,
          $$GenerationItemRowsTableCreateCompanionBuilder,
          $$GenerationItemRowsTableUpdateCompanionBuilder,
          (GenerationItemRow, $$GenerationItemRowsTableReferences),
          GenerationItemRow,
          PrefetchHooks Function({bool batchId})
        > {
  $$GenerationItemRowsTableTableManager(
    _$AppDatabase db,
    $GenerationItemRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GenerationItemRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GenerationItemRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GenerationItemRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> batchId = const Value.absent(),
                Value<int> ordinal = const Value.absent(),
                Value<MediaMode> mode = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<String?> thumbnailPath = const Value.absent(),
                Value<int?> width = const Value.absent(),
                Value<int?> height = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<String> mime = const Value.absent(),
                Value<int> byteSize = const Value.absent(),
                Value<String?> revisedPrompt = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<GenerationItemStatus> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GenerationItemRowsCompanion(
                id: id,
                batchId: batchId,
                ordinal: ordinal,
                mode: mode,
                path: path,
                thumbnailPath: thumbnailPath,
                width: width,
                height: height,
                durationMs: durationMs,
                mime: mime,
                byteSize: byteSize,
                revisedPrompt: revisedPrompt,
                favorite: favorite,
                status: status,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String batchId,
                required int ordinal,
                required MediaMode mode,
                required String path,
                Value<String?> thumbnailPath = const Value.absent(),
                Value<int?> width = const Value.absent(),
                Value<int?> height = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                required String mime,
                required int byteSize,
                Value<String?> revisedPrompt = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                required GenerationItemStatus status,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => GenerationItemRowsCompanion.insert(
                id: id,
                batchId: batchId,
                ordinal: ordinal,
                mode: mode,
                path: path,
                thumbnailPath: thumbnailPath,
                width: width,
                height: height,
                durationMs: durationMs,
                mime: mime,
                byteSize: byteSize,
                revisedPrompt: revisedPrompt,
                favorite: favorite,
                status: status,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GenerationItemRowsTable, GenerationItemRow>(
                    table,
                  ),
                  $$GenerationItemRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({batchId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (batchId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.batchId,
                                referencedTable:
                                    $$GenerationItemRowsTableReferences
                                        ._batchIdTable(db),
                                referencedColumn:
                                    $$GenerationItemRowsTableReferences
                                        ._batchIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$GenerationItemRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $GenerationItemRowsTable,
      GenerationItemRow,
      $$GenerationItemRowsTableFilterComposer,
      $$GenerationItemRowsTableOrderingComposer,
      $$GenerationItemRowsTableAnnotationComposer,
      $$GenerationItemRowsTableCreateCompanionBuilder,
      $$GenerationItemRowsTableUpdateCompanionBuilder,
      (GenerationItemRow, $$GenerationItemRowsTableReferences),
      GenerationItemRow,
      PrefetchHooks Function({bool batchId})
    >;
typedef $$UsageEventRowsTableCreateCompanionBuilder =
    UsageEventRowsCompanion Function({
      Value<int> id,
      required DateTime timestamp,
      required int localDay,
      required String purpose,
      required String providerId,
      required String modelId,
      Value<String> assistantId,
      Value<String?> conversationId,
      Value<String?> messageId,
      Value<int> inputTokens,
      Value<int> outputTokens,
      Value<int> cacheReadTokens,
      Value<int> cacheWriteTokens,
      Value<int> reasoningTokens,
      Value<bool> estimated,
      Value<String> status,
      Value<int?> durationMs,
      Value<int?> ttftMs,
      Value<int?> costMicros,
      Value<String?> currency,
      Value<String> source,
      Value<String?> mediaRequestId,
      Value<String?> mediaUsageJson,
    });
typedef $$UsageEventRowsTableUpdateCompanionBuilder =
    UsageEventRowsCompanion Function({
      Value<int> id,
      Value<DateTime> timestamp,
      Value<int> localDay,
      Value<String> purpose,
      Value<String> providerId,
      Value<String> modelId,
      Value<String> assistantId,
      Value<String?> conversationId,
      Value<String?> messageId,
      Value<int> inputTokens,
      Value<int> outputTokens,
      Value<int> cacheReadTokens,
      Value<int> cacheWriteTokens,
      Value<int> reasoningTokens,
      Value<bool> estimated,
      Value<String> status,
      Value<int?> durationMs,
      Value<int?> ttftMs,
      Value<int?> costMicros,
      Value<String?> currency,
      Value<String> source,
      Value<String?> mediaRequestId,
      Value<String?> mediaUsageJson,
    });

class $$UsageEventRowsTableFilterComposer
    extends Composer<_$AppDatabase, $UsageEventRowsTable> {
  $$UsageEventRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get timestamp =>
      $composableBuilder(
        column: $table.timestamp,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<int> get localDay => $composableBuilder(
    column: $table.localDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get purpose => $composableBuilder(
    column: $table.purpose,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cacheWriteTokens => $composableBuilder(
    column: $table.cacheWriteTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get estimated => $composableBuilder(
    column: $table.estimated,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ttftMs => $composableBuilder(
    column: $table.ttftMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get costMicros => $composableBuilder(
    column: $table.costMicros,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaRequestId => $composableBuilder(
    column: $table.mediaRequestId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaUsageJson => $composableBuilder(
    column: $table.mediaUsageJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UsageEventRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $UsageEventRowsTable> {
  $$UsageEventRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get timestamp => $composableBuilder(
    column: $table.timestamp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get localDay => $composableBuilder(
    column: $table.localDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get purpose => $composableBuilder(
    column: $table.purpose,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cacheWriteTokens => $composableBuilder(
    column: $table.cacheWriteTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get estimated => $composableBuilder(
    column: $table.estimated,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ttftMs => $composableBuilder(
    column: $table.ttftMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get costMicros => $composableBuilder(
    column: $table.costMicros,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaRequestId => $composableBuilder(
    column: $table.mediaRequestId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaUsageJson => $composableBuilder(
    column: $table.mediaUsageJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UsageEventRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $UsageEventRowsTable> {
  $$UsageEventRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get timestamp =>
      $composableBuilder(column: $table.timestamp, builder: (column) => column);

  GeneratedColumn<int> get localDay =>
      $composableBuilder(column: $table.localDay, builder: (column) => column);

  GeneratedColumn<String> get purpose =>
      $composableBuilder(column: $table.purpose, builder: (column) => column);

  GeneratedColumn<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get modelId =>
      $composableBuilder(column: $table.modelId, builder: (column) => column);

  GeneratedColumn<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cacheWriteTokens => $composableBuilder(
    column: $table.cacheWriteTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get estimated =>
      $composableBuilder(column: $table.estimated, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get ttftMs =>
      $composableBuilder(column: $table.ttftMs, builder: (column) => column);

  GeneratedColumn<int> get costMicros => $composableBuilder(
    column: $table.costMicros,
    builder: (column) => column,
  );

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get mediaRequestId => $composableBuilder(
    column: $table.mediaRequestId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mediaUsageJson => $composableBuilder(
    column: $table.mediaUsageJson,
    builder: (column) => column,
  );
}

class $$UsageEventRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $UsageEventRowsTable,
          UsageEventRow,
          $$UsageEventRowsTableFilterComposer,
          $$UsageEventRowsTableOrderingComposer,
          $$UsageEventRowsTableAnnotationComposer,
          $$UsageEventRowsTableCreateCompanionBuilder,
          $$UsageEventRowsTableUpdateCompanionBuilder,
          (
            UsageEventRow,
            BaseReferences<_$AppDatabase, $UsageEventRowsTable, UsageEventRow>,
          ),
          UsageEventRow,
          PrefetchHooks Function()
        > {
  $$UsageEventRowsTableTableManager(
    _$AppDatabase db,
    $UsageEventRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UsageEventRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UsageEventRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UsageEventRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<DateTime> timestamp = const Value.absent(),
                Value<int> localDay = const Value.absent(),
                Value<String> purpose = const Value.absent(),
                Value<String> providerId = const Value.absent(),
                Value<String> modelId = const Value.absent(),
                Value<String> assistantId = const Value.absent(),
                Value<String?> conversationId = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                Value<int> inputTokens = const Value.absent(),
                Value<int> outputTokens = const Value.absent(),
                Value<int> cacheReadTokens = const Value.absent(),
                Value<int> cacheWriteTokens = const Value.absent(),
                Value<int> reasoningTokens = const Value.absent(),
                Value<bool> estimated = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<int?> ttftMs = const Value.absent(),
                Value<int?> costMicros = const Value.absent(),
                Value<String?> currency = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> mediaRequestId = const Value.absent(),
                Value<String?> mediaUsageJson = const Value.absent(),
              }) => UsageEventRowsCompanion(
                id: id,
                timestamp: timestamp,
                localDay: localDay,
                purpose: purpose,
                providerId: providerId,
                modelId: modelId,
                assistantId: assistantId,
                conversationId: conversationId,
                messageId: messageId,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheReadTokens,
                cacheWriteTokens: cacheWriteTokens,
                reasoningTokens: reasoningTokens,
                estimated: estimated,
                status: status,
                durationMs: durationMs,
                ttftMs: ttftMs,
                costMicros: costMicros,
                currency: currency,
                source: source,
                mediaRequestId: mediaRequestId,
                mediaUsageJson: mediaUsageJson,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required DateTime timestamp,
                required int localDay,
                required String purpose,
                required String providerId,
                required String modelId,
                Value<String> assistantId = const Value.absent(),
                Value<String?> conversationId = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                Value<int> inputTokens = const Value.absent(),
                Value<int> outputTokens = const Value.absent(),
                Value<int> cacheReadTokens = const Value.absent(),
                Value<int> cacheWriteTokens = const Value.absent(),
                Value<int> reasoningTokens = const Value.absent(),
                Value<bool> estimated = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<int?> ttftMs = const Value.absent(),
                Value<int?> costMicros = const Value.absent(),
                Value<String?> currency = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> mediaRequestId = const Value.absent(),
                Value<String?> mediaUsageJson = const Value.absent(),
              }) => UsageEventRowsCompanion.insert(
                id: id,
                timestamp: timestamp,
                localDay: localDay,
                purpose: purpose,
                providerId: providerId,
                modelId: modelId,
                assistantId: assistantId,
                conversationId: conversationId,
                messageId: messageId,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheReadTokens,
                cacheWriteTokens: cacheWriteTokens,
                reasoningTokens: reasoningTokens,
                estimated: estimated,
                status: status,
                durationMs: durationMs,
                ttftMs: ttftMs,
                costMicros: costMicros,
                currency: currency,
                source: source,
                mediaRequestId: mediaRequestId,
                mediaUsageJson: mediaUsageJson,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UsageEventRowsTable, UsageEventRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $UsageEventRowsTable,
                    UsageEventRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UsageEventRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $UsageEventRowsTable,
      UsageEventRow,
      $$UsageEventRowsTableFilterComposer,
      $$UsageEventRowsTableOrderingComposer,
      $$UsageEventRowsTableAnnotationComposer,
      $$UsageEventRowsTableCreateCompanionBuilder,
      $$UsageEventRowsTableUpdateCompanionBuilder,
      (
        UsageEventRow,
        BaseReferences<_$AppDatabase, $UsageEventRowsTable, UsageEventRow>,
      ),
      UsageEventRow,
      PrefetchHooks Function()
    >;
typedef $$UsageDayRowsTableCreateCompanionBuilder =
    UsageDayRowsCompanion Function({
      required int localDay,
      required String providerId,
      required String modelId,
      required String purpose,
      required String assistantId,
      required String currency,
      Value<int> requests,
      Value<int> estimatedRequests,
      Value<int> inputTokens,
      Value<int> outputTokens,
      Value<int> cacheReadTokens,
      Value<int> cacheWriteTokens,
      Value<int> reasoningTokens,
      Value<int> costMicros,
      Value<int> speedTokens,
      Value<int> speedMs,
      Value<int> imageCount,
      Value<int> videoCount,
      Value<double> videoSeconds,
      Value<int> rowid,
    });
typedef $$UsageDayRowsTableUpdateCompanionBuilder =
    UsageDayRowsCompanion Function({
      Value<int> localDay,
      Value<String> providerId,
      Value<String> modelId,
      Value<String> purpose,
      Value<String> assistantId,
      Value<String> currency,
      Value<int> requests,
      Value<int> estimatedRequests,
      Value<int> inputTokens,
      Value<int> outputTokens,
      Value<int> cacheReadTokens,
      Value<int> cacheWriteTokens,
      Value<int> reasoningTokens,
      Value<int> costMicros,
      Value<int> speedTokens,
      Value<int> speedMs,
      Value<int> imageCount,
      Value<int> videoCount,
      Value<double> videoSeconds,
      Value<int> rowid,
    });

class $$UsageDayRowsTableFilterComposer
    extends Composer<_$AppDatabase, $UsageDayRowsTable> {
  $$UsageDayRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get localDay => $composableBuilder(
    column: $table.localDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get purpose => $composableBuilder(
    column: $table.purpose,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get requests => $composableBuilder(
    column: $table.requests,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get estimatedRequests => $composableBuilder(
    column: $table.estimatedRequests,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cacheWriteTokens => $composableBuilder(
    column: $table.cacheWriteTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get costMicros => $composableBuilder(
    column: $table.costMicros,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get speedTokens => $composableBuilder(
    column: $table.speedTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get speedMs => $composableBuilder(
    column: $table.speedMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get imageCount => $composableBuilder(
    column: $table.imageCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get videoCount => $composableBuilder(
    column: $table.videoCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get videoSeconds => $composableBuilder(
    column: $table.videoSeconds,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UsageDayRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $UsageDayRowsTable> {
  $$UsageDayRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get localDay => $composableBuilder(
    column: $table.localDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get purpose => $composableBuilder(
    column: $table.purpose,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get requests => $composableBuilder(
    column: $table.requests,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get estimatedRequests => $composableBuilder(
    column: $table.estimatedRequests,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cacheWriteTokens => $composableBuilder(
    column: $table.cacheWriteTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get costMicros => $composableBuilder(
    column: $table.costMicros,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get speedTokens => $composableBuilder(
    column: $table.speedTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get speedMs => $composableBuilder(
    column: $table.speedMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get imageCount => $composableBuilder(
    column: $table.imageCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get videoCount => $composableBuilder(
    column: $table.videoCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get videoSeconds => $composableBuilder(
    column: $table.videoSeconds,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UsageDayRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $UsageDayRowsTable> {
  $$UsageDayRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get localDay =>
      $composableBuilder(column: $table.localDay, builder: (column) => column);

  GeneratedColumn<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get modelId =>
      $composableBuilder(column: $table.modelId, builder: (column) => column);

  GeneratedColumn<String> get purpose =>
      $composableBuilder(column: $table.purpose, builder: (column) => column);

  GeneratedColumn<String> get assistantId => $composableBuilder(
    column: $table.assistantId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<int> get requests =>
      $composableBuilder(column: $table.requests, builder: (column) => column);

  GeneratedColumn<int> get estimatedRequests => $composableBuilder(
    column: $table.estimatedRequests,
    builder: (column) => column,
  );

  GeneratedColumn<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cacheWriteTokens => $composableBuilder(
    column: $table.cacheWriteTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get costMicros => $composableBuilder(
    column: $table.costMicros,
    builder: (column) => column,
  );

  GeneratedColumn<int> get speedTokens => $composableBuilder(
    column: $table.speedTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get speedMs =>
      $composableBuilder(column: $table.speedMs, builder: (column) => column);

  GeneratedColumn<int> get imageCount => $composableBuilder(
    column: $table.imageCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get videoCount => $composableBuilder(
    column: $table.videoCount,
    builder: (column) => column,
  );

  GeneratedColumn<double> get videoSeconds => $composableBuilder(
    column: $table.videoSeconds,
    builder: (column) => column,
  );
}

class $$UsageDayRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $UsageDayRowsTable,
          UsageDayRow,
          $$UsageDayRowsTableFilterComposer,
          $$UsageDayRowsTableOrderingComposer,
          $$UsageDayRowsTableAnnotationComposer,
          $$UsageDayRowsTableCreateCompanionBuilder,
          $$UsageDayRowsTableUpdateCompanionBuilder,
          (
            UsageDayRow,
            BaseReferences<_$AppDatabase, $UsageDayRowsTable, UsageDayRow>,
          ),
          UsageDayRow,
          PrefetchHooks Function()
        > {
  $$UsageDayRowsTableTableManager(_$AppDatabase db, $UsageDayRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UsageDayRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UsageDayRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UsageDayRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> localDay = const Value.absent(),
                Value<String> providerId = const Value.absent(),
                Value<String> modelId = const Value.absent(),
                Value<String> purpose = const Value.absent(),
                Value<String> assistantId = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<int> requests = const Value.absent(),
                Value<int> estimatedRequests = const Value.absent(),
                Value<int> inputTokens = const Value.absent(),
                Value<int> outputTokens = const Value.absent(),
                Value<int> cacheReadTokens = const Value.absent(),
                Value<int> cacheWriteTokens = const Value.absent(),
                Value<int> reasoningTokens = const Value.absent(),
                Value<int> costMicros = const Value.absent(),
                Value<int> speedTokens = const Value.absent(),
                Value<int> speedMs = const Value.absent(),
                Value<int> imageCount = const Value.absent(),
                Value<int> videoCount = const Value.absent(),
                Value<double> videoSeconds = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UsageDayRowsCompanion(
                localDay: localDay,
                providerId: providerId,
                modelId: modelId,
                purpose: purpose,
                assistantId: assistantId,
                currency: currency,
                requests: requests,
                estimatedRequests: estimatedRequests,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheReadTokens,
                cacheWriteTokens: cacheWriteTokens,
                reasoningTokens: reasoningTokens,
                costMicros: costMicros,
                speedTokens: speedTokens,
                speedMs: speedMs,
                imageCount: imageCount,
                videoCount: videoCount,
                videoSeconds: videoSeconds,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int localDay,
                required String providerId,
                required String modelId,
                required String purpose,
                required String assistantId,
                required String currency,
                Value<int> requests = const Value.absent(),
                Value<int> estimatedRequests = const Value.absent(),
                Value<int> inputTokens = const Value.absent(),
                Value<int> outputTokens = const Value.absent(),
                Value<int> cacheReadTokens = const Value.absent(),
                Value<int> cacheWriteTokens = const Value.absent(),
                Value<int> reasoningTokens = const Value.absent(),
                Value<int> costMicros = const Value.absent(),
                Value<int> speedTokens = const Value.absent(),
                Value<int> speedMs = const Value.absent(),
                Value<int> imageCount = const Value.absent(),
                Value<int> videoCount = const Value.absent(),
                Value<double> videoSeconds = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UsageDayRowsCompanion.insert(
                localDay: localDay,
                providerId: providerId,
                modelId: modelId,
                purpose: purpose,
                assistantId: assistantId,
                currency: currency,
                requests: requests,
                estimatedRequests: estimatedRequests,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheReadTokens,
                cacheWriteTokens: cacheWriteTokens,
                reasoningTokens: reasoningTokens,
                costMicros: costMicros,
                speedTokens: speedTokens,
                speedMs: speedMs,
                imageCount: imageCount,
                videoCount: videoCount,
                videoSeconds: videoSeconds,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UsageDayRowsTable, UsageDayRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $UsageDayRowsTable,
                    UsageDayRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UsageDayRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $UsageDayRowsTable,
      UsageDayRow,
      $$UsageDayRowsTableFilterComposer,
      $$UsageDayRowsTableOrderingComposer,
      $$UsageDayRowsTableAnnotationComposer,
      $$UsageDayRowsTableCreateCompanionBuilder,
      $$UsageDayRowsTableUpdateCompanionBuilder,
      (
        UsageDayRow,
        BaseReferences<_$AppDatabase, $UsageDayRowsTable, UsageDayRow>,
      ),
      UsageDayRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $GenUiSurfaceSearchTableManager get genUiSurfaceSearch =>
      $GenUiSurfaceSearchTableManager(_db, _db.genUiSurfaceSearch);
  $$ConversationRowsTableTableManager get conversationRows =>
      $$ConversationRowsTableTableManager(_db, _db.conversationRows);
  $$MessageRowsTableTableManager get messageRows =>
      $$MessageRowsTableTableManager(_db, _db.messageRows);
  $$GenUiSurfaceStateRowsTableTableManager get genUiSurfaceStateRows =>
      $$GenUiSurfaceStateRowsTableTableManager(_db, _db.genUiSurfaceStateRows);
  $$ConversationMcpServerRowsTableTableManager get conversationMcpServerRows =>
      $$ConversationMcpServerRowsTableTableManager(
        _db,
        _db.conversationMcpServerRows,
      );
  $$ChatStorageMetaRowsTableTableManager get chatStorageMetaRows =>
      $$ChatStorageMetaRowsTableTableManager(_db, _db.chatStorageMetaRows);
  $$MessagePartRowsTableTableManager get messagePartRows =>
      $$MessagePartRowsTableTableManager(_db, _db.messagePartRows);
  $$ProviderArtifactRowsTableTableManager get providerArtifactRows =>
      $$ProviderArtifactRowsTableTableManager(_db, _db.providerArtifactRows);
  $$AssetRowsTableTableManager get assetRows =>
      $$AssetRowsTableTableManager(_db, _db.assetRows);
  $$MessageAssetRowsTableTableManager get messageAssetRows =>
      $$MessageAssetRowsTableTableManager(_db, _db.messageAssetRows);
  $$AssetGcRowsTableTableManager get assetGcRows =>
      $$AssetGcRowsTableTableManager(_db, _db.assetGcRows);
  $$GcAuditRowsTableTableManager get gcAuditRows =>
      $$GcAuditRowsTableTableManager(_db, _db.gcAuditRows);
  $$AssetReferenceDirtyRowsTableTableManager get assetReferenceDirtyRows =>
      $$AssetReferenceDirtyRowsTableTableManager(
        _db,
        _db.assetReferenceDirtyRows,
      );
  $$GenerationRunRowsTableTableManager get generationRunRows =>
      $$GenerationRunRowsTableTableManager(_db, _db.generationRunRows);
  $$AssistantRowsTableTableManager get assistantRows =>
      $$AssistantRowsTableTableManager(_db, _db.assistantRows);
  $$ProviderRowsTableTableManager get providerRows =>
      $$ProviderRowsTableTableManager(_db, _db.providerRows);
  $$ProviderGroupRowsTableTableManager get providerGroupRows =>
      $$ProviderGroupRowsTableTableManager(_db, _db.providerGroupRows);
  $$McpServerRowsTableTableManager get mcpServerRows =>
      $$McpServerRowsTableTableManager(_db, _db.mcpServerRows);
  $$WorldBookRowsTableTableManager get worldBookRows =>
      $$WorldBookRowsTableTableManager(_db, _db.worldBookRows);
  $$AssistantMemoryRowsTableTableManager get assistantMemoryRows =>
      $$AssistantMemoryRowsTableTableManager(_db, _db.assistantMemoryRows);
  $$QuickPhraseRowsTableTableManager get quickPhraseRows =>
      $$QuickPhraseRowsTableTableManager(_db, _db.quickPhraseRows);
  $$SearchServiceRowsTableTableManager get searchServiceRows =>
      $$SearchServiceRowsTableTableManager(_db, _db.searchServiceRows);
  $$TtsServiceRowsTableTableManager get ttsServiceRows =>
      $$TtsServiceRowsTableTableManager(_db, _db.ttsServiceRows);
  $$InstructionInjectionRowsTableTableManager get instructionInjectionRows =>
      $$InstructionInjectionRowsTableTableManager(
        _db,
        _db.instructionInjectionRows,
      );
  $$AssistantTagRowsTableTableManager get assistantTagRows =>
      $$AssistantTagRowsTableTableManager(_db, _db.assistantTagRows);
  $$PreferenceRowsTableTableManager get preferenceRows =>
      $$PreferenceRowsTableTableManager(_db, _db.preferenceRows);
  $$MemoryEntryRowsTableTableManager get memoryEntryRows =>
      $$MemoryEntryRowsTableTableManager(_db, _db.memoryEntryRows);
  $$UserProfileFieldRowsTableTableManager get userProfileFieldRows =>
      $$UserProfileFieldRowsTableTableManager(_db, _db.userProfileFieldRows);
  $$MessagePromptRowsTableTableManager get messagePromptRows =>
      $$MessagePromptRowsTableTableManager(_db, _db.messagePromptRows);
  $$TombstoneRowsTableTableManager get tombstoneRows =>
      $$TombstoneRowsTableTableManager(_db, _db.tombstoneRows);
  $$ExtensionEntityRowsTableTableManager get extensionEntityRows =>
      $$ExtensionEntityRowsTableTableManager(_db, _db.extensionEntityRows);
  $$GenerationTopicRowsTableTableManager get generationTopicRows =>
      $$GenerationTopicRowsTableTableManager(_db, _db.generationTopicRows);
  $$GenerationBatchRowsTableTableManager get generationBatchRows =>
      $$GenerationBatchRowsTableTableManager(_db, _db.generationBatchRows);
  $$GenerationItemRowsTableTableManager get generationItemRows =>
      $$GenerationItemRowsTableTableManager(_db, _db.generationItemRows);
  $$UsageEventRowsTableTableManager get usageEventRows =>
      $$UsageEventRowsTableTableManager(_db, _db.usageEventRows);
  $$UsageDayRowsTableTableManager get usageDayRows =>
      $$UsageDayRowsTableTableManager(_db, _db.usageDayRows);
}
