// Benchmark, not a test: prints timings and asserts nothing.
// Run with: flutter test test/perf/stats_query_bench.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/utils/model_cost.dart';

const _messages = 200000;

/// What the statistics page ran against message_rows before the ledger.
const _legacyQueries = [
  'SELECT COUNT(*), COALESCE(SUM(prompt_tokens), 0), '
      'COALESCE(SUM(completion_tokens), 0), COALESCE(SUM(cached_tokens), 0) '
      'FROM message_rows',
  "SELECT strftime('%Y-%m-%d', timestamp / 1000000.0, 'unixepoch', "
      "'localtime') AS day, provider_id, COUNT(*), SUM(prompt_tokens), "
      'SUM(completion_tokens) FROM message_rows GROUP BY day, provider_id',
  'SELECT model_id, provider_id, COUNT(*), SUM(prompt_tokens), '
      'SUM(completion_tokens), SUM(CAST(json_extract(extras_json, '
      "'\$.\"tokens.cacheWrite\"') AS INTEGER)) FROM message_rows "
      'GROUP BY model_id, provider_id',
  'SELECT c.id, c.title, COUNT(*) FROM message_rows m JOIN conversation_rows '
      'c ON c.id = m.conversation_id GROUP BY c.id, c.title',
];

void main() {
  test('statistics queries on $_messages messages', () async {
    final root = await Directory.systemTemp.createTemp('stats_bench_');
    final file = File('${root.path}/bench.sqlite');
    var repository = ChatDatabaseRepository.open(file: file);
    await repository.usageLedger.queryRequests(dayStart: null, dayEnd: null);
    await repository.close();

    final raw = sqlite.sqlite3.open(file.path);
    final start = DateTime(2025, 1, 1).microsecondsSinceEpoch;
    raw.execute('BEGIN');
    final conversation = raw.prepare(
      'INSERT INTO conversation_rows (id, title, created_at, updated_at) '
      'VALUES (?, ?, ?, ?)',
    );
    for (var i = 0; i < 400; i++) {
      conversation.execute(['c$i', 'Topic $i', start, start]);
    }
    conversation.close();
    final message = raw.prepare(
      'INSERT INTO message_rows (id, conversation_id, role, timestamp, '
      'model_id, provider_id, total_tokens, prompt_tokens, completion_tokens, '
      'cached_tokens, message_order) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    );
    for (var i = 0; i < _messages; i++) {
      final assistant = i.isOdd;
      message.execute([
        'm$i',
        'c${i % 400}',
        assistant ? 'assistant' : 'user',
        start + i * 240000000,
        assistant ? 'model-${i % 7}' : null,
        assistant ? 'provider-${i % 3}' : null,
        assistant ? 5200 : null,
        assistant ? 5000 : null,
        assistant ? 200 : null,
        assistant ? 3000 : null,
        i ~/ 400,
      ]);
    }
    message.close();
    raw.execute('COMMIT');

    final legacy = Stopwatch()..start();
    for (final sql in _legacyQueries) {
      raw.select(sql);
    }
    legacy.stop();

    final backfill = Stopwatch()..start();
    raw.execute('BEGIN');
    raw.execute(AppDatabase.usageLedgerBackfillSql());
    raw.execute(AppDatabase.usageDayRebuildSql());
    raw.execute('COMMIT');
    backfill.stop();
    raw.close();

    repository = ChatDatabaseRepository.open(file: file);
    final ledger = repository.usageLedger;
    Future<int> time(int? dayStart) async {
      final watch = Stopwatch()..start();
      await ledger.queryStats(
        dayStart: dayStart,
        dayEnd: null,
        previousDayStart: null,
        previousDayEnd: null,
        heatmapStart: DateTime(2026),
        currency: const UsageCurrency(),
      );
      return watch.elapsedMilliseconds;
    }

    await time(null);
    final allTime = await time(null);
    final month = await time(20260601);
    // ignore: avoid_print
    print(
      'legacy 4 aggregates: ${legacy.elapsedMilliseconds} ms\n'
      'ledger backfill (one-time upgrade): ${backfill.elapsedMilliseconds} ms\n'
      'ledger stats, all time: $allTime ms\n'
      'ledger stats, from one month in: $month ms',
    );
    await repository.close();
    await root.delete(recursive: true);
  });
}
