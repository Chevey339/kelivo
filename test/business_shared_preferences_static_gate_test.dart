import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'business SharedPreferences access stays inside the frozen allowlist',
    () async {
      const allowed = <String>{
        'lib/core/database/business_migration_engine.dart',
        'lib/core/providers/hotkey_provider.dart',
        'lib/core/providers/settings_provider.dart',
        'lib/core/providers/update_provider.dart', // Local update state.
        'lib/core/services/auth/codex_client_version.dart',
        // ChatService imports SharedPreferences for the archive retention part.
        'lib/core/services/chat/chat_archive.dart',
        'lib/core/services/chat/chat_service.dart',
        'lib/core/services/model_catalog/model_catalog_service.dart',
        'lib/core/services/model_spec/model_list_metadata_cache.dart',
        'lib/core/services/model_spec/ollama_model_service.dart',
        'lib/desktop/desktop_startup_service.dart',
        'lib/desktop/desktop_window_controller.dart', // Windows pin button.
        'lib/desktop/window_size_manager.dart',
        'lib/features/migration/hive_to_sqlite_migration_service.dart',
        'lib/main.dart',
      };
      final references = <String>[];
      await for (final entity in Directory('lib').list(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = await entity.readAsString();
        if (!source.contains('package:shared_preferences/') &&
            !RegExp(r'\bSharedPreferences\b').hasMatch(source)) {
          continue;
        }
        references.add(entity.path.replaceAll('\\', '/'));
      }
      references.sort();

      expect(references, orderedEquals(allowed.toList()..sort()));
    },
  );

  test(
    'discarded chat preference keys only exist in the routing filter',
    () async {
      final references = <String>[];
      await for (final entity in Directory('lib').list(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = await entity.readAsString();
        if (!source.contains('pinned_chat_ids') &&
            !source.contains('chat_titles_map')) {
          continue;
        }
        references.add(entity.path.replaceAll('\\', '/'));
      }
      references.sort();

      expect(references, <String>[
        'lib/core/database/business_settings_router.dart',
      ]);
    },
  );
}
