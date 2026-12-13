import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/update_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_semantic_colors.dart';
import '../pages/update_details.dart';
import 'update_controls.dart';

class UpdateSettingsSection extends StatelessWidget {
  const UpdateSettingsSection({super.key});
  @override
  Widget build(BuildContext context) {
    final u = context.watch<UpdateProvider?>();
    if (u == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final auto = context.select((SettingsProvider s) => s.autoCheckAppUpdates);
    final hasNotes =
        u.installed
            ?.notesFor(Localizations.localeOf(context).languageCode)
            .any((section) => section.items.isNotEmpty) ??
        false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            l.appUpdateSection,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        SectionCard(
          radius: 16,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _CheckRow(check: u.check, update: u),
              Divider(height: 1, color: context.appColors.hairline),
              if (!u.visible && u.currentVersion.isNotEmpty) ...[
                IosNavRow(
                  label: l.appUpdateNotes(u.currentVersion),
                  labelMaxLines: null,
                  labelWeight: FontWeight.w500,
                  detailText: hasNotes ? null : 'GitHub',
                  trailing: Icon(
                    hasNotes
                        ? LucideIcons.chevronRight
                        : LucideIcons.externalLink,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  focusable: true,
                  haptics: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  onTap: hasNotes
                      ? () => showUpdateDetails(context, whatsNew: true)
                      : () => openInstalledReleaseLink(context, u),
                ),
                Divider(height: 1, color: context.appColors.hairline),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.appUpdateAuto,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            l.appUpdateAutoHint,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    IosSwitch(
                      value: auto,
                      onChanged: context
                          .read<SettingsProvider>()
                          .setAutoCheckAppUpdates,
                      semanticLabel: l.appUpdateAuto,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CheckRow extends StatefulWidget {
  const _CheckRow({required this.check, required this.update});
  final UpdateCheck check;
  final UpdateProvider update;
  @override
  State<_CheckRow> createState() => _CheckRowState();
}

class _CheckRowState extends State<_CheckRow>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  Timer? _delay;
  bool _showSpinner = false;
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_CheckRow old) {
    super.didUpdateWidget(old);
    if (old.check != widget.check) _sync();
  }

  void _sync() {
    _delay?.cancel();
    if (widget.check == UpdateCheck.checking) {
      _delay = Timer(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        setState(() => _showSpinner = true);
        if (!MediaQuery.disableAnimationsOf(context)) _spin.repeat();
      });
    } else if (_showSpinner) {
      if (!_spin.isAnimating) {
        _showSpinner = false;
        return;
      }
      final rest = (600 * (1 - _spin.value)).ceil();
      _delay = Timer(Duration(milliseconds: rest), () {
        if (mounted) {
          setState(() {
            _spin.stop();
            _spin.value = 0;
            _showSpinner = false;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final u = widget.update;
    final last = u.lastCheck;
    final locale = Localizations.localeOf(context);
    String checked = '';
    if (last != null) {
      final now = DateTime.now();
      final time = DateFormat.Hm(locale.toString()).format(last);
      final when = now.difference(last).inSeconds < 60
          ? l.workspaceFilesJustNow
          : DateUtils.isSameDay(now, last)
          ? '${l.sideDrawerDateToday} $time'
          : DateFormat.MMMd(locale.toString()).add_Hm().format(last);
      checked = l.appUpdateLastCheck(when);
    }
    final busy = _showSpinner;
    final failed = !busy && widget.check == UpdateCheck.failed;
    final found = !busy && !failed && u.visible;
    final current = !busy && widget.check == UpdateCheck.current;
    void check() => u.checkForUpdates(
      manual: true,
      country: WidgetsBinding.instance.platformDispatcher.locale.countryCode,
    );
    final subtitle = busy
        ? l.appUpdateChecking
        : failed
        ? l.appUpdateCheckFailed
        : checked;
    final status = <Widget>[
      if (found) ...[
        Text(
          l.appUpdateAvailable(u.release!.version),
          textAlign: TextAlign.end,
          style: TextStyle(color: cs.primary, fontSize: 13),
        ),
        UpdateButton(
          l.appUpdateView,
          () => showUpdateDetails(context),
          dense: true,
          primary: true,
        ),
      ] else if (current) ...[
        Icon(LucideIcons.check, size: 16, color: context.appColors.success),
        Text(
          l.appUpdateLatest,
          textAlign: TextAlign.end,
          style: TextStyle(fontSize: 13, color: context.appColors.success),
        ),
      ] else if (failed)
        UpdateButton(l.retry, check, tonal: true, dense: true)
      else if (!busy)
        Icon(LucideIcons.chevronRight, size: 16, color: cs.onSurfaceVariant),
    ];
    return IosCardPress(
      baseColor: Colors.transparent,
      haptics: false,
      focusable: true,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      onTap: widget.check == UpdateCheck.checking ? null : check,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: LayoutBuilder(
            builder: (context, bounds) => Row(
              children: [
                RotationTransition(
                  turns: _spin,
                  child: Icon(
                    LucideIcons.refreshCw,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.appUpdateCheck,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: failed ? cs.error : cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (status.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: bounds.maxWidth / 2),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: found ? 8 : 6,
                      runSpacing: 4,
                      children: status,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
