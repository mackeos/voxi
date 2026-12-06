/// The session's encryption state: which key protects a packet, and how.
///
/// Until the key exchange completes there is no session key, and packets are
/// protected with a public placeholder: a fixed key and nonce, and a tag of
/// zeros (the "fake signature") on the packets that are not encrypted. The
/// placeholder hides nothing; it only matches what the server expects of a
/// client that has not finished its handshake. Afterwards every packet is
/// encrypted with AES-128-EAX under a key derived from the packet's
/// direction, type and generation, and from an IV that mixes what both sides
/// contributed.
library;

import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/ecc/api.dart';

import '../bytes.dart';
import '../errors.dart';
import '../identity.dart';
import '../packet.dart';
import 'aes_eax.dart';
import 'ed25519.dart';
import 'license.dart';
import 'p256.dart';

/// The placeholder key, 16 ASCII bytes.
final Uint8List dummyKey = Uint8List.fromList(r'c:\windows\syste'.codeUnits);

/// The placeholder nonce, 16 ASCII bytes.
final Uint8List dummyNonce = Uint8List.fromList(r'm\firewall32.cpl'.codeUnits);

/// The bytes the client contributes to the IV.
const int alphaSize = 10;

/// The key and nonce of one packet class.
typedef KeyNonce = ({Uint8List key, Uint8List nonce});

class SessionCrypto {
  SessionCrypto(this.identity);

  /// The identity whose key takes part in the exchange.
  final TsIdentity identity;

  Uint8List _iv = Uint8List(0);
  Uint8List _fakeSignature = Uint8List(8);
  Uint8List _alpha = Uint8List(0);
  bool _complete = false;

  /// Keys by direction, type and generation; the packet id is mixed in later.
  final Map<int, KeyNonce> _keys = {};

  /// Whether the session keys exist. Until then packets use the placeholder.
  bool get cryptoInitComplete => _complete;

  /// The tag carried by packets that are not encrypted.
  Uint8List get fakeSignature => Uint8List.fromList(_fakeSignature);

  /// The client's contribution to the IV, sent in `clientinitiv`.
  Uint8List get alpha => Uint8List.fromList(_alpha);

  /// Chooses a new contribution to the IV and returns it.
  Uint8List newAlpha(Random random) {
    _alpha = Uint8List.fromList(
        List.generate(alphaSize, (_) => random.nextInt(256)));
    return Uint8List.fromList(_alpha);
  }

  /// Completes the exchange on the older path, `clientinitiv`: the shared
  /// secret is the x coordinate of a P-256 Diffie-Hellman, hashed with SHA-1.
  void initLegacy(
      {required String alpha, required String beta, required String omega}) {
    ECPoint serverPoint;
    try {
      serverPoint = p256DecodePoint(decodeTsPublicKey(decodeBase64(omega)));
    } on Object catch (error) {
      throw HandshakeException('the server\'s public key is invalid ($error)');
    }
    final sharedX = p256SharedX(identity.privateScalar, serverPoint);
    final shared =
        Uint8List.fromList(sha1.convert(bigIntToBytes(sharedX, 32)).bytes);
    setSharedSecret(decodeBase64(alpha), decodeBase64(beta), shared);
  }

  /// Completes the exchange on the current path, `initivexpand2`: checks the
  /// server's proof over its license chain, then derives the shared secret
  /// from the chain's last key and the ephemeral key of `clientek`.
  ///
  /// [ephemeralPrivate] is the 32-byte private half of the key pair whose
  /// public half was sent. Throws [HandshakeException] when the proof or the
  /// chain is not valid, in which case the server is not who it claims to be.
  void initExpanded({
    required String license,
    required String omega,
    required String proof,
    required String beta,
    required Uint8List ephemeralPrivate,
  }) {
    if (_alpha.isEmpty) {
      throw const HandshakeException(
          'initivexpand2 arrived before clientinitiv was sent');
    }

    final licenseBytes = decodeBase64(license);
    ECPoint serverPoint;
    try {
      serverPoint = p256DecodePoint(decodeTsPublicKey(decodeBase64(omega)));
    } on Object catch (error) {
      throw HandshakeException('the server\'s public key is invalid ($error)');
    }
    if (!p256Verify(serverPoint, licenseBytes, decodeBase64(proof))) {
      throw const HandshakeException(
          'the server\'s license proof is not valid');
    }

    Uint8List shared;
    try {
      final chainKey = parseLicenses(licenseBytes).deriveKey();
      // The helper ends with the SHA-512 the protocol applies to the point.
      shared = curveSharedSecret(chainKey, ephemeralPrivate);
    } on Object catch (error) {
      throw HandshakeException('the server\'s license is invalid ($error)');
    }
    setSharedSecret(_alpha, decodeBase64(beta), shared);
  }

  /// Builds the IV from the client's [alpha], the server's [beta] and the
  /// [sharedKey], and completes the exchange.
  ///
  /// The values come from the server, so a length that does not fit is
  /// refused rather than padded: alpha must be 10 bytes, beta at least one,
  /// and the key as long as the IV.
  void setSharedSecret(Uint8List alpha, Uint8List beta, Uint8List sharedKey) {
    if (alpha.length != alphaSize ||
        beta.isEmpty ||
        alphaSize + beta.length > sharedKey.length) {
      throw const HandshakeException(
          'alpha, beta and the shared secret do not fit together');
    }
    final iv = Uint8List(alphaSize + beta.length);
    for (var i = 0; i < alphaSize; i++) {
      iv[i] = sharedKey[i] ^ alpha[i];
    }
    for (var i = 0; i < beta.length; i++) {
      iv[alphaSize + i] = sharedKey[alphaSize + i] ^ beta[i];
    }

    // Keys derive from the IV, so none computed for an earlier IV applies.
    _keys.clear();
    _iv = iv;
    _fakeSignature = Uint8List.fromList(sha1.convert(iv).bytes.sublist(0, 8));
    _complete = true;
  }

  /// The key and nonce of a packet.
  ///
  /// [dummy] selects the placeholder, which is public: the client uses it
  /// until the exchange completes and for the acknowledgement of `clientek`.
  KeyNonce getKeyNonce({
    required bool fromServer,
    required int packetId,
    required int generation,
    required int packetType,
    required bool dummy,
  }) {
    if (dummy) {
      return (
        key: Uint8List.fromList(dummyKey),
        nonce: Uint8List.fromList(dummyNonce)
      );
    }
    if (!_complete) {
      throw const HandshakeException(
          'there is no session key before the exchange completes');
    }

    final cacheKey =
        (fromServer ? 1 << 41 : 0) | ((packetType & 0x0f) << 32) | generation;
    var keyNonce = _keys[cacheKey];
    if (keyNonce == null) {
      final input = Uint8List(6 + _iv.length);
      input[0] = fromServer ? 0x30 : 0x31;
      input[1] = packetType & 0x0f;
      setBe32(input, 2, generation);
      input.setAll(6, _iv);
      final digest = sha256.convert(input).bytes;
      keyNonce = (
        key: Uint8List.fromList(digest.sublist(0, 16)),
        nonce: Uint8List.fromList(digest.sublist(16, 32)),
      );
      _keys[cacheKey] = keyNonce;
    }

    // The packet id is mixed into the key, so no two packets of a class
    // share a key and nonce pair.
    final key = Uint8List.fromList(keyNonce.key);
    key[0] ^= (packetId >> 8) & 0xff;
    key[1] ^= packetId & 0xff;
    return (key: key, nonce: Uint8List.fromList(keyNonce.nonce));
  }

  /// Protects a client packet. The [header] is authenticated but not
  /// encrypted. Init1 packets are sent as they are, with a fixed tag.
  EaxEncrypted encrypt({
    required int packetType,
    required int packetId,
    required int generation,
    required List<int> header,
    required List<int> plaintext,
    required bool dummy,
    required bool unencrypted,
  }) {
    if (packetType == PacketTypes.init1) {
      return (ciphertext: Uint8List.fromList(plaintext), tag: init1Tag);
    }
    if (unencrypted) {
      return (ciphertext: Uint8List.fromList(plaintext), tag: fakeSignature);
    }
    final keyNonce = getKeyNonce(
      fromServer: false,
      packetId: packetId,
      generation: generation,
      packetType: packetType,
      dummy: dummy,
    );
    return eaxEncrypt(keyNonce.key, keyNonce.nonce, header, plaintext);
  }

  /// Opens a server packet. Throws [EaxTagMismatch] for an encrypted packet
  /// that does not authenticate and [FakeSignatureMismatch] for an unencrypted
  /// one whose tag is not the placeholder.
  Uint8List decrypt({
    required int packetType,
    required int packetId,
    required int generation,
    required List<int> header,
    required List<int> ciphertext,
    required List<int> tag,
    required bool dummy,
    required bool unencrypted,
  }) {
    if (packetType == PacketTypes.init1) return Uint8List.fromList(ciphertext);
    if (unencrypted) {
      var difference = 0;
      for (var i = 0; i < 8 && i < tag.length; i++) {
        difference |= tag[i] ^ _fakeSignature[i];
      }
      if (tag.length < 8 || difference != 0) {
        throw const FakeSignatureMismatch();
      }
      return Uint8List.fromList(ciphertext);
    }
    final keyNonce = getKeyNonce(
      fromServer: true,
      packetId: packetId,
      generation: generation,
      packetType: packetType,
      dummy: dummy,
    );
    return eaxDecrypt(keyNonce.key, keyNonce.nonce, header, ciphertext, tag);
  }
}

/// The shared secret of the current handshake path: the ephemeral private key
/// times the chain's last key, negated, encoded and hashed with SHA-512.
///
/// The private key is used as it is, clamped but not reduced modulo the group
/// order: the server's key can have a small-order component, which reducing
/// would drop.
Uint8List curveSharedSecret(Uint8List chainKey, Uint8List ephemeralPrivate) {
  if (chainKey.length != 32 || ephemeralPrivate.length != 32) {
    throw const HandshakeException('a 32-byte key was expected');
  }
  final privateCopy = Uint8List.fromList(ephemeralPrivate);
  privateCopy[31] &= 0x7f;
  final scalar = bigIntFromBytesLe(privateCopy);

  final point = EdPoint.decode(chainKey).negate();
  final shared = point.scalarMult(scalar).encode();
  shared[31] ^= 0x80;
  return Uint8List.fromList(sha512.convert(shared).bytes);
}
