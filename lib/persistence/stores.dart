import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'schema.dart';

/// Opens the app's database in the app's private support directory.
///
/// Call it after the Flutter binding is initialized: finding that directory
/// goes through the platform.
Future<AppDatabase> openAppDatabase() async {
  final Directory support = await getApplicationSupportDirectory();
  final File file = File('${support.path}${Platform.pathSeparator}voxi.sqlite');
  return AppDatabase(NativeDatabase.createInBackground(file));
}

/// A database that lives in memory, for tests and for the preview.
AppDatabase memoryDatabase() => AppDatabase(NativeDatabase.memory());

/// The connection profiles, by name.
Future<List<ServerProfile>> loadProfiles(AppDatabase database) =>
    (database.select(database.serverProfiles)
          ..orderBy([(ServerProfiles p) => OrderingTerm.asc(p.name)]))
        .get();

/// Adds a profile, or changes the one with [id].
Future<ServerProfile> saveProfile(
  AppDatabase database, {
  int? id,
  required String name,
  required String host,
  required int port,
  required String nickname,
}) async {
  final entry = ServerProfilesCompanion.insert(
    name: name,
    host: host,
    port: port,
    nickname: nickname,
  );
  if (id == null) {
    final added = await database.into(database.serverProfiles).insert(entry);
    return (database.select(database.serverProfiles)
          ..where((ServerProfiles p) => p.id.equals(added)))
        .getSingle();
  }
  await (database.update(database.serverProfiles)
        ..where((ServerProfiles p) => p.id.equals(id)))
      .write(entry);
  return (database.select(database.serverProfiles)
        ..where((ServerProfiles p) => p.id.equals(id)))
      .getSingle();
}

Future<void> deleteProfile(AppDatabase database, int id) async {
  await (database.delete(database.serverProfiles)
        ..where((ServerProfiles p) => p.id.equals(id)))
      .go();
}

/// Notes that a connection to the profile was made.
Future<void> markConnected(AppDatabase database, int id) async {
  await (database.update(database.serverProfiles)
        ..where((ServerProfiles p) => p.id.equals(id)))
      .write(ServerProfilesCompanion(lastConnectedAt: Value(DateTime.now())));
}

/// Key-value settings, kept in the `display_preferences` table.
class PreferenceStore extends ChangeNotifier {
  PreferenceStore(this._database);

  final AppDatabase _database;
  final Map<String, String> _values = <String, String>{};
  bool _loaded = false;

  /// Reads the stored values once.
  Future<void> load() async {
    if (_loaded) return;
    for (final row
        in await (_database.select(_database.displayPreferences)).get()) {
      _values[row.key] = row.value;
    }
    _loaded = true;
  }

  /// The value under [key], or [fallback].
  String get(String key, [String fallback = '']) => _values[key] ?? fallback;

  Future<void> set(String key, String value) async {
    if (_values[key] == value) return;
    _values[key] = value;
    await _database.into(_database.displayPreferences).insertOnConflictUpdate(
          DisplayPreferencesCompanion.insert(key: key, value: value),
        );
    notifyListeners();
  }
}
