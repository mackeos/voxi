/// Loading the recorded vectors.
///
/// The vectors under `test/vectors/` are what other implementations produced
/// for fixed inputs: the reference TypeScript client (see `PROVENANCE.md` in
/// the repository root), PyCryptodome, the original QuickLZ and RFC 4493.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ts3_protocol/ts3_protocol.dart';

/// The parsed contents of `test/vectors/[name].json`.
dynamic vectors(String name) =>
    jsonDecode(File('test/vectors/$name.json').readAsStringSync());

/// A list of hexadecimal digits as bytes.
Uint8List hex(String text) => fromHex(text);

/// Bytes as lowercase hexadecimal digits.
String hexOf(List<int> bytes) => toHex(bytes);

/// A [Random] that hands out the bytes of [bytes] in order.
///
/// Used to make a choice the code draws at random, such as the IV's alpha,
/// take a recorded value.
class ByteRandom implements Random {
  ByteRandom(this.bytes);

  final List<int> bytes;
  int _position = 0;

  int _next() {
    final value = bytes[_position % bytes.length];
    _position++;
    return value & 0xff;
  }

  @override
  int nextInt(int max) => _next() % max;

  @override
  bool nextBool() => _next() & 1 == 1;

  @override
  double nextDouble() => _next() / 256;
}

/// Bytes from a deterministic generator, for tests of their own.
class SeededRandom implements Random {
  SeededRandom(this.seed);

  int seed;

  int _next() {
    seed = (seed * 1664525 + 1013904223) & 0xffffffff;
    return seed >> 24;
  }

  /// [count] bytes from the generator.
  Uint8List bytes(int count) =>
      Uint8List.fromList(List<int>.generate(count, (_) => _next()));

  @override
  int nextInt(int max) => _next() % max;

  @override
  bool nextBool() => _next() & 1 == 1;

  @override
  double nextDouble() => _next() / 256;
}

/// The parameters of [command], a line of one row.
Map<String, String> paramsOf(String command) => parseCommand(command)!.params;

/// The bytes of a string.
Uint8List utf8Bytes(String text) => Uint8List.fromList(utf8.encode(text));
