/// AES-128 in EAX mode as the protocol uses it: a 64-bit tag.
///
/// EAX is AES-CTR for confidentiality and OMAC* (CMAC over a one-block
/// prefix naming the input: 0 for the nonce, 1 for the header, 2 for the
/// ciphertext) for authenticity. The protocol keeps the first 8 bytes of the
/// 16-byte tag.
library;

import 'dart:typed_data';

import 'package:pointycastle/api.dart';
import 'package:pointycastle/block/aes.dart';

/// Thrown when a packet's authentication tag does not match its content.
class EaxTagMismatch implements Exception {
  const EaxTagMismatch();

  @override
  String toString() => 'EAX tag mismatch';
}

const int _blockSize = 16;

/// The tag length the protocol uses.
const int eaxTagSize = 8;

/// A raw AES-128 block cipher under one key.
class Aes128 {
  Aes128(List<int> key) {
    if (key.length != 16) {
      throw ArgumentError('AES-128 needs a 16-byte key, got ${key.length}');
    }
    _engine.init(true, KeyParameter(Uint8List.fromList(key)));
  }

  final AESEngine _engine = AESEngine();

  /// Encrypts one 16-byte block into a fresh buffer.
  Uint8List encryptBlock(List<int> block) {
    final input = block is Uint8List ? block : Uint8List.fromList(block);
    final output = Uint8List(_blockSize);
    _engine.processBlock(input, 0, output, 0);
    return output;
  }
}

/// AES-CMAC of [message] per RFC 4493.
Uint8List aesCmac(Aes128 aes, List<int> message) {
  final (k1, k2) = _subkeys(aes);
  final length = message.length;

  // The message is split into 16-byte blocks; an incomplete last block is
  // padded with a single 1 bit and XORed with K2, a complete one with K1.
  final complete = length > 0 && length % _blockSize == 0;
  final blockCount = length == 0 ? 1 : (length + _blockSize - 1) ~/ _blockSize;

  var chain = Uint8List(_blockSize);
  var position = 0;
  for (var block = 1; block < blockCount; block++) {
    chain = aes.encryptBlock(_xor(chain, message, position));
    position += _blockSize;
  }

  final last = Uint8List(_blockSize);
  for (var i = 0; position + i < length; i++) {
    last[i] = message[position + i];
  }
  if (!complete) last[length - position] = 0x80;
  final subkey = complete ? k1 : k2;
  for (var i = 0; i < _blockSize; i++) {
    last[i] ^= subkey[i];
  }
  return aes.encryptBlock(_xor(chain, last, 0));
}

/// The CMAC subkeys K1 and K2, derived from the encryption of a zero block.
(Uint8List, Uint8List) _subkeys(Aes128 aes) {
  final l = aes.encryptBlock(Uint8List(_blockSize));
  var k1 = _double(l);
  if (l[0] & 0x80 != 0) k1 = _xorByte(k1, 0x87);
  var k2 = _double(k1);
  if (k1[0] & 0x80 != 0) k2 = _xorByte(k2, 0x87);
  return (k1, k2);
}

Uint8List _double(Uint8List block) {
  final out = Uint8List(_blockSize);
  var carry = 0;
  for (var i = _blockSize - 1; i >= 0; i--) {
    out[i] = ((block[i] << 1) | carry) & 0xff;
    carry = block[i] >> 7;
  }
  return out;
}

Uint8List _xorByte(Uint8List block, int value) {
  final out = Uint8List.fromList(block);
  out[_blockSize - 1] ^= value;
  return out;
}

/// `a XOR b` (b read from [offset]), into a fresh buffer.
Uint8List _xor(List<int> a, List<int> b, int offset) {
  final out = Uint8List(_blockSize);
  for (var i = 0; i < _blockSize; i++) {
    out[i] = a[i] ^ b[offset + i];
  }
  return out;
}

/// OMAC* of [data]: CMAC over a zero block whose last byte is [tagByte].
Uint8List _omacStar(Aes128 aes, int tagByte, List<int> data) {
  final input = Uint8List(_blockSize + data.length);
  input[_blockSize - 1] = tagByte;
  input.setAll(_blockSize, data);
  return aesCmac(aes, input);
}

/// AES-CTR over [data], the counter starting at [counterBlock] and running
/// up as one 128-bit big-endian number.
Uint8List _ctr(Aes128 aes, Uint8List counterBlock, List<int> data) {
  final out = Uint8List(data.length);
  final counter = Uint8List.fromList(counterBlock);
  var carry = 0;
  for (var position = 0; position < data.length; position += _blockSize) {
    if (position > 0) {
      carry = 1;
      for (var i = _blockSize - 1; i >= 0 && carry != 0; i--) {
        final sum = counter[i] + carry;
        counter[i] = sum & 0xff;
        carry = sum >> 8;
      }
    }
    final keystream = aes.encryptBlock(counter);
    final end = (position + _blockSize < data.length)
        ? position + _blockSize
        : data.length;
    for (var i = position; i < end; i++) {
      out[i] = data[i] ^ keystream[i - position];
    }
  }
  return out;
}

/// The result of an EAX encryption: the ciphertext and the full 16-byte tag.
typedef EaxEncrypted = ({Uint8List ciphertext, Uint8List tag});

/// Encrypts [plaintext] under [key] with [nonce], authenticating [header]
/// as associated data.
EaxEncrypted eaxEncrypt(
  List<int> key,
  List<int> nonce,
  List<int> header,
  List<int> plaintext,
) {
  final aes = Aes128(key);
  final nStar = _omacStar(aes, 0, nonce);
  final hStar = _omacStar(aes, 1, header);
  final ciphertext = _ctr(aes, nStar, plaintext);
  final cStar = _omacStar(aes, 2, ciphertext);
  final tag = Uint8List(_blockSize);
  for (var i = 0; i < _blockSize; i++) {
    tag[i] = nStar[i] ^ hStar[i] ^ cStar[i];
  }
  return (ciphertext: ciphertext, tag: tag);
}

/// Decrypts [ciphertext] after checking [tag] (its first [eaxTagSize] bytes
/// are used). Throws [EaxTagMismatch] when the tag does not match.
Uint8List eaxDecrypt(
  List<int> key,
  List<int> nonce,
  List<int> header,
  List<int> ciphertext,
  List<int> tag,
) {
  final aes = Aes128(key);
  final nStar = _omacStar(aes, 0, nonce);
  final hStar = _omacStar(aes, 1, header);
  final cStar = _omacStar(aes, 2, ciphertext);

  var difference = 0;
  for (var i = 0; i < eaxTagSize; i++) {
    final expected = nStar[i] ^ hStar[i] ^ cStar[i];
    difference |= expected ^ tag[i];
  }
  if (difference != 0) throw const EaxTagMismatch();

  return _ctr(aes, nStar, ciphertext);
}
