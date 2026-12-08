@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxi/app/services.dart';
import 'package:voxi/app/voxi_app.dart';
import 'package:voxi/persistence/stores.dart';
import 'package:voxi/presentation/settings/settings_screen.dart';

import 'app_shell_test.dart' show openArea, shutDownApp, startApp;
import 'support/stand_in.dart';

/// Renders the screens at phone size and writes them to build/screenshots/
/// so a person can look at them. Not part of the default suite: run it with
/// `flutter test --tags screenshots`.
const Key _shotKey = Key('shot');

Future<void> snap(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final RenderRepaintBoundary boundary = tester.renderObject(
    find.byKey(_shotKey),
  );
  final ui.Image image = await boundary.toImage(pixelRatio: 1.0);
  final ByteData? bytes = await tester.runAsync<ByteData?>(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  final Directory dir = Directory('build/screenshots');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  File('build/screenshots/$name.png')
      .writeAsBytesSync(bytes!.buffer.asUint8List());
}

/// Rebuilds the tree under one repaint boundary: the app state stays, the
/// screen starts fresh, and the whole phone frame is one captured layer.
Future<void> show(WidgetTester tester, AppServices services) async {
  await tester.pumpWidget(
    RepaintBoundary(key: _shotKey, child: VoxiApp(services: services)),
  );
  await tester.pumpAndSettle();
}

/// Widget tests draw text with the placeholder test font: solid boxes.
/// Loading the real families makes the shots readable: Roboto and the icon
/// font come from the SDK's cache, the emoji font from the system.
Future<void> loadRealFonts() async {
  const String sdk =
      '/home/z/my-project/scripts/tooling/flutter/sdk/bin/cache/artifacts';
  final List<(String, String)> faces = <(String, String)>[
    ('$sdk/material_fonts/Roboto-Regular.ttf', 'Roboto'),
    ('$sdk/material_fonts/Roboto-Bold.ttf', 'Roboto'),
    ('$sdk/material_fonts/MaterialIcons-Regular.otf', 'MaterialIcons'),
    ('/usr/share/fonts/truetype/emoji/NotoColorEmoji.ttf', 'Roboto'),
  ];
  final Map<String, FontLoader> loaders = <String, FontLoader>{};
  for (final (String path, String family) in faces) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    (loaders[family] ??= FontLoader(family)).addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  for (final FontLoader loader in loaders.values) {
    await loader.load();
  }
}

void main() {
  testWidgets('the screens of this version, at phone size',
      (WidgetTester tester) async {
    // This is a rendering tool, not a behavior test: the behavior of every
    // screen here is covered by the app shell tests. It reads fonts from
    // the local SDK cache and needs an explicit request, so that CI and a
    // plain `flutter test` skip it. Render with:
    //   VOXI_SHOTS=1 flutter test --tags screenshots
    if (Platform.environment['VOXI_SHOTS'] != '1') return;
    await loadRealFonts();
    final StandInOpener opener = StandInOpener();
    final AppServices services = await startApp(tester, opener);

    // 1. Workspace with the sample tree, honest about being mocked.
    await show(tester, services);
    await snap(tester, '01-workspace-preview');

    // 2. Connections, empty.
    await openArea(tester, 'Connections');
    await show(tester, services);
    await snap(tester, '02-connections-empty');

    // 3. The profile editor sheet, opened from the empty list.
    await tester.tap(find.widgetWithText(FilledButton, 'Add a server'));
    await tester.pumpAndSettle();
    await snap(tester, '03-profile-editor');
    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();

    // 4. Connections with a saved server and its card.
    await saveProfile(
      services.database,
      name: 'Fixture',
      host: 'example.invalid',
      port: 9987,
      nickname: 'Tester',
    );
    await show(tester, services);
    await snap(tester, '04-connections-list');

    // 5. The live tree over the stand-in server.
    await openArea(tester, 'Connections');
    await show(tester, services);
    await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
    await tester.pumpAndSettle();
    await snap(tester, '05-workspace-live');

    // 6. The sheet about a person of the tree.
    await tester.tap(find.text('Tester'));
    await tester.pumpAndSettle();
    await snap(tester, '06-user-sheet');
    await tester.tapAt(const Offset(5, 300));
    await tester.pumpAndSettle();

    // 7. Settings: identity and appearance.
    await openArea(tester, 'Settings');
    await show(tester, services);
    await snap(tester, '07-settings');

    // 8. Settings: the rest of the list.
    await tester.scrollUntilVisible(find.text('Switch channels'), 300,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first);
    await show(tester, services);
    await tester.scrollUntilVisible(find.text('Switch channels'), 300,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first);
    await snap(tester, '08-settings-more');

    await shutDownApp(tester, services);
  });
}
