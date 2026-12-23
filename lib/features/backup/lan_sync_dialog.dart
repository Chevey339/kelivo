import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:provider/provider.dart';

import '../../core/models/backup.dart';
import '../../core/providers/backup_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/backup/data_sync.dart';
import '../../core/services/backup/lan_sync.dart';
import '../../l10n/app_localizations.dart';
import '../scan/pages/qr_scan_page.dart';
import 'backup_restart_dialog.dart';

class LanSyncButton extends StatelessWidget {
  const LanSyncButton({super.key});
  @override
  Widget build(BuildContext context) {
    final backup = context.watch<BackupProvider>();
    return OutlinedButton(
      onPressed: backup.busy
          ? null
          : () async {
              final cfg = context.read<SettingsProvider>().webDavConfig;
              final merged = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => _LanDialog(backup, cfg),
              );
              if (merged == true && context.mounted) {
                await showBackupRestartRequiredDialog(
                  context,
                  skippedConversations: backup.skippedConversations,
                );
              }
            },
      child: Text(AppLocalizations.of(context)!.lanTitle),
    );
  }
}

class _LanDialog extends StatefulWidget {
  final BackupProvider backup;
  final WebDavConfig cfg;
  const _LanDialog(this.backup, this.cfg);
  @override
  State<_LanDialog> createState() => _LanDialogState();
}

class _LanDialogState extends State<_LanDialog> {
  final code = TextEditingController();
  LanSync session = LanSync();
  int? percent;
  List<InternetAddress> addresses = [];
  String? invite, stage;
  bool running = false, merging = false, merged = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      if (mounted) {
        setState(
          () => addresses = interfaces
              .expand((i) => i.addresses)
              .where(isLanAddress)
              .toList(),
        );
      }
    } on SocketException {
      /* Joining by code remains available. */
    }
  }

  @override
  void dispose() {
    session.close();
    code.dispose();
    super.dispose();
  }

  void progress(String text) {
    if (mounted) {
      setState(() {
        invite = null;
        stage = text;
      });
    }
  }

  Future<void> _run([InternetAddress? ip]) async {
    if (running) return;
    final l = AppLocalizations.of(context)!;
    final backup = widget.backup;
    final cfg = widget.cfg;
    setState(() => running = true);
    try {
      final join = ip == null ? LanInvite.parse(code.text) : null;
      code.clear();
      if (backup.busy) throw StateError('Busy');
      await session.run(
        host: ip,
        join: join,
        onInvite: (value) {
          if (mounted) setState(() => invite = value);
        },
        exportEncrypted: (password) {
          progress(l.lanPack);
          return backup.exportToFile(cfg, password: password);
        },
        releaseExport: (file) =>
            DataSync.deleteTempDirectoryWhenIsolateSafe(file.parent),
        onTransfer: () => progress(l.lanSend),
        onProgress: (value) {
          if (mounted) setState(() => percent = value);
        },
        onMerge: () {
          percent = null;
          merging = true;
          progress(l.lanMerge);
        },
        mergeEncrypted: (file, password) async {
          await backup.restoreFromLocalFile(
            file,
            cfg,
            mode: RestoreMode.merge,
            onPassword: ({required bool retry}) async =>
                retry ? null : password,
          );
          merged = true;
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      running = false;
      percent = null;
      progress(l.lanError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return PopScope(
      canPop: !running && !merged,
      child: AlertDialog(
        scrollable: true,
        title: Text(l.lanTitle),
        content: SizedBox(
          width: 370,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.lanHint),
              const SizedBox(height: 16),
              if (invite != null) ...[
                Container(
                  width: 210,
                  color: Colors.white,
                  padding: const EdgeInsets.all(14),
                  child: PrettyQrView.data(data: invite!),
                ),
                SelectableText(invite!),
              ] else if (stage != null)
                Text(stage!),
              if (running) ...[
                if (percent != null) Text('$percent%'),
                LinearProgressIndicator(
                  value: percent == null ? null : percent! / 100,
                ),
              ],
              if (!running && stage == null) ...[
                for (final ip in addresses)
                  OutlinedButton(
                    onPressed: () => _run(ip),
                    child: Text('${l.lanHost} · ${ip.address}'),
                  ),
                TextField(
                  controller: code,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  decoration: InputDecoration(labelText: l.lanCode),
                ),
                if (Platform.isAndroid)
                  TextButton(
                    onPressed: () async {
                      final value = await Navigator.of(context).push<String>(
                        MaterialPageRoute(builder: (_) => const QrScanPage()),
                      );
                      if (mounted && value != null) code.text = value;
                    },
                    child: Text(l.qrScanPageTitle),
                  ),
                FilledButton(onPressed: () => _run(), child: Text(l.lanJoin)),
              ],
            ],
          ),
        ),
        actions: [
          if (!running && !merging && stage != null)
            TextButton(
              onPressed: () => setState(() {
                session = LanSync();
                stage = null;
                _load();
              }),
              child: Text(l.retry),
            ),
          TextButton(
            onPressed: running && merging
                ? null
                : () {
                    session.close();
                    Navigator.of(context).pop(merged);
                  },
            child: Text(l.commonClose),
          ),
        ],
      ),
    );
  }
}
