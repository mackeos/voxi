/// The Init1 handshake that precedes the key exchange.
///
/// The first packets of a connection are not encrypted: each side states the
/// version of the protocol it speaks, and the server hands the client a
/// puzzle, a number to square a great many times modulo another. The answer
/// goes out with the client's first key-exchange command attached.
///
/// A packet's payload starts with a step number, which says which answer it
/// expects:
///
/// ```text
/// start   client: version (u32) | 0x00 | time (u32) | random (4) | zeros (8)
/// step 0  server: version (u32) | 0x00 | time (u32) | random (4) | zeros (4)
///         client: 0x01 | 16 zero bytes | the server's random (u32, big-endian)
/// step 1  server: 0x01 | 16 bytes | a number (u32, little-endian)
///         client: version (u32) | 0x02 | the server's 16 bytes | the number
/// step 2  server: 0x02 | 16 bytes | a number (u32)
///         client: 0x03 | x = 1 (64 bytes) | n = 1 (64 bytes) | level 1 (u32)
/// step 3  server: 0x03 | x (64 bytes) | n (64 bytes) | level (u32) | 100 bytes
///         client: version (u32) | 0x04 | the server's 232 bytes | y (64 bytes)
///                 | the clientinitiv command
/// ```
///
/// `y` is `x` squared `level` times modulo `n`. A server that is under load
/// raises the level, so a client that connects in bursts does proportionally
/// more work than one that connects now and then.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'bytes.dart';
import 'command.dart';
import 'errors.dart';

/// The protocol version the client states, which also selects the handshake
/// above: the one of a 3.5-era official client.
const int initVersion = 1566914096;

/// The most squarings a puzzle may ask for. Four times the highest level the
/// reference implementations report seeing; a server asking more is refused.
const int maxChallengeLevel = 4000000;

/// The length of the server's step 0 and step 1 payloads, and of the client's
/// answer to step 0.
const int init1StepLength = 21;

/// The length of the server's step 2 payload and of the client's answer to
/// step 1: a 21-byte payload in front of the client's 4-byte version.
const int init1NumberedStepLength = 25;

/// The length of the server's step 3 payload.
const int init1ChallengeLength = 233;

/// The step the server uses to tell the client to start over, and the value
/// of an empty payload.
const int init1Restart = 0x7f;

/// What the client answers a server Init1 packet with.
sealed class Init1Result {
  const Init1Result();
}

/// The packet expects no answer: a step that is not one of the above, or one
/// of the wrong length.
class Init1Ignored extends Init1Result {
  const Init1Ignored();
}

/// The server asks the client to start over.
class Init1RestartRequested extends Init1Result {
  const Init1RestartRequested();
}

/// The packet is answered by these bytes.
class Init1Reply extends Init1Result {
  const Init1Reply(this.bytes);

  final Uint8List bytes;
}

/// The server handed its puzzle; the answer is the client's step 4.
class Init1ChallengeReceived extends Init1Result {
  const Init1ChallengeReceived(this.data, this.level);

  /// The server's whole payload, which the answer echoes.
  final Uint8List data;

  /// How many times to square.
  final int level;
}

/// The client's first packet, or its answer to a restart.
///
/// [nowSeconds] is the Unix time; a server may check that it is plausible.
Uint8List init1ClientStep0({required int nowSeconds, required Random random}) {
  final out = Uint8List(init1StepLength);
  setBe32(out, 0, initVersion);
  out[4] = 0x00;
  setBe32(out, 5, nowSeconds & 0xffffffff);
  out.setAll(9, List<int>.generate(4, (_) => random.nextInt(256)));
  return out;
}

/// Decides what to answer a server Init1 payload.
Init1Result respondToInit1(Uint8List data) {
  if (data.isEmpty) return const Init1Ignored();
  switch (data[0]) {
    case init1Restart:
      return const Init1RestartRequested();
    case 0:
      if (data.length != init1StepLength) return const Init1Ignored();
      // The server's number is little-endian where it stands and goes back
      // big-endian.
      final number = le32(data, 9);
      final out = Uint8List(21);
      out[0] = 0x01;
      setBe32(out, 17, number);
      return Init1Reply(out);
    case 1:
      if (data.length != init1StepLength) return const Init1Ignored();
      final out = Uint8List(init1NumberedStepLength);
      setBe32(out, 0, initVersion);
      out[4] = 0x02;
      out.setAll(5, data.sublist(1, init1StepLength));
      return Init1Reply(out);
    case 2:
      if (data.length != init1NumberedStepLength) return const Init1Ignored();
      // The client states a puzzle of its own, of level 1, which the server
      // takes no notice of.
      final out = Uint8List(init1ChallengeLength);
      out[0] = 0x03;
      out[64] = 1;
      out[128] = 1;
      setBe32(out, 129, 1);
      return Init1Reply(out);
    case 3:
      if (data.length != init1ChallengeLength) return const Init1Ignored();
      return Init1ChallengeReceived(sliceBytes(data, 0), be32(data, 129));
    default:
      return const Init1Ignored();
  }
}

/// Solves the puzzle: `x` squared [level] times modulo `n`, as 64 bytes.
///
/// A level above [maxChallengeLevel] and a modulus of zero are refused: the
/// first would hold the client for a long time, the second is no puzzle.
Uint8List solveRsaChallenge(Uint8List data, {required int level}) {
  if (level < 0) throw ArgumentError('a puzzle level is not negative');
  if (level > maxChallengeLevel) throw PuzzleTooHardException(level);
  final x = bigIntFromBytes(data.sublist(1, 65));
  final n = bigIntFromBytes(data.sublist(65, 129));
  if (n == BigInt.zero) {
    throw const HandshakeException('the puzzle modulus is zero');
  }

  var y = x;
  for (var i = 0; i < level; i++) {
    y = y * y % n;
  }
  return bigIntToBytes(y, 64);
}

/// The client's step 4: the server's challenge echoed, the answer, and the
/// client's first key-exchange command.
Uint8List init1ClientStep4({
  required Uint8List serverData,
  required Uint8List answer,
  required Uint8List alpha,
  required String omega,
}) {
  final command = Uint8List.fromList(utf8.encode(buildCommand('clientinitiv', {
    'alpha': encodeBase64(alpha),
    'omega': omega,
    'ot': '1',
    'ip': '',
  })));
  final out = Uint8List(5 + 232 + answer.length + command.length);
  setBe32(out, 0, initVersion);
  out[4] = 0x04;
  out.setAll(5, serverData.sublist(1, 233));
  out.setAll(5 + 232, answer);
  out.setAll(5 + 232 + answer.length, command);
  return out;
}
