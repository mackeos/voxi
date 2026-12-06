/// The server's license chain and the key it derives.
///
/// A server proves what it is with a chain of signed blocks, in the `l`
/// parameter of `initivexpand2`. Each block carries an Ed25519 point, the one
/// of the block before it, and validity dates; the chain starts from a fixed
/// root key. The session key is derived by walking the chain: each block
/// turns the running key into the next one with one point multiplication.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../bytes.dart';
import 'ed25519.dart';

/// The 32-byte root key every license chain starts from.
final Uint8List licenseRootKey = fromHex(
  'cd0de2aed46345509a7e3cfd8f68b3dc7555b29dccec73cd18750f993812408a',
);

/// The most blocks a chain may have. Real chains have two or three; every
/// block costs a point multiplication, so a long chain would hold the client.
const int maxLicenseBlocks = 8;

/// The smallest block, in bytes: kind, key, type, two dates.
const int _minBlockLength = 42;

/// Seconds to add to the dates of a block to get Unix time.
const int _unixOffset = 0x50e22700;

/// Thrown for a chain that is not one, or not one this client can use.
class InvalidLicenseException implements Exception {
  const InvalidLicenseException(this.message);

  final String message;

  @override
  String toString() => 'invalid license: $message';
}

/// What a block of the chain says about its key.
enum LicenseBlockType {
  /// A key that signed the block after it.
  intermediate(0),

  /// The server's key.
  server(2),

  /// A TeamSpeak 6 server's key.
  ts5Server(8),

  /// A key used for one session only.
  ephemeral(32);

  const LicenseBlockType(this.code);

  /// The byte on the wire.
  final int code;

  static LicenseBlockType? fromCode(int code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    return null;
  }
}

/// One block of a license chain.
class LicenseBlock {
  const LicenseBlock({
    required this.key,
    required this.hash,
    required this.type,
    required this.issuer,
    required this.serverType,
    required this.notValidBefore,
    required this.notValidAfter,
    this.properties = const [],
  });

  /// The block's point, 32 bytes.
  final Uint8List key;

  /// The first 32 bytes of SHA-512 over the block, key included.
  final Uint8List hash;

  final LicenseBlockType type;

  /// Who issued the block, for the types that name one.
  final String issuer;

  /// The kind of server, for the server types.
  final int serverType;

  /// Unix seconds; the dates are `u32` on the wire, so they end in 2106.
  final DateTime notValidBefore;
  final DateTime notValidAfter;

  /// The length-prefixed properties of a TeamSpeak 6 block.
  final List<Uint8List> properties;
}

/// A parsed chain.
class LicenseChain {
  const LicenseChain(this.blocks);

  final List<LicenseBlock> blocks;

  /// The key at the end of the chain, 32 bytes: what the session key is
  /// derived from.
  Uint8List deriveKey() {
    var round = Uint8List.fromList(licenseRootKey);
    for (final block in blocks) {
      round = deriveKeyFromBlock(block, round);
    }
    return round;
  }
}

/// Parses the `l` parameter of `initivexpand2`, after base64 decoding.
LicenseChain parseLicenses(Uint8List data) {
  if (data.isEmpty) throw const InvalidLicenseException('the license is empty');
  if (data[0] != 1) {
    throw InvalidLicenseException('unsupported license version ${data[0]}');
  }

  final blocks = <LicenseBlock>[];
  var offset = 1;
  while (offset < data.length) {
    if (blocks.length == maxLicenseBlocks) {
      throw const InvalidLicenseException(
        'the chain is longer than $maxLicenseBlocks blocks',
      );
    }
    final (block, consumed) = _parseBlock(data, offset);
    if (consumed < _minBlockLength) {
      // No type of block is shorter than its head; a parser that consumed
      // less would never reach the end of the chain.
      throw const InvalidLicenseException('a block is too short');
    }
    blocks.add(block);
    offset += consumed;
  }
  return LicenseChain(blocks);
}

(LicenseBlock, int) _parseBlock(Uint8List data, int start) {
  if (data.length - start < _minBlockLength) {
    throw const InvalidLicenseException('a block is too short');
  }
  if (data[start] != 0) {
    throw InvalidLicenseException('unknown key kind ${data[start]}');
  }
  final type = LicenseBlockType.fromCode(data[start + 33]);
  if (type == null) {
    throw InvalidLicenseException('unknown block type ${data[start + 33]}');
  }

  final notValidBefore = DateTime.fromMillisecondsSinceEpoch(
    (be32(data, start + 34) + _unixOffset) * 1000,
  );
  final notValidAfter = DateTime.fromMillisecondsSinceEpoch(
    (be32(data, start + 38) + _unixOffset) * 1000,
  );
  if (notValidAfter.isBefore(notValidBefore)) {
    throw const InvalidLicenseException('the dates are in the wrong order');
  }

  final key = sliceBytes(data, start + 1, start + 33);
  final issuerStart = switch (type) {
    LicenseBlockType.intermediate => 46,
    LicenseBlockType.server => 47,
    _ => 0,
  };

  var properties = <Uint8List>[];
  var payloadLength = 0;
  switch (type) {
    case LicenseBlockType.intermediate:
    case LicenseBlockType.server:
      // The issuer ends at the first zero byte, which counts towards the
      // block like the text does.
      final terminator = data.indexOf(0, start + issuerStart);
      if (terminator < 0) {
        throw const InvalidLicenseException('the issuer is not terminated');
      }
      payloadLength = terminator - start + 1;
    case LicenseBlockType.ts5Server:
      var position = start + 44;
      final count = data[start + 43];
      properties = <Uint8List>[];
      for (var i = 0; i < count; i++) {
        if (position >= data.length) {
          throw const InvalidLicenseException('a property is too short');
        }
        final length = data[position++];
        if (position + length > data.length) {
          throw const InvalidLicenseException('a property is too short');
        }
        properties.add(sliceBytes(data, position, position + length));
        position += length;
      }
      payloadLength = position - start;
    case LicenseBlockType.ephemeral:
      // The head is the whole block.
      payloadLength = _minBlockLength;
  }

  final end = start + payloadLength;
  if (end > data.length) {
    throw const InvalidLicenseException('a block is longer than the license');
  }

  final digest = sha512.convert(sliceBytes(data, start + 1, end)).bytes;
  return (
    LicenseBlock(
      key: key,
      hash: Uint8List.fromList(digest.sublist(0, 32)),
      type: type,
      issuer: issuerStart == 0
          ? ''
          : utf8.decode(
              data.sublist(start + issuerStart, start + payloadLength - 1),
              allowMalformed: true,
            ),
      serverType:
          type == LicenseBlockType.server || type == LicenseBlockType.ts5Server
              ? data[start + 42]
              : 0,
      notValidBefore: notValidBefore,
      notValidAfter: notValidAfter,
      properties: List.unmodifiable(properties),
    ),
    payloadLength,
  );
}

/// The next key of the chain, given a block and the key before it.
///
/// The block's hash is clamped and read as a little-endian number, which is
/// used as it is: a server's point need not be in the prime-order subgroup,
/// where reducing the number modulo the group order would change the result.
Uint8List deriveKeyFromBlock(LicenseBlock block, Uint8List parent) {
  final scalarBytes = Uint8List.fromList(block.hash);
  clampScalar(scalarBytes);
  final scalar = bigIntFromBytesLe(scalarBytes);

  final blockPoint = EdPoint.decode(block.key).negate();
  final parentPoint = EdPoint.decode(parent).negate();
  final result = (blockPoint.scalarMult(scalar) + parentPoint).encode();
  result[31] ^= 0x80;
  return result;
}
