import 'package:Kelivo/core/models/native_compaction.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/request_history_context.dart';
import 'package:Kelivo/core/services/api/request_token_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'ordinary chat can skip counting only below a conservative threshold',
    () {
      final body = {
        'messages': [
          {'role': 'user', 'content': 'Hi 你好😀'},
        ],
        'tools': <Object>[],
      };
      expect(plainRequestBelowThreshold(body, 1000), isTrue);
      expect(estimateRequestInput(body, ProviderKind.openai), lessThan(1000));
      expect(
        plainRequestBelowThreshold({
          'messages': [
            {'role': 'user', 'content': 'x' * 9000},
          ],
        }, 1000),
        isFalse,
      );
      for (final type in ['image', 'image_url', 'input_image', 'compaction']) {
        expect(
          plainRequestBelowThreshold({
            'input': [
              {'type': type},
            ],
          }, 100000),
          isFalse,
        );
      }
    },
  );

  test('native transport bytes do not count as prompt text', () {
    Map<String, dynamic> request(String encoded) => {
      'input': [
        {
          'type': 'reasoning',
          'encrypted_content': encoded,
          'summary': 'visible',
        },
        {'type': 'redacted_thinking', 'data': encoded},
        {'type': 'thinking', 'thinking': 'visible', 'signature': encoded},
        {'type': 'input_file', 'file_data': encoded},
        {
          'type': 'file',
          'file': {'file_data': encoded},
        },
        {
          'type': 'input_audio',
          'input_audio': {'data': encoded},
        },
        {
          'type': 'document',
          'source': {'type': 'base64', 'data': encoded},
        },
        {
          'inlineData': {'mimeType': 'application/pdf', 'data': encoded},
        },
      ],
    };
    expect(
      estimateRequestInput(request('A' * 10000), ProviderKind.openai),
      estimateRequestInput(request('A'), ProviderKind.openai),
    );
  });

  test('native replay metadata does not change the input estimate', () {
    final user = {'role': 'user', 'content': 'the same user text'};
    int estimate(Map item) => estimateRequestInput({
      'input': [item],
    }, ProviderKind.openai);

    expect(estimate({...user, historySourceKey: 'original'}), estimate(user));
    expect(
      estimate({
        ...user,
        historySourceKey: 'compacted',
        nativeCompactionWireKey: true,
      }),
      estimate(user),
    );
  });

  test('tool provenance is excluded only where the wire removes it', () {
    Map<String, dynamic> body({required bool tagged, bool native = false}) => {
      'input': [
        {
          'role': 'user',
          if (native) nativeCompactionWireKey: true,
          'content': [
            {
              'type': 'input_text',
              'text': 'tool result',
              if (tagged) toolSourceKey: 'tool-call-provenance',
            },
          ],
        },
      ],
    };
    final plain = estimateRequestInput(
      body(tagged: false),
      ProviderKind.openai,
    );
    expect(
      estimateRequestInput(body(tagged: true), ProviderKind.openai),
      plain,
    );
    // Canonical provider content is passed through, including nested fields
    // that happen to share a local metadata name.
    expect(
      estimateRequestInput(
        body(tagged: true, native: true),
        ProviderKind.openai,
      ),
      greaterThan(plain),
    );
  });

  test('background compression estimates the full projected input', () async {
    final body = {
      'messages': [
        {'role': 'user', 'content': 'long text ' * 20000 + '最后一条'},
      ],
    };
    expect(
      await estimateRequestInputAsync(body, ProviderKind.openai),
      estimateRequestInput(body, ProviderKind.openai),
    );
  });
}
