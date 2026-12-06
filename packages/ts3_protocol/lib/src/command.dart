/// The text command protocol: escaping, parsing, building and row splitting.
///
/// A command line is `name key=value key=value`, fields separated by single
/// spaces. Several rows are separated by `|`. The characters that delimit a
/// line (space, `|`, `/`, the backslash and control characters) are escaped
/// in values as two-character sequences starting with a backslash.
library;

/// Whether [token] is a command name: a run of ASCII letters, digits and
/// underscores, as the first token of a line.
///
/// TeamSpeak 3 names have no underscore; TeamSpeak 6 names some with one.
/// Response rows carry no name at all.
bool isCommandName(String token) => RegExp(r'^[A-Za-z0-9_]+$').hasMatch(token);

final RegExp _printable = RegExp('[\x20-\x7e]');

/// One parsed command line or data row.
///
/// [name] is empty for a data row, which carries no name of its own.
/// [params] holds the values after one unescaping, in the order they appear.
class TsCommand {
  const TsCommand(this.name, this.params);

  /// The command name, or `''` for a data row.
  final String name;

  /// The parameters, unescaped. A flag such as `-uid` maps to `''`.
  final Map<String, String> params;

  @override
  String toString() => name.isEmpty ? '<row> $params' : '$name $params';
}

/// Escapes [text] for a command line.
///
/// The backslash is escaped first so that no later pass escapes the
/// backslash of an escape sequence it just produced.
String escapeText(String text) {
  var result = text;
  for (final entry in const <String, String>{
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
  }.entries) {
    result = result.replaceAll(entry.key, entry.value);
  }
  return result;
}

/// Undoes [escapeText] in one pass, so that `\\s` comes back as `\s`, not
/// as a space.
String unescapeText(String text) {
  const decoded = <String, String>{
    r'\': r'\',
    '/': '/',
    's': ' ',
    'p': '|',
    'a': '\x07',
    'b': '\x08',
    'f': '\x0c',
    'n': '\n',
    'r': '\r',
    't': '\t',
    'v': '\x0b',
  };
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (char == r'\' && i + 1 < text.length) {
      final replacement = decoded[text[i + 1]];
      if (replacement != null) {
        out.write(replacement);
        i++;
        continue;
      }
    }
    out.write(char);
  }
  return out.toString();
}

/// Parses one command line, or one row of it.
///
/// Returns `null` for an empty line. Leading bytes that are not printable
/// ASCII are skipped: a reassembled command can start with a stray byte.
TsCommand? parseCommand(String line) {
  final firstPrintable = line.indexOf(_printable);
  if (firstPrintable < 0) return null;
  final text = firstPrintable > 0 ? line.substring(firstPrintable) : line;

  final parts = text.split(' ');
  final head = parts.first;
  if (head.isEmpty) return null;

  final name = isCommandName(head) ? head : '';
  final params = <String, String>{};
  for (var i = name.isEmpty ? 0 : 1; i < parts.length; i++) {
    final part = parts[i];
    if (part.isEmpty) continue;
    final equals = part.indexOf('=');
    if (equals >= 0) {
      params[unescapeText(part.substring(0, equals))] =
          unescapeText(part.substring(equals + 1));
    } else {
      params[unescapeText(part)] = '';
    }
  }
  return TsCommand(name, params);
}

/// Builds a command line from [name] and ordered [params].
///
/// Keys and values are escaped alike. A key starting with `-` and paired
/// with an empty value is written as the bare flag it is.
String buildCommand(String name, [Map<String, String> params = const {}]) {
  final parts = <String>[escapeText(name)];
  for (final entry in params.entries) {
    final key = escapeText(entry.key);
    if (entry.key.startsWith('-') && entry.value.isEmpty) {
      parts.add(key);
    } else {
      parts.add('$key=${escapeText(entry.value)}');
    }
  }
  return parts.join(' ');
}

/// Splits a pipe-separated line into its rows.
///
/// A named line (`notifycliententerview a=1|a=2`) keeps its name on every
/// row; a nameless response (`cldbid=1|cldbid=2`) stays nameless.
///
/// The server drops from a row of a batch the fields whose value did not
/// change since the row before, so a row is the fields of the previous row
/// that it does not name itself, followed by its own. Tokens stay escaped
/// here; [parseCommand] performs the single unescaping pass.
///
/// Inheriting can make rows grow with the square of the line, so the rows
/// of one line hold at most four times the line (and at least 64 KiB)
/// together before they stop inheriting, and at most twice that before the
/// rest of the line is dropped. No limit passes 64 times the line.
List<String> splitCommandRows(String line) {
  final space = line.indexOf(' ');
  final head = space < 0 ? line : line.substring(0, space);
  final name = isCommandName(head) ? head : '';
  final rest = name.isEmpty
      ? line
      : space < 0
          ? ''
          : line.substring(space + 1);
  if (!rest.contains('|')) return [line];

  final prefix = name.isEmpty ? '' : '$name ';
  final length = line.length;
  final growLimit = length * 4 < minRowBudget ? minRowBudget : length * 4;
  final stopLimit = (growLimit * 2) < length * maxRowAmplification
      ? growLimit * 2
      : length * maxRowAmplification;
  final inheritLimit = growLimit < stopLimit ? growLimit : stopLimit;

  final rows = <String>[];
  var used = 0;
  var previous = <String>[];
  var inheriting = true;

  for (final part in rest.split('|')) {
    if (part.isEmpty) continue;
    final tokens = part.split(' ').where((t) => t.isNotEmpty).toList();

    var row = '$prefix${tokens.join(' ')}';
    if (inheriting) {
      final resolved = _inherit(previous, tokens);
      final inherited = '$prefix${resolved.join(' ')}';
      if (used + inherited.length <= inheritLimit) {
        row = inherited;
        previous = _lastPerField(resolved);
      } else {
        inheriting = false;
        previous = <String>[];
      }
    }
    if (used + row.length > stopLimit) break;
    used += row.length;
    rows.add(row);
  }
  return rows.isEmpty ? [line] : rows;
}

/// The smallest budget of row text a line gets, in characters.
const int minRowBudget = 64 * 1024;

/// The most the rows of a line may hold together, as a multiple of the line.
const int maxRowAmplification = 64;

/// The tokens of a row: the fields of [previous] the row does not name,
/// then the row's own [tokens].
List<String> _inherit(List<String> previous, List<String> tokens) {
  final named = tokens.map(_fieldName).toSet();
  return [
    ...previous.where((token) => !named.contains(_fieldName(token))),
    ...tokens,
  ];
}

/// The last token of each field, in the order the fields first appear.
List<String> _lastPerField(List<String> tokens) {
  final at = <String, int>{};
  final kept = <String>[];
  for (final token in tokens) {
    final key = _fieldName(token);
    final index = at[key];
    if (index == null) {
      at[key] = kept.length;
      kept.add(token);
    } else {
      kept[index] = token;
    }
  }
  return kept;
}

String _fieldName(String token) {
  final equals = token.indexOf('=');
  return equals > 0 ? token.substring(0, equals) : token;
}
