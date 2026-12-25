import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/translation_language.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/haptics.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_selection_area.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/snackbar.dart';
import '../controllers/selection_translation_controller.dart';
import 'chat_surface.dart';
import 'plain_message_text.dart';
import 'quote_chip.dart' show selectionUsesDesktop;
import 'translation_language_button.dart';

typedef _SavedTranslation = ({
  String source,
  LanguageOption language,
  String text,
  bool expanded,
});

/// Lives only on completed, translatable steps. The surrounding timeline owns
/// the original's visibility and the per-message page storage bucket.
class ReasoningTranslation extends StatefulWidget {
  ReasoningTranslation({
    required this.stepId,
    required this.source,
    required this.createController,
    required this.builder,
  }) : super(key: ValueKey((stepId, source)));

  final (String, int) stepId;
  final String source;
  final SelectionTranslationController Function() createController;
  final Widget Function(Widget action, Widget? translation) builder;

  @override
  State<ReasoningTranslation> createState() => _ReasoningTranslationState();
}

class _ReasoningTranslationState extends State<ReasoningTranslation> {
  SelectionTranslationController? _active;
  LanguageOption? _language;
  String? _text;
  String? _error;
  bool _expanded = false;

  Object get _storageId => ('thinking-translation', widget.stepId);

  @override
  void initState() {
    super.initState();
    final saved = PageStorage.maybeOf(
      context,
    )?.readState(context, identifier: _storageId);
    if (saved is _SavedTranslation && saved.source == widget.source) {
      _language = saved.language;
      _text = saved.text;
      _expanded = saved.expanded;
    }
  }

  void _store() {
    // Keep completed text across viewport recycling, never a live request,
    // widget or provider. A retry replaces the same step's entry.
    final text = _text;
    PageStorage.maybeOf(context)?.writeState(
      context,
      text == null
          ? null
          : (
              source: widget.source,
              language: _language!,
              text: text,
              expanded: _expanded,
            ),
      identifier: _storageId,
    );
  }

  @override
  void dispose() {
    _active?.dispose();
    super.dispose();
  }

  Future<void> _translate(LanguageOption language) async {
    _active?.dispose();
    final run = widget.createController();
    setState(() {
      _active = run;
      _language = language;
      _text = _error = null;
      _expanded = true;
    });
    _store();
    await run.translate(language.displayName);
    if (!mounted || _active != run) return;
    setState(() {
      _active = null;
      _error = run.error;
      if (run.status == SelectionTranslationStatus.complete) _text = run.result;
    });
    run.dispose();
    _store();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (_text != null) _store();
  }

  void _retry(LanguageOption language) {
    final current = context
        .read<SettingsProvider>()
        .visibleTranslationLanguages
        .where((item) => item.code == language.code)
        .firstOrNull;
    _translate(current ?? language);
  }

  void _stop() {
    _active?.dispose();
    setState(() {
      _active = null;
      _language = null;
      _expanded = false;
    });
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _text!));
      Haptics.light();
    } on PlatformException {
      if (mounted) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(context)!.markdownCopySelectionFailed,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    final language = _language;
    final active = _active;
    final double hit = selectionUsesDesktop ? 34 : 40;
    Widget iconButton(IconData icon, String label, VoidCallback onTap) =>
        IosIconButton(
          icon: icon,
          size: 15,
          minSize: hit,
          visualSize: 26,
          padding: EdgeInsets.zero,
          color: fg.body,
          tooltip: label,
          onTap: onTap,
        );
    final folded = language != null && !_expanded;
    final action = folded
        ? _textAction(
            l.reasoningTranslationExpand,
            LucideIcons.languages,
            fg.accent,
            _toggle,
            leading: true,
          )
        : IosIconButton(
            icon: active != null
                ? LucideIcons.circleStop
                : LucideIcons.languages,
            tooltip: active != null
                ? l.chatMessageWidgetStopTooltip
                : _expanded
                ? l.reasoningTranslationCollapse
                : l.reasoningTranslationStart,
            size: 17,
            minSize: hit,
            visualSize: 28,
            padding: EdgeInsets.zero,
            color: _expanded ? fg.accent : fg.medium,
            onTap: active != null
                ? _stop
                : _expanded
                ? _toggle
                : () => _translate(initialTranslationLanguage(context)),
          );
    if (!_expanded || language == null) return widget.builder(action, null);

    const style = TextStyle(fontSize: 13, height: 1.48);
    return widget.builder(
      action,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (active != null)
            ListenableBuilder(
              listenable: active,
              builder: (context, _) =>
                  plainMessageText(text: active.result, style: style),
            )
          else if (_error case final error?)
            Text(
              l.homePageTranslateFailed(error),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(color: Theme.of(context).colorScheme.error),
            )
          else
            AppSelectionArea(
              child: plainMessageText(text: _text!, style: style),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                flex: 3,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: TranslationLanguageButton(
                        language: language,
                        color: fg.body,
                        onChanged: (target) {
                          unawaited(
                            context
                                .read<SettingsProvider>()
                                .setTranslateTargetLang(target.code),
                          );
                          _translate(target);
                        },
                      ),
                    ),
                    if (active != null)
                      Flexible(
                        child: Text(
                          l.translating,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style.copyWith(color: fg.body),
                        ),
                      )
                    else ...[
                      if (_text != null)
                        iconButton(
                          LucideIcons.copy,
                          l.translatePageCopyResult,
                          _copy,
                        ),
                      iconButton(
                        LucideIcons.refreshCw,
                        _error == null ? l.reasoningTranslationRetry : l.retry,
                        () => _retry(language),
                      ),
                    ],
                  ],
                ),
              ),
              Flexible(
                flex: 2,
                child: _textAction(
                  l.reasoningTranslationCollapse,
                  LucideIcons.chevronUp,
                  fg.body,
                  _toggle,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _textAction(
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap, {
    bool leading = false,
  }) {
    final glyph = Icon(icon, size: 15, color: color);
    return IosCardPress(
      onTap: onTap,
      focusable: true,
      baseColor: Colors.transparent,
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: selectionUsesDesktop ? 34 : 40,
          maxWidth: leading ? 132 : double.infinity,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading) ...[glyph, const SizedBox(width: 4)],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ),
            if (!leading) ...[const SizedBox(width: 4), glyph],
          ],
        ),
      ),
    );
  }
}
