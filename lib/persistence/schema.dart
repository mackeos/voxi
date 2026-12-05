// Schema v1 (approved M0 scope): server profiles, bookmarks, display
// preferences and identity metadata.
//
// Identity PRIVATE keys never touch SQL — they live in the Android Keystore.
// IdentityMetadata stores public metadata only (uid, nickname, security
// level). Server passwords, if a user saves them, will use the same
// Keystore-backed path, never plaintext rows.

import 'package:drift/drift.dart';

part 'schema.g.dart';

@DataClassName('ServerProfile')
class ServerProfiles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get host => text()();
  IntColumn get port => integer()();
  TextColumn get nickname => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  DateTimeColumn get lastConnectedAt => dateTime().nullable()();
}

@DataClassName('Bookmark')
class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get label => text()();
  TextColumn get host => text()();
  IntColumn get port => integer()();
  TextColumn get channelPath => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('DisplayPreference')
class DisplayPreferences extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => <Column>{key};
}

@DataClassName('IdentityMetadataRow')
class IdentityMetadata extends Table {
  TextColumn get uid => text()();
  TextColumn get nickname => text()();
  IntColumn get securityLevel => integer()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => <Column>{uid};
}

@DriftDatabase(
  tables: [ServerProfiles, Bookmarks, DisplayPreferences, IdentityMetadata],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 1;
}
