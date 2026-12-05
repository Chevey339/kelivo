import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'backup_archive_limits.dart';

import '../../database/backup_portability.dart';
import '../../models/environment_variable.dart';
import '../../database/business_settings_router.dart';

/// Settings decoding and validation shared by backup preflight and business-data restoration.
final class BackupSettingsValidator {
  BackupSettingsValidator._();

  static Map<String, dynamic> readFile(
    File file, {
    required void Function() checkCancelled,
    String invalid = 'settings.json',
    String sizeError = 'settings_size',
  }) {
    if (!file.existsSync()) throw FormatException(invalid);
    final input = file.openSync();
    try {
      final size = input.lengthSync();
      if (size <= 0 || size > BackupArchiveLimits.settingsBytes) {
        throw FormatException(sizeError);
      }
      Object? decoded;
      final decoder = utf8.decoder
          .fuse(json.decoder)
          .startChunkedConversion(
            ChunkedConversionSink<dynamic>.withCallback(
              (values) => decoded = values.single,
            ),
          );
      final buffer = Uint8List(size.clamp(1, 64 * 1024));
      var total = 0;
      while (true) {
        checkCancelled();
        final count = input.readIntoSync(buffer);
        if (count == 0) break;
        total += count;
        if (total > size) throw FormatException(sizeError);
        decoder.add(Uint8List.sublistView(buffer, 0, count));
      }
      if (total != size) throw FormatException(sizeError);
      decoder.close();
      final value = decoded;
      if (value is! Map<String, dynamic>) throw FormatException(invalid);
      return value;
    } finally {
      input.closeSync();
    }
  }

  static const _asrServicesKey = 'asr_services_v1';
  static const _asrSelectedServiceKey = 'asr_selected_service_id_v1';
  static const _cloudAsrKinds = {
    'openai_realtime',
    'openAiRealtime',
    'deepseek',
    'groq',
    'mistral',
    'elevenlabs',
    'dashscope',
    'dashScope',
    'qwen_audio',
    'volcengine',
    'mimo',
    'step',
  };

  static const _jsonListKeys = {
    'assistants_v1',
    'assistant_memories_v1',
    'memory_entries_v1',
    'user_profile_fields_v1',
    'mcp_servers_v1',
    'provider_groups_v1',
    'world_books_v1',
    'quick_phrases_v1',
    'search_services_v1',
    'tts_services_v1',
    'asr_services_v1',
    'instruction_injections_v1',
    'assistant_tags_v1',
  };
  static const _jsonMapKeys = {
    'provider_configs_v1',
    'provider_group_map_v1',
    'provider_group_collapsed_v1',
    'assistant_tag_map_v1',
    'assistant_tag_collapsed_v1',
  };
  static const _jsonMapOfMapKeys = {'provider_configs_v1'};
  static const _jsonMapOfStringKeys = {
    'provider_group_map_v1',
    'assistant_tag_map_v1',
  };
  static const _jsonMapOfBoolKeys = {
    'provider_group_collapsed_v1',
    'assistant_tag_collapsed_v1',
  };
  static const _legacyStringListKeys = {
    'pinned_models_v1',
    'providers_order_v1',
  };

  static bool isLocalOnly(String key) =>
      BusinessKeyRegistry.classify(key) == BusinessKeyDisposition.localOnly;

  static bool isDiscarded(String key) =>
      BusinessKeyRegistry.classify(key) == BusinessKeyDisposition.discarded;

  static bool shouldIgnore(String key) =>
      isLocalOnly(key) ||
      isDiscarded(key) ||
      BackupPortability.devicePreferenceKeys.contains(key);

  static void normalizeAndValidate(Map<String, dynamic> data) {
    normalizeLegacyStringLists(data);
    validate(data);
  }

  /// Removes device-bound recognizers from the portable backup payload.
  static void retainCloudAsrForExport(Map<String, Object?> data) {
    if (!data.containsKey(_asrServicesKey)) {
      data.remove(_asrSelectedServiceKey);
      return;
    }
    final cloudServices = _decodeAsrServices(data[_asrServicesKey])
        .where((service) => _cloudAsrKinds.contains(service['kind']))
        .toList(growable: false);
    data[_asrServicesKey] = jsonEncode(cloudServices);

    final selectedId = data[_asrSelectedServiceKey];
    if (selectedId is! String ||
        !cloudServices.any((service) => service['id'] == selectedId)) {
      data.remove(_asrSelectedServiceKey);
    }
  }

  static void normalizeLegacyStringLists(Map<String, dynamic> data) {
    for (final key in _legacyStringListKeys) {
      final value = data[key];
      if (value is! String) continue;
      try {
        final decoded = jsonDecode(value);
        if (decoded is! List || decoded.any((item) => item is! String)) {
          throw FormatException(key);
        }
        data[key] = decoded.cast<String>();
      } on FormatException {
        throw FormatException(key);
      }
    }
  }

  static void validate(Map<String, dynamic> data) {
    for (final entry in data.entries) {
      if (shouldIgnore(entry.key)) continue;
      validateValue(entry.key, entry.value);
    }
  }

  static void validateValue(String key, dynamic value) {
    final supported =
        value is bool ||
        value is int ||
        value is double ||
        value is String ||
        (value is List && value.every((item) => item is String));
    if (!supported) throw FormatException(key);
    if (key == 'search_web_fetch_v1' && value is! String) {
      throw FormatException(key);
    }

    if (key == 'environment_variables_v1') {
      _validateEnvironmentVariables(value);
      return;
    }
    if (_jsonListKeys.contains(key)) {
      _validateJsonShape(key, value, expectList: true);
    } else if (_jsonMapKeys.contains(key)) {
      _validateJsonShape(key, value, expectList: false);
    }
  }

  static void _validateEnvironmentVariables(Object? value) {
    const key = 'environment_variables_v1';
    if (value is! String) throw const FormatException(key);
    final decoded = jsonDecode(value);
    if (decoded is! List) throw const FormatException(key);
    final names = <String>{};
    for (final entry in decoded) {
      if (entry is! Map) throw const FormatException(key);
      final name = entry['name'];
      final content = entry['value'];
      if (name is! String ||
          !EnvironmentVariable.namePattern.hasMatch(name) ||
          !names.add(name) ||
          content is! String ||
          content.isEmpty ||
          content.contains('\u0000') ||
          (entry['note'] != null && entry['note'] is! String)) {
        throw const FormatException(key);
      }
    }
  }

  static void _validateJsonShape(
    String key,
    dynamic value, {
    required bool expectList,
  }) {
    if (value is! String) throw FormatException(key);
    try {
      final decoded = jsonDecode(value);
      if (expectList) {
        if (decoded is! List || decoded.any((entry) => entry is! Map)) {
          throw FormatException(key);
        }
      } else if (decoded is! Map) {
        throw FormatException(key);
      } else if (_jsonMapOfMapKeys.contains(key) &&
          decoded.values.any((entry) => entry is! Map)) {
        throw FormatException(key);
      } else if (_jsonMapOfStringKeys.contains(key) &&
          decoded.values.any((entry) => entry is! String)) {
        throw FormatException(key);
      } else if (_jsonMapOfBoolKeys.contains(key) &&
          decoded.values.any((entry) => entry is! bool)) {
        throw FormatException(key);
      }
    } on FormatException {
      throw FormatException(key);
    }
  }

  static List<Map<String, Object?>> _decodeAsrServices(Object? raw) {
    if (raw == null) return const <Map<String, Object?>>[];
    if (raw is! String) throw const FormatException(_asrServicesKey);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List || decoded.any((entry) => entry is! Map)) {
        throw const FormatException(_asrServicesKey);
      }
      return [
        for (final entry in decoded)
          (entry as Map).map(
            (key, value) => MapEntry(key.toString(), value as Object?),
          ),
      ];
    } on FormatException {
      throw const FormatException(_asrServicesKey);
    }
  }
}
