import 'dart:convert';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/models/image_context.dart';
import 'package:Kelivo/core/models/native_compaction.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/logging/context_log_models.dart';
import 'package:Kelivo/core/utils/token_estimator.dart';
import 'package:Kelivo/core/utils/multimodal_input_utils.dart';
import 'package:Kelivo/features/home/services/context_assembly.dart';
import 'package:Kelivo/features/home/services/context_usage_service.dart';

Map<String, dynamic> tagged(
  String role,
  List<(ContextSource, String)> segments,
) => {
  'role': role,
  'content': segments.map((s) => s.$2).join(),
  kelivoContextSegmentsKey: [
    for (final segment in segments)
      ContextSegmentTags.item(source: segment.$1, length: segment.$2.length),
  ],
};

void main() {
  test(
    'Gemini counts only the last user’s enabled YouTube attachments',
    () async {
      const kind = ProviderKind.google;
      const url = 'https://youtu.be/abcd1234XYZ?t=12345';
      final messages = <Map<String, dynamic>>[
        {
          'role': 'user',
          'content': 'old https://youtu.be/older',
          imageContextOwnerKey: 'old',
        },
        {
          'role': 'user',
          'content': 'Watch $url and $url',
          imageContextOwnerKey: 'u',
        },
        {'role': 'assistant', 'content': 'reply', imageContextOwnerKey: 'a'},
      ];
      ContextEstimateJob job({
        bool youtube = true,
        bool video = true,
        ProviderKind provider = kind,
        ContextEstimateBoundary? previous,
      }) => ContextEstimateJob(
        preview: ContextAssemblyPreview.fromApiMessages(
          apiMessages: messages,
          tools: const [],
          mcpToolNames: const {},
          images: const [],
          youtubeEnabled: youtube,
        ),
        kind: provider,
        supportsVideoInput: video,
        previousBoundary: previous,
        measuredReply: (id: 'a', text: 'reply'),
        sentInput: ContextSentInput(
          messages: messages.take(2).toList(),
          tools: const [],
          imageCount: 0,
        ),
      );
      final allowance = estimateImageTokens(kind);
      expect(job().call().attachments, allowance);
      expect(job(youtube: false).call().attachments, 0);
      expect(job(video: false).call().attachments, 0);
      expect(job(provider: ProviderKind.openai).call().attachments, 0);
      final receipt = job().measure();
      expect(receipt.measuredPrefix?.attachments, allowance);
      messages.add({
        'role': 'user',
        'content': 'next',
        imageContextOwnerKey: 'next',
      });
      final next = job(previous: receipt.boundary).measure();
      expect(next.boundary, isNull);
      expect(next.counts.attachments, 0);
      messages.add({'role': 'tool', 'content': url});
      expect(job().call().attachments, 0);
    },
  );

  test(
    'video allowance is counted once and only new clips extend a measured prefix',
    () {
      const kind = ProviderKind.openai;
      final user = <String, dynamic>{
        'role': 'user',
        'content': 'video',
        imageContextOwnerKey: 'u',
        multimodalInternalMediaPathsKey: ['clip.mp4'],
      };
      final messages = <Map<String, dynamic>>[
        user,
        {'role': 'assistant', 'content': 'reply', imageContextOwnerKey: 'a'},
        {
          'role': 'user',
          'content': 'next',
          imageContextOwnerKey: 'next',
          multimodalInternalMediaPathsKey: [
            {'uri': 'another', 'mime': 'video/mp4'},
            {'uri': 'deleted.mp4', 'unavailable': true},
          ],
        },
      ];
      final preview = ContextAssemblyPreview.fromApiMessages(
        apiMessages: messages,
        tools: const [],
        mcpToolNames: const {},
        images: imageRefsFromApiMessages(messages),
      );
      expect(preview.images, isEmpty);
      ContextEstimateJob estimate(bool video) => ContextEstimateJob(
        preview: preview,
        supportsVideoInput: video,
        kind: kind,
        measuredReply: (id: 'a', text: 'reply'),
        sentInput: ContextSentInput(
          messages: [user],
          tools: const [],
          imageCount: 0,
        ),
      );
      final job = estimate(true);
      expect(job.call().attachments, 2 * estimateImageTokens(kind));
      final textOnly = estimate(false);
      expect(textOnly.call().attachments, 0);
      final filtered = textOnly.measure();
      expect(filtered.boundary?.length, 2);
      expect(filtered.counts.attachments, 0);
      expect(filtered.measuredPrefix?.attachments, 0);
      expect(filtered.counts.history, greaterThan(0));
      expect(messages.last[multimodalInternalMediaPathsKey], isNotEmpty);
      final result = job.measure();
      expect(result.boundary?.length, 2);
      expect(result.counts.attachments, estimateImageTokens(kind));
      expect(result.measuredPrefix?.attachments, estimateImageTokens(kind));
    },
  );

  test('input-only tool receipt adds just the final response output', () {
    final reply = ChatMessage(
      id: 'reply',
      conversationId: 'one',
      role: 'assistant',
      parts: [
        TextPart('A' * 4000),
        const ToolCallPart(
          '{"id":"call","name":"info","content":"ok","arguments":{}}',
        ),
        const AssistantRoundEndPart(),
        const ReasoningPart('think'),
        const TextPart('final'),
      ],
    );
    for (final replay in [
      ReasoningReplayPolicy.none,
      ReasoningReplayPolicy.all,
    ]) {
      final total = contextTokensAfterTurn(
        usage: const TokenUsage(promptTokens: 1100),
        assistantMessage: reply,
        replay: replay,
      );
      expect(total, replay == ReasoningReplayPolicy.none ? 1102 : 1104);
    }
  });

  test(
    'reuse requires the same ordered messages, declarations and retained images',
    () {
      final user = <String, dynamic>{
        'role': 'user',
        'content': 'old',
        imageContextOwnerKey: 'u1',
      };
      final reply = <String, dynamic>{
        'role': 'assistant',
        'content': 'reply',
        imageContextOwnerKey: 'a1',
      };
      final next = <String, dynamic>{
        'role': 'user',
        'content': '你好hello',
        imageContextOwnerKey: 'u2',
      };
      const tool = {
        'type': 'function',
        'function': {
          'name': 'view_image',
          'parameters': {'type': 'object'},
        },
      };
      const firstImage = ContextImageRef(
        ownerId: 'u1',
        key: 'first',
        sourceKey: 'source1',
      );
      const newImage = ContextImageRef(
        ownerId: 'u2',
        key: 'new',
        sourceKey: 'source2',
      );
      ContextEstimateJob job(
        List<Map<String, dynamic>> messages, {
        ContextEstimateBoundary? boundary,
        List<Map<String, dynamic>> tools = const [tool],
        List<ContextImageRef> images = const [firstImage],
        List<Map<String, dynamic>>? sentMessages,
      }) => ContextEstimateJob(
        preview: ContextAssemblyPreview.fromApiMessages(
          apiMessages: messages,
          tools: tools,
          mcpToolNames: {},
          images: images,
        ),
        kind: ProviderKind.openai,
        measuredReply: (id: 'a1', text: 'reply'),
        previousBoundary: boundary,
        sentInput: sentMessages == null
            ? null
            : ContextSentInput(
                messages: sentMessages,
                tools: [tool],
                imageCount: 1,
                includedImageSources: {'source1'},
              ),
      );
      final first = job([user, reply], sentMessages: [user]).measure();
      final queued = job([user, reply, next], sentMessages: [user]).measure();
      expect(queued.measuredPrefix!.tools, greaterThan(0));
      expect(queued.measuredPrefix!.tools, first.measuredPrefix!.tools);
      final boundary = first.boundary!;
      expect(job([user, reply]).measure().boundary, isNull);
      final appended = job(
        [user, reply, next],
        boundary: boundary,
        images: [firstImage, newImage],
      ).measure();
      expect(appended.boundary, boundary);
      expect(appended.counts.history, 3);
      expect(appended.counts.tools, 0);
      expect(
        appended.counts.attachments,
        estimateImageTokens(ProviderKind.openai),
      );
      expect(
        job([user, reply], sentMessages: [next]).measure().boundary,
        isNull,
      );
      for (final changed in [
        job([
          {...user, 'content': 'new'},
          reply,
          next,
        ], boundary: boundary),
        job([reply, next], boundary: boundary),
        job(
          [user, reply, next],
          boundary: boundary,
          tools: [
            {
              'type': 'function',
              'function': {'name': 'edit'},
            },
          ],
        ),
        job([user, reply, next], boundary: boundary, images: [newImage]),
        job([
          user,
          reply,
          {...next, imageContextOwnerKey: 'a1'},
        ], boundary: boundary),
      ]) {
        final estimate = changed.measure();
        expect(estimate.boundary, isNull);
        expect(estimate.counts.total, changed.call().total);
      }
    },
  );

  test(
    'native window counts retained content without counting opaque state',
    () {
      final native = {
        'output': [
          {
            'type': 'message',
            'role': 'user',
            'content': [
              {'type': 'input_text', 'text': 'retained question'},
              {
                'type': 'input_image',
                'image_url': 'data:image/png;base64,YWJj',
              },
            ],
          },
          {
            'type': 'function_call',
            'name': 'search',
            'arguments': '{"query":"retained"}',
          },
          {
            'type': 'function_call_output',
            'output': [
              {'type': 'input_text', 'text': 'retained result'},
              {
                'type': 'input_image',
                'image_url': 'https://example.com/image.png',
              },
            ],
          },
          {'type': 'reasoning', 'encrypted_content': 'encrypted reasoning'},
          {
            'type': 'compaction',
            'encrypted_content': List.filled(10000, 'x').join(),
          },
        ],
        'usage': {'completionTokens': 999999},
      };
      final before = jsonEncode(native);
      final preview = ContextAssemblyPreview.fromApiMessages(
        apiMessages: [
          {'role': 'system', 'content': 'system'},
          {'role': 'user', 'content': '', nativeCompactionMessageKey: native},
          {'role': 'user', 'content': 'latest question'},
        ],
        tools: [],
        mcpToolNames: {},
        images: const [ContextImageRef()],
      );
      expect(
        preview.historyText,
        'retained question'
        '{"name":"search","arguments":"{\\"query\\":\\"retained\\"}"}'
        'retained resultlatest question',
      );
      expect(preview.systemText, 'system');
      expect(preview.images, hasLength(3));
      final estimate = estimateContextBuckets(
        ContextEstimateJob(preview: preview, kind: ProviderKind.openai),
      );
      expect(estimate.history, estimateTokens(preview.historyText));
      expect(estimate.history, lessThan(100));
      expect(
        estimate.attachments,
        3 * estimateImageTokens(ProviderKind.openai),
      );
      expect(jsonEncode(native), before);
    },
  );

  for (final kind in ProviderKind.values) {
    test(
      'real isolate counts every bucket with cached image Futures: $kind',
      () async {
        final image = ChatContextImage(
          identity: const ContextImageIdentity('message', 'user:0'),
          uri: 'data:image/png;base64,YWJj',
          source: ContextImageSource.user,
          label: 'image',
        );
        final imageContext = RequestImageContext(
          settings: const ImageContextSettings(),
          images: [image],
        );
        imageContext.activeHandles.add(image.handle);
        expect((await imageContext.preview()).single.included, isTrue);
        const tools = [
          {
            'type': 'function',
            'function': {'name': 'date'},
          },
        ];
        const mcpTools = [
          {
            'type': 'function',
            'function': {'name': 'external_search'},
          },
        ];
        final job = ContextEstimateJob(
          kind: kind,
          preview: ContextAssemblyPreview(
            systemText: 'system',
            injectionsText: 'injection rules',
            historyText: 'user question and assistant answer',
            memoryText: 'memory facts',
            worldBookText: 'world book lore',
            skillsText: 'available skills',
            workspaceText: 'workspace files',
            searchText: 'search instructions',
            tools: tools,
            mcpTools: mcpTools,
            images: const [ContextImageRef(width: 512, height: 512)],
            imageContext: imageContext,
          ),
        );
        final result = await Isolate.run(job.call);
        expect(result.system, estimateTokens('system'));
        expect(result.injections, estimateTokens('injection rules'));
        expect(
          result.history,
          estimateTokens('user question and assistant answer'),
        );
        expect(result.memory, estimateTokens('memory facts'));
        expect(result.worldBook, estimateTokens('world book lore'));
        expect(result.skills, estimateTokens('available skills'));
        expect(result.workspace, estimateTokens('workspace files'));
        expect(result.search, estimateTokens('search instructions'));
        expect(result.tools, estimateToolsTokens(tools));
        expect(result.mcpTools, estimateToolsTokens(mcpTools));
        expect(
          result.attachments,
          estimateImageTokens(kind, width: 512, height: 512),
        );
      },
    );
  }

  for (final hasTags in [false, true]) {
    test('usage keeps raw data URIs while logs elide them, tagged=$hasTags', () {
      final body =
          'Decode data:text/plain;base64,${base64Encode(utf8.encode(List.filled(2000, 'hello ').join()))}';
      final message = hasTags
          ? tagged('user', [(ContextSource.chatHistory, body)])
          : <String, dynamic>{'role': 'user', 'content': body};
      final preview = ContextAssemblyPreview.fromApiMessages(
        apiMessages: [message],
        tools: [],
        mcpToolNames: {},
        images: [],
      );
      final estimate = estimateContextBuckets(
        ContextEstimateJob(preview: preview, kind: ProviderKind.openai),
      );
      expect(preview.historyText, body);
      expect(estimate.history, estimateTokens(body));
      expect(estimate.history, greaterThan(2000));
      expect(
        segmentsFromTaggedMessage(message).single.text.length,
        lessThan(body.length),
      );
    });
  }

  test(
    'attributes mixed prompts and non-system lore without double counting',
    () {
      final preview = ContextAssemblyPreview.fromApiMessages(
        apiMessages: [
          tagged('system', [
            (ContextSource.worldBook, 'before lore\n'),
            (ContextSource.systemPrompt, 'base prompt'),
            (ContextSource.memoryRules, '\n\nmemory rules'),
            (ContextSource.worldBook, '\nafter lore'),
            (ContextSource.skills, '\n\navailable skills'),
            (ContextSource.workspace, '\n\nworkspace rules'),
            (ContextSource.searchPrompt, '\n\nsearch rules'),
            (ContextSource.instructionInjection, '\n\ncustom instruction'),
          ]),
          tagged('user', [(ContextSource.worldBook, 'user lore')]),
          tagged('assistant', [(ContextSource.worldBook, 'assistant lore')]),
          tagged('user', [
            (ContextSource.memorySnapshot, 'personal facts\n'),
            (ContextSource.chatHistory, 'question'),
          ]),
          {
            'role': 'assistant',
            'content': 'answer',
            'reasoning_content': 'thought',
          },
        ],
        tools: const [],
        mcpToolNames: const {},
        images: const [],
      );
      expect(preview.systemText, 'base prompt');
      expect(
        preview.worldBookText,
        'before lore\n\nafter loreuser loreassistant lore',
      );
      expect(preview.memoryText, '\n\nmemory rulespersonal facts\n');
      expect(preview.historyText, 'questionanswerthought');
      expect(preview.injectionsText, '\n\ncustom instruction');
      expect(preview.skillsText, '\n\navailable skills');
      expect(preview.workspaceText, '\n\nworkspace rules');
      expect(preview.searchText, '\n\nsearch rules');
    },
  );

  test(
    'only exposed MCP schemas enter MCP bucket; tool results stay in history',
    () {
      const builtIn = {
        'type': 'function',
        'function': {'name': 'shell'},
      };
      const remote = {
        'type': 'function',
        'function': {'name': 'external_shell'},
      };
      final preview = ContextAssemblyPreview.fromApiMessages(
        apiMessages: [
          {
            'role': 'assistant',
            'content': '',
            'tool_calls': [
              {
                'id': 'call',
                'function': {'name': 'external_shell'},
              },
            ],
          },
          {'role': 'tool', 'content': 'tool result'},
        ],
        tools: const [builtIn, remote],
        mcpToolNames: const {'external_shell', 'disabled_tool'},
        images: const [],
      );
      final estimate = estimateContextBuckets(
        ContextEstimateJob(preview: preview, kind: ProviderKind.openai),
      );
      expect(preview.tools, [builtIn]);
      expect(preview.mcpTools, [remote]);
      expect(estimate.tools, estimateToolsTokens([builtIn]));
      expect(estimate.mcpTools, estimateToolsTokens([remote]));
      expect(preview.historyText, contains('external_shell'));
      expect(preview.historyText, contains('tool result'));
      expect(estimate.history, greaterThan(0));
    },
  );

  test(
    'all categories participate in totals and calibration without negatives',
    () {
      const estimated = ContextUsageBuckets(
        system: 1,
        injections: 1,
        history: 1,
        tools: 1,
        attachments: 1,
        memory: 1,
        worldBook: 1,
        skills: 1,
        workspace: 1,
        search: 1,
        mcpTools: 1,
        draft: 7,
      );
      expect(estimated.nonDraftTotal, 11);
      expect(estimated.total, 18);
      for (var total = 0; total <= 25; total++) {
        final calibrated = calibrateContextUsageBuckets(
          estimated: estimated,
          anchorTotal: total,
        )!;
        expect(calibrated.nonDraftTotal, total);
        expect(calibrated.draft, 7);
        expect([
          calibrated.system,
          calibrated.injections,
          calibrated.history,
          calibrated.tools,
          calibrated.attachments,
          calibrated.memory,
          calibrated.worldBook,
          calibrated.skills,
          calibrated.workspace,
          calibrated.search,
          calibrated.mcpTools,
        ], everyElement(greaterThanOrEqualTo(0)));
      }
    },
  );
}
