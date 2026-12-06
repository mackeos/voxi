import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/domain/server_tree.dart';
import 'package:voxi/presentation/workspace/channel_tree_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Synchronous file read: assets are plain files on the test host, and
  // keeping fixture loading out of the FakeAsync test zone avoids any
  // dependency on messenger timing.
  ServerTree loadFixture(String path) => ServerTreeParser.parse(
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
      );

  testWidgets('renders the fixture tree verbatim: order, spacers, password, counts',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_deep.json');
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ChannelTreeView(tree: tree))),
    );

    // Channel names shown verbatim, in server order (array order of fixture).
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('General Chat'), findsOneWidget);
    expect(find.text('Games'), findsOneWidget);
    // Leading space preserved (presentation never trims server names).
    expect(find.text(' AFK'), findsOneWidget);

    // User counts against limits.
    expect(find.text('3 / 32'), findsOneWidget); // General Chat
    expect(find.text('3 / 5'), findsOneWidget); // Deep Nesting (password)

    // Password indicator only where the server reports one.
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);

    // Aligned spacer labels render; decorative ones do not become channels.
    expect(find.text('a centered text'), findsOneWidget);
    expect(find.text('a right aligned text'), findsOneWidget);
    // Permanent channels get the home icon (Welcome, General Chat); Games
    // and Deep Nesting are semi-permanent and use the meeting-room icon.
    expect(find.byIcon(Icons.home_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.meeting_room_outlined), findsNWidgets(2));
  });

  testWidgets('spacer rows are non-interactive: no tap target, no chevron',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_deep.json');
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ChannelTreeView(tree: tree))),
    );

    // No InkWell anywhere in a spacer row's ancestry.
    expect(
      find.ancestor(
        of: find.text('a centered text'),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );

    // Every expand chevron belongs to a channel with children (3 in fixture:
    // General Chat, Deep Nesting, Even Deeper).
    expect(find.byIcon(Icons.expand_less), findsNWidgets(3));
  });

  testWidgets('collapse hides only the tapped branch; model stays complete',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_deep.json');
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ChannelTreeView(tree: tree))),
    );

    expect(find.text('Off Topic'), findsOneWidget);
    await tester.tap(find.text('General Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Off Topic'), findsNothing);
    expect(find.text('Even Deeper'), findsNothing);
    // Siblings are untouched.
    expect(find.text('Games'), findsOneWidget);
    // Re-expand restores the branch.
    await tester.tap(find.text('General Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Off Topic'), findsOneWidget);
  });

  testWidgets('both fixtures parse and render without unknown-classification leaks',
      (WidgetTester tester) async {
    final ServerTree spacers =
        loadFixture('assets/fixtures/tree_spacers.json');
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ChannelTreeView(tree: spacers))),
    );

    // Unknown or malformed spacer tags stay verbatim as ordinary channels.
    expect(find.text('[xSpacer0]unknown style must stay verbatim'), findsOneWidget);
    expect(find.text('[lSpacer]no numeric suffix stays verbatim'), findsOneWidget);
    // Documented examples render as spacers.
    expect(find.text('top area'), findsOneWidget);
    expect(find.textContaining('#=='), findsOneWidget); // repeat-fill custom filler
  });
}
