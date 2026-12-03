import 'business_migration_engine.dart';
import 'business_preferences.dart';
import 'business_repository.dart';

/// Completes the one-time legacy migration before exposing business state.
///
/// Keeping this gate outside the widget tree prevents providers from observing
/// an empty database when migration, verification, or legacy cleanup fails.
final class BusinessStartupGate {
  BusinessStartupGate._();

  static Future<BusinessPreferences> migrateAndLoad({
    required BusinessRepository repository,
    required LegacyBusinessPreferences legacyPreferences,
    bool loadPreferences = true,
  }) async {
    // A failed migration must reach the startup failure screen. Exposing the
    // rolled-back database would let providers seed new default identities
    // while existing conversations still refer to the original assistants.
    await BusinessMigrationEngine(
      repository: repository,
      legacyPreferences: legacyPreferences,
    ).run();
    final preferences = BusinessPreferences(repository);
    if (loadPreferences) await preferences.load();
    return preferences;
  }
}
