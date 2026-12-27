import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/memory/memory_prompts.dart';
import '../../../core/services/todo/todo_prompts.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/platform_utils.dart';
import '../../media/widgets/creation_picker.dart';

/// 任务清单提示词设置：点开任务清单行的设置图标后弹出，编辑自定义提示词
/// （纯文本或 Markdown；留空使用默认提示词）。
///
/// 弹窗默认填入当前生效的提示词（未自定义时即内置默认提示词），方便直接修改；
/// 保存时若与默认提示词一致则存空串，跟随界面语言切换。
Future<void> showTodoToolSettings(
  BuildContext context,
  String assistantId,
) async {
  final assistants = context.read<AssistantProvider>();
  final assistant = assistants.getById(assistantId);
  if (assistant == null) return;
  final l10n = AppLocalizations.of(context)!;
  final desktop = PlatformUtils.isDesktopTarget;
  final settings = context.read<SettingsProvider>();
  final zh = settings.resolvedMemoryPromptLang == MemoryPromptLang.zh;
  final defaultPrompt = TodoPrompts.defaultPrompt(zh: zh);
  final custom = assistant.todoPrompt.trim();
  final initialText = custom.isNotEmpty ? assistant.todoPrompt : defaultPrompt;

  final editor = (BuildContext dialogContext) => _TodoPromptEditor(
    initialText: initialText,
    defaultText: defaultPrompt,
    desktop: desktop,
  );

  final text = desktop
      ? await showCreationDialog<String>(
          context,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Builder(builder: editor),
          ),
        )
      : await showCreationPicker<String>(
          context,
          desktop: false,
          title: l10n.todoPromptDialogTitle,
          builder: editor,
        );
  if (text == null || !context.mounted) return;
  final latest = assistants.getById(assistantId);
  if (latest == null) return;
  final trimmed = text.trim();
  final stored = trimmed == defaultPrompt.trim() ? '' : trimmed;
  await assistants.updateAssistant(latest.copyWith(todoPrompt: stored));
}

class _TodoPromptEditor extends StatefulWidget {
  const _TodoPromptEditor({
    required this.initialText,
    required this.defaultText,
    required this.desktop,
  });

  final String initialText;
  final String defaultText;
  final bool desktop;

  @override
  State<_TodoPromptEditor> createState() => _TodoPromptEditorState();
}

class _TodoPromptEditorState extends State<_TodoPromptEditor> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.desktop)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              l10n.todoPromptDialogTitle,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
          ),
        Text(
          l10n.todoPromptDialogHint,
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _controller,
          minLines: 6,
          maxLines: 12,
          style: const TextStyle(fontSize: 13.5, height: 1.4),
          decoration: InputDecoration(
            hintText: l10n.todoPromptDialogPlaceholder,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            TextButton(
              onPressed: () =>
                  setState(() => _controller.text = widget.defaultText),
              child: Text(l10n.todoPromptReset),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.todoPromptCancel),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(_controller.text.trim()),
              child: Text(l10n.todoPromptSave),
            ),
          ],
        ),
      ],
    );
  }
}
