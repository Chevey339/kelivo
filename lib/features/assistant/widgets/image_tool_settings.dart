import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/media/chat_image_options.dart';
import '../../../core/services/media/media_models.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../utils/platform_utils.dart';
import '../../home/services/local_tool_toggle.dart';
import '../../media/widgets/creation_advanced_options.dart';
import '../../media/widgets/creation_controls.dart';
import '../../media/widgets/creation_picker.dart';
import '../../media/widgets/creation_ratio_grid.dart';

Future<void> showImageToolSettings(
  BuildContext context,
  String assistantId,
) async {
  final assistants = context.read<AssistantProvider>();
  final settings = context.read<SettingsProvider>();
  if (resolveDefaultImageModel(settings) == null) {
    if (!await configureChatImageModel(context) || !context.mounted) return;
  }
  final assistant = assistants.getById(assistantId);
  if (assistant == null) return;
  final l10n = AppLocalizations.of(context)!;
  final desktop = PlatformUtils.isDesktopTarget;
  final changes = <String, Map<String, String>>{};

  Widget editor(BuildContext dialog) => StatefulBuilder(
    builder: (context, setState) {
      final model = resolveDefaultImageModel(context.watch<SettingsProvider>());
      final key = model?.key;
      final caps = model?.capabilities;
      final configurable = caps != null && imageToolChoices(caps).isNotEmpty;
      final draft =
          changes[key] ??
          assistant.imageToolDefaults[key] ??
          const <String, String>{};
      final resolved = model == null
          ? null
          : resolveImageToolOptions(model, draft, const {}, references: 0);
      final ratio = resolved?.aspectRatio ?? 'auto';
      final options = resolved?.parameters ?? const <String, String>{};
      void change(String field, String? value) {
        if (model == null) return;
        final next = {...draft};
        if (value == null || value == 'auto') {
          next.remove(field);
        } else {
          next[field] = value;
        }
        // Store the same choices the user sees after changing ratio/background.
        final valid = resolveImageToolOptions(
          model,
          next,
          const {},
          references: 0,
        );
        setState(() {
          changes[model.key] = {
            if (valid.aspectRatio != 'auto') 'aspect_ratio': valid.aspectRatio,
            ...valid.parameters,
          };
        });
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (desktop)
            Text(
              l10n.creationLocalToolTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          IosNavRow(
            label: l10n.creationSelectDefaultImage,
            subtitle: model == null
                ? l10n.creationLocalToolNeedsModel
                : '${model.spec.displayName} · ${model.provider.name}',
            padding: const EdgeInsets.symmetric(vertical: 12),
            onTap: () => configureChatImageModel(context),
          ),
          if (!configurable && model != null)
            Text(
              l10n.creationNoCommonOptions,
              style: Theme.of(context).textTheme.bodySmall,
            )
          else if (model != null && configurable) ...[
            Text(
              l10n.creationToolDefaultsHelp,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            if (caps.aspectRatios.length > 1) ...[
              Text(l10n.creationAspectRatio),
              const SizedBox(height: 6),
              CreationRatioGrid(
                values: caps.aspectRatios,
                selected: ratio,
                onChanged: (value) => change('aspect_ratio', value),
              ),
              const SizedBox(height: 12),
            ],
            CreationImageOptions(
              caps: caps,
              ratio: ratio,
              options: options,
              sizes: caps
                  .sizesForRatio(ratio)
                  .where((s) => s != 'custom')
                  .toList(),
              includeAutoSize: true,
              formats: resolveImageFormats(
                model,
                options,
                hasReferences: false,
              ).choices,
              onChanged: change,
            ),
          ],
          if (configurable || changes.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                if (key != null && configurable)
                  CreationAction(
                    onPressed: () => setState(() => changes[key] = {}),
                    child: Text(l10n.defaultModelPageResetDefault),
                  ),
                CreationAction(
                  tone: CreationActionTone.primary,
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: Text(l10n.defaultModelPageSave),
                ),
              ],
            ),
        ],
      );
    },
  );

  final save = desktop
      ? await showCreationDialog<bool>(
          context,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Builder(builder: editor),
          ),
        )
      : await showCreationPicker<bool>(
          context,
          desktop: false,
          title: l10n.creationLocalToolTitle,
          builder: editor,
        );
  if (save != true || changes.isEmpty || !context.mounted) return;
  final latest = assistants.getById(assistantId);
  if (latest == null) return;
  final defaults = {...latest.imageToolDefaults, ...changes}
    ..removeWhere((_, v) => v.isEmpty);
  await assistants.updateAssistant(
    latest.copyWith(imageToolDefaults: defaults),
  );
}
