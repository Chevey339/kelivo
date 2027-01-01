import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/client_certificate.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/network/client_certificates.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../shared/widgets/text_input_dialog.dart';

bool _opens(Uint8List data, String password) {
  try {
    ClientCertificates.createContext(data, password);
    return true;
  } on TlsException {
    return false;
  }
}

Future<Uint8List?> _pickCertificateFile(PlatformFile file) async {
  if (file.bytes != null) return file.bytes;
  final path = file.path;
  if (path == null) return null;
  try {
    return await File(path).readAsBytes();
  } on FileSystemException {
    return null;
  }
}

Future<String?> askClientCertificateName(
  BuildContext context, {
  required String initialValue,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<String>(
    context: context,
    builder: (_) => TextInputDialog(
      title: l10n.clientCertificatesNameTitle,
      hint: l10n.clientCertificatesNameHint,
      initialValue: initialValue,
      submitLabel: l10n.clientCertificatesSave,
      cancelLabel: l10n.clientCertificatesCancel,
      valid: (value) => value.isNotEmpty,
    ),
  );
}

Future<ClientCertificate?> importClientCertificate(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final settings = context.read<SettingsProvider>();
  final picked = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['p12', 'pfx', 'pem'],
    withData: true,
  );
  final file = picked?.files.singleOrNull;
  if (file == null || !context.mounted) return null;
  final data = await _pickCertificateFile(file);
  if (!context.mounted) return null;
  if (data == null) {
    showAppSnackBar(
      context,
      message: l10n.clientCertificatesReadFailed,
      type: NotificationType.error,
    );
    return null;
  }
  var password = '';
  var attempted = false;
  while (!_opens(data, password)) {
    if (attempted) {
      showAppSnackBar(
        context,
        message: l10n.clientCertificatesWrongPassword,
        type: NotificationType.error,
      );
    }
    final entered = await showDialog<String>(
      context: context,
      builder: (_) => TextInputDialog(
        title: l10n.clientCertificatesPasswordTitle,
        hint: l10n.clientCertificatesPasswordHint,
        submitLabel: l10n.clientCertificatesPasswordSubmit,
        cancelLabel: l10n.clientCertificatesCancel,
        secret: true,
        valid: (_) => true,
      ),
    );
    if (entered == null || !context.mounted) return null;
    password = entered;
    attempted = true;
  }
  final name = await askClientCertificateName(
    context,
    initialValue: p.basenameWithoutExtension(file.name),
  );
  if (name == null || !context.mounted) return null;
  final certificate = ClientCertificate(
    id: const Uuid().v4(),
    name: name,
    data: data,
    password: password,
  );
  await settings.addClientCertificate(certificate);
  return certificate;
}
