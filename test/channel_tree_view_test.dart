import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/design/tokens.dart';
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

  /// Shows [tree] on a tall phone-shaped surface with the app's dark theme.
  /// The list builds only the rows that fit, so a tall surface shows all.
  Future<void> showTree(
    WidgetTester tester,
    ServerTree tree, {
    String filter = '',
    String? bringIntoView,
    void Function(ChannelNode node)? onChannelTap,
    void Function(UserEntry user)? onUserTap,
  }) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: voxiDarkTheme(),
        home: Scaffold(
          body: ChannelTreeView(
            tree: tree,
            filter: filter,
            bringIntoView: bringIntoView,
            onChannelTap: onChannelTap,
            onUserTap: onUserTap,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The expand control in the row of the channel with this [id].
  Finder chevronOf(String id) => find.descendant(
        of: find.byKey(ValueKey<String>('channel-$id')),
        matching: find.byIcon(Icons.expand_more_rounded),
      );

  testWidgets(
      'renders the fixture tree verbatim: order, spacers, password, counts',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_deep.json');
    await showTree(tester, tree);

    // Channel names shown verbatim, in server order (array order of fixture).
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('General Chat'), findsOneWidget);
    expect(find.text('Games'), findsOneWidget);
    // Leading space preserved (presentation never trims server names).
    expect(find.text(' AFK'), findsOneWidget);

    // User counts against limits.
    expect(find.text('3 / 32'), findsOneWidget); // General Chat
    expect(find.text('3 / 5'), findsOneWidget); // Deep Nesting (password)

    // The password mark only where the server reports one.
    expect(find.byIcon(Icons.key_rounded), findsOneWidget);

    // Aligned spacer labels render; decorative ones do not become channels.
    expect(find.text('a centered text'), findsOneWidget);
    expect(find.text('a right aligned text'), findsOneWidget);
    expect(find.textContaining('[cSpacer0]'), findsNothing);

    // The type of each channel: two permanent, two semi-permanent, four
    // temporary. Spacers are drawn as spacers and carry no type glyph.
    expect(find.byIcon(Icons.push_pin_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.push_pin_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.history_toggle_off_rounded), findsNWidgets(4));

    // Users sit under their channel, in the server's order.
    expect(find.text('alice'), findsOneWidget);
    final double general = tester.getTopLeft(find.text('General Chat')).dy;
    final double alice = tester.getTopLeft(find.text('alice')).dy;
    final double offTopic = tester.getTopLeft(find.text('Off Topic')).dy;
    expect(general, lessThan(alice));
    expect(alice, lessThan(offTopic));
  });

  testWidgets('spacer rows are non-interactive: no tap target, no chevron',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_deep.json');
    await showTree(tester, tree);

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
    expect(find.byIcon(Icons.expand_more_rounded), findsNWidgets(3));
    expect(chevronOf('c2'), findsOneWidget);
    expect(chevronOf('c2b1'), findsOneWidget);
    expect(chevronOf('c4'), findsNothing);
  });

  testWidgets('collapse hides only the tapped branch; model stays complete',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_deep.json');
    await showTree(tester, tree);

    expect(find.text('Off Topic'), findsOneWidget);
    await tester.tap(chevronOf('c2'));
    await tester.pumpAndSettle();
    expect(find.text('Off Topic'), findsNothing);
    expect(find.text('Even Deeper'), findsNothing);
    // The people of the collapsed channel go with it.
    expect(find.text('alice'), findsNothing);
    // Siblings are untouched.
    expect(find.text('Games'), findsOneWidget);
    // Re-expand restores the branch.
    await tester.tap(chevronOf('c2'));
    await tester.pumpAndSettle();
    expect(find.text('Off Topic'), findsOneWidget);
    expect(find.text('alice'), findsOneWidget);
    // The model was never changed.
    expect(tree.roots[3].children, hasLength(2));
  });

  testWidgets('a channel row reports its node when tapped',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_deep.json');
    final List<String> tapped = <String>[];
    await showTree(tester, tree,
        onChannelTap: (ChannelNode node) => tapped.add(node.name));
    await tester.tap(find.text('Games'));
    expect(tapped, <String>['Games']);
  });

  testWidgets(
      'every spacer style a server uses is recognised; unknown tags stay channels',
      (WidgetTester tester) async {
    final ServerTree spacers = loadFixture('assets/fixtures/tree_spacers.json');
    await showTree(tester, spacers);

    // Unknown or malformed spacer tags stay verbatim as ordinary channels.
    expect(find.text('[xSpacer0]unknown style must stay verbatim'),
        findsOneWidget);
    // Tags without a number, or without a letter, are spacers as well: their
    // label is drawn and the tag is gone.
    expect(find.text('left aligned without a number'), findsOneWidget);
    expect(find.text('no letter means left aligned'), findsOneWidget);
    expect(find.textContaining('Spacer]'), findsNothing);
    expect(find.textContaining('[spacer3]'), findsNothing);
    // Documented examples render as spacers.
    expect(find.text('top area'), findsOneWidget);
    expect(find.textContaining('#=='),
        findsOneWidget); // repeat-fill custom filler
    expect(find.textContaining('-='), findsOneWidget);
    expect(chevronOf('l'), findsNothing);
  });

  testWidgets('users carry their group tags, their badges and their state',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_variety.json');
    await showTree(tester, tree);

    // This client is marked with a tag that says so (the sample person is
    // called "you" as well, which makes two texts).
    expect(find.text('you'), findsNWidgets(2));
    // A badge is shown only where its value is not 0: two people carry one.
    expect(find.byIcon(Icons.shield_rounded), findsNWidgets(2));
    // Three server groups are shown, the rest are counted.
    expect(find.text('+3'), findsOneWidget); // Nova Admin: six groups
    // States are drawn as icons.
    expect(find.byIcon(Icons.mic_off_rounded), findsOneWidget); // quietguest
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    expect(find.byIcon(Icons.bedtime_outlined), findsNWidgets(2)); // away
    expect(find.byIcon(Icons.fiber_manual_record_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.stars_rounded), findsOneWidget);
    expect(find.byIcon(Icons.campaign_rounded), findsOneWidget);
    expect(find.byIcon(Icons.voice_over_off_outlined), findsOneWidget);
  });

  testWidgets(
      'a filter keeps matching channels and their parents, and drops spacers',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_deep.json');
    await showTree(tester, tree, filter: 'off');

    expect(find.text('Off Topic'), findsOneWidget);
    expect(
        find.text('General Chat'), findsOneWidget); // the parent, for context
    expect(find.text('Games'), findsNothing);
    expect(find.text('a centered text'), findsNothing);
    // A channel is found by the name of someone in it.
    await showTree(tester, tree, filter: 'hana');
    expect(find.text('Leaf Channel'), findsOneWidget);
    expect(find.text('hana'), findsOneWidget);
    expect(find.text('Games'), findsNothing);
  });

  testWidgets('the channel asked for is brought into view on a small screen',
      (WidgetTester tester) async {
    final ServerTree tree = loadFixture('assets/fixtures/tree_variety.json');
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: voxiDarkTheme(),
        home: Scaffold(body: ChannelTreeView(tree: tree, bringIntoView: '9')),
      ),
    );
    await tester.pumpAndSettle();

    final Offset away = tester.getTopLeft(find.text('——> Away'));
    expect(away.dy, greaterThanOrEqualTo(0));
    expect(away.dy, lessThan(700));
  });

  testWidgets('helpers: type names, durations and flags',
      (WidgetTester tester) async {
    expect(typeName(ChannelType.permanent), 'Permanent channel');
    expect(typeName(ChannelType.semiPermanent), 'Semi-permanent channel');
    expect(typeName(ChannelType.temporary), 'Temporary channel');
    expect(typeName(ChannelType.unknown), 'Channel of unknown type');
    expect(formatDuration(45000), '45 s');
    expect(formatDuration(12 * 60000), '12 min');
    expect(formatDuration(3 * 60 * 60000), '3 h');
    expect(flagEmoji('DE'), '🇩🇪');
    expect(flagEmoji('de'), '🇩🇪');
    expect(flagEmoji(''), isEmpty);
    expect(flagEmoji('DEU'), isEmpty);
    expect(flagEmoji('D1'), isEmpty);
  });
}
