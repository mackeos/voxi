/// The window over packet ids, which wrap after 65535.
library;

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

void main() {
  group('a window that has not wrapped', () {
    late GenerationWindow window;

    setUp(() {
      window = GenerationWindow(65536, 1024)..syncTo(100);
    });

    test('holds the base and the ids ahead of it', () {
      expect(window.contains(100), isTrue);
      expect(window.contains(1123), isTrue);
      expect(window.contains(1124), isFalse);
      expect(window.contains(99), isFalse);
    });

    test('places an id relative to the base', () {
      expect(window.indexOf(100), 0);
      expect(window.indexOf(500), 400);
      expect(window.indexOf(99), -1);
      expect(window.isOld(99), isTrue);
      expect(window.isFuture(1124), isTrue);
    });

    test('moves on by a number of ids', () {
      window.advance(10);
      expect(window.indexOf(100), -10);
      expect(window.indexOf(110), 0);
      expect(window.generation, 0);
    });

    test('does not move backwards', () {
      window.advance(-5);
      expect(window.indexOf(100), 0);
    });

    test('moves past a packet only when it is current', () {
      window.advanceAfter(105);
      expect(window.indexOf(105), -1);
      expect(window.indexOf(106), 0);
      window.advanceAfter(3);
      expect(window.indexOf(106), 0);
    });

    test('moves onto an id, also when that is behind', () {
      window.syncTo(90);
      expect(window.indexOf(90), 0);
      expect(window.indexOf(100), 10);
    });

    test('moves just past an id', () {
      window.advanceToExcluded(200);
      expect(window.indexOf(200), -1);
      expect(window.indexOf(201), 0);
    });

    test('the generation of an id is the window\'s', () {
      expect(window.generationOf(500), 0);
      expect(window.generationOf(90), 0);
    });
  });

  group('a window at the end of the id space', () {
    late GenerationWindow window;

    setUp(() {
      window = GenerationWindow(65536, 1024)..syncTo(65530);
    });

    test('the ids past the end belong to the next pass', () {
      expect(window.contains(65530), isTrue);
      expect(window.contains(65535), isTrue);
      expect(window.contains(0), isTrue);
      expect(window.contains(1017), isTrue);
      expect(window.contains(1018), isFalse);
    });

    test('an id past the end is placed ahead of the base', () {
      expect(window.indexOf(65535), 5);
      expect(window.indexOf(0), 6);
      expect(window.indexOf(500), 506);
      expect(window.indexOf(65529), -1);
    });

    test('an id past the end is of the next generation', () {
      expect(window.generationOf(0), 1);
      expect(window.generationOf(65530), 0);
    });

    test('crossing the end starts the next generation', () {
      window.advanceAfter(0);
      expect(window.generation, 1);
      expect(window.indexOf(65535), -2);
      expect(window.indexOf(0), -1);
      expect(window.indexOf(1), 0);
    });

    test('a packet of the pass before counts as old, not as far ahead', () {
      window.advanceAfter(0);
      expect(window.isOld(65500), isTrue);
      expect(window.isFuture(65500), isFalse);
      expect(window.indexOf(65500), -37);
      expect(window.generationOf(65500), 0);
      expect(window.generationOf(1), 1);
      expect(window.generationOf(900), 1);
    });

    test('moving on by many passes counts them', () {
      window.advance(3 * 65536 + 10);
      expect(window.generation, 4);
      expect(window.indexOf(4), 0);
      expect(window.indexOf(65530), -10);
    });

    test('the generation stops at its largest value', () {
      final narrow = GenerationWindow(16, 4)..syncTo(15);
      narrow.advance(16 * 4);
      expect(narrow.generation, 4);
      // Just below the limit, then past it.
      narrow.advance(16 * 0xfffffffb);
      expect(narrow.generation, 0xffffffff);
      narrow.advance(16 * 10);
      expect(narrow.generation, 0xffffffff);
    });
  });

  group('a window of another size', () {
    test('the window may cover the whole id space', () {
      final window = GenerationWindow(256, 256)..syncTo(200);
      for (var id = 0; id < 256; id++) {
        expect(window.contains(id), isTrue, reason: '$id');
      }
      expect(window.indexOf(199), 255);
      expect(window.indexOf(200), 0);
    });
  });
}
