// Spacer recognition for TeamSpeak 3 channel names.
//
// Conventions (TserverHQ knowledge base, "How to create spacer channels in
// TeamSpeak 3", opened 2026-12-05 — see docs/PROVENANCE.md; corrected on
// 2026-12-06 against the names a real server uses):
//   * aligned label:  "[?spacer#]text" with ? in {l, c, r}. A name with no
//     letter is left-aligned as well. Source examples: "[cSpacer0]a centered
//     text", "[rSpacer1]a right aligned text".
//   * repeat fill:    "[*spacer#]chars" — every char after the tag repeats
//     until the row is filled. Source example: "[*spacer0]#==".
//   * decorative filler tokens render as separator lines:
//     SOLIDLINE "___", DASHLINE "---", DOTLINE "...",
//     DASHDOTLINE "-.-", DASHDOTDOTLINE "-..".
//   * a bare "." after the tag is the documented "blank spacer" trick.
//
// The number after the word is optional. The source shows it as making the
// name unique under a parent; a public server checked on 2026-12-06 uses
// "[cspacer]", "[*spacer]", "[rspacer]" and "[spacer0]" to "[spacer11]"
// side by side, so a tag without a number is a spacer too.
//
// voxi policy (approved plan, Table 3): recognition is conservative. Anything
// that matches no documented pattern is an ordinary channel whose name is
// shown verbatim — unknown naming is never rewritten, classified or hidden.

/// Alignment of a recognized spacer.
enum SpacerAlignment { left, center, right }

/// How a recognized spacer is presented.
enum SpacerStyle {
  alignedLabel,
  solidLine,
  dashLine,
  dotLine,
  dashDotLine,
  dashDotDotLine,
  fill,
}

/// The presentation decision for a recognized spacer. The underlying channel
/// keeps all of its server data in the domain model — recognition is
/// presentation-only.
class SpacerPresentation {
  const SpacerPresentation({required this.style, this.alignment, this.label});

  final SpacerStyle style;
  final SpacerAlignment? alignment;
  final String? label;
}

final RegExp _spacerTag =
    RegExp(r'^\[(l|c|r|\*)?[sS]pacer(\d+)?\](.*)$', dotAll: true);

const Map<String, SpacerStyle> _fillerStyles = <String, SpacerStyle>{
  '___': SpacerStyle.solidLine,
  '---': SpacerStyle.dashLine,
  '...': SpacerStyle.dotLine,
  '-.-': SpacerStyle.dashDotLine,
  '-..': SpacerStyle.dashDotDotLine,
};

/// Returns the presentation for [name], or null when the name matches no
/// documented spacer pattern (it is then an ordinary channel).
SpacerPresentation? recognizeSpacer(String name) {
  final RegExpMatch? match = _spacerTag.firstMatch(name);
  if (match == null) return null;
  final String? flag = match.group(1);
  final String rest = match.group(3)!;
  if (flag == '*') {
    final SpacerStyle? filler = _fillerStyles[rest];
    if (filler != null) {
      return SpacerPresentation(style: filler);
    }
    if (rest.isEmpty) {
      // Nothing to repeat: the documented blank spacer.
      return const SpacerPresentation(
        style: SpacerStyle.alignedLabel,
        alignment: SpacerAlignment.left,
        label: '',
      );
    }
    return SpacerPresentation(style: SpacerStyle.fill, label: rest);
  }
  final SpacerAlignment alignment = switch (flag) {
    'c' => SpacerAlignment.center,
    'r' => SpacerAlignment.right,
    _ => SpacerAlignment.left,
  };
  // The documented "blank" spacer: nothing, or a bare dot, after the tag.
  if (rest.isEmpty || rest == '.') {
    return SpacerPresentation(
      style: SpacerStyle.alignedLabel,
      alignment: alignment,
      label: '',
    );
  }
  return SpacerPresentation(
    style: SpacerStyle.alignedLabel,
    alignment: alignment,
    label: rest,
  );
}

/// A pattern that fills a row when it is repeated: the token of a line
/// style, or the server's own characters for a fill spacer.
String fillPattern(SpacerStyle style, String? label) => switch (style) {
      SpacerStyle.dashLine => '---',
      SpacerStyle.dashDotLine => '-.-',
      SpacerStyle.dashDotDotLine => '-..',
      SpacerStyle.solidLine => '___',
      SpacerStyle.dotLine => '...',
      SpacerStyle.fill => label ?? '',
      _ => '',
    };

/// Repeats the pattern of [style] a fixed number of times. Where the width
/// of the row is known, a view repeats [fillPattern] until the row is full
/// instead.
String fillerPattern(SpacerStyle style) => switch (style) {
      SpacerStyle.dashLine => '---' * 16,
      SpacerStyle.dotLine => '...' * 16,
      SpacerStyle.dashDotLine => '-.-' * 16,
      SpacerStyle.dashDotDotLine => '-..' * 16,
      SpacerStyle.solidLine => '_' * 32,
      _ => '',
    };
