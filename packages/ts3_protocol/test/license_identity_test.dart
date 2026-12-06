/// License chains and identities against the reference client's values.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'support/vectors.dart';

void main() {
  final reference = vectors('reference_vectors');

  group('license chains', () {
    final chains = reference['licenses'] as List;

    for (final chain in chains.cast<Map<String, Object?>>()) {
      final name = chain['name'] as String;
      final parsed = parseLicenses(hex(chain['data'] as String));

      test('$name: derives the reference\'s key', () {
        expect(parsed.blocks.length, chain['blockCount']);
        expect(hexOf(parsed.deriveKey()), chain['key']);
      });

      test('$name: derives the same key twice', () {
        final again = parseLicenses(hex(chain['data'] as String)).deriveKey();
        expect(hexOf(again), chain['key']);
      });
    }

    test('an intermediate block, a server block and an ephemeral one', () {
      const unixOffset = 0x50e22700;
      final chain = chains[1] as Map<String, Object?>;
      final parts = chain['parts'] as Map<String, Object?>;
      final parsed = parseLicenses(hex(chain['data'] as String));

      final intermediate = parsed.blocks[0];
      expect(intermediate.type, LicenseBlockType.intermediate);
      expect(intermediate.issuer, parts['intermediateIssuer']);
      expect(intermediate.serverType, 0);
      expect(intermediate.properties, isEmpty);
      expect(
        intermediate.notValidBefore.millisecondsSinceEpoch,
        (1 + unixOffset) * 1000,
      );
      expect(
        intermediate.notValidAfter.millisecondsSinceEpoch,
        (5 + unixOffset) * 1000,
      );

      final server = parsed.blocks[1];
      expect(server.type, LicenseBlockType.server);
      expect(server.issuer, parts['serverIssuer']);
      expect(server.serverType, parts['serverType']);
      expect(
        server.notValidAfter.millisecondsSinceEpoch,
        (6 + unixOffset) * 1000,
      );

      final ephemeral = parsed.blocks[2];
      expect(ephemeral.type, LicenseBlockType.ephemeral);
      expect(ephemeral.issuer, '');
      expect(ephemeral.key.length, 32);
      expect(ephemeral.hash.length, 32);
    });

    test('a TeamSpeak 6 server block carries properties', () {
      final chain = chains[2] as Map<String, Object?>;
      final parts = chain['parts'] as Map<String, Object?>;
      final block = parseLicenses(hex(chain['data'] as String)).blocks[0];

      expect(block.type, LicenseBlockType.ts5Server);
      expect(block.serverType, parts['serverType']);
      expect(
        block.properties.map(utf8.decode).toList(),
        (parts['properties'] as List).cast<String>(),
      );
    });

    test('eight blocks are allowed', () {
      final chain = chains[3] as Map<String, Object?>;
      expect(parseLicenses(hex(chain['data'] as String)).blocks.length, 8);
    });

    test('a block that names no type is refused', () {
      // The head of an ephemeral block with its type byte set to 99.
      final chain = chains[0] as Map<String, Object?>;
      final data = hex(chain['data'] as String);
      data[34] = 99;
      expect(
          () => parseLicenses(data), throwsA(isA<InvalidLicenseException>()));
    });

    test('a block of another key kind is refused', () {
      final chain = chains[0] as Map<String, Object?>;
      final data = hex(chain['data'] as String);
      data[1] = 1;
      expect(
          () => parseLicenses(data), throwsA(isA<InvalidLicenseException>()));
    });

    test('dates in the wrong order are refused', () {
      final chain = chains[0] as Map<String, Object?>;
      final data = hex(chain['data'] as String);
      // notValidBefore = 20, notValidAfter = 10.
      data[35] = 20;
      data[39] = 10;
      expect(
          () => parseLicenses(data), throwsA(isA<InvalidLicenseException>()));
    });

    test('an issuer without an end is refused', () {
      final chain = chains[1] as Map<String, Object?>;
      final data = hex(chain['data'] as String);
      // The zero that ends the first block's issuer becomes a letter.
      data[65] = 0x61;
      expect(
          () => parseLicenses(data), throwsA(isA<InvalidLicenseException>()));
    });

    test('a truncated block is refused', () {
      final chain = chains[3] as Map<String, Object?>;
      final data = hex(chain['data'] as String);
      expect(
        () => parseLicenses(Uint8List.sublistView(data, 0, data.length - 1)),
        throwsA(isA<InvalidLicenseException>()),
      );
    });

    test('the recorded refusals are refused', () {
      final refusals = reference['licenseRefusals'] as List;
      expect(refusals.length, 5);
      for (final refusal in refusals.cast<String>()) {
        expect(
          () => parseLicenses(hex(refusal)),
          throwsA(isA<InvalidLicenseException>()),
          reason: refusal,
        );
      }
    });

    test('the root key is the one the reference starts from', () {
      expect(
        hexOf(licenseRootKey),
        'cd0de2aed46345509a7e3cfd8f68b3dc7555b29dccec73cd18750f993812408a',
      );
    });
  });

  group('identities', () {
    final section = reference['identities'] as Map<String, Object?>;
    final cases = section['cases'] as List;

    for (final sample in cases.cast<Map<String, Object?>>()) {
      final identity = TsIdentity.importIdentity(sample['exported'] as String);
      final exported = sample['exported'] as String;
      final offset = exported.substring(exported.lastIndexOf(':') + 1);

      test(
          'key ${exported.substring(0, 6)} at offset $offset: public key, uid, level',
          () {
        expect(identity.publicKey, sample['publicKey']);
        expect(identity.uid(), sample['uidSha1']);
        expect(identity.uid(useSha256: true), sample['uidSha256']);
        expect(identity.securityLevel, sample['level']);
      });
    }

    test('improving a key finds the reference\'s offset', () {
      final improved = section['improved'] as Map<String, Object?>;
      final exported = improved['exported'] as String;
      final key = exported.substring(0, exported.lastIndexOf(':'));
      final identity =
          TsIdentity.improveTo(TsIdentity.importIdentity('$key:0'), 12);

      expect(identity.export(), exported);
      expect(identity.securityLevel, improved['level']);
      expect(identity.publicKey, improved['publicKey']);
    });

    test('a level already reached leaves the offset as it is', () {
      final improved = section['improved'] as Map<String, Object?>;
      final identity =
          TsIdentity.importIdentity(improved['exported'] as String);
      expect(TsIdentity.improveTo(identity, 8).offset, identity.offset);
      expect(TsIdentity.upgradeTo(identity, 8), completion(identity));
    });

    test('the search runs off the main isolate as well', () {
      final improved = section['improved'] as Map<String, Object?>;
      final exported = improved['exported'] as String;
      final key = exported.substring(0, exported.lastIndexOf(':'));
      expect(
        TsIdentity.upgradeTo(TsIdentity.importIdentity('$key:0'), 12)
            .then((i) => i.export()),
        completion(exported),
      );
    });

    test('the target has to be a level', () {
      final identity = TsIdentity.generate(SeededRandom(3));
      expect(
          () => TsIdentity.improveTo(identity, -1), throwsA(isA<RangeError>()));
      expect(() => TsIdentity.improveTo(identity, maxSecurityLevel + 1),
          throwsA(isA<RangeError>()));
    });

    test('an export reads back as the same identity', () {
      final identity =
          TsIdentity.generate(SeededRandom(4)).withOffset(BigInt.from(7));
      final back = TsIdentity.importIdentity(identity.export());
      expect(back.publicKey, identity.publicKey);
      expect(back.offset, BigInt.from(7));
      expect(back.export(), identity.export());
    });

    test('the reference\'s full-length export is read too', () {
      final sample = cases[0] as Map<String, Object?>;
      final exported = sample['exported'] as String;
      final identity = TsIdentity.importIdentity(exported);
      // The same key with its leading zeros put back.
      final padded = encodeBase64(bigIntToBytes(identity.privateScalar, 32));
      final back = TsIdentity.importIdentity('$padded:${identity.offset}');
      expect(back.publicKey, identity.publicKey);
      expect(back.offset, identity.offset);
    });

    test('the level is a property of the hash, not of the offset', () {
      // Each offset gives a new hash, so the level of one offset says
      // nothing about the next; improving searches for a high one.
      final samples = cases.cast<Map<String, Object?>>();
      final levels = [for (final sample in samples) sample['level'] as int];
      expect(levels.toSet().length, greaterThan(1));
      for (final sample in samples) {
        final exported = sample['exported'] as String;
        final identity = TsIdentity.importIdentity(exported);
        expect(
          TsIdentity.securityLevelAt(identity.publicKey, identity.offset),
          sample['level'],
        );
        expect(
          TsIdentity.securityLevelAt(identity.publicKey, identity.offset) >= 0,
          isTrue,
        );
      }
    });

    final invalid = {
      'no colon': 'AAAA',
      'an offset that is not a number': 'AAAA:x',
      'an offset beyond 64 bits': 'AAAA:18446744073709551616',
      'a negative offset': 'AAAA:-1',
      'not base64': '***:0',
      'base64 that is not well formed': 'AAA=:0',
      'a key longer than 32 bytes': '${encodeBase64(Uint8List(33))}:0',
      'an empty key': ':0',
      'a key of zero': '${encodeBase64([0])}:0',
      'a key of the group order':
          '${encodeBase64(bigIntToBytes(p256.n, 32))}:0',
    };
    for (final entry in invalid.entries) {
      test('${entry.key} is refused', () {
        expect(
          () => TsIdentity.importIdentity(entry.value),
          throwsA(isA<InvalidIdentityException>()),
        );
      });
    }

    test('two generated identities differ', () {
      final first = TsIdentity.generate(SeededRandom(5));
      final second = TsIdentity.generate(SeededRandom(6));
      expect(first.publicKey, isNot(second.publicKey));
      expect(first.uid(), isNot(second.uid()));
      expect(first.securityLevel, anyOf(isA<int>()));
    });

    test('the private key does not appear in the text form', () {
      final identity = TsIdentity.generate(SeededRandom(7));
      expect(identity.toString(), isNot(contains(identity.export())));
    });

    test('a uid is base64 of 20 or 32 bytes', () {
      final identity = TsIdentity.generate(SeededRandom(8));
      expect(decodeBase64(identity.uid()).length, 20);
      expect(decodeBase64(identity.uid(useSha256: true)).length, 32);
    });
  });
}
