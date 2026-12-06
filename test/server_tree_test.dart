import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/domain/server_tree.dart';

void main() {
  final Map<String, dynamic> fixture = <String, dynamic>{
    'serverName': 'Unit Fixture',
    'channels': <Map<String, dynamic>>[
      <String, dynamic>{'id': '1', 'name': 'Lobby', 'type': 'permanent'},
      <String, dynamic>{
        'id': '2',
        'name': 'Games',
        'type': 'semi_permanent',
        'userLimit': 64,
        'users': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'alice', 'talking': true},
          <String, dynamic>{'name': 'bob', 'inputMuted': true, 'away': true},
        ],
        'children': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': '2a',
            'name': 'Minecraft',
            'type': 'temporary'
          },
        ],
      },
      // A spacer is a real channel in the model, with its raw name intact.
      <String, dynamic>{
        'id': '3',
        'name': '[cSpacer0]community',
        'type': 'permanent'
      },
      <String, dynamic>{
        'id': '4',
        'name': 'Secrets',
        'type': 'permanent',
        'hasPassword': true,
      },
    ],
  };

  test('server name and array order are preserved verbatim', () {
    final ServerTree tree = ServerTreeParser.parse(fixture);
    expect(tree.serverName, 'Unit Fixture');
    expect(
      tree.roots.map((ChannelNode n) => n.id),
      <String>['1', '2', '3', '4'],
    );
  });

  test('channel properties parse: type, limit, password', () {
    final ServerTree tree = ServerTreeParser.parse(fixture);
    final ChannelNode games = tree.roots[1];
    expect(games.type, ChannelType.semiPermanent);
    expect(games.userLimit, 64);
    expect(games.hasPassword, isFalse);
    expect(tree.roots[3].hasPassword, isTrue);
    expect(tree.roots[3].userLimit, isNull);
  });

  test('users and their states parse', () {
    final ServerTree tree = ServerTreeParser.parse(fixture);
    final List<UserEntry> users = tree.roots[1].users;
    expect(users, hasLength(2));
    expect(users[0].talking, isTrue);
    expect(users[1].inputMuted, isTrue);
    expect(users[1].away, isTrue);
    expect(users[1].talking, isFalse);
  });

  test('nesting parses recursively and preserves child order', () {
    final ServerTree tree = ServerTreeParser.parse(fixture);
    final ChannelNode child = tree.roots[1].children.single;
    expect(child.id, '2a');
    expect(child.type, ChannelType.temporary);
  });

  test('spacers remain channels with raw server data', () {
    final ServerTree tree = ServerTreeParser.parse(fixture);
    final ChannelNode spacer = tree.roots[2];
    expect(spacer.isSpacer, isTrue);
    // Recognition is presentation-only: the model keeps everything intact.
    expect(spacer.name, '[cSpacer0]community');
    expect(spacer.type, ChannelType.permanent);
    expect(spacer.children, isEmpty);
  });

  test('unknown type strings do not invent facts', () {
    final ServerTree tree = ServerTreeParser.parse(<String, dynamic>{
      'serverName': 'x',
      'channels': <Map<String, dynamic>>[
        <String, dynamic>{'id': '9', 'name': 'Mystery', 'type': 'whatever'},
      ],
    });
    expect(tree.roots.single.type, ChannelType.unknown);
  });
}
