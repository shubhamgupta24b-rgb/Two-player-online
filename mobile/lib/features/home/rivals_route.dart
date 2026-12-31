import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/ui/flat_art.dart';
import '../../core/ui/logo_art.dart';

/// The two halves of Flip meet before the page underneath changes.
class RivalsRoute<T> extends PageRouteBuilder<T> {
  RivalsRoute(Widget page, {required bool reduceMotion})
    : super(
        transitionDuration: Duration(milliseconds: reduceMotion ? 120 : 280),
        reverseTransitionDuration: Duration(
          milliseconds: reduceMotion ? 120 : 280,
        ),
        pageBuilder: (_, __, ___) => page,
        transitionsBuilder: (context, animation, _, child) {
          if (reduceMotion) {
            return FadeTransition(opacity: animation, child: child);
          }
          return _FlipWipe(animation: animation, child: child);
        },
      );
}

class _FlipWipe extends StatelessWidget {
  const _FlipWipe({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final position = animation.value;
      final coverage = Curves.easeOutCubic.transform(
        1 - (2 * position - 1).abs(),
      );
      final travel = .62 * (1 - coverage);
      return Stack(
        fit: StackFit.expand,
        children: [
          Visibility(
            visible: position >= .5,
            maintainState: true,
            child: IgnorePointer(ignoring: position < 1, child: child!),
          ),
          if (coverage > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      FractionalTranslation(
                        translation: Offset(0, -travel),
                        child: const RepaintBoundary(
                          child: CustomPaint(
                            painter: _RivalHalfPainter(red: true),
                          ),
                        ),
                      ),
                      FractionalTranslation(
                        translation: Offset(0, travel),
                        child: const RepaintBoundary(
                          child: CustomPaint(
                            painter: _RivalHalfPainter(red: false),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _RivalHalfPainter extends CustomPainter {
  const _RivalHalfPainter({required this.red});

  final bool red;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width, size.height * .6) / 100;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.save();
    // The floor extends 110 units from the logo centre. Stretch it as needed
    // to cover the viewport and leave the faces at a uniform scale.
    // Overlap the antialiased edges at the seam.
    if (red) canvas.translate(0, 1);
    canvas.scale(
      math.max(unit, size.width / 200),
      math.max(unit, size.height / 200),
    );
    canvas.translate(-50, -50);
    paintFlatShapes(canvas, [red ? logoRedFloor : logoBlueFloor]);
    canvas.restore();

    canvas.scale(unit);
    canvas.translate(-50, -50);
    paintFlatShapes(canvas, red ? logoRedRival : logoBlueRival);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RivalHalfPainter oldDelegate) => oldDelegate.red != red;
}
