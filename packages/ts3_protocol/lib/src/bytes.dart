/// Byte helpers shared by the codec, crypto and transport layers.
///
/// Everything here works on plain byte buffers; multi-byte values use the
/// network order (big-endian) the protocol specifies, except where a name
/// says otherwise.
library;

import 'dart:convert';
import 'dart:typed_data';

/// A [Uint8List] copy of [values].
Uint8List bytesOf(List<int> values) => Uint8List.fromList(values);

/// All [parts] in order, as one buffer.
Uint8List concatBytes(Iterable<List<int>> parts) {
  final builder = BytesBuilder(copy: false);
  for (final part in parts) {
    builder.add(part is Uint8List ? part : Uint8List.fromList(part));
  }
  return builder.takeBytes();
}

/// A copied slice of [data].
Uint8List sliceBytes(List<int> data, int start, [int? end]) =>
    Uint8List.fromList(data.sublist(start, end));

/// Lower-case hexadecimal, for tests and diagnostics.
String toHex(List<int> data) =>
    data.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Parses a hexadecimal string; letters of either case are accepted.
Uint8List fromHex(String hex) {
  if (hex.length.isOdd) {
    throw ArgumentError('hexadecimal text has an odd length');
  }
  return Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
}

/// Decodes standard base64 (with or without padding) into a fresh buffer.
Uint8List decodeBase64(String text) =>
    Uint8List.fromList(base64.decode(base64.normalize(text)));

/// Standard base64 of [data], padded.
String encodeBase64(List<int> data) => base64.encode(data);

/// An unsigned 16-bit big-endian value at [offset].
int be16(List<int> bytes, [int offset = 0]) =>
    (bytes[offset] << 8) | bytes[offset + 1];

/// An unsigned 32-bit big-endian value at [offset].
int be32(List<int> bytes, [int offset = 0]) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];

/// An unsigned 32-bit little-endian value at [offset].
int le32(List<int> bytes, [int offset = 0]) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);

/// Writes [value] as an unsigned 16-bit big-endian value.
void setBe16(Uint8List out, int offset, int value) {
  out[offset] = (value >> 8) & 0xff;
  out[offset + 1] = value & 0xff;
}

/// Writes [value] as an unsigned 32-bit big-endian value.
void setBe32(Uint8List out, int offset, int value) {
  out[offset] = (value >> 24) & 0xff;
  out[offset + 1] = (value >> 16) & 0xff;
  out[offset + 2] = (value >> 8) & 0xff;
  out[offset + 3] = value & 0xff;
}

/// [value] as an unsigned 16-bit big-endian buffer.
Uint8List u16Bytes(int value) {
  final out = Uint8List(2);
  setBe16(out, 0, value);
  return out;
}

/// [value] as an unsigned 32-bit big-endian buffer.
Uint8List u32Bytes(int value) {
  final out = Uint8List(4);
  setBe32(out, 0, value);
  return out;
}

/// Interprets [bytes] as an unsigned big-endian integer.
BigInt bigIntFromBytes(List<int> bytes) {
  var result = BigInt.zero;
  for (final byte in bytes) {
    result = (result << 8) | BigInt.from(byte);
  }
  return result;
}

/// [value] as an unsigned big-endian buffer of exactly [size] bytes.
///
/// The low [size] bytes are kept, as the protocol pads from the left.
Uint8List bigIntToBytes(BigInt value, int size) {
  final out = Uint8List(size);
  var rest = value;
  for (var i = size - 1; i >= 0; i--) {
    out[i] = rest.toUnsigned(8).toInt();
    rest >>= 8;
  }
  return out;
}

/// [value] as an unsigned little-endian buffer of exactly [size] bytes.
Uint8List bigIntToBytesLe(BigInt value, int size) {
  final out = Uint8List(size);
  var rest = value;
  for (var i = 0; i < size; i++) {
    out[i] = rest.toUnsigned(8).toInt();
    rest >>= 8;
  }
  return out;
}

/// Interprets [bytes] as an unsigned little-endian integer.
BigInt bigIntFromBytesLe(List<int> bytes) {
  var result = BigInt.zero;
  for (var i = bytes.length - 1; i >= 0; i--) {
    result = (result << 8) | BigInt.from(bytes[i]);
  }
  return result;
}
