import '../widgets/desktop_labeled_control.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../icons/lucide_adapter.dart' as lucide;
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/ios_switch.dart';
import '../../shared/widgets/snackbar.dart';
import '../../core/providers/hotkey_provider.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import '../../utils/ui_scale.dart';

class DesktopHotkeysPane extends StatefulWidget {
  const DesktopHotkeysPane({super.key});
  @override
  State<DesktopHotkeysPane> createState() => _DesktopHotkeysPaneState();
}

class _DesktopHotkeysPaneState extends State<DesktopHotkeysPane> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final hk = context.watch<HotkeyProvider>();

    return Container(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: scaledDim(context, 960)),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height: scaledDim(context, 36),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.settingsPageHotkeys,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: AppFontWeights.regular,
                              color: cs.onSurface.withValues(alpha: 0.9),
                            ),
                          ),
                        ),
                      ),
                      Tooltip(
                        message: l10n.hotkeysResetAll,
                        child: _SmallIconBtn(
                          icon: lucide.Lucide.RefreshCw,
                          onTap: () async {
                            await context
                                .read<HotkeyProvider>()
                                .resetAllToDefaults();
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 6)),
              SliverToBoxAdapter(
                child: SectionCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  radius: 16,
                  children: [
                    for (int i = 0; i < hk.items.length; i++) ...[
                      _HotkeyRow(item: hk.items[i]),
                      if (i != hk.items.length - 1) _rowDivider(context),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rowDivider(BuildContext context) => Divider(
    height: 1,
    thickness: 0.5,
    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.25),
  );
}

class _HotkeyRow extends StatefulWidget {
  const _HotkeyRow({required this.item});
  final AppHotkey item;

  @override
  State<_HotkeyRow> createState() => _HotkeyRowState();
}

class _HotkeyRowState extends State<_HotkeyRow> {
  bool _recording = false;
  final FocusNode _focusNode = FocusNode(debugLabel: 'hotkey_recorder');
  HotkeyProvider? _captureProvider;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus && _recording && mounted) _setRecording(false);
    });
  }

  void _setRecording(bool value) {
    _captureProvider ??= context.read<HotkeyProvider>();
    if (value) {
      _captureProvider!.beginRecording(this);
    } else {
      _captureProvider!.endRecording(this);
    }
    setState(() => _recording = value);
  }

  @override
  void dispose() {
    _captureProvider?.endRecording(this);
    _focusNode.dispose();
    super.dispose();
  }

  String _displayLabel(AppLocalizations l10n, String key) => switch (key) {
    'hotkeyToggleSidePanel' => l10n.hotkeyToggleSidePanel,
    'hotkeySidePanelNewWeb' => l10n.hotkeySidePanelNewWeb,
    'hotkeySidePanelFiles' => l10n.hotkeySidePanelFiles,
    'hotkeySidePanelExpand' => l10n.hotkeySidePanelExpand,
    'hotkeySidePanelReopenTab' => l10n.hotkeySidePanelReopenTab,
    'hotkeySidePanelNextTab' => l10n.hotkeySidePanelNextTab,
    'hotkeySidePanelPreviousTab' => l10n.hotkeySidePanelPreviousTab,
    'hotkeySidePanelAddress' => l10n.hotkeySidePanelAddress,
    'hotkeySidePanelFocus' => l10n.hotkeySidePanelFocus,
    'hotkeyToggleAppVisibility' => l10n.hotkeyToggleAppVisibility,
    'hotkeyCloseWindow' => l10n.hotkeyCloseWindow,
    'hotkeyOpenSettings' => l10n.hotkeyOpenSettings,
    'hotkeyNewTopic' => l10n.hotkeyNewTopic,
    'conversationFindOpenTooltip' => l10n.conversationFindOpenTooltip,
    'hotkeySwitchModel' => l10n.hotkeySwitchModel,
    'hotkeyToggleAssistantPanel' => l10n.hotkeyToggleAssistantPanel,
    'hotkeyToggleTopicPanel' => l10n.hotkeyToggleTopicPanel,
    'browserFind' => l10n.browserFind,
    'browserReload' => l10n.browserReload,
    'selectionQuote' => l10n.selectionQuote,
    'hotkeysTextEditing' => l10n.hotkeysTextEditing,
    'selectAll' => MaterialLocalizations.of(context).selectAllButtonLabel,
    'copy' => MaterialLocalizations.of(context).copyButtonLabel,
    'cut' => MaterialLocalizations.of(context).cutButtonLabel,
    'paste' => MaterialLocalizations.of(context).pasteButtonLabel,
    _ => key,
  };

  Future<void> _applyChange(Future<String?> change) async {
    final conflict = await change;
    if (!mounted) return;
    if (_recording) _setRecording(false);
    if (conflict == null) return;

    final l10n = AppLocalizations.of(context)!;
    showAppSnackBar(
      context,
      message: l10n.hotkeysShortcutInUse(_displayLabel(l10n, conflict)),
      type: NotificationType.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final hotkeys = context.read<HotkeyProvider>();
    final item = widget.item;
    final conflict = hotkeys.conflictingActionLabelKey(item);
    final current = HotkeyProvider.formatCommandForDisplay(item.command);
    final placeholder = l10n.hotkeysPressShortcut;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: DesktopLabeledControl(
        controlWidth: 400,
        label: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _displayLabel(l10n, item.l10nLabelKey),
              style: TextStyle(
                fontSize: 14,
                fontWeight: AppFontWeights.medium,
                color: cs.onSurface.withValues(alpha: 0.92),
              ),
            ),
            if (conflict != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l10n.hotkeysShortcutInUse(_displayLabel(l10n, conflict)),
                  style: TextStyle(fontSize: 12, color: cs.error),
                ),
              ),
          ],
        ),
        control: Wrap(
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.end,
          children: [
            SizedBox(
              width: 240,
              child: Stack(
                children: [
                  _ShortcutEditor(
                    focusNode: _focusNode,
                    recording: _recording,
                    displayText: current.isEmpty ? placeholder : current,
                    onTap: () {
                      _setRecording(true);
                      _focusNode.requestFocus();
                    },
                    onCancel: () => _setRecording(false),
                    onSubmit: (cmd) =>
                        _applyChange(hotkeys.setCommand(item.id, cmd)),
                  ),
                  if (_recording)
                    // Tap outside cancel overlay
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => _setRecording(false),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Right actions: reset, clear, enable
            Tooltip(
              message: l10n.hotkeysResetDefault,
              child: _SmallIconBtn(
                icon: lucide.Lucide.RotateCcw,
                onTap: () => _applyChange(hotkeys.resetToDefault(item.id)),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: l10n.hotkeysClearShortcut,
              child: _SmallIconBtn(
                icon: lucide.Lucide.Eraser,
                onTap: () => hotkeys.clearCommand(item.id),
              ),
            ),
            const SizedBox(width: 12),
            IosSwitch(
              value: item.enabled,
              onChanged: (v) => _applyChange(hotkeys.setEnabled(item.id, v)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutEditor extends StatefulWidget {
  const _ShortcutEditor({
    required this.focusNode,
    required this.recording,
    required this.displayText,
    required this.onTap,
    required this.onCancel,
    required this.onSubmit,
  });
  final FocusNode focusNode;
  final bool recording;
  final String displayText;
  final VoidCallback onTap;
  final VoidCallback onCancel;
  final ValueChanged<String> onSubmit;

  @override
  State<_ShortcutEditor> createState() => _ShortcutEditorState();
}

class _ShortcutEditorState extends State<_ShortcutEditor> {
  // Track modifiers during capture
  bool _ctrl = false, _meta = false, _alt = false, _shift = false;
  String? _key;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = cs.outlineVariant.withValues(alpha: 0.35);
    final bg = cs.onSurface.withValues(alpha: isDark ? 0.04 : 0.03);
    return KeyboardListener(
      focusNode: widget.focusNode,
      onKeyEvent: (KeyEvent e) {
        if (!widget.recording) return;
        final isDown = e is KeyDownEvent;
        // Modifiers cross-platform (Cmd on macOS = Meta)
        _ctrl = HardwareKeyboard.instance.isControlPressed;
        _meta = HardwareKeyboard.instance.isMetaPressed;
        _alt = HardwareKeyboard.instance.isAltPressed;
        _shift = HardwareKeyboard.instance.isShiftPressed;

        // Identify non-modifier key on key down
        if (isDown) {
          final key = e.logicalKey;
          if (key == LogicalKeyboardKey.escape) {
            widget.onCancel();
            return;
          }
          // Ignore pure modifier keys
          if (key == LogicalKeyboardKey.controlLeft ||
              key == LogicalKeyboardKey.controlRight ||
              key == LogicalKeyboardKey.metaLeft ||
              key == LogicalKeyboardKey.metaRight ||
              key == LogicalKeyboardKey.altLeft ||
              key == LogicalKeyboardKey.altRight ||
              key == LogicalKeyboardKey.shiftLeft ||
              key == LogicalKeyboardKey.shiftRight) {
            setState(() {});
            return;
          }

          // Map some punctuation/letters
          String? keyToken;
          if (key == LogicalKeyboardKey.tab) {
            keyToken = 'tab';
          } else if (key == LogicalKeyboardKey.f6) {
            keyToken = 'f6';
          } else if (key == LogicalKeyboardKey.comma) {
            keyToken = 'comma';
          } else if (key == LogicalKeyboardKey.bracketLeft) {
            keyToken = 'bracketleft';
          } else if (key == LogicalKeyboardKey.bracketRight) {
            keyToken = 'bracketright';
          } else if (key.keyLabel.length == 1) {
            final ch = key.keyLabel.toLowerCase();
            if (RegExp(r'^[a-z0-9]$').hasMatch(ch)) {
              if (RegExp(r'^[a-z]$').hasMatch(ch)) {
                keyToken = 'key$ch';
              } else {
                // digits: use raw label
                keyToken = ch;
              }
            }
          }
          _key = keyToken;

          // Save only when contains at least one modifier
          if ((_ctrl || _meta || _alt || _shift || _key == 'f6') &&
              _key != null) {
            final mods = <String>[];
            if (_ctrl) mods.add('ctrl');
            if (_meta) mods.add('cmd');
            if (_alt) mods.add('alt');
            if (_shift) mods.add('shift');
            final cmd = [...mods, _key!].join('+');
            widget.onSubmit(cmd);
          }
        }
        setState(() {});
      },
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: scaledDim(context, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.recording
                  ? cs.primary.withValues(alpha: 0.5)
                  : border,
            ),
          ),
          alignment: Alignment.centerLeft,
          child: Text(
            widget.recording ? (_liveDisplay()) : widget.displayText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: AppFontWeights.medium,
              color: cs.onSurface.withValues(alpha: 0.9),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    super.dispose();
  }

  void _onFocusChange() {
    if (!widget.focusNode.hasFocus && widget.recording) {
      widget.onCancel();
    }
  }

  String _liveDisplay() {
    final mods = <String>[];
    if (_ctrl) mods.add('Ctrl');
    if (_meta) mods.add('Cmd');
    if (_alt) mods.add('Alt');
    if (_shift) mods.add('Shift');
    final key = _key == null
        ? ''
        : () {
            switch (_key) {
              case 'comma':
                return ',';
              case 'bracketleft':
                return '[';
              case 'bracketright':
                return ']';
              default:
                if (_key!.startsWith('key') && _key!.length == 4) {
                  return _key!.substring(3).toUpperCase();
                }
                return _key!.toUpperCase();
            }
          }();
    final parts = [...mods, if (key.isNotEmpty) key];
    return parts.isEmpty
        ? AppLocalizations.of(context)!.hotkeysPressShortcut
        : parts.join(' + ');
  }
}

class _SmallIconBtn extends StatefulWidget {
  const _SmallIconBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  State<_SmallIconBtn> createState() => _SmallIconBtnState();
}

class _SmallIconBtnState extends State<_SmallIconBtn> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = _hover
        ? (cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.05))
        : Colors.transparent;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(
            widget.icon,
            size: 16,
            color: cs.onSurface.withValues(alpha: 0.9),
          ),
        ),
      ),
    );
  }
}
