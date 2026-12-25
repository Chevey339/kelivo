import '../widgets/settings_search_target.dart';
import '../font_size_input.dart';
import '../widgets/text_attachment_limit_row.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart' show DeviceGestureSettings, kTouchSlop;
import 'mobile_background_settings_page.dart';
import 'sidebar_settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../../../icons/lucide_adapter.dart';
import 'package:syncfusion_flutter_sliders/sliders.dart';
import 'package:syncfusion_flutter_core/theme.dart';
import '../../../core/providers/settings_provider.dart';
import 'auto_retry_page.dart';
import 'google_fonts_picker_page.dart';
import 'image_settings_page.dart';
import 'token_usage_display_page.dart';
import 'message_style_settings_page.dart';
import 'theme_settings_page.dart';
import '../../../theme/palettes.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/app_language.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/text_input_dialog.dart';
import '../../../shared/widgets/option_sheet.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../shared/widgets/tip_icon.dart';
import '../../../core/services/haptics.dart';
import 'package:file_picker/file_picker.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';

class DisplaySettingsPage extends StatefulWidget {
  const DisplaySettingsPage({super.key});

  @override
  State<DisplaySettingsPage> createState() => _DisplaySettingsPageState();
}

class _DisplaySettingsPageState extends State<DisplaySettingsPage> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();

    String paletteName() {
      final settings = context.read<SettingsProvider>();
      final palette = ThemePalettes.byId(settings.themePaletteId);
      return palette.displayName(l10n);
    }

    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: _TactileIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.settingsPageDisplay),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          // header(l10n.displaySettingsPageThemeSettingsTitle),
          SectionCard(
            children: [
              _iosNavRow(
                context,
                icon: Lucide.Palette,
                label: l10n.displaySettingsPageThemeSettingsTitle,
                detailText: paletteName(),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ThemeSettingsPage()),
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Languages,
                label: l10n.displaySettingsPageLanguageTitle,
                detailBuilder: (ctx) {
                  final settings = ctx.watch<SettingsProvider>();
                  String labelFor(Locale l) {
                    return AppLanguage.fromLocale(l).nativeName;
                  }

                  return Text(
                    settings.isFollowingSystemLocale
                        ? l10n.settingsPageSystemMode
                        : labelFor(settings.appLocale),
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.6),
                      fontSize: 13,
                    ),
                  );
                },
                onTap: () async {
                  await _showLanguageSheet(context);
                  if (mounted) setState(() {});
                },
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.panelLeft,
                label: l10n.sidebarSettingsTitle,
                onTap: () => openSidebarSettings(context),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.MessageCircleMore,
                label: l10n.displaySettingsPageChatItemDisplayTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ChatItemDisplaySettingsPage(),
                  ),
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.TextInitial,
                label: l10n.displaySettingsPageRenderingSettingsTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RenderingSettingsPage(),
                  ),
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.eclipse,
                label: l10n.displaySettingsPageBehaviorStartupTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const BehaviorStartupSettingsPage(),
                  ),
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Image,
                label: l10n.imageSettingsPageTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ImageSettingsPage()),
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.MessageSquare,
                label: l10n.messageStyleSettingsPageTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MessageStyleSettingsPage(),
                  ),
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.RefreshCw,
                label: l10n.settingsPageAutoRetry,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AutoRetryPage()),
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Vibrate,
                label: l10n.displaySettingsPageHapticsSettingsTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const HapticsSettingsPage(),
                  ),
                ),
              ),
              _iosDivider(context),
              if (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS) ...[
                _iosNavRow(
                  context,
                  icon: Lucide.Activity,
                  label: l10n.backgroundSettingsTitle,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MobileBackgroundSettingsPage(),
                    ),
                  ),
                ),
                _iosDivider(context),
              ],
              _iosNavRow(
                context,
                icon: Lucide.SlidersHorizontal,
                label: l10n.displaySettingsPageModelSelectorTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ModelSelectorSettingsPage(),
                  ),
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Type,
                label: l10n.displaySettingsPageAppFontTitle,
                detailText: settings.appFontLocalAlias != null
                    ? l10n.displaySettingsPageFontLocalFileLabel
                    : settings.appFontFamily ??
                          l10n.desktopFontFamilySystemDefault,
                onTap: () => _showMobileFontSourceSheet(
                  context,
                  applyFont: settings.setAppFontFromLocal,
                  reset: settings.clearAppFont,
                ),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Code,
                label: l10n.displaySettingsPageCodeFontTitle,
                detailText: settings.codeFontLocalAlias != null
                    ? l10n.displaySettingsPageFontLocalFileLabel
                    : settings.codeFontFamily ??
                          l10n.desktopFontFamilyMonospaceDefault,
                onTap: () => _showMobileFontSourceSheet(
                  context,
                  applyFont: settings.setCodeFontFromLocal,
                  reset: settings.clearCodeFont,
                ),
              ),
              _iosDivider(context),
              if (!kIsWeb &&
                  (defaultTargetPlatform == TargetPlatform.android ||
                      defaultTargetPlatform == TargetPlatform.iOS)) ...[
                _iosNavRow(
                  context,
                  icon: Lucide.SquareTerminal,
                  label: l10n.displaySettingsPageTerminalFontTitle,
                  detailText: settings.terminalFontFamily == null
                      ? l10n.desktopFontFamilyMonospaceDefault
                      : l10n.displaySettingsPageFontLocalFileLabel,
                  onTap: () => _showMobileFontSourceSheet(
                    context,
                    applyFont: settings.setTerminalFontFromLocal,
                    reset: settings.clearTerminalFont,
                  ),
                ),
                _iosDivider(context),
              ],
              _iosNavRow(
                context,
                icon: Lucide.CaseSensitive,
                label: l10n.displaySettingsPageChatFontSizeTitle,
                detailText: '${formatFontSize(settings.chatFontScale * 100)}%',
                onTap: () => _showFontSizeSheet(context),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Braces,
                label: l10n.displaySettingsPageCodeFontSizeTitle,
                detailText: settings.codeFontSize == null
                    ? l10n.displaySettingsPageCodeFontSizeFollow
                    : '${formatFontSize(settings.codeFontSize!)} px',
                onTap: () => _showFontSizeSheet(context, code: true),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.ArrowDown,
                label: l10n.displaySettingsPageAutoScrollEnableTitle,
                detailBuilder: (ctx) {
                  final enabled = ctx
                      .watch<SettingsProvider>()
                      .autoScrollEnabled;
                  return Text(
                    enabled
                        ? l10n.displaySettingsPageAutoScrollEnabledLabel
                        : l10n.displaySettingsPageAutoScrollDisabledLabel,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.6),
                      fontSize: 13,
                    ),
                  );
                },
                onTap: () => _showAutoScrollSheet(context),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Image,
                label: l10n.displaySettingsPageChatBackgroundMaskTitle,
                detailBuilder: (ctx) {
                  final v = ctx
                      .watch<SettingsProvider>()
                      .chatBackgroundMaskStrength;
                  return Text(
                    '${(v * 100).round()}%',
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.6),
                      fontSize: 13,
                    ),
                  );
                },
                onTap: () => _showChatBackgroundMaskSheet(context),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.RectangleHorizontal,
                label: l10n.displaySettingsPageChatInputBackgroundOpacityTitle,
                detailBuilder: (ctx) {
                  final brightness = Theme.of(ctx).brightness;
                  final settings = ctx.watch<SettingsProvider>();
                  final opacity = settings.chatInputBackgroundOpacityFor(
                    brightness,
                  );
                  return Text(
                    '${(opacity * 100).round()}%',
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.6),
                      fontSize: 13,
                    ),
                  );
                },
                onTap: () => _showChatInputBackgroundOpacitySheet(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showMobileFontSourceSheet(
    BuildContext context, {
    required LocalFontSetter applyFont,
    required Future<void> Function() reset,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _sheetOption(
                ctx,
                label: l10n.googleFontsTitle,
                onTap: () => Navigator.of(ctx).pop('google'),
              ),
              _sheetDividerNoIcon(ctx),
              _sheetOption(
                ctx,
                label: l10n.fontPickerChooseLocalFile,
                onTap: () => Navigator.of(ctx).pop('local'),
              ),
              _sheetDividerNoIcon(ctx),
              _sheetOption(
                ctx,
                label: l10n.displaySettingsPageFontResetLabel,
                onTap: () => Navigator.of(ctx).pop('reset'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null) return;
    if (!context.mounted) return;

    if (choice == 'google') {
      await showGoogleFontsPicker(context, applyFont: applyFont);
      return;
    }
    if (choice == 'local') {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf'],
      );
      final path = res?.files.singleOrNull?.path;
      if (path == null) return;
      if (!context.mounted) return;
      final applied = await applyFont(path: path);
      if (!applied && context.mounted) {
        showAppSnackBar(
          context,
          message: l10n.fontPickerImportFailed,
          type: NotificationType.error,
        );
      }
      return;
    }
    if (choice == 'reset') await reset();
  }

  Future<void> _showLanguageSheet(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _sheetOption(
                    ctx,
                    label: l10n.settingsPageSystemMode,
                    onTap: () => Navigator.of(ctx).pop('system'),
                  ),
                  for (final language in AppLanguage.values) ...[
                    _sheetDividerNoIcon(ctx),
                    _sheetOption(
                      ctx,
                      label: language.nativeName,
                      onTap: () => Navigator.of(ctx).pop(language.tag),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
    if (selected == null) return;
    if (!context.mounted) return;

    final settings = context.read<SettingsProvider>();
    if (selected == 'system') {
      await settings.setAppLocaleFollowSystem();
    } else {
      final language = AppLanguage.fromTag(selected);
      if (language != null) await settings.setAppLocale(language.locale);
    }
  }

  Future<void> _showFontSizeSheet(
    BuildContext context, {
    bool code = false,
  }) async {
    // SfSlider checks only horizontal displacement. At the fine drag threshold,
    // a little sideways drift while swiping the sheet can reach it first.
    const dragSlop = 2.0;
    final scrollSlop =
        MediaQuery.gestureSettingsOf(context).touchSlop ?? kTouchSlop;
    Offset? dragStart;
    bool verticalDrag = false;
    void endDrag(PointerEvent _) {
      dragStart = null;
      verticalDrag = false;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        final settings = context.watch<SettingsProvider>();
        final title = code
            ? l10n.displaySettingsPageCodeFontSizeTitle
            : l10n.displaySettingsPageChatFontSizeTitle;
        final min = code ? SettingsProvider.minCodeFontSize : 50.0;
        final max = code ? SettingsProvider.maxCodeFontSize : 150.0;
        final step = code ? 0.1 : 1.0;
        final unit = code ? ' px' : '%';
        // Both mobile code block styles start at 13 logical pixels.
        final value = code
            ? settings.codeFontSize ?? 13 * settings.chatFontScale
            : settings.chatFontScale * 100;
        String label(dynamic n) =>
            '${formatFontSize((n as num).toDouble())}$unit';

        void setSize(double next) {
          final rounded = (next * 100).round() / 100;
          if (code) {
            settings.setCodeFontSize(rounded);
          } else {
            settings.setChatFontScale(rounded / 100);
          }
        }

        Future<void> editSize() async {
          final range = '${min.toInt()}–${max.toInt()}$unit';
          final input = await showDialog<String>(
            context: context,
            builder: (context) => TextInputDialog(
              title: '$title ($range)',
              initialValue: formatFontSize(value),
              hint: range,
              invalidMessage: range,
              submitLabel: MaterialLocalizations.of(context).okButtonLabel,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              valid: (text) {
                final size = parseFontSize(text);
                return size != null && size >= min && size <= max;
              },
            ),
          );
          if (context.mounted && input != null) setSize(parseFontSize(input)!);
        }

        return SafeArea(
          child: SingleChildScrollView(
            reverse: true,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Keep the controls anchored when the preview wraps.
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceFill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    code
                        ? 'final answer = 42;'
                        : l10n.displaySettingsPageChatFontSampleText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: code ? value : 16 * settings.chatFontScale,
                      fontFamily: code
                          ? settings.codeFontFamily ?? 'monospace'
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (code)
                  _iosSwitchRow(
                    context,
                    label: l10n.displaySettingsPageCodeFontSizeFollow,
                    value: settings.codeFontSize == null,
                    onChanged: (follow) {
                      if (follow) {
                        settings.setCodeFontSize(null);
                      } else {
                        setSize(value);
                      }
                    },
                  ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: AppFontWeights.semibold,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.appColors.surfaceFill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IosIconButton(
                            icon: LucideIcons.minus,
                            size: 18,
                            minSize: 44,
                            enabled: value > min,
                            tooltip: l10n.genuiDecrease(title),
                            onTap: () => setSize(value - step),
                          ),
                          Flexible(
                            child: DefaultTextStyle.merge(
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: AppFontWeights.medium,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                              // Keep the controls in place as precision changes.
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: IndexedStack(
                                  alignment: Alignment.center,
                                  children: [
                                    IosTextButton(
                                      label: label(value),
                                      padding: EdgeInsets.zero,
                                      fontSize: 16,
                                      onPressed: editSize,
                                    ),
                                    Text(code ? '00.00 px' : '100.00%'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          IosIconButton(
                            icon: LucideIcons.plus,
                            size: 18,
                            minSize: 44,
                            enabled: value < max,
                            tooltip: l10n.genuiIncrease(title),
                            onTap: () => setSize(value + step),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // A 1% step spans about 3 logical pixels on a phone. The
                // default drag threshold can skip several steps on first move.
                Listener(
                  onPointerDown: (event) => dragStart = event.position,
                  onPointerMove: (event) {
                    final start = dragStart;
                    if (start == null) return;
                    final delta = event.position - start;
                    final dx = delta.dx.abs();
                    final dy = delta.dy.abs();
                    // Leave taps alone until either drag threshold is crossed.
                    if (dx <= dragSlop && dy <= scrollSlop) return;
                    verticalDrag = dy > dx;
                    // A vertical wobble can still turn into a horizontal drag.
                    if (!verticalDrag || dy > scrollSlop) dragStart = null;
                  },
                  onPointerUp: endDrag,
                  onPointerCancel: endDrag,
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      gestureSettings: const DeviceGestureSettings(
                        touchSlop: dragSlop,
                      ),
                    ),
                    child: SfSliderTheme(
                      data: SfSliderThemeData(
                        activeTrackHeight: 8,
                        inactiveTrackHeight: 8,
                        overlayRadius: 14,
                        activeTrackColor: cs.primary,
                        inactiveTrackColor: cs.onSurface.withValues(
                          alpha: isDark ? 0.25 : 0.20,
                        ),
                        tooltipBackgroundColor: cs.primary,
                        tooltipTextStyle: TextStyle(
                          color: cs.onPrimary,
                          fontWeight: AppFontWeights.semibold,
                        ),
                        activeTickColor: cs.onSurface.withValues(
                          alpha: isDark ? 0.45 : 0.35,
                        ),
                        inactiveTickColor: cs.onSurface.withValues(
                          alpha: isDark ? 0.30 : 0.25,
                        ),
                        activeMinorTickColor: cs.onSurface.withValues(
                          alpha: isDark ? 0.34 : 0.28,
                        ),
                        inactiveMinorTickColor: cs.onSurface.withValues(
                          alpha: isDark ? 0.24 : 0.20,
                        ),
                      ),
                      child: SfSlider(
                        value: value,
                        min: min,
                        max: max,
                        stepSize: step,
                        showTicks: true,
                        showLabels: true,
                        interval: code ? 6 : 50,
                        minorTicksPerInterval: 4,
                        enableTooltip: true,
                        tooltipShape: const SfPaddleTooltipShape(),
                        labelFormatterCallback: (value, _) => label(value),
                        tooltipTextFormatterCallback: (value, _) =>
                            label(value),
                        semanticFormatterCallback: label,
                        thumbIcon: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: cs.primary,
                            shape: BoxShape.circle,
                            boxShadow: isDark
                                ? []
                                : [
                                    BoxShadow(
                                      color: cs.shadow.withValues(alpha: 0.08),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                          ),
                        ),
                        onChanged: (value) {
                          if (!verticalDrag) setSize((value as num).toDouble());
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAutoScrollSheet(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final choice = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  l10n.displaySettingsPageAutoScrollSubtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(
                      ctx,
                    ).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _sheetOption(
                ctx,
                label: l10n.displaySettingsPageAutoScrollEnabledLabel,
                onTap: () => Navigator.of(ctx).pop(true),
              ),
              _sheetDividerNoIcon(ctx),
              _sheetOption(
                ctx,
                label: l10n.displaySettingsPageAutoScrollDisabledLabel,
                onTap: () => Navigator.of(ctx).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    await context.read<SettingsProvider>().setAutoScrollEnabled(choice);
  }

  Future<void> _showChatBackgroundMaskSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      isScrollControlled: false,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Builder(
              builder: (context) {
                final theme = Theme.of(context);
                final cs = theme.colorScheme;
                final isDark = theme.brightness == Brightness.dark;
                final strength = context
                    .watch<SettingsProvider>()
                    .chatBackgroundMaskStrength;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '0%',
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.7),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SfSliderTheme(
                            data: SfSliderThemeData(
                              activeTrackHeight: 8,
                              inactiveTrackHeight: 8,
                              overlayRadius: 14,
                              activeTrackColor: cs.primary,
                              inactiveTrackColor: cs.onSurface.withValues(
                                alpha: isDark ? 0.25 : 0.20,
                              ),
                              tooltipBackgroundColor: cs.primary,
                              tooltipTextStyle: TextStyle(
                                color: cs.onPrimary,
                                fontWeight: AppFontWeights.semibold,
                              ),
                              activeTickColor: cs.onSurface.withValues(
                                alpha: isDark ? 0.45 : 0.35,
                              ),
                              inactiveTickColor: cs.onSurface.withValues(
                                alpha: isDark ? 0.30 : 0.25,
                              ),
                              activeMinorTickColor: cs.onSurface.withValues(
                                alpha: isDark ? 0.34 : 0.28,
                              ),
                              inactiveMinorTickColor: cs.onSurface.withValues(
                                alpha: isDark ? 0.24 : 0.20,
                              ),
                            ),
                            child: SfSlider(
                              value: (strength * 100).roundToDouble(),
                              min: 0.0,
                              max: 200.0001,
                              stepSize: 5.0,
                              showTicks: true,
                              showLabels: true,
                              interval: 50,
                              minorTicksPerInterval: 1,
                              enableTooltip: true,
                              shouldAlwaysShowTooltip: false,
                              tooltipShape: const SfPaddleTooltipShape(),
                              labelFormatterCallback: (value, text) =>
                                  '${(value as double).round()}%',
                              thumbIcon: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: cs.primary,
                                  shape: BoxShape.circle,
                                  boxShadow: isDark
                                      ? []
                                      : [
                                          BoxShadow(
                                            color: cs.shadow.withValues(
                                              alpha: 0.08,
                                            ),
                                            blurRadius: 8,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                ),
                              ),
                              onChanged: (v) => context
                                  .read<SettingsProvider>()
                                  .setChatBackgroundMaskStrength(
                                    ((v as double) / 100.0).clamp(0.0, 2.0),
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(strength * 100).round()}%',
                          style: TextStyle(color: cs.onSurface, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _showChatInputBackgroundOpacitySheet(
    BuildContext context,
  ) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      isScrollControlled: false,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Builder(
              builder: (context) {
                final theme = Theme.of(context);
                final isDark = theme.brightness == Brightness.dark;
                final l10n = AppLocalizations.of(context)!;
                final settings = context.watch<SettingsProvider>();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _chatInputOpacitySlider(
                      context,
                      label: l10n.settingsPageLightMode,
                      brightness: Brightness.light,
                      opacity: settings.chatInputBackgroundOpacityLight,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 18),
                    _chatInputOpacitySlider(
                      context,
                      label: l10n.settingsPageDarkMode,
                      brightness: Brightness.dark,
                      opacity: settings.chatInputBackgroundOpacityDark,
                      isDark: isDark,
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _chatInputOpacitySlider(
    BuildContext context, {
    required String label,
    required Brightness brightness,
    required double opacity,
    required bool isDark,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 13,
            fontWeight: AppFontWeights.semibold,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              '0%',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.7),
                fontSize: 12,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SfSliderTheme(
                data: SfSliderThemeData(
                  activeTrackHeight: 8,
                  inactiveTrackHeight: 8,
                  overlayRadius: 14,
                  activeTrackColor: cs.primary,
                  inactiveTrackColor: cs.onSurface.withValues(
                    alpha: isDark ? 0.25 : 0.20,
                  ),
                  tooltipBackgroundColor: cs.primary,
                  tooltipTextStyle: TextStyle(
                    color: cs.onPrimary,
                    fontWeight: AppFontWeights.semibold,
                  ),
                  activeTickColor: cs.onSurface.withValues(
                    alpha: isDark ? 0.45 : 0.35,
                  ),
                  inactiveTickColor: cs.onSurface.withValues(
                    alpha: isDark ? 0.30 : 0.25,
                  ),
                  activeMinorTickColor: cs.onSurface.withValues(
                    alpha: isDark ? 0.34 : 0.28,
                  ),
                  inactiveMinorTickColor: cs.onSurface.withValues(
                    alpha: isDark ? 0.24 : 0.20,
                  ),
                ),
                child: SfSlider(
                  value: (opacity * 100).roundToDouble(),
                  min: 0.0,
                  max: 100.0001,
                  stepSize: 5.0,
                  showTicks: true,
                  showLabels: true,
                  interval: 25,
                  minorTicksPerInterval: 1,
                  enableTooltip: true,
                  shouldAlwaysShowTooltip: false,
                  tooltipShape: const SfPaddleTooltipShape(),
                  labelFormatterCallback: (value, text) =>
                      '${(value as double).round()}%',
                  thumbIcon: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: cs.primary,
                      shape: BoxShape.circle,
                      boxShadow: isDark
                          ? []
                          : [
                              BoxShadow(
                                color: cs.shadow.withValues(alpha: 0.08),
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                    ),
                  ),
                  onChanged: (v) => context
                      .read<SettingsProvider>()
                      .setChatInputBackgroundOpacity(
                        brightness,
                        ((v as double) / 100.0).clamp(0.0, 1.0),
                      ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${(opacity * 100).round()}%',
              style: TextStyle(color: cs.onSurface, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }
}

// --- iOS-style helpers ---

Widget _iosDivider(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return Divider(
    height: 6,
    thickness: 0.6,
    indent: 54,
    endIndent: 12,
    color: cs.outlineVariant.withValues(alpha: 0.18),
  );
}

class _AnimatedPressColor extends StatelessWidget {
  const _AnimatedPressColor({
    required this.pressed,
    required this.base,
    required this.builder,
  });
  final bool pressed;
  final Color base;
  final Widget Function(Color color) builder;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final target = pressed
        ? (Color.lerp(base, cs.surface, 0.55) ?? base)
        : base;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: target),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, color, _) => builder(color ?? base),
    );
  }
}

class _TactileRow extends StatefulWidget {
  const _TactileRow({required this.builder, this.onTap, this.haptics = true});
  final Widget Function(bool pressed) builder;
  final VoidCallback? onTap;
  final bool haptics;
  @override
  State<_TactileRow> createState() => _TactileRowState();
}

class _TactileRowState extends State<_TactileRow> {
  bool _pressed = false;
  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
      onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
      onTapCancel: widget.onTap == null ? null : () => _setPressed(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptics &&
                  context.read<SettingsProvider>().hapticsOnListItemTap) {
                Haptics.soft();
              }
              widget.onTap!.call();
            },
      child: widget.builder(_pressed),
    );
  }
}

class _TactileIconButton extends StatefulWidget {
  const _TactileIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.size = 22,
  });
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final double size;
  @override
  State<_TactileIconButton> createState() => _TactileIconButtonState();
}

class _TactileIconButtonState extends State<_TactileIconButton> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final base = widget.color;
    final pressColor = base.withValues(alpha: 0.7);
    final icon = Icon(
      widget.icon,
      size: widget.size,
      color: _pressed ? pressColor : base,
    );
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          Haptics.light();
          widget.onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: icon,
        ),
      ),
    );
  }
}

Widget _iosNavRow(
  BuildContext context, {
  required IconData icon,
  required String label,
  VoidCallback? onTap,
  String? detailText,
  Widget Function(BuildContext ctx)? detailBuilder,
}) {
  final cs = Theme.of(context).colorScheme;
  final interactive = onTap != null;
  final row = _TactileRow(
    onTap: onTap,
    haptics: true,
    builder: (pressed) {
      final baseColor = cs.onSurface.withValues(alpha: 0.9);
      return _AnimatedPressColor(
        pressed: pressed,
        base: baseColor,
        builder: (c) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                SizedBox(width: 36, child: Icon(icon, size: 20, color: c)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 15, color: c),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (detailBuilder != null)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurface.withValues(alpha: 0.6),
                          ),
                          child: detailBuilder(context),
                        ),
                      ),
                    ),
                  )
                else if (detailText != null)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          detailText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (interactive) Icon(Lucide.ChevronRight, size: 16, color: c),
              ],
            ),
          );
        },
      );
    },
  );
  return SettingsSearchTarget.wrap(context, label, row);
}

Widget _iosSwitchRow(
  BuildContext context, {
  IconData? icon,
  required String label,
  String? subtitle,
  String? tip,
  required bool value,
  required ValueChanged<bool>? onChanged,
}) {
  final cs = Theme.of(context).colorScheme;
  final row = Padding(
    padding: EdgeInsets.symmetric(
      horizontal: 12,
      vertical: subtitle == null ? 2 : 8,
    ),
    child: Row(
      children: [
        Expanded(
          child: _TactileRow(
            onTap: onChanged == null ? null : () => onChanged(!value),
            builder: (pressed) {
              final baseColor = cs.onSurface.withValues(
                alpha: onChanged == null ? 0.45 : 0.9,
              );
              return _AnimatedPressColor(
                pressed: pressed,
                base: baseColor,
                builder: (c) {
                  return Row(
                    children: [
                      if (icon != null) ...[
                        SizedBox(
                          width: 36,
                          child: Icon(icon, size: 20, color: c),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: TextStyle(fontSize: 15, color: c),
                            ),
                            if (subtitle != null && subtitle.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.2,
                                  color: cs.onSurface.withValues(alpha: 0.56),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
        if (tip != null) TipIcon(message: tip),
        const SizedBox(width: 12),
        IosSwitch(value: value, onChanged: onChanged),
      ],
    ),
  );
  return SettingsSearchTarget.wrap(context, label, row);
}

Widget _sheetOption(
  BuildContext context, {
  IconData? icon,
  required String label,
  required VoidCallback onTap,
}) {
  final cs = Theme.of(context).colorScheme;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return _TactileRow(
    onTap: onTap,
    builder: (pressed) {
      final base = cs.onSurface;
      final target = pressed
          ? (Color.lerp(base, cs.surface, 0.55) ?? base)
          : base;
      final bgTarget = pressed
          ? (cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.05))
          : Colors.transparent;
      return TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: target),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        builder: (context, color, _) {
          final c = color ?? base;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            color: bgTarget,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                if (icon != null) ...[
                  SizedBox(width: 24, child: Icon(icon, size: 20, color: c)),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(label, style: TextStyle(fontSize: 15, color: c)),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

Widget _sheetDividerNoIcon(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return Divider(
    height: 1,
    thickness: 0.6,
    indent: 16,
    endIndent: 16,
    color: cs.outlineVariant.withValues(alpha: 0.18),
  );
}

Future<void> _showMobileMessageNavModeSheet(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final choice = await showModalBottomSheet<MobileMessageNavButtonsMode>(
    context: context,
    backgroundColor: context.overlaySurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _sheetOption(
              ctx,
              label: l10n.displaySettingsPageMessageNavButtonsModeAlways,
              onTap: () =>
                  Navigator.of(ctx).pop(MobileMessageNavButtonsMode.always),
            ),
            _sheetDividerNoIcon(ctx),
            _sheetOption(
              ctx,
              label: l10n.displaySettingsPageMessageNavButtonsModeScroll,
              onTap: () =>
                  Navigator.of(ctx).pop(MobileMessageNavButtonsMode.scroll),
            ),
            _sheetDividerNoIcon(ctx),
            _sheetOption(
              ctx,
              label: l10n.displaySettingsPageMessageNavButtonsModeNever,
              onTap: () =>
                  Navigator.of(ctx).pop(MobileMessageNavButtonsMode.never),
            ),
          ],
        ),
      ),
    ),
  );
  if (choice == null) return;
  if (!context.mounted) return;
  await context.read<SettingsProvider>().setMobileMessageNavButtonsMode(choice);
}

// --- Subpages ---

class ModelSelectorSettingsPage extends StatelessWidget {
  const ModelSelectorSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sp = context.watch<SettingsProvider>();
    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: _TactileIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.displaySettingsPageModelSelectorTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          SectionCard(
            children: [
              _iosSwitchRow(
                context,
                icon: LucideIcons.rows2,
                label: l10n.displaySettingsPageModelSelectorTwoLineTitle,
                subtitle: l10n.displaySettingsPageModelSelectorTwoLineSubtitle,
                value: sp.mobileModelSelectorTwoLine,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setMobileModelSelectorTwoLine(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: LucideIcons.panelRight,
                label: l10n.displaySettingsPageModelSelectorRightRailTitle,
                subtitle:
                    l10n.displaySettingsPageModelSelectorRightRailSubtitle,
                value: sp.mobileModelSelectorRightRail,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setMobileModelSelectorRightRail(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: LucideIcons.chevronsUpDown,
                label: l10n.displaySettingsPageModelSelectorAutoExpandTitle,
                subtitle:
                    l10n.displaySettingsPageModelSelectorAutoExpandSubtitle,
                value: sp.mobileModelSelectorAutoExpand,
                onChanged: sp.setMobileModelSelectorAutoExpand,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ChatItemDisplaySettingsPage extends StatelessWidget {
  const ChatItemDisplaySettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sp = context.watch<SettingsProvider>();
    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: _TactileIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.displaySettingsPageChatItemDisplayTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          SectionCard(
            children: [
              _iosSwitchRow(
                context,
                icon: Lucide.User,
                label: l10n.displaySettingsPageShowUserAvatarTitle,
                value: sp.showUserAvatar,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowUserAvatar(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.MessageCircle,
                label: l10n.displaySettingsPageShowUserNameTitle,
                value: sp.showUserName,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowUserName(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.clock,
                label: l10n.displaySettingsPageShowUserTimestampTitle,
                value: sp.showUserTimestamp,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowUserTimestamp(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Ellipsis,
                label: l10n.displaySettingsPageShowUserMessageActionsTitle,
                value: sp.showUserMessageActions,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setShowUserMessageActions(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Bot,
                label: l10n.displaySettingsPageChatModelIconTitle,
                value: sp.showModelIcon,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowModelIcon(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Bot,
                label: l10n.displaySettingsPageUseNewAssistantAvatarUxTitle,
                value: sp.useNewAssistantAvatarUx,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setUseNewAssistantAvatarUx(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.MessageSquare,
                label: l10n.displaySettingsPageShowModelNameTitle,
                value: sp.showModelName,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowModelName(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.clock,
                label: l10n.displaySettingsPageShowModelTimestampTitle,
                value: sp.showModelTimestamp,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowModelTimestamp(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Globe,
                label: l10n.displaySettingsPageShowProviderInChatMessageTitle,
                value: sp.showProviderInChatMessage,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setShowProviderInChatMessage(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Type,
                label: l10n.displaySettingsPageShowTokenStatsTitle,
                value: sp.showTokenStats,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowTokenStats(v),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Calculator,
                label: l10n.tokenUsageDisplayTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const TokenUsageDisplayPage(),
                  ),
                ),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Sparkles,
                label: l10n.displaySettingsPageShowThinkingCardsTitle,
                tip: l10n.displaySettingsPageShowThinkingCardsSubtitle,
                value: sp.showThinkingCards,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowThinkingCards(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Languages,
                label: l10n.displaySettingsShowThinkingTranslation,
                tip: l10n.displaySettingsThinkingTranslationHint,
                value: sp.showThinkingTranslation,
                onChanged: sp.showThinkingCards
                    ? sp.setShowThinkingTranslation
                    : null,
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Wrench,
                label: l10n.displaySettingsPageShowToolCardsTitle,
                tip: l10n.displaySettingsPageShowToolCardsSubtitle,
                value: sp.showToolCards,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowToolCards(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Image,
                label: l10n.displayChatImagesAtToolCall,
                value: sp.inlineChatImages,
                onChanged: sp.setInlineChatImages,
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.info,
                label: l10n.displayChatImageInfo,
                value: sp.showChatImageInfo,
                onChanged: sp.setShowChatImageInfo,
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.ExternalLink,
                label: l10n.displayChatImageLink,
                value: sp.showChatImageLink,
                onChanged: sp.setShowChatImageLink,
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.FileText,
                label: l10n.displaySettingsPageShowProducedFilesTitle,
                tip: l10n.displaySettingsPageShowProducedFilesSubtitle,
                value: sp.showProducedFiles,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowProducedFiles(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Lightbulb,
                label: l10n.displaySettingsShowReasoningLevelBadge,
                tip: l10n.displaySettingsShowReasoningLevelBadgeSubtitle,
                value: sp.showReasoningLevelBadge,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setShowReasoningLevelBadge(v),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class RenderingSettingsPage extends StatelessWidget {
  const RenderingSettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sp = context.watch<SettingsProvider>();
    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: _TactileIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.displaySettingsPageRenderingSettingsTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          SectionCard(
            children: [
              _iosSwitchRow(
                context,
                icon: Lucide.Hash,
                label: l10n.displaySettingsPageEnableDollarLatexTitle,
                value: sp.enableDollarLatex,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setEnableDollarLatex(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Code,
                label: l10n.displaySettingsPageEnableMathTitle,
                value: sp.enableMathRendering,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setEnableMathRendering(v),
              ),
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.Type,
                label: l10n.displaySettingsPageMathFontTitle,
                detailText: l10n.displaySettingsPageMathFontName(
                  sp.chatMathFont.name,
                ),
                onTap: () async {
                  final font = await showOptionSheet<ChatMathFont>(
                    context,
                    title: l10n.displaySettingsPageMathFontTitle,
                    selected: sp.chatMathFont,
                    items: [
                      for (final font in ChatMathFont.values)
                        OptionSheetItem(
                          value: font,
                          label: l10n.displaySettingsPageMathFontName(
                            font.name,
                          ),
                        ),
                    ],
                  );
                  if (font != null && context.mounted) {
                    await sp.setChatMathFont(font);
                  }
                },
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Code,
                label: l10n.displaySettingsPageUseLegacyInlineCodeStyleTitle,
                tip: l10n.displaySettingsPageUseLegacyInlineCodeStyleSubtitle,
                value: sp.useLegacyInlineCodeStyle,
                onChanged: (value) => context
                    .read<SettingsProvider>()
                    .setUseLegacyInlineCodeStyle(value),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Code,
                label: l10n.displaySettingsPageUseLegacyCodeBlockStyleTitle,
                tip: l10n.displaySettingsPageUseLegacyCodeBlockStyleSubtitle,
                value: sp.useLegacyCodeBlockStyle,
                onChanged: (value) => context
                    .read<SettingsProvider>()
                    .setUseLegacyCodeBlockStyle(value),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.FoldVertical,
                label: l10n.displaySettingsPageUseLegacyDetailsBlockStyleTitle,
                tip: l10n.displaySettingsPageUseLegacyDetailsBlockStyleSubtitle,
                value: sp.useLegacyDetailsBlockStyle,
                onChanged: (value) => context
                    .read<SettingsProvider>()
                    .setUseLegacyDetailsBlockStyle(value),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.TextSelect,
                label: l10n.displaySettingsPageEnableUserMarkdownTitle,
                value: sp.enableUserMarkdown,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setEnableUserMarkdown(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Brain,
                label: l10n.displaySettingsPageEnableReasoningMarkdownTitle,
                value: sp.enableReasoningMarkdown,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setEnableReasoningMarkdown(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.MessageSquare,
                label: l10n.displaySettingsPageEnableAssistantMarkdownTitle,
                value: sp.enableAssistantMarkdown,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setEnableAssistantMarkdown(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.AppWindow,
                label: l10n.displaySettingsShowGenUiHeader,
                tip: l10n.displaySettingsShowGenUiHeaderSubtitle,
                value: sp.showGenUiHeader,
                onChanged: (value) =>
                    context.read<SettingsProvider>().setShowGenUiHeader(value),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.FoldVertical,
                label: l10n.displaySettingsPageAutoCollapseCodeBlockTitle,
                value: sp.autoCollapseCodeBlock,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setAutoCollapseCodeBlock(v),
              ),
              if (sp.autoCollapseCodeBlock) ...[
                _iosDivider(context),
                _NumberFieldRow(
                  icon: Lucide.ListOrdered,
                  label:
                      l10n.displaySettingsPageAutoCollapseCodeBlockLinesTitle,
                  unit: l10n.displaySettingsPageAutoCollapseCodeBlockLinesUnit,
                  value: sp.autoCollapseCodeBlockLines,
                  min: 1,
                  max: 999,
                  onChanged: (v) => context
                      .read<SettingsProvider>()
                      .setAutoCollapseCodeBlockLines(v),
                ),
              ],
              if (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS) ...[
                _iosDivider(context),
                _iosSwitchRow(
                  context,
                  icon: Lucide.WrapText,
                  label: l10n.displaySettingsPageMobileCodeBlockWrapTitle,
                  value: sp.mobileCodeBlockWrap,
                  onChanged: (v) => context
                      .read<SettingsProvider>()
                      .setMobileCodeBlockWrap(v),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _NumberFieldRow extends StatefulWidget {
  const _NumberFieldRow({
    required this.icon,
    required this.label,
    required this.unit,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String unit;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  State<_NumberFieldRow> createState() => _NumberFieldRowState();
}

class _NumberFieldRowState extends State<_NumberFieldRow> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.value}');
    _focusNode = FocusNode()
      ..addListener(() {
        if (!_focusNode.hasFocus) _commit();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = int.tryParse(_controller.text.trim()) ?? widget.value;
    final next = parsed.clamp(widget.min, widget.max);
    widget.onChanged(next);
    final text = '$next';
    if (_controller.text != text) {
      _controller.value = _controller.value.copyWith(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    // Keep controller in sync when not editing
    if (!_focusNode.hasFocus) {
      final t = '${widget.value}';
      if (_controller.text != t) _controller.text = t;
    }

    final baseColor = cs.onSurface.withValues(alpha: 0.9);
    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: cs.outlineVariant.withValues(alpha: 0.28),
        width: 0.8,
      ),
    );
    final focusBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: cs.primary, width: 1.0),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Icon(widget.icon, size: 20, color: baseColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.label,
              style: TextStyle(fontSize: 15, color: baseColor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IntrinsicWidth(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, maxWidth: 80),
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: context.appColors.surfaceCard,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  border: baseBorder,
                  enabledBorder: baseBorder,
                  focusedBorder: focusBorder,
                ),
                onSubmitted: (_) => _commit(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            widget.unit,
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

class BehaviorStartupSettingsPage extends StatelessWidget {
  const BehaviorStartupSettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sp = context.watch<SettingsProvider>();
    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: _TactileIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.displaySettingsPageBehaviorStartupTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          SectionCard(
            children: [
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ...[
                _iosSwitchRow(
                  context,
                  icon: Lucide.TextSelect,
                  label: l10n.displaySettingsPageIosNativeSelectionMenuTitle,
                  subtitle:
                      l10n.displaySettingsPageIosNativeSelectionMenuSubtitle,
                  value: sp.iosNativeSelectionMenuEnabled,
                  onChanged: (v) => context
                      .read<SettingsProvider>()
                      .setIosNativeSelectionMenuEnabled(v),
                ),
                _iosDivider(context),
              ],
              _iosSwitchRow(
                context,
                icon: Lucide.Brain,
                label: l10n.displaySettingsPageAutoCollapseThinkingTitle,
                value: sp.autoCollapseThinking,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setAutoCollapseThinking(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.ListTree,
                label: l10n.displaySettingsPageCollapseThinkingStepsTitle,
                value: sp.collapseThinkingSteps,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setCollapseThinkingSteps(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.FileText,
                label: l10n.displaySettingsPageShowToolResultSummaryTitle,
                value: sp.showToolResultSummary,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setShowToolResultSummary(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.ImageOff,
                label: l10n.displaySettingsPageHideToolResultImagesTitle,
                value: sp.hideToolResultImages,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setHideToolResultImages(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.AppWindow,
                label: l10n.displaySettingsPageShowBrowserPageCardsTitle,
                value: sp.showBrowserPageCards,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowBrowserPageCards(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.TextSelect,
                label: l10n.displaySettingsPageInsertSuggestionOnlyTitle,
                value: sp.insertSuggestionOnTapOnly,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setInsertSuggestionOnTapOnly(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.FoldVertical,
                label: l10n.displaySettingsPageCollapseLongUserMessagesTitle,
                tip: l10n.displaySettingsPageCollapseLongUserMessagesSubtitle,
                value: sp.collapseLongUserMessages,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setCollapseLongUserMessages(v),
              ),
              if (sp.collapseLongUserMessages) ...[
                _iosDivider(context),
                _NumberFieldRow(
                  icon: Lucide.ListOrdered,
                  label: l10n
                      .displaySettingsPageCollapseLongUserMessagesCharsTitle,
                  unit:
                      l10n.displaySettingsPageCollapseLongUserMessagesCharsUnit,
                  value: sp.collapseLongUserMessageChars,
                  min: SettingsProvider.minCollapseLongUserMessageChars,
                  max: SettingsProvider.maxCollapseLongUserMessageChars,
                  onChanged: (v) => context
                      .read<SettingsProvider>()
                      .setCollapseLongUserMessageChars(v),
                ),
              ],
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.RefreshCw,
                label: l10n
                    .displaySettingsPageRegenerateDeleteTrailingMessagesTitle,
                value: sp.regenerateDeleteTrailingMessages,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setRegenerateDeleteTrailingMessages(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.MessageCircleWarning,
                label: l10n.displaySettingsPageShowRegenerateConfirmDialogTitle,
                value: sp.showRegenerateConfirmDialog,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setShowRegenerateConfirmDialog(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.GitFork,
                label: l10n.displaySettingsPageForkKeepMessageVersionsTitle,
                value: sp.forkKeepMessageVersions,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setForkKeepMessageVersions(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Pencil,
                label: l10n
                    .displaySettingsPageEditAssistantKeepThinkingToolCardsTitle,
                tip: l10n
                    .displaySettingsPageEditAssistantKeepThinkingToolCardsSubtitle,
                value: sp.keepThinkingAndToolCardsWhenEditingAssistant,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setKeepThinkingAndToolCardsWhenEditingAssistant(v),
              ),
              if (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS) ...[
                _iosDivider(context),
                _iosSwitchRow(
                  context,
                  icon: Lucide.Sun,
                  label:
                      l10n.displaySettingsPageKeepScreenOnDuringGenerationTitle,
                  tip: l10n
                      .displaySettingsPageKeepScreenOnDuringGenerationSubtitle,
                  value: sp.keepScreenOnDuringGeneration,
                  onChanged: (v) => context
                      .read<SettingsProvider>()
                      .setKeepScreenOnDuringGeneration(v),
                ),
              ],
              _iosDivider(context),
              _iosNavRow(
                context,
                icon: Lucide.ChevronRight,
                label: l10n.displaySettingsPageMessageNavButtonsTitle,
                detailBuilder: (_) =>
                    Text(switch (sp.mobileMessageNavButtonsMode) {
                      MobileMessageNavButtonsMode.always =>
                        l10n.displaySettingsPageMessageNavButtonsModeAlways,
                      MobileMessageNavButtonsMode.scroll =>
                        l10n.displaySettingsPageMessageNavButtonsModeScroll,
                      MobileMessageNavButtonsMode.never =>
                        l10n.displaySettingsPageMessageNavButtonsModeNever,
                    }),
                onTap: () => _showMobileMessageNavModeSheet(context),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Calendar,
                label: l10n.displaySettingsPageShowChatListDateTitle,
                value: sp.showChatListDate,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setShowChatListDate(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.panelLeft,
                label:
                    l10n.displaySettingsPageKeepSidebarOpenOnAssistantTapTitle,
                value: sp.keepSidebarOpenOnAssistantTap,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setKeepSidebarOpenOnAssistantTap(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.ListTree,
                label: l10n.displaySettingsPageKeepSidebarOpenOnTopicTapTitle,
                value: sp.keepSidebarOpenOnTopicTap,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setKeepSidebarOpenOnTopicTap(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Eye,
                label: l10n.displaySettingsPagePreviewTopicOnLongPressTitle,
                value: sp.previewTopicOnLongPress,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setPreviewTopicOnLongPress(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.UnfoldVertical,
                label: l10n
                    .displaySettingsPageKeepAssistantListExpandedOnSidebarCloseTitle,
                value: sp.keepAssistantListExpandedOnSidebarClose,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setKeepAssistantListExpandedOnSidebarClose(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Shuffle,
                label: l10n.displaySettingsPageNewChatOnAssistantSwitchTitle,
                value: sp.newChatOnAssistantSwitch,
                onChanged: (v) => context
                    .read<SettingsProvider>()
                    .setNewChatOnAssistantSwitch(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Trash2,
                label: l10n.displaySettingsPageNewChatAfterDeleteTitle,
                value: sp.newChatAfterDelete,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setNewChatAfterDelete(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.MessageCirclePlus,
                label: l10n.displaySettingsPageNewChatOnLaunchTitle,
                value: sp.newChatOnLaunch,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setNewChatOnLaunch(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.CornerDownLeft,
                label: l10n.displaySettingsPageEnterToSendTitle,
                value: sp.enterToSendOnMobile,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setEnterToSendOnMobile(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Clipboard,
                label: l10n.displaySettingsPageLongPasteAsFileTitle,
                value: sp.longPasteAsFile,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setLongPasteAsFile(v),
              ),
              if (sp.longPasteAsFile) ...[
                _iosDivider(context),
                const _LongPasteAsFileThresholdRow(),
              ],
              _iosDivider(context),
              const TextAttachmentLimitRow(),
            ],
          ),
        ],
      ),
    );
  }
}

class _LongPasteAsFileThresholdRow extends StatefulWidget {
  const _LongPasteAsFileThresholdRow();

  @override
  State<_LongPasteAsFileThresholdRow> createState() =>
      _LongPasteAsFileThresholdRowState();
}

class _LongPasteAsFileThresholdRowState
    extends State<_LongPasteAsFileThresholdRow> {
  late final SettingsProvider _settings;
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _settings = context.read<SettingsProvider>();
    _controller = TextEditingController(
      text: '${_settings.longPasteAsFileThreshold}',
    );
    _focusNode = FocusNode()
      ..addListener(() {
        if (!_focusNode.hasFocus) _commit();
      });
  }

  @override
  void dispose() {
    // Back / toggling the switch often skips unfocus on mobile.
    _commit(syncField: false);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _commit({bool syncField = true}) {
    final next = SettingsProvider.resolveLongPasteAsFileThreshold(
      _controller.text,
      fallback: _settings.longPasteAsFileThreshold,
    );
    _settings.setLongPasteAsFileThreshold(next);
    if (!syncField) return;
    final text = '$next';
    if (_controller.text != text) {
      _controller.value = _controller.value.copyWith(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final sp = context.watch<SettingsProvider>();

    if (!_focusNode.hasFocus) {
      final t = '${sp.longPasteAsFileThreshold}';
      if (_controller.text != t) _controller.text = t;
    }

    final baseColor = cs.onSurface.withValues(alpha: 0.9);
    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: cs.outlineVariant.withValues(alpha: 0.28),
        width: 0.8,
      ),
    );
    final focusBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: cs.primary, width: 1.0),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Icon(Lucide.ListOrdered, size: 20, color: baseColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.displaySettingsPageLongPasteAsFileThresholdTitle,
              style: TextStyle(fontSize: 15, color: baseColor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IntrinsicWidth(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 56, maxWidth: 96),
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: context.appColors.surfaceCard,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  border: baseBorder,
                  enabledBorder: baseBorder,
                  focusedBorder: focusBorder,
                ),
                onChanged: (_) => _commit(syncField: false),
                onSubmitted: (_) => _commit(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            l10n.displaySettingsPageLongPasteAsFileThresholdUnit,
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

class HapticsSettingsPage extends StatelessWidget {
  const HapticsSettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sp = context.watch<SettingsProvider>();
    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: _TactileIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.displaySettingsPageHapticsSettingsTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          SectionCard(
            children: [
              _iosSwitchRow(
                context,
                icon: Lucide.Vibrate,
                label: l10n.displaySettingsPageHapticsGlobalTitle,
                value: sp.hapticsGlobalEnabled,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setHapticsGlobalEnabled(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.toggleRight,
                label: l10n.displaySettingsPageHapticsIosSwitchTitle,
                value: sp.hapticsIosSwitch,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setHapticsIosSwitch(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.panelRight,
                label: l10n.displaySettingsPageHapticsOnSidebarTitle,
                value: sp.hapticsOnDrawer,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setHapticsOnDrawer(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.ListOrdered,
                label: l10n.displaySettingsPageHapticsOnListItemTapTitle,
                value: sp.hapticsOnListItemTap,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setHapticsOnListItemTap(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Square,
                label: l10n.displaySettingsPageHapticsOnCardTapTitle,
                value: sp.hapticsOnCardTap,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setHapticsOnCardTap(v),
              ),
              _iosDivider(context),
              _iosSwitchRow(
                context,
                icon: Lucide.Vibrate,
                label: l10n.displaySettingsPageHapticsOnGenerateTitle,
                value: sp.hapticsOnGenerate,
                onChanged: (v) =>
                    context.read<SettingsProvider>().setHapticsOnGenerate(v),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
