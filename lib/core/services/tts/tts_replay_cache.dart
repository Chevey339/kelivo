import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'network_tts.dart';

/// Ordinary messages share chunks. A regenerated reply gets its own directory
/// so even identical text in another conversation keeps its original audio.
class TtsMessageReplay {
  TtsMessageReplay._(this._marker, this.id, this._previous, this._staged);

  final File _marker;
  final String id;
  final String? _previous;
  bool _staged;

  bool get isStaged => _staged;
  Directory get directory => Directory(p.join(_marker.parent.path, id));

  static Future<TtsMessageReplay?> _open(File marker, bool regenerate) async {
    String? previous;
    if (await marker.exists()) {
      try {
        final value = String.fromCharCodes(await marker.readAsBytes());
        if (Uuid.isValidUUID(fromString: value)) previous = value;
      } on FileSystemException {
        // The OS may evict a cache entry at any time.
      }
    }
    if (regenerate) {
      return TtsMessageReplay._(marker, const Uuid().v4(), previous, true);
    }
    return previous == null
        ? null
        : TtsMessageReplay._(marker, previous, null, false);
  }

  // Only publish a whole reply. Until this rename, a stopped or interrupted
  // queue cannot replace any part of the last successful narration.
  Future<void> publish({required bool Function() cancelled}) async {
    if (!_staged) return;
    final next = File(p.join(directory.path, 'current'));
    await next.writeAsString(id, flush: true);
    if (!_staged || cancelled()) return;
    _staged = false;
    try {
      await next.rename(_marker.path);
    } on FileSystemException {
      _staged = true;
      rethrow;
    }
    if (_previous case final old?) {
      await _remove(Directory(p.join(_marker.parent.path, old)));
    }
  }

  Future<void> discard() async {
    if (!_staged) return;
    _staged = false;
    await _remove(directory);
  }

  static Future<void> _remove(Directory directory) async {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // Cache eviction or a native player holding the file must not stop TTS.
    }
  }
}

/// A complete audio file can be reused by any playback of the same request.
class TtsReplayCache {
  final _pending = <String, _PendingAudio>{};
  Directory? _root;

  Future<Directory> _directory() async => _root ??= Directory(
    p.join((await getApplicationCacheDirectory()).path, 'tts_replay'),
  );

  Future<TtsMessageReplay?> messageReplay(
    String key, {
    required bool regenerate,
  }) async {
    final root = await _directory();
    return TtsMessageReplay._open(
      File(p.join(root.path, '$key.current')),
      regenerate,
    );
  }

  static Future<({String service, String? message})> keys(
    TtsServiceOptions service, {
    (String, String)? message,
  }) {
    final settings = service.toJson()
      ..remove('id')
      ..remove('name')
      ..remove('enabled');
    // HTTP Speech still produces the audio stored under the original key.
    if (service is OpenAiTtsOptions) settings['kind'] = 'openai';
    // Earlier Gemini cache files lost the source format and PCM sample rate.
    if (service is GeminiTtsOptions) settings['audioDecoderVersion'] = 2;
    return compute(_hashKeys, (settings, message));
  }

  // Hash long replies alongside voice profiles (up to 10 MB) off the UI thread.
  static ({String service, String? message}) _hashKeys(
    (Map<String, dynamic>, (String, String)?) input,
  ) {
    final (settings, message) = input;
    String hash(Object value) =>
        sha256.convert(utf8.encode(jsonEncode(value))).toString();
    final service = hash(settings);
    return (
      service: service,
      message: message == null ? null : hash([service, message.$1, message.$2]),
    );
  }

  void retain(Set<String> keys) {
    _pending.removeWhere((key, pending) {
      if (keys.contains(key)) return false;
      pending.cancel();
      return true;
    });
  }

  static String chunkKey(String serviceKey, String text) => '$serviceKey:$text';

  Future<File> audioFile({
    required String key,
    Directory? directory,
    required Future<File> Function(
      String pathWithoutExtension,
      http.Client client,
      bool Function() cancelled,
    )
    generate,
  }) {
    final existing = _pending[key];
    if (existing != null) return existing.file;
    final pending = _pending[key] = _PendingAudio();
    pending.file = _load(key, directory, pending, generate).whenComplete(() {
      if (identical(_pending[key], pending)) _pending.remove(key);
      pending.cancel();
    });
    return pending.file;
  }

  Future<File> _load(
    String key,
    Directory? directory,
    _PendingAudio pending,
    Future<File> Function(String, http.Client, bool Function()) generate,
  ) async {
    final root = directory ?? await _directory();
    final digest = sha256.convert(utf8.encode(key)).toString();
    final entry = Directory(p.join(root.path, digest));
    if (await entry.exists()) {
      await for (final file in entry.list(followLinks: false)) {
        if (file is File &&
            p.basenameWithoutExtension(file.path) == 'audio' &&
            await file.length() > 0) {
          return file;
        }
      }
    }
    await entry.create(recursive: true);
    if (pending.cancelled) throw StateError('TTS playback stopped.');
    final staging = await generate(
      p.join(entry.path, const Uuid().v4()),
      pending.client = http.Client(),
      () => pending.cancelled,
    );
    final target = p.join(entry.path, 'audio${p.extension(staging.path)}');
    try {
      if (pending.cancelled) throw StateError('TTS playback stopped.');
      return await staging.rename(target);
    } finally {
      if (await staging.exists()) await staging.delete();
    }
  }
}

class _PendingAudio {
  late final Future<File> file;
  http.Client? client;
  bool cancelled = false;

  void cancel() {
    cancelled = true;
    client?.close();
    client = null;
  }
}
