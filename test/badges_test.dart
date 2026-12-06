import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/domain/badges.dart';

void main() {
  group('parseBadges', () {
    test('reads name=value entries in the server\'s order', () {
      expect(
        parseBadges('Overwolf=1'),
        const <ClientBadge>[ClientBadge(name: 'Overwolf', value: '1')],
      );
      expect(
        parseBadges('Overwolf=1,Partner=2'),
        const <ClientBadge>[
          ClientBadge(name: 'Overwolf', value: '1'),
          ClientBadge(name: 'Partner', value: '2'),
        ],
      );
    });

    test('an entry without a value is kept, with an empty one', () {
      expect(
        parseBadges('active'),
        const <ClientBadge>[ClientBadge(name: 'active', value: '')],
      );
    });

    test('an empty or malformed string gives no badges', () {
      expect(parseBadges(''), isEmpty);
      expect(parseBadges('=5'), isEmpty);
      expect(parseBadges(' , '), isEmpty);
    });

    test('the value keeps its text: nothing is rounded or reinterpreted', () {
      expect(parseBadges('Level=02').single.value, '02');
    });
  });

  group('ClientBadge.isOn', () {
    test('a badge is carried when its value is there and is not 0', () {
      // The shape seen on a live server: `Overwolf=0` on most clients.
      expect(const ClientBadge(name: 'Overwolf', value: '0').isOn, isFalse);
      expect(const ClientBadge(name: 'Overwolf', value: '').isOn, isFalse);
      expect(const ClientBadge(name: 'Overwolf', value: '1').isOn, isTrue);
      expect(const ClientBadge(name: 'Partner', value: '2').isOn, isTrue);
    });

    test('two badges with the same name and value are the same badge', () {
      const ClientBadge a = ClientBadge(name: 'Overwolf', value: '1');
      const ClientBadge b = ClientBadge(name: 'Overwolf', value: '1');
      expect(a, b);
      expect(a == const ClientBadge(name: 'Overwolf', value: '0'), isFalse);
      expect('$a', 'Overwolf=1');
    });
  });

  group('visibleBadges', () {
    test('leaves out what the client does not carry', () {
      final List<ClientBadge> shown =
          visibleBadges(parseBadges('Overwolf=0,Partner=1'));
      expect(shown.map((ClientBadge badge) => badge.name), <String>['Partner']);
      expect(visibleBadges(parseBadges('Overwolf=0')), isEmpty);
    });
  });
}
