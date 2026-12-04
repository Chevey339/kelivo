import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/model_tag_wrap.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpWrap(WidgetTester tester, ModelSpec spec) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: ModelCapsulesRow.providerList(model: spec, mobile: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('image type uses the image label', (tester) async {
    await pumpWrap(
      tester,
      ModelSpec(id: 'img', displayName: 'Img', type: ModelType.image),
    );
    expect(find.byTooltip('Output Modes: Image'), findsOneWidget);
    expect(find.text('Chat'), findsNothing);
  });

  testWidgets('context window capsule uses compact token text', (tester) async {
    await pumpWrap(
      tester,
      ModelSpec(id: 'ctx', displayName: 'Ctx', contextWindow: 128000),
    );
    expect(find.text('128K'), findsOneWidget);
  });

  testWidgets('decision output is labeled separately from text', (
    tester,
  ) async {
    await pumpWrap(
      tester,
      ModelSpec(
        id: 'jev-preview',
        displayName: 'Jev',
        type: ModelType.decision,
      ),
    );
    expect(find.byTooltip('Decision'), findsOneWidget);
    expect(find.byIcon(Lucide.Type), findsNothing);
  });

  testWidgets('audio input icon is present', (tester) async {
    await pumpWrap(
      tester,
      ModelSpec(
        id: 'audio',
        displayName: 'Audio',
        input: const [Modality.text, Modality.audio],
      ),
    );
    expect(find.byIcon(Lucide.AudioLines), findsOneWidget);
  });

  testWidgets('other models show their configured reasoning and tools', (
    tester,
  ) async {
    final model = ModelSpec(
      id: 'custom',
      displayName: 'Custom',
      type: ModelType.other,
      abilities: const [ModelAbility.reasoning, ModelAbility.tool],
    );
    await pumpWrap(tester, model);
    expect(find.byTooltip('Other'), findsOneWidget);
    expect(find.byTooltip('Reasoning'), findsOneWidget);
    expect(find.byTooltip('Tools'), findsOneWidget);

    await pumpWrap(tester, model.copyWith(abilities: const []));
    expect(find.byTooltip('Other'), findsOneWidget);
    expect(find.byTooltip('Reasoning'), findsNothing);
    expect(find.byTooltip('Tools'), findsNothing);
  });

  testWidgets('provider badges distinguish audio output and embedding models', (
    tester,
  ) async {
    await pumpWrap(
      tester,
      ModelSpec(id: 'voice', displayName: 'Voice', output: [Modality.audio]),
    );
    expect(find.byTooltip('Output Modes: Audio'), findsOneWidget);
    expect(find.byTooltip('Input Modes: Audio'), findsNothing);
    await pumpWrap(
      tester,
      ModelSpec(id: 'embed', displayName: 'Embed', type: ModelType.embedding),
    );
    expect(find.byTooltip('Embedding'), findsOneWidget);
  });
}
