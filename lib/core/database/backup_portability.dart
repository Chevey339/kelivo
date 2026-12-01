import 'dart:convert';

import 'app_database.dart';
import '../models/backup_encryption_algorithm.dart';
import '../models/backup_scope.dart';
import 'backup_content_filter.dart';
import 'business_data.dart';
import 'business_repository.dart';
import 'chat_database_repository.dart' show ChatStorageMetaKeys;
import 'media_repository.dart';

/// Device state stays in SQLite at runtime, but must not travel in a backup.
final class BackupPortability {
  BackupPortability._();

  static const devicePreferenceKeys = {
    'backup_encryption_enabled_v1',
    BackupEncryptionAlgorithm.preferenceKey,
    'backup_auto_enabled_v1',
    'backup_auto_destination_v1',
    'backup_auto_last_destination_v1',
    'backup_auto_local_dir_v1',
    'backup_auto_local_bookmark_v1',
    'backup_auto_local_retention_v1',
    'backup_password_forget_pending_v1',
    'backup_password_remember_manual_v1',
    'backup_password_verifier_v1',
    'backup_install_id_v1',
    'backup_outstanding_partial_v1',
    'backup_reminder_last_backup_at_v1',
    'desktop_scheduled_tasks_v1',
    'scheduled_task_results_v1',
    'environment_state_v1',
    'environment_disk_usage_v1',
    'environment_rootfs_selection_v1',
    'environment_proot_options_v1',
    'environment_native_shell_path_v1',
  };

  static bool _isLinked(BusinessEntityValue row) =>
      (jsonDecode(row.payload) as Map)['kind'] == 'linked';

  static BusinessSnapshot portable(BusinessSnapshot source) {
    final workspaces = source.entities[BusinessEntityKind.workspace]!;
    final linkedIds = {for (final row in workspaces.where(_isLinked)) row.id};
    final entities = {...source.entities};
    entities[BusinessEntityKind.workspace] = [
      for (final row in workspaces)
        if (!_isLinked(row))
          row.copyWith(
            payload: jsonEncode(
              Map<String, dynamic>.from(jsonDecode(row.payload) as Map)
                ..remove('hostPath')
                ..remove('lastUsedAt'),
            ),
          ),
    ];
    entities[BusinessEntityKind.assistant] = [
      for (final row in source.entities[BusinessEntityKind.assistant]!)
        _withoutLinkedDefault(row, linkedIds),
    ];
    return BusinessSnapshot(
      entities: entities,
      preferences: {...source.preferences}
        ..removeWhere((key, _) => devicePreferenceKeys.contains(key)),
    );
  }

  static BusinessEntityValue _withoutLinkedDefault(
    BusinessEntityValue row,
    Set<String> linkedIds,
  ) {
    final payload = Map<String, dynamic>.from(jsonDecode(row.payload) as Map);
    if (!linkedIds.contains(payload['defaultWorkspaceId'])) return row;
    payload.remove('defaultWorkspaceId');
    return row.copyWith(payload: jsonEncode(payload));
  }

  /// Preserve the target's environment and linked folders during overwrite.
  static BusinessSnapshot preserveDeviceState(
    BusinessSnapshot incoming,
    BusinessSnapshot local,
  ) {
    final linked = local.entities[BusinessEntityKind.workspace]!
        .where(_isLinked)
        .toList();
    final linkedIds = {for (final row in linked) row.id};
    return BusinessSnapshot(
      entities: {
        ...incoming.entities,
        BusinessEntityKind.workspace: [
          ...linked,
          for (final row in incoming.entities[BusinessEntityKind.workspace]!)
            if (!linkedIds.contains(row.id)) row,
        ],
      },
      preferences: {
        ...incoming.preferences,
        for (final key in devicePreferenceKeys)
          if (local.preferences.containsKey(key)) key: local.preferences[key]!,
      },
    );
  }

  /// Only call on a temporary database, never the live database. This also
  /// handles old backups whose raw SQLite payload still has device-only rows.
  static Future<void> sanitizeDatabase(
    AppDatabase database, {
    BackupScope scope = const BackupScope(),
  }) async {
    // Erase removed payloads from SQLite cells as well as its logical rows.
    await database.customStatement('PRAGMA secure_delete = ON;');
    await database.transaction(() async {
      await database.customStatement(
        'DELETE FROM chat_storage_meta_rows WHERE key IN (?,?)',
        [
          ChatStorageMetaKeys.pendingImageRemoval,
          ChatStorageMetaKeys.pendingImageCopies,
        ],
      );
      if (!scope.includes(BackupCategory.creations)) {
        await MediaRepository(database).clear();
      } else {
        await MediaRepository(database).markInterrupted();
      }
      await BusinessRepository(database).transformSnapshot(
        (snapshot) =>
            portable(BackupContentFilter.selectSnapshot(snapshot, scope)),
      );
      await database.customStatement(
        "DELETE FROM extension_entity_rows WHERE kind IN ('externalMounts', 'composerDraft', 'composerNewEntry', 'composerShareReceipt', 'composerPrivateFile');",
      );
      // Chat history remains readable, but imported chats cannot inherit a
      // directory grant or silently authorize shell execution on this device.
      await database.customStatement('''
        UPDATE conversation_rows SET extras_json = CASE
          WHEN json_extract(extras_json, '\$."workspace.id"') IS NOT NULL
            AND NOT EXISTS (
              SELECT 1 FROM extension_entity_rows
              WHERE kind = 'workspace'
                AND id = json_extract(extras_json, '\$."workspace.id"')
            )
          THEN json_remove(extras_json, '\$."workspace.id"',
            '\$."workspace.cwd"', '\$."workspace.tools_used"',
            '\$."workspace.allowAll"', '\$."tools.permission_mode"')
          ELSE json_remove(extras_json, '\$."workspace.allowAll"', '\$."tools.permission_mode"')
        END
        WHERE json_valid(extras_json)
          AND (json_type(extras_json, '\$."workspace.id"') IS NOT NULL
            OR json_type(extras_json, '\$."workspace.allowAll"') IS NOT NULL
            OR json_type(extras_json, '\$."tools.permission_mode"') IS NOT NULL);
      ''');
    });
  }
}
