import 'dart:convert';
import 'dart:typed_data';

import 'package:Kelivo/core/models/compression_config.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/utils/token_estimator.dart';
import 'package:Kelivo/core/models/native_compaction.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/request_history_context.dart';
import 'package:Kelivo/core/services/api/request_token_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gemini YouTube file parts use the same allowance without MIME', () {
    const kind = ProviderKind.google;
    const url = 'https://youtu.be/abcd1234XYZ?t=12345';
    Map<String, dynamic> request({String uri = url, String? mime}) => {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': 'Watch $url'},
            {
              'fileData': {'fileUri': uri, if (mime != null) 'mimeType': mime},
            },
          ],
        },
      ],
    };
    final body = request();
    expect(plainRequestBelowThreshold(body, 100000), isFalse);
    expect(
      estimateRequestInput(body, kind),
      estimateRequestInput(request(mime: 'video/*'), kind),
    );
    expect(
      estimateRequestInput(body, kind),
      greaterThan(estimateImageTokens(kind)),
    );
    for (final plain in [
      request(uri: 'https://example.org/?url=$url'),
      request(mime: 'text/plain'),
      {
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': url},
            ],
          },
        ],
      },
    ]) {
      expect(
        estimateRequestInput(plain, kind),
        estimateTokens(jsonEncode(plain)),
      );
    }
  });

  test('only an unchanged video prefix uses the measured prompt', () async {
    const kind = ProviderKind.openai;
    final history = RequestHistoryContext(
      currentUserId: 'u',
      targetMessageId: 'a',
      isCancelled: () => false,
      beforeRequest: (_, _, _) async => null,
    );
    final clip = {'url': 'data:video/mp4;base64,AAAA'};
    final user = {
      'role': 'user',
      'content': [
        {'type': 'video_url', 'video_url': clip},
        {'type': 'text', 'text': 'Watch'},
      ],
    };
    final first = {'role': 'user', 'content': 'earlier'};
    final next = {'role': 'tool', 'content': 'script ' * 500};
    Map<String, dynamic> body(List messages) => {
      'model': 'model',
      'messages': messages,
      'tools': [
        {'name': 'tool'},
      ],
    };
    final wire = body([first, user]);
    final prefix = await RequestInputEstimate.count(wire, kind);
    final follow = body([first, user, next, user]);
    final extended = await RequestInputEstimate.count(follow, kind);
    expect(
      extended.tokens - prefix.tokens,
      greaterThan(estimateImageTokens(kind)),
    );
    history.setEstimate(prefix);
    for (final usage in [
      null,
      const TokenUsage(totalTokens: 12000),
      const TokenUsage(completionTokens: 300),
    ]) {
      history.recordToolRoundUsage(usage);
      expect(history.calibratedTokens(extended), extended.tokens);
    }
    const measured = TokenUsage(promptTokens: 12000);
    history.recordToolRoundUsage(measured);
    expect(
      history.calibratedTokens(extended),
      12000 + extended.tokens - prefix.tokens,
    );
    // Projection may retain the same placeholder and token count even when
    // the provider sees different bytes, tools or history.
    for (final changed in [
      body([user, next]),
      body([first, next]),
      body([
        {'role': 'system', 'content': 'summary'},
        user,
        next,
      ]),
      {...follow, 'model': 'another'},
      {...follow, 'tools': []},
    ]) {
      final result = await RequestInputEstimate.count(changed, kind);
      expect(history.calibratedTokens(result), result.tokens);
    }
    final otherKind = await RequestInputEstimate.count(
      follow,
      ProviderKind.google,
    );
    expect(history.calibratedTokens(otherKind), otherKind.tokens);
    clip['url'] = 'data:video/mp4;base64,BBBB';
    final replaced = await RequestInputEstimate.count(follow, kind);
    expect(replaced.tokens, extended.tokens);
    expect(history.calibratedTokens(replaced), replaced.tokens);
    history.verifyDispatch(wire);
    history.recordToolRoundUsage(measured);
    expect(history.calibratedTokens(extended), extended.tokens);

    final plain = await RequestInputEstimate.count(body([first]), kind);
    history.setEstimate(plain);
    history.recordUsage(TokenUsage(promptTokens: plain.tokens * 2));
    final moreText = await RequestInputEstimate.count(
      body([first, next]),
      kind,
    );
    expect(history.calibratedTokens(moreText), moreText.tokens * 2);
  });

  test('tool data and schemas never turn into protocol attachments', () async {
    final data = {
      'type': 'video_url',
      'video_url': {'url': 'https://youtu.be/Q123'},
      'inlineData': {'mimeType': 'video/mp4', 'data': 'AAAA'},
      'fileData': {'fileUri': 'https://youtu.be/Q123'},
      'transcript': 'x' * 32000,
    };
    final nested = {
      'content': [data],
      'parts': [data],
      'result': {'type': 'input_video_reference', 'file_id': 'file-1'},
    };
    for (final wire in <Map<String, dynamic>>[
      {
        'contents': [
          {
            'role': 'user',
            'parts': [
              {
                'functionResponse': {'name': 'lookup', 'response': nested},
              },
            ],
          },
        ],
      },
      {
        'contents': [
          {
            'role': 'model',
            'parts': [
              {
                'functionCall': {'name': 'lookup', 'args': nested},
              },
            ],
          },
        ],
      },
      {
        'messages': [
          {
            'role': 'assistant',
            'content': [
              {'type': 'tool_use', 'input': nested},
            ],
          },
        ],
      },
      {
        'messages': [
          {'role': 'tool', 'content': nested},
          {
            'role': 'tool',
            'content': [data],
          },
        ],
      },
      {
        'input': [
          {'type': 'function_call_output', 'output': nested},
          {
            'type': 'function_call_output',
            'output': [data],
          },
        ],
      },
      {
        'tools': [
          {
            'type': 'function',
            'function': {'parameters': nested},
          },
        ],
      },
    ]) {
      final estimate = await RequestInputEstimate.count(
        wire,
        ProviderKind.google,
      );
      expect(estimate.hasVideo, isFalse);
      expect(estimate.tokens, estimateTokens(jsonEncode(wire)));
    }
  });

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

  test('MP4 padding cannot trigger compression on send or replay', () async {
    const kind = ProviderKind.openai;
    const budget = CompressionInputBudget(window: 196608, output: 4096);
    const config = CompressionConfig();
    // Append an ISO BMFF free box without changing any frame data.
    final clip = Uint8List(1727);
    final padding = Uint8List(600000 - clip.length);
    ByteData.sublistView(padding).setUint32(0, padding.length);
    padding.setRange(4, 8, ascii.encode('free'));
    Map<String, dynamic> body(
      List<int> bytes, {
      bool replay = false,
      String text = 'Describe',
    }) => {
      'messages': [
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': text},
            {
              'type': 'video_url',
              'video_url': {
                'url': 'data:video/mp4;base64,${base64Encode(bytes)}',
              },
            },
          ],
        },
        if (replay) ...[
          {'role': 'assistant', 'content': 'A clip'},
          {'role': 'user', 'content': 'What color?'},
        ],
      ],
    };
    final padded = [...clip, ...padding];
    for (final replay in [false, true]) {
      final short = body(clip, replay: replay);
      final large = body(padded, replay: replay);
      final estimate = estimateRequestInput(short, kind);
      expect(plainRequestBelowThreshold(short, 146145), isFalse);
      expect(estimate, greaterThan(estimateImageTokens(kind)));
      expect(await estimateRequestInputAsync(large, kind), estimate);
      expect(budget.shouldTrigger(estimate, config), isFalse);
      expect(
        await estimateSentRequestTotal(utf8.encode(jsonEncode(large)), kind, 8),
        estimate + 2,
      );
    }
    final base = estimateRequestInput(body(clip, text: ''), kind);
    for (final tokens in [146144, 146145]) {
      final estimated = estimateRequestInput(
        body(padded, text: 'x' * (4 * (tokens - base))),
        kind,
      );
      expect(estimated, tokens);
      expect(budget.shouldTrigger(estimated, config), tokens == 146145);
    }
  });

  test('video parts use the same visual allowance as unknown-size images', () {
    int count(Map part) => estimateRequestInput({
      'input': [part],
    }, ProviderKind.google);
    final image = count({
      'type': 'image_url',
      'image_url': {'url': 'data:image/png;base64,AAAA'},
    });
    expect(
      image,
      estimateTokens(
            jsonEncode({
              'input': ['[image]'],
            }),
          ) +
          estimateImageTokens(ProviderKind.google),
    );
    for (final part in [
      {'type': 'input_video_reference', 'file_id': 'file-1'},
      {
        'inlineData': {'mimeType': 'video/mp4', 'data': 'A' * 10000},
      },
      {
        'inline_data': {'mime_type': 'video/mov', 'data': 'A' * 10000},
      },
      {
        'fileData': {'mimeType': 'video/*', 'fileUri': 'https://example.org/v'},
      },
      {
        'type': 'video_url',
        'video_url': {'url': 'https://example.org/v'},
      },
    ]) {
      expect(count(part), image);
      expect(
        plainRequestBelowThreshold({
          'input': [part],
        }, 100000),
        isFalse,
      );
    }
    expect(count({'type': 'text', 'text': 'x' * 10000}), greaterThan(image));
  });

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
