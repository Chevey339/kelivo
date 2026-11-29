import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/features/chat/widgets/chat_suggestion_bubbles.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders suggestion bubbles and reports taps', (tester) async {
    final tapped = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatSuggestionBubbles(
            suggestions: const ['继续', '举例', '总结'],
            onTap: tapped.add,
          ),
        ),
      ),
    );

    expect(find.text('继续'), findsOneWidget);
    expect(find.text('举例'), findsOneWidget);
    expect(find.text('总结'), findsOneWidget);

    await tester.tap(find.text('举例'));
    await tester.pump();

    expect(tapped, ['举例']);
  });

  testWidgets(
    'long pressing copies the full suggestion without triggering a tap',
    (tester) async {
      const suggestion = 'First\nSecond\nThird\nFourth\nFifth';
      final tapped = <String>[];
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add(
            (call.arguments as Map<Object?, Object?>)['text'] as String,
          );
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) => AppSnackBarOverlay(child: child!),
          home: Scaffold(
            body: ChatSuggestionBubbles(
              suggestions: const ['Another suggestion', suggestion],
              onTap: tapped.add,
            ),
          ),
        ),
      );

      await tester.longPress(
        find.text(suggestion),
        kind: defaultTargetPlatform == TargetPlatform.macOS
            ? PointerDeviceKind.mouse
            : PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();

      expect(copied, [suggestion]);
      expect(tapped, isEmpty);
      expect(find.text('Copied to clipboard'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );
}
