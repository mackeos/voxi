/// A client identity: a P-256 key pair and a counter called the offset.
///
/// The server knows a client by the hash of its public key. Servers also
/// demand a *security level*: the number of zero bits at the start of the
/// hash of the public key and the offset, which a client raises by trying
/// offsets until it finds one. The key never changes, so the identity is the
/// same at every level.
///
/// The private key is in memory only, and [toString] does not include it;
/// [export] is the one way to get the secret form, for storing it.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bytes.dart';
import 'crypto/p256.dart';

/// The highest security level there is: SHA-1 is 160 bits wide.
const int maxSecurityLevel = 160;

/// Thrown when text is not an identity in export form.
class InvalidIdentityException implements Exception {
  const InvalidIdentityException(this.message);

  final String message;

  @override
  String toString() => 'invalid identity: $message';
}

/// The largest offset, an unsigned 64-bit counter.
final BigInt _maxOffset = (BigInt.one << 64) - BigInt.one;

class TsIdentity {
  TsIdentity(this.keyPair, this.offset) {
    if (offset < BigInt.zero || offset > _maxOffset) {
      throw const InvalidIdentityException('the offset is out of range');
    }
  }

  /// The key pair. The private scalar is in [keyPair]; handle it as a secret.
  final P256KeyPair keyPair;

  /// The counter whose hash with the public key sets the security level.
  final BigInt offset;

  String? _publicKey;

  /// The private scalar. A secret: never log or commit it.
  BigInt get privateScalar => keyPair.d;

  /// The public key in the protocol's encoding: base64 of its DER form.
  String get publicKey {
    final cached = _publicKey;
    if (cached != null) return cached;
    return _publicKey = encodeTsPublicKey(keyPair.public);
  }

  /// The unique identifier the server knows this identity by: the base64 of
  /// SHA-1 over the public key. A TeamSpeak 6 server uses SHA-256 instead.
  String uid({bool useSha256 = false}) {
    final key = utf8.encode(publicKey);
    final digest = useSha256 ? sha256.convert(key) : sha1.convert(key);
    return encodeBase64(digest.bytes);
  }

  /// The security level at the current offset.
  int get securityLevel => securityLevelAt(publicKey, offset);

  /// The same key at another offset.
  TsIdentity withOffset(BigInt newOffset) => TsIdentity(keyPair, newOffset);

  /// The identity in the form [importIdentity] reads, private key included.
  /// Store it as you would a password.
  String export() {
    var key = bigIntToBytes(keyPair.d, 32);
    while (key.length > 1 && key[0] == 0) {
      key = key.sublist(1);
    }
    return '${encodeBase64(key)}:$offset';
  }

  @override
  String toString() =>
      'identity ${uid()} (level $securityLevel, private key redacted)';

  /// Reads an identity from its export form: the private scalar as base64 of
  /// at most 32 bytes, a colon, and the offset in decimal.
  static TsIdentity importIdentity(String text) {
    final colon = text.lastIndexOf(':');
    if (colon < 0) throw const InvalidIdentityException('no colon in the text');

    final offsetText = text.substring(colon + 1);
    if (!RegExp(r'^\d+$').hasMatch(offsetText)) {
      throw const InvalidIdentityException(
          'the offset is not a decimal number');
    }
    final offset = BigInt.parse(offsetText);
    if (offset > _maxOffset) {
      throw const InvalidIdentityException('the offset is too large');
    }

    final keyText = text.substring(0, colon);
    final Uint8List keyBytes;
    try {
      keyBytes = decodeBase64(keyText);
    } on Object {
      throw const InvalidIdentityException('the private key is not base64');
    }
    // A decoder skips what it cannot read, so the text is checked by putting
    // it back together: anything but canonical base64 would silently decode
    // to some other key.
    if (keyBytes.isEmpty ||
        encodeBase64(keyBytes) != keyText ||
        keyBytes.length > 32) {
      throw const InvalidIdentityException(
          'the private key is not canonical base64');
    }

    final scalar = Uint8List(32);
    scalar.setAll(32 - keyBytes.length, keyBytes);
    try {
      return TsIdentity(p256FromPrivateBytes(scalar), offset);
    } on InvalidKeyException catch (error) {
      throw InvalidIdentityException(error.message);
    }
  }

  /// A fresh identity at offset 0. Its level is low until it is improved.
  factory TsIdentity.generate(Random random) =>
      TsIdentity(generateP256KeyPair(random), BigInt.zero);

  /// The security level of [publicKey] at [offset]: the zero bits with which
  /// SHA-1 over the key and the offset begins, least significant bit first.
  static int securityLevelAt(String publicKey, BigInt offset) {
    final key = utf8.encode(publicKey);
    final digits = offset.toString().codeUnits;
    final input = Uint8List(key.length + digits.length);
    input.setAll(0, key);
    input.setAll(key.length, digits);
    return _leadingZeroBits(sha1.convert(input).bytes);
  }

  /// The smallest offset at or after [offset] whose level reaches [target].
  ///
  /// Each level doubles the expected number of attempts, so this blocks for
  /// as long as the search takes: run it in an isolate ([improveTo]) unless
  /// the target is low.
  static TsIdentity improveTo(TsIdentity identity, int target) {
    if (target < 0 || target > maxSecurityLevel) {
      throw RangeError(
          'a security level is from 0 to $maxSecurityLevel, not $target');
    }
    final key = identity.publicKey;
    var offset = identity.offset;
    while (securityLevelAt(key, offset) < target) {
      offset += BigInt.one;
    }
    return identity.withOffset(offset);
  }

  /// [improveTo] off the main isolate, so the interface stays responsive
  /// while a high level is searched.
  static Future<TsIdentity> upgradeTo(TsIdentity identity, int target) {
    if (identity.securityLevel >= target) return Future.value(identity);
    return Isolate.run(() => improveTo(identity, target));
  }
}

int _leadingZeroBits(List<int> bytes) {
  var zeros = 0;
  for (final byte in bytes) {
    if (byte == 0) {
      zeros += 8;
      continue;
    }
    for (var bit = 0; bit < 8; bit++) {
      if (byte & (1 << bit) == 0) {
        zeros++;
      } else {
        return zeros;
      }
    }
  }
  return zeros;
}
