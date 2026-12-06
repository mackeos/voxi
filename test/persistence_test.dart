import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/persistence/schema.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('schema version is 1 (approved M0 scope)', () {
    expect(db.schemaVersion, 1);
  });

  test('server profile round-trip', () async {
    final int id = await db.into(db.serverProfiles).insert(
          ServerProfilesCompanion.insert(
            name: 'Unit Fixture Server',
            host: 'example.invalid',
            port: 9987,
            nickname: 'mackeos-test',
          ),
        );
    final List<ServerProfile> rows = await db.select(db.serverProfiles).get();
    expect(rows, hasLength(1));
    expect(rows.single.id, id);
    expect(rows.single.name, 'Unit Fixture Server');
    expect(rows.single.host, 'example.invalid');
    expect(rows.single.port, 9987);
    expect(rows.single.nickname, 'mackeos-test');
    expect(rows.single.isDefault, isFalse); // default applied
    expect(rows.single.lastConnectedAt, isNull);
  });

  test('bookmark and display preference round-trip', () async {
    await db.into(db.bookmarks).insert(
          BookmarksCompanion.insert(
            label: 'Home',
            host: 'example.invalid',
            port: 9987,
          ),
        );
    await db.into(db.displayPreferences).insert(
          DisplayPreferencesCompanion.insert(key: 'themeMode', value: 'dark'),
        );
    final List<Bookmark> bookmarks = await db.select(db.bookmarks).get();
    final List<DisplayPreference> prefs =
        await db.select(db.displayPreferences).get();
    expect(bookmarks.single.label, 'Home');
    expect(bookmarks.single.createdAt, isNotNull);
    expect(prefs.single.key, 'themeMode');
    expect(prefs.single.value, 'dark');
  });

  test('identity metadata stores public info only (no keys in SQL)', () async {
    await db.into(db.identityMetadata).insert(
          IdentityMetadataCompanion.insert(
            uid: 'unit-fixture-uid',
            nickname: 'tester',
            securityLevel: 7,
          ),
        );
    final List<IdentityMetadataRow> rows =
        await db.select(db.identityMetadata).get();
    expect(rows.single.uid, 'unit-fixture-uid');
    expect(rows.single.securityLevel, 7);
    expect(rows.single.isDefault, isFalse);
    // There is deliberately no column anywhere in schema v1 that could hold
    // a private key; the generated table column list proves it. Drift maps
    // getter names to snake_case SQL column names.
    expect(
      db.identityMetadata.columnsByName.keys,
      <String>{'uid', 'nickname', 'security_level', 'is_default', 'created_at'},
    );
  });
}
