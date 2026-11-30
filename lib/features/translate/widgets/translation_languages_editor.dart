import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/translation_language.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../settings/widgets/custom_theme_widgets.dart';
import '../../settings/widgets/language_select_sheet.dart';

// A null route result cancels. A result with no language deletes the draft row.
typedef _LanguageFormResult = ({LanguageOption? language});

class TranslationLanguagesEditor extends StatefulWidget {
  const TranslationLanguagesEditor({
    super.key,
    required this.onSaved,
    required this.builder,
    this.compact = false,
  });

  final VoidCallback onSaved;
  final bool compact;
  final Widget Function(BuildContext context, Widget body, VoidCallback? onSave)
  builder;

  @override
  State<TranslationLanguagesEditor> createState() =>
      _TranslationLanguagesEditorState();
}

class _TranslationLanguagesEditorState extends State<TranslationLanguagesEditor>
    implements PopEntry<Object?> {
  late final _settings = context.read<SettingsProvider>();
  late final _selected = _settings.visibleTranslationLanguages.toList();
  late final _custom = _settings.customTranslationLanguages.toList();
  ModalRoute<dynamic>? _route;
  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier(true);
  bool _saveFailed = false;

  bool get _saving => !canPopNotifier.value;
  bool get _canSave => !_saving && _selected.isNotEmpty;
  Iterable<LanguageOption> get _languages =>
      supportedLanguages.followedBy(_custom);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    _route?.unregisterPopEntry(this);
    _route = route;
    route?.registerPopEntry(this);
  }

  @override
  void onPopInvoked(bool didPop) {}

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {}

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    canPopNotifier.dispose();
    super.dispose();
  }

  Future<void> _editLanguage([LanguageOption? existing]) async {
    if (_saving || _route?.isCurrent != true) return;
    final l10n = AppLocalizations.of(context)!;
    final form = _TranslationLanguageForm(
      compact: widget.compact,
      existing: existing,
      usedNames: {
        for (final language in _languages)
          if (language.code != existing?.code) ...[
            language.displayName.toLowerCase(),
            language.nativeName.toLowerCase(),
            languageDisplayName(l10n, language).toLowerCase(),
          ],
      },
    );
    final result = widget.compact
        ? await showAppDialog<_LanguageFormResult>(
            context,
            maxWidth: 360,
            child: form,
          )
        : await showFormSheet<_LanguageFormResult>(
            context,
            builder: (_) => form,
          );
    if (!mounted || result == null) return;
    final language = result.language;
    setState(() {
      if (existing == null) {
        _custom.add(language!);
        _selected.add(language);
      } else if (language == null) {
        _custom.remove(existing);
        _selected.remove(existing);
      } else {
        _custom[_custom.indexOf(existing)] = language;
        final index = _selected.indexOf(existing);
        if (index != -1) _selected[index] = language;
      }
    });
  }

  Future<void> _save() async {
    if (!_canSave || _route?.isCurrent != true) return;
    setState(() {
      // A close event can arrive before the next frame rebuilds the editor.
      canPopNotifier.value = false;
      _saveFailed = false;
    });
    try {
      await _settings.setTranslationLanguages(
        visibleCodes: _selected.map((language) => language.code),
        customLanguages: _custom,
      );
      if (!mounted) return;
      setState(() => canPopNotifier.value = true);
      widget.onSaved();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        canPopNotifier.value = true;
        _saveFailed = true;
      });
    }
  }

  void _reorder(int oldIndex, int newIndex) {
    if (_saving) return;
    setState(() => _selected.insert(newIndex, _selected.removeAt(oldIndex)));
  }

  Widget _row(LanguageOption language, {int? index, required bool last}) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final visible = index != null;
    final label = languageDisplayName(l10n, language);
    final compact = widget.compact;

    void toggle(bool enabled) {
      if (_saving || enabled == _selected.contains(language)) return;
      setState(() {
        if (enabled) {
          _selected.add(language);
        } else {
          _selected.remove(language);
        }
      });
    }

    return Column(
      key: ValueKey(language.code),
      children: [
        Row(
          children: [
            Expanded(
              child: IosNavRow(
                leading: ExcludeSemantics(
                  child: Text(
                    language.flag,
                    style: TextStyle(fontSize: compact ? 16 : 18),
                  ),
                ),
                label: label,
                labelMaxLines: 2,
                padding: EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: compact ? 8 : 12,
                ),
                focusable: true,
                onTap: _saving ? null : () => toggle(!visible),
                trailing: const SizedBox.shrink(),
              ),
            ),
            if (language.isCustom)
              IosIconButton(
                icon: Lucide.Pencil,
                tooltip: l10n.translationLanguageManagerEdit,
                size: 16,
                minSize: compact ? 32 : 44,
                enabled: !_saving,
                onTap: () => _editLanguage(language),
              ),
            if (index != null)
              ReorderableDragStartListener(
                index: index,
                enabled: !_saving,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: SizedBox(
                    width: 32,
                    height: compact ? 36 : 44,
                    child: Icon(
                      Lucide.GripVertical,
                      size: 16,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                  ),
                ),
              ),
            IosSwitch(
              value: visible,
              onChanged: _saving ? null : toggle,
              semanticLabel: label,
              width: compact ? 34 : 38,
              height: compact ? 20 : 22,
              hitTestSize: compact ? 36 : 44,
            ),
            const SizedBox(width: 4),
          ],
        ),
        if (!last) const IosRowDivider(indent: 52),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final hidden = _languages
        .where((language) => !_selected.contains(language))
        .toList();
    final status = _selected.isEmpty
        ? l10n.translationLanguageManagerKeepOne
        : _saveFailed
        ? l10n.translationLanguageManagerSaveFailed
        : null;

    return widget.builder(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: IosSectionFooter(
                text: l10n.translationLanguageManagerHint,
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
              child: Text(
                status,
                style: TextStyle(fontSize: 13, color: cs.error),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: IosTextButton(
                icon: Lucide.Plus,
                label: l10n.translationLanguageManagerAdd,
                onPressed: _saving ? null : _editLanguage,
              ),
            ),
          ),
          Flexible(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              primary: false,
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              proxyDecorator: (child, _, _) => ColoredBox(
                color: context.appColors.surfaceCard,
                child: child,
              ),
              header: _selected.isEmpty
                  ? null
                  : IosSectionHeader(
                      text: l10n.translationLanguageManagerShown,
                      first: true,
                    ),
              itemCount: _selected.length,
              itemBuilder: (context, index) => _row(
                _selected[index],
                index: index,
                last: index == _selected.length - 1,
              ),
              onReorderItem: _reorder,
              footer: hidden.isEmpty
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        IosSectionHeader(
                          text: l10n.translationLanguageManagerHidden,
                        ),
                        for (var index = 0; index < hidden.length; index++)
                          _row(hidden[index], last: index == hidden.length - 1),
                      ],
                    ),
            ),
          ),
        ],
      ),
      _canSave ? _save : null,
    );
  }
}

class _TranslationLanguageForm extends StatefulWidget {
  const _TranslationLanguageForm({
    required this.compact,
    required this.existing,
    required this.usedNames,
  });

  final bool compact;
  final LanguageOption? existing;
  final Set<String> usedNames;

  @override
  State<_TranslationLanguageForm> createState() =>
      _TranslationLanguageFormState();
}

class _TranslationLanguageFormState extends State<_TranslationLanguageForm> {
  late final _nameController = TextEditingController(
    text: widget.existing?.displayName,
  );
  late final _flagController = TextEditingController(
    text: switch (widget.existing?.flag) {
      final String flag when LanguageOption.isValidCustomFlag(flag) => flag,
      _ => '',
    },
  );

  String get _name => _nameController.text.trim();
  bool get _duplicate {
    final name = _name.toLowerCase();
    return name != widget.existing?.displayName.toLowerCase() &&
        widget.usedNames.contains(name);
  }

  bool get _invalidFlag =>
      !LanguageOption.isValidCustomFlag(_flagController.text);
  bool get _canSubmit => _name.isNotEmpty && !_duplicate && !_invalidFlag;

  @override
  void dispose() {
    _nameController.dispose();
    _flagController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_canSubmit && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop<_LanguageFormResult>((
        language: LanguageOption.custom(
          _name,
          flag: _flagController.text,
          code: widget.existing?.code,
        ),
      ));
    }
  }

  void _delete() {
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop<_LanguageFormResult>((language: null));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final editing = widget.existing != null;
    final title = editing
        ? l10n.translationLanguageManagerEdit
        : l10n.translationLanguageManagerAdd;
    final action = editing
        ? MaterialLocalizations.of(context).saveButtonLabel
        : l10n.translationLanguageManagerAddAction;
    final onSubmit = _canSubmit ? _submit : null;
    final error = _duplicate
        ? l10n.translationLanguageManagerDuplicate
        : _invalidFlag
        ? l10n.translationLanguageManagerInvalidFlag
        : null;
    final fields = SectionCard(
      children: [
        IosFormTextField(
          label: l10n.translationLanguageManagerName,
          controller: _nameController,
          inlineLabel: false,
          autofocus: true,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        IosFormTextField(
          label: l10n.translationLanguageManagerFlag,
          controller: _flagController,
          hintText: '🇺🇸',
          inlineLabel: false,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
    final content = [
      fields,
      if (editing)
        IosNavRow(
          icon: Lucide.Trash2,
          label: l10n.translationLanguageManagerDelete,
          destructive: true,
          focusable: true,
          trailing: const SizedBox.shrink(),
          onTap: _delete,
        ),
    ];
    if (widget.compact) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDialogHeader(
            title: title,
            actions: [IosTextButton(label: action, onPressed: onSubmit)],
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(children: content),
            ),
          ),
        ],
      );
    }
    return FormSheet(
      title: title,
      actions: FormSheetActions(
        cancelLabel: MaterialLocalizations.of(context).cancelButtonLabel,
        confirmLabel: action,
        onCancel: () => Navigator.of(context).maybePop(),
        onConfirm: onSubmit,
      ),
      children: content,
    );
  }
}
