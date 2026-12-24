class TokenUsage {
  /// Dispatch instant for a priced request. Aggregates have no single instant.
  final int? dispatchedAtMicros;

  DateTime? get dispatchedAt => dispatchedAtMicros == null
      ? null
      : DateTime.fromMicrosecondsSinceEpoch(dispatchedAtMicros!, isUtc: true);

  /// Total input, including cache reads and cache writes.
  int get promptTokens => _promptTokens ?? 0;

  /// Total output, including reasoning tokens.
  int get completionTokens => _completionTokens ?? 0;
  int get cachedTokens => _cachedTokens ?? 0;
  int get reasoningTokens => _reasoningTokens ?? 0;
  int get cacheWriteTokens => _cacheWriteTokens ?? 0;
  int get totalTokens => _totalTokens ?? promptTokens + completionTokens;

  bool get hasOnlyTotal =>
      promptTokens == 0 && completionTokens == 0 && totalTokens > 0;

  /// A two-request reply can be split exactly using its final request. Older
  /// messages may not have saved any other request boundaries.
  List<TokenUsage>? splitPair(TokenUsage? last) {
    if (last == null || last.hasOnlyTotal || hasOnlyTotal) return null;
    final first = TokenUsage(
      promptTokens: promptTokens - last.promptTokens,
      completionTokens: completionTokens - last.completionTokens,
      cachedTokens: cachedTokens - last.cachedTokens,
      cacheWriteTokens: cacheWriteTokens - last.cacheWriteTokens,
      reasoningTokens: reasoningTokens - last.reasoningTokens,
    );
    if (first.promptTokens < 0 ||
        first.completionTokens < 0 ||
        first.cachedTokens < 0 ||
        first.cacheWriteTokens < 0 ||
        first.totalTokens <= 0 ||
        last.totalTokens <= 0 ||
        totalTokens > first.totalTokens + last.totalTokens) {
      return null;
    }
    return [first, last];
  }

  // Null means absent from a partial update; zero is a reported value.
  final int? _promptTokens;
  final int? _completionTokens;
  final int? _cachedTokens;
  final int? _reasoningTokens;
  final int? _cacheWriteTokens;
  final int? _totalTokens;

  bool get hasReportedTokens =>
      _promptTokens != null ||
      _completionTokens != null ||
      _cachedTokens != null ||
      _reasoningTokens != null ||
      _cacheWriteTokens != null ||
      _totalTokens != null;

  const TokenUsage({
    this.dispatchedAtMicros,
    this._promptTokens,
    this._completionTokens,
    this._cachedTokens,
    this._reasoningTokens,
    this._cacheWriteTokens,
    this._totalTokens,
  });

  TokenUsage copyWith({
    int? dispatchedAtMicros,
    int? promptTokens,
    int? completionTokens,
    int? cachedTokens,
    int? reasoningTokens,
    int? cacheWriteTokens,
    int? totalTokens,
  }) {
    return merge(
      TokenUsage(
        dispatchedAtMicros: dispatchedAtMicros,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        cachedTokens: cachedTokens,
        reasoningTokens: reasoningTokens,
        cacheWriteTokens: cacheWriteTokens,
        totalTokens: totalTokens,
      ),
    );
  }

  /// A reported total and one side of the split determine the other side.
  /// A total alone does not tell us how much was input or output.
  TokenUsage withInferredSplit() {
    final input = promptTokens;
    final output = completionTokens;
    final total = totalTokens;
    if (total > input + output) {
      if (_promptTokens != null && _completionTokens == null) {
        return copyWith(completionTokens: total - input, totalTokens: total);
      }
      if (_completionTokens != null && _promptTokens == null) {
        return copyWith(promptTokens: total - output, totalTokens: total);
      }
    }
    return this;
  }

  /// Merges a partial update within one request, including explicitly reported
  /// zeros. A new tool round replaces the old round with [asSnapshot] instead.
  TokenUsage merge(TokenUsage other) {
    final prompt = other._promptTokens ?? _promptTokens;
    final completion = other._completionTokens ?? _completionTokens;
    final splitUpdated =
        other._promptTokens != null || other._completionTokens != null;
    return TokenUsage(
      dispatchedAtMicros: other.dispatchedAtMicros ?? dispatchedAtMicros,
      promptTokens: prompt,
      completionTokens: completion,
      cachedTokens: other._cachedTokens ?? _cachedTokens,
      reasoningTokens: other._reasoningTokens ?? _reasoningTokens,
      cacheWriteTokens: other._cacheWriteTokens ?? _cacheWriteTokens,
      totalTokens: other._totalTokens ?? (splitUpdated ? null : _totalTokens),
    );
  }

  /// Completes this round's snapshot so omitted counters cannot leak in from
  /// an earlier tool round when consumers receive the next Usage chunk.
  TokenUsage asSnapshot() {
    final split = withInferredSplit();
    return TokenUsage(
      dispatchedAtMicros: dispatchedAtMicros,
      promptTokens: split.promptTokens,
      completionTokens: split.completionTokens,
      cachedTokens: cachedTokens,
      reasoningTokens: reasoningTokens,
      cacheWriteTokens: cacheWriteTokens,
      totalTokens: totalTokens,
    );
  }

  /// Adds separate API requests. Within one request, use [merge] instead.
  TokenUsage operator +(TokenUsage other) => TokenUsage(
    promptTokens: promptTokens + other.promptTokens,
    completionTokens: completionTokens + other.completionTokens,
    cachedTokens: cachedTokens + other.cachedTokens,
    reasoningTokens: reasoningTokens + other.reasoningTokens,
    cacheWriteTokens: cacheWriteTokens + other.cacheWriteTokens,
    totalTokens: totalTokens + other.totalTokens,
  );

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (dispatchedAtMicros != null) 'dispatchedAtMicros': dispatchedAtMicros,
      if (_promptTokens != null) 'promptTokens': _promptTokens,
      if (_completionTokens != null) 'completionTokens': _completionTokens,
      if (_cachedTokens != null) 'cachedTokens': _cachedTokens,
      if (_reasoningTokens != null) 'reasoningTokens': _reasoningTokens,
      if (_cacheWriteTokens != null) 'cacheWriteTokens': _cacheWriteTokens,
      if (_totalTokens != null) 'totalTokens': _totalTokens,
    };
  }

  factory TokenUsage.fromJson(Map<String, dynamic> json) {
    int? read(String key) {
      final value = json[key];
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value);
      return null;
    }

    final instant = read('dispatchedAtMicros');
    return TokenUsage(
      dispatchedAtMicros:
          instant != null && instant >= 0 && instant < 8640000000000000000
          ? instant
          : null,
      promptTokens: read('promptTokens'),
      completionTokens: read('completionTokens'),
      cachedTokens: read('cachedTokens'),
      reasoningTokens: read('reasoningTokens'),
      cacheWriteTokens: read('cacheWriteTokens'),
      totalTokens: read('totalTokens'),
    );
  }

  static List<TokenUsage> decodeList(Object? raw) => raw is List
      ? [
          for (final item in raw)
            if (item is Map<String, dynamic>) TokenUsage.fromJson(item),
        ]
      : const [];
}
