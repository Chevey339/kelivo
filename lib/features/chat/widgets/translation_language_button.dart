import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/translation_language.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../desktop/desktop_context_menu.dart';
import '../../../shared/widgets/option_sheet.dart';
import '../../settings/widgets/language_select_sheet.dart';
import '../../../shared/widgets/ios_tactile.dart';
import 'quote_chip.dart' show selectionUsesDesktop;

LanguageOption initialTranslationLanguage(BuildContext context) {
  final settings = context.read<SettingsProvider>();
  final locale = Localizations.localeOf(context);
  final preferred =
      settings.translateTargetLang ??
      (locale.languageCode == 'zh'
          ? (locale.scriptCode == 'Hant' ? 'zh-TW' : 'zh-CN')
          : locale.languageCode);
  return selectionTranslationLanguage(
    settings.visibleTranslationLanguages,
    preferred,
  );
}

class TranslationLanguageButton extends StatefulWidget {
  const TranslationLanguageButton({
    super.key,
    required this.language,
    required this.onChanged,
    this.color,
  });

  final LanguageOption language;
  final ValueChanged<LanguageOption> onChanged;
  final Color? color;

  @override
  State<TranslationLanguageButton> createState() =>
      _TranslationLanguageButtonState();
}

class _TranslationLanguageButtonState extends State<TranslationLanguageButton> {
  final _languageAnchor = GlobalKey();

  Future<void> _selectLanguage() async {
    final l10n = AppLocalizations.of(context)!;
    final languages = context
        .read<SettingsProvider>()
        .visibleTranslationLanguages;
    // A custom language keeps its code on rename, but changes the prompt.
    final current = languages
        .where(
          (language) =>
              language.code == widget.language.code &&
              language.displayName == widget.language.displayName,
        )
        .firstOrNull;
    LanguageOption? selected;
    if (selectionUsesDesktop) {
      await showDesktopAnchoredMenu(
        context,
        anchorKey: _languageAnchor,
        items: [
          for (final language in languages)
            DesktopContextMenuItem(
              label: languageDisplayName(l10n, language),
              checked: language == current,
              onTap: () => selected = language,
            ),
        ],
      );
    } else {
      selected = await showOptionSheet<LanguageOption>(
        context,
        title: l10n.languageSelectSheetTitle,
        selected: current,
        items: [
          for (final language in languages)
            OptionSheetItem(
              value: language,
              label: languageDisplayName(l10n, language),
            ),
        ],
      );
    }
    final language = selected;
    if (!mounted || language == null || language == current) {
      return;
    }
    widget.onChanged(language);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final color =
        widget.color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: l10n.languageSelectSheetTitle,
      child: IosCardPress(
        key: _languageAnchor,
        focusable: true,
        baseColor: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        padding: EdgeInsets.symmetric(
          horizontal: 6,
          vertical: selectionUsesDesktop ? 4 : 6,
        ),
        onTap: _selectLanguage,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                languageDisplayName(l10n, widget.language),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: selectionUsesDesktop ? 11 : 13,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronDown, size: 12, color: color),
          ],
        ),
      ),
    );
  }
}
