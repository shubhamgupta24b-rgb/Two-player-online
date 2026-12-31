/// Flat vector drawings painted in code: a list of SVG-style paths with fills and outlines.
library;

import 'package:flutter/material.dart';

/// Stands for "whatever colour this drawing is painted in" (each rival has their own).
const flatTint = 1;

/// One path (SVG path syntax) with its fill and outline.
class FlatShape {
  final String d;
  final int? fill, stroke;
  final double width;
  const FlatShape(this.d, {this.fill, this.stroke, this.width = 1});
}

final _paths = <String, Path>{};

/// Paints [shapes] in their own units; scale the canvas first.
void paintFlatShapes(Canvas canvas, List<FlatShape> shapes, [Color tint = Colors.white]) {
  Color of(int c) => c == flatTint ? tint : Color(c);
  for (final s in shapes) {
    final path = _paths[s.d] ??= parseSvgPath(s.d);
    if (s.fill case final c?) canvas.drawPath(path, Paint()..color = of(c));
    if (s.stroke case final c?) {
      canvas.drawPath(
        path,
        Paint()
          ..color = of(c)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }
}

/// Reads the part of SVG path syntax these drawings use: M L H V C S Q A Z, both cases.
Path parseSvgPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[a-zA-Z]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d).map((m) => m[0]!).toList();
  var i = 0, x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  Offset? bend; // the last curve's second handle, which S mirrors
  var cmd = '';
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[a-zA-Z]').hasMatch(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        sx = x = ox + n();
        sy = y = oy + n();
        path.moveTo(x, y);
        cmd = rel ? 'l' : 'L'; // more pairs after a move are lines
      case 'L':
        x = ox + n();
        y = oy + n();
        path.lineTo(x, y);
      case 'H':
        path.lineTo(x = ox + n(), y);
      case 'V':
        path.lineTo(x, y = oy + n());
      case 'C':
        final a = ox + n(), b = oy + n(), c = ox + n(), e = oy + n();
        path.cubicTo(a, b, c, e, x = ox + n(), y = oy + n());
        bend = Offset(c, e);
        continue;
      case 'S':
        final a = 2 * x - (bend?.dx ?? x), b = 2 * y - (bend?.dy ?? y), c = ox + n(), e = oy + n();
        path.cubicTo(a, b, c, e, x = ox + n(), y = oy + n());
        bend = Offset(c, e);
        continue;
      case 'Q':
        final a = ox + n(), b = oy + n();
        path.quadraticBezierTo(a, b, x = ox + n(), y = oy + n());
      case 'A':
        final rx = n(), ry = n(), turn = n(), large = n() != 0, sweep = n() != 0;
        path.arcToPoint(Offset(x = ox + n(), y = oy + n()),
            radius: Radius.elliptical(rx, ry), rotation: turn, largeArc: large, clockwise: sweep);
      case 'Z':
        path.close();
        x = sx;
        y = sy;
      default:
        throw FormatException('Unknown path command $cmd', d);
    }
    bend = null;
  }
  return path;
}
