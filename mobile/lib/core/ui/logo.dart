import 'package:flutter/material.dart';

import 'flat_art.dart';
import 'logo_art.dart';
import 'app_flavor.dart';

/// The app icon: two rivals, one the right way up and one upside down, so it reads the
/// same from both ends of the phone.
class LogoIconPainter extends CustomPainter {
  /// Rounded tile (in the app) or full square (stores and launchers round it themselves).
  final bool rounded;

  /// How much of the tile the drawing fills; Android's masked icons need it smaller.
  final double artScale;
  const LogoIconPainter({this.rounded = true, this.artScale = 1});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(rounded ? size.width * .225 : 0)));
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 100 * artScale);
    canvas.translate(-50, -50);
    paintFlatShapes(canvas, logoIconArt);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoIconPainter old) => old.rounded != rounded || old.artScale != artScale;
}

class LogoIcon extends StatelessWidget {
  final double size;
  const LogoIcon({super.key, this.size = 120});
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: appName,
    child: CustomPaint(size: Size.square(size), painter: const LogoIconPainter()),
  );
}

/// The name, with the two rivals as the Os of ROOMS.
class LogoName extends StatelessWidget {
  final double height;
  const LogoName({super.key, this.height = 120});
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: appName,
    child: CustomPaint(size: Size(height * 300 / 188, height), painter: const _NamePainter()),
  );
}

class _NamePainter extends CustomPainter {
  const _NamePainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / 188);
    paintFlatShapes(canvas, logoNameArt);
  }

  @override
  bool shouldRepaint(_NamePainter old) => false;
}
