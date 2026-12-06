/// The byte helpers the protocol layer is written with.
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'support/vectors.dart';

void main() {
  group('hexadecimal', () {
    test('round-trips', () {
      const text = '00ff10a5';
      expect(toHex(fromHex(text)), text);
      expect(toHex(const []), '');
    });

    test('accepts upper and lower case digits', () {
      expect(hexOf(hex('FaCe')), 'face');
    });

    test('refuses an odd length and digits that are not', () {
      expect(() => fromHex('abc'), throwsA(isA<ArgumentError>()));
      expect(() => fromHex('zz'), throwsA(isA<FormatException>()));
    });
  });

  group('integers', () {
    final bytes = Uint8List.fromList([0x12, 0x34, 0x56, 0x78, 0x9a]);

    test('big-endian and little-endian readers', () {
      expect(be16(bytes), 0x1234);
      expect(be32(bytes), 0x12345678);
      expect(le32(bytes), 0x78563412);
      expect(be32(bytes, 1), 0x3456789a);
      expect(le32(bytes, 1), 0x9a785634);
    });

    test('big-endian writers', () {
      final out = Uint8List(6);
      setBe32(out, 0, 0xdeadbeef);
      setBe16(out, 4, 0xcafe);
      expect(hexOf(out), 'deadbeefcafe');
      expect(hexOf(u32Bytes(1)), '00000001');
      expect(hexOf(u16Bytes(300)), '012c');
    });

    test('a value is cut to the width of its field', () {
      expect(hexOf(u32Bytes(0x100000002)), '00000002');
      expect(hexOf(u16Bytes(0x10003)), '0003');
    });
  });

  group('big integers', () {
    test('big-endian and little-endian, padded to a width', () {
      expect(bigIntFromBytes([1, 0, 0, 0]), BigInt.from(16777216));
      expect(bigIntFromBytes([0, 1, 0, 0]), BigInt.from(65536));
      expect(bigIntFromBytesLe([1, 0, 0, 0]), BigInt.one);
      expect(hexOf(bigIntToBytes(BigInt.from(0x1234), 4)), '00001234');
      expect(hexOf(bigIntToBytesLe(BigInt.from(0x1234), 4)), '34120000');
      expect(hexOf(bigIntToBytes(BigInt.one, 32)), '${'00' * 31}01');
    });

    test('a number wider than its buffer keeps its low bytes', () {
      expect(hexOf(bigIntToBytes(BigInt.from(0x100000002), 4)), '00000002');
      expect(hexOf(bigIntToBytesLe(BigInt.from(0x100000002), 2)), '0200');
      expect(hexOf(bigIntToBytes(BigInt.one << 256, 32)), '00' * 32);
    });

    test('a 256-bit number round-trips both ways', () {
      final value = BigInt.parse('123456789012345678901234567890') << 128 |
          BigInt.from(
            0xabcdef,
          );
      expect(value.bitLength, lessThanOrEqualTo(256));
      expect(bigIntFromBytes(bigIntToBytes(value, 32)), value);
      expect(bigIntFromBytesLe(bigIntToBytesLe(value, 32)), value);
    });
  });

  group('bytes', () {
    test('are copied out of other lists', () {
      expect(hexOf(bytesOf([1, 2])), '0102');
      expect(
          hexOf(concatBytes([
            [1],
            [2, 3],
            []
          ])),
          '010203');
      expect(hexOf(sliceBytes([9, 1, 2, 9], 1, 3)), '0102');
      expect(hexOf(sliceBytes([9, 1, 2], 1)), '0102');
    });

    test('base64 round-trips', () {
      expect(decodeBase64(encodeBase64([0, 1, 2, 250])), [0, 1, 2, 250]);
      expect(encodeBase64(const []), '');
      expect(encodeBase64(utf8Bytes('hello')), 'aGVsbG8=');
    });
  });

  group('packet headers', () {
    test('a type byte is split into its type and its flags', () {
      expect(packetTypeOf(0x82), PacketTypes.command);
      expect(packetFlagsOf(0x82), PacketFlags.unencrypted);
      expect(packetFlagsOf(0x02), 0);
      expect(packetTypeOf(0x48), PacketTypes.init1);
      expect(PacketTypes.command, isNot(PacketTypes.voice));
    });
  });
}
