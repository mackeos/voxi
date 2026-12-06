import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/domain/spacers.dart';

void main() {
  group('recognizeSpacer — documented conventions', () {
    test('aligned labels with l, c, r and a numeric suffix', () {
      final SpacerPresentation? c =
          recognizeSpacer('[cSpacer0]a centered text');
      expect(c, isNotNull);
      expect(c!.style, SpacerStyle.alignedLabel);
      expect(c.alignment, SpacerAlignment.center);
      expect(c.label, 'a centered text');

      final SpacerPresentation? r =
          recognizeSpacer('[rSpacer1]a right aligned text');
      expect(r!.style, SpacerStyle.alignedLabel);
      expect(r.alignment, SpacerAlignment.right);
      expect(r.label, 'a right aligned text');

      final SpacerPresentation? l = recognizeSpacer('[lSpacer2]top area');
      expect(l!.style, SpacerStyle.alignedLabel);
      expect(l.alignment, SpacerAlignment.left);
      expect(l.label, 'top area');
    });

    test('the number, the letter and the capital S are all optional', () {
      // Names as a public TeaSpeak server wrote them on 2026-12-06.
      final SpacerPresentation? left = recognizeSpacer('[lSpacer]no number');
      expect(left!.style, SpacerStyle.alignedLabel);
      expect(left.alignment, SpacerAlignment.left);
      expect(left.label, 'no number');

      final SpacerPresentation? right =
          recognizeSpacer('[rspacer]small letters, no number');
      expect(right!.alignment, SpacerAlignment.right);
      expect(right.label, 'small letters, no number');

      final SpacerPresentation? none =
          recognizeSpacer('[spacer3]no letter means left aligned');
      expect(none!.alignment, SpacerAlignment.left);
      expect(none.label, 'no letter means left aligned');

      final SpacerPresentation? centered = recognizeSpacer('[cspacer]🌐 title');
      expect(centered!.alignment, SpacerAlignment.center);
      expect(centered.label, '🌐 title');
    });

    test('repeat-fill variant with the five documented filler tokens', () {
      expect(recognizeSpacer('[*spacer0]___')!.style, SpacerStyle.solidLine);
      expect(recognizeSpacer('[*spacer1]---')!.style, SpacerStyle.dashLine);
      expect(recognizeSpacer('[*spacer2]...')!.style, SpacerStyle.dotLine);
      expect(recognizeSpacer('[*spacer3]-.-')!.style, SpacerStyle.dashDotLine);
      expect(
          recognizeSpacer('[*spacer4]-..')!.style, SpacerStyle.dashDotDotLine);
    });

    test('repeat-fill with custom filler text keeps it as fill', () {
      final SpacerPresentation? p = recognizeSpacer('[*spacer0]#==');
      expect(p!.style, SpacerStyle.fill);
      expect(p.label, '#==');

      // Seen live: a pattern of the server's own, to be repeated.
      final SpacerPresentation? dash = recognizeSpacer('[*spacer]-=');
      expect(dash!.style, SpacerStyle.fill);
      expect(dash.label, '-=');
    });

    test('documented blank-spacer tricks: a bare dot, or nothing', () {
      final SpacerPresentation? dot = recognizeSpacer('[rSpacer2].');
      expect(dot!.style, SpacerStyle.alignedLabel);
      expect(dot.alignment, SpacerAlignment.right);
      expect(dot.label, isEmpty);

      final SpacerPresentation? nothing = recognizeSpacer('[*spacer]');
      expect(nothing!.style, SpacerStyle.alignedLabel);
      expect(nothing.label, isEmpty);
    });

    test('unknown patterns are NOT classified — rendered verbatim', () {
      // Wrong flag letter, wrong word, wrong shape, or plain names.
      expect(recognizeSpacer('General Chat'), isNull);
      expect(recognizeSpacer('[xSpacer0]unknown style'), isNull);
      expect(recognizeSpacer('[]empty'), isNull);
      expect(recognizeSpacer('[*filler0]not a spacer tag'), isNull);
      expect(recognizeSpacer('prefix [cspacer]not at the start'), isNull);
    });
  });

  group('fillerPattern and fillPattern', () {
    test('repeats each decorative style', () {
      expect(fillerPattern(SpacerStyle.dashLine), contains('---'));
      expect(fillerPattern(SpacerStyle.dotLine), contains('...'));
      expect(fillerPattern(SpacerStyle.dashDotLine), contains('-.-'));
      expect(fillerPattern(SpacerStyle.dashDotDotLine), contains('-..'));
      expect(fillerPattern(SpacerStyle.solidLine), isNotEmpty);
      expect(fillerPattern(SpacerStyle.alignedLabel), isEmpty);
      expect(fillerPattern(SpacerStyle.fill), isEmpty);
    });

    test('the pattern of a fill spacer is the server\'s own text', () {
      expect(fillPattern(SpacerStyle.fill, '-='), '-=');
      expect(fillPattern(SpacerStyle.dashLine, null), '---');
      expect(fillPattern(SpacerStyle.alignedLabel, 'x'), isEmpty);
    });
  });
}
