import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/ui/components.dart';
import '../../guess_person/models/gp_player.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import '../shell/game_hud.dart';
import '../shell/corner_pods.dart';
import '../party/party_widgets.dart' show GameTopBar;
import '../shell/local_game_shell.dart' show ResultScope;
import '../shell/ticking_play.dart';
import '../widgets/pawn.dart';

/// Classic Snakes & Ladders, 2-6 players. Roll, move, climb ladders, slide down snakes.
/// A 6 rolls again. You need the exact number to land on 100 (otherwise you stay put).
class SnakesLaddersLogic extends LocalGameLogic {
  static const ladders = {
    4: 14,
    9: 31,
    20: 38,
    28: 84,
    40: 59,
    51: 67,
    63: 81,
    71: 91
  };
  static const snakes = {
    17: 7,
    54: 34,
    62: 19,
    64: 60,
    87: 24,
    93: 73,
    95: 75,
    99: 78
  };
  final int players;
  final Random _random;
  final List<int> pos; // 0 = not on the board yet
  int turn = 0;
  int? lastRoll;
  int? winner;
  String message = 'Tap the dice to roll';
  int rolls = 0; // bumps on every roll, for the dice animation

  SnakesLaddersLogic({this.players = 2, Random? random})
      : _random = random ?? Random(),
        pos = List.filled(players, 0);

  @override
  bool get finished => winner != null;
  @override
  List<int> get scores =>
      [for (var i = 0; i < players; i++) winner == i ? 1 : 0];
  @override
  void update(int elapsedMs) {}

  /// Rolls for the current player (or uses [value], for tests) and moves them.
  int? roll([int? value]) {
    if (forward('roll', const [])) return null;
    if (finished) return null;
    final r = value ?? _random.nextInt(6) + 1;
    lastRoll = r;
    rolls++;
    final p = turn;
    final target = pos[p] + r;
    if (target > 100) {
      message = 'Need exactly ${100 - pos[p]} to finish';
    } else {
      var land = target;
      if (ladders.containsKey(land)) {
        message = '🪜 Ladder! Up from $land to ${ladders[land]}';
        land = ladders[land]!;
      } else if (snakes.containsKey(land)) {
        message = '🐍 Snake! Down from $land to ${snakes[land]}';
        land = snakes[land]!;
      } else {
        message = 'Moved to $land';
      }
      pos[p] = land;
      if (land == 100) {
        winner = p;
        message = 'Reached 100!';
        notifyListeners();
        return r;
      }
    }
    if (r == 6) {
      message += ' · Rolled 6, go again!';
    } else {
      turn = (turn + 1) % players;
    }
    notifyListeners();
    return r;
  }

  /// Grid position of square [n] (1-100): row 0 is the top. Rows snake left/right.
  static (int col, int row) cell(int n) {
    final i = n - 1;
    final rowFromBottom = i ~/ 10;
    final c = rowFromBottom.isEven ? i % 10 : 9 - i % 10;
    return (c, 9 - rowFromBottom);
  }
}

final snakesLaddersInfo = LocalGameInfo(
  id: 'snakes_ladders',
  title: 'Snakes & Ladders',
  emoji: '🐍',
  color: const Color(0xFF2EAA4F),
  tagline: 'Climb up, slide down, race to 100!',
  rules: const [
    'Take turns tapping the dice. Your token moves that many squares.',
    'Land at the foot of a ladder to climb up; land on a snake head and slide down.',
    'Rolling a 6 gives you another roll. You need the exact number to land on 100.',
  ],
  scoreUnit: 'wins',
  splitScreen: false,
  maxPlayers: 6,
  bot: botFor<SnakesLaddersLogic>((g, b, now) {
    if (g.finished || g.turn != b.seat) return;
    if (b.thinkFirst(g.rolls, now, 800, 1400)) g.roll();
  }),
  online: RelaySpec<SnakesLaddersLogic>(
    create: (n) => SnakesLaddersLogic(players: n),
    save: (g) => {
      'pos': g.pos,
      'turn': g.turn,
      'roll': g.lastRoll,
      'rolls': g.rolls,
      'winner': g.winner,
      'msg': g.message
    },
    load: (g, s, me) {
      g.pos.setAll(0, ints(s['pos']));
      g.turn = asInt(s['turn']);
      g.lastRoll = nInt(s['roll']);
      g.rolls = asInt(s['rolls']);
      g.winner = nInt(s['winner']);
      g.message = s['msg'] as String;
    },
    apply: (g, from, name, a) {
      if (name == 'roll' && from == g.turn) g.roll();
    },
    view: (context, g, players, me) => _SnlTable(players: players, g: g),
  ),
  play: (players, onFinished) => TickingPlay<SnakesLaddersLogic>(
    create: () => SnakesLaddersLogic(players: players.length),
    onFinished: onFinished,
    builder: (context, g) => _SnlTable(players: players, g: g),
  ),
);

class _SnlTable extends StatelessWidget {
  final List<GpPlayer> players;
  final SnakesLaddersLogic g;
  const _SnlTable({required this.players, required this.g});

  @override
  Widget build(BuildContext context) {
    final current = players[g.turn];
    ResultScope.of(context)?.subtitle =
        g.winner == null ? null : '${players[g.winner!].name} reached 100';
    return MomentWatcher<int>(
      value: g.rolls,
      onChange: (fx, _, __) {
        final m = g.message;
        if (m.contains('Ladder!')) {
          keyMoment(fx, 'LADDER!',
              sub: stripEmoji(m).replaceFirst('Ladder! ', ''), sound: 'jump');
        } else if (m.contains('Snake!')) {
          keyMoment(fx, 'SNAKE!',
              sub: stripEmoji(m).replaceFirst('Snake! ', ''),
              sound: 'lose',
              color: StatusColors.danger,
              buzz: HapticWeight.heavy,
              shake: true);
        } else if (g.lastRoll == 6 && !g.finished) {
          fx?.pop('ROLL AGAIN');
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.s, Space.xs, Space.s, Space.m),
        child: Column(children: [
          GameTopBar(
            title: 'Snakes & Ladders',
            subtitle: g.finished ? 'Game over' : '${current.name}: roll',
          ),
          const SizedBox(height: Space.xs),
          Expanded(
            child: CornerPodsAround(
              players: players,
              seats: CornerSeats.around(players.length),
              turn: g.finished ? null : g.turn,
              status: g.message,
              score: (i) => '${g.pos[i]}',
              tag: (i) => i == g.turn && !g.finished ? 'ROLL' : null,
              prompt: (i) => !g.finished && i == g.turn
                  ? '${possessive(current.name)} roll'
                  : null,
              action: (i) => CornerDie(
                value: i == g.turn ? (g.lastRoll ?? 1) : 1,
                rollId: i == g.turn ? g.rolls : 0,
                color: players[i].color,
                active: !g.finished && i == g.turn,
                onRoll: !g.finished && i == g.turn
                    ? () {
                        haptic(HapticWeight.medium);
                        GameAudio.sfx('throw');
                        g.roll();
                      }
                    : null,
              ),
              board: AspectRatio(
                aspectRatio: 1,
                child: Semantics(
                  label: 'Board. ${[
                    for (var i = 0; i < players.length; i++)
                      '${players[i].name} on ${g.pos[i]}'
                  ].join(', ')}',
                  child: BoardFrame(
                      child: RepaintBoundary(
                          child: _Board(players: players, g: g))),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Board extends StatelessWidget {
  final List<GpPlayer> players;
  final SnakesLaddersLogic g;
  const _Board({required this.players, required this.g});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final s = c.maxWidth / 10;
      final tokens = <Widget>[];
      for (var p = 0; p < players.length; p++) {
        final n = g.pos[p];
        if (n == 0) continue;
        final (col, row) = SnakesLaddersLogic.cell(n);
        // Fan out tokens sharing a square.
        final same = [
          for (var q = 0; q < players.length; q++)
            if (g.pos[q] == n) q
        ];
        final k = same.indexOf(p);
        final off = same.length == 1
            ? Offset.zero
            : Offset(cos(k * 2 * pi / same.length),
                    sin(k * 2 * pi / same.length)) *
                s *
                0.2;
        tokens.add(AnimatedPositioned(
          key: ValueKey('t$p'),
          duration: Motion.of(context, const Duration(milliseconds: 600)),
          curve: Curves.easeInOutCubic,
          left: col * s + s * 0.17 + off.dx,
          top: row * s + s * 0.12 + off.dy,
          width: s * 0.66,
          height: s * 0.66,
          child: CustomPaint(
              painter: PawnPainter(players[p].color,
                  PlayerPalette.indexOf(players[p].color) ?? p,
                  glow: p == g.turn && !g.finished)),
        ));
      }
      return Stack(children: [
        const Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _SnlPainter()))),
        ...tokens,
      ]);
    });
  }
}

/// Classic printed board: bright alternating squares (red, yellow, green, blue on cream)
/// numbered 1-100 boustrophedon, chunky 3D wooden ladders and smooth curved snakes with
/// a shaded body, diamond scales, a pale belly, eyes and a forked tongue.
class _SnlPainter extends CustomPainter {
  const _SnlPainter();
  static const _cream = Color(0xFFFFF6E0);
  static const _brights = [
    Color(0xFFFF8A80), // red
    Color(0xFFFFE082), // yellow
    Color(0xFFA5D6A7), // green
    Color(0xFF90CAF9), // blue
  ];
  static const _ink = Color(0xFF3A2A1E);
  static const _snakes = [
    (Color(0xFF43C15F), Color(0xFF1B7A35)),
    (Color(0xFFE53935), Color(0xFF8E1C1A)),
    (Color(0xFF8A5CFF), Color(0xFF4B2BB0)),
    (Color(0xFFFF9A3D), Color(0xFFB85A1A)),
    (Color(0xFF26C6DA), Color(0xFF00838F)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 10;
    Offset centre(int n) {
      final (c, r) = SnakesLaddersLogic.cell(n);
      return Offset((c + 0.5) * s, (r + 0.5) * s);
    }

    final grid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0x40704A20);
    for (var n = 1; n <= 100; n++) {
      final (c, r) = SnakesLaddersLogic.cell(n);
      final rect = Rect.fromLTWH(c * s, r * s, s, s);
      final fill = (c + r).isEven ? _cream : _brights[(n ~/ 2) % _brights.length];
      canvas.drawRect(rect, Paint()..color = fill);
      // A soft inner bevel so each square reads as a printed tile.
      canvas.drawLine(rect.topLeft, rect.topRight,
          Paint()..color = Colors.white.withValues(alpha: 0.6)..strokeWidth = 1.2);
      canvas.drawRect(rect, grid);
      if (n == 100) {
        canvas.drawRect(rect, Paint()..color = const Color(0xFFFFD23F));
        canvas.drawRect(rect, grid);
        paintIcon(
            canvas,
            GameIcons.flag,
            Rect.fromCenter(
                center: rect.center, width: s * 0.62, height: s * 0.62));
      } else {
        final tp = TextPainter(
          text: TextSpan(
              text: '$n',
              style: TextStyle(
                  fontFamily: Fonts.body,
                  color: _ink.withValues(alpha: 0.8),
                  fontSize: s * 0.25,
                  fontWeight: FontWeight.w900)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(c * s + s * 0.07, r * s + s * 0.03));
      }
    }
    {
      // START marker on square 1.
      final (c, r) = SnakesLaddersLogic.cell(1);
      final tp = TextPainter(
        text: TextSpan(
            text: 'START',
            style: TextStyle(
                fontFamily: Fonts.body,
                color: _ink.withValues(alpha: 0.7),
                fontSize: s * 0.15,
                fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas,
          Offset(c * s + (s - tp.width) / 2, r * s + s - tp.height - s * 0.05));
    }

    // Ladders: two thick wooden rails with a lit edge, round rungs and a cast shadow.
    SnakesLaddersLogic.ladders.forEach((from, to) {
      final a = centre(from), b = centre(to);
      final dir = b - a;
      final unit = dir / dir.distance;
      final normal = Offset(-unit.dy, unit.dx) * s * 0.2;
      final ext = unit * s * 0.18; // rails run a little past the squares
      final a0 = a - ext, b0 = b + ext;
      final shadow = Paint()
        ..color = const Color(0x55000000)
        ..strokeWidth = s * 0.12
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.03);
      final rungs = (dir.distance / (s * 0.38)).floor();
      final sh = Offset(s * 0.05, s * 0.07);
      for (final side in [normal, -normal]) {
        canvas.drawLine(a0 + side + sh, b0 + side + sh, shadow);
      }
      final rungPaint = Paint()
        ..strokeWidth = s * 0.075
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF9C6630);
      final rungLit = Paint()
        ..strokeWidth = s * 0.025
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFE2B07A);
      for (var i = 0; i <= rungs; i++) {
        final p = a + dir * (i / max(rungs, 1));
        canvas.drawLine(p + normal + sh * 0.6, p - normal + sh * 0.6,
            shadow..strokeWidth = s * 0.07);
        canvas.drawLine(p + normal, p - normal, rungPaint);
        canvas.drawLine(p + normal - unit * s * 0.015,
            p - normal - unit * s * 0.015, rungLit);
      }
      for (final side in [normal, -normal]) {
        canvas.drawLine(
            a0 + side,
            b0 + side,
            Paint()
              ..color = const Color(0xFF7A4A1E)
              ..strokeWidth = s * 0.12
              ..strokeCap = StrokeCap.round);
        canvas.drawLine(
            a0 + side,
            b0 + side,
            Paint()
              ..color = const Color(0xFFC68A4E)
              ..strokeWidth = s * 0.075
              ..strokeCap = StrokeCap.round);
        canvas.drawLine(
            a0 + side - normal * 0.12,
            b0 + side - normal * 0.12,
            Paint()
              ..color = const Color(0xFFF0C48E)
              ..strokeWidth = s * 0.022
              ..strokeCap = StrokeCap.round);
      }
    });

    // Snakes: a smooth S-curve from head to tail, tapering, with shading and scales.
    var k = 0;
    SnakesLaddersLogic.snakes.forEach((head, tail) {
      final a = centre(head), b = centre(tail);
      final dir = b - a;
      final len = dir.distance;
      final normal = Offset(-dir.dy, dir.dx) / len;
      final waves = max(1.5, len / (s * 2.2));
      final amp = s * 0.42;
      final pts = <Offset>[];
      const steps = 60;
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        final env = sin(t * pi).clamp(0.25, 1.0); // calmer at head and tail
        pts.add(a + dir * t + normal * sin(t * pi * waves) * amp * env);
      }
      final (body, dark) = _snakes[k++ % _snakes.length];
      final light = Color.lerp(body, Colors.white, 0.4)!;
      double width(int i) => s * (0.3 - 0.22 * i / steps);
      // Shadow.
      for (var i = 0; i < steps; i++) {
        canvas.drawLine(
            pts[i] + Offset(s * 0.05, s * 0.07),
            pts[i + 1] + Offset(s * 0.05, s * 0.07),
            Paint()
              ..strokeWidth = width(i)
              ..strokeCap = StrokeCap.round
              ..color = const Color(0x40000000));
      }
      // Outline, body, then a lit stripe along the back.
      for (var i = 0; i < steps; i++) {
        canvas.drawLine(
            pts[i],
            pts[i + 1],
            Paint()
              ..strokeWidth = width(i) + s * 0.04
              ..strokeCap = StrokeCap.round
              ..color = dark);
      }
      for (var i = 0; i < steps; i++) {
        canvas.drawLine(
            pts[i],
            pts[i + 1],
            Paint()
              ..strokeWidth = width(i)
              ..strokeCap = StrokeCap.round
              ..color = body);
      }
      for (var i = 0; i < steps; i++) {
        final d = pts[i + 1] - pts[i];
        final n = Offset(-d.dy, d.dx) / max(d.distance, 0.001);
        final off = n * width(i) * 0.22;
        canvas.drawLine(
            pts[i] + off,
            pts[i + 1] + off,
            Paint()
              ..strokeWidth = width(i) * 0.28
              ..strokeCap = StrokeCap.round
              ..color = light.withValues(alpha: 0.75));
      }
      // Diamond scales.
      for (var i = 4; i < steps - 2; i += 4) {
        final d = pts[i + 1] - pts[i];
        final u = d / max(d.distance, 0.001);
        final n = Offset(-u.dy, u.dx);
        final w = width(i) * 0.32;
        final c = pts[i] - n * width(i) * 0.08;
        canvas.drawPath(
            Path()
              ..moveTo((c + u * w).dx, (c + u * w).dy)
              ..lineTo((c + n * w * 0.7).dx, (c + n * w * 0.7).dy)
              ..lineTo((c - u * w).dx, (c - u * w).dy)
              ..lineTo((c - n * w * 0.7).dx, (c - n * w * 0.7).dy)
              ..close(),
            Paint()..color = dark.withValues(alpha: 0.75));
      }
      // Head.
      final fwd = (pts[0] - pts[2]) / (pts[0] - pts[2]).distance;
      final side = Offset(-fwd.dy, fwd.dx);
      final hc = a + fwd * s * 0.04;
      canvas.save();
      canvas.translate(hc.dx, hc.dy);
      canvas.rotate(atan2(fwd.dy, fwd.dx));
      final oval = Rect.fromCenter(
          center: Offset.zero, width: s * 0.56, height: s * 0.42);
      canvas.drawOval(oval.inflate(s * 0.02), Paint()..color = dark);
      canvas.drawOval(
          oval,
          Paint()
            ..shader = RadialGradient(
                    center: const Alignment(-0.2, -0.4),
                    colors: [light, body])
                .createShader(oval));
      canvas.restore();
      canvas.drawPath(
          Path()
            ..moveTo((hc + fwd * s * 0.26).dx, (hc + fwd * s * 0.26).dy)
            ..lineTo((hc + fwd * s * 0.42).dx, (hc + fwd * s * 0.42).dy)
            ..moveTo((hc + fwd * s * 0.42).dx, (hc + fwd * s * 0.42).dy)
            ..lineTo((hc + fwd * s * 0.5 + side * s * 0.05).dx,
                (hc + fwd * s * 0.5 + side * s * 0.05).dy)
            ..moveTo((hc + fwd * s * 0.42).dx, (hc + fwd * s * 0.42).dy)
            ..lineTo((hc + fwd * s * 0.5 - side * s * 0.05).dx,
                (hc + fwd * s * 0.5 - side * s * 0.05).dy),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color(0xFFE53935)
            ..strokeWidth = s * 0.03
            ..strokeCap = StrokeCap.round);
      for (final sgn in [-1.0, 1.0]) {
        final e = hc + side * sgn * s * 0.11 + fwd * s * 0.07;
        canvas.drawCircle(e, s * 0.065, Paint()..color = Colors.white);
        canvas.drawCircle(
            e + fwd * s * 0.015, s * 0.034, Paint()..color = Colors.black);
        canvas.drawCircle(e - side * s * 0.015 - fwd * s * 0.01, s * 0.012,
            Paint()..color = Colors.white);
      }
    });
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
