import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/reasoning_request.dart';

import 'support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'delegation model choices are bounded and cleared with their targets',
    () async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;
      final models = List.generate(14, (i) => 'model-$i');
      for (final id in ['one', 'two']) {
        await settings.setProviderConfig(
          id,
          ProviderConfig.defaultsFor(
            id,
          ).copyWith(models: models, enabled: true),
        );
      }
      await settings.setSubagentModels([
        (providerKey: 'one', modelId: 'model-0'),
        (providerKey: 'two', modelId: 'model-0'),
        for (final model in models) (providerKey: 'one', modelId: model),
      ]);
      expect(settings.subagentModels, hasLength(12));
      expect(settings.subagentModels.last, (
        providerKey: 'one',
        modelId: 'model-10',
      ));
      await settings.setModelEnabled('one', 'model-0', false);
      await settings.deleteModels('one', {'model-1'});
      expect(settings.subagentModels.take(2), [
        (providerKey: 'two', modelId: 'model-0'),
        (providerKey: 'one', modelId: 'model-2'),
      ]);
      await settings.removeProviderConfig('one');
      expect(settings.subagentModels, [
        (providerKey: 'two', modelId: 'model-0'),
      ]);
      await settings.clearSelectionsForProvider('two');
      expect(settings.subagentModels, isEmpty);
      // Concurrent provider edits must not restore an earlier cleared route.
      await settings.setSubagentModels([
        (providerKey: 'two', modelId: 'model-0'),
        (providerKey: 'two', modelId: 'model-1'),
      ]);
      await Future.wait([
        settings.clearSelectionsForModel('two', 'model-0'),
        settings.clearSelectionsForModel('two', 'model-1'),
      ]);
      expect(settings.subagentModels, isEmpty);
    },
  );

  test(
    'failed concurrent model changes restore the durable state and can be retried',
    () async {
      final harness = await createBusinessTestHarness();
      final prefs = harness.preferences;
      final settings = SettingsProvider(prefs);
      await settings.loaded;
      final original = ProviderConfig.defaultsFor(
        'OpenAI',
      ).copyWith(models: ['initial']);
      await settings.setProviderConfig(original.id, original);
      final edit = original.copyWith(models: ['initial', 'added']);
      await expectLater(
        prefs.runWithRestoreWriteFence(() async {
          final first = settings.setProviderConfig(original.id, edit);
          final second = settings.setProviderConfig(
            original.id,
            edit.copyWith(models: ['later']),
          );
          final created = settings.setProviderConfig(
            'temporary',
            edit.copyWith(id: 'temporary'),
          );
          expect(settings.getProviderConfig(original.id).models, ['later']);
          await Future.wait([
            for (final write in [first, second, created])
              expectLater(write, throwsStateError),
          ]);
          expect(settings.getProviderConfig(original.id).models, ['initial']);
          expect(settings.providerConfigs.containsKey('temporary'), isFalse);
          throw StateError('cancel test restore');
        }),
        throwsStateError,
      );
      await settings.setProviderConfig(original.id, edit);
      final reloaded = SettingsProvider(prefs);
      await reloaded.loaded;
      expect(reloaded.getProviderConfig(original.id).models, [
        'initial',
        'added',
      ]);
    },
  );

  test(
    'model choices persist per account without removing catalog metadata',
    () async {
      final config = ProviderConfig(
        id: 'chatgpt',
        enabled: true,
        name: 'ChatGPT',
        apiKey: '',
        baseUrl: OAuthProvider.chatgpt.baseUrl,
        oauthProvider: OAuthProvider.chatgpt,
        models: ['keep', 'hide'],
        modelOverrides: const {
          'hide': {'temperature': .7},
        },
      );
      final harness = await createBusinessTestHarness(
        initial: {
          'provider_configs_v1': jsonEncode({
            config.id: config.toJson(),
            'other': config.copyWith(id: 'other', enabled: false).toJson(),
            'Sean AI': ProviderConfig.defaultsFor(
              'Sean AI',
            ).copyWith(enabled: false).toJson(),
          }),
        },
      );
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      await settings.setCurrentModel(config.id, 'hide');
      await settings.setTitleModel(config.id, 'keep');
      const reasoning = ReasoningRequest(ReasoningLevel.max);
      await settings.setReasoningChoice(config.id, 'hide', reasoning);
      await settings.togglePinModel(config.id, 'hide');
      await settings.setModelEnabled(config.id, 'hide', false);

      final saved = settings.getProviderConfig(config.id);
      expect(saved.models, ['keep', 'hide']);
      expect(saved.enabledModels, ['keep']);
      expect(saved.modelOverrides['hide'], {'temperature': .7});
      expect(settings.currentModelId, isNull);
      expect(settings.titleModelId, 'keep');
      expect(settings.reasoningChoiceFor(config.id, 'hide'), reasoning);
      expect(settings.pinnedModels, contains('${config.id}::hide'));
      expect(settings.getProviderConfig('other').enabledModels, [
        'keep',
        'hide',
      ]);
      expect(settings.hasAnyActiveModel, isTrue);

      await settings.setModelEnabled(config.id, 'keep', false);
      expect(settings.hasAnyActiveModel, isFalse);
      final reloaded = SettingsProvider(harness.preferences);
      addTearDown(reloaded.dispose);
      await reloaded.loaded;
      expect(reloaded.getProviderConfig(config.id).enabledModels, isEmpty);
      expect(reloaded.hasAnyActiveModel, isFalse);
      expect(reloaded.reasoningChoiceFor(config.id, 'hide'), reasoning);
      expect(reloaded.pinnedModels, contains('${config.id}::hide'));

      await reloaded.setModelEnabled(config.id, 'hide', true);
      expect(reloaded.getProviderConfig(config.id).enabledModels, ['hide']);
      expect(reloaded.getProviderConfig(config.id).modelOverrides['hide'], {
        'temperature': .7,
      });
      expect(reloaded.hasAnyActiveModel, isTrue);
      expect(reloaded.reasoningChoiceFor(config.id, 'hide'), reasoning);
      await reloaded.setModelEnabled(config.id, 'unknown', false);
      expect(reloaded.getProviderConfig(config.id).disabledModels, {'keep'});
      await reloaded.deleteModels(config.id, {'hide'});
      expect(reloaded.reasoningChoiceFor(config.id, 'hide'), isNull);
      expect(reloaded.pinnedModels, isNot(contains('${config.id}::hide')));
    },
  );
}
