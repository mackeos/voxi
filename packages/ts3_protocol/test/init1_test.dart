/// The Init1 steps, the puzzle and the first key-exchange packet, against the
/// reference client's answers to the same packets.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'support/vectors.dart';

void main() {
  final reference = vectors('reference_vectors');
  final section = reference['init1'] as Map<String, Object?>;

  group('the steps before the puzzle', () {
    for (final name in ['step0', 'step1', 'step2']) {
      final step = section[name] as Map<String, Object?>;
      final server = hex(step['server'] as String);

      test('$name is answered as the reference answers it', () {
        final result = respondToInit1(server);
        expect(result, isA<Init1Reply>());
        final reply = result as Init1Reply;
        expect(hexOf(reply.bytes), step['client']);
        // The answer to step 1 carries the version; the answer to step 2 is
        // the client's step 3 and starts with that number.
        if (name == 'step1') {
          expect(be32(reply.bytes), initVersion);
          expect(reply.bytes[4], 2);
        }
      });
    }

    test('step 0 echoes the server\'s number, byte-swapped', () {
      final server =
          hex((section['step0'] as Map<String, Object?>)['server'] as String);
      final reply = (respondToInit1(server) as Init1Reply).bytes;
      expect(reply.length, 21);
      expect(reply[0], 1);
      expect(reply.sublist(1, 17), everyElement(0));
      // Little-endian at 9 in the packet, big-endian at 17 in the answer.
      expect(hexOf(reply.sublist(17, 21)),
          hexOf(server.sublist(9, 13).reversed.toList()));
      expect(hexOf(reply.sublist(17, 21)), '12345678');
    });

    test('step 1 echoes the server\'s 20 bytes behind the version', () {
      final server =
          hex((section['step1'] as Map<String, Object?>)['server'] as String);
      final reply = (respondToInit1(server) as Init1Reply).bytes;
      expect(reply.length, 25);
      expect(reply[4], 2);
      expect(reply.sublist(5), server.sublist(1));
    });

    test('step 2 is answered with a puzzle of level one', () {
      final server =
          hex((section['step2'] as Map<String, Object?>)['server'] as String);
      expect(server.length, 25);
      final reply = (respondToInit1(server) as Init1Reply).bytes;
      expect(reply.length, 233);
      expect(reply[0], 3);
      expect(reply.sublist(1, 64), everyElement(0));
      expect(reply[64], 1);
      expect(reply.sublist(65, 128), everyElement(0));
      expect(reply[128], 1);
      // x is 1, n is 1 and the puzzle level is 1.
      expect(reply.sublist(129, 133), [0, 0, 0, 1]);
    });

    test('a restart is reported, not answered', () {
      expect(respondToInit1(hex(section['restart'] as String)),
          isA<Init1RestartRequested>());
    });

    test('the recorded packets are ignored', () {
      final ignored = section['ignored'] as List;
      expect(ignored.length, 3);
      for (final packet in ignored.cast<String>()) {
        expect(respondToInit1(hex(packet)), isA<Init1Ignored>(),
            reason: packet);
      }
    });

    test('a step of the wrong length is ignored', () {
      for (final step in [0, 1, 2, 3]) {
        final lengths = {
          0: [20, 22, 25],
          1: [20, 22],
          2: [21, 24, 26],
          3: [21, 232, 234],
        };
        for (final length in lengths[step]!) {
          final packet = Uint8List(length);
          packet[0] = step;
          expect(
            respondToInit1(packet),
            isA<Init1Ignored>(),
            reason: 'step $step, $length bytes',
          );
        }
      }
    });

    test('a step that does not exist is ignored', () {
      for (final step in [4, 5, 42, 0x80, 0xff]) {
        expect(respondToInit1(Uint8List.fromList([step, 0, 0])),
            isA<Init1Ignored>());
      }
    });

    test(
        'the client\'s first packet states the version, the time and random bytes',
        () {
      final random = ByteRandom(utf8Bytes('random-bytes'));
      final packet = init1ClientStep0(nowSeconds: 0x5a5a5a5a, random: random);
      expect(packet.length, init1StepLength);
      expect(be32(packet), initVersion);
      expect(packet[4], 0);
      expect(be32(packet, 5), 0x5a5a5a5a);
      expect(utf8.decode(packet.sublist(9, 13)), 'rand');
      expect(packet.sublist(13), everyElement(0));
    });
  });

  group('the puzzle', () {
    final puzzles = reference['puzzles'] as List;

    for (final puzzle in puzzles.cast<Map<String, Object?>>()) {
      final level = puzzle['level'] as int;
      test('level $level is solved as the reference solves it', () {
        final data = Uint8List.fromList([
          3,
          ...hex(puzzle['x'] as String),
          ...hex(puzzle['n'] as String),
        ]);
        expect(hexOf(solveRsaChallenge(data, level: level)), puzzle['y']);
      });
    }

    test('level one squares once', () {
      // 7 squared modulo 100 is 49.
      final data = Uint8List(129);
      data[64] = 7;
      data[128] = 100;
      // The answer is as wide as the modulus.
      expect(hexOf(solveRsaChallenge(data, level: 1)), '${'00' * 63}31');
    });

    test('level zero returns the number as it is', () {
      final puzzle = puzzles[0] as Map<String, Object?>;
      expect(puzzle['level'], 0);
      expect(puzzle['y'], puzzle['x']);
    });

    test('a level above the limit is refused before any work is done', () {
      expect(
        () => solveRsaChallenge(Uint8List(129), level: maxChallengeLevel + 1),
        throwsA(isA<PuzzleTooHardException>()),
      );
      expect(
        () => solveRsaChallenge(Uint8List(129), level: 0x7fffffff),
        throwsA(
          isA<PuzzleTooHardException>()
              .having((e) => e.level, 'level', 0x7fffffff),
        ),
      );
    });

    test('a modulus of zero is refused', () {
      expect(
        () => solveRsaChallenge(Uint8List(129), level: 1),
        throwsA(isA<HandshakeException>()),
      );
    });

    test('a negative level is refused', () {
      expect(
        () => solveRsaChallenge(Uint8List(129), level: -1),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('the challenge', () {
    final challenge = section['challenge'] as Map<String, Object?>;
    final server = hex(challenge['server'] as String);

    test('is reported with its level', () {
      final result = respondToInit1(server);
      expect(result, isA<Init1ChallengeReceived>());
      final received = result as Init1ChallengeReceived;
      // The level is the big-endian number behind x and n; this puzzle was
      // recorded at level zero.
      expect(received.level, 0);
      expect(be32(server, 129), 0);
      expect(hexOf(received.data), challenge['server']);
      expect(received.data.length, init1ChallengeLength);
    });

    test('the answer echoes the challenge and ends in clientinitiv', () {
      final received = respondToInit1(server) as Init1ChallengeReceived;
      final command = parseCommand(challenge['command'] as String)!;
      final answer = init1ClientStep4(
        serverData: received.data,
        answer: solveRsaChallenge(received.data, level: received.level),
        alpha: decodeBase64(command.params['alpha']!),
        omega: command.params['omega']!,
      );

      // Everything before the command depends on the challenge alone.
      final fixed = init1ClientStep4(
        serverData: received.data,
        answer: solveRsaChallenge(received.data, level: received.level),
        alpha: Uint8List(alphaSize),
        omega: '',
      );
      final prefix = 5 + 232 + 64;
      expect(hexOf(answer.sublist(0, prefix)), challenge['answerPrefix']);
      expect(hexOf(fixed.sublist(0, prefix)), challenge['answerPrefix']);

      expect(utf8.decode(answer.sublist(prefix)), challenge['command']);
      expect(command.name, 'clientinitiv');
      expect(command.params['ot'], '1');
      expect(command.params['ip'], '');
      expect(be32(answer), initVersion);
      expect(answer[4], 4);
      expect(answer.sublist(5, 5 + 232), server.sublist(1, 233));
    });

    test('a level read at another offset is not the puzzle\'s', () {
      // The level is the four bytes at 129; x and n take 64 each after the
      // step byte.
      final other = Uint8List.fromList(server);
      other[132] = 3;
      expect((respondToInit1(other) as Init1ChallengeReceived).level, 3);
    });
  });
}
