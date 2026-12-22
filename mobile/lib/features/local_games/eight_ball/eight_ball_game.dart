import 'dart:math';
import 'package:flutter/material.dart';
import '../../guess_person/models/gp_player.dart';
import '../../../core/ui/components.dart';
import '../shell/local_game_shell.dart' show PauseButton;
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import '../shell/ticking_play.dart';
import '../table/table_physics.dart';

/// Table geometry in units of the table's short side (playing surface 2:1).
class PoolTable {
  static const double ballR = 0.0225; // 2.25 in ball on a 50 in wide bed
  static const double headX = 0.5; // head string (a quarter of the length)
  static const double footX = 1.5; // foot spot
  static const double cornerR = 0.052;
  static const double sideR = 0.046;
}

/// Eight-ball under WPA rules. Solids 1-7, stripes 9-15, the 8 last. The table is
/// open after the break; the first legal pot after the break assigns groups. The cue
/// ball must hit one of your group first (any non-8 ball on an open table, the 8 once
/// your group is cleared), and after contact a ball must be pocketed or any ball must
/// reach a cushion. Any foul gives the opponent ball in hand anywhere (behind the head
/// string after a scratch on the break). Pocketing the 8 on the break re-spots it.
/// Pocketing the 8 before your group is cleared, or on a foul, loses.
class EightBallLogic extends LocalGameLogic {
  static const cue = 0;
  static const eight = 8;
  static const maxShotMs = 15000;

  final TableSim table;
  int turn = 0;

  /// The player who has solids, or null while the table is open.
  int? solidsPlayer;
  int? winner;
  bool moving = false;
  bool breakShot = true;
  bool ballInHand = false;
  bool kitchenOnly = false; // ball in hand restricted behind the head string
  String message = 'Break! Pull back from the cue ball and let go';
  int _last = -1;
  int _shotStart = 0;
  bool _wasOnEight = false;
  final Set<int> _before = {};

  EightBallLogic({int? seed}) : table = _rack(Random(seed));

  static TableSim _rack(Random rng) {
    const r = PoolTable.ballR;
    const d = 2 * r + 0.0002;
    final slots = <Offset>[];
    for (var row = 0; row < 5; row++) {
      for (var i = 0; i <= row; i++) {
        slots.add(
          Offset(
            PoolTable.footX + row * d * sqrt(3) / 2,
            0.5 + (i - row / 2) * d,
          ),
        );
      }
    }
    // Slot indices: 0 apex, 4 = centre of the third row, 10 and 14 = back corners.
    final pos = <int, Offset>{};
    pos[1] = slots[0];
    pos[eight] = slots[4];
    final solids = [2, 3, 4, 5, 6, 7]..shuffle(rng);
    final stripes = [9, 10, 11, 12, 13, 14, 15]..shuffle(rng);
    final cornerSolid = solids.removeLast();
    final cornerStripe = stripes.removeLast();
    if (rng.nextBool()) {
      pos[cornerSolid] = slots[10];
      pos[cornerStripe] = slots[14];
    } else {
      pos[cornerSolid] = slots[14];
      pos[cornerStripe] = slots[10];
    }
    final rest = [...solids, ...stripes]..shuffle(rng);
    final free = [
      for (var k = 0; k < 15; k++)
        if (k != 0 && k != 4 && k != 10 && k != 14) k,
    ];
    for (var k = 0; k < rest.length; k++) {
      pos[rest[k]] = slots[free[k]];
    }
    final pucks = <Puck>[
      Puck(cue, PoolTable.headX, 0.5, r: r, mass: 1),
      for (var id = 1; id <= 15; id++) Puck(id, pos[id]!.dx, pos[id]!.dy, r: r),
    ];
    return TableSim(
      w: 2,
      h: 1,
      pucks: pucks,
      pockets: const [
        Offset(0, 0),
        Offset(1, -0.012),
        Offset(2, 0),
        Offset(0, 1),
        Offset(1, 1.012),
        Offset(2, 1),
      ],
      pocketR: PoolTable.cornerR,
      friction: 0.35,
      rolling: 0.22,
      restitution: 0.95,
      cushionRestitution: 0.78,
    );
  }

  bool solid(int id) => id >= 1 && id <= 7;
  bool stripe(int id) => id >= 9 && id <= 15;

  /// True if [player]'s group is solids; null while the table is open.
  bool? hasSolids(int player) =>
      solidsPlayer == null ? null : solidsPlayer == player;

  bool inGroup(int player, int id) {
    final s = hasSolids(player);
    if (s == null) return false;
    return s ? solid(id) : stripe(id);
  }

  int left(int player) {
    final s = hasSolids(player);
    if (s == null) return 7;
    return table.pucks
        .where((p) => !p.pocketed && (s ? solid(p.id) : stripe(p.id)))
        .length;
  }

  bool onEight(int player) => solidsPlayer != null && left(player) == 0;

  @override
  bool get finished => winner != null;
  @override
  List<int> get scores => [winner == 0 ? 1 : 0, winner == 1 ? 1 : 0];

  @override
  void update(int ms) {
    if (!moving) {
      _last = ms;
      return;
    }
    if (_last < 0) {
      _last = ms;
      _shotStart = ms;
    }
    final dt = ((ms - _last) / 1000).clamp(0.0, 0.05);
    _last = ms;
    table.step(dt);
    if (ms - _shotStart > maxShotMs) table.halt();
    if (table.resting) _settle();
    notifyListeners();
  }

  /// Whether the cue ball may be placed at ([x], [y]) with ball in hand.
  bool canPlace(double x, double y) {
    if (!ballInHand) return false;
    if (kitchenOnly && x > PoolTable.headX) return false;
    return !table.blocked(x, y, PoolTable.ballR, exceptId: cue);
  }

  void placeCue(int player, double x, double y) {
    if (forward('place', [player, x, y])) return;
    if (!ballInHand || player != turn || moving || finished) return;
    if (!x.isFinite || !y.isFinite || !canPlace(x, y)) return;
    final c = table.byId(cue);
    c.pocketed = false;
    c.x = x;
    c.y = y;
    c.vx = c.vy = 0;
    notifyListeners();
  }

  void shoot(int player, double angle, double power) {
    if (forward('shoot', [player, angle, power])) return;
    if (finished || moving || player != turn) return;
    if (!angle.isFinite || !power.isFinite) return;
    final c = table.byId(cue);
    if (c.pocketed) return;
    final p = power.clamp(0.03, 1.0);
    final speed = 0.4 + p * (breakShot ? 5.6 : 4.6);
    c.vx = cos(angle) * speed;
    c.vy = sin(angle) * speed;
    _wasOnEight = onEight(turn);
    _before
      ..clear()
      ..addAll({
        for (final q in table.pucks)
          if (q.pocketed) q.id,
      });
    table.beginShot();
    ballInHand = false;
    kitchenOnly = false;
    moving = true;
    _last = -1;
    message = '';
    notifyListeners();
  }

  void _settle() {
    moving = false;
    table.halt();
    resolveShot(
      pocketed: [
        for (final id in table.pocketOrder)
          if (!_before.contains(id)) id,
      ],
      firstHit: table.firstHit,
      cushionAfterContact: table.cushionAfterContact,
      cushionBalls: table.cushionBalls,
      wasOnEight: _wasOnEight,
    );
  }

  /// Applies the WPA rules to one finished shot. Public for tests.
  @visibleForTesting
  void resolveShot({
    required List<int> pocketed,
    required int? firstHit,
    Set<int> cushionAfterContact = const {},
    Set<int> cushionBalls = const {},
    bool? wasOnEight,
  }) {
    final me = turn, opp = 1 - turn;
    final onEightBefore = wasOnEight ?? onEight(me);
    final wasBreak = breakShot;
    breakShot = false;
    final scratch = pocketed.contains(cue);
    final eightIn = pocketed.contains(eight);
    final objects = pocketed.where((id) => id != cue).toList();

    String? foul;
    if (firstHit == null) {
      foul = 'No ball hit';
    } else if (!wasBreak) {
      final open = solidsPlayer == null;
      if (open && firstHit == eight) {
        foul = 'The 8 cannot be hit first on an open table';
      } else if (!open && onEightBefore && firstHit != eight) {
        foul = 'You must hit the 8 first';
      } else if (!open && !onEightBefore && !inGroup(me, firstHit)) {
        foul = 'Wrong ball hit first';
      } else if (objects.isEmpty && cushionAfterContact.isEmpty) {
        foul = 'No ball reached a cushion';
      }
    } else if (objects.isEmpty &&
        cushionBalls.where((id) => id != cue).length < 4) {
      foul = 'Illegal break: four balls must reach a cushion';
    }
    if (scratch) foul = wasBreak ? 'Scratch on the break' : 'Scratch';

    if (eightIn) {
      if (wasBreak) {
        _spotEight();
        message = 'The 8 went down on the break and is re-spotted';
      } else {
        if (onEightBefore && foul == null) {
          winner = me;
          message = 'Eight ball! Game over';
        } else {
          winner = opp;
          message = foul != null
              ? 'Foul on the 8: $foul'
              : 'The 8 went down too early';
        }
        return;
      }
    }

    if (foul != null) {
      _giveBallInHand(kitchen: wasBreak && scratch);
      message = '$foul. Ball in hand';
      turn = opp;
      return;
    }

    if (!wasBreak && solidsPlayer == null) {
      final first = objects.where((id) => solid(id) || stripe(id)).firstOrNull;
      if (first != null) {
        solidsPlayer = solid(first) ? me : opp;
        message = solid(first) ? 'You have solids' : 'You have stripes';
      }
    }

    final continues = wasBreak
        ? objects.any((id) => id != eight)
        : solidsPlayer == null
        ? false
        : objects.any((id) => inGroup(me, id));
    if (continues) {
      if (message.isEmpty || !message.startsWith('You have')) {
        message = onEight(me) ? 'On the 8. Shoot again' : 'Shoot again';
      } else {
        message = '$message. Shoot again';
      }
    } else {
      turn = opp;
      if (message.isEmpty) message = 'Next player';
    }
  }

  void _giveBallInHand({required bool kitchen}) {
    ballInHand = true;
    kitchenOnly = kitchen;
    final c = table.byId(cue);
    if (c.pocketed || (kitchen && c.x > PoolTable.headX)) {
      c.pocketed = false;
      c.vx = c.vy = 0;
      _placeFree(c, PoolTable.headX * (kitchen ? 0.6 : 1), 0.5);
    }
  }

  void _spotEight() {
    final e = table.byId(eight);
    e.pocketed = false;
    e.vx = e.vy = 0;
    // On the foot spot, or the nearest free point behind it on the long axis.
    for (var k = 0; k < 200; k++) {
      final x = PoolTable.footX + k * 0.005;
      if (x > 2 - e.r) break;
      if (!table.blocked(x, 0.5, e.r, exceptId: eight)) {
        e.x = x;
        e.y = 0.5;
        return;
      }
    }
    _placeFree(e, PoolTable.footX, 0.5);
  }

  void _placeFree(Puck p, double x0, double y0) {
    for (var ring = 0; ring < 60; ring++) {
      final rad = ring * p.r;
      final steps = ring == 0 ? 1 : 8 * ring;
      for (var k = 0; k < steps; k++) {
        final a = k * 2 * pi / steps;
        final x = x0 + cos(a) * rad, y = y0 + sin(a) * rad;
        if (kitchenOnly && x > PoolTable.headX) continue;
        if (!table.blocked(x, y, p.r, exceptId: p.id)) {
          p.x = x;
          p.y = y;
          return;
        }
      }
    }
  }

  String groupLabel(int player) {
    final s = hasSolids(player);
    if (s == null) return 'Open';
    final n = left(player);
    if (n == 0) return 'On the 8';
    return '${s ? 'Solids' : 'Stripes'} $n';
  }

  List<double> pack() => [
    for (final p in table.pucks) ...[p.x, p.y, p.pocketed ? 1.0 : 0.0],
  ];
  void unpack(List<double> v) {
    for (var i = 0; i < table.pucks.length && i * 3 + 2 < v.length; i++) {
      table.pucks[i]
        ..x = v[i * 3]
        ..y = v[i * 3 + 1]
        ..pocketed = v[i * 3 + 2] > 0.5
        ..vx = 0
        ..vy = 0;
    }
  }
}

final eightBallInfo = LocalGameInfo(
  id: 'eight_ball',
  title: 'Eight Ball',
  emoji: '🎱',
  color: const Color(0xFF1B6B3A),
  tagline: 'Pocket your group, then the 8!',
  rules: const [
    'Pull back from anywhere on the table and let go to shoot. The line shows your aim.',
    'The table is open after the break. Your first legal pot after the break gives you solids (1-7) or stripes (9-15).',
    'Hit one of your own balls first, then pocket a ball or send a ball to a cushion. Pot your own ball to shoot again.',
    'Any foul gives your opponent ball in hand: tap or drag to place the cue ball.',
    'Clear your group, then pocket the 8. Potting the 8 early, or fouling on it, loses. The 8 on the break is re-spotted.',
  ],
  scoreUnit: 'wins',
  splitScreen: false,
  minPlayers: 2,
  maxPlayers: 2,
  online: RelaySpec<EightBallLogic>(
    create: (n) => EightBallLogic(),
    save: (g) => {
      'p': g.pack(),
      'turn': g.turn,
      'solids': g.solidsPlayer,
      'win': g.winner,
      'hand': g.ballInHand,
      'kitchen': g.kitchenOnly,
      'break': g.breakShot,
      'msg': g.message,
      'moving': g.moving,
    },
    load: (g, s, me) {
      g.unpack(doubles(s['p']));
      g.turn = asInt(s['turn']);
      g.solidsPlayer = nInt(s['solids']);
      g.winner = nInt(s['win']);
      g.ballInHand = s['hand'] == true;
      g.kitchenOnly = s['kitchen'] == true;
      g.breakShot = s['break'] == true;
      g.message = s['msg'] as String? ?? '';
      g.moving = s['moving'] == true;
    },
    apply: (g, from, name, a) {
      if (from != g.turn || a.length < 3) return;
      if (name == 'shoot') g.shoot(from, asDouble(a[1]), asDouble(a[2]));
      if (name == 'place') g.placeCue(from, asDouble(a[1]), asDouble(a[2]));
    },
    view: (context, g, players, me) =>
        _PoolView(g: g, players: players, me: me),
  ),
  play: (players, onFinished) => TickingPlay<EightBallLogic>(
    create: () => EightBallLogic(),
    onFinished: onFinished,
    builder: (context, g) => _PoolView(g: g, players: players, me: null),
  ),
);

class _PoolView extends StatefulWidget {
  final EightBallLogic g;
  final List<GpPlayer> players;
  final int? me;
  const _PoolView({required this.g, required this.players, required this.me});
  @override
  State<_PoolView> createState() => _PoolViewState();
}

class _PoolViewState extends State<_PoolView> {
  Offset? _start, _now;
  bool _placing = false;
  Offset? _placeAt; // table units while dragging the cue ball

  EightBallLogic get g => widget.g;

  @override
  Widget build(BuildContext context) {
    final seat = widget.me ?? g.turn;
    final myTurn = seat == g.turn && !g.moving && g.winner == null;
    final hint = g.message.isEmpty && !g.moving
        ? (g.ballInHand
              ? 'Ball in hand: drag the cue ball, then pull back to shoot'
              : 'Pull back and let go to shoot')
        : g.message;
    final two = widget.players.length > 1;
    // Portrait table: player 1 sits in the bottom-left corner and player 2 in the
    // top-right corner (diagonally opposite), both outside the table.
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 2),
          child: Row(
            children: [
              const PauseButton(),
              const Spacer(),
              if (two)
                _PoolPanel(g: g, player: widget.players[1], index: 1),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Center(
              child: AspectRatio(
                aspectRatio: PoolPainter.outerAspect,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final geo = PoolGeometry(box.biggest);
                    ({double angle, double power})? shot() {
                      final a = _start, b = _now;
                      if (a == null || b == null || _placing) return null;
                      final d = a - b;
                      if (d.distance < 12) return null;
                      // The pull is read on screen, then turned into table coordinates:
                      // the shot angle sent to the game (and over the network) stays in
                      // table coordinates whatever way the table is drawn.
                      final dt = geo.dirToTable(d);
                      return (
                        angle: atan2(dt.dy, dt.dx),
                        power: (d.distance / (geo.unit * 0.9)).clamp(0.0, 1.0),
                      );
                    }

                    final s = shot();
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: myTurn
                          ? (d) {
                              final c = g.table.byId(EightBallLogic.cue);
                              final t = geo.toTable(d.localPosition);
                              final near =
                                  !c.pocketed &&
                                  (Offset(c.x, c.y) - t).distance <
                                      PoolTable.ballR * 3;
                              setState(() {
                                _placing = g.ballInHand && near;
                                _placeAt = _placing ? t : null;
                                _start = _now = d.localPosition;
                              });
                            }
                          : null,
                      onPanUpdate: myTurn
                          ? (d) => setState(() {
                              _now = d.localPosition;
                              if (_placing) _placeAt = geo.toTable(_now!);
                            })
                          : null,
                      onPanCancel: () => setState(() {
                        _start = _now = _placeAt = null;
                        _placing = false;
                      }),
                      onPanEnd: myTurn
                          ? (_) {
                              final placing = _placing, at = _placeAt;
                              final sh = shot();
                              setState(() {
                                _start = _now = _placeAt = null;
                                _placing = false;
                              });
                              if (placing && at != null) {
                                if (g.canPlace(at.dx, at.dy)) {
                                  g.placeCue(seat, at.dx, at.dy);
                                }
                              } else if (sh != null) {
                                g.shoot(seat, sh.angle, sh.power);
                              }
                            }
                          : null,
                      onTapUp: myTurn && g.ballInHand
                          ? (d) {
                              final t = geo.toTable(d.localPosition);
                              if (g.canPlace(t.dx, t.dy)) {
                                g.placeCue(seat, t.dx, t.dy);
                              }
                            }
                          : null,
                      child: CustomPaint(
                        painter: PoolPainter(
                          g,
                          aimAngle: myTurn ? s?.angle : null,
                          aimPower: myTurn ? s?.power : null,
                          cueOverride: _placeAt,
                          placeOk: _placeAt == null
                              ? true
                              : g.canPlace(_placeAt!.dx, _placeAt!.dy),
                        ),
                        child: const SizedBox.expand(),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (two) _PoolPanel(g: g, player: widget.players[0], index: 0),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hint,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A compact player panel: name, group (open / solids / stripes / on the 8), balls
/// potted (n of 7) and a turn light. Player 1 sits bottom-left, player 2 top-right.
class _PoolPanel extends StatelessWidget {
  final EightBallLogic g;
  final GpPlayer player;
  final int index;
  const _PoolPanel({
    required this.g,
    required this.player,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final active = !g.finished && g.turn == index;
    final color = player.color;
    final fill = active ? fillFor(color) : (t.flat ? Colors.white : t.glass);
    final fg = active ? Colors.white : (t.flat ? t.text : t.onBg);
    final solids = g.hasSolids(index);
    final group = solids == null
        ? 'Open table'
        : g.onEight(index)
        ? 'On the 8'
        : (solids ? 'Solids' : 'Stripes');
    final potted = solids == null ? 0 : 7 - g.left(index);
    final seat = PlayerPalette.indexOf(color);
    return Semantics(
      label:
          '${player.name}, $group, $potted of 7 potted${active ? ', playing now' : ''}',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        constraints: const BoxConstraints(maxWidth: 170),
        padding: const EdgeInsets.fromLTRB(10, 5, 12, 5),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color, width: active ? 3 : 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (seat != null) ...[
                  SizedBox(
                    width: 13,
                    height: 13,
                    child: CustomPaint(
                      painter: PlayerShapePainter(
                        PlayerPalette.shape(seat),
                        active ? Colors.white : color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (active) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              solids == null ? group : '$group  $potted/7',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var k = 0; k < 7; k++)
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: k < potted ? fg : fg.withValues(alpha: 0.25),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Maps between widget pixels and table units. The physics stays in table coordinates
/// (2 long x 1 wide, head string at x = 0.5, foot spot at x = 1.5) and shots and cue
/// placement go over the network in those coordinates. The table is only drawn portrait:
/// table x runs up the screen (head/kitchen end at the bottom, rack end at the top) and
/// table y runs left to right (a quarter turn of the old landscape picture).
class PoolGeometry {
  final Size size;
  PoolGeometry(this.size);
  double get rail => size.width * PoolPainter.railFraction;
  Rect get bed =>
      Rect.fromLTRB(rail, rail, size.width - rail, size.height - rail);
  double get unit => bed.width; // pixels per table unit
  Offset toPx(double x, double y) =>
      Offset(bed.left + y * unit, bed.bottom - x * unit);
  Offset toTable(Offset px) =>
      Offset((bed.bottom - px.dy) / unit, (px.dx - bed.left) / unit);

  /// A direction on screen -> the same direction in table coordinates (and back).
  Offset dirToTable(Offset v) => Offset(-v.dy, v.dx);
  Offset dirToPx(Offset v) => Offset(v.dy, -v.dx);
}

/// Paints a tournament-style table: wooden rails with diamond sights, cushions,
/// pocket jaws, cloth, head string and foot spot, standard ball colours and an aim
/// line with a ghost ball.
class PoolPainter extends CustomPainter {
  static const double railFraction = 0.11;
  // Portrait: the bed is 1 wide and 2 long inside the rails, so width / height is
  // 1 / (2 - 2 * railFraction) of the outer frame.
  static const double outerAspect = 1 / (2 - 2 * railFraction);

  final EightBallLogic g;
  final double? aimAngle;
  final double? aimPower;
  final Offset? cueOverride;
  final bool placeOk;
  PoolPainter(
    this.g, {
    this.aimAngle,
    this.aimPower,
    this.cueOverride,
    this.placeOk = true,
  });

  static const ballColors = <int, Color>{
    1: Color(0xFFF2C200),
    2: Color(0xFF1D4FB8),
    3: Color(0xFFD12A2A),
    4: Color(0xFF5B2A91),
    5: Color(0xFFF07A12),
    6: Color(0xFF167A3A),
    7: Color(0xFF7E1F1F),
    8: Color(0xFF111111),
  };

  static Color colorOf(int id) =>
      ballColors[id > 8 ? id - 8 : id] ?? Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final geo = PoolGeometry(size);
    final outer = Offset.zero & size;
    final rail = geo.rail;
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, Radius.circular(rail * 0.7)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF6A3B1F), Color(0xFF3E200E)],
        ).createShader(outer),
    );
    final bed = geo.bed;
    final cushion = bed.inflate(rail * 0.32);
    canvas.drawRect(cushion, Paint()..color = const Color(0xFF0D5A2C));
    canvas.drawRect(
      bed,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF1E8A45), Color(0xFF136A33)],
          radius: 0.95,
        ).createShader(bed),
    );
    // Diamond sights: three between each pair of pockets.
    final sight = Paint()..color = const Color(0xFFEDE3C8);
    final railMid = rail * 0.34;
    // Long rails run down the left and right; short rails are the top and bottom.
    for (var k = 1; k < 8; k++) {
      if (k == 4) continue;
      final y = bed.top + bed.height * k / 8;
      canvas.drawCircle(Offset(railMid, y), rail * 0.07, sight);
      canvas.drawCircle(Offset(size.width - railMid, y), rail * 0.07, sight);
    }
    for (var k = 1; k < 4; k++) {
      final x = bed.left + bed.width * k / 4;
      canvas.drawCircle(Offset(x, railMid), rail * 0.07, sight);
      canvas.drawCircle(Offset(x, size.height - railMid), rail * 0.07, sight);
    }
    // Head string and foot spot.
    final faint = Paint()
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.18);
    canvas.drawLine(
      geo.toPx(PoolTable.headX, 0),
      geo.toPx(PoolTable.headX, 1),
      faint,
    );
    canvas.drawCircle(
      geo.toPx(PoolTable.footX, 0.5),
      2,
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
    if (g.ballInHand && g.kitchenOnly) {
      canvas.drawRect(
        Rect.fromPoints(geo.toPx(0, 0), geo.toPx(PoolTable.headX, 1)),
        Paint()..color = Colors.white.withValues(alpha: 0.06),
      );
    }
    // Pockets.
    for (var i = 0; i < g.table.pockets.length; i++) {
      final c = g.table.pockets[i];
      final side = i == 1 || i == 4;
      final r = (side ? PoolTable.sideR : PoolTable.cornerR) * geo.unit;
      final o = geo.toPx(c.dx, c.dy);
      canvas.drawCircle(o, r * 1.15, Paint()..color = const Color(0xFF2A1A0E));
      canvas.drawCircle(o, r, Paint()..color = Colors.black);
    }

    final cueBall = g.table.byId(EightBallLogic.cue);
    final cuePos = cueOverride ?? Offset(cueBall.x, cueBall.y);

    // Aim line to the first ball or cushion, with a ghost ball at contact.
    if (aimAngle != null &&
        aimPower != null &&
        !cueBall.pocketed &&
        !g.moving) {
      final dir = Offset(cos(aimAngle!), sin(aimAngle!)); // table coordinates
      final dirPx = geo.dirToPx(dir); // the same direction on screen
      final hit = _ray(cuePos, dir);
      final from = geo.toPx(cuePos.dx, cuePos.dy);
      final to = geo.toPx(hit.dx, hit.dy);
      canvas.drawLine(
        from,
        to,
        Paint()
          ..strokeWidth = 1.5
          ..color = Colors.white.withValues(alpha: 0.75),
      );
      canvas.drawCircle(
        to,
        PoolTable.ballR * geo.unit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: 0.8),
      );
      // Cue stick behind the ball, drawn back by the power.
      final back = PoolTable.ballR * geo.unit * (1.6 + aimPower! * 6);
      final butt = from - dirPx * (back + geo.unit * 0.9);
      final tip = from - dirPx * back;
      canvas.drawLine(
        butt,
        tip,
        Paint()
          ..strokeWidth = PoolTable.ballR * geo.unit * 0.55
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: const [
              Color(0xFF2B1608),
              Color(0xFFC89A5B),
              Color(0xFFEFE6D2),
            ],
            stops: const [0, 0.85, 1],
          ).createShader(Rect.fromPoints(butt, tip)),
      );
    }

    for (final p in g.table.pucks) {
      if (p.pocketed) continue;
      final pos = p.id == EightBallLogic.cue ? cuePos : Offset(p.x, p.y);
      final c = geo.toPx(pos.dx, pos.dy);
      final r = p.r * geo.unit;
      canvas.drawCircle(
        c + Offset(r * 0.15, r * 0.2),
        r,
        Paint()..color = Colors.black.withValues(alpha: 0.3),
      );
      final base = p.id == 0 ? const Color(0xFFF8F6EE) : colorOf(p.id);
      final isStripe = p.id >= 9;
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.save();
      canvas.clipPath(Path()..addOval(rect));
      canvas.drawRect(
        rect,
        Paint()..color = isStripe ? const Color(0xFFF8F6EE) : base,
      );
      if (isStripe) {
        canvas.drawRect(
          Rect.fromCenter(center: c, width: r * 2, height: r * 1.1),
          Paint()..color = base,
        );
      }
      // Highlight and shading.
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.4, -0.45),
            radius: 1.0,
            colors: [
              Colors.white.withValues(alpha: 0.55),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.35),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(rect),
      );
      canvas.restore();
      if (p.id != 0) {
        canvas.drawCircle(
          c,
          r * 0.48,
          Paint()..color = const Color(0xFFF8F6EE),
        );
        final tp = TextPainter(
          text: TextSpan(
            text: '${p.id}',
            style: TextStyle(
              color: Colors.black,
              fontSize: max(6.0, r * 0.75),
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      } else if (cueOverride != null && !placeOk) {
        canvas.drawCircle(
          c,
          r * 1.25,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xFFE53935),
        );
      } else if (g.ballInHand && !g.moving) {
        canvas.drawCircle(
          c,
          r * 1.35,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Colors.white.withValues(alpha: 0.7),
        );
      }
    }
  }

  /// Where a ball rolling from [from] along [dir] first touches a ball or cushion.
  Offset _ray(Offset from, Offset dir) {
    const r = PoolTable.ballR;
    var best = double.infinity;
    for (final p in g.table.pucks) {
      if (p.pocketed || p.id == EightBallLogic.cue) continue;
      final rel = Offset(p.x, p.y) - from;
      final along = rel.dx * dir.dx + rel.dy * dir.dy;
      if (along <= 0) continue;
      final perp2 = rel.distanceSquared - along * along;
      final rr = (2 * r) * (2 * r);
      if (perp2 > rr) continue;
      final t = along - sqrt(rr - perp2);
      if (t > 0 && t < best) best = t;
    }
    double wall(double pos, double d, double lo, double hi) {
      if (d > 0) return (hi - pos) / d;
      if (d < 0) return (lo - pos) / d;
      return double.infinity;
    }

    final tw = min(
      wall(from.dx, dir.dx, r, 2 - r),
      wall(from.dy, dir.dy, r, 1 - r),
    );
    return from + dir * min(best, tw);
  }

  @override
  bool shouldRepaint(covariant PoolPainter old) => true;
}
