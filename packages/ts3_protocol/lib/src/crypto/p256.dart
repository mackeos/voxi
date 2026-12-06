/// NIST P-256 (the curve named `prime256v1` by the protocol), as used for
/// client and server identities.
///
/// The protocol needs four things from the curve: key generation, the ECDSA
/// signatures of the crypto handshake (SHA-256, DER encoded), verification of
/// the server's signature, and the classic Diffie-Hellman of the older
/// handshake path. Public keys travel in a TeamSpeak-specific ASN.1 encoding.
library;

import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/api.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/macs/hmac.dart';
import 'package:pointycastle/signers/ecdsa_signer.dart';

import '../bytes.dart';

/// The P-256 domain: the curve, its base point and order.
final ECDomainParameters p256 = ECDomainParameters('prime256v1');

/// A P-256 key pair.
class P256KeyPair {
  const P256KeyPair(this.d, this.public);

  /// The private scalar, in `1 .. n-1`.
  final BigInt d;

  /// The public point, uncompressed: `0x04 || x || y`, 65 bytes.
  final Uint8List public;
}

/// Thrown when a key, a signature or an encoded point is not usable.
class InvalidKeyException implements Exception {
  const InvalidKeyException(this.message);

  final String message;

  @override
  String toString() => 'invalid key: $message';
}

/// A private scalar below [limit] chosen uniformly, by rejection sampling.
BigInt _randomBelow(BigInt limit, Random random) {
  final width = (limit.bitLength + 7) ~/ 8;
  while (true) {
    final candidate = bigIntFromBytes(
      List<int>.generate(width, (_) => random.nextInt(256)),
    );
    if (candidate < limit) return candidate;
  }
}

/// A fresh key pair from [random], which must be unpredictable.
P256KeyPair generateP256KeyPair(Random random) {
  final n = p256.n;
  BigInt d;
  do {
    d = _randomBelow(n, random);
  } while (d == BigInt.zero);
  return P256KeyPair(d, p256PublicFromPrivate(d));
}

/// The key pair for a private scalar given as 32 big-endian bytes.
P256KeyPair p256FromPrivateBytes(List<int> scalarBytes) {
  if (scalarBytes.length != 32) {
    throw const InvalidKeyException('the private scalar must be 32 bytes');
  }
  final d = bigIntFromBytes(scalarBytes);
  if (d == BigInt.zero || d >= p256.n) {
    throw const InvalidKeyException('the private scalar is out of range');
  }
  return P256KeyPair(d, p256PublicFromPrivate(d));
}

/// The uncompressed public point of the private scalar [d].
Uint8List p256PublicFromPrivate(BigInt d) =>
    _times(p256.G, d).getEncoded(false);

/// `point * scalar`, or an exception when the point is not on the curve or
/// the product is the point at infinity, which has no x coordinate.
ECPoint _times(ECPoint? point, BigInt scalar) {
  final result = point == null ? null : point * scalar;
  if (result == null) {
    throw const InvalidKeyException('the point is not on the curve');
  }
  if (result.isInfinity) {
    throw const InvalidKeyException('the product is the point at infinity');
  }
  return result;
}

/// Decodes an uncompressed point and checks that it lies on the curve.
ECPoint p256DecodePoint(List<int> encoded) {
  final ECPoint? point;
  try {
    point = p256.curve.decodePoint(encoded);
  } on ArgumentError {
    // The curve rejects a byte string of the wrong length or prefix.
    throw const InvalidKeyException('the point is not encoded as one');
  }
  if (point == null) {
    throw const InvalidKeyException('the point is not on the curve');
  }
  return point;
}

/// Signs [message] with the identity key: ECDSA over SHA-256, DER encoded.
///
/// The nonce is derived from the key and the message (RFC 6979), so the
/// signature is deterministic and needs no random source.
Uint8List p256Sign(BigInt d, List<int> message) {
  final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64));
  signer.init(true, PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(d, p256)));
  final signature =
      signer.generateSignature(Uint8List.fromList(message)) as ECSignature;
  return encodeDerSignature(signature.r, signature.s);
}

/// Whether [signature] is a valid ECDSA/SHA-256 signature of [message].
bool p256Verify(ECPoint public, List<int> message, List<int> signature) {
  try {
    final (r, s) = decodeDerSignature(signature);
    final signer = ECDSASigner(SHA256Digest());
    signer.init(
      false,
      PublicKeyParameter<ECPublicKey>(ECPublicKey(public, p256)),
    );
    return signer.verifySignature(
      Uint8List.fromList(message),
      ECSignature(r, s),
    );
  } on Object {
    return false;
  }
}

/// The x coordinate of `d * public`, the classic Diffie-Hellman shared value.
BigInt p256SharedX(BigInt d, ECPoint public) =>
    _times(public, d).x!.toBigInteger()!;

/// A DER `SEQUENCE { INTEGER r, INTEGER s }`.
Uint8List encodeDerSignature(BigInt r, BigInt s) => concatBytes([
      _derTlv(0x30, concatBytes([_derInteger(r), _derInteger(s)]))
    ]);

/// Reads a DER `SEQUENCE { INTEGER r, INTEGER s }`.
(BigInt, BigInt) decodeDerSignature(List<int> der) {
  final sequence = _readTlv(der, 0, 0x30);
  final r = _readTlv(sequence.value, 0, 0x02);
  final s = _readTlv(sequence.value, r.consumed, 0x02);
  return (
    bigIntFromBytes(r.value),
    bigIntFromBytes(s.value),
  );
}

/// Encodes a public point in the protocol's canonical ASN.1 form and
/// returns it as base64, the way identities and servers exchange keys:
///
/// ```text
/// SEQUENCE {
///   BIT STRING { unused = 7, value = 0x00 }
///   INTEGER 32
///   INTEGER x
///   INTEGER y
/// }
/// ```
String encodeTsPublicKey(List<int> uncompressed) {
  if (uncompressed.length != 65 || uncompressed[0] != 0x04) {
    throw const InvalidKeyException('expected a 65-byte uncompressed point');
  }
  final body = concatBytes([
    _derTlv(0x03, bytesOf([0x07, 0x00])),
    _derInteger(BigInt.from(32)),
    _derInteger(bigIntFromBytes(uncompressed.sublist(1, 33))),
    _derInteger(bigIntFromBytes(uncompressed.sublist(33, 65))),
  ]);
  return encodeBase64(_derTlv(0x30, body));
}

/// Reads a public key in the protocol's ASN.1 encoding, canonical or the
/// older layout (`INTEGER x, INTEGER y, BIT STRING, INTEGER`), and returns
/// the uncompressed 65-byte point.
Uint8List decodeTsPublicKey(List<int> der) {
  final sequence = _readTlv(der, 0, 0x30);
  final first = _readTlv(sequence.value, 0, null);
  BigInt x;
  BigInt y;
  if (first.tag == 0x03) {
    // Canonical: BIT STRING, INTEGER (the key size), INTEGER x, INTEGER y.
    final size = _readTlv(sequence.value, first.consumed, 0x02);
    final xInteger =
        _readTlv(sequence.value, first.consumed + size.consumed, 0x02);
    final yInteger = _readTlv(
      sequence.value,
      first.consumed + size.consumed + xInteger.consumed,
      0x02,
    );
    x = bigIntFromBytes(xInteger.value);
    y = bigIntFromBytes(yInteger.value);
  } else if (first.tag == 0x02) {
    // Older layout: INTEGER x, INTEGER y, ...
    final yInteger = _readTlv(sequence.value, first.consumed, 0x02);
    x = bigIntFromBytes(first.value);
    y = bigIntFromBytes(yInteger.value);
  } else {
    throw const InvalidKeyException('unknown public key layout');
  }

  final point = Uint8List(65);
  point[0] = 0x04;
  point.setAll(1, bigIntToBytes(x, 32));
  point.setAll(33, bigIntToBytes(y, 32));
  // A coordinate at or above the field prime would be read as a different
  // point than the one the sender encoded.
  if (x >= _fieldPrime || y >= _fieldPrime) {
    throw const InvalidKeyException(
        'a coordinate is not below the field prime');
  }
  p256DecodePoint(point);
  return point;
}

/// The field prime of P-256.
final BigInt _fieldPrime = BigInt.parse(
  '115792089210356248762697446949407573530086143415290314195533631308867097853951',
);

// ---- DER ----------------------------------------------------------------

/// A TLV read: its tag, its value bytes and the total bytes it takes.
({int tag, Uint8List value, int consumed}) _readTlv(
  List<int> data,
  int offset,
  int? expectedTag,
) {
  if (offset + 2 > data.length) {
    throw const InvalidKeyException('truncated ASN.1 structure');
  }
  final tag = data[offset];
  if (expectedTag != null && tag != expectedTag) {
    throw const InvalidKeyException('unexpected ASN.1 tag');
  }
  var position = offset + 1;
  var length = data[position++];
  if (length & 0x80 != 0) {
    final count = length & 0x7f;
    if (count == 0 || count > 4 || position + count > data.length) {
      throw const InvalidKeyException('unsupported ASN.1 length');
    }
    length = 0;
    for (var i = 0; i < count; i++) {
      length = (length << 8) | data[position++];
    }
  }
  if (position + length > data.length) {
    throw const InvalidKeyException('truncated ASN.1 value');
  }
  return (
    tag: tag,
    value: Uint8List.fromList(data.sublist(position, position + length)),
    consumed: position + length - offset,
  );
}

Uint8List _derTlv(int tag, List<int> value) {
  if (value.length < 0x80) {
    return bytesOf([tag, value.length, ...value]);
  }
  if (value.length < 0x100) {
    return bytesOf([tag, 0x81, value.length, ...value]);
  }
  return bytesOf([
    tag,
    0x82,
    (value.length >> 8) & 0xff,
    value.length & 0xff,
    ...value,
  ]);
}

/// A non-negative integer in DER form: no leading zeros, and a leading zero
/// byte only when the top bit would make it look negative.
Uint8List _derInteger(BigInt value) {
  var width = (value.bitLength + 7) ~/ 8;
  if (width == 0) width = 1;
  var bytes = bigIntToBytes(value, width);
  if (bytes[0] & 0x80 != 0) bytes = bytesOf([0x00, ...bytes]);
  return _derTlv(0x02, bytes);
}
