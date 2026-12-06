/// The command codec against the reference client's parser and builder.
library;

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'support/vectors.dart';

void main() {
  final reference = vectors('reference_vectors');

  group('parsing', () {
    final samples = reference['commands'] as List;

    for (final sample in samples.cast<Map<String, Object?>>()) {
      final text = sample['text'] as String;
      final shown = text.isEmpty ? '(empty)' : text;

      test('parses $shown as the reference does', () {
        final parsed = parseCommand(text);
        if (sample['name'] == null) {
          expect(parsed, isNull);
        } else {
          expect(parsed, isNotNull);
          expect(parsed!.name, sample['name']);
          expect(parsed.params, sample['params']);
        }
      });

      test('splits $shown into the reference\'s rows', () {
        expect(splitCommandRows(text), sample['rows']);
      });
    }

    test('a line without a name keeps its words as parameters', () {
      final parsed = parseCommand('-1 id=2 msg=invalid')!;
      expect(parsed.name, '');
      expect(parsed.params, {'-1': '', 'id': '2', 'msg': 'invalid'});
    });

    test('a value may hold escaped separators', () {
      final parsed =
          parseCommand(r'client_nickname=Nick\s\p\sfrom\\somewhere')!;
      expect(parsed.params['client_nickname'], r'Nick | from\somewhere');
    });

    test('bytes before the first printable one are skipped', () {
      expect(parseCommand('\u0001\u0002use 1')!.name, 'use');
      expect(parseCommand('\u0001\u0002'), isNull);
      expect(parseCommand('   '), isNull);
      expect(parseCommand(''), isNull);
    });

    test('a command name is letters, digits and underscores', () {
      expect(isCommandName('use'), isTrue);
      expect(isCommandName('clientinitiv'), isTrue);
      expect(isCommandName('s3ft_getpresignedurl'), isTrue);
      expect(isCommandName('A1_b'), isTrue);
      for (final token in ['', 'use 1', 'a-b', 'a.b', 'a=b', 'né', 'naïve']) {
        expect(isCommandName(token), isFalse, reason: token);
      }
    });
  });

  group('splitting rows', () {
    test('a row inherits the fields the row before named', () {
      expect(
        splitCommandRows(
            'clientlist cid=1 client_nickname=a|client_nickname=b'),
        [
          'clientlist cid=1 client_nickname=a',
          'clientlist cid=1 client_nickname=b'
        ],
      );
    });

    test('a field named again takes its new value', () {
      expect(
        splitCommandRows('x a=1|a=2|b=3'),
        ['x a=1', 'x a=2', 'x a=2 b=3'],
      );
    });

    test('empty rows are dropped', () {
      expect(splitCommandRows('x a=1||a=2|'), ['x a=1', 'x a=2']);
    });

    test('a line without a pipe is one row, whatever it holds', () {
      expect(splitCommandRows('a=1 b=2'), ['a=1 b=2']);
      expect(splitCommandRows(''), ['']);
    });

    test('the rows stop inheriting past their budget', () {
      // Each row names one more field, so inherited rows would grow with
      // the square of the line.
      final line = StringBuffer('notifytext ');
      for (var i = 0; i < 400; i++) {
        line.write('|f$i=x');
      }
      final rows = splitCommandRows(line.toString());

      expect(rows.length, 400);
      expect(rows[0], 'notifytext f0=x');
      expect(rows[1], 'notifytext f0=x f1=x');
      // No row is cut: each names the command and its own field.
      expect(rows.last, 'notifytext f399=x');
      for (var i = 0; i < rows.length; i++) {
        expect(rows[i], startsWith('notifytext '));
        expect(rows[i], contains('f$i=x'));
      }
      // The rows together stay within the budget for the line: the rows
      // that inherit take at most the growing budget, the rest repeats the
      // command name per row, so it is bounded by the stopping budget.
      final length = line.length;
      final growLimit = length * 4 < minRowBudget ? minRowBudget : length * 4;
      final stopLimit = growLimit * 2 < length * maxRowAmplification
          ? growLimit * 2
          : length * maxRowAmplification;
      final total = rows.fold<int>(0, (sum, row) => sum + row.length);
      expect(total, lessThanOrEqualTo(stopLimit));
      expect(total, lessThanOrEqualTo(length * maxRowAmplification));
      // Without the budget the rows would be far larger.
      var unlimited = 0;
      for (var i = 0; i < 400; i++) {
        unlimited += 'notifytext '.length;
        for (var j = 0; j <= i; j++) {
          unlimited += 'f$j=x'.length + 1;
        }
      }
      expect(unlimited, greaterThan(total * 4));
      // Inheriting stops somewhere in the middle: the early rows grow, the
      // late ones do not.
      expect(rows[1].length, greaterThan(rows[0].length));
      expect(rows.last.length, lessThan(rows[100].length));
    });

    test('a long line is split into the reference\'s rows', () {
      // The rows as the server sends them: a field left out keeps its value.
      final line = StringBuffer('clientlist cid=0 client_nickname=Name\\s0');
      for (var i = 1; i < 50; i++) {
        line.write('|cid=$i');
        if (i % 2 == 0) line.write(' client_nickname=Name\\s$i');
      }
      final rows = splitCommandRows(line.toString());
      expect(rows.length, 50);
      // A row holds the fields it does not name, then its own.
      expect(rows[1], r'clientlist client_nickname=Name\s0 cid=1');
      // A field the row names itself replaces the inherited one.
      expect(rows[2], r'clientlist cid=2 client_nickname=Name\s2');
      expect(rows[49], endsWith(r'client_nickname=Name\s48 cid=49'));
    });
  });

  group('escaping', () {
    final samples = reference['escapes'] as List;

    for (final sample in samples.cast<Map<String, Object?>>()) {
      test('${sample['text']} is escaped as the reference escapes it', () {
        expect(escapeText(sample['text'] as String), sample['escaped']);
        expect(unescapeText(sample['escaped'] as String), sample['back']);
      });
    }

    test('every escaped character has its own sequence', () {
      const map = {
        r'\': r'\\',
        '/': r'\/',
        ' ': r'\s',
        '|': r'\p',
        '\x07': r'\a',
        '\x08': r'\b',
        '\x0c': r'\f',
        '\n': r'\n',
        '\r': r'\r',
        '\t': r'\t',
        '\x0b': r'\v',
      };
      for (final entry in map.entries) {
        expect(escapeText(entry.key), entry.value);
        expect(unescapeText(entry.value), entry.key);
      }
    });

    test('a backslash that starts no escape is kept', () {
      expect(unescapeText(r'a\xb'), r'a\xb');
      expect(unescapeText(r'ab\'), r'ab\');
      // The first of two backslashes escapes the second, and the `s` stays.
      expect(unescapeText(r'\\s'), r'\s');
      expect(unescapeText(escapeText(r'\s')), r'\s');
    });
  });

  group('building', () {
    final samples = reference['builds'] as List;

    for (final sample in samples.cast<Map<String, Object?>>()) {
      test('${sample['name']} is built as the reference builds it', () {
        final params = {
          for (final pair in (sample['params'] as List).cast<List<Object?>>())
            pair[0] as String: pair[1] as String,
        };
        expect(buildCommand(sample['name'] as String, params), sample['line']);
      });
    }

    test('an empty value is written with its equals sign', () {
      expect(buildCommand('use', {'-uid': ''}), 'use -uid');
      expect(buildCommand('clientinitiv', {'ip': ''}), 'clientinitiv ip=');
    });

    test('keys and values are escaped alike', () {
      expect(
        buildCommand('x', {'a b': 'c|d', 'e': r'f\g'}),
        r'x a\sb=c\pd e=f\\g',
      );
      expect(
        parseCommand(buildCommand('x', {'a b': r'c|d\e'}))!.params,
        {'a b': r'c|d\e'},
      );
    });

    test('values round-trip through a build and a parse', () {
      const value = r'Nick\s name|with\\everything \n\t and a pipe';
      final line = buildCommand('whoami', {'client_nickname': value, 'a': ''});
      expect(parseCommand(line)!.params['client_nickname'], value);
    });

    test('a name with spaces is escaped, not split', () {
      expect(buildCommand('a b'), r'a\sb');
    });
  });
}
