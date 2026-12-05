import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/domain/spacers.dart';

void main() {
  group('recognizeSpacer — documented conventions (TserverHQ, verified)', () {
    test('aligned labels with l, c, r and a unique numeric suffix', () {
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
    });

    test('documented blank-spacer trick (bare dot)', () {
      final SpacerPresentation? p = recognizeSpacer('[rSpacer2].');
      expect(p!.style, SpacerStyle.alignedLabel);
      expect(p.alignment, SpacerAlignment.right);
      expect(p.label, isEmpty);
    });

    test('unknown patterns are NOT classified — rendered verbatim', () {
      // Wrong flag letter, no numeric suffix, wrong shape, or plain names.
      expect(recognizeSpacer('General Chat'), isNull);
      expect(recognizeSpacer('[xSpacer0]unknown style'), isNull);
      expect(recognizeSpacer('[lSpacer]no numeric suffix'), isNull);
      expect(recognizeSpacer('[]empty'), isNull);
      expect(recognizeSpacer('[*filler0]not a spacer tag'), isNull);
    });
  });

  group('fillerPattern', () {
    test('repeats each decorative style', () {
      expect(fillerPattern(SpacerStyle.dashLine), contains('---'));
      expect(fillerPattern(SpacerStyle.dotLine), contains('...'));
      expect(fillerPattern(SpacerStyle.dashDotLine), contains('-.-'));
      expect(fillerPattern(SpacerStyle.dashDotDotLine), contains('-..'));
      expect(fillerPattern(SpacerStyle.solidLine), isNotEmpty);
      expect(fillerPattern(SpacerStyle.alignedLabel), isEmpty);
      expect(fillerPattern(SpacerStyle.fill), isEmpty);
    });
  });
}
