/// Curve25519 point arithmetic as the crypto handshake needs it.
///
/// The license chain and the session key use points of the curve Ed25519 is
/// built on, but not the EdDSA signature scheme: the protocol multiplies
/// points by scalars that are *not* reduced modulo the group order, because
/// the other side's point may have a small-order component. This file
/// therefore implements the point operations themselves, following the
/// formulas of RFC 8032, sections 5.1.2 to 5.1.4.
///
/// The arithmetic uses [BigInt] and is not constant-time. It runs on handshake
/// secrets only, once per connection, with no attacker-controlled timing
/// channel; it is not suitable for signing.
library;

import 'dart:math';
import 'dart:typed_data';

import '../bytes.dart';

/// The field prime `2^255 - 19`.
final BigInt _p = (BigInt.one << 255) - BigInt.from(19);

/// The curve constant `d = -121665 / 121666`.
final BigInt _d =
    BigInt.from(-121665) * BigInt.from(121666).modInverse(_p) % _p;

/// The group order `l`.
final BigInt ed25519GroupOrder = (BigInt.one << 252) +
    BigInt.parse('27742317777372353535851937790883648493');

/// The base point, in the 32-byte encoding.
final Uint8List ed25519BasePoint = fromHex(
  '5866666666666666666666666666666666666666666666666666666666666666',
);

/// Thrown when bytes do not encode a point of the curve.
class InvalidPointException implements Exception {
  const InvalidPointException(this.message);

  final String message;

  @override
  String toString() => 'invalid curve point: $message';
}

/// A point in extended coordinates: `x = X/Z`, `y = Y/Z`, `x*y = T/Z`.
class EdPoint {
  const EdPoint(this.x, this.y, this.z, this.t);

  /// The neutral element.
  static final EdPoint identity =
      EdPoint(BigInt.zero, BigInt.one, BigInt.one, BigInt.zero);

  final BigInt x;
  final BigInt y;
  final BigInt z;
  final BigInt t;

  /// `-this`.
  EdPoint negate() => EdPoint((_p - x) % _p, y, z, (_p - t) % _p);

  /// Whether this is the neutral element `(0, 1)`.
  bool get isIdentity => x == BigInt.zero && (y - z) % _p == BigInt.zero;

  /// `this + other`.
  EdPoint operator +(EdPoint other) {
    final a = (y - x) * (other.y - other.x) % _p;
    final b = (y + x) * (other.y + other.x) % _p;
    final c = t * _twoD % _p * other.t % _p;
    final dd = z * _two % _p * other.z % _p;
    final e = (b - a) % _p;
    final f = (dd - c) % _p;
    final g = (dd + c) % _p;
    final h = (b + a) % _p;
    return EdPoint(e * f % _p, g * h % _p, f * g % _p, e * h % _p);
  }

  /// `2 * this`.
  EdPoint twice() {
    final a = x * x % _p;
    final b = y * y % _p;
    final c = _two * z % _p * z % _p;
    final h = (a + b) % _p;
    final sum = (x + y) % _p;
    final e = (h - sum * sum) % _p;
    final g = (a - b) % _p;
    final f = (c + g) % _p;
    return EdPoint(e * f % _p, g * h % _p, f * g % _p, e * h % _p);
  }

  /// `this * scalar` for any non-negative [scalar], taken as it is.
  ///
  /// The scalar is used bit by bit and never reduced modulo the group order,
  /// which matters when this point is not in the prime-order subgroup.
  EdPoint scalarMult(BigInt scalar) {
    if (scalar < BigInt.zero) {
      throw ArgumentError('the scalar must not be negative');
    }
    var result = identity;
    if (scalar == BigInt.zero || isIdentity) return result;
    for (var bit = scalar.bitLength - 1; bit >= 0; bit--) {
      result = result.twice();
      if ((scalar >> bit) & BigInt.one != BigInt.zero) result = result + this;
    }
    return result;
  }

  /// The 32-byte encoding: `y` little-endian, with the lowest bit of `x` in
  /// the top bit of the last byte.
  Uint8List encode() {
    final zInverse = z.modInverse(_p);
    final affineX = x * zInverse % _p;
    final affineY = y * zInverse % _p;
    final out = bigIntToBytesLe(affineY, 32);
    if (affineX.isOdd) out[31] |= 0x80;
    return out;
  }

  /// Reads a point from its 32-byte encoding, refusing what RFC 8032
  /// excludes: a non-canonical `y` and a `y` with no matching `x`.
  static EdPoint decode(List<int> encoded) {
    if (encoded.length != 32) {
      throw const InvalidPointException('a point is 32 bytes');
    }
    final sign = encoded[31] >> 7;
    final y = bigIntFromBytesLe([...encoded.take(31), encoded[31] & 0x7f]);
    if (y >= _p) {
      throw const InvalidPointException('y is not canonical');
    }

    final y2 = y * y % _p;
    final u = (y2 - BigInt.one) % _p;
    final v = (_d * y2 % _p + BigInt.one) % _p;
    var x = u * v.modInverse(_p) % _p;
    if (x != BigInt.zero) {
      // x = u/v is a square when its (p+3)/8 power squares back to itself.
      x = x.modPow((_p + BigInt.from(3)) ~/ BigInt.from(8), _p);
      final check = x * x % _p;
      if (check != u * v.modInverse(_p) % _p) {
        x = x * _sqrtMinusOne % _p;
        if (x * x % _p != u * v.modInverse(_p) % _p) {
          throw const InvalidPointException('y has no square root for x');
        }
      }
    } else if (sign == 1) {
      throw const InvalidPointException('x is 0 but its sign bit is set');
    }
    if (x.isOdd != (sign == 1)) x = _p - x;

    return EdPoint(x, y, BigInt.one, x * y % _p);
  }
}

final BigInt _two = BigInt.two;
final BigInt _twoD = BigInt.two * _d % _p;

/// Clamps a 32-byte scalar in place, as every scalar multiplication on the
/// curve expects: a multiple of 8, with the top bit clear and the one below
/// it set.
void clampScalar(Uint8List scalar) {
  scalar[0] &= 248;
  scalar[31] = (scalar[31] & 0x7f) | 0x40;
}

/// A key pair for the `clientek` step of the handshake: 32 random bytes,
/// clamped, and the base point taken that many times.
///
/// The base point is in the prime-order subgroup, so the scalar may be
/// reduced modulo the group order before the multiplication, which the
/// arithmetic then needs fewer steps for. The private key is a secret.
({Uint8List public, Uint8List private}) generateEphemeralKey(Random random) {
  final private = Uint8List.fromList(
    List<int>.generate(32, (_) => random.nextInt(256)),
  );
  clampScalar(private);
  return (public: ephemeralPublicFromPrivate(private), private: private);
}

/// The public half of a clamped 32-byte private key.
Uint8List ephemeralPublicFromPrivate(Uint8List private) {
  final scalar = bigIntFromBytesLe(private) % ed25519GroupOrder;
  return EdPoint.decode(ed25519BasePoint).scalarMult(scalar).encode();
}

/// `sqrt(-1)` modulo `p`.
final BigInt _sqrtMinusOne =
    BigInt.two.modPow((_p - BigInt.one) ~/ BigInt.from(4), _p);
