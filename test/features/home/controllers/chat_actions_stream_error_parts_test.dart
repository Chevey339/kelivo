import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk_handler.dart';
import 'package:Kelivo/features/home/controllers/chat_actions.dart';
import 'package:Kelivo/features/home/services/assistant_tool_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'tool guard retains completed exchanges when the rest of a batch was stopped',
    () {
      final handler = StreamChunkHandler()
        ..handle(const TextDelta(id: 'answer', text: 'Checking'))
        ..handle(const ToolCallStart(id: 'done', toolName: 'write_file'))
        ..handle(const ToolCallEnd('done'))
        ..handle(const ToolCallStart(id: 'waiting', toolName: 'write_file'))
        ..handle(const ToolCallEnd('waiting'))
        ..handle(const ToolCallResult(id: 'done', output: 'saved'))
        ..handle(const ToolCallStart(id: 'cut', toolName: 'write_file'))
        ..handle(const ToolCallDelta(id: 'cut', inputDelta: '{"path":'));
      final parts = ChatActions.assistantPartsForStreamError(
        parts: handler.parts,
        partialContent: 'Checking',
        errorText: 'interrupted',
        discardPendingTools: true,
      );
      expect(parts.whereType<ToolCallPart>(), hasLength(1));
      final history = buildAssistantToolHistory(parts);
      expect(history.messages, hasLength(2));
      expect(history.messages.first['content'], 'Checking');
      expect(history.messages.last['tool_call_id'], 'done');
      expect(history.messages.last['content'], 'saved');
    },
  );

  test('stream error without text keeps reasoning, tool, and image parts', () {
    final handler = StreamChunkHandler();
    handler.handle(const ReasoningStart(id: 'r1'));
    handler.handle(const ReasoningDelta(id: 'r1', text: 'plan'));
    handler.handle(const ReasoningEnd(id: 'r1'));
    handler.handle(const ToolCallStart(id: 'call_1', toolName: 'lookup'));
    handler.handle(const ToolCallEnd('call_1'));
    handler.handle(
      const ImageSnapshot(id: 'img', data: 'https://example.com/gen.png'),
    );

    expect(handler.parts.whereType<TextPart>(), isEmpty);

    final errorParts = ChatActions.assistantPartsForStreamError(
      parts: handler.parts,
      partialContent: '',
      errorText: 'Connection failed',
    );

    expect(
      errorParts.whereType<TextPart>().map((part) => part.text),
      contains('Connection failed'),
    );
    expect(errorParts.whereType<ReasoningPart>().map((part) => part.text), [
      'plan',
    ]);
    expect(
      errorParts.whereType<ToolCallPart>().map((part) => part.payloadJson),
      everyElement(contains('lookup')),
    );
    expect(errorParts.whereType<ImagePart>().map((part) => part.uri), [
      'https://example.com/gen.png',
    ]);
    expect(errorParts.last, isA<TextPart>());
    expect((errorParts.last as TextPart).text, 'Connection failed');
  });

  test(
    'visible-text parts keep prior cards and truncate the last TextPart',
    () {
      final parts = ChatActions.assistantPartsForVisibleText(
        parts: const [
          TextPart('Hello world'),
          ReasoningPart('plan'),
          ToolCallPart('{"id":"call_1","name":"lookup"}'),
          TextPart(' and more'),
        ],
        visibleText: 'Hello wo',
      );

      expect(parts.map((part) => part.kind).toList(), [
        'text',
        'reasoning',
        'tool_call',
      ]);
      expect((parts.first as TextPart).text, 'Hello wo');
      expect((parts[1] as ReasoningPart).text, 'plan');
    },
  );

  test('visible-text parts reveal the last TextPart as the slice grows', () {
    final parts = ChatActions.assistantPartsForVisibleText(
      parts: const [TextPart('Hello '), TextPart('world')],
      visibleText: 'Hello wo',
    );

    expect(parts.whereType<TextPart>().map((part) => part.text), [
      'Hello ',
      'wo',
    ]);
  });
}
