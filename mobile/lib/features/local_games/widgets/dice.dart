import 'dart:math';
import 'package:flutter/material.dart';

/// A tappable die. Each new [rollId] plays a short tumble before settling on [value].
class RollingDice extends StatelessWidget {
  final int value; // 1-6
  final int rollId;
  final Color color;
  final double size;
  final VoidCallback? onTap;
  const RollingDice(
      {super.key,
      required this.value,
      required this.rollId,
      required this.color,
      this.size = 64,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: onTap != null ? 'Roll the dice' : 'Dice shows $value',
      child: GestureDetector(
        onTap: onTap,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(rollId),
          tween: Tween(begin: rollId == 0 ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeOut,
          builder: (context, t, _) {
            // While tumbling, flash random-looking faces; settle on the real one.
            final face =
                t < 1 ? ((rollId * 7 + (t * 12).floor() * 5) % 6) + 1 : value;
            return Transform.rotate(
              angle: (1 - t) * pi * 2.5,
              child: Transform.scale(
                  scale: 1 + sin(t * pi) * 0.15,
                  child: DiceFace(
                      value: face,
                      size: size,
                      glow: onTap != null ? color : null)),
            );
          },
        ),
      ),
    );
  }
}

class DiceFace extends StatelessWidget {
  final int value;
  final double size;
  final Color? glow;
  const DiceFace({super.key, required this.value, this.size = 64, this.glow});

  static const _pips = {
    1: [(0.5, 0.5)],
    2: [(0.27, 0.27), (0.73, 0.73)],
    3: [(0.27, 0.27), (0.5, 0.5), (0.73, 0.73)],
    4: [(0.27, 0.27), (0.73, 0.27), (0.27, 0.73), (0.73, 0.73)],
    5: [(0.27, 0.27), (0.73, 0.27), (0.5, 0.5), (0.27, 0.73), (0.73, 0.73)],
    6: [
      (0.27, 0.25),
      (0.73, 0.25),
      (0.27, 0.5),
      (0.73, 0.5),
      (0.27, 0.75),
      (0.73, 0.75)
    ],
  };

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _DiePainter(value.clamp(1, 6), glow)),
      );
}

/// A real ivory die: rounded cube with a soft drop shadow, a bevelled rim, a light from
/// the top left and pips drilled into the face (the 1 is red, as on classic dice).
class _DiePainter extends CustomPainter {
  final int value;
  final Color? glow;
  _DiePainter(this.value, this.glow);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final r = Offset.zero & size;
    final rad = Radius.circular(w * 0.22);
    final body = RRect.fromRectAndRadius(r.deflate(w * 0.04), rad);
    // Turn glow (whose roll it is) behind the die.
    if (glow != null) {
      canvas.drawRRect(
          body.inflate(w * 0.03),
          Paint()
            ..color = glow!.withValues(alpha: 0.55)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.08));
    }
    // Drop shadow on the table.
    canvas.drawRRect(
        body.shift(Offset(0, w * 0.05)),
        Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.04));
    // Side of the cube (darker), then the face.
    canvas.drawRRect(body, Paint()..color = const Color(0xFFD9D2C3));
    final face = RRect.fromRectAndRadius(
        Rect.fromLTRB(body.left + w * 0.03, body.top + w * 0.02,
            body.right - w * 0.03, body.bottom - w * 0.07),
        Radius.circular(w * 0.18));
    canvas.drawRRect(
        face,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFFFFF), Color(0xFFF6F1E6), Color(0xFFE9E1D0)])
              .createShader(face.outerRect));
    // Specular highlight along the top edge.
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(face.left + w * 0.08, face.top + w * 0.04,
                face.width - w * 0.16, w * 0.1),
            Radius.circular(w * 0.05)),
        Paint()..color = Colors.white.withValues(alpha: 0.7));
    if (glow != null) {
      canvas.drawRRect(
          body,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(2.0, w * 0.04)
            ..color = glow!);
    }
    final red = value == 1;
    final ink = red ? const Color(0xFFC62828) : const Color(0xFF14102E);
    final pipR = w * (red ? 0.11 : 0.082);
    for (final (x, y) in DiceFace._pips[value]!) {
      // Pips sit inside the face area (shifted up a touch with the face).
      final c = Offset(face.left + face.width * x, face.top + face.height * y);
      canvas.drawCircle(c + Offset(0, w * 0.012), pipR,
          Paint()..color = Colors.white.withValues(alpha: 0.9));
      canvas.drawCircle(
          c,
          pipR,
          Paint()
            ..shader = RadialGradient(
                center: const Alignment(0.35, 0.4),
                radius: 0.9,
                colors: [Color.lerp(ink, Colors.white, 0.25)!, ink])
                .createShader(Rect.fromCircle(center: c, radius: pipR)));
    }
  }

  @override
  bool shouldRepaint(_DiePainter old) => old.value != value || old.glow != glow;
}
