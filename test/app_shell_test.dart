import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';
import 'package:voxi/app/services.dart';
import 'package:voxi/app/voxi_app.dart';
import 'package:voxi/design/status.dart';
import 'package:voxi/persistence/schema.dart';
import 'package:voxi/persistence/stores.dart';
import 'package:voxi/presentation/settings/settings_screen.dart';
import 'package:voxi/presentation/workspace/channel_tree_view.dart';
import 'package:voxi/presentation/workspace/workspace_screen.dart';
import 'package:voxi/session/identity_store.dart';
import 'package:voxi/session/session_controller.dart';

import 'support/stand_in.dart';

/// The whole app over a database that is never written to disk, with its
/// connections opened through a stand-in instead of the network.
Future<AppServices> startApp(WidgetTester tester, StandInOpener opener) async {
  // The asset bundle does not answer under the test's fake time: the sample
  // trees are read from disk instead.
  loadFixtureText =
      (String asset) async => File('assets/fixtures/$asset').readAsStringSync();
  addTearDown(() => loadFixtureText = loadFixtureFromAssets);
  final AppDatabase database = memoryDatabase();
  final IdentityStore identities = IdentityStore();
  final AppServices services = AppServices(
    database: database,
    preferences: PreferenceStore(database),
    identities: identities,
    sessions: SessionController(
      identities: identities,
      onConnected: (ServerProfile profile) =>
          markConnected(database, profile.id),
      open: opener.open,
    ),
  );
  // Kept for the shutdown at the end of the test (see [shellTest]).
  _app = services;
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(VoxiApp(services: services));
  await tester.pumpAndSettle();
  return services;
}

Finder inNavigation(String text) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(text),
    );

Future<void> openArea(WidgetTester tester, String label) async {
  await tester.tap(inNavigation(label));
  await tester.pumpAndSettle();
}

Finder statusChip(HonestStatus status) =>
    find.byKey(ValueKey<HonestStatus>(status));

/// A text as drawn, whatever its case: section titles are drawn in capitals.
Finder textSaying(String text) => find.byWidgetPredicate(
      (Widget widget) =>
          widget is Text && (widget.data ?? '').toLowerCase() == text,
    );

Finder get settingsScrollable => find
    .descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Scrollable),
    )
    .first;

Finder get treeScrollable => find.descendant(
      of: find.byType(ChannelTreeView),
      matching: find.byType(Scrollable),
    );

/// Scrolls the tree until the row with this text exists and is on screen.
Future<void> showRow(WidgetTester tester, String text,
    {double step = 300}) async {
  await tester.scrollUntilVisible(find.text(text), step,
      scrollable: treeScrollable);
  await tester.pumpAndSettle();
}

/// Lets an attempt that has started finish, without waiting on the turning
/// ring of a step that is under way.
Future<void> letTheAttemptFinish(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump();
  await tester.pumpAndSettle();
}

/// The services of the app the running test started; [shellTest] shuts them
/// down once the test body is over.
AppServices? _app;

/// Unmounts the app and closes its services inside the test's own fake time.
/// Drift keeps a cache timer alive for a while after a stream query stops
/// being listened to, and only a proper close removes it; the close runs
/// while the pumps of the body still work, so no timer outlives the test.
Future<void> shutDownApp(WidgetTester tester, AppServices services) async {
  await tester.pumpWidget(const SizedBox.shrink());
  services.sessions.dispose();
  final Future<void> closing = services.database.close();
  // Advance the fake clock: drift's cache timers fire, the close finishes.
  await tester.pump(const Duration(seconds: 5));
  await tester.pump(const Duration(seconds: 5));
  await closing;
}

/// A whole-app test that always shuts the app down before it ends. The
/// shutdown runs in the body, not in a tearDown: the pending-timer check
/// runs between the body and the tearDowns, and the runner's own unmount
/// would then leave drift's closing timers pending.
void shellTest(String description, Future<void> Function(WidgetTester) body) {
  testWidgets(description, (WidgetTester tester) async {
    await body(tester);
    await shutDownApp(tester, _app!);
  });
}

/// Closes an open sheet by tapping beside it.
Future<void> closeSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(5, 300));
  await tester.pumpAndSettle();
}

void main() {
  shellTest('three areas, the workspace first, and no tab for identities',
      (WidgetTester tester) async {
    await startApp(tester, StandInOpener());

    expect(find.byType(NavigationBar), findsOneWidget);
    for (final String label in <String>[
      'Connections',
      'Workspace',
      'Settings'
    ]) {
      expect(inNavigation(label), findsOneWidget);
    }
    // The identity is part of the settings, not a top-level area.
    expect(find.text('Identities'), findsNothing);

    // Not connected: the workspace shows sample data and says so.
    expect(statusChip(HonestStatus.mocked), findsOneWidget);
    expect(find.textContaining('Not connected.'), findsOneWidget);
    expect(find.text('📡 Lobby'), findsOneWidget);

    await openArea(tester, 'Connections');
    expect(find.text('No servers yet'), findsOneWidget);
    expect(statusChip(HonestStatus.partiallyImplemented), findsOneWidget);

    await openArea(tester, 'Settings');
    expect(textSaying('identity'), findsWidgets);
    expect(find.text('Security level 0'), findsOneWidget);
    // The rest of the settings is below the fold: the list builds lazily.
    await tester.scrollUntilVisible(find.text('Switch channels'), 300,
        scrollable: settingsScrollable);
    expect(find.text('Switch channels'), findsOneWidget);
    expect(find.text('Voice'), findsOneWidget);
    expect(statusChip(HonestStatus.placeholder), findsWidgets);
  });

  shellTest('a server is added, and connecting to it shows its tree',
      (WidgetTester tester) async {
    // The server lets the client in only when the test says so, so that the
    // steps in between can be looked at.
    final Completer<ServerView> joining = Completer<ServerView>();
    final StandInOpener opener = StandInOpener(onConnect: () => joining.future);
    await startApp(tester, opener);
    await openArea(tester, 'Connections');

    // The form asks for what a profile needs.
    await tester.tap(find.widgetWithText(FilledButton, 'Add a server'));
    await tester.pumpAndSettle();
    Finder save() => find.widgetWithText(FilledButton, 'Add server');
    await tester.ensureVisible(save());
    await tester.tap(save());
    await tester.pumpAndSettle();
    expect(find.text('Give this server a name.'), findsOneWidget);
    expect(find.text('Enter the address of the server.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'Fixture');
    await tester.enterText(find.byType(TextFormField).at(1), 'example.invalid');
    await tester.ensureVisible(save());
    await tester.tap(save());
    await tester.pumpAndSettle();

    // The saved server is listed with what will be used to join it.
    expect(find.text('Fixture'), findsOneWidget);
    expect(find.text('example.invalid:9987'), findsOneWidget);
    expect(find.textContaining('as voxi-user'), findsOneWidget);
    expect(find.textContaining('not connected yet'), findsOneWidget);

    // Connecting moves to the workspace, where the steps are followed.
    await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Connecting to Fixture'), findsOneWidget);
    expect(find.text('Contacting the server'), findsOneWidget);
    expect(find.text('Securing the connection'), findsOneWidget);

    joining.complete(standInView());
    await letTheAttemptFinish(tester);

    // The live tree, with what the server says about itself.
    expect(find.text('Stand-in Server'), findsOneWidget);
    expect(find.textContaining('1.5.6'), findsOneWidget);
    expect(find.textContaining('1 online'), findsOneWidget);
    expect(find.text('Lobby'), findsOneWidget);
    expect(find.text('Games'), findsOneWidget);
    expect(find.text('Tester'), findsOneWidget);
    expect(find.text('you'), findsOneWidget);
    expect(find.textContaining('Read-only:'), findsOneWidget);
    expect(statusChip(HonestStatus.mocked), findsNothing);
    expect(statusChip(HonestStatus.partiallyImplemented), findsOneWidget);

    // The server was asked for the others as well.
    expect(opener.connections.single.calls, <String>['connect', 'refresh']);

    // Its card says so.
    await openArea(tester, 'Connections');
    expect(find.textContaining('connected now'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Browse'), findsOneWidget);

    // Leaving the server goes through the menu of the workspace.
    await openArea(tester, 'Workspace');
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not connected.'), findsOneWidget);
    expect(opener.connections.single.calls,
        <String>['connect', 'refresh', 'disconnect']);
  });

  shellTest(
      'a server that cannot be reached is explained, and can be tried again',
      (WidgetTester tester) async {
    final StandInOpener opener = StandInOpener()..unreachable = true;
    final AppServices services = await startApp(tester, opener);
    await saveProfile(
      services.database,
      name: 'Fixture',
      host: 'example.invalid',
      port: 9987,
      nickname: 'Tester',
    );
    await openArea(tester, 'Connections');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
    await letTheAttemptFinish(tester);

    expect(find.text('Could not connect to Fixture'), findsOneWidget);
    expect(
      find.text('The server could not be reached: Connection refused'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Choose another server'), findsOneWidget);

    // The reason stays with the server's card too.
    await openArea(tester, 'Connections');
    expect(
      find.text('The server could not be reached: Connection refused'),
      findsOneWidget,
    );

    // Once the server can be reached, the same button succeeds.
    await openArea(tester, 'Workspace');
    opener.unreachable = false;
    await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
    await letTheAttemptFinish(tester);
    debugPrint(
      'calls=${opener.connections.isEmpty ? '-' : opener.connections.last.calls.join(',')} '
      'texts=${find.bySubtype<Text>().evaluate().map((Element e) => (e.widget as Text).data ?? '').take(24).join(' | ')}',
    );
    expect(find.text('Stand-in Server'), findsOneWidget);
    expect(opener.connections, hasLength(1));
  });

  shellTest('the theme and the connection log follow the settings',
      (WidgetTester tester) async {
    final AppServices services = await startApp(tester, StandInOpener());
    Brightness brightness() =>
        Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
    expect(brightness(), Brightness.light);

    await openArea(tester, 'Settings');
    await tester.scrollUntilVisible(find.text('Dark'), 300,
        scrollable: settingsScrollable);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    expect(services.preferences.get('themeMode'), 'dark');

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    expect(services.preferences.get('themeMode'), 'light');

    expect(services.sessions.keepLog, isFalse);
    await tester.scrollUntilVisible(find.byType(Switch), 300,
        scrollable: settingsScrollable);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(services.sessions.keepLog, isTrue);
    expect(find.textContaining('under its menu'), findsOneWidget);
  });

  shellTest('a channel and a person each open a sheet with what is known',
      (WidgetTester tester) async {
    await startApp(tester, StandInOpener());

    await showRow(tester, '💬 Chat Room');
    await tester.tap(find.text('💬 Chat Room'));
    await tester.pumpAndSettle();
    expect(find.text('Permanent channel'), findsOneWidget);
    expect(find.text('Lena'), findsWidgets);
    await closeSheet(tester);
    expect(find.text('Permanent channel'), findsNothing);

    await showRow(tester, 'Nova Admin', step: -300);
    await tester.tap(find.text('Nova Admin'));
    await tester.pumpAndSettle();
    // The sheet names the person and what the server says about them.
    expect(find.textContaining('Channel group'), findsWidgets);
    await closeSheet(tester);
    expect(find.textContaining('Channel group'), findsNothing);
  });
}
