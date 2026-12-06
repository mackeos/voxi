/// The session's keys: derived as the reference client derives them, and
/// completing both key-exchange paths with the same result.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'support/vectors.dart';

void main() {
  final reference = vectors('reference_vectors');

  group('keys from a shared secret', () {
    final section = reference['sharedSecret'] as Map<String, Object?>;

    final crypto = SessionCrypto(TsIdentity.generate(SeededRandom(1)))
      ..setSharedSecret(
        hex(section['alpha'] as String),
        hex(section['beta'] as String),
        hex(section['shared'] as String),
      );

    test('the exchange counts as complete', () {
      expect(crypto.cryptoInitComplete, isTrue);
    });

    test('the placeholder tag is the SHA-1 of the IV, cut to eight bytes', () {
      expect(hexOf(crypto.fakeSignature), section['fakeSignature']);
    });

    final keys = section['keys'] as List;
    for (final sample in keys.cast<Map<String, Object?>>()) {
      final direction = (sample['fromServer'] as bool) ? 'from' : 'to';
      final type = sample['packetType'];
      final id = sample['packetID'];
      final generation = sample['generation'];

      test('$direction the server, type $type, id $id, generation $generation',
          () {
        final keyNonce = crypto.getKeyNonce(
          fromServer: sample['fromServer'] as bool,
          packetId: id as int,
          generation: generation as int,
          packetType: type as int,
          dummy: false,
        );
        expect(hexOf(keyNonce.key), sample['key']);
        expect(hexOf(keyNonce.nonce), sample['nonce']);
      });
    }

    test('${keys.length} samples were checked', () {
      expect(keys.length, 50);
    });

    test('the placeholder is the public key and nonce', () {
      final dummy = section['dummy'] as Map<String, Object?>;
      final keyNonce = crypto.getKeyNonce(
        fromServer: false,
        packetId: 7,
        generation: 0,
        packetType: 2,
        dummy: true,
      );
      expect(hexOf(keyNonce.key), dummy['key']);
      expect(hexOf(keyNonce.nonce), dummy['nonce']);
      expect(hexOf(dummyKey), dummy['key']);
      expect(hexOf(dummyNonce), dummy['nonce']);
    });

    test('a new IV invalidates the keys of the old one', () {
      final before = crypto.getKeyNonce(
        fromServer: false,
        packetId: 1,
        generation: 0,
        packetType: 2,
        dummy: false,
      );
      crypto.setSharedSecret(
        hex(section['alpha'] as String),
        hex(section['beta'] as String),
        Uint8List.fromList(
          hex(section['shared'] as String).map((b) => b ^ 0xff).toList(),
        ),
      );
      final after = crypto.getKeyNonce(
        fromServer: false,
        packetId: 1,
        generation: 0,
        packetType: 2,
        dummy: false,
      );
      expect(hexOf(after.key), isNot(hexOf(before.key)));
    });

    test('alpha, beta and the secret have to fit together', () {
      final shared = hex(section['shared'] as String);
      final alpha = hex(section['alpha'] as String);
      final beta = hex(section['beta'] as String);
      expect(
        () =>
            SessionCrypto(TsIdentity.generate(SeededRandom(1))).setSharedSecret(
          alpha,
          beta,
          shared.sublist(0, 10 + beta.length - 1),
        ),
        throwsA(isA<HandshakeException>()),
      );
      expect(
        () =>
            SessionCrypto(TsIdentity.generate(SeededRandom(1))).setSharedSecret(
          alpha.sublist(0, 9),
          beta,
          shared,
        ),
        throwsA(isA<HandshakeException>()),
      );
      expect(
        () =>
            SessionCrypto(TsIdentity.generate(SeededRandom(1))).setSharedSecret(
          alpha,
          Uint8List(0),
          shared,
        ),
        throwsA(isA<HandshakeException>()),
      );
      // Exactly as long as the IV is allowed.
      SessionCrypto(TsIdentity.generate(SeededRandom(1))).setSharedSecret(
        alpha,
        beta,
        shared.sublist(0, 10 + beta.length),
      );
    });
  });

  group('before the exchange completes', () {
    final crypto = SessionCrypto(TsIdentity.generate(SeededRandom(2)));

    test('there is no session key', () {
      expect(crypto.cryptoInitComplete, isFalse);
      expect(
        () => crypto.getKeyNonce(
          fromServer: false,
          packetId: 1,
          generation: 0,
          packetType: PacketTypes.command,
          dummy: false,
        ),
        throwsA(isA<HandshakeException>()),
      );
    });

    test('the placeholder tag is all zeros', () {
      expect(crypto.fakeSignature, everyElement(0));
      expect(crypto.fakeSignature.length, 8);
    });

    test('packets go out as they are, with the placeholder tag', () {
      final sent = crypto.encrypt(
        packetType: PacketTypes.command,
        packetId: 1,
        generation: 0,
        header: [0, 0, 1, 0x20],
        plaintext: utf8Bytes('use 1'),
        dummy: false,
        unencrypted: true,
      );
      expect(hexOf(sent.ciphertext), hexOf(utf8Bytes('use 1')));
      expect(hexOf(sent.tag), '0000000000000000');
    });

    test('an unencrypted packet with another tag is refused', () {
      expect(
        () => crypto.decrypt(
          packetType: PacketTypes.command,
          packetId: 1,
          generation: 0,
          header: [0, 0, 1],
          ciphertext: utf8Bytes('use 1'),
          tag: [1, 0, 0, 0, 0, 0, 0, 0],
          dummy: false,
          unencrypted: true,
        ),
        throwsA(isA<FakeSignatureMismatch>()),
      );
    });

    test('Init1 is neither encrypted nor checked', () {
      final sent = crypto.encrypt(
        packetType: PacketTypes.init1,
        packetId: 0,
        generation: 0,
        header: [],
        plaintext: utf8Bytes('hello'),
        dummy: false,
        unencrypted: false,
      );
      expect(hexOf(sent.ciphertext), hexOf(utf8Bytes('hello')));
      expect(utf8.decode(sent.tag), 'TS3INIT1');
      expect(
        hexOf(
          crypto.decrypt(
            packetType: PacketTypes.init1,
            packetId: 0,
            generation: 0,
            header: [],
            ciphertext: utf8Bytes('there'),
            tag: [],
            dummy: false,
            unencrypted: false,
          ),
        ),
        hexOf(utf8Bytes('there')),
      );
    });

    test('the expanded path refuses to start without an alpha', () {
      expect(
        () => crypto.initExpanded(
          license: '',
          omega: '',
          proof: '',
          beta: '',
          ephemeralPrivate: Uint8List(32),
        ),
        throwsA(isA<HandshakeException>()),
      );
    });
  });

  group('the older path, clientinitiv', () {
    final section = reference['legacy'] as Map<String, Object?>;

    SessionCrypto connected() => SessionCrypto(
          TsIdentity.importIdentity(section['clientIdentity'] as String),
        )..initLegacy(
            alpha: section['alpha'] as String,
            beta: section['beta'] as String,
            omega: section['omega'] as String,
          );

    test('completes with the reference\'s placeholder tag', () {
      final crypto = connected();
      expect(crypto.cryptoInitComplete, isTrue);
      expect(hexOf(crypto.fakeSignature), section['fakeSignature']);
    });

    test('encrypts a client packet as the reference does', () {
      final packet = section['clientPacket'] as Map<String, Object?>;
      final sent = connected().encrypt(
        packetType: PacketTypes.command,
        packetId: 1,
        generation: 0,
        header: hex(packet['header'] as String),
        plaintext: hex(packet['plaintext'] as String),
        dummy: false,
        unencrypted: false,
      );
      expect(hexOf(sent.ciphertext), packet['ciphertext']);
      expect(hexOf(sent.tag.sublist(0, eaxTagSize)), packet['tag']);
    });

    test('opens a server packet the reference encrypted', () {
      final packet = section['serverPacket'] as Map<String, Object?>;
      final opened = connected().decrypt(
        packetType: PacketTypes.command,
        packetId: 9,
        generation: 0,
        header: hex(packet['header'] as String),
        ciphertext: hex(packet['ciphertext'] as String),
        tag: hex(packet['tag'] as String),
        dummy: false,
        unencrypted: false,
      );
      expect(utf8.decode(opened), 'initserver aclid=9');
    });

    test('a server packet under another id does not open', () {
      final packet = section['serverPacket'] as Map<String, Object?>;
      expect(
        () => connected().decrypt(
          packetType: PacketTypes.command,
          packetId: 10,
          generation: 0,
          header: hex(packet['header'] as String),
          ciphertext: hex(packet['ciphertext'] as String),
          tag: hex(packet['tag'] as String),
          dummy: false,
          unencrypted: false,
        ),
        throwsA(anyOf(isA<EaxTagMismatch>(), isA<FakeSignatureMismatch>())),
      );
    });

    test('another client\'s key gives another secret', () {
      final stranger = SessionCrypto(TsIdentity.generate(SeededRandom(77)));
      stranger.initLegacy(
        alpha: section['alpha'] as String,
        beta: section['beta'] as String,
        omega: section['omega'] as String,
      );
      expect(
        hexOf(stranger.fakeSignature),
        isNot(section['fakeSignature'] as String),
      );
    });

    test('a server key that is not a point is refused', () {
      expect(
        () => connected().initLegacy(
          alpha: section['alpha'] as String,
          beta: section['beta'] as String,
          omega: encodeBase64(Uint8List(64)),
        ),
        throwsA(isA<HandshakeException>()),
      );
    });

    test('a beta longer than the secret allows is refused', () {
      // The secret of this path is a SHA-1: 20 bytes, of which alpha takes 10.
      expect(
        () => SessionCrypto(TsIdentity.importIdentity(
          section['clientIdentity'] as String,
        )).initLegacy(
          alpha: section['alpha'] as String,
          beta: encodeBase64(Uint8List(11)),
          omega: section['omega'] as String,
        ),
        throwsA(isA<HandshakeException>()),
      );
    });
  });

  group('the current path, clientek and initivexpand2', () {
    final section = reference['expanded'] as Map<String, Object?>;

    SessionCrypto connected() {
      final crypto = SessionCrypto(
        TsIdentity.importIdentity(section['clientIdentity'] as String),
      );
      // The client's alpha is drawn at random; here it is the recorded one.
      crypto.newAlpha(ByteRandom(decodeBase64(section['alpha'] as String)));
      crypto.initExpanded(
        license: section['license'] as String,
        omega: section['omega'] as String,
        proof: section['proof'] as String,
        beta: section['beta'] as String,
        ephemeralPrivate: hex(section['ephemeralPrivate'] as String),
      );
      return crypto;
    }

    test('the ephemeral key pair is the reference\'s', () {
      expect(
        hexOf(ephemeralPublicFromPrivate(
            hex(section['ephemeralPrivate'] as String))),
        section['ephemeralPublic'],
      );
    });

    test('completes with the reference\'s placeholder tag', () {
      final crypto = connected();
      expect(crypto.cryptoInitComplete, isTrue);
      expect(hexOf(crypto.fakeSignature), section['fakeSignature']);
    });

    test('encrypts a client packet as the reference does', () {
      final packet = section['clientPacket'] as Map<String, Object?>;
      final sent = connected().encrypt(
        packetType: PacketTypes.command,
        packetId: 2,
        generation: 0,
        header: hex(packet['header'] as String),
        plaintext: hex(packet['plaintext'] as String),
        dummy: false,
        unencrypted: false,
      );
      expect(hexOf(sent.ciphertext), packet['ciphertext']);
      expect(hexOf(sent.tag.sublist(0, eaxTagSize)), packet['tag']);
    });

    test('opens a server packet the reference encrypted', () {
      final packet = section['serverPacket'] as Map<String, Object?>;
      final opened = connected().decrypt(
        packetType: PacketTypes.command,
        packetId: 2,
        generation: 0,
        header: hex(packet['header'] as String),
        ciphertext: hex(packet['ciphertext'] as String),
        tag: hex(packet['tag'] as String),
        dummy: false,
        unencrypted: false,
      );
      expect(utf8.decode(opened), 'initserver aclid=2');
    });

    test('a proof that does not match the license is refused', () {
      final proof = Uint8List.fromList(
        decodeBase64(section['proof'] as String),
      );
      proof[proof.length - 1] ^= 1;
      expect(
        () => SessionCrypto(
          TsIdentity.importIdentity(section['clientIdentity'] as String),
        )
          ..newAlpha(ByteRandom(Uint8List(10)))
          ..initExpanded(
            license: section['license'] as String,
            omega: section['omega'] as String,
            proof: encodeBase64(proof),
            beta: section['beta'] as String,
            ephemeralPrivate: hex(section['ephemeralPrivate'] as String),
          ),
        throwsA(isA<HandshakeException>()),
      );
    });

    test('a license that was changed after signing is refused', () {
      final license = Uint8List.fromList(
        decodeBase64(section['license'] as String),
      );
      // The last block's key byte, well inside the signed part.
      license[license.length - 9] ^= 1;
      expect(
        () => SessionCrypto(
          TsIdentity.importIdentity(section['clientIdentity'] as String),
        )
          ..newAlpha(ByteRandom(Uint8List(10)))
          ..initExpanded(
            license: encodeBase64(license),
            omega: section['omega'] as String,
            proof: section['proof'] as String,
            beta: section['beta'] as String,
            ephemeralPrivate: hex(section['ephemeralPrivate'] as String),
          ),
        throwsA(isA<HandshakeException>()),
      );
    });

    test('the other ephemeral key gives another secret', () {
      final other =
          Uint8List.fromList(hex(section['ephemeralPrivate'] as String));
      other[0] ^= 8;
      final crypto = SessionCrypto(
        TsIdentity.importIdentity(section['clientIdentity'] as String),
      )..newAlpha(ByteRandom(decodeBase64(section['alpha'] as String)));
      crypto.initExpanded(
        license: section['license'] as String,
        omega: section['omega'] as String,
        proof: section['proof'] as String,
        beta: section['beta'] as String,
        ephemeralPrivate: other,
      );
      expect(hexOf(crypto.fakeSignature),
          isNot(section['fakeSignature'] as String));
    });
  });

  group('the curve', () {
    final section = reference['curve'] as Map<String, Object?>;

    final keys = section['ephemeralKeys'] as List;
    for (var index = 0; index < keys.length; index++) {
      final pair = keys[index] as Map<String, Object?>;
      test('key $index has the reference\'s public half', () {
        expect(
          hexOf(ephemeralPublicFromPrivate(hex(pair['private'] as String))),
          pair['public'],
        );
      });
    }

    final secrets = section['sharedSecrets'] as List;
    for (final sample in secrets.cast<Map<String, Object?>>()) {
      test('the shared secret of ${sample['name']}', () {
        expect(
          hexOf(
            curveSharedSecret(
              hex(sample['key'] as String),
              hex(sample['private'] as String),
            ),
          ),
          sample['secret'],
        );
      });
    }

    test('a key or a private scalar of another length is refused', () {
      final sample = secrets[0] as Map<String, Object?>;
      expect(
        () => curveSharedSecret(
          Uint8List(31),
          hex(sample['private'] as String),
        ),
        throwsA(isA<HandshakeException>()),
      );
      expect(
        () => curveSharedSecret(
          hex(sample['key'] as String),
          Uint8List(33),
        ),
        throwsA(isA<HandshakeException>()),
      );
    });

    // The reference signs with the system's ECDSA, whose nonce is random, so
    // its signature is not reproducible; what is checked is that each side
    // accepts the other's, and against RFC 6979 below that voxi's own
    // signature is the standard one.
    final signatures = section['signatures'] as List;
    for (var index = 0; index < signatures.length; index++) {
      final sample = signatures[index] as Map<String, Object?>;
      final identity = TsIdentity.importIdentity(sample['identity'] as String);
      final data = hex(sample['data'] as String);
      final point = p256DecodePoint(
        decodeTsPublicKey(decodeBase64(identity.publicKey)),
      );

      test('accepts the reference\'s signature, key $index', () {
        expect(p256Verify(point, data, hex(sample['signature'] as String)),
            isTrue);
      });

      test('refuses the signature over changed data, key $index', () {
        final changed = Uint8List.fromList(data);
        changed[0] ^= 1;
        expect(p256Verify(point, changed, hex(sample['signature'] as String)),
            isFalse);
      });

      test('signs so that the same key verifies it, key $index', () {
        expect(p256Verify(point, data, p256Sign(identity.privateScalar, data)),
            isTrue);
      });
    }

    test('a signature made for other data does not verify', () {
      final sample = signatures[0] as Map<String, Object?>;
      final identity = TsIdentity.importIdentity(sample['identity'] as String);
      final point = p256DecodePoint(
        decodeTsPublicKey(decodeBase64(identity.publicKey)),
      );
      expect(
        p256Verify(point, utf8Bytes('something else'),
            hex(sample['signature'] as String)),
        isFalse,
      );
    });

    group('deterministic signatures, RFC 6979 appendix A.2.5', () {
      final x = BigInt.parse(
        'c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721',
        radix: 16,
      );
      const cases = [
        (
          'sample',
          'efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716',
          'f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8'
        ),
        (
          'test',
          'f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367',
          '019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083'
        ),
      ];

      for (final (message, r, s) in cases) {
        test('"$message"', () {
          final expected = encodeDerSignature(
            BigInt.parse(r, radix: 16),
            BigInt.parse(s, radix: 16),
          );
          expect(hexOf(p256Sign(x, utf8Bytes(message))), hexOf(expected));
        });
      }

      test('a signature does not depend on the group of the point', () {
        // The same signature, taken apart and put back together.
        final signature = p256Sign(x, utf8Bytes('sample'));
        final (r, s) = decodeDerSignature(signature);
        expect(hexOf(encodeDerSignature(r, s)), hexOf(signature));
      });
    });

    test('the public key encoding round-trips', () {
      final pair = generateP256KeyPair(SeededRandom(5));
      final encoded = encodeTsPublicKey(pair.public);
      final decoded = decodeTsPublicKey(decodeBase64(encoded));
      expect(hexOf(decoded), hexOf(pair.public));
      expect(
        hexOf(p256PublicFromPrivate(pair.d)),
        hexOf(pair.public),
      );
    });
  });

  group('P-256 keys', () {
    test('a private scalar of zero or of the order is not a key', () {
      expect(
        () => p256FromPrivateBytes(Uint8List(32)),
        throwsA(isA<InvalidKeyException>()),
      );
      expect(
        () => p256FromPrivateBytes(bigIntToBytes(p256.n, 32)),
        throwsA(isA<InvalidKeyException>()),
      );
    });

    test('two keys from the same bytes agree', () {
      final bytes = Uint8List.fromList(SeededRandom(9).bytes(32));
      final first = p256FromPrivateBytes(bytes);
      final second = p256FromPrivateBytes(bytes);
      expect(hexOf(p256PublicFromPrivate(first.d)),
          hexOf(p256PublicFromPrivate(second.d)));
    });

    test('a Diffie-Hellman secret is the same on both sides', () {
      final alice = generateP256KeyPair(SeededRandom(10));
      final bob = generateP256KeyPair(SeededRandom(11));
      final aliceSecret = p256SharedX(
        alice.d,
        p256DecodePoint(p256PublicFromPrivate(bob.d)),
      );
      final bobSecret = p256SharedX(
        bob.d,
        p256DecodePoint(p256PublicFromPrivate(alice.d)),
      );
      expect(aliceSecret, bobSecret);
    });

    test('the identity is refused as a point to multiply', () {
      expect(
        () => p256SharedX(BigInt.one, p256.curve.infinity!),
        throwsA(isA<InvalidKeyException>()),
      );
    });

    test('bytes that are not a point are refused', () {
      expect(
        () => p256DecodePoint(Uint8List(65)),
        throwsA(isA<InvalidKeyException>()),
      );
    });
  });
}
