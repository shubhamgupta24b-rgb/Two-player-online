import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/ui/components.dart';
import '../shell/local_game_info.dart';
import '../shell/ticking_play.dart';
import 'solo_common.dart';

/// A swing point in the sky.
class Hook {
  final double x, y; // metres; y up
  final bool goal; // the finish flag
  const Hook(this.x, this.y, {this.goal = false});
}

/// Stickman Hook: hold to grab the nearest hook with a rope and swing, release to
/// fly with your momentum. Chain swings to the finish flag. Touching the ground
/// or the red spikes ends the run.
class StickmanHookLogic extends SoloLogic {

  /// True when this one-player game ended with its goal reached (puzzle solved, level
  /// cleared, code cracked...). Endless score games never set it. Used for Online Wins.
  @override
  bool get soloGoalReached => level > 1;
  static const gravity = -20.0;
  static const grabRange = 3.4; // metres
  static const groundY = 0.0;
  static const levelLength = 55.0; // each level is this many metres long

  /// The ground cannot end the run in the first moments, so a new run is never
  /// over before the player has had a chance to grab the first hook.
  static const startGraceMs = 1000;

  /// Lowest hook height. With [grabRange] this keeps the bottom of any swing
  /// well above the ground, so a normal swing never touches the spikes.
  static const minHookY = 4.6;

  final Random rng;
  // The stickman starts high and moving up and forwards (about 0.85 s of air
  // time before the ground), with the first hook already within reach.
  double x = 0, y = 5, vx = 3, vy = 3;
  int hooked = -1; // index into hooks, -1 = free falling
  double ropeLen = 0;
  int level = 1;
  double finishX = levelLength;
  final List<Hook> hooks = [];
  int _nextHookAt = 6;
  bool _goalMade = false;
  bool _holding = false; // finger is down: grab the first hook that comes in range
  int _last = 0;
  bool won = false; // kept for the preview/painter; levels roll on without ending

  StickmanHookLogic({Random? random}) : rng = random ?? Random() {
    // A starter hook right in front of the start position.
    hooks.add(const Hook(2.2, 7.0));
    _makeHooks(0);
  }

  bool get attached => hooked >= 0;
  Hook get hook => hooks[hooked];

  void _makeHooks(double from) {
    while (_nextHookAt < from + 80) {
      var hx = _nextHookAt + rng.nextDouble() * 3;
      final hy = minHookY + rng.nextDouble() * 3.4;
      if (!_goalMade && hx >= finishX) {
        // One finish flag per level, exactly at the finish line.
        hooks.add(Hook(finishX, minHookY, goal: true));
        _goalMade = true;
        hx = max(hx, finishX + 4);
      }
      hooks.add(Hook(hx, hy));
      _nextHookAt = (hx + 6 + rng.nextDouble() * 5).toInt();
    }
    // Drop hooks well behind the stickman (never the one currently held).
    final held = attached ? hook : null;
    hooks.removeWhere((h) => h.x < x - 12 && !identical(h, held));
    if (held != null) hooked = hooks.indexOf(held);
  }

  /// Hold: grab the best hook ahead of the stickman (and keep trying while held).
  void grab() {
    _holding = true;
    if (over || attached) return;
    _tryGrab();
  }

  bool _tryGrab() {
    var bestI = -1;
    var bestScore = grabRange + 2;
    for (var i = 0; i < hooks.length; i++) {
      final h = hooks[i];
      if (h.goal) continue; // the flag is a finish line, not a hook
      final d = sqrt((h.x - x) * (h.x - x) + (h.y - y) * (h.y - y));
      if (d >= grabRange) continue;
      // Prefer hooks ahead; behind ones only when falling past them.
      final ahead = h.x > x - 0.5;
      final score = ahead ? d : d + 2;
      if (score < bestScore) {
        bestScore = score;
        bestI = i;
      }
    }
    if (bestI < 0) return false;
    final h = hooks[bestI];
    hooked = bestI;
    ropeLen = max(1.2, sqrt((h.x - x) * (h.x - x) + (h.y - y) * (h.y - y)));
    HapticFeedback.selectionClick().ignore();
    notifyListeners();
    return true;
  }

  /// Release: fly with the speed you swung with.
  void release() {
    _holding = false;
    if (!attached) return;
    hooked = -1;
    HapticFeedback.selectionClick().ignore();
    notifyListeners();
  }

  @override
  void step(int now) {
    final dt = ((now - _last) / 1000).clamp(0.0, 0.05);
    _last = now;
    if (over) return;

    if (_holding && !attached) _tryGrab();

    vy += gravity * dt;
    x += vx * dt;
    y += vy * dt;

    if (attached) {
      final h = hook;
      var dx = x - h.x, dy = y - h.y;
      var d = sqrt(dx * dx + dy * dy);
      if (d > 1e-6) {
        // Keep only the swinging (tangential) part of the speed.
        final nx = dx / d, ny = dy / d;
        final radial = vx * nx + vy * ny;
        if (radial > 0) {
          vx -= radial * nx;
          vy -= radial * ny;
        }
        // Pull back onto the rope circle.
        if (d > ropeLen) {
          x -= nx * (d - ropeLen);
          y -= ny * (d - ropeLen);
          // A little energy boost at the bottom of the swing, like the real game.
          if (y < h.y - ropeLen * 0.8) {
            vx += 2.2 * dt * (vx >= 0 ? 1 : -1);
          }
        }
      }
    }

    // Speed cap so the swings stay controllable.
    final sp = sqrt(vx * vx + vy * vy);
    if (sp > 14) {
      vx *= 14 / sp;
      vy *= 14 / sp;
    }
    if (vx < 1.2 && !attached) vx = 1.2; // always drift forwards a little

    // Reached the flag: the next, longer level starts without ending the run.
    if (x >= finishX) {
      level++;
      finishX += levelLength;
      _goalMade = false;
      HapticFeedback.mediumImpact().ignore();
    }
    _makeHooks(x);

    score = x.floor() + (level - 1) * 100;

    // Fell onto the ground (or spikes): run over (after the start grace period).
    if (y <= groundY + 0.3) {
      if (now < startGraceMs) {
        y = groundY + 0.3;
        if (vy < 0) vy = 0;
      } else {
        HapticFeedback.heavyImpact().ignore();
        gameOver(1300);
        return;
      }
    }
    notifyListeners();
  }
}
final stickmanHookInfo = LocalGameInfo(
  id: 'stickman_hook',
  title: 'Stickman Hook',
  emoji: '🕸️',
  color: const Color(0xFF2979FF),
  tagline: 'Swing hook to hook, fly to the flag!',
  rules: const [
    'Touch and HOLD anywhere to throw a rope at the nearest hook and swing.',
    'Let go to fly with your swing speed. Chain hooks to keep moving.',
    'Reach the flag to finish the level — 100 bonus points and the next level starts.',
    'Touch the ground or spikes and the run ends. Score = distance + levels.',
  ],
  scoreUnit: 'points',
  splitScreen: false,
  minPlayers: 1,
  maxPlayers: 1,
  play: (players, onFinished) => TickingPlay<StickmanHookLogic>(
    create: () => StickmanHookLogic(),
    onFinished: onFinished,
    builder: (context, g) => SoloFrame(
      title: 'Stickman Hook',
      score: g.score,
      extra: 'Level ${g.level}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => g.grab(),
        onTapUp: (_) => g.release(),
        onTapCancel: g.release,
        child: SceneFrame(
            child: CustomPaint(size: Size.infinite, painter: _HookPainter(g))),
      ),
    ),
  ),
);

/// The play view on its own, reused by previews.
class StickmanHookView extends StatelessWidget {
  final StickmanHookLogic g;
  const StickmanHookView({super.key, required this.g});

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => g.grab(),
        onTapUp: (_) => g.release(),
        onTapCancel: g.release,
        child: SceneFrame(
            child: CustomPaint(size: Size.infinite, painter: _HookPainter(g))),
      );
}

class _HookPainter extends CustomPainter {
  final StickmanHookLogic g;
  _HookPainter(this.g);

  @override
  void paint(Canvas canvas, Size size) {
    final m = size.width / 13; // pixels per metre
    Offset at(double wx, double wy) {
      final camX = max(3.0, g.x);
      final camY = max(4.0, g.y);
      return Offset((wx - camX + 3.0) * m,
          size.height * 0.55 - (wy - camY + 2.0) * m * 0.8);
    }

    // Sky.
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1A237E), Color(0xFF3949AB), Color(0xFF5C6BC0)])
              .createShader(Offset.zero & size));

    // Stars.
    final star = Paint()..color = Colors.white24;
    for (var i = 0; i < 18; i++) {
      final sx = (i * 97.0 - g.x * m * 0.05) % size.width;
      canvas.drawCircle(
          Offset(sx < 0 ? sx + size.width : sx,
              (i * 53.0) % (size.height * 0.5)),
          1.5,
          star);
    }

    // Ground with red spikes.
    final gy = at(0, StickmanHookLogic.groundY).dy;
    canvas.drawRect(
        Rect.fromLTRB(0, gy, size.width, size.height),
        Paint()
          ..shader = const LinearGradient(colors: [
            Color(0xFF263238),
            Color(0xFF10131A)
          ]).createShader(Rect.fromLTRB(0, gy, size.width, size.height)));
    for (var sx = 0.0; sx < size.width; sx += 26) {
      canvas.drawPath(
          Path()
            ..moveTo(sx, gy)
            ..lineTo(sx + 13, gy - 14)
            ..lineTo(sx + 26, gy)
            ..close(),
          Paint()..color = const Color(0xFFE53935));
    }

    // Hooks (grabbable ones pulse gently).
    for (final h in g.hooks) {
      final p = at(h.x, h.y);
      if (p.dx < -30 || p.dx > size.width + 30) continue;
      if (h.goal) {
        // Finish flag.
        canvas.drawLine(p, Offset(p.dx, gy), Paint()..color = Colors.white..strokeWidth = 2);
        canvas.drawPath(
            Path()
              ..moveTo(p.dx, p.dy)
              ..lineTo(p.dx + 22, p.dy + 8)
              ..lineTo(p.dx, p.dy + 16)
              ..close(),
            Paint()..color = const Color(0xFFFFD54F));
        continue;
      }
      final isMine = g.attached && g.hook == h;
      final pulse = isMine
          ? 1.35
          : 1 + 0.12 * sin((g.now ~/ 200) * 1.0 + h.x);
      canvas.drawCircle(p, 9 * pulse, Paint()..color = const Color(0xFFFFEB3B));
      canvas.drawCircle(p, 4,
          Paint()..color = isMine ? Colors.white : const Color(0xFFF57F17));
    }

    // Rope and the stickman.
    final body = at(g.x, g.y);
    if (g.attached) {
      final hp = at(g.hook.x, g.hook.y);
      canvas.drawLine(
          hp, body, Paint()..color = Colors.white..strokeWidth = 2);
    }
    // Stickman: head, body, legs trail behind.
    final headR = m * 0.28;
    final headC = body - Offset(0, headR * 1.4);
    canvas.drawCircle(headC, headR, Paint()..color = Colors.white);
    canvas.drawCircle(headC + Offset(headR * 0.35, -headR * 0.15),
        headR * 0.18, Paint()..color = Colors.black);
    canvas.drawLine(body - Offset(0, headR * 0.4), body + Offset(0, headR * 1.6),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    // Arms up to the rope when attached, legs angled with the speed.
    final lean = atan2(g.vy, max(1, g.vx));
    canvas.drawLine(body + Offset(0, headR * 1.6),
        body + Offset(-cos(lean) * 8, headR * 1.6 + 8),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    canvas.drawLine(body + Offset(0, headR * 1.6),
        body + Offset(-cos(lean) * 8 + 5, headR * 1.6 + 8),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    if (g.attached) {
      canvas.drawLine(
          body - Offset(0, headR * 0.3),
          at(g.hook.x, g.hook.y),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round);
    }

    if (g.over && !g.won) {
      canvas.drawRect(Offset.zero & size,
          Paint()..color = const Color(0x44000000));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
