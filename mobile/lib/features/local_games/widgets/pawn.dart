import 'package:flutter/material.dart';
import '../../../core/ui/components.dart';

/// A glossy dome token (Ludo, Snakes & Ladders): the seat colour with a dark rim, a soft
/// shadow and the player's shape on top, so tokens never differ by colour alone.
/// [glow] adds a gold ring (this token can move).
class PawnPainter extends CustomPainter {
  final Color color;
  final int seat;
  final bool glow;
  PawnPainter(this.color, this.seat, {this.glow = false});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final dark = Color.lerp(color, Colors.black, 0.42)!;
    final light = Color.lerp(color, Colors.white, 0.45)!;
    // Soft shadow on the board.
    canvas.drawOval(
        Rect.fromCenter(
            center: c + Offset(0, r * 0.5), width: r * 1.7, height: r * 0.62),
        Paint()
          ..color = const Color(0x66000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.12));
    // Movable: gold halo under the token.
    if (glow) {
      canvas.drawCircle(
          c,
          r * 0.98,
          Paint()
            ..color = Brand.gold.withValues(alpha: 0.55)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.18));
    }
    // Base disc (side band, then top), like a classic turned wooden token.
    final baseC = c + Offset(0, r * 0.32);
    canvas.drawOval(
        Rect.fromCenter(
            center: baseC + Offset(0, r * 0.1), width: r * 1.6, height: r * 0.7),
        Paint()..color = dark);
    canvas.drawOval(
        Rect.fromCenter(center: baseC, width: r * 1.6, height: r * 0.62),
        Paint()
          ..shader = LinearGradient(colors: [light, color, dark])
              .createShader(Rect.fromCenter(
                  center: baseC, width: r * 1.6, height: r * 0.62)));
    // Dome head with a light from the top left.
    final headC = c - Offset(0, r * 0.12);
    final headR = r * 0.66;
    canvas.drawCircle(
        headC,
        headR,
        Paint()
          ..shader = RadialGradient(
                  center: const Alignment(-0.4, -0.5),
                  radius: 1.0,
                  colors: [light, color, dark],
                  stops: const [0.0, 0.55, 1.0])
              .createShader(Rect.fromCircle(center: headC, radius: headR)));
    canvas.drawCircle(
        headC,
        headR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = glow ? r * 0.14 : r * 0.07
          ..color = glow ? Brand.gold : Colors.white.withValues(alpha: 0.9));
    // The player's shape, so tokens never differ by colour alone.
    final mark = r * 0.62;
    canvas.save();
    canvas.translate(headC.dx - mark / 2, headC.dy - mark / 2);
    PlayerShapePainter(
            PlayerPalette.shape(seat), Colors.white.withValues(alpha: 0.92))
        .paint(canvas, Size(mark, mark));
    canvas.restore();
    // Glossy highlight.
    canvas.drawOval(
        Rect.fromCenter(
            center: headC + Offset(-headR * 0.32, -headR * 0.45),
            width: headR * 0.7,
            height: headR * 0.36),
        Paint()..color = Colors.white.withValues(alpha: 0.45));
  }

  @override
  bool shouldRepaint(PawnPainter old) =>
      old.color != color || old.glow != glow || old.seat != seat;
}
