import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/services/app_exit_flush.dart';
import 'package:Kelivo/features/assistant/controllers/assistant_prompt_edit_session.dart';

import '../../../support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final original = 'a' * 20000;
  late BusinessTestHarness harness;
  late AssistantProvider provider;

  setUp(() async {
    AppExitFlush.debugReset();
    harness = await createBusinessTestHarness(
      initial: {
        'assistants_v1': Assistant.encodeList([
          Assistant(id: 'a', name: 'Test', systemPrompt: original),
        ]),
      },
    );
    provider = AssistantProvider(preferences: harness.preferences);
    await provider.loaded;
    addTearDown(provider.dispose);
  });

  String stored() => Assistant.decodeList(
    harness.preferences.getString('assistants_v1')!,
  ).single.systemPrompt;

  test('exit drains a paged edit before its debounce expires', () async {
    final page = AssistantPromptEditSession.open(provider, 'a');
    addTearDown(page.close);
    page.draft.insert(' last');
    page.edited(() => fail('save failed'));
    expect(stored() == original, isTrue);
    await AppExitFlush.flushAll();
    expect(stored() == '$original last', isTrue);
  });

  test(
    'reopening during a pending write keeps the latest edits and unrelated settings',
    () async {
      final first = AssistantPromptEditSession.open(provider, 'a');
      final entered = Completer<void>(), release = Completer<void>();
      final lock = harness.preferences.runExclusiveMutation(() async {
        entered.complete();
        await release.future;
      });
      await entered.future;
      first.draft.insert(' first');
      first.edited(() => fail('save failed'));
      first.close();
      final reopened = AssistantPromptEditSession.open(provider, 'a');
      addTearDown(reopened.close);
      expect(await reopened.draft.snapshot() == '$original first', isTrue);
      reopened.draft.insert(' second');
      reopened.edited(() => fail('save failed'));
      final rename = provider.updateAssistant(
        provider.getById('a')!.copyWith(name: 'Renamed'),
      );
      release.complete();
      await Future.wait([lock, rename, reopened.flush()]);
      expect(stored() == '$original first second', isTrue);
      expect(provider.getById('a')!.name, 'Renamed');
    },
  );

  test(
    'a failed import can retry the identical file and only publishes a durable prompt',
    () async {
      final page = AssistantPromptEditSession.open(provider, 'a');
      addTearDown(page.close);
      await harness.database.customStatement("""
      CREATE TEMP TRIGGER fail_prompt BEFORE INSERT ON assistant_rows
      BEGIN SELECT RAISE(ABORT, 'disk full'); END;
    """);
      await expectLater(page.replace('{cur_time}'), throwsA(anything));
      expect(stored() == original, isTrue);
      expect(provider.getById('a')!.systemPrompt == original, isTrue);
      expect(await page.timeVariables.value, isEmpty);
      await harness.database.customStatement('DROP TRIGGER fail_prompt;');
      await page.replace('{cur_time}');
      expect(await page.timeVariables.value, contains('{cur_time}'));
      expect(stored(), '{cur_time}');
      expect(provider.getById('a')!.systemPrompt, '{cur_time}');
    },
  );
}
