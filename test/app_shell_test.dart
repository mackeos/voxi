import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/app/voxi_app.dart';
import 'package:voxi/design/status.dart';

void main() {
  testWidgets('shell exposes the four approved areas and the honest mock label',
      (WidgetTester tester) async {
    await tester.pumpWidget(const VoxiApp());
    await tester.pumpAndSettle();

    // NavigationBar with the four top-level areas.
    expect(find.byType(NavigationBar), findsOneWidget);
    for (final String label in <String>['Connections', 'Workspace', 'Identities', 'Settings']) {
      expect(find.text(label), findsWidgets);
    }

    // The workspace is the start area and is clearly labeled mocked.
    expect(find.byType(StatusChip), findsWidgets);
    expect(find.textContaining('Mock workspace'), findsOneWidget);
    expect(find.textContaining('No real server connection'), findsOneWidget);

    // The fixture tree renders inside the mock workspace.
    expect(find.text('General Chat'), findsOneWidget);

    // Switching areas works (tap the Identities destination icon).
    await tester.tap(find.byIcon(Icons.key_outlined));
    await tester.pumpAndSettle();
    expect(find.textContaining('ECDSA keypairs'), findsOneWidget);
  });
}
