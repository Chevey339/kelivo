import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/usage_ledger_repository.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/models/usage_event.dart';
import 'package:Kelivo/core/services/usage/usage_recorder.dart';

class _Ledger implements UsageLedgerRepository {
  bool locked = false;
  final written = <UsageEvent>[];

  @override
  Future<void> insertAll(List<UsageEvent> events) async {
    if (locked) throw StateError('database is locked');
    written.addAll(events);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final recorder = UsageRecorder.instance;
  late _Ledger ledger;

  UsageEvent event({String? conversationId}) => UsageEvent(
    timestamp: DateTime(2026, 7, 12),
    purpose: UsagePurpose.chat,
    providerId: 'p',
    modelId: 'm',
    usage: const TokenUsage(promptTokens: 10, completionTokens: 1),
    assistantId: 'a',
    conversationId: conversationId,
    messageId: 'message',
  );

  setUp(() => recorder.attach(ledger = _Ledger()));
  tearDown(() async {
    recorder.isTemporaryConversation = null;
    await recorder.detach();
  });

  test('a failed write is kept for the next one', () async {
    ledger.locked = true;
    recorder.record(event());
    await recorder.flush();
    expect(ledger.written, isEmpty);

    ledger.locked = false;
    recorder.record(event());
    await recorder.flush();
    expect(ledger.written, hasLength(2));
  });

  test('a temporary conversation leaves no link on its requests', () async {
    recorder.isTemporaryConversation = (id) => id == 'temporary';
    recorder
      ..record(event(conversationId: 'temporary'))
      ..record(event(conversationId: 'kept'));
    await recorder.flush();

    final [temporary, kept] = ledger.written;
    expect(temporary.conversationId, isNull);
    expect(temporary.messageId, isNull);
    expect(temporary.assistantId, 'a');
    expect(temporary.usage.promptTokens, 10);
    expect(kept.conversationId, 'kept');
    expect(kept.messageId, 'message');
  });
}
