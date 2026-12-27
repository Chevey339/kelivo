import 'dart:async';
import 'dart:io';

import 'package:Kelivo/core/models/provider_usage.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/features/provider/pages/provider_detail_page.dart';
import 'package:Kelivo/features/provider/widgets/provider_balance_badge.dart';
import 'package:Kelivo/features/provider/widgets/quota_usage.dart';
import 'package:Kelivo/features/provider/widgets/provider_test_details.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_checkbox.dart';
import 'package:Kelivo/shared/widgets/ios_settings_rows.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

class _Chat extends ChatService {
  final cleared = <(String, String?)>[];
  Completer<void>? pendingClear;

  @override
  Future<void> clearConversationModelOverrides({
    required String providerKey,
    String? modelId,
  }) async {
    cleared.add((providerKey, modelId));
    await pendingClear?.future;
  }
}

class _PendingTestClient extends Fake implements HttpClient {
  final release = Completer<void>();
  bool started = false;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    started = true;
    await release.future;
    throw const HttpException('HTTP 403 Old request');
  }

  @override
  Duration? connectionTimeout;
  @override
  set idleTimeout(Duration value) {}
  @override
  void close({bool force = false}) {}
}

const _id = 'TestProvider';
const _models = ['Vendor/Alpha', 'Vendor/Beta', 'Vendor/Gamma'];

Future<(SettingsProvider, _Chat)> _mount(
  WidgetTester tester, {
  bool desktop = false,
  bool config = false,
  double width = 390,
  Map<String, dynamic> modelOverrides = const {
    'Vendor/Beta': {'contextWindow': 32768},
  },
}) async {
  tester.view.physicalSize = Size(desktop ? 960 : width, 850);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final preferences = createBusinessTestPreferences();
  final settings = SettingsProvider(preferences);
  final chat = _Chat();
  await tester.runAsync(() => settings.loaded);
  await settings.setProviderConfig(
    _id,
    ProviderConfig(
      id: _id,
      name: 'My relay',
      enabled: true,
      providerType: ProviderKind.openai,
      baseUrl: 'https://example.test/v1',
      apiKey: 'sk-example-fake-key-ZZ42',
      chatPath: '/chat/completions',
      models: _models,
      modelOverrides: modelOverrides,
    ),
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider<ChatService>.value(value: chat),
        ChangeNotifierProvider(
          create: (_) => AssistantProvider(preferences: preferences),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        builder: (context, child) => AppSnackBarOverlay(child: child!),
        home: desktop
            ? const Scaffold(
                body: DesktopProviderDetailPane(
                  providerKey: _id,
                  displayName: 'My relay',
                ),
              )
            : ProviderDetailPage(
                keyName: _id,
                displayName: 'My relay',
                initialTabIndex: config ? 0 : 1,
              ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    settings.dispose();
    chat.dispose();
  });
  return (settings, chat);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _tapFailingRequest(WidgetTester tester, Finder target) async {
  await HttpOverrides.runZoned(
    () async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    },
    createHttpClient: (_) => throw const HttpException(
      'HTTP 401 Unauthorized: {"message":"Invalid token"}',
    ),
  );
}

Finder _row(int index) => find.byKey(ValueKey('model-${_models[index]}'));

void main() {
  testWidgets('desktop keeps a failed custom balance in the header', (
    tester,
  ) async {
    final (settings, _) = await _mount(tester, desktop: true);
    await settings.setProviderConfig(
      _id,
      settings.getProviderConfig(_id).copyWith(balanceMode: BalanceMode.custom),
    );
    settings.balanceRefresh.forProvider(_id).value = (
      usage: null,
      loading: false,
      error: 'HTTP 404',
    );
    await tester.pump();
    expect(find.text('Quota and balance'), findsNothing);
    expect(find.textContaining('HTTP 404'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ProviderBalanceBadge),
        matching: find.byIcon(Lucide.Coins),
      ),
      findsOneWidget,
    );
    expect(
      tester.getCenter(find.text('!')).dy,
      closeTo(tester.getCenter(find.text('My relay')).dy, 1),
    );

    await tester.tap(find.text('!'));
    await tester.pump();
    expect(find.byType(ProviderQuotaDetail), findsOneWidget);
    expect(find.textContaining('HTTP 404'), findsOneWidget);
    expect(find.byType(QuotaRefreshButton), findsOneWidget);
  });

  testWidgets('desktop expands only automatic subscription quotas', (
    tester,
  ) async {
    final (settings, _) = await _mount(tester, desktop: true);
    final cfg = settings.getProviderConfig(_id);
    final go = cfg.copyWith(baseUrl: 'https://opencode.ai/inference/go/v1');
    final entry = settings.balanceRefresh.forProvider(_id);
    await settings.setProviderConfig(_id, go);
    entry.acceptDetection(
      ProviderUsageSnapshot(
        windows: const [ProviderUsageWindow(id: 'weekly', usedPercent: 37)],
        fetchedAt: DateTime.now(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProviderBalanceBadge), findsOneWidget);
    expect(find.byType(QuotaWindows), findsOneWidget);
    expect(find.text('37%'), findsOneWidget);

    for (final balance in [
      go.copyWith(balanceMode: BalanceMode.custom),
      cfg.copyWith(balanceMode: BalanceMode.sub2api),
      cfg.copyWith(baseUrl: 'https://api.deepseek.com/v1'),
    ]) {
      await settings.setProviderConfig(_id, balance);
      entry.acceptDetection(
        ProviderUsageSnapshot(
          balance: const ProviderBalance(12.34, 'CNY'),
          fetchedAt: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProviderBalanceBadge), findsOneWidget);
      expect(find.byType(QuotaWindows), findsNothing);
      expect(
        tester.getCenter(find.text('¥12.34')).dy,
        closeTo(tester.getCenter(find.text('My relay')).dy, 1),
      );
    }
  });

  testWidgets('quota and group arrows line up before a key is entered', (
    tester,
  ) async {
    final (settings, _) = await _mount(tester, config: true, width: 430);
    await settings.setProviderConfig(
      _id,
      settings
          .getProviderConfig(_id)
          .copyWith(apiKey: '', baseUrl: 'https://opencode.ai/inference/go/v1'),
    );
    await tester.pumpAndSettle();

    double arrowX(String label) => tester
        .getCenter(
          find.descendant(
            of: find.widgetWithText(IosNavRow, label),
            matching: find.byIcon(Lucide.ChevronRight),
          ),
        )
        .dx;
    expect(arrowX('Quota and balance'), closeTo(arrowX('Group'), 0.01));
  });

  testWidgets(
    'a disabled provider still shows its manual balance when queries are on',
    (tester) async {
      final (settings, _) = await _mount(tester, config: true);
      expect(find.text('Detect once'), findsOneWidget);
      final cfg = settings.getProviderConfig(_id);
      await settings.setProviderConfig(
        _id,
        cfg.copyWith(enabled: false, balanceMode: BalanceMode.custom),
      );
      await tester.pumpAndSettle();
      expect(find.text('Off'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      settings.balanceRefresh.forProvider(_id).value = (
        usage: ProviderUsageSnapshot(
          balance: const ProviderBalance.custom('12.34'),
          fetchedAt: DateTime(2026),
        ),
        loading: false,
        error: null,
      );
      await tester.pumpAndSettle();
      expect(find.text('12.34'), findsOneWidget);
    },
  );

  testWidgets('the default test model follows the picker when models change', (
    tester,
  ) async {
    final (settings, _) = await _mount(
      tester,
      config: true,
      modelOverrides: {
        _models.first: {'type': 'image'},
        _models[1]: {'type': 'embedding', 'name': 'My Embedder'},
        _models.last: {'type': 'chat'},
      },
    );
    expect(find.text('My Embedder'), findsOneWidget);
    expect(find.text(_models[1]), findsNothing);
    await settings.setModelEnabled(_id, _models[1], false);
    await tester.pumpAndSettle();
    expect(find.text(_models.last), findsOneWidget);
    final cfg = settings.getProviderConfig(_id);
    await settings.setProviderConfig(
      _id,
      cfg.copyWith(
        modelOverrides: {
          ...cfg.modelOverrides,
          _models.last: {'type': 'video'},
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Select Model'), findsOneWidget);
    final button = find.text('Test');
    await Scrollable.ensureVisible(tester.element(button), alignment: .5);
    await _tap(tester, button);
    expect(_row(0), findsOneWidget);
  });

  testWidgets(
    'only changes affecting the tested request invalidate its result',
    (tester) async {
      final (settings, _) = await _mount(tester, config: true);
      final button = find.text('Test');
      await Scrollable.ensureVisible(tester.element(button), alignment: .5);
      await tester.pumpAndSettle();
      for (final edit in <ProviderConfig Function(ProviderConfig)>[
        (cfg) => cfg.copyWith(
          customHeaders: const [
            {'name': 'X-Test', 'value': 'changed'},
          ],
        ),
        (cfg) => cfg.copyWith(
          customBody: const [
            {'key': 'temperature', 'value': '0'},
          ],
        ),
        (cfg) => cfg.copyWith(
          modelOverrides: {
            ...cfg.modelOverrides,
            _models.first: {'apiModelId': 'other-upstream'},
          },
        ),
        (cfg) => cfg.copyWith(
          proxyEnabled: true,
          proxyHost: 'localhost',
          proxyPort: '8181',
        ),
      ]) {
        await _tapFailingRequest(tester, button);
        final cfg = settings.getProviderConfig(_id);
        final renamed = cfg.copyWith(
          name: 'Renamed',
          modelOverrides: {
            ...cfg.modelOverrides,
            _models.last: {'apiModelId': 'unrelated'},
          },
        );
        await settings.setProviderConfig(_id, renamed);
        await tester.pumpAndSettle();
        expect(find.text('Test failed'), findsOneWidget);
        await settings.setProviderConfig(_id, edit(renamed));
        await tester.pumpAndSettle();
        expect(find.text('Configuration changed'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'undo survives leaving the provider while model references are cleared',
    (tester) async {
      final (settings, chat) = await _mount(tester);
      final pending = chat.pendingClear = Completer<void>();
      await _tap(tester, find.byTooltip('Multi-select'));
      await _tap(tester, _row(1));
      await _tap(tester, find.byTooltip('Delete selected models'));
      expect(chat.cleared, [(_id, _models[1])]);
      Navigator.of(tester.element(_row(0))).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProviderDetailPage), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(settings.getProviderConfig(_id).models, _models);
    },
  );

  testWidgets(
    'provider type changes resize in place without stacking option rows',
    (tester) async {
      final (settings, _) = await _mount(tester, config: true);
      final selector = find.text('Gemini');
      final nextSection = find.text('Connection test');
      await Scrollable.ensureVisible(tester.element(selector), alignment: .45);
      await tester.pumpAndSettle();
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final start = top(selector);
      final nextStart = top(nextSection);
      await tester.tap(selector);
      await tester.pump();
      expect(top(selector), closeTo(start, .1));
      expect(top(nextSection), closeTo(nextStart, .1));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('Response API'), findsNothing);
      expect(find.text('Vertex AI'), findsOneWidget);
      final middle = top(selector);
      final nextMiddle = top(nextSection);
      await tester.pumpAndSettle();
      expect(middle, inExclusiveRange(top(selector), start));
      expect(nextMiddle, inExclusiveRange(top(nextSection), nextStart));

      await tester.tap(find.text('OpenAI'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 64));
      await tester.tap(find.text('Claude'));
      await tester.pump();
      expect(find.text('Response API'), findsNothing);
      expect(find.text('Vertex AI'), findsNothing);
      expect(find.text('Claude Prompt Caching'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(settings.getProviderConfig(_id).kind, ProviderKind.claude);
    },
  );

  testWidgets(
    'cancelling model search never drops the dock below its resting position',
    (tester) async {
      const safeArea = 22.0;
      tester.view.viewPadding = const FakeViewPadding(bottom: safeArea);
      tester.view.padding = const FakeViewPadding(bottom: safeArea);
      await _mount(tester);
      final field = find.byKey(const ValueKey('provider-model-search'));
      double bottom() => tester.getBottomLeft(field).dy;
      final resting = bottom();
      await tester.showKeyboard(field);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      tester.view.padding = const FakeViewPadding();
      await tester.pumpAndSettle();
      var previous = bottom();
      expect(previous, lessThan(550));
      await tester.tap(find.text('Cancel'));
      for (final height in <double>[240, 120, 60, 30, 22, 16, 8, 1, 0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        tester.view.padding = FakeViewPadding(
          bottom: (safeArea - height).clamp(0, safeArea),
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(bottom(), inInclusiveRange(previous, resting));
        previous = bottom();
      }
      await tester.pumpAndSettle();
      expect(bottom(), resting);
    },
  );

  testWidgets(
    'name editing, partial key preview and inline API changes preserve the saved key',
    (tester) async {
      final (settings, _) = await _mount(tester, config: true, width: 320);
      expect(find.textContaining('••••••••••••••••ZZ42'), findsOneWidget);
      final start = tester.getCenter(find.byIcon(Lucide.Camera));
      await _tap(tester, find.byKey(const ValueKey('provider-key')));
      await _tap(tester, find.text('My relay'));
      final name = find.byKey(const ValueKey('provider-name'));
      final editor = tester.widget<TextField>(name);
      expect(editor.focusNode!.hasFocus, isTrue);
      expect(editor.style!.fontSize, 15);
      expect(tester.getCenter(find.byIcon(Lucide.Camera)), start);
      await tester.enterText(name, 'Renamed');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(settings.getProviderConfig(_id).name, 'Renamed');
      expect(name, findsNothing);
      await _tap(tester, find.text('Claude'));
      expect(settings.getProviderConfig(_id).kind, ProviderKind.claude);
      expect(find.text('API Path'), findsNothing);
      expect(find.text('Claude Prompt Caching'), findsOneWidget);
      expect(
        settings.getProviderConfig(_id).apiKey,
        'sk-example-fake-key-ZZ42',
      );
      expect(find.byType(Dialog), findsNothing);
    },
  );

  group('mobile API key', () {
    const platforms = TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    });
    final row = find.byKey(const ValueKey('provider-key'));
    final field = find.descendant(of: row, matching: find.byType(TextField));
    final copy = find.byTooltip('Copy API key');
    const androidClipboard = MethodChannel('app.clipboard');

    testWidgets('receives the second tap while the keyboard opens', (
      tester,
    ) async {
      await _mount(tester, config: true);
      await _tap(tester, find.byTooltip('Show'));
      final point = tester.getCenter(field);
      await tester.tapAt(point);
      await tester.pump();
      for (final height in [80.0, 160.0, 240.0, 300.0, 334.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        await tester.pump(const Duration(milliseconds: 24));
      }
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      final editor = tester.widget<TextField>(field);
      expect(editor.focusNode!.hasFocus, isTrue);
      expect(editor.controller!.selection.isCollapsed, isFalse);
      expect(tester.getCenter(field), point);
      expect(tester.testTextInput.isVisible, isTrue);
    }, variant: platforms);

    testWidgets('stays visible above the keyboard on a short screen', (
      tester,
    ) async {
      await _mount(tester, config: true, width: 320);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      await tester.showKeyboard(field);
      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(row).dy, greaterThan(56));
      expect(tester.getBottomRight(row).dy, lessThanOrEqualTo(278));
    });

    testWidgets(
      'blocks page swipes only while focused and keeps tab buttons working',
      (tester) async {
        await _mount(tester, config: true);
        final pages = tester
            .widget<PageView>(find.byType(PageView))
            .controller!;
        final focus = tester.widget<TextField>(field).focusNode!;
        final start = tester.getCenter(field) + const Offset(80, 15);
        Future<void> swipe() async {
          await tester.dragFrom(start, const Offset(-260, 0));
          await tester.pumpAndSettle();
        }

        await _tap(tester, field);
        await swipe();
        expect(pages.page, 0);
        expect(focus.hasFocus, isTrue);
        await tester.tapAt(const Offset(8, 200));
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isFalse);
        await swipe();
        expect(pages.page, 1);
        await _tap(tester, find.text('Config'));
        await _tap(tester, field);
        await _tap(tester, find.text('Models'));
        expect(pages.page, 1);
        expect(tester.testTextInput.isVisible, isFalse);
      },
      variant: platforms,
    );

    testWidgets(
      'copies the whole current key without changing focus or visibility',
      (tester) async {
        await _mount(tester, config: true, width: 320);
        final writes = <String>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        final android = defaultTargetPlatform == TargetPlatform.android;
        final channel = android ? androidClipboard : SystemChannels.platform;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (android) {
            expect(call.method, 'setSensitiveText');
            writes.add(call.arguments as String);
            return true;
          }
          if (call.method == 'Clipboard.setData') {
            writes.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        await _tap(tester, copy);
        expect(writes, ['sk-example-fake-key-ZZ42']);
        expect(tester.widget<TextField>(field).obscureText, isTrue);
        expect(tester.testTextInput.isVisible, isFalse);
        expect(
          find.text('Copied to clipboard'),
          android ? findsNothing : findsOneWidget,
        );

        await _tap(tester, find.byTooltip('Show'));
        await tester.enterText(field, '  sk-updated-key  ');
        const selection = TextSelection(baseOffset: 5, extentOffset: 12);
        tester.widget<TextField>(field).controller!.selection = selection;
        await tester.pumpAndSettle();
        await _tap(tester, copy);
        expect(writes.last, 'sk-updated-key');
        final editor = tester.widget<TextField>(field);
        expect(editor.controller!.selection, selection);
        expect(editor.focusNode!.hasFocus, isTrue);
        expect(editor.obscureText, isFalse);
        await tester.enterText(field, '');
        await tester.pumpAndSettle();
        expect(copy, findsNothing);
      },
      variant: platforms,
    );

    testWidgets('reports clipboard errors without exposing the key', (
      tester,
    ) async {
      await _mount(tester, config: true);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(androidClipboard, (call) async {
        throw PlatformException(code: 'denied', message: '${call.arguments}');
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(androidClipboard, null),
      );
      await _tap(tester, copy);
      final toast = AppSnackBarManager().activeToasts.single.notification;
      expect(toast.type, NotificationType.error);
      expect(toast.message, 'Could not copy the API key. Please try again.');
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  testWidgets(
    'the keyboard leaves the connection card visible while editing the key',
    (tester) async {
      await _mount(tester, config: true);
      final key = find.byKey(const ValueKey('provider-key'));
      final field = find.descendant(of: key, matching: find.byType(TextField));
      await tester.showKeyboard(field);
      tester.view.viewInsets = const FakeViewPadding(bottom: 334);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(key).dy, greaterThan(56));
      expect(
        tester.getBottomLeft(find.byKey(const ValueKey('provider-path'))).dy,
        lessThan(516),
      );
      expect(tester.widget<TextField>(field).obscureText, isTrue);
    },
  );

  testWidgets(
    'model search highlights case-insensitive matches and cancel restores the list',
    (tester) async {
      const name = 'Writer (Fast)';
      final (settings, _) = await _mount(
        tester,
        width: 320,
        modelOverrides: {
          _models[1]: {'name': name, 'apiModelId': 'gateway/route-2'},
        },
      );
      final field = find.byKey(const ValueKey('provider-model-search'));
      await tester.enterText(field, '(fAsT)');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.getBottomRight(field).dy, lessThan(550));
      expect(_row(0), findsNothing);
      final title = tester.widget<Text>(
        find.descendant(
          of: _row(1),
          matching: find.byWidgetPredicate(
            (w) => w is Text && w.semanticsLabel == name,
          ),
        ),
      );
      final spans = (title.textSpan! as TextSpan).children!
          .whereType<TextSpan>();
      expect(
        spans.singleWhere((s) => s.text == '(Fast)').style!.backgroundColor,
        isNotNull,
      );
      for (final query in ['BeTa', 'ROUTE-2']) {
        await tester.enterText(field, query);
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: _row(1), matching: find.text(name)),
          findsOneWidget,
        );
        expect(_row(0), findsNothing);
      }
      expect(find.byTooltip('Delete all models').hitTestable(), findsNothing);
      await tester.enterText(field, '[missing]');
      await tester.pumpAndSettle();
      expect(find.textContaining('[missing]'), findsWidgets);
      expect(_row(1), findsNothing);
      await _tap(tester, find.text('Cancel'));
      expect(_row(0), findsOneWidget);
      expect(settings.getProviderConfig(_id).models, _models);
      await _tap(tester, find.byTooltip('Delete all models'));
      expect(find.byType(AlertDialog), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      expect(settings.getProviderConfig(_id).models, _models);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('desktop filters by display name, model key and upstream ID', (
    tester,
  ) async {
    await _mount(
      tester,
      desktop: true,
      modelOverrides: {
        _models[1]: {'name': 'Writer', 'apiModelId': 'gateway/route-2'},
      },
    );
    await _tap(tester, find.byKey(const ValueKey('search-icon')));
    final field = find.byKey(const ValueKey('search-field'));
    for (final query in ['wriTer', 'BeTa', 'ROUTE-2']) {
      await tester.enterText(field, query);
      await tester.pumpAndSettle();
      expect(find.text('Writer'), findsOneWidget);
      expect(find.text(_models.first), findsNothing);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('fal search matches curated names and saved endpoint names', (
    tester,
  ) async {
    final (settings, _) = await _mount(tester);
    final cfg = settings.getProviderConfig(_id);
    await settings.setProviderConfig(
      _id,
      cfg.copyWith(
        baseUrl: 'https://queue.fal.run',
        models: const ['fal-ai/nano-banana', 'custom'],
        modelOverrides: const {
          'custom': {
            'apiModelId': 'studio/paint',
            'falEndpoint': {
              'id': 'studio/paint',
              'category': 'text-to-image',
              'fields': {},
              'name': 'Art Studio',
            },
          },
        },
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('provider-model-search'));
    for (final name in ['Nano Banana', 'Art Studio']) {
      await tester.enterText(field, name.toLowerCase());
      await tester.pumpAndSettle();
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets(
    'batch removal clears references and undo merges models, overrides and selection',
    (tester) async {
      final (settings, chat) = await _mount(tester);
      await _tap(tester, find.byTooltip('Multi-select'));
      for (final i in [0, 1]) {
        await _tap(tester, _row(i));
      }
      await _tap(tester, find.byTooltip('Delete selected models'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(settings.getProviderConfig(_id).models, [_models.last]);
      expect(chat.cleared, [(_id, _models[0]), (_id, _models[1])]);
      final remaining = settings.getProviderConfig(_id);
      await settings.setProviderConfig(
        _id,
        remaining.copyWith(
          models: [...remaining.models, 'New'],
          name: 'Changed',
        ),
      );
      await tester.pump();
      await _tap(tester, find.text('Undo'));
      final after = settings.getProviderConfig(_id);
      expect(after.models, [..._models, 'New']);
      expect(after.name, 'Changed');
      expect(after.modelOverrides[_models[1]], {'contextWindow': 32768});
      expect(
        tester
            .widgetList<IosCheckbox>(find.byType(IosCheckbox))
            .where((w) => w.value),
        hasLength(2),
      );
    },
  );

  testWidgets(
    'swipe deletes immediately, undo recovers the original position',
    (tester) async {
      final (settings, chat) = await _mount(tester);
      await tester.timedDrag(
        _row(1),
        const Offset(-180, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Delete').hitTestable());
      expect(chat.cleared, [(_id, _models[1])]);
      expect(settings.getProviderConfig(_id).models, [
        _models.first,
        _models.last,
      ]);
      await _tap(tester, find.text('Undo'));
      expect(settings.getProviderConfig(_id).models, _models);
    },
  );

  testWidgets(
    'an inline failed test keeps its details until a connection edit',
    (tester) async {
      await _mount(tester, config: true);
      final button = find.text('Test');
      await Scrollable.ensureVisible(tester.element(button), alignment: .5);
      await tester.pumpAndSettle();
      expect(find.text('Not tested yet'), findsOneWidget);
      await _tapFailingRequest(tester, button);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Test failed'), findsOneWidget);
      await _tap(tester, find.text('Request details'));
      expect(
        tester
            .widget<ProviderTestDetails>(find.byType(ProviderTestDetails))
            .requestUrl,
        'https://example.test/v1/chat/completions',
      );
      final responses = find.byWidgetPredicate(
        (w) => w is IosSwitch && w.semanticLabel == 'Response API',
      );
      await Scrollable.ensureVisible(tester.element(responses), alignment: .4);
      await tester.pumpAndSettle();
      await _tap(tester, responses);
      expect(find.text('Configuration changed'), findsOneWidget);
      expect(find.text('Request details'), findsNothing);
      expect(find.text('API Path'), findsNothing);
      await _tap(tester, find.text('Models'));
      await _tap(tester, find.text('Config'));
      expect(find.text('Configuration changed'), findsOneWidget);
    },
  );

  testWidgets(
    'streaming is shared and failed checks keep row geometry through deletion and undo',
    (tester) async {
      final (settings, _) = await _mount(tester, config: true, width: 320);
      final stream = find.byWidgetPredicate(
        (w) => w is IosSwitch && w.semanticLabel == 'Use Streaming',
      );
      await Scrollable.ensureVisible(tester.element(stream), alignment: .55);
      await tester.pumpAndSettle();
      await _tap(tester, stream);
      await _tap(tester, find.text('Models'));
      final before = tester.getRect(_row(0));
      await _tap(tester, find.byTooltip('Multi-select'));
      expect(tester.widget<IosSwitch>(stream).value, isTrue);
      expect(tester.getRect(_row(0)), before);
      await _tap(tester, _row(0));
      await _tapFailingRequest(tester, find.text('Detect'));
      expect(tester.getRect(_row(0)), before);
      expect(
        find.descendant(of: _row(0), matching: find.textContaining('401')),
        findsOneWidget,
      );
      await _tap(tester, find.byTooltip('Delete models that failed detection'));
      expect(settings.getProviderConfig(_id).models, _models.skip(1));
      expect(find.byType(AlertDialog), findsNothing);
      await _tap(tester, find.text('Undo'));
      expect(settings.getProviderConfig(_id).models, _models);
      expect(
        find.byTooltip('Delete models that failed detection'),
        findsOneWidget,
      );
      expect(tester.getRect(_row(0)), before);
    },
  );

  testWidgets(
    'undo after selecting every model restores the selection from the empty state',
    (tester) async {
      final (settings, _) = await _mount(tester);
      await _tap(tester, find.byTooltip('Multi-select'));
      await _tap(tester, find.text('Select all'));
      await _tap(tester, find.byTooltip('Delete selected models'));
      expect(settings.getProviderConfig(_id).models, isEmpty);
      expect(find.text('Add manually'), findsOneWidget);
      expect(find.byKey(const ValueKey('provider-model-search')), findsNothing);
      await _tap(tester, find.text('Undo'));
      expect(find.text('Deselect all'), findsOneWidget);
      expect(settings.getProviderConfig(_id).models, _models);
    },
  );

  testWidgets(
    'desktop minus cleans references and offers undo above the pane',
    (tester) async {
      final (settings, chat) = await _mount(tester, desktop: true);
      final remove = find.byKey(
        ValueKey('desktop-provider-model-remove-${_models[1]}'),
      );
      await _tap(tester, remove);
      expect(settings.getProviderConfig(_id).models, [
        _models.first,
        _models.last,
      ]);
      expect(chat.cleared, [(_id, _models[1])]);
      expect(find.text('Removed Vendor/Beta'), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(settings.getProviderConfig(_id).models, _models);
      expect(settings.getProviderConfig(_id).modelOverrides[_models[1]], {
        'contextWindow': 32768,
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'desktop ignores an older result when the test model changes mid-request',
    (tester) async {
      await _mount(tester, desktop: true);
      await _tap(tester, find.byTooltip('Test'));
      await _tap(tester, find.text('Select Model'));
      await _tap(tester, find.text(_models.first).hitTestable().last);
      Finder inDialog(Finder f) =>
          find.descendant(of: find.byType(Dialog), matching: f);
      final button = inDialog(find.text('Test'));
      final client = _PendingTestClient();
      await HttpOverrides.runZoned(() async {
        await tester.tap(button);
        await tester.pump();
      }, createHttpClient: (_) => client);
      expect(client.started, isTrue);
      await tester.tap(inDialog(find.text(_models.first)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _tap(tester, find.text(_models[1]).hitTestable().last);
      await _tapFailingRequest(tester, button);
      client.release.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('403'), findsNothing);
      expect(inDialog(find.textContaining('401')), findsWidgets);
      await _tap(tester, find.text('Cancel'));
      expect(find.textContaining('401'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'desktop test result remains next to Test after closing the dialog',
    (tester) async {
      const name = 'My Writer';
      Map<String, dynamic> model(String displayName) => {
        'name': displayName,
        if (displayName != name) 'apiModelId': _models.first,
        'headers': [
          {'name': 'x-test', 'value': 'same'},
        ],
      };
      final (settings, _) = await _mount(
        tester,
        desktop: true,
        modelOverrides: {_models.first: model(name)},
      );
      await _tap(tester, find.byTooltip('Test'));
      await _tap(tester, find.text('Select Model'));
      await _tap(tester, find.text(name).hitTestable().last);
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text(name)),
        findsOneWidget,
      );
      await _tapFailingRequest(
        tester,
        find.descendant(of: find.byType(Dialog), matching: find.text('Test')),
      );
      await _tap(tester, find.text('Cancel'));
      expect(find.byType(Dialog), findsNothing);
      expect(find.text(name), findsNWidgets(2)); // Model list and test result.
      await settings.setProviderConfig(
        _id,
        settings
            .getProviderConfig(_id)
            .copyWith(modelOverrides: {_models.first: model('Renamed')}),
      );
      await tester.pumpAndSettle();
      expect(find.text('Renamed'), findsNWidgets(2));
      expect(find.text('Test failed'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Test failed')).dy,
        closeTo(tester.getCenter(find.text('Test')).dy, 3),
      );
      await settings.setProviderConfig(
        _id,
        settings
            .getProviderConfig(_id)
            .copyWith(
              modelOverrides: {
                _models.first: {...model('Renamed'), 'apiProtocol': 'gemini'},
              },
            ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Test failed'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
}
