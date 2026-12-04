import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/user_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/avatar_image.dart';
import '../../../shared/widgets/emoji_text.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';

Future<void> showMobileSidebarProfile(
  BuildContext context, {
  required ValueChanged<BuildContext> onEditAvatar,
}) => showFormSheet<void>(
  context,
  builder: (_) => _ProfileSheet(onEditAvatar: onEditAvatar),
);

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet({required this.onEditAvatar});
  final ValueChanged<BuildContext> onEditAvatar;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  static const maxLength = 24;
  late final _user = context.read<UserProvider>();
  late final _initialName = _user.name;
  late final _name = TextEditingController(text: _initialName)
    ..addListener(_syncName);

  void _syncName({bool submitting = false}) {
    final value = _name.value;
    // An IME can temporarily exceed the limit while composing a candidate.
    if (!submitting &&
        (!value.composing.isCollapsed ||
            value.text.characters.length > maxLength)) {
      return;
    }
    final text = value.text.trim();
    final name = text.isEmpty || text == _initialName
        ? _initialName
        : text.characters.take(maxLength).toString();
    unawaited(_user.setName(name));
  }

  void _finish() {
    _syncName(submitting: true);
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final detail = TextStyle(fontSize: 12, color: cs.onSurfaceVariant);
    return FormSheet(
      title: l10n.sideDrawerProfileTitle,
      titleAction: IosTextButton(label: l10n.homePageDone, onPressed: _finish),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
      children: [
        Semantics(
          button: true,
          child: IosCardPress(
            focusable: true,
            baseColor: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            onTap: () => widget.onEditAvatar(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Stack(
                    children: [
                      const SidebarUserAvatar(size: 72),
                      PositionedDirectional(
                        end: 0,
                        bottom: 0,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cs.primary,
                            border: Border.all(
                              color: context.overlaySurface,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            Lucide.Pencil,
                            size: 12,
                            color: cs.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(l10n.sideDrawerChangeAvatarHint, style: detail),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(l10n.sideDrawerNicknameLabel, style: detail),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _name,
                builder: (_, value, _) => Text(
                  '${value.text.characters.length}/$maxLength',
                  style: detail,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: l10n.sideDrawerNicknameLabel,
          child: IosFormTextField(
            label: '',
            controller: _name,
            hintText: l10n.sideDrawerNicknameHint,
            inlineLabel: false,
            outerPadding: EdgeInsets.zero,
            inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _finish(),
          ),
        ),
      ],
    );
  }
}

class SidebarUserAvatar extends StatelessWidget {
  const SidebarUserAvatar({super.key, this.name, this.size = 40});

  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    final cs = Theme.of(context).colorScheme;
    final type = user.avatarType;
    final value = user.avatarValue;
    final hasValue = value != null && value.isNotEmpty;
    final displayName = name ?? user.name;
    final placeholder = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.primary.withValues(alpha: .15),
      ),
      child: type == 'emoji' && hasValue
          ? EmojiText(value, fontSize: size * .5, optimizeEmojiAlign: true)
          : Text(
              (type == 'url' && hasValue) || displayName.isEmpty
                  ? '?'
                  : displayName.characters.first,
              style: TextStyle(
                color: cs.primary,
                fontSize: size * .42,
                fontWeight: AppFontWeights.emphasis,
              ),
            ),
    );
    return hasValue && (type == 'url' || (type == 'file' && !kIsWeb))
        ? AvatarImage(
            source: value,
            size: size,
            isNetwork: type == 'url',
            fallback: placeholder,
          )
        : placeholder;
  }
}
