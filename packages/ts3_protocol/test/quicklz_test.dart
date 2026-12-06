/// QuickLZ level 1 decompression on blocks made by the original C
/// compressor, and on what the reference client makes of a stored block.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'support/vectors.dart';

void main() {
  final blocks = vectors('quicklz_vectors') as List;

  group('blocks compressed by QuickLZ 1.5.0', () {
    for (final block in blocks.cast<Map<String, Object?>>()) {
      final name = block['name'] as String;
      final plain = hex(block['plainHex'] as String);
      final data = hex(block['blockHex'] as String);

      test('$name: reads back to the original', () {
        expect(utf8.decode(quickLzDecompress(data), allowMalformed: true),
            utf8.decode(plain, allowMalformed: true));
      });

      test('$name: its header is as the vectors say', () {
        expect(data[0] & 0x01 != 0, block['compressed']);
        expect(data[0] & 0x02 != 0, block['longHeader']);
        // The level is 1 and bit 6 is always set.
        expect((data[0] >> 2) & 0x03, 1);
        expect(data[0] & 0x40, 0x40);
      });
    }

    test('fifty blocks were read', () {
      expect(blocks.length, 50);
      // Forty of them end at every alignment of the control words.
      final alignments = blocks.where(
        (dynamic b) => (b['name'] as String).startsWith('one word 2'),
      );
      expect(alignments.length, 40);
    });

    test('a block that could not be compressed is stored as it is', () {
      final block = blocks.firstWhere(
        (b) => (b as Map<String, Object?>)['compressed'] == false,
      ) as Map<String, Object?>;
      final data = hex(block['blockHex'] as String);
      // The stored bytes follow the nine-byte header unchanged.
      expect(hexOf(data.sublist(9)), block['plainHex']);
    });
  });

  group('malformed blocks', () {
    final compressed = blocks.firstWhere(
      (b) => (b as Map<String, Object?>)['compressed'] == true,
    ) as Map<String, Object?>;

    test('a block of fewer than three bytes', () {
      expect(() => quickLzDecompress(Uint8List(2)),
          throwsA(isA<QuickLzException>()));
      expect(() => quickLzDecompress(Uint8List(0)),
          throwsA(isA<QuickLzException>()));
    });

    test('a level other than one', () {
      expect(
        () => quickLzDecompress(Uint8List.fromList([0x48, 0, 0])),
        throwsA(isA<QuickLzException>()),
      );
    });

    test('a stored block shorter than it declares', () {
      expect(
        () => quickLzDecompress(Uint8List.fromList([0x04, 0x00, 0x10, 1])),
        throwsA(isA<QuickLzException>()),
      );
    });

    test('a size beyond the limit', () {
      final data = Uint8List.fromList(hex(compressed['blockHex'] as String));
      expect(data[1] & 0x02, 0x02);
      // The decompressed size is the big-endian number at offset 5.
      data.setAll(5, [0xff, 0xff, 0xff, 0xff]);
      expect(() => quickLzDecompress(data), throwsA(isA<QuickLzException>()));
    });

    test('a compressed block cut off', () {
      final data = Uint8List.fromList(hex(compressed['blockHex'] as String));
      for (final length in [9, 10, 12, data.length - 1]) {
        final cut = Uint8List.sublistView(data, 0, length);
        // Either the size check refuses it, or a read runs past the end.
        expect(() => quickLzDecompress(cut), throwsA(isA<QuickLzException>()),
            reason: '$length bytes');
      }
    });

    test('a back-reference before the start of the output', () {
      // A compressed long-header block of 20 bytes whose only control word
      // says "a match follows" and whose match names a table entry that was
      // never written.
      final data = Uint8List.fromList([
        0x47, // compressed, long header, level 1
        0x0a, 0x00, 0x00, 0x00, // compressed size
        0x14, 0x00, 0x00, 0x00, // decompressed size: 20
        0x01, 0x00, 0x00, 0x00, // control word: one match, then literals
        0x00, 0x00, // hash 0, length from the next byte
        0x05, // length 5 + 2
      ]);
      expect(() => quickLzDecompress(data), throwsA(isA<QuickLzException>()));
    });
  });

  group('stored blocks, as the reference reads them', () {
    final reference = vectors('reference_vectors');
    final stored = reference['quicklzStored'] as Map<String, Object?>;

    test('a short-header block', () {
      expect(
        utf8.decode(quickLzDecompress(hex(stored['short'] as String))),
        stored['expected'],
      );
      expect(stored['expected'], reference['quicklzReference']);
    });
  });
}
