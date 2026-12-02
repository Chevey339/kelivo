import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/media/media_generation_cost.dart';
import 'package:Kelivo/core/services/model_catalog/media_price_catalog.dart';
import 'package:Kelivo/core/utils/model_cost.dart';
import 'package:Kelivo/core/models/media_pricing.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:Kelivo/core/services/media/media_usage_meter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const request = MediaRequest(
    modelId: 'image',
    mode: MediaMode.image,
    prompt: 'test',
  );
  const images = [
    MediaResult(mime: 'image/png', base64: 'AA==', width: 1000, height: 500),
    MediaResult(mime: 'image/png', base64: 'AA==', width: 2000, height: 1000),
  ];
  test(
    'direct provider rates win and custom endpoints get the canonical model rate',
    () {
      Map<String, dynamic> row(double amount) => {
        'type': 'image',
        'canonical_id': 'lab/draw',
        'cost': {
          'image': {
            'output': {'unit': 'image', 'price': amount},
          },
        },
      };
      final prices = MediaPriceCatalog.fromUpstream({
        'relay': {
          'models': {'lab/draw': row(.5)},
        },
        'lab': {
          'models': {'draw': row(.1)},
        },
      });
      expect(prices.lookup(['relay'], 'lab/draw')?.output.price, .5);
      expect(prices.lookup([], 'draw')?.output.price, .1);
      expect(prices.lookup([], 'missing'), isNull);
    },
  );

  test(
    'manual estimates use provider rates, reported USD uses only the payment conversion',
    () {
      final config = ProviderConfig(
        id: 'relay',
        name: 'relay',
        enabled: true,
        apiKey: 'fixture',
        baseUrl: 'https://example.test',
        priceRate: 2,
        topUpRate: 7,
        topUpCurrency: 'CNY',
        modelOverrides: const {
          'image': {
            'mediaPricing': {
              'output': {'unit': 'request', 'price': .2},
            },
          },
        },
      );
      const currency = UsageCurrency(display: 'CNY');
      expect(
        mediaGenerationCost(
          config,
          'image',
          const MediaUsage(mode: MediaMode.image, count: 3),
          currency,
        )?.amount,
        closeTo(2.8, 1e-12),
      );
      expect(
        mediaGenerationCost(
          config,
          'image',
          const MediaUsage(mode: MediaMode.image, count: 3, reportedUsd: .1),
          currency,
        )?.amount,
        closeTo(.7, 1e-12),
      );
    },
  );

  test(
    'a shared token input rate includes image tokens and uses reported cached inputs',
    () {
      final price = MediaPricing.fromCatalog({
        'type': 'image',
        'cost': {
          'text': {
            'input': {
              'price': 2,
              'cache': {'read': 1},
            },
          },
          'image': {
            'output': {'price': 10},
          },
          'multipliers': [
            {
              'when': {
                'service_tier': {'equals': 'flex'},
              },
              'factor': .5,
            },
          ],
        },
      })!;
      final usage = const MediaUsage(
        mode: MediaMode.image,
        count: 1,
        attributes: {'service_tier': 'flex'},
        tokens: {
          'input': 1000,
          'image.input': 300,
          'text.input': 700,
          'cached': 200,
          'output': 1000,
        },
      );
      expect(price.amount(usage), closeTo(.0059, 1e-12));
      expect(
        MediaPricing.parse(price.toJson())!.amount(usage),
        closeTo(.0059, 1e-12),
      );
    },
  );

  test(
    'Gemini Interactions video polling records the final usage snapshot once',
    () {
      final meter = MediaUsageMeter();
      final response = {
        'usage': {
          'total_input_tokens': 12,
          'total_tool_use_tokens': 3,
          'total_output_tokens': 100,
          'total_thought_tokens': 25,
          'total_tokens': 140,
          'total_cached_tokens': 2,
          'input_tokens_by_modality': [
            {'modality': 'text', 'tokens': 12},
          ],
          'tool_use_tokens_by_modality': [
            {'modality': 'text', 'tokens': 3},
          ],
          'output_tokens_by_modality': [
            {'modality': 'video', 'tokens': 100},
          ],
        },
      };
      meter.observeResponse({
        'usage': {'total_output_tokens': 1},
      });
      meter.observeResponse(response);
      meter.observeResponse(response);
      final facts = meter.finish(
        const MediaRequest(
          modelId: 'gemini-omni',
          mode: MediaMode.video,
          prompt: 'pan',
        ),
        const [
          MediaResult(
            mime: 'video/mp4',
            base64: 'AAAADGZ0eXBpc29t',
            durationMs: 5000,
          ),
        ],
        {},
      );
      expect(facts.tokenUsage.promptTokens, 15);
      expect(facts.tokenUsage.completionTokens, 125);
      expect(facts.tokenUsage.cachedTokens, 2);
      expect(facts.tokens['video.output'], 100);
      expect(facts.tokens['text.output'], 25);
      expect(facts.tokens['text.input'], 15);
      expect(
        const MediaPricing(
          MediaRate(MediaPriceUnit.millionTokens, 2),
        ).amount(facts, combinedOutputTokens: true),
        closeTo(.00025, 1e-12),
      );
    },
  );

  test('units use the returned outputs and preserve unknown token counts', () {
    final facts = MediaUsageMeter().finish(request, images, {});
    expect(
      const MediaPricing(MediaRate(MediaPriceUnit.request, .2)).amount(facts),
      .2,
    );
    expect(
      const MediaPricing(MediaRate(MediaPriceUnit.item, .2)).amount(facts),
      .4,
    );
    expect(
      const MediaPricing(MediaRate(MediaPriceUnit.megapixel, .2)).amount(facts),
      .5,
    );
    expect(
      const MediaPricing(
        MediaRate(MediaPriceUnit.millionTokens, 7),
      ).amount(facts),
      isNull,
    );
    expect(MediaUsage.fromJson(facts.toJson()).toJson(), facts.toJson());
  });
  test('Gemini bills image, visible text, thinking and tool inputs once', () {
    final meter = MediaUsageMeter();
    final response = {
      'usageMetadata': {
        'promptTokenCount': 100,
        'toolUsePromptTokenCount': 20,
        'candidatesTokenCount': 1050,
        'thoughtsTokenCount': 80,
        'promptTokensDetails': [
          {'modality': 'TEXT', 'tokenCount': 100},
        ],
        'candidatesTokensDetails': [
          {'modality': 'IMAGE', 'tokenCount': 1000},
          {'modality': 'TEXT', 'tokenCount': 50},
        ],
      },
    };
    meter.observeResponse(response);
    meter.observeResponse(response);
    final facts = meter.finish(request, images, {});
    expect(facts.tokenUsage.promptTokens, 120);
    expect(facts.tokenUsage.completionTokens, 1130);
    expect(facts.tokenUsage.reasoningTokens, 80);
    const rates = MediaPricing(
      MediaRate(MediaPriceUnit.millionTokens, 10),
      additional: {
        'text.input': MediaRate(MediaPriceUnit.millionTokens, 1),
        'text.output': MediaRate(MediaPriceUnit.millionTokens, 2),
      },
    );
    expect(rates.amount(facts), closeTo(.01038, 1e-12));
    final manual = ProviderConfig(
      id: 'relay',
      name: 'relay',
      enabled: true,
      apiKey: '',
      baseUrl: 'https://example.test',
      modelOverrides: const {
        'image': {
          'mediaPricing': {
            'output': {'unit': 'millionTokens', 'price': 10},
          },
        },
      },
    );
    expect(
      mediaGenerationCost(
        manual,
        'image',
        facts,
        const UsageCurrency(),
      )?.amount,
      closeTo(.0113, 1e-12),
    );
  });

  test(
    'a text-only response bills known tokens without an image or request fee',
    () {
      const facts = MediaUsage(
        mode: MediaMode.image,
        count: 0,
        tokens: {'output': 100},
      );
      const price = MediaPricing(
        MediaRate(MediaPriceUnit.request, .5),
        additional: {'text.output': MediaRate(MediaPriceUnit.millionTokens, 2)},
      );
      expect(price.amount(facts), closeTo(.0002, 1e-12));
      expect(
        price.amount(const MediaUsage(mode: MediaMode.image, count: 0)),
        isNull,
      );
      expect(
        const MediaPricing(MediaRate(MediaPriceUnit.item, .5)).amount(facts),
        isNull,
      );
    },
  );

  test(
    'megapixel prices include reference images and preserve an unknown input size',
    () {
      const price = MediaPricing(
        MediaRate(MediaPriceUnit.megapixel, .06),
        additional: {'image.input': MediaRate(MediaPriceUnit.megapixel, .06)},
      );
      const facts = MediaUsage(
        mode: MediaMode.image,
        count: 1,
        megapixels: 1,
        inputImages: 2,
        inputMegapixels: 4,
      );
      expect(
        price.amount(MediaUsage.fromJson(facts.toJson())),
        closeTo(.3, 1e-12),
      );
      expect(
        price.amount(
          MediaUsage.fromJson(facts.toJson()..remove('inputMegapixels')),
        ),
        isNull,
      );
      expect(
        price.amount(
          const MediaUsage(mode: MediaMode.image, count: 1, megapixels: 1),
        ),
        .06,
      );
    },
  );
  test(
    'catalog prices separate image tokens from text tokens and use the actual resolution',
    () {
      final price = MediaPricing.fromCatalog({
        'type': 'image',
        'cost': {
          'text': {
            'input': {'price': 5},
          },
          'image': {
            'input': {'price': 8},
            'output': {'price': 30},
          },
        },
      })!;
      final meter = MediaUsageMeter()
        ..observeResponse({
          'usage': {
            'input_tokens': 1000,
            'input_tokens_details': {'text_tokens': 800, 'image_tokens': 200},
            'output_tokens': 2000,
          },
        });
      expect(
        price.amount(meter.finish(request, images, {})),
        closeTo(.0656, 1e-12),
      );
      final video = MediaPricing.fromCatalog({
        'type': 'video',
        'cost': {
          'video': {
            'output': {
              'unit': 'second',
              'price': .05,
              'overrides': [
                {
                  'when': {
                    'resolution': {'equals': '720p'},
                  },
                  'price': .07,
                },
              ],
            },
          },
        },
      })!;
      final stored = MediaPricing.parse(video.toJson())!;
      expect(
        stored.amount(
          const MediaUsage(
            mode: MediaMode.video,
            count: 1,
            seconds: 5,
            attributes: {'resolution': '720P'},
          ),
        ),
        closeTo(.35, 1e-12),
      );
      expect(
        stored.amount(const MediaUsage(mode: MediaMode.video, count: 1)),
        isNull,
      );
    },
  );
}
