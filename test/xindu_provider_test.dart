import 'dart:io';

import 'package:Kelivo/core/providers/model_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/provider/widgets/provider_key_link.dart';
import 'package:Kelivo/utils/brand_assets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Xindu starts disabled and uses the key-specific model list', () async {
    final config = ProviderConfig.defaultsFor('xindu');
    expect(SettingsProvider.isBuiltInProvider(config.id), isTrue);
    expect(config.name, 'Xindu');
    expect(config.enabled, isFalse);
    expect(config.apiKey, isEmpty);
    expect(config.models, isEmpty);
    expect(config.balanceEnabled, isFalse);
    expect(config.baseUrl, 'https://xindu.xyz/v1');
    expect(ProviderManager.modelListPath(config), '/v1/models');
    await expectLater(
      ProviderManager.listModels(config),
      throwsA(isA<HttpException>()),
    );
    final icon = BrandAssets.assetForName(config.name);
    expect(icon, 'assets/icons/xindu.svg');
    expect(BrandAssets.selectableAssetOrNull(icon!), icon);
    expect(BrandAssets.assetNeedsDarkInvert(icon), isTrue);
  });

  test('Xindu keeps Responses specific to the GPT suggestion', () {
    final config = ProviderConfig.defaultsFor('xindu');
    expect(
      ProviderManager.connectionTestUrl(config, 'gpt-6.3-astra'),
      'https://xindu.xyz/v1/responses',
    );
    for (final model in ['claude-opus-5-6', 'gemini-4-argon']) {
      expect(
        ProviderManager.connectionTestUrl(config, model),
        'https://xindu.xyz/v1/chat/completions',
      );
    }
  });

  testWidgets(
    'key links follow the built-in endpoint and disappear on override',
    (tester) async {
      Future<void> show(ProviderConfig config) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  providerKeyLink(context, config) ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );
      for (final entry in {
        'OpenAI': 'https://platform.openai.com/api-keys',
        'OpenRouter': 'https://openrouter.ai/keys',
        'xindu': 'https://xindu.xyz',
      }.entries) {
        final config = ProviderConfig.defaultsFor(entry.key);
        await show(config);
        expect(find.text(entry.value), findsOneWidget);
        await show(config.copyWith(baseUrl: 'https://example.invalid/v1'));
        expect(find.text(entry.value), findsNothing);
      }
    },
  );
}
