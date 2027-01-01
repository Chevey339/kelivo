import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:Kelivo/theme/app_font_weights.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/tts_provider.dart';
import '../../../core/services/tts/tts_text_selection.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';

class TtsSettingsPage extends StatelessWidget {
  const TtsSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.ttsServicesPageBackButton,
          child: IosIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            minSize: 44,
            semanticLabel: l10n.ttsServicesPageBackButton,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.ttsSettingsPageTitle),
      ),
      body: const TtsSettingsContent(),
    );
  }
}

class TtsSettingsContent extends StatelessWidget {
  const TtsSettingsContent({super.key, this.padding});

  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();
    final tts = context.watch<TtsProvider>();

    return ListView(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _SettingsSection(
          title: l10n.ttsSettingsPlaybackSection,
          children: [
            _SettingsRow(
              title: l10n.ttsSettingsAutoPlayTitle,
              subtitle: l10n.ttsSettingsAutoPlayDescription,
              trailing: IosSwitch(
                value: settings.ttsAutoPlayAssistantReplies,
                semanticLabel: l10n.ttsSettingsAutoPlayTitle,
                onChanged: (value) => context
                    .read<SettingsProvider>()
                    .setTtsAutoPlayAssistantReplies(value),
              ),
            ),
            _SettingsRow(
              title: l10n.ttsSettingsCacheReplayTitle,
              subtitle: l10n.ttsSettingsCacheReplayDescription,
              trailing: IosSwitch(
                value: tts.cacheNetworkAudioForReplay,
                semanticLabel: l10n.ttsSettingsCacheReplayTitle,
                onChanged: (value) => context
                    .read<TtsProvider>()
                    .setCacheNetworkAudioForReplay(value),
              ),
            ),
            if (tts.cacheNetworkAudioForReplay)
              _SettingsRow(
                title: l10n.ttsSettingsRegenerateSpeechTitle,
                subtitle: l10n.ttsSettingsRegenerateSpeechDescription,
                trailing: IosSwitch(
                  value: tts.showRegenerateSpeech,
                  semanticLabel: l10n.ttsSettingsRegenerateSpeechTitle,
                  onChanged: tts.setShowRegenerateSpeech,
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        _SettingsSection(
          title: l10n.ttsSettingsTextSelectionSection,
          footer: l10n.ttsSettingsTextSelectionFallbackDescription,
          children: [
            for (final mode in TtsTextSelectionMode.values)
              _TextSelectionRow(
                mode: mode,
                selected: settings.ttsTextSelectionMode == mode,
                onTap: () => context
                    .read<SettingsProvider>()
                    .setTtsTextSelectionMode(mode),
              ),
          ],
        ),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.children,
    this.footer,
  });

  final String title;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: AppFontWeights.semibold,
              color: cs.onSurface.withValues(alpha: 0.8),
            ),
          ),
        ),
        SectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i != children.length - 1) _SettingsDivider(),
              ],
            ],
          ),
        ),
        if (footer != null) ...[
          const SizedBox(height: 7),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              footer!,
              style: TextStyle(
                fontSize: 12,
                height: 1.25,
                color: cs.onSurface.withValues(alpha: 0.58),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: _RowText(title: title, subtitle: subtitle),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
  }
}

class _TextSelectionRow extends StatelessWidget {
  const _TextSelectionRow({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final TtsTextSelectionMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return IosCardPress(
      onTap: onTap,
      borderRadius: BorderRadius.zero,
      padding: EdgeInsets.zero,
      baseColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
        child: Row(
          children: [
            Expanded(
              child: _RowText(
                title: _modeTitle(mode, l10n),
                subtitle: _modeDescription(mode, l10n),
              ),
            ),
            const SizedBox(width: 12),
            AnimatedOpacity(
              opacity: selected ? 1 : 0,
              duration: const Duration(milliseconds: 160),
              child: Icon(Lucide.Check, size: 18, color: cs.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _RowText extends StatelessWidget {
  const _RowText({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: AppFontWeights.semibold,
            color: cs.onSurface.withValues(alpha: 0.9),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            height: 1.25,
            color: cs.onSurface.withValues(alpha: 0.62),
          ),
        ),
      ],
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Divider(
      height: 1,
      thickness: 0.6,
      indent: 14,
      endIndent: 12,
      color: cs.outlineVariant.withValues(alpha: 0.18),
    );
  }
}

String _modeTitle(TtsTextSelectionMode mode, AppLocalizations l10n) {
  return switch (mode) {
    TtsTextSelectionMode.fullText => l10n.ttsSettingsTextSelectionFullTextTitle,
    TtsTextSelectionMode.quotedOnly =>
      l10n.ttsSettingsTextSelectionQuotedOnlyTitle,
    TtsTextSelectionMode.outsideParentheses =>
      l10n.ttsSettingsTextSelectionOutsideParenthesesTitle,
    TtsTextSelectionMode.italicOnly =>
      l10n.ttsSettingsTextSelectionItalicOnlyTitle,
    TtsTextSelectionMode.nonItalic =>
      l10n.ttsSettingsTextSelectionNonItalicTitle,
  };
}

String _modeDescription(TtsTextSelectionMode mode, AppLocalizations l10n) {
  return switch (mode) {
    TtsTextSelectionMode.fullText =>
      l10n.ttsSettingsTextSelectionFullTextDescription,
    TtsTextSelectionMode.quotedOnly =>
      l10n.ttsSettingsTextSelectionQuotedOnlyDescription,
    TtsTextSelectionMode.outsideParentheses =>
      l10n.ttsSettingsTextSelectionOutsideParenthesesDescription,
    TtsTextSelectionMode.italicOnly =>
      l10n.ttsSettingsTextSelectionItalicOnlyDescription,
    TtsTextSelectionMode.nonItalic =>
      l10n.ttsSettingsTextSelectionNonItalicDescription,
  };
}
