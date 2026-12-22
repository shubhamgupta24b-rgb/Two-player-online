import 'dart:math';
import 'package:flutter/material.dart';
import '../../guess_person/models/gp_player.dart';
import '../shell/game_hud.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import '../shell/ticking_play.dart';
import '../table/table_physics.dart';

/// ICF board geometry, in units of the 74 cm playing surface (1.0 = 74 cm).
class CarromBoard {
  static const double coinR = 3.18 / 2 / 74; // 3.18 cm coin
  static const double strikerR = 4.13 / 2 / 74; // 4.13 cm striker
  static const double pocketR = 4.45 / 2 / 74; // 4.45 cm pocket
  // Pocket centres sit in the corners so a coin touching both cushions can drop.
  static const double pocketInset = pocketR * 0.95;
  // Base lines: 47 cm long, 3.18 cm apart, outer line 10.15 cm from the playing edge.
  static const double baseOuter = 10.15 / 74;
  static const double baseInner = (10.15 + 3.18) / 74;
  static const double baseMid = (baseOuter + baseInner) / 2;
  static const double baseHalfLength = 47 / 2 / 74;
  static const double baseMinX = 0.5 - baseHalfLength;
  static const double baseMaxX = 0.5 + baseHalfLength;
  static const double centreCircleR = 17 / 2 / 74; // outer centre circle, 17 cm
  static const double centreDotR = 3.18 / 2 / 74;
  static const double arrowLength = 26.7 / 74;
  static const double arrowGap = 5 / 74; // from the pocket edge
  static const double designCircleR = 6.35 / 2 / 74;

  /// The striker's centre on [player]'s base line: player 0 at the bottom, 1 at the top.
  static double baseY(int player) => player == 0 ? 1 - baseMid : baseMid;
}

enum QueenState { onBoard, pendingCover, covered }

/// Carrom under ICF singles rules: 9 white and 9 black carrom men and the red queen.
/// Player 1 (white) breaks. Pocketing your own coin earns another shot. The queen may
/// be pocketed only after your first coin and must be covered by one of your coins on
/// the same or the next shot, or it goes back to the centre. Pocketing the striker is a
/// foul: coins pocketed on that shot go back, you pay one pocketed coin as a penalty
/// (or owe it), and the turn passes. Pocketing a last coin (yours or your opponent's)
/// while the queen is still uncovered is also a foul. You win by pocketing all nine of
/// your coins after the queen is covered.
class CarromLogic extends LocalGameLogic {
  static const striker = 0;
  static const queen = 1;
  static const coinsPerSide = 9;
  static const maxShotMs = 12000;

  final TableSim table;
  int turn = 0;
  int? winner;
  bool moving = false;
  QueenState queenState = QueenState.onBoard;
  int? queenBy; // who pocketed (then covered) the queen
  final List<int> owed = [0, 0]; // penalty coins owed
  final List<double> strikerX = [0.5, 0.5];
  String message = 'Place the striker, then pull back to shoot';
  int _last = -1;
  int _shotStart = 0;
  final Set<int> _before = {};

  CarromLogic() : table = _rack() {
    _placeStriker();
  }

  static TableSim _rack() {
    const c = CarromBoard.coinR;
    final pucks = <Puck>[
      Puck(
        striker,
        0.5,
        CarromBoard.baseY(0),
        r: CarromBoard.strikerR,
        mass: 2.7,
      ),
      Puck(queen, 0.5, 0.5, r: c),
    ];
    // Standard formation around the queen: an inner ring of six (alternating), an
    // outer ring of twelve. Whites get ids 2..10, blacks 11..19.
    final d = 2 * c + 0.0004;
    var white = 2, black = 11;
    void add(bool isWhite, double x, double y) =>
        pucks.add(Puck(isWhite ? white++ : black++, x, y, r: c));
    for (var k = 0; k < 6; k++) {
      final a = -pi / 2 + k * pi / 3;
      add(k.isEven, 0.5 + cos(a) * d, 0.5 + sin(a) * d);
    }
    for (var k = 0; k < 6; k++) {
      final a = -pi / 2 + k * pi / 3;
      // Outer corners line up with the inner coin of the same colour...
      add(k.isEven, 0.5 + cos(a) * 2 * d, 0.5 + sin(a) * 2 * d);
      // ...and the six in between alternate the other way, forming the "Y" pattern.
      final b = a + pi / 6;
      add(k.isOdd, 0.5 + cos(b) * sqrt(3) * d, 0.5 + sin(b) * sqrt(3) * d);
    }
    pucks.sort((p, q) => p.id.compareTo(q.id));
    const i = CarromBoard.pocketInset;
    return TableSim(
      w: 1,
      h: 1,
      pucks: pucks,
      pockets: const [
        Offset(i, i),
        Offset(1 - i, i),
        Offset(i, 1 - i),
        Offset(1 - i, 1 - i),
      ],
      pocketR: CarromBoard.pocketR,
      friction: 1.2,
      rolling: 0.35,
      restitution: 0.8,
      cushionRestitution: 0.7,
    );
  }

  bool white(int id) => id >= 2 && id <= 10;
  bool black(int id) => id >= 11 && id <= 19;
  bool coinOf(int player, int id) => player == 0 ? white(id) : black(id);
  bool mine(int id) => coinOf(turn, id);

  int pocketed(int player) =>
      table.pucks.where((p) => p.pocketed && coinOf(player, p.id)).length;
  int onBoard(int player) =>
      table.pucks.where((p) => !p.pocketed && coinOf(player, p.id)).length;

  @override
  bool get finished => winner != null;

  /// While playing: coins pocketed. At the end: ICF board points (one per opponent
  /// coin left, plus 3 if the winner covered the queen); the loser scores 0.
  @override
  List<int> get scores {
    final w = winner;
    if (w == null) return [pocketed(0), pocketed(1)];
    final pts = onBoard(1 - w) + (queenBy == w ? 3 : 0);
    return [w == 0 ? max(1, pts) : 0, w == 1 ? max(1, pts) : 0];
  }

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

  /// Moves the striker along the current player's base line (local preview; the
  /// position is sent with the shot).
  void moveStriker(double x) {
    if (moving || finished) return;
    strikerX[turn] = x.clamp(CarromBoard.baseMinX, CarromBoard.baseMaxX);
    _placeStriker(keepX: true);
    notifyListeners();
  }

  /// Shoots from base-line position [x] at [angle] (radians, board space) with
  /// [pow] in 0..1.
  void shoot(int player, double x, double angle, double pow) {
    if (forward('shoot', [player, x, angle, pow])) return;
    if (finished || moving || player != turn) return;
    if (!angle.isFinite || !pow.isFinite || !x.isFinite) return;
    strikerX[turn] = x.clamp(CarromBoard.baseMinX, CarromBoard.baseMaxX);
    final s = table.byId(striker);
    s.pocketed = false;
    s.x = strikerX[turn];
    s.y = CarromBoard.baseY(turn);
    if (table.blocked(s.x, s.y, s.r, exceptId: striker)) {
      message = 'The striker cannot sit on a coin. Move it along the line';
      notifyListeners();
      return;
    }
    final p = pow.clamp(0.05, 1.0);
    final speed = 0.6 + p * 3.4;
    s.vx = cos(angle) * speed;
    s.vy = sin(angle) * speed;
    _before
      ..clear()
      ..addAll({
        for (final q in table.pucks)
          if (q.pocketed && q.id != striker) q.id,
      });
    table.beginShot();
    moving = true;
    _last = -1;
    message = '';
    notifyListeners();
  }

  void _settle() {
    moving = false;
    table.halt();
    final fresh = [
      for (final id in table.pocketOrder)
        if (!_before.contains(id)) id,
    ];
    resolveShot(fresh);
    _placeStriker();
  }

  /// Applies the ICF rules to one finished shot. [fresh] are the ids pocketed during
  /// the shot, in order (the striker is id 0). Public for tests.
  @visibleForTesting
  void resolveShot(List<int> fresh) {
    final me = turn, opp = 1 - turn;
    final strikerIn = fresh.contains(striker);
    final queenIn = fresh.contains(queen);
    final ownIn = fresh.where((id) => coinOf(me, id)).toList();
    final oppIn = fresh.where((id) => coinOf(opp, id)).toList();
    final hadOwnBefore = pocketed(me) - ownIn.length > 0;

    if (strikerIn) {
      // Foul: own coins pocketed this shot come back, the queen comes back, and one
      // previously pocketed coin is paid as a penalty.
      for (final id in ownIn) {
        _toCentre(id);
      }
      if (queenIn) _toCentre(queen);
      if (queenState == QueenState.pendingCover && queenBy == me) {
        _returnQueen();
      }
      _payPenalty(me);
      _lastCoinFoulCheck(me, oppIn, foulAlready: true);
      message = 'Foul: striker pocketed. One coin back to the centre';
      _pass();
      _checkWin();
      return;
    }

    var foul = false;
    var keepTurn = false;
    // Pay off any owed penalty with coins just pocketed.
    var paying = ownIn.toList();
    while (owed[me] > 0 && paying.isNotEmpty) {
      _toCentre(paying.removeLast());
      owed[me]--;
    }
    final netOwn = paying.length;

    if (queenState == QueenState.pendingCover && queenBy == me) {
      if (netOwn > 0) {
        queenState = QueenState.covered;
        message = 'Queen covered!';
      } else {
        _returnQueen();
        message = 'Queen not covered. It goes back to the centre';
      }
    }
    if (queenIn) {
      if (!hadOwnBefore && netOwn == 0) {
        _toCentre(queen);
        message = 'Pocket one of your own coins before the queen';
      } else if (netOwn > 0) {
        queenState = QueenState.covered;
        queenBy = me;
        message = 'Queen pocketed and covered!';
      } else {
        queenState = QueenState.pendingCover;
        queenBy = me;
        message = 'Queen! Cover it with your next shot';
        keepTurn = true;
      }
    }
    if (_lastCoinFoulCheck(me, oppIn)) foul = true;
    if (!foul &&
        netOwn > 0 &&
        onBoard(me) == 0 &&
        queenState != QueenState.covered) {
      // Own last coin pocketed before the queen was covered: foul.
      final last = paying.last;
      _toCentre(last);
      _payPenalty(me);
      foul = true;
      message = 'Foul: cover the queen before your last coin';
    }
    if (foul) {
      _pass();
    } else if (netOwn > 0 || keepTurn) {
      if (message.isEmpty || message.startsWith('Place')) {
        message = 'Pocketed! Shoot again';
      }
    } else {
      if (oppIn.isNotEmpty && message.isEmpty) {
        message = "Opponent's coin pocketed";
      }
      _pass();
    }
    _checkWin();
  }

  /// Pocketing the opponent's last coin while the queen is uncovered (or at all, once
  /// covered, since it would end the game for them) is a foul. Returns true if fouled.
  bool _lastCoinFoulCheck(int me, List<int> oppIn, {bool foulAlready = false}) {
    final opp = 1 - me;
    if (oppIn.isEmpty || onBoard(opp) > 0) return false;
    _toCentre(oppIn.last);
    if (!foulAlready) {
      _payPenalty(me);
      message = "Foul: you pocketed your opponent's last coin";
    }
    return true;
  }

  void _payPenalty(int player) {
    final down = table.pucks
        .where((p) => p.pocketed && coinOf(player, p.id))
        .toList();
    if (down.isEmpty) {
      owed[player]++;
    } else {
      _toCentre(down.last.id);
    }
  }

  void _pass() {
    turn = 1 - turn;
    if (message.isEmpty) message = 'Next player';
  }

  void _returnQueen() {
    _toCentre(queen);
    queenState = QueenState.onBoard;
    queenBy = null;
  }

  /// Puts a coin back on the board at the centre, or as close to it as is free.
  void _toCentre(int id) {
    final p = table.byId(id);
    p.pocketed = false;
    p.vx = p.vy = 0;
    if (id == queen) {
      queenState = QueenState.onBoard;
      queenBy = null;
    }
    for (var ring = 0; ring < 40; ring++) {
      final rad = ring * p.r * 0.9;
      final steps = ring == 0 ? 1 : 6 * ring;
      for (var k = 0; k < steps; k++) {
        final a = k * 2 * pi / steps;
        final x = 0.5 + cos(a) * rad, y = 0.5 + sin(a) * rad;
        if (!table.blocked(x, y, p.r, exceptId: id)) {
          p.x = x;
          p.y = y;
          return;
        }
      }
    }
    p.x = 0.5;
    p.y = 0.5;
  }

  /// Puts the striker on the current player's base line, sliding it along the line if
  /// a coin is in the way.
  void _placeStriker({bool keepX = false}) {
    final s = table.byId(striker);
    s.pocketed = false;
    s.vx = s.vy = 0;
    final y = CarromBoard.baseY(turn);
    final want = strikerX[turn];
    s.y = y;
    s.x = want;
    if (keepX || !table.blocked(want, y, s.r, exceptId: striker)) return;
    for (var k = 1; k < 200; k++) {
      for (final dx in [k * 0.004, -k * 0.004]) {
        final x = want + dx;
        if (x < CarromBoard.baseMinX || x > CarromBoard.baseMaxX) continue;
        if (!table.blocked(x, y, s.r, exceptId: striker)) {
          s.x = x;
          strikerX[turn] = x;
          return;
        }
      }
    }
  }

  void _checkWin() {
    if (queenState != QueenState.covered) return;
    if (onBoard(0) == 0) winner = 0;
    if (onBoard(1) == 0 && winner == null) winner = 1;
    if (winner != null) {
      message = 'Board won!';
      moving = false;
    }
  }

  bool get strikerBlocked {
    final s = table.byId(striker);
    return table.blocked(s.x, s.y, s.r, exceptId: striker);
  }

  List<double> pack() => [
    for (final p in table.pucks) ...[p.x, p.y, p.pocketed ? 1.0 : 0.0],
  ];
  void unpack(List<double> v) {
    for (var i = 0; i < table.pucks.length && i * 3 + 2 < v.length; i++) {
      final p = table.pucks[i];
      p.x = v[i * 3];
      p.y = v[i * 3 + 1];
      p.pocketed = v[i * 3 + 2] > 0.5;
      p.vx = p.vy = 0;
    }
  }
}

final carromInfo = LocalGameInfo(
  id: 'carrom',
  title: 'Carrom',
  emoji: '🎯',
  color: const Color(0xFFC4A574),
  tagline: 'Pocket your coins, cover the queen!',
  rules: const [
    'Slide the striker along your base line, then pull back on the board and let go to shoot.',
    'White breaks. Pocket your own coin to shoot again. 9 white, 9 black and the red queen.',
    'Pocket the queen only after one of your coins, then cover it with your own coin on the same or next shot, or it goes back.',
    'Striker in a pocket is a foul: one of your coins goes back to the centre and the turn passes.',
    'Pocket all nine of your coins after the queen is covered to win the board.',
  ],
  scoreUnit: 'points',
  splitScreen: false,
  minPlayers: 2,
  maxPlayers: 2,
  online: RelaySpec<CarromLogic>(
    create: (n) => CarromLogic(),
    save: (g) => {
      'p': g.pack(),
      'turn': g.turn,
      'msg': g.message,
      'win': g.winner,
      'queen': g.queenState.index,
      'qby': g.queenBy,
      'owed': g.owed,
      'sx': g.strikerX,
      'moving': g.moving,
    },
    load: (g, s, me) {
      g.unpack(doubles(s['p']));
      g.turn = asInt(s['turn']);
      g.message = s['msg'] as String? ?? '';
      g.winner = nInt(s['win']);
      g.queenState = QueenState
          .values[asInt(s['queen']).clamp(0, QueenState.values.length - 1)];
      g.queenBy = nInt(s['qby']);
      final owed = s['owed'];
      if (owed is List && owed.length == 2) {
        g.owed[0] = asInt(owed[0]);
        g.owed[1] = asInt(owed[1]);
      }
      final sx = s['sx'];
      if (sx is List && sx.length == 2) {
        g.strikerX[0] = asDouble(sx[0]);
        g.strikerX[1] = asDouble(sx[1]);
      }
      g.moving = s['moving'] == true;
    },
    apply: (g, from, name, a) {
      if (name == 'shoot' && from == g.turn && a.length >= 4) {
        g.shoot(from, asDouble(a[1]), asDouble(a[2]), asDouble(a[3]));
      }
    },
    view: (context, g, players, me) =>
        _CarromView(g: g, players: players, me: me),
  ),
  play: (players, onFinished) => TickingPlay<CarromLogic>(
    create: () => CarromLogic(),
    onFinished: onFinished,
    builder: (context, g) => _CarromView(g: g, players: players, me: null),
  ),
);

class _CarromView extends StatefulWidget {
  final CarromLogic g;
  final List<GpPlayer> players;
  final int? me;
  const _CarromView({required this.g, required this.players, required this.me});
  @override
  State<_CarromView> createState() => _CarromViewState();
}

class _CarromViewState extends State<_CarromView> {
  Offset? _dragStart, _dragNow;
  double?
  _previewX; // local striker position before the shot (online guests too)
  int _previewTurn = -1;

  CarromLogic get g => widget.g;

  double get _strikerX {
    if (_previewTurn != g.turn) {
      _previewTurn = g.turn;
      _previewX = null;
    }
    return _previewX ?? g.strikerX[g.turn];
  }

  ({double angle, double power})? _shot(Size size) {
    final a = _dragStart, b = _dragNow;
    if (a == null || b == null) return null;
    final d = a - b;
    if (d.distance < 14) return null;
    return (
      angle: atan2(d.dy, d.dx),
      power: (d.distance / (size.width * 0.45)).clamp(0.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final seat = widget.me ?? g.turn;
    final myTurn = seat == g.turn && !g.moving && g.winner == null;
    final queenText = switch (g.queenState) {
      QueenState.covered => 'Queen covered',
      QueenState.pendingCover => 'Cover the queen',
      QueenState.onBoard => '',
    };
    return Column(
      children: [
        GameHud(
          players: widget.players,
          scores: g.scores,
          turn: g.finished ? null : g.turn,
          extra: (i) => i == 0 ? 'White' : 'Black',
          trailing: Text(
            queenText,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            g.message.isEmpty
                ? (g.moving ? '' : 'Pull back on the board to aim')
                : g.message,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final size = box.biggest;
                    final shot = _shot(size);
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: myTurn
                          ? (d) => setState(
                              () => _dragStart = _dragNow = d.localPosition,
                            )
                          : null,
                      onPanUpdate: myTurn
                          ? (d) => setState(() => _dragNow = d.localPosition)
                          : null,
                      onPanCancel: () =>
                          setState(() => _dragStart = _dragNow = null),
                      onPanEnd: myTurn
                          ? (_) {
                              final s = _shot(size);
                              setState(() => _dragStart = _dragNow = null);
                              if (s != null) {
                                g.shoot(seat, _strikerX, s.angle, s.power);
                              }
                            }
                          : null,
                      child: CustomPaint(
                        painter: CarromPainter(
                          g,
                          strikerX: g.moving ? null : _strikerX,
                          aimAngle: myTurn ? shot?.angle : null,
                          aimPower: myTurn ? shot?.power : null,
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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Row(
            children: [
              const Text(
                'Striker',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _strikerX
                      .clamp(CarromBoard.baseMinX, CarromBoard.baseMaxX)
                      .toDouble(),
                  min: CarromBoard.baseMinX,
                  max: CarromBoard.baseMaxX,
                  onChanged: myTurn
                      ? (v) {
                          setState(() => _previewX = v);
                          if (!g.isGuest && g.sendToHost == null)
                            g.moveStriker(v);
                        }
                      : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Paints an ICF-style board: dark frame, maple playing surface, double base lines with
/// red end circles, centre circles, corner arrows, and turned carrom men.
class CarromPainter extends CustomPainter {
  final CarromLogic g;
  final double? strikerX;
  final double? aimAngle;
  final double? aimPower;
  CarromPainter(this.g, {this.strikerX, this.aimAngle, this.aimPower});

  static const _frameDark = Color(0xFF3B2314);
  static const _frameLight = Color(0xFF6B4226);
  static const _surface = Color(0xFFF1DDB4);
  static const _surfaceEdge = Color(0xFFE2C48F);
  static const _ink = Color(0xFF2A1A10);
  static const _red = Color(0xFFB3261E);

  @override
  void paint(Canvas canvas, Size size) {
    final frame = size.width * 0.06;
    final outer = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, Radius.circular(frame * 0.6)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_frameLight, _frameDark],
        ).createShader(outer),
    );
    final play = outer.deflate(frame);
    canvas.drawRect(
      play,
      Paint()
        ..shader = const RadialGradient(
          colors: [_surface, _surfaceEdge],
          radius: 0.9,
        ).createShader(play),
    );
    // Inner shadow along the cushions.
    canvas.drawRect(
      play,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.black.withValues(alpha: 0.35),
    );

    final s = play.width;
    Offset at(double x, double y) =>
        Offset(play.left + x * s, play.top + y * s);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.0, s * 0.0025)
      ..color = _ink;

    // Base lines on all four sides (two parallel lines with red circles at each end).
    for (var side = 0; side < 4; side++) {
      canvas.save();
      canvas.translate(play.center.dx, play.center.dy);
      canvas.rotate(side * pi / 2);
      canvas.translate(-play.center.dx, -play.center.dy);
      final y1 = 1 - CarromBoard.baseOuter, y2 = 1 - CarromBoard.baseInner;
      canvas.drawLine(
        at(CarromBoard.baseMinX, y1),
        at(CarromBoard.baseMaxX, y1),
        line,
      );
      canvas.drawLine(
        at(CarromBoard.baseMinX, y2),
        at(CarromBoard.baseMaxX, y2),
        line,
      );
      final cy = 1 - CarromBoard.baseMid;
      final cr = (CarromBoard.baseInner - CarromBoard.baseOuter) / 2 * s;
      for (final cx in [CarromBoard.baseMinX, CarromBoard.baseMaxX]) {
        canvas.drawCircle(at(cx, cy), cr, Paint()..color = _red);
        canvas.drawCircle(at(cx, cy), cr, line);
      }
      canvas.restore();
    }

    // Corner arrows at 45 degrees with the design circle at their tip.
    for (final corner in [
      const Offset(0, 0),
      const Offset(1, 0),
      const Offset(0, 1),
      const Offset(1, 1),
    ]) {
      final dir =
          Offset(corner.dx == 0 ? 1 : -1, corner.dy == 0 ? 1 : -1) / sqrt2;
      final pocket = Offset(
        corner.dx == 0 ? CarromBoard.pocketInset : 1 - CarromBoard.pocketInset,
        corner.dy == 0 ? CarromBoard.pocketInset : 1 - CarromBoard.pocketInset,
      );
      final start = pocket + dir * (CarromBoard.pocketR + CarromBoard.arrowGap);
      final end = start + dir * CarromBoard.arrowLength;
      canvas.drawLine(at(start.dx, start.dy), at(end.dx, end.dy), line);
      final head = end - dir * 0.025;
      final perp = Offset(-dir.dy, dir.dx) * 0.012;
      final path = Path()
        ..moveTo(
          at(head.dx + perp.dx, head.dy + perp.dy).dx,
          at(head.dx + perp.dx, head.dy + perp.dy).dy,
        )
        ..lineTo(at(end.dx, end.dy).dx, at(end.dx, end.dy).dy)
        ..lineTo(
          at(head.dx - perp.dx, head.dy - perp.dy).dx,
          at(head.dx - perp.dx, head.dy - perp.dy).dy,
        );
      canvas.drawPath(path, line);
      canvas.drawCircle(
        at(
          end.dx + dir.dx * CarromBoard.designCircleR,
          end.dy + dir.dy * CarromBoard.designCircleR,
        ),
        CarromBoard.designCircleR * s,
        line,
      );
    }

    // Centre circles.
    canvas.drawCircle(at(0.5, 0.5), CarromBoard.centreCircleR * s, line);
    canvas.drawCircle(
      at(0.5, 0.5),
      CarromBoard.centreDotR * s,
      Paint()..color = _red,
    );
    canvas.drawCircle(at(0.5, 0.5), CarromBoard.centreDotR * s, line);

    // Pockets.
    for (final c in g.table.pockets) {
      final o = at(c.dx, c.dy);
      canvas.drawCircle(
        o,
        g.table.pocketR * s * 1.08,
        Paint()..color = const Color(0xFF1A0F08),
      );
      canvas.drawCircle(
        o,
        g.table.pocketR * s * 1.08,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = _frameDark,
      );
    }

    // Aim guide from the striker.
    final sp = g.table.byId(CarromLogic.striker);
    final sx = strikerX ?? sp.x;
    final sy = g.moving ? sp.y : CarromBoard.baseY(g.turn);
    if (aimAngle != null && aimPower != null && !g.moving) {
      final from = at(sx, sy);
      final len = s * (0.12 + 0.5 * aimPower!);
      final to = from + Offset(cos(aimAngle!), sin(aimAngle!)) * len;
      canvas.drawLine(
        from,
        to,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.85),
      );
      canvas.drawCircle(to, 3, Paint()..color = Colors.white);
    }

    // Carrom men, queen and striker.
    for (final p in g.table.pucks) {
      if (p.pocketed) continue;
      final isStriker = p.id == CarromLogic.striker;
      final c = isStriker && !g.moving ? at(sx, sy) : at(p.x, p.y);
      final r = p.r * s;
      final Color face, rim;
      if (isStriker) {
        face = const Color(0xFFF7F2E6);
        rim = const Color(0xFF9C8B6E);
      } else if (p.id == CarromLogic.queen) {
        face = const Color(0xFFC62828);
        rim = const Color(0xFF7F1414);
      } else if (g.white(p.id)) {
        face = const Color(0xFFF3E2BF);
        rim = const Color(0xFFB59762);
      } else {
        face = const Color(0xFF2B2420);
        rim = const Color(0xFF0E0B09);
      }
      canvas.drawCircle(
        c + Offset(r * 0.12, r * 0.18),
        r,
        Paint()..color = Colors.black.withValues(alpha: 0.28),
      );
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            colors: [Color.lerp(face, Colors.white, 0.25)!, face, rim],
            stops: const [0, 0.7, 1],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
      final groove = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(0.8, r * 0.08)
        ..color = rim.withValues(alpha: 0.7);
      canvas.drawCircle(c, r * 0.62, groove);
      if (isStriker) canvas.drawCircle(c, r * 0.3, groove);
    }
  }

  @override
  bool shouldRepaint(covariant CarromPainter old) => true;
}
