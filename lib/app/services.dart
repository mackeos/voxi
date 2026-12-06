import 'package:flutter/material.dart';
import 'package:voxi/persistence/stores.dart';
import 'package:voxi/session/identity_store.dart';
import 'package:voxi/session/session_controller.dart';

import '../persistence/schema.dart';

/// What every screen needs: the database, the settings, the identity and the
/// connection. The interface asks these for changes and watches them.
class AppServices {
  AppServices({
    required this.database,
    required this.preferences,
    required this.identities,
    required this.sessions,
  });

  final AppDatabase database;
  final PreferenceStore preferences;
  final IdentityStore identities;
  final SessionController sessions;

  /// The services of the app, with its database in its private directory.
  static Future<AppServices> open() async {
    final AppDatabase database = await openAppDatabase();
    final AppServices services = AppServices.withDatabase(database);
    await services.preferences.load();
    return services;
  }

  /// The services over an existing [database], for tests and previews.
  factory AppServices.withDatabase(AppDatabase database) {
    final PreferenceStore preferences = PreferenceStore(database);
    final IdentityStore identities = IdentityStore();
    return AppServices(
      database: database,
      preferences: preferences,
      identities: identities,
      sessions: SessionController(
        identities: identities,
        onConnected: (profile) => markConnected(database, profile.id),
      ),
    );
  }

  /// The services over a database that is never written to disk.
  factory AppServices.inMemory() => AppServices.withDatabase(memoryDatabase());

  /// The nickname a new profile is given.
  String get defaultNickname {
    final String saved = preferences.get('nickname').trim();
    return saved.isEmpty ? 'voxi-user' : saved;
  }

  /// Whether the interface follows the system's dark mode or stays in one.
  ThemeMode get themeMode => switch (preferences.get('themeMode', 'system')) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      };

  Future<void> setThemeMode(ThemeMode mode) =>
      preferences.set('themeMode', mode.name);

  Future<void> close() async {
    sessions.dispose();
    await database.close();
  }
}
