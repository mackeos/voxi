/// AES-128-EAX against what other implementations produce for the same
/// input, and the CMAC it is built on against RFC 4493.
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'support/vectors.dart';

void main() {
  group('AES-CMAC, RFC 4493 section 4', () {
    // The key, the message and the four results are printed in the RFC.
    const key = '2b7e151628aed2a6abf7158809cf4f3c';
    const message = '6bc1bee22e409f96e93d7e117393172a'
        'ae2d8a571e03ac9c9eb76fac45af8e51'
        '30c81c46a35ce411e5fbc1191a0a52ef'
        'f69f2445df4f9b17ad2b417be66c3710';
    const cases = [
      (0, 'bb1d6929e95937287fa37d129b756746'),
      (16, '070a16b46b4d4144f79bdd9dd04a287c'),
      (40, 'dfa66747de9ae63030ca32611497c827'),
      (64, '51f0bebf7e3b9d92fc49741779363cfe'),
    ];

    final aes = Aes128(hex(key));
    final bytes = hex(message);

    test('encrypts a zero block as the RFC says', () {
      expect(
        hexOf(aes.encryptBlock(Uint8List(16))),
        '7df76b0c1ab899b33e42f047b91b546f',
      );
    });

    for (final (length, expected) in cases) {
      test('authenticates a message of $length bytes', () {
        expect(hexOf(aesCmac(aes, bytes.sublist(0, length))), expected);
      });
    }

    test('a changed byte changes the tag', () {
      final changed = Uint8List.fromList(bytes.sublist(0, 40));
      changed[39] ^= 1;
      expect(hexOf(aesCmac(aes, changed)),
          isNot('dfa66747de9ae63030ca32611497c827'));
    });
  });

  group('EAX, the reference client', () {
    final cases = vectors('reference_vectors')['eax'] as List;

    for (var index = 0; index < cases.length; index++) {
      final vector = cases[index] as Map<String, Object?>;
      final key = hex(vector['key'] as String);
      final nonce = hex(vector['nonce'] as String);
      final header = hex(vector['header'] as String);
      final plaintext = hex(vector['plaintext'] as String);

      test('encrypts ${plaintext.length} bytes', () {
        final encrypted = eaxEncrypt(key, nonce, header, plaintext);
        expect(hexOf(encrypted.ciphertext), vector['ciphertext']);
        // The reference keeps the eight bytes a packet carries.
        expect((vector['tag'] as String).length, eaxTagSize * 2);
        expect(hexOf(encrypted.tag.sublist(0, eaxTagSize)), vector['tag']);
      });

      test('reads ${plaintext.length} bytes back', () {
        expect(
          hexOf(
            eaxDecrypt(
              key,
              nonce,
              header,
              hex(vector['ciphertext'] as String),
              hex(vector['tag'] as String),
            ),
          ),
          vector['plaintext'],
        );
      });
    }

    test('refuses a ciphertext that was changed', () {
      final vector = cases[3] as Map<String, Object?>;
      final ciphertext = hex(vector['ciphertext'] as String);
      ciphertext[0] ^= 1;
      expect(
        () => eaxDecrypt(
          hex(vector['key'] as String),
          hex(vector['nonce'] as String),
          hex(vector['header'] as String),
          ciphertext,
          hex(vector['tag'] as String),
        ),
        throwsA(isA<EaxTagMismatch>()),
      );
    });

    test('refuses a header that was changed', () {
      final vector = cases[6] as Map<String, Object?>;
      final header = hex(vector['header'] as String);
      header[4] ^= 0x80;
      expect(
        () => eaxDecrypt(
          hex(vector['key'] as String),
          hex(vector['nonce'] as String),
          header,
          hex(vector['ciphertext'] as String),
          hex(vector['tag'] as String),
        ),
        throwsA(isA<EaxTagMismatch>()),
      );
    });

    test('uses the first eight bytes of the tag on the wire', () {
      // A packet carries `macSize` bytes; a longer tag is not refused, the
      // rest of it is simply not looked at.
      final vector = cases[1] as Map<String, Object?>;
      final tag = hex(vector['tag'] as String);
      expect(eaxTagSize, 8);
      expect(
        hexOf(
          eaxDecrypt(
            hex(vector['key'] as String),
            hex(vector['nonce'] as String),
            hex(vector['header'] as String),
            hex(vector['ciphertext'] as String),
            tag.sublist(0, eaxTagSize),
          ),
        ),
        vector['plaintext'],
      );
    });
  });

  group('EAX, PyCryptodome', () {
    // A second implementation, unrelated to the reference client, on other
    // inputs: the two agree with voxi or all three are wrong the same way.
    final cases = vectors('pycryptodome_eax') as List;

    for (final vector in cases.cast<Map<String, Object?>>()) {
      final key = hex(vector['key'] as String);
      final nonce = hex(vector['nonce'] as String);
      final header = hex(vector['header'] as String);
      final ciphertext = hex(vector['ciphertext'] as String);
      final tag = hex(vector['tag'] as String);
      final length = ciphertext.length;

      test('agrees on $length bytes', () {
        final encrypted =
            eaxEncrypt(key, nonce, header, hex(vector['plaintext'] as String));
        expect(hexOf(encrypted.ciphertext), vector['ciphertext']);
        // PyCryptodome was asked for an eight-byte tag.
        expect(hexOf(encrypted.tag.sublist(0, eaxTagSize)), vector['tag']);
        expect(tag.length, eaxTagSize);
      });

      test('reads $length bytes back', () {
        expect(hexOf(eaxDecrypt(key, nonce, header, ciphertext, tag)),
            vector['plaintext']);
      });
    }
  });
}
