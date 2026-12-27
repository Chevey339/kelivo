import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/media/media_model_overrides.dart';
import 'package:Kelivo/core/services/model_spec/model_list_metadata_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ModelListMetadataCache cache;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cache = ModelListMetadataCache();
  });

  test('reads the first valid limit and price on each side', () async {
    final cfg = _cfg('relay');
    final replace = await cache.startRefresh(cfg);
    await replace([
      (
        id: 'top-level',
        json: {
          'context_length': '262144',
          'context_window': 64000,
          'max_output': 0,
          'max_output_tokens': 16384,
          'maxOutput': 4096,
          'pricing': {
            'prompt': '0.0000025',
            'completion': '-0.1',
            'input': 2,
            'output': '5.5',
          },
          'cost': {'input': 12, 'output': 6},
        },
      ),
      (
        id: 'nested',
        json: {
          'context_length': 'abc',
          'context_window': 0,
          'max_context_length': 10.5,
          'max_context_window': -1,
          'max_completion_tokens': 'Infinity',
          'top_provider': {
            'context_length': 128000,
            'max_completion_tokens': '16384',
          },
          'limit': {'context': 64000, 'output': 8192},
        },
      ),
      (
        id: 'lower-priority',
        json: {
          'top_provider': 'invalid',
          'limit': {'context': 256000, 'output': 8192},
          'pricing': {'prompt': 'NaN', 'input': -1, 'completion': 'Infinity'},
          'cost': {'input': 0},
          'inputTokenLimit': 64000,
          'outputTokenLimit': 2048,
        },
      ),
      (
        id: 'google',
        json: {
          'limit': 3,
          'inputTokenLimit': 1023,
          'input_token_limit': 10000000,
          'outputTokenLimit': 10000001,
          'output_token_limit': '1024.0',
        },
      ),
      (
        id: 'nonfinite',
        json: {
          'context_length': double.nan,
          'context_window': double.infinity,
          'max_output': 1024.5,
          'max_output_tokens': true,
          'pricing': {'prompt': '1e308', 'output': double.negativeInfinity},
        },
      ),
    ]);
    expect(cache.lookup(cfg, 'top-level'), (
      catalogOutputs: null,
      mediaProtocol: null,
      relayVideo: null,
      endpoints: ChatEndpoints.none,
      openRouterMedia: null,
      contextWindow: 262144,
      maxOutput: 16384,
      pricing: const ModelPricing(input: 2.5, output: 5.5),
    ));
    expect(cache.lookup(cfg, 'nested'), (
      catalogOutputs: null,
      mediaProtocol: null,
      relayVideo: null,
      endpoints: ChatEndpoints.none,
      openRouterMedia: null,
      contextWindow: 128000,
      maxOutput: 16384,
      pricing: null,
    ));
    expect(cache.lookup(cfg, 'lower-priority'), (
      catalogOutputs: null,
      mediaProtocol: null,
      relayVideo: null,
      endpoints: ChatEndpoints.none,
      openRouterMedia: null,
      contextWindow: 256000,
      maxOutput: 8192,
      pricing: const ModelPricing(input: 0),
    ));
    expect(cache.lookup(cfg, 'google'), (
      catalogOutputs: null,
      mediaProtocol: null,
      relayVideo: null,
      endpoints: ChatEndpoints.none,
      openRouterMedia: null,
      contextWindow: 10000000,
      maxOutput: 1024,
      pricing: null,
    ));
    expect(cache.lookup(cfg, 'nonfinite'), isNull);
  });

  test('only unambiguous relay video endpoints survive a reload', () async {
    final cfg = _cfg('video');
    const kling = ['Image to video', 'Text to video', 'omni-video'];
    final refresh = await cache.startRefresh(cfg);
    await refresh(const [
      (id: 'kling-video-v4-flash', json: {'supported_endpoint_types': kling}),
      (
        id: 'MiniMax-H3',
        json: {
          'supported_endpoint_types': ['hailuo-video'],
        },
      ),
      (id: 'unrelated', json: {'supported_endpoint_types': kling}),
      (
        id: 'kling-video-v4',
        json: {
          'supported_endpoint_types': [...kling, 'OpenAI video format'],
        },
      ),
      (
        id: 'other/MiniMax-H3',
        json: {
          'supported_endpoint_types': ['Hailuo video generation'],
        },
      ),
    ]);
    final restored = ModelListMetadataCache();
    await restored.ensureLoaded();
    for (final c in [cache, restored]) {
      expect(
        c.lookup(cfg, 'kling-video-v4-flash')?.relayVideo,
        MediaApiProtocol.klingVideo,
      );
      expect(
        c.lookup(cfg, 'MiniMax-H3')?.relayVideo,
        MediaApiProtocol.miniMaxVideo,
      );
      for (final id in ['unrelated', 'kling-video-v4', 'other/MiniMax-H3']) {
        expect(c.lookup(cfg, id)?.relayVideo, isNull, reason: id);
      }
    }
  });

  test(
    'discovery outputs survive reload and respect declared protocols',
    () async {
      final cfg = _cfg('discovery');
      final refresh = await cache.startRefresh(cfg);
      await refresh(const [
        (id: 'opaque', json: {'type': 'decision'}),
        (id: 'declared', json: {'type': 'model', 'model_type': 'decision'}),
        (id: 'jev-preview', json: {'type': 'model'}),
        (
          id: 'voyage',
          json: {
            'architecture': {
              'output_modalities': ['embeddings'],
            },
          },
        ),
        (
          id: 'art',
          json: {
            'modalities': {
              'output': ['text', 'image'],
            },
          },
        ),
        (
          id: 'opaque-system-one',
          json: {
            'supported_protocols': ['typesafe:systemone'],
          },
        ),
        (
          id: 'liquid/d1',
          json: {
            'architecture': {
              'input_modalities': ['video', 'text'],
              'output_modalities': ['decisions'],
            },
          },
        ),
        (id: '~typesafe/jev-latest', json: {}),
        (id: 'typesafe/jev-1.14-20261014', json: {}),
        (id: 'typesafe/jev-router', json: {}),
        (
          id: 'relay/jev-1.13',
          json: {
            'output_modalities': ['text'],
          },
        ),
        (
          id: 'mixed-video',
          json: {
            'architecture': {
              'output_modalities': ['text', 'video'],
            },
          },
        ),
        (
          id: 'mixed-decision',
          json: {
            'supported_protocols': ['typesafe:systemone', 'openai:responses'],
          },
        ),
        (
          id: 'reading-video',
          json: {
            'architecture': {
              'input_modalities': ['video'],
              'output_modalities': ['text'],
            },
          },
        ),
        (
          id: 'speech',
          json: {
            'supported_protocols': ['kling:tts'],
          },
        ),
      ]);
      final restored = ModelListMetadataCache();
      await restored.ensureLoaded();
      for (final c in [cache, restored]) {
        for (final id in [
          'opaque',
          'declared',
          'jev-preview',
          'opaque-system-one',
          'liquid/d1',
          '~typesafe/jev-latest',
          'typesafe/jev-1.14-20261014',
        ]) {
          expect(c.lookup(cfg, id)?.catalogOutputs, (
            decision: true,
            image: false,
            embedding: false,
            text: false,
            video: false,
          ), reason: id);
        }
        expect(c.lookup(cfg, 'mixed-video')?.catalogOutputs, (
          decision: false,
          image: false,
          embedding: false,
          text: true,
          video: true,
        ));
        expect(c.lookup(cfg, 'mixed-decision')?.catalogOutputs, (
          decision: true,
          image: false,
          embedding: false,
          text: true,
          video: false,
        ));
        expect(c.lookup(cfg, 'voyage')?.catalogOutputs?.embedding, isTrue);
        expect(c.lookup(cfg, 'art')?.catalogOutputs?.image, isTrue);
        for (final id in [
          'typesafe/jev-router',
          'relay/jev-1.13',
          'reading-video',
          'speech',
        ]) {
          expect(c.lookup(cfg, id)?.catalogOutputs, isNull, reason: id);
        }
      }
      await (await cache.startRefresh(cfg))([
        (id: 'opaque', json: {'type': 'text'}),
      ]);
      expect(cache.lookup(cfg, 'opaque')?.catalogOutputs, isNull);
    },
  );

  test('converts Vercel per-token rates to per-million rates', () async {
    final cfg = _cfg(
      'vercel',
    ).copyWith(baseUrl: 'https://ai-gateway.vercel.sh/v1');
    await (await cache.startRefresh(cfg))([
      (
        id: 'openai/gpt',
        json: {
          'pricing': {'input': '0.0000025', 'output': 0.00001},
        },
      ),
    ]);
    expect(
      cache.lookup(cfg, 'openai/gpt')?.pricing,
      const ModelPricing(input: 2.5, output: 10),
    );
  });

  test(
    'keeps exact IDs separate and replaces only the listed provider',
    () async {
      const id = 'relay/[times] Model';
      const lowercase = 'relay/[times] model';
      const invalidCase = 'relay/[times] mOdel';
      final first = _cfg('first');
      final second = _cfg('second');
      await (await cache.startRefresh(first))([
        (id: ' $id  ', json: {'context_window': 128000}),
        (id: lowercase, json: {'context_window': 64000}),
        (id: invalidCase, json: {'context_window': 0}),
      ]);
      await (await cache.startRefresh(second))([
        (id: id, json: {'context_window': 262144}),
      ]);
      expect(cache.lookup(first, id)?.contextWindow, 128000);
      expect(cache.lookup(first, lowercase)?.contextWindow, 64000);
      expect(cache.lookup(first, invalidCase), isNull);
      expect(cache.lookup(first, id.toUpperCase())?.contextWindow, 128000);
      expect(cache.lookup(first, '[times] Model'), isNull);
      expect(cache.lookup(first, 'Model'), isNull);
      expect(cache.lookup(second, id)?.contextWindow, 262144);

      final beforeReplacement = ModelListMetadataCache();
      await beforeReplacement.ensureLoaded();
      expect(beforeReplacement.lookup(first, invalidCase), isNull);
      expect(beforeReplacement.lookup(first, lowercase)?.contextWindow, 64000);

      final before = cache.version;
      await (await cache.startRefresh(first))([
        (id: 'new-id', json: {'max_output': 4096}),
      ]);
      expect(cache.version, greaterThan(before));
      expect(cache.lookup(first, id), isNull);
      expect(cache.lookup(first, 'new-id')?.maxOutput, 4096);
      expect(cache.lookup(second, id)?.contextWindow, 262144);

      final reloaded = ModelListMetadataCache();
      await reloaded.ensureLoaded();
      expect(reloaded.lookup(first, 'NEW-ID')?.maxOutput, 4096);
      expect(reloaded.lookup(first, id), isNull);
      expect(reloaded.lookup(second, id)?.contextWindow, 262144);
      await reloaded.clearProvider(second.id);

      final afterRemoval = ModelListMetadataCache();
      await afterRemoval.ensureLoaded();
      expect(afterRemoval.lookup(second, id), isNull);
      expect(afterRemoval.lookup(first, 'new-id')?.maxOutput, 4096);
    },
  );

  test(
    'out-of-order responses and deleted providers cannot restore stale metadata',
    () async {
      final cfg = _cfg('relay');
      final earlier = await cache.startRefresh(cfg);
      final later = await cache.startRefresh(cfg);
      await later([
        (id: 'model', json: {'context_window': 262144}),
      ]);
      await earlier([
        (id: 'model', json: {'context_window': 64000}),
      ]);
      expect(cache.lookup(cfg, 'model')?.contextWindow, 262144);

      final beforeRemoval = await cache.startRefresh(cfg);
      await cache.clearProvider(cfg.id);
      await beforeRemoval([
        (id: 'model', json: {'context_window': 64000}),
      ]);
      expect(cache.lookup(cfg, 'model'), isNull);
    },
  );

  test(
    'persisted metadata stays scoped to the original listing endpoint',
    () async {
      final original = _cfg('relay');
      await (await cache.startRefresh(original))([
        (
          id: 'model',
          json: {
            'context_window': 262144,
            'cost': {'input': 1.25},
          },
        ),
      ]);
      final restored = original.copyWith(
        baseUrl: 'https://different.example.com',
      );
      final reloaded = ModelListMetadataCache();
      await reloaded.ensureLoaded();
      expect(reloaded.lookup(restored, 'model'), isNull);
      expect(reloaded.lookup(original, 'model')?.contextWindow, 262144);
      expect(
        reloaded.lookup(original, 'model')?.pricing,
        const ModelPricing(input: 1.25),
      );
    },
  );
}

ProviderConfig _cfg(String id) => ProviderConfig(
  id: id,
  name: id,
  enabled: true,
  apiKey: '',
  baseUrl: 'https://proxy.example.com',
);
