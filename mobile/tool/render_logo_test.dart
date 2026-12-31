// Renders the RivalRooms logo to PNG files, including every Android and web icon size.
// Run from mobile/:  flutter test tool/render_logo_test.dart
// Writes build/logo/: icon_1024.png (rounded tile), foreground_1024.png (Android adaptive
// foreground, full bleed), playstore_512.png (square; Play rounds it) and logo_full.png (icon + wordmark, a preview of the splash).
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/ui/logo.dart';

Future<void> _save(WidgetTester tester, Widget child, Size size, String name) async {
  final key = GlobalKey();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: RepaintBoundary(key: key, child: SizedBox(width: size.width, height: size.height, child: child))),
  ));
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(name.contains('/') ? name : 'build/logo/$name')..createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('render logo', (tester) async {
    await _save(tester, const CustomPaint(painter: LogoIconPainter()), const Size(1024, 1024), 'icon_1024.png');
    await _save(tester, const CustomPaint(painter: LogoIconPainter(rounded: false, artScale: 0.70)), const Size(1024, 1024), 'foreground_1024.png');
    await _save(tester, const CustomPaint(painter: LogoIconPainter(rounded: false)), const Size(512, 512), 'playstore_512.png');
    await _save(
      tester,
      const ColoredBox(
        color: Color(0xFF10394B),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [LogoIcon(size: 400), SizedBox(height: 40), LogoName(height: 380)]),
      ),
      const Size(900, 1000),
      'logo_full.png',
    );
    // Drawn at each final size, so small icons stay crisp.
    const icon = CustomPaint(painter: LogoIconPainter());
    const bleed = CustomPaint(painter: LogoIconPainter(rounded: false, artScale: 0.70));
    const res = 'android/app/src/main/res';
    for (final (dpi, legacy, adaptive) in const [
      ('mdpi', 48.0, 108.0), ('hdpi', 72.0, 162.0), ('xhdpi', 96.0, 216.0), ('xxhdpi', 144.0, 324.0), ('xxxhdpi', 192.0, 432.0),
    ]) {
      await _save(tester, icon, Size.square(legacy), '$res/mipmap-$dpi/ic_launcher.png');
      await _save(tester, bleed, Size.square(adaptive), '$res/mipmap-$dpi/ic_launcher_foreground.png');
    }
    for (final s in const [192.0, 512.0]) {
      await _save(tester, icon, Size.square(s), 'web/icons/Icon-${s.toInt()}.png');
      await _save(tester, bleed, Size.square(s), 'web/icons/Icon-maskable-${s.toInt()}.png');
    }
    await _save(tester, icon, const Size.square(32), 'web/favicon.png');
    const docs = '../docs/app-logo/store';
    await _save(tester, icon, const Size.square(1024), '../logo.png');
    await _save(tester, icon, const Size.square(1024), '$docs/icon_1024.png');
    await _save(tester, const CustomPaint(painter: LogoIconPainter(rounded: false)), const Size.square(512), '$docs/playstore_512.png');
    await _save(tester, bleed, const Size.square(1024), '$docs/adaptive_foreground_1024.png');
    tester.view.reset();
  });
}
