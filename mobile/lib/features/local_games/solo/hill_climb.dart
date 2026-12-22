import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/ui/components.dart';
import '../shell/local_game_info.dart';
import '../shell/ticking_play.dart';
import 'solo_common.dart';

/// The ground height (metres, 0 = start level, y up is negative) at [x] metres.
/// A smooth sum of hills, so the car can be placed anywhere without lookup tables.
double hillHeight(double x) =>
    1.6 * sin(x * 0.055) +
    1.1 * sin(x * 0.13 + 1.7) +
    0.7 * sin(x * 0.31 + 4.2) +
    0.35 * sin(x * 0.71 + 2.0);

double hillSlope(double x) =>
    (hillHeight(x + 0.01) - hillHeight(x - 0.01)) / 0.02;

/// A coin or fuel can sitting on the track.
class Pickup {
  final double x;
  final double y; // metres above the ground
  final bool fuel;
  final bool taken;
  const Pickup(this.x, this.y, this.fuel, [this.taken = false]);
}

/// Hill Climb: press GAS to drive right, BRAKE to slow and reverse. Hills slow you,
/// jumps give air, coins score and fuel cans refill the tank. Distance = metres driven.
class HillClimbLogic extends SoloLogic {
  static const gravity = -22.0;
  static const enginePower = 9.0; // metres per second of speed gained a second
  static const brakePower = 16.0;
  static const maxSpeed = 26.0;
  static const fuelUsePerSecond = 2.4; // tank drains while on the gas
  static const fuelCapacity = 100.0;

  final Random rng;
  double x = 0, vx = 0; // metres along the track, metres a second
  double y = 0, vy = 0; // car height above the ground (y is 0 when grounded)
  double fuel = fuelCapacity;
  int coins = 0;
  double bestAir = 0; // longest jump, metres
  final List<Pickup> pickups = [];
  double _pickupsUntil = 8;
  bool gas = false, brake = false;
  bool crashed = false;
  int _last = 0;

  HillClimbLogic({Random? random}) : rng = random ?? Random() {
    _spawnPickups(0, 60);
    _pickupsUntil = 60;
  }

  bool get airborne => y > 0.02;
  double get slope => hillSlope(x);
  double get groundY => hillHeight(x);

  void pressGas() => gas = true;
  void releaseGas() => gas = false;
  void pressBrake() => brake = true;
  void releaseBrake() => brake = false;

  void _spawnPickups(double from, double to) {
    while (_pickupsUntil < to) {
      final px = _pickupsUntil + rng.nextDouble() * 6;
      final fuelCrate = rng.nextDouble() < 0.28;
      pickups.add(Pickup(
          px, 0.9 + rng.nextDouble() * 0.6, fuelCrate)); // floats over ground
      _pickupsUntil = px + 7 + rng.nextDouble() * 10;
    }
  }

  @override
  void step(int now) {
    final dt = ((now - _last) / 1000).clamp(0.0, 0.05);
    _last = now;
    if (crashed) return;

    final onGround = !airborne;
    if (onGround) {
      final s = slope;
      // The engine pushes along the slope; gravity pulls you down it.
      var a = 0.0;
      if (gas && fuel > 0) {
        a += enginePower * cos(atan(s)) * 1.0;
        fuel = max(0, fuel - fuelUsePerSecond * dt);
      }
      if (brake) a -= vx > 0.1 ? brakePower : enginePower * 0.5;
      a -= gravity * s * 0.55; // downhill speeds up, uphill drags back
      a -= vx * 0.12; // rolling friction
      vx = (vx + a * dt).clamp(-6.0, maxSpeed);
      // Snap to the ground and follow the slope.
      y = 0;
      vy = 0;
      x += vx * dt;
      // Launching off a crest: the ground falls away faster than we can follow.
      if (vx > 4) {
        final ahead = hillHeight(x + 0.05);
        final drop = hillHeight(x) - ahead;
        if (drop / 0.05 > vx * 0.9) {
          y = 0.02;
          vy = vx * (hillHeight(x) - hillHeight(x + 0.15)) / 0.15 * 0.5;
        }
      }
    } else {
      vy += gravity * dt;
      x += vx * dt;
      y += vy * dt;
      if (y <= 0) {
        // Landing: a hard landing against a steep uphill face crashes the car.
        final impact = -vy;
        y = 0;
        if (impact > 9 && slope > 0.9) {
          crashed = true;
          HapticFeedback.heavyImpact().ignore();
          gameOver(1400);
        } else {
          vy = 0;
          vx *= 0.92; // a thud, some speed lost
          if (impact > 6) HapticFeedback.selectionClick().ignore();
        }
      }
    }

    score = x.floor() * 1 + coins * 25;
    _spawnPickups(x - 10, x + 70);
    // Collect pickups we drive (or fly) past.
    for (var i = 0; i < pickups.length; i++) {
      final p = pickups[i];
      if (p.taken) continue;
      final py = hillHeight(p.x) + p.y;
      final cy = hillHeight(x) + y + 0.6;
      final near = (p.x - x).abs() < 1.2 && (py - cy).abs() < 1.5;
      if (near) {
        pickups[i] = Pickup(p.x, p.y, p.fuel, true);
        if (p.fuel) {
          fuel = min(fuelCapacity, fuel + 45);
        } else {
          coins++;
        }
        HapticFeedback.selectionClick().ignore();
      }
    }
    pickups.removeWhere((p) => p.x < x - 20);
    if (fuel <= 0 && !gas && vx.abs() < 0.3) {
      gameOver(1200); // out of fuel and stopped
    }
    if (fuel <= 0 && vx.abs() < 0.05 && onGround) gameOver(1200);
    notifyListeners();
  }

  /// Bonus metres for airtime: awarded on landing.
  int get displayScore => score;
}

final hillClimbInfo = LocalGameInfo(
  id: 'hill_climb',
  title: 'Hill Climb',
  emoji: '🚙',
  color: const Color(0xFFE65100),
  tagline: 'Drive the hills, collect coins, watch your fuel!',
  rules: const [
    'Hold GAS (right) to drive, BRAKE (left) to slow down or back up.',
    'Collect coins (25 points each) and fuel cans to keep the tank full.',
    'Land jumps smoothly — a hard landing on a steep face crashes the car.',
    'Out of fuel and stopped? The run is over. Score = metres driven + coins.',
  ],
  scoreUnit: 'points',
  splitScreen: false,
  minPlayers: 1,
  maxPlayers: 1,
  play: (players, onFinished) => TickingPlay<HillClimbLogic>(
    create: () => HillClimbLogic(),
    onFinished: onFinished,
    builder: (context, g) => SoloFrame(
      title: 'Hill Climb',
      score: g.displayScore,
      extra: '🪙 ${g.coins}',
      child: HillClimbView(g: g),
    ),
  ),
);

class HillClimbView extends StatelessWidget {
  final HillClimbLogic g;
  const HillClimbView({super.key, required this.g});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          child: SceneFrame(
              child: CustomPaint(size: Size.infinite, painter: _TrackPainter(g))),
        ),
      ),
      // Pedals.
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Row(children: [
            Expanded(
              child: _Pedal(
                label: 'BRAKE',
                icon: Icons.undo_rounded,
                color: const Color(0xFFEF5350),
                onDown: g.pressBrake,
                onUp: g.releaseBrake,
              ),
            ),
            const SizedBox(width: 10),
            // Fuel gauge between the pedals.
            SizedBox(
              width: 64,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 10,
                    child: LinearProgressIndicator(
                      value: (g.fuel / HillClimbLogic.fuelCapacity)
                          .clamp(0.0, 1.0),
                      backgroundColor: Colors.white24,
                      valueColor: AlwaysStoppedAnimation(
                        g.fuel < 25
                            ? const Color(0xFFFF5252)
                            : const Color(0xFF66BB6A),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                const Text('FUEL',
                    style: TextStyle(
                        fontFamily: Fonts.body,
                        fontSize: 9,
                        color: Colors.white70,
                        letterSpacing: 1)),
              ]),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Pedal(
                label: 'GAS',
                icon: Icons.play_arrow_rounded,
                color: const Color(0xFF43A047),
                onDown: g.pressGas,
                onUp: g.releaseGas,
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _Pedal extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onDown, onUp;
  const _Pedal(
      {required this.label,
      required this.icon,
      required this.color,
      required this.onDown,
      required this.onUp});

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => onDown(),
      onPointerUp: (_) => onUp(),
      onPointerCancel: (_) => onUp(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onDown(),
        onTapUp: (_) => onUp(),
        onTapCancel: onUp,
        child: Container(
          height: 62,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white24, width: 2),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: Colors.white, size: 28),
              const SizedBox(width: 6),
              Text(label,
                  style: const TextStyle(
                      fontFamily: Fonts.display,
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      letterSpacing: 1)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  final HillClimbLogic g;
  _TrackPainter(this.g);

  @override
  void paint(Canvas canvas, Size size) {
    final m = size.width / 14; // pixels per metre (14 m visible)
    final horizon = size.height * 0.62;

    // Sky.
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF4A90D9), Color(0xFFBFE3FF)])
              .createShader(Offset.zero & size));

    // Sun.
    canvas.drawCircle(Offset(size.width * 0.82, size.height * 0.14),
        size.width * 0.05, Paint()..color = const Color(0xFFFFF176));
    // Clouds (parallax).
    final cloud = Paint()..color = Colors.white.withValues(alpha: 0.9);
    for (var i = 0; i < 4; i++) {
      final cx =
          (i * size.width * 0.33 - g.x * m * 0.1) % (size.width + 120) - 60;
      final cy = size.height * (0.1 + 0.08 * (i % 2));
      canvas.drawOval(
          Rect.fromCenter(center: Offset(cx, cy), width: 76, height: 26),
          cloud);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(cx + 20, cy - 9), width: 44, height: 22),
          cloud);
    }

    // Far mountains (slower parallax).
    final mtn = Paint()..color = const Color(0xFF7BA3C9);
    for (var i = -1; i < 8; i++) {
      final bx = i * size.width * 0.28 - (g.x * m * 0.2) % (size.width * 0.28);
      final bh = size.height * (0.18 + 0.07 * ((i % 3).abs()));
      canvas.drawPath(
          Path()
            ..moveTo(bx - size.width * 0.16, horizon)
            ..lineTo(bx, horizon - bh)
            ..lineTo(bx + size.width * 0.16, horizon)
            ..close(),
          mtn);
    }

    // Ground: sample the hill height across the screen. The camera keeps the car
    // about a third from the left, clamped so the start of the track stays visible.
    final camX = max(6.0, g.x);
    Offset groundAt(double sx) {
      final wx = camX + (sx / m) - 4.5; // world metres at this screen x
      final hy = hillHeight(wx);
      return Offset(sx, horizon - hy * m * 1.6);
    }

    final path = Path()..moveTo(0, groundAt(0).dy);
    for (var sx = 0.0; sx <= size.width; sx += 6) {
      path.lineTo(sx, groundAt(sx).dy);
    }
    path
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF8D6E63), Color(0xFF5D4037)])
              .createShader(Offset.zero & size));
    // Grass edge on top of the ground.
    final grass = Path()..moveTo(0, groundAt(0).dy);
    for (var sx = 0.0; sx <= size.width; sx += 6) {
      grass.lineTo(sx, groundAt(sx).dy);
    }
    grass.lineTo(size.width, groundAt(size.width).dy + 5);
    for (var sx = size.width; sx >= 0; sx -= 6) {
      grass.lineTo(sx, groundAt(sx).dy + 5);
    }
    grass.close();
    canvas.drawPath(grass, Paint()..color = const Color(0xFF66BB6A));

    // Pickups: coins and fuel cans.
    for (final p in g.pickups) {
      if (p.taken) continue;
      final sx = (p.x - camX + 4.5) * m;
      if (sx < -20 || sx > size.width + 20) continue;
      final sy = horizon - (hillHeight(p.x) + p.y) * m * 1.6;
      if (p.fuel) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(
                    center: Offset(sx, sy), width: 14, height: 18),
                const Radius.circular(3)),
            Paint()..color = const Color(0xFF43A047));
        canvas.drawRect(
            Rect.fromLTWH(sx - 4, sy - 10, 8, 4),
            Paint()..color = const Color(0xFF2E7D32));
        final tp = TextPainter(
          text: const TextSpan(
              text: '⛽',
              style: TextStyle(fontSize: 10)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(sx - tp.width / 2, sy - tp.height / 2));
      } else {
        canvas.drawCircle(
            Offset(sx, sy), 8, Paint()..color = const Color(0xFFFFD54F));
        canvas.drawCircle(Offset(sx, sy), 8,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = const Color(0xFFF9A825));
        canvas.drawCircle(
            Offset(sx, sy), 4, Paint()..color = const Color(0xFFFF8F00));
      }
    }

    // Car: sits on the ground (or flies at g.y above it), tilted to the slope.
    final carSx = 4.5 * m;
    final wheelBase = 1.5 * m;
    final wheelR = m * 0.42;
    final carX = g.x;
    final bodyAngle = g.airborne
        ? -atan2(g.vy, max(1, g.vx)) * 0.6
        : -atan(hillSlope(carX));
    final wheelGroundBack = Offset(carSx - wheelBase / 2,
        horizon - (hillHeight(carX - 0.75) + g.y) * m * 1.6 - wheelR);
    final wheelGroundFront = Offset(carSx + wheelBase / 2,
        horizon - (hillHeight(carX + 0.75) + g.y) * m * 1.6 - wheelR);
    final bodyCenter =
        Offset((wheelGroundBack.dx + wheelGroundFront.dx) / 2,
            (wheelGroundBack.dy + wheelGroundFront.dy) / 2 - m * 0.75);

    // Shadow on the ground.
    final shX = carSx;
    final shY = horizon - hillHeight(carX) * m * 1.6;
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(shX, shY + 4),
            width: wheelBase * (g.airborne ? 0.7 : 1.15),
            height: 7),
        Paint()..color = Colors.black26);

    // Body: red jeep.
    canvas.save();
    canvas.translate(bodyCenter.dx, bodyCenter.dy);
    canvas.rotate(bodyAngle);
    final red = Paint()
      ..color = g.crashed ? const Color(0xFFB71C1C) : const Color(0xFFE53935);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset.zero, width: m * 2.0, height: m * 0.85),
            const Radius.circular(6)),
        red);
    // Cabin.
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(-m * 0.35, -m * 1.05, m * 1.05, m * 0.85),
            const Radius.circular(5)),
        red);
    // Windscreen and window.
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(-m * 0.22, -m * 0.92, m * 0.8, m * 0.6),
            const Radius.circular(4)),
        Paint()..color = const Color(0xFFB3E5FC));
    // Exhaust puff when on the gas.
    if (g.gas && !g.airborne) {
      canvas.drawCircle(
          Offset(-m * 1.15, m * 0.2),
          m * (0.12 + (g.now ~/ 90 % 3) * 0.06),
          Paint()..color = const Color(0x55999999));
    }
    canvas.restore();

    // Wheels (spin with speed).
    for (final w in [wheelGroundBack, wheelGroundFront]) {
      canvas.drawCircle(w, wheelR, Paint()..color = const Color(0xFF212121));
      canvas.drawCircle(w, wheelR * 0.45,
          Paint()..color = const Color(0xFF9E9E9E));
      // Spoke, rotated by distance travelled.
      final a = g.x * 1.8;
      canvas.drawLine(
          w,
          Offset(w.dx + cos(a) * wheelR * 0.4, w.dy + sin(a) * wheelR * 0.4),
          Paint()
            ..color = const Color(0xFF616161)
            ..strokeWidth = 2);
    }

    // Crash flash.
    if (g.crashed) {
      canvas.drawRect(Offset.zero & size,
          Paint()..color = const Color(0x33000000));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
