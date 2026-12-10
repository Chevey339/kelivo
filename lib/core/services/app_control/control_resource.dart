import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import '../../providers/settings_provider.dart';

import 'command.dart';

/// Data used to render a single entity. Expensive or sensitive revision data
/// is evaluated only for a mutation of that entity, never for a list or help.
class ControlRecord {
  ControlRecord(this.id, this.name, this.fields, {this.revision});
  final String id, name;
  final Fields fields;
  final Object? Function()? revision;
  String get fingerprint => sha256
      .convert(utf8.encode(jsonEncode(revision?.call() ?? fields)))
      .toString();
}

typedef SaveControlRecord =
    Future<ControlRecord> Function(
      String id,
      Fields changes, {
      required bool adding,
      required void Function() check,
    });
typedef DeleteControlRecord =
    Future<void> Function(String id, void Function() check);

class ControlResource {
  ControlResource({
    required this.records,
    this.save,
    this.remove,
    this.consequences,
    this.conversationReferences,
    this.scope = const {},
    this.serialKey,
  });
  final Iterable<ControlRecord> Function() records;
  final SaveControlRecord? save;
  final DeleteControlRecord? remove;
  final List<String> Function(ControlRecord)? consequences;
  final Future<Set<String>> Function(ControlRecord)? conversationReferences;
  final Map<String, String> scope;
  // Only stores which replace a whole collection need to coordinate writes.
  final String? serialKey;
}

ControlRecord resolveRecord(Iterable<ControlRecord> records, String? target) {
  if (target == null || target.isEmpty) {
    throw const ControlError('Supply a target name or id.');
  }
  final list = records.toList();
  final byId = list.where((v) => v.id == target).firstOrNull;
  if (byId != null) return byId;
  final byName = list
      .where((v) => v.name.toLowerCase() == target.toLowerCase())
      .toList();
  if (byName.length == 1) return byName.single;
  final candidates = (byName.isEmpty ? list : byName)
      .take(40)
      .map((v) => '${v.name} [${v.id}]')
      .join(', ');
  throw ControlError(
    byName.isEmpty
        ? 'Target not found. Available: $candidates'
        : 'Ambiguous name. Use an id: $candidates',
    byName.isEmpty ? 'not_found' : 'ambiguous',
  );
}

const staleControlTarget = ControlError(
  'The target changed. Read its current state before trying again.',
  'target_changed',
);

/// Approval, help, log I/O and model discovery never enter a write section.
class ControlWrites {
  static final _tails = <String, Future<void>>{};
  static Future<T> run<T>(String key, Future<T> Function() apply) {
    final previous = _tails[key];
    final result = previous == null
        ? Future<T>.sync(apply)
        : previous.then((_) => apply());
    final tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _tails[key] = tail;
    unawaited(
      tail.then((_) {
        if (identical(_tails[key], tail)) _tails.remove(key);
      }),
    );
    return result;
  }
}

/// Undo buttons are local UI capabilities. An imported or edited conversation
/// cannot manufacture a receipt to remove an object or redirect a saved key.
class ControlReceipts {
  static Future<Hmac> signer(SettingsProvider settings) async =>
      Hmac(sha256, await settings.appControlReceiptKey());
  static String signature(Hmac signer, Fields payload) =>
      signer.convert(utf8.encode(jsonEncode(payload))).toString();
}
