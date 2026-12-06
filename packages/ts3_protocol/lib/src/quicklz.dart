/// QuickLZ level 1 decompression, as the server compresses large commands.
///
/// A compressed command starts with a flags byte: bit 0 says the data is
/// compressed, bit 1 selects a 9-byte header over a 3-byte one and bits 2
/// and 3 give the level, which is always 1 here. What follows is a stream of
/// 32-bit control words, read least significant bit first: a 1 bit
/// introduces a back-reference of two or three bytes, a 0 bit a literal. The
/// top bit of a word is never a token: once it is the only bit left, the
/// next word follows. Control words come where the token count puts them,
/// even between the last literals of a block, so the stream is read token
/// by token to the end.
///
/// The input comes from the network, so every read and every reference is
/// checked, and malformed input throws [QuickLzException] instead of reading
/// out of range or returning a partly filled buffer.
library;

import 'dart:typed_data';

import 'bytes.dart';

/// The largest decompressed command accepted.
const int maxDecompressedSize = 1 << 20;

/// The most a level-1 block may expand: a back-reference yields at most 255
/// bytes for two, plus a control bit.
const int _maxExpansion = 128;

const int _tableSize = 4096;
const int _headerLong = 9;

/// A compressed block that cannot be decompressed.
class QuickLzException implements Exception {
  const QuickLzException(this.message);

  final String message;

  @override
  String toString() => 'QuickLZ: $message';
}

/// Decompresses a QuickLZ level 1 block. A block that is not compressed is
/// returned as it is stored.
Uint8List quickLzDecompress(Uint8List data) {
  if (data.length < 3) throw const QuickLzException('the block is too short');

  final flags = data[0];
  if ((flags >> 2) & 0x03 != 1) {
    throw const QuickLzException('only level 1 is supported');
  }
  final long = flags & 0x02 != 0;
  final headerLength = long ? _headerLong : 3;
  if (data.length < headerLength) {
    throw const QuickLzException('the block is too short for its header');
  }
  final size = long ? le32(data, 5) : data[2];
  if (size > maxDecompressedSize) {
    throw QuickLzException(
        'the block declares $size bytes, more than $maxDecompressedSize');
  }

  if (flags & 0x01 == 0) {
    if (headerLength + size > data.length) {
      throw const QuickLzException(
          'the stored block is shorter than it declares');
    }
    return Uint8List.sublistView(data, headerLength, headerLength + size);
  }
  if (size > (data.length - headerLength) * _maxExpansion) {
    throw const QuickLzException(
        'the block declares more than it can expand to');
  }

  final output = Uint8List(size);
  final table = Int32List(_tableSize);
  var control = 1;
  var source = headerLength;
  var destination = 0;
  var hashed = 0;

  while (destination < size) {
    if (control == 1) {
      if (source + 4 > data.length) {
        throw const QuickLzException('the block ends early');
      }
      control = le32(data, source);
      source += 4;
    }

    if (control & 1 != 0) {
      // A back-reference: the hash of the match in the high 12 bits of two
      // bytes, its length in the low 4, or in the byte after when they are 0.
      control >>= 1;
      if (source + 2 > data.length) {
        throw const QuickLzException('the block ends early');
      }
      final first = data[source];
      final second = data[source + 1];
      source += 2;

      final hash = (first >> 4) | (second << 4);
      var length = first & 0x0f;
      if (length != 0) {
        length += 2;
      } else {
        if (source >= data.length) {
          throw const QuickLzException('the block ends early');
        }
        length = data[source];
        source++;
      }

      final offset = table[hash];
      // A copy may overlap its own output, so only its start must precede it.
      if (offset >= destination) {
        throw const QuickLzException(
            'a back-reference points ahead of the output');
      }
      if (destination + length > size) {
        throw const QuickLzException(
            'a back-reference overruns the declared size');
      }
      for (var i = 0; i < length; i++) {
        output[destination++] = output[offset + i];
      }

      _hashOutput(output, table, hashed, destination + 1 - length);
      hashed = destination;
    } else {
      // A literal.
      control >>= 1;
      if (source >= data.length) {
        throw const QuickLzException('the block ends early');
      }
      output[destination++] = data[source++];
      final end = destination - 2 < 0 ? 0 : destination - 2;
      _hashOutput(output, table, hashed, end);
      if (hashed < end) hashed = end;
    }
  }

  if (destination != size) throw const QuickLzException('the block ends early');
  return output;
}

/// Enters the three-byte sequences that start before [end] into the hash
/// table, so later back-references can name them.
void _hashOutput(Uint8List output, Int32List table, int from, int end) {
  var position = from;
  while (position < end) {
    if (position + 3 > output.length) break;
    final value = output[position] |
        (output[position + 1] << 8) |
        (output[position + 2] << 16);
    table[((value >> 12) ^ value) & 0xfff] = position;
    position++;
  }
}
