import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../guess_person/models/gp_player.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/ui/components.dart';
import '../party/party_widgets.dart' show GameTopBar;
import '../shell/game_hud.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import '../shell/local_game_shell.dart' show ResultScope;
import '../shell/ticking_play.dart';

/// Something worth showing on screen: a capture or a player knocked out.
class TurfEvent {
  final int seq;
  final String kind; // 'capture' | 'out'
  final int seat; // who captured / who is out
  final int other; // cells gained / the player who cut them (-1: nobody)
  final String cause; // out: 'cut', 'self', 'wall', 'land'
  final int
  value; // capture: share of the map gained, in hundredths of a percent
  const TurfEvent(
    this.seq,
    this.kind,
    this.seat,
    this.other, [
    this.cause = '',
    this.value = 0,
  ]);
}

/// A knocked-out player's land and block breaking into little squares.
class TurfBurst {
  final int seat;
  final double x, y;
  final int at;
  final List<int> cells; // a sample of the land they had
  const TurfBurst(this.seat, this.x, this.y, this.at, this.cells);
}

/// The floating "+1.73%" after a capture.
class TurfPop {
  final int seat;
  final double x, y;
  final int at;
  final int value; // hundredths of a percent
  const TurfPop(this.seat, this.x, this.y, this.at, this.value);
}

class _Brain {
  final double risk; // loop size and how late they turn for home
  final bool hunter; // goes for nearby rival trails
  final List<Offset> plan = [];
  _Brain(this.risk, this.hunter);
}

/// Area Capture: claim a round arena in your colour. Your block never stops moving and
/// turns smoothly toward where you steer. Outside your land you draw a trail; get back
/// to your land and the loop plus everything inside it becomes yours (rivals' land too).
/// Run into a rival's trail and they are out. Touch your own trail or the edge of the
/// map and you are out. Biggest share of the map at the end (or the last one standing)
/// wins.
///
/// Positions are in cells: the arena is a circle of [radius] cells inside a square grid
/// of (2 * [radius])² cells that records land ([owner]) and trails ([trail]).
class TurfLogic extends LocalGameLogic {
  /// Extra computer players that roam the arena when you play against the computer.
  static const fillerNames = [
    'Pixel', 'Doodle', 'Mango', 'Ziggy', 'Nova', 'Biscuit', 'Rocket', //
    'Pepper', 'Juno', 'Taco',
  ];
  static const fillerColors = [
    Color(0xFF26C6DA),
    Color(0xFFEC407A),
    Color(0xFF9CCC65),
    Color(0xFF8D6E63),
    Color(0xFF5C6BC0),
    Color(0xFFFF7043),
    Color(0xFF26A69A),
    Color(0xFFAB47BC),
    Color(0xFFFFCA28),
    Color(0xFF78909C),
  ];

  /// Most map ever held in one round on this phone (hundredths of a percent).
  static int sessionBest = 0;

  /// A long frame (a stall) may run at most this many logic steps; the rest of the
  /// missed time is dropped, so nobody runs blind into a wall while the phone hiccups.
  static const maxCatchUp = 2;

  final int players; // the match seats (people and computer seats in the shell)
  int fillers; // roaming computer players after the seats
  final int radius, stepMs, durationMs, startDelayMs, seed;
  final double speed, turnRate; // cells per second, radians per second

  late Int8List owner, trail;
  late Int32List trailSeq; // when each trail cell was drawn (per player count)
  late Uint8List inside; // 1: the cell is inside the round arena
  int arenaCells = 0;
  late List<double> px, py, prevX, prevY, ang;
  late List<double?> aim; // heading to turn toward; null: keep going
  late List<int> turning; // -1 / 0 / 1: hold-to-turn arrows
  late List<int> land, kills, trailCount, peak, finalShare, outAt;
  late List<double> sumX, sumY; // for the centre of each player's land
  late List<List<double>>
  trailPts; // x, y, x, y ... from where they left their land
  late List<bool> alive;
  late List<int?> outBy;
  final Set<int> botSeats = {};
  final Set<int> parked = {}; // tests: players that stand still
  final Map<int, _Brain> _brains = {};
  late Random rng;

  int stepNo = 0;
  int now = 0;
  int _nextStep;
  int endedAt = 0;
  bool ended = false;

  /// One person on this phone sees a game-over card and taps CONTINUE before results.
  bool holdForCard = false;
  bool acknowledged = false;
  bool configured = false;

  /// Seats played by people on this phone (the first seats). When all of them are out
  /// the round ends: nobody wants to watch the computers finish. Null: everyone.
  int? watchSeats;
  TurfEvent? lastEvent;
  int _seq = 0;
  final List<TurfBurst> bursts = [];
  final List<TurfPop> pops = [];

  TurfLogic({
    this.players = 2,
    this.fillers = 0,
    this.radius = 48,
    this.stepMs = 33,
    this.durationMs = 90000,
    this.startDelayMs = 600,
    this.speed = 6.0,
    this.turnRate = 5.0,
    this.seed = 7,
  }) : _nextStep = startDelayMs {
    reset();
  }

  int get count => players + fillers;
  int get size => radius * 2;

  /// Adds roaming computer players (before the round starts).
  void setFillers(int n) {
    if (n == fillers || stepNo > 0) return;
    fillers = n;
    reset();
  }

  void reset() {
    rng = Random(seed);
    final n = size, total = n * n, c = count;
    owner = Int8List(total)..fillRange(0, total, -1);
    trail = Int8List(total)..fillRange(0, total, -1);
    trailSeq = Int32List(total);
    inside = Uint8List(total);
    arenaCells = 0;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final dx = x + 0.5 - radius, dy = y + 0.5 - radius;
        if (dx * dx + dy * dy <= radius * radius) {
          inside[y * n + x] = 1;
          arenaCells++;
        }
      }
    }
    px = List.filled(c, 0.0);
    py = List.filled(c, 0.0);
    prevX = List.filled(c, 0.0);
    prevY = List.filled(c, 0.0);
    ang = List.filled(c, 0.0);
    aim = List.filled(c, null);
    turning = List.filled(c, 0);
    land = List.filled(c, 0);
    kills = List.filled(c, 0);
    trailCount = List.filled(c, 0);
    peak = List.filled(c, 0);
    finalShare = List.filled(c, 0);
    outAt = List.filled(c, 0);
    sumX = List.filled(c, 0.0);
    sumY = List.filled(c, 0.0);
    trailPts = [for (var p = 0; p < c; p++) <double>[]];
    alive = List.filled(c, true);
    outBy = List.filled(c, null);
    _brains.clear();
    for (var p = 0; p < c; p++) {
      // Seat 1 starts at the bottom, everyone else evenly round the arena, all facing in.
      final a0 = pi / 2 + 2 * pi * p / c;
      final d = radius * 0.55;
      final x = radius + cos(a0) * d, y = radius + sin(a0) * d;
      px[p] = prevX[p] = x;
      py[p] = prevY[p] = y;
      ang[p] = _wrap(a0 + pi);
      for (var yy = (y - 4).floor(); yy <= (y + 4).ceil(); yy++) {
        for (var xx = (x - 4).floor(); xx <= (x + 4).ceil(); xx++) {
          final ddx = xx + 0.5 - x, ddy = yy + 0.5 - y;
          final cell = cellAt(xx.toDouble(), yy.toDouble());
          if (cell >= 0 &&
              inside[cell] == 1 &&
              ddx * ddx + ddy * ddy <= 3.2 * 3.2) {
            owner[cell] = p;
          }
        }
      }
    }
    recount();
    for (var p = 0; p < c; p++) {
      peak[p] = share(p);
    }
  }

  /// Recomputes [land] (and the centre of everyone's land) from the grid.
  void recount() {
    final n = size;
    land.fillRange(0, count, 0);
    sumX.fillRange(0, count, 0);
    sumY.fillRange(0, count, 0);
    for (var i = 0; i < owner.length; i++) {
      final o = owner[i];
      if (inside[i] == 0 || o < 0 || o >= count) continue;
      land[o]++;
      sumX[o] += i % n + 0.5;
      sumY[o] += i ~/ n + 0.5;
    }
  }

  int cellAt(double x, double y) {
    final n = size;
    if (x < 0 || y < 0 || x >= n || y >= n) return -1;
    return y.floor() * n + x.floor();
  }

  @override
  List<int> get scores => [
    for (var p = 0; p < players; p++) alive[p] ? land[p] : 0,
  ];

  @override
  bool get finished => ended && (!holdForCard || acknowledged);

  /// The person on this phone has seen the game-over card.
  void acknowledge() {
    if (acknowledged) return;
    acknowledged = true;
    notifyListeners();
  }

  int get playedMs => max(0, (ended ? endedAt : now) - startDelayMs);
  int get secondsLeft => max(0, ((durationMs - playedMs) / 1000).ceil());
  double get progress => (playedMs / durationMs).clamp(0.0, 1.0);
  int get aliveCount => alive.where((a) => a).length;

  /// Share of the map, in hundredths of a percent.
  int share(int p) => alive[p] ? (land[p] * 10000 / arenaCells).round() : 0;

  static String pct(int hundredths) =>
      '${(hundredths / 100).toStringAsFixed(2)}%';
  String percent(int p) => pct(share(p));

  /// How far between the previous and the latest logic step we are (for smooth drawing).
  double get alpha =>
      ended ? 1 : ((now - (_nextStep - stepMs)) / stepMs).clamp(0.0, 1.0);
  double drawX(int p) => prevX[p] + (px[p] - prevX[p]) * alpha;
  double drawY(int p) => prevY[p] + (py[p] - prevY[p]) * alpha;

  /// Players by share of the map, biggest first (people still in only).
  List<int> get ranking {
    final r = [
      for (var p = 0; p < count; p++)
        if (alive[p]) p,
    ];
    r.sort((a, b) => land[b] != land[a] ? land[b] - land[a] : a - b);
    return r;
  }

  static double _wrap(double a) {
    while (a > pi) {
      a -= 2 * pi;
    }
    while (a < -pi) {
      a += 2 * pi;
    }
    return a;
  }

  /// Steer toward [angle] (radians, 0 = right, pi/2 = down) at the capped turn rate.
  void aimAt(int p, double angle) {
    if (forward('aim', [p, (angle * 1000).round()])) return;
    if (ended || p < 0 || p >= count || !alive[p]) return;
    aim[p] = _wrap(angle);
    turning[p] = 0;
  }

  /// Hold-to-turn arrows (several people on one phone): -1 left, 1 right, 0 straight.
  void turn(int p, int side) {
    if (forward('turn', [p, side])) return;
    if (ended || p < 0 || p >= count || !alive[p]) return;
    turning[p] = side.clamp(-1, 1);
    aim[p] = null;
  }

  @override
  void update(int elapsedMs) {
    now = elapsedMs;
    if (ended) {
      if (holdForCard && !acknowledged && now - endedAt >= 15000) {
        acknowledged = true;
      }
      notifyListeners();
      return;
    }
    var steps = 0;
    while (!ended && now >= _nextStep && steps < maxCatchUp) {
      step();
      _nextStep += stepMs;
      steps++;
    }
    // Still behind after a stall: drop the missed time instead of racing through it.
    if (!ended && now >= _nextStep) _nextStep = now + stepMs;
    if (!ended && playedMs >= durationMs) _end();
    notifyListeners();
  }

  void _end() {
    if (ended) return;
    ended = true;
    endedAt = now;
    for (var p = 0; p < count; p++) {
      if (alive[p]) finalShare[p] = share(p);
    }
  }

  /// One logic step: computer players decide, everyone moves, then the rules apply.
  void step() {
    if (ended) return;
    stepNo++;
    final dt = stepMs / 1000;
    for (var p = 0; p < count; p++) {
      if (alive[p] && (p >= players || botSeats.contains(p))) _think(p);
    }
    final maxTurn = turnRate * dt;
    for (var p = 0; p < count; p++) {
      prevX[p] = px[p];
      prevY[p] = py[p];
      if (!alive[p] || parked.contains(p)) continue;
      if (turning[p] != 0) {
        ang[p] = _wrap(ang[p] + turning[p] * maxTurn);
      } else if (aim[p] != null) {
        final d = _wrap(aim[p]! - ang[p]);
        ang[p] = _wrap(ang[p] + d.clamp(-maxTurn, maxTurn));
      }
      px[p] += cos(ang[p]) * speed * dt;
      py[p] += sin(ang[p]) * speed * dt;
    }
    for (var p = 0; p < count; p++) {
      if (alive[p] && !parked.contains(p) && _hitsWall(px[p], py[p])) {
        _knockOut(p, -1, 'wall');
      }
    }
    for (var p = 0; p < count; p++) {
      if (!alive[p] || parked.contains(p)) continue;
      for (final cell in _crossedCells(prevX[p], prevY[p], px[p], py[p])) {
        _visit(p, cell);
        if (!alive[p]) break;
      }
    }
    bursts.removeWhere((b) => now - b.at > 1500);
    pops.removeWhere((b) => now - b.at > 1400);
    for (var p = 0; p < count; p++) {
      if (alive[p]) peak[p] = max(peak[p], share(p));
    }
    final people = watchSeats;
    if (aliveCount <= 1 ||
        (people != null &&
            people > 0 &&
            !alive.take(min(people, players)).any((a) => a))) {
      _end();
    }
  }

  bool _hitsWall(double x, double y, {double margin = 0}) {
    final dx = x - radius, dy = y - radius;
    final limit = radius - margin;
    return dx * dx + dy * dy >= limit * limit;
  }

  /// Visits grid cells in crossing order. At an exact corner, bridge the
  /// diagonal with one playable side cell so a trail can enclose land.
  Iterable<int> _crossedCells(
    double fromX,
    double fromY,
    double toX,
    double toY,
  ) sync* {
    var x = fromX.floor(), y = fromY.floor();
    final endX = toX.floor(), endY = toY.floor();
    final dx = toX - fromX, dy = toY - fromY;
    final sx = dx.sign.toInt(), sy = dy.sign.toInt();
    while (x != endX || y != endY) {
      final tx = x == endX
          ? double.infinity
          : (x + (sx > 0 ? 1 : 0) - fromX) / dx;
      final ty = y == endY
          ? double.infinity
          : (y + (sy > 0 ? 1 : 0) - fromY) / dy;
      if ((tx - ty).abs() < 1e-10) {
        final across = y * size + x + sx;
        final down = (y + sy) * size + x;
        final first = min(across, down), second = max(across, down);
        if (inside[first] == 1) {
          yield first;
        } else if (inside[second] == 1) {
          yield second;
        }
        x += sx;
        y += sy;
      } else if (tx < ty) {
        x += sx;
      } else {
        y += sy;
      }
      final cell = y * size + x;
      if (inside[cell] == 1) yield cell;
    }
  }

  void _visit(int p, int c) {
    if (c < 0 || !alive[p]) return;
    final t = trail[c];
    if (t == p) {
      if (trailCount[p] - trailSeq[c] > 3) {
        _knockOut(p, -1, 'self');
        return;
      }
    } else if (t >= 0 && alive[t]) {
      _knockOut(t, p, 'cut');
    }
    if (owner[c] == p) {
      if (trailCount[p] > 0) capture(p);
      return;
    }
    if (trail[c] != p) {
      if (trailCount[p] == 0) {
        trailPts[p]
          ..clear()
          ..addAll([prevX[p], prevY[p]]);
      }
      trail[c] = p;
      trailSeq[c] = trailCount[p]++;
    }
    trailPts[p].addAll([px[p], py[p]]);
  }

  /// [p] is back on their land: the trail and everything it encloses become theirs.
  /// Returns how many cells they gained.
  int capture(int p) {
    final n = size, total = n * n;
    recount();
    final before = land[p];
    for (var i = 0; i < total; i++) {
      if (trail[i] == p) {
        if (inside[i] == 1) owner[i] = p;
        trail[i] = -1;
      }
    }
    trailCount[p] = 0;
    trailPts[p].clear();
    // Flood fill from outside the arena: whatever it can't reach is enclosed.
    final seen = Uint8List(total), q = Int32List(total);
    var head = 0, tail = 0;
    for (var i = 0; i < total; i++) {
      final x = i % n, y = i ~/ n;
      final onGridEdge = x == 0 || x == n - 1 || y == 0 || y == n - 1;
      if (inside[i] == 0 || (onGridEdge && owner[i] != p)) {
        seen[i] = 1;
        q[tail++] = i;
      }
    }
    while (head < tail) {
      final i = q[head++];
      final x = i % n;
      void visit(int j) {
        if (seen[j] == 0 && owner[j] != p) {
          seen[j] = 1;
          q[tail++] = j;
        }
      }

      if (x > 0) visit(i - 1);
      if (x < n - 1) visit(i + 1);
      if (i >= n) visit(i - n);
      if (i < total - n) visit(i + n);
    }
    for (var i = 0; i < total; i++) {
      if (seen[i] == 0 && inside[i] == 1) owner[i] = p;
    }
    recount();
    final gained = land[p] - before;
    final value = (gained * 10000 / arenaCells).round();
    if (gained > 0) {
      pops.add(TurfPop(p, px[p], py[p], now, value));
      _event('capture', p, gained, '', value);
    }
    for (var o = 0; o < count; o++) {
      if (o != p && alive[o] && land[o] == 0) _knockOut(o, p, 'land');
    }
    return gained;
  }

  void _knockOut(int p, int by, String cause) {
    if (!alive[p]) return;
    finalShare[p] = share(p);
    alive[p] = false;
    outBy[p] = by;
    outAt[p] = now;
    if (by >= 0 && by != p) kills[by]++;
    final every = max(1, land[p] ~/ 60);
    final sample = <int>[];
    var k = 0;
    for (var i = 0; i < owner.length; i++) {
      if (owner[i] == p) {
        if (k++ % every == 0 && sample.length < 60) sample.add(i);
        owner[i] = -1;
      }
      if (trail[i] == p) trail[i] = -1;
    }
    land[p] = 0;
    trailCount[p] = 0;
    trailPts[p].clear();
    aim[p] = null;
    turning[p] = 0;
    bursts.add(TurfBurst(p, px[p], py[p], now, sample));
    _event('out', p, by, cause);
  }

  void _event(
    String kind,
    int seat,
    int other, [
    String cause = '',
    int value = 0,
  ]) => lastEvent = TurfEvent(++_seq, kind, seat, other, cause, value);

  // ---------------------------------------------------------------- computer players

  /// Where [p] heads to get home: the middle of their land (well clear of the trail
  /// they left by), or the middle of the map if they have none.
  Offset _home(int p) {
    if (land[p] == 0) return Offset(radius.toDouble(), radius.toDouble());
    final c = Offset(sumX[p] / land[p], sumY[p] / land[p]);
    final i = cellAt(c.dx, c.dy);
    if (i >= 0 && owner[i] == p) return c;
    // Odd-shaped land: the nearest cell of it to the middle.
    final pts = trailPts[p];
    return pts.length >= 2 ? Offset(pts[0], pts[1]) : c;
  }

  /// How close any rival's head is to [p]'s trail (or head).
  double _threat(int p) {
    var best = double.infinity;
    final pts = trailPts[p];
    for (var q = 0; q < count; q++) {
      if (q == p || !alive[q]) continue;
      for (var i = 0; i < pts.length; i += 6) {
        final dx = px[q] - pts[i], dy = py[q] - pts[i + 1];
        best = min(best, dx * dx + dy * dy);
      }
      final dx = px[q] - px[p], dy = py[q] - py[p];
      best = min(best, dx * dx + dy * dy);
    }
    return sqrt(best);
  }

  /// Plays the next 1.5 s forward for [p] steering toward [a] at the capped turn
  /// rate, and counts how many steps that path stays clear of the edge and its own old trail.
  int _clearSteps(int p, double a) {
    final dt = stepMs / 1000, maxTurn = turnRate * dt;
    var x = px[p], y = py[p], h = ang[p];
    for (var i = 0; i < 45; i++) {
      h = _wrap(h + _wrap(a - h).clamp(-maxTurn, maxTurn));
      final nextX = x + cos(h) * speed * dt;
      final nextY = y + sin(h) * speed * dt;
      if (_hitsWall(nextX, nextY, margin: 1.2)) return i;
      for (final c in _crossedCells(x, y, nextX, nextY)) {
        if (trail[c] == p && trailCount[p] - trailSeq[c] > 3) return i;
        if (owner[c] == p && trailCount[p] > 0) return 45;
      }
      x = nextX;
      y = nextY;
    }
    return 45;
  }

  static const _tries = [
    0.0,
    0.35,
    -0.35,
    0.7,
    -0.7,
    1.1,
    -1.1,
    1.6,
    -1.6,
    2.2,
    -2.2,
    2.8,
    -2.8,
  ];

  void _think(int p) {
    final b = _brains.putIfAbsent(
      p,
      () => _Brain(0.7 + rng.nextDouble() * 0.9, rng.nextBool()),
    );
    final x = px[p], y = py[p];
    final c = cellAt(x, y);
    final home = c >= 0 && owner[c] == p;
    Offset? target;
    if (home && trailCount[p] == 0) {
      if (b.plan.isEmpty) {
        // Plan a loop: out, along, and back home.
        final fromCentre = atan2(y - radius, x - radius);
        final dist = sqrt(pow(x - radius, 2) + pow(y - radius, 2));
        var a = rng.nextDouble() * 2 * pi;
        if (dist > radius * 0.65) {
          a = fromCentre + pi + (rng.nextDouble() - 0.5) * 2.2;
        }
        final out = (5 + rng.nextDouble() * 7) * b.risk;
        final side = max(4.0, (4 + rng.nextDouble() * 6) * b.risk);
        final turn = rng.nextBool() ? pi / 2 : -pi / 2;
        final w1 = Offset(x + cos(a) * out, y + sin(a) * out);
        final w2 = w1 + Offset(cos(a + turn) * side, sin(a + turn) * side);
        b.plan
          ..add(w1)
          ..add(w2);
      }
      target = b.plan.first;
    } else {
      final h = _home(p);
      final distHome = (Offset(x, y) - h).distance;
      final threat = _threat(p);
      final tooLong = trailCount[p] > 70 * b.risk;
      if (threat < distHome + 2.5 / b.risk || tooLong) {
        b.plan.clear();
        target = h;
      } else {
        if (b.hunter && distHome < 16) {
          // Cut a nearby rival's trail when it is close and in front.
          var bestD = 49.0;
          for (var q = 0; q < count; q++) {
            if (q == p || !alive[q]) continue;
            final pts = trailPts[q];
            for (var i = 0; i < pts.length; i += 4) {
              final dx = pts[i] - x, dy = pts[i + 1] - y;
              final d2 = dx * dx + dy * dy;
              if (d2 < bestD) {
                bestD = d2;
                target = Offset(pts[i], pts[i + 1]);
              }
            }
          }
        }
        if (target == null) {
          while (b.plan.isNotEmpty &&
              (b.plan.first - Offset(x, y)).distance < 1.4) {
            b.plan.removeAt(0);
          }
          target = b.plan.isEmpty ? h : b.plan.first;
        }
      }
    }
    if (home &&
        b.plan.isNotEmpty &&
        (b.plan.first - Offset(x, y)).distance < 1.4) {
      b.plan.removeAt(0);
    }
    final centre = sqrt(pow(x - radius, 2) + pow(y - radius, 2));
    if (centre > radius - 5) {
      target = Offset(radius.toDouble(), radius.toDouble());
    }
    final want = atan2(target.dy - y, target.dx - x);
    var best = -1;
    var bestAim = want;
    for (final t in _tries) {
      final clear = _clearSteps(p, want + t);
      if (clear >= 45) {
        aim[p] = _wrap(want + t);
        return;
      }
      if (clear > best) {
        best = clear;
        bestAim = want + t;
      }
    }
    aim[p] = _wrap(bestAim);
  }

  // ------------------------------------------------------------------- online state

  /// The land grid as runs: a letter per owner ('.' for nobody) then the run length.
  String ownerRuns() {
    final sb = StringBuffer();
    var i = 0;
    final t = owner.length;
    while (i < t) {
      final o = owner[i];
      var j = i + 1;
      while (j < t && owner[j] == o) {
        j++;
      }
      sb
        ..write(o < 0 ? '.' : String.fromCharCode(97 + o))
        ..write(j - i);
      i = j;
    }
    return sb.toString();
  }

  void loadOwnerRuns(String s) {
    var i = 0, k = 0;
    while (k < s.length && i < owner.length) {
      final ch = s.codeUnitAt(k++);
      var run = 0;
      while (k < s.length) {
        final d = s.codeUnitAt(k);
        if (d < 48 || d > 57) break;
        run = run * 10 + d - 48;
        k++;
      }
      final o = ch == 46 ? -1 : ch - 97;
      owner.fillRange(i, min(owner.length, i + run), o);
      i += run;
    }
  }
}

/// Computer seats just sign up: the logic plays them once per step (see [TurfLogic._think]).
void turfBot(TurfLogic g, BotSeat b, int now) => g.botSeats.add(b.seat);

List<int> _scaled(List<double> v, double k) => [
  for (final x in v) (x * k).round(),
];
List<double> _unscaled(Object? v, double k) => [
  for (final x in v as List) (x as num) / k,
];

const _gameTitle = 'Area Capture';

final turfTakeoverInfo = LocalGameInfo(
  id: 'paper_territory',
  title: _gameTitle,
  emoji: '🚩',
  color: const Color(0xFF009288),
  tagline: 'Loop out, come home, own the map!',
  rules: const [
    'Your block never stops. Drag anywhere to steer: it turns smoothly toward your finger (with three or more on one phone, hold your arrows).',
    'Leave your land to draw a trail. Get back home and the loop, plus everything inside it, turns your colour, even rivals\' land.',
    'Run into a rival\'s trail and they are out. Touch your own trail or the edge of the map and you are out.',
    'Biggest share of the map after 90 seconds, or the last one standing, wins. Against the computer, extra roaming players join in.',
  ],
  scoreUnit: 'cells',
  splitScreen: false,
  maxPlayers: 6,
  bot: botFor<TurfLogic>(turfBot),
  online: RelaySpec<TurfLogic>(
    create: (n) => TurfLogic(players: n),
    continuous: const {'aim'},
    save: (g) => {
      'n': g.players,
      'f': g.fillers,
      'o': g.ownerRuns(),
      'tp': [for (final t in g.trailPts) _scaled(t, 10)],
      'x': _scaled(g.px, 100),
      'y': _scaled(g.py, 100),
      'a': _scaled(g.ang, 1000),
      'al': [for (final a in g.alive) a ? 1 : 0],
      'k': g.kills,
      'ob': g.outBy,
      'pk': g.peak,
      'fs': g.finalShare,
      'oa': g.outAt,
      'now': g.now,
      'st': g.stepNo,
      'end': g.ended,
      'ea': g.endedAt,
      'ev': g.lastEvent == null
          ? null
          : [
              g.lastEvent!.seq,
              g.lastEvent!.kind,
              g.lastEvent!.seat,
              g.lastEvent!.other,
              g.lastEvent!.cause,
              g.lastEvent!.value,
            ],
      'bz': [
        for (final b in g.bursts)
          [b.seat, (b.x * 10).round(), (b.y * 10).round(), b.at, ...b.cells],
      ],
      'pp': [
        for (final p in g.pops)
          [p.seat, (p.x * 10).round(), (p.y * 10).round(), p.at, p.value],
      ],
    },
    load: (g, s, me) {
      g.setFillers(asInt(s['f'] ?? 0));
      g.loadOwnerRuns('${s['o']}');
      final tp = s['tp'] as List;
      for (var p = 0; p < g.count && p < tp.length; p++) {
        g.trailPts[p] = _unscaled(tp[p], 10);
        g.trailCount[p] = g.trailPts[p].length ~/ 2;
      }
      final x = _unscaled(s['x'], 100), y = _unscaled(s['y'], 100);
      final a = _unscaled(s['a'], 1000);
      final al = ints(s['al']);
      for (var p = 0; p < g.count; p++) {
        g.prevX[p] = g.px[p] = x[p];
        g.prevY[p] = g.py[p] = y[p];
        g.ang[p] = a[p];
        g.alive[p] = al[p] == 1;
      }
      g.kills.setAll(0, ints(s['k']));
      g.outBy.setAll(0, nInts(s['ob']));
      g.peak.setAll(0, ints(s['pk']));
      g.finalShare.setAll(0, ints(s['fs']));
      g.outAt.setAll(0, ints(s['oa']));
      g.now = asInt(s['now']);
      g.stepNo = asInt(s['st']);
      g.ended = s['end'] == true;
      g.endedAt = asInt(s['ea']);
      final ev = s['ev'] as List?;
      g.lastEvent = ev == null
          ? null
          : TurfEvent(
              asInt(ev[0]),
              '${ev[1]}',
              asInt(ev[2]),
              asInt(ev[3]),
              '${ev[4]}',
              asInt(ev[5]),
            );
      g.bursts
        ..clear()
        ..addAll([
          for (final b in s['bz'] as List)
            TurfBurst(
              asInt(b[0]),
              asInt(b[1]) / 10,
              asInt(b[2]) / 10,
              asInt(b[3]),
              ints((b as List).sublist(4)),
            ),
        ]);
      g.pops
        ..clear()
        ..addAll([
          for (final p in s['pp'] as List)
            TurfPop(
              asInt(p[0]),
              asInt(p[1]) / 10,
              asInt(p[2]) / 10,
              asInt(p[3]),
              asInt(p[4]),
            ),
        ]);
      g.recount();
    },
    apply: (g, from, name, a) {
      if (a.length < 2 || asInt(a[0]) != from) return;
      if (name == 'aim') g.aimAt(from, asInt(a[1]) / 1000);
      if (name == 'turn') g.turn(from, asInt(a[1]));
    },
    view: (context, g, players, me) =>
        TurfView(g: g, players: players, me: me, people: 1),
  ),
  play: (players, onFinished) => TickingPlay<TurfLogic>(
    create: () => TurfLogic(players: players.length),
    onFinished: onFinished,
    builder: (context, g) {
      final bots = BotScope.maybeOf(context);
      final people = bots?.people ?? players.length;
      if (!g.configured) {
        g.configured = true;
        g.watchSeats = people;
        if (bots != null && bots.seats.isNotEmpty) {
          g.botSeats.addAll(bots.seats.map((b) => b.seat));
          // Against the computer the map should feel busy: 8 players in all.
          g.setFillers(max(0, 8 - players.length));
        }
        g.holdForCard = people == 1;
      }
      if (people == 2 && players.length == 2) {
        return Column(
          children: [
            Expanded(
              child: RotatedBox(
                quarterTurns: 2,
                child: TurfView(g: g, players: players, me: 1),
              ),
            ),
            Expanded(
              child: TurfView(g: g, players: players, me: 0),
            ),
          ],
        );
      }
      return TurfView(
        g: g,
        players: players,
        me: people == 1 ? 0 : null,
        people: people,
      );
    },
  ),
);

/// Area Capture on screen. With [me] set (one person, or online) the camera follows
/// that player's block over a big round map; with several people on one phone the
/// whole map is shown and everyone gets hold-to-turn arrows.
class TurfView extends StatefulWidget {
  final TurfLogic g;
  final List<GpPlayer> players;
  final int? me;
  final int people;
  const TurfView({
    super.key,
    required this.g,
    required this.players,
    this.me,
    this.people = 1,
  });

  @override
  State<TurfView> createState() => _TurfViewState();
}

class _TurfViewState extends State<TurfView> {
  Offset? _stickFrom, _stickAt;

  TurfLogic get g => widget.g;

  String name(int p) => p < widget.players.length
      ? widget.players[p].name
      : TurfLogic.fillerNames[(p - widget.players.length) %
            TurfLogic.fillerNames.length];
  Color color(int p) => p < widget.players.length
      ? widget.players[p].color
      : TurfLogic.fillerColors[(p - widget.players.length) %
            TurfLogic.fillerColors.length];

  String _state() {
    final me = widget.me;
    if (g.ended) {
      if (me != null && !g.alive[me]) return 'Knocked out!';
      return g.aliveCount <= 1
          ? 'Last one standing!'
          : 'Time! Biggest territory wins';
    }
    if (g.now < g.startDelayMs) return 'Get ready…';
    final s = g.secondsLeft;
    final clock = '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    if (me != null && !g.alive[me]) return '$clock left · You are out';
    return '$clock left';
  }

  void _onEvent(GameFeedback? fx, TurfEvent? e) {
    if (e == null) return;
    final m = widget.me;
    if (e.kind == 'capture') {
      if (m == null || e.seat == m) {
        GameAudio.sfx('coin');
        haptic(HapticWeight.light);
      }
      return;
    }
    final victim = name(e.seat);
    final by = e.other >= 0 ? name(e.other) : null;
    final sub = switch (e.cause) {
      'cut' || 'land' => '$by got $victim',
      'self' => '$victim hit their own trail',
      'wall' => '$victim left the map',
      _ => '$victim is out',
    };
    if (m != null && e.seat == m) {
      GameAudio.sfx('boom');
      haptic(HapticWeight.heavy);
    } else if (m != null && e.other == m) {
      keyMoment(
        fx,
        'GOTCHA!',
        sub: sub,
        sound: 'hit',
        buzz: HapticWeight.medium,
      );
    } else if (m == null || e.seat < widget.players.length) {
      fx?.pop(sub, color: Colors.white);
      GameAudio.sfx('hit');
    }
  }

  void _stick(Offset at) {
    final m = widget.me;
    final from = _stickFrom;
    if (m == null || from == null) return;
    final v = at - from;
    setState(() => _stickAt = at);
    if (v.distance < 6) return;
    g.aimAt(m, atan2(v.dy, v.dx));
  }

  @override
  Widget build(BuildContext context) {
    ResultScope.of(context)?.subtitle = g.finished
        ? 'Biggest territory wins (cells of land)'
        : null;
    final m = widget.me;
    final multi = m == null && widget.people > 1;
    final top = [for (var i = 1; i < widget.people; i += 2) i];
    final bottom = [for (var i = 0; i < widget.people; i += 2) i];
    final colors = [for (var p = 0; p < g.count; p++) color(p)];
    final names = [for (var p = 0; p < g.count; p++) name(p)];
    if (m != null && g.holdForCard && g.ended) {
      TurfLogic.sessionBest = max(TurfLogic.sessionBest, g.peak[m]);
    }
    final world = LayoutBuilder(
      builder: (context, box) {
        final arena = CustomPaint(
          size: Size.infinite,
          painter: _WorldPainter(g, colors, names, m, follow: m != null),
        );
        final stickFrom = _stickFrom, stickAt = _stickAt;
        return Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label:
                  '$_gameTitle map. ${[for (final p in g.ranking.take(5)) '${names[p]} ${g.percent(p)}'].join(', ')}',
              child: m == null
                  ? arena
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (d) => setState(() {
                        _stickFrom = d.localPosition;
                        _stickAt = d.localPosition;
                      }),
                      onPanUpdate: (d) => _stick(d.localPosition),
                      onPanEnd: (_) =>
                          setState(() => _stickFrom = _stickAt = null),
                      onPanCancel: () =>
                          setState(() => _stickFrom = _stickAt = null),
                      child: arena,
                    ),
            ),
            if (m != null && stickFrom != null && stickAt != null)
              IgnorePointer(
                child: CustomPaint(
                  painter: _StickPainter(stickFrom, stickAt, colors[m]),
                ),
              ),
            if (m != null)
              Positioned(
                left: 8,
                top: 8,
                child: _MeHud(g: g, me: m, color: colors[m]),
              ),
            Positioned(
              right: 8,
              top: 8,
              child: _Leaders(g: g, me: m, colors: colors, names: names),
            ),
            if (m != null)
              Positioned(
                right: 10,
                bottom: 10,
                child: IgnorePointer(
                  child: SizedBox(
                    width: 84,
                    height: 84,
                    child: CustomPaint(painter: _MiniMapPainter(g, m, colors)),
                  ),
                ),
              ),
            if (m != null &&
                g.holdForCard &&
                g.ended &&
                !g.acknowledged &&
                g.now - g.endedAt >= 800)
              Positioned.fill(
                child: _GameOverCard(g: g, me: m),
              ),
          ],
        );
      },
    );
    return MomentWatcher<int>(
      value: g.lastEvent?.seq ?? 0,
      onChange: (fx, _, __) => _onEvent(fx, g.lastEvent),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.s, Space.xs, Space.s, Space.s),
        child: Column(
          children: [
            GameTopBar(title: _gameTitle, subtitle: _state()),
            const SizedBox(height: Space.xs),
            if (multi && top.isNotEmpty)
              RotatedBox(
                quarterTurns: 2,
                child: _Pads(g: g, names: names, colors: colors, seats: top),
              ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: world,
              ),
            ),
            if (multi) _Pads(g: g, names: names, colors: colors, seats: bottom),
          ],
        ),
      ),
    );
  }
}

TextStyle _hudText(
  double size, {
  Color color = Colors.white,
  FontWeight w = FontWeight.w800,
}) => TextStyle(
  fontFamily: Fonts.display,
  fontSize: size,
  fontWeight: w,
  color: color,
  height: 1.1,
);

/// Top-left: your share of the map as a bar, your best and your kills.
class _MeHud extends StatelessWidget {
  final TurfLogic g;
  final int me;
  final Color color;
  const _MeHud({required this.g, required this.me, required this.color});

  @override
  Widget build(BuildContext context) {
    final h = g.alive[me] ? g.share(me) : g.finalShare[me];
    final best = max(TurfLogic.sessionBest, g.peak[me]);
    return IgnorePointer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 132,
            height: 22,
            decoration: BoxDecoration(
              color: const Color(0xCC1E2A44),
              borderRadius: BorderRadius.circular(11),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                FractionallySizedBox(
                  widthFactor: (h / 10000).clamp(0.04, 1.0),
                  heightFactor: 1,
                  child: Container(color: color),
                ),
                Center(child: Text(TurfLogic.pct(h), style: _hudText(12))),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'BEST ${TurfLogic.pct(best)}',
            style: _hudText(11, color: const Color(0xFF1E2A44)),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'KILLS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1E2A44),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '${g.kills[me]}',
                style: _hudText(12, color: const Color(0xFF1E2A44)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Top-right: the live top 5, plus your own place when you are further down.
class _Leaders extends StatelessWidget {
  final TurfLogic g;
  final int? me;
  final List<Color> colors;
  final List<String> names;
  const _Leaders({
    required this.g,
    required this.me,
    required this.colors,
    required this.names,
  });

  Widget _row(int rank, int p) => Container(
    width: 132,
    height: 19,
    margin: const EdgeInsets.only(bottom: 2),
    padding: const EdgeInsets.symmetric(horizontal: 6),
    decoration: BoxDecoration(
      color: colors[p].withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(4),
      border: p == me ? Border.all(color: Colors.white, width: 1.5) : null,
    ),
    child: Row(
      children: [
        SizedBox(width: 16, child: Text('$rank', style: _hudText(11))),
        SizedBox(width: 46, child: Text(g.percent(p), style: _hudText(11))),
        Expanded(
          child: Text(
            names[p],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _hudText(11),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = g.ranking;
    final mine = me == null ? -1 : r.indexOf(me!);
    return IgnorePointer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < r.length && i < 5; i++) _row(i + 1, r[i]),
          if (mine >= 5) ...[const SizedBox(height: 2), _row(mine + 1, me!)],
        ],
      ),
    );
  }
}

class _GameOverCard extends StatelessWidget {
  final TurfLogic g;
  final int me;
  const _GameOverCard({required this.g, required this.me});

  @override
  Widget build(BuildContext context) {
    final score = g.alive[me] ? g.share(me) : g.finalShare[me];
    final best = max(TurfLogic.sessionBest, g.peak[me]);
    final played =
        max(0, (g.alive[me] ? g.endedAt : g.outAt[me]) - g.startDelayMs) ~/
        1000;
    Widget stat(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        children: [
          Text(label, style: _hudText(12, color: const Color(0xFFB8C4DE))),
          const SizedBox(height: 2),
          Text(value, style: _hudText(24)),
        ],
      ),
    );
    return Container(
      color: const Color(0xB3101828),
      alignment: Alignment.center,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(g.alive[me] ? 'TIME!' : 'GAME OVER', style: _hudText(30)),
            const SizedBox(height: 10),
            stat('YOUR SCORE', TurfLogic.pct(score)),
            stat('BEST SCORE', TurfLogic.pct(best)),
            stat(
              'TIME PLAYED',
              '${played ~/ 60}:${(played % 60).toString().padLeft(2, '0')}',
            ),
            stat('PLAYERS KILLED', '${g.kills[me]}'),
            const SizedBox(height: 14),
            Semantics(
              button: true,
              label: 'Continue',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: g.acknowledge,
                child: Container(
                  width: 220,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF4CAF50),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x66000000),
                        offset: Offset(0, 4),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Text('CONTINUE', style: _hudText(22)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hold-to-turn arrows for each person sharing the phone.
class _Pads extends StatelessWidget {
  final TurfLogic g;
  final List<String> names;
  final List<Color> colors;
  final List<int> seats;
  const _Pads({
    required this.g,
    required this.names,
    required this.colors,
    required this.seats,
  });

  @override
  Widget build(BuildContext context) {
    Widget btn(int seat, GameIcons icon, int side, String label) => Expanded(
      child: Semantics(
        button: true,
        label: '${names[seat]}: $label',
        excludeSemantics: true,
        child: Listener(
          onPointerDown: (_) {
            g.turn(seat, side);
            haptic(HapticWeight.selection);
          },
          onPointerUp: (_) => g.turn(seat, 0),
          onPointerCancel: (_) => g.turn(seat, 0),
          child: Opacity(
            opacity: g.alive[seat] ? 1 : 0.35,
            child: Container(
              height: 52,
              margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(colors[seat], Colors.white, 0.18)!,
                    colors[seat],
                  ],
                ),
                borderRadius: Radii.rButton,
              ),
              child: GameIcon(icon, size: 28, color: Colors.white),
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        for (final s in seats) ...[
          btn(s, GameIcons.arrowLeft, -1, 'turn left'),
          btn(s, GameIcons.arrowRight, 1, 'turn right'),
          if (s != seats.last) const SizedBox(width: 6),
        ],
      ],
    );
  }
}

class _StickPainter extends CustomPainter {
  final Offset from, at;
  final Color color;
  _StickPainter(this.from, this.at, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const r = 46.0;
    canvas.drawCircle(from, r, Paint()..color = const Color(0x22000000));
    canvas.drawCircle(
      from,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x55FFFFFF),
    );
    var v = at - from;
    if (v.distance > r) v = v / v.distance * r;
    canvas.drawCircle(
      from + v,
      18,
      Paint()..color = color.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(_StickPainter old) => old.at != at || old.from != from;
}

class _MiniMapPainter extends CustomPainter {
  final TurfLogic g;
  final int me;
  final List<Color> colors;
  _MiniMapPainter(this.g, this.me, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    canvas.drawCircle(c, r, Paint()..color = const Color(0x8CFFFFFF));
    canvas.drawCircle(
      c,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF2F4E8C),
    );
    final k = (r - 4) / g.radius;
    Offset at(int p) => Offset(4 + g.drawX(p) * k, 4 + g.drawY(p) * k);
    final ranking = g.ranking;
    if (ranking.isNotEmpty) {
      final lead = at(ranking.first);
      final crown = Path()
        ..moveTo(lead.dx - 6, lead.dy + 3)
        ..lineTo(lead.dx - 6, lead.dy - 4)
        ..lineTo(lead.dx - 3, lead.dy - 1)
        ..lineTo(lead.dx, lead.dy - 6)
        ..lineTo(lead.dx + 3, lead.dy - 1)
        ..lineTo(lead.dx + 6, lead.dy - 4)
        ..lineTo(lead.dx + 6, lead.dy + 3)
        ..close();
      canvas.drawPath(crown, Paint()..color = const Color(0xFFFFC107));
    }
    if (g.alive[me]) {
      canvas.drawCircle(at(me), 4.5, Paint()..color = Colors.white);
      canvas.drawCircle(at(me), 3, Paint()..color = colors[me]);
    }
  }

  @override
  bool shouldRepaint(_MiniMapPainter old) => true;
}

/// The map: grid paper inside a big circle, flat paper-cut land with soft shadows,
/// thick trails, square blocks with names, bursts and "+%" popups.
class _WorldPainter extends CustomPainter {
  final TurfLogic g;
  final List<Color> colors;
  final List<String> names;
  final int? me;
  final bool follow;
  _WorldPainter(
    this.g,
    this.colors,
    this.names,
    this.me, {
    required this.follow,
  });

  static const outside = Color(0xFF34518F);
  static const paper = Color(0xFFF2F5FA);
  static const gridLine = Color(0xFFDCE4F2);

  /// Cells across the screen when following a player (no zoom).
  static const viewCells = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = outside);
    final rad = g.radius.toDouble();
    final s = follow
        ? size.width / viewCells
        : min(size.width, size.height) / (2 * rad + 2);
    final m = me;
    final cx = follow && m != null ? g.drawX(m) : rad;
    final cy = follow && m != null ? g.drawY(m) : rad;
    Offset toScreen(double x, double y) =>
        Offset(size.width / 2 + (x - cx) * s, size.height / 2 + (y - cy) * s);
    final x0 = max(0, (cx - size.width / 2 / s - 2).floor());
    final x1 = min(g.size - 1, (cx + size.width / 2 / s + 2).ceil());
    final y0 = max(0, (cy - size.height / 2 / s - 2).floor());
    final y1 = min(g.size - 1, (cy + size.height / 2 / s + 2).ceil());

    canvas.save();
    canvas.translate(size.width / 2 - cx * s, size.height / 2 - cy * s);
    canvas.scale(s);
    final disc = Rect.fromCircle(center: Offset(rad, rad), radius: rad);
    canvas.drawCircle(
      Offset(rad, rad),
      rad + 0.5,
      Paint()..color = const Color(0x33000000),
    );
    canvas.drawCircle(Offset(rad, rad), rad, Paint()..color = paper);
    canvas.save();
    canvas.clipPath(Path()..addOval(disc));
    final line = Paint()
      ..color = gridLine
      ..strokeWidth = follow ? 0.06 : 0.12;
    final step = follow ? 1 : 4;
    for (var x = (x0 ~/ step) * step; x <= x1 + 1; x += step) {
      canvas.drawLine(
        Offset(x.toDouble(), y0.toDouble()),
        Offset(x.toDouble(), y1 + 1.0),
        line,
      );
    }
    for (var y = (y0 ~/ step) * step; y <= y1 + 1; y += step) {
      canvas.drawLine(
        Offset(x0.toDouble(), y.toDouble()),
        Offset(x1 + 1.0, y.toDouble()),
        line,
      );
    }

    // Land: marching squares over the cell centres, so the edges run diagonally
    // across corners, then a round-joined outline softens them into curves.
    final n = g.size;
    int own(int x, int y) =>
        (x < 0 || y < 0 || x >= n || y >= n) ? -1 : g.owner[y * n + x];
    final land = <int, Path>{};
    final qx = List<double>.filled(4, 0), qy = List<double>.filled(4, 0);
    final on = List<bool>.filled(4, false);
    for (var y = y0 - 1; y <= y1; y++) {
      for (var x = x0 - 1; x <= x1; x++) {
        final a = own(x, y),
            b = own(x + 1, y),
            c = own(x + 1, y + 1),
            d = own(x, y + 1);
        if (a < 0 && b < 0 && c < 0 && d < 0) continue;
        qx[0] = x + 0.5;
        qy[0] = y + 0.5;
        qx[1] = x + 1.5;
        qy[1] = y + 0.5;
        qx[2] = x + 1.5;
        qy[2] = y + 1.5;
        qx[3] = x + 0.5;
        qy[3] = y + 1.5;
        for (final o in {a, b, c, d}) {
          if (o < 0 || o >= g.count) continue;
          on[0] = a == o;
          on[1] = b == o;
          on[2] = c == o;
          on[3] = d == o;
          final path = land.putIfAbsent(o, Path.new);
          // Diagonally touching cells do not share an edge in the capture grid.
          // Draw them separately so their outline cannot claim the space between.
          if (on[0] == on[2] && on[1] == on[3] && on[0] != on[1]) {
            for (var i = on[0] ? 0 : 1; i < 4; i += 2) {
              final previous = (i + 3) % 4;
              final next = (i + 1) % 4;
              path
                ..moveTo(qx[i], qy[i])
                ..lineTo((qx[i] + qx[next]) / 2, (qy[i] + qy[next]) / 2)
                ..lineTo((qx[i] + qx[previous]) / 2, (qy[i] + qy[previous]) / 2)
                ..close();
            }
            continue;
          }
          var first = true;
          void pt(double px, double py) {
            if (first) {
              path.moveTo(px, py);
              first = false;
            } else {
              path.lineTo(px, py);
            }
          }

          for (var i = 0; i < 4; i++) {
            final j = (i + 1) % 4;
            if (on[i]) pt(qx[i], qy[i]);
            if (on[i] != on[j]) pt((qx[i] + qx[j]) / 2, (qy[i] + qy[j]) / 2);
          }
          path.close();
        }
      }
    }
    final soft = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.45
      ..strokeJoin = StrokeJoin.round;
    final shadow = Paint()..color = const Color(0x2E0B1A3A);
    canvas.save();
    canvas.translate(0.12, 0.32);
    for (final path in land.values) {
      canvas.drawPath(path, shadow);
      canvas.drawPath(path, soft..color = const Color(0x2E0B1A3A));
    }
    canvas.restore();
    land.forEach((p, path) {
      canvas.drawPath(path, Paint()..color = colors[p]);
      canvas.drawPath(path, soft..color = colors[p]);
    });

    // Trails.
    for (var p = 0; p < g.count; p++) {
      final t = g.trailPts[p];
      if (!g.alive[p] || t.length < 2) continue;
      final path = Path()..moveTo(t[0], t[1]);
      for (var i = 2; i + 1 < t.length; i += 2) {
        path.lineTo(t[i], t[i + 1]);
      }
      path.lineTo(g.drawX(p), g.drawY(p));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.62
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Color.lerp(
            colors[p],
            Colors.white,
            0.28,
          )!.withValues(alpha: 0.9),
      );
    }
    canvas.restore(); // grid clip
    canvas.drawCircle(
      Offset(rad, rad),
      rad,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = follow ? 0.35 : 0.8
        ..color = const Color(0xFF223A6E),
    );

    // Knocked-out players break into little squares.
    for (final b in g.bursts) {
      final t = (g.now - b.at) / 900;
      if (t < 0 || t >= 1) continue;
      final paint = Paint()..color = colors[b.seat].withValues(alpha: 1 - t);
      final sq = 0.7 * (1 - t) + 0.1;
      void bit(double x, double y, int h) {
        final a = (h % 628) / 100, d = t * (1.2 + (h >> 4) % 25 / 10);
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(x + cos(a) * d, y + sin(a) * d - t * 0.6),
            width: sq,
            height: sq,
          ),
          paint,
        );
      }

      for (final c in b.cells) {
        bit(c % n + 0.5, c ~/ n + 0.5, (c * 2654435761 + b.seat) & 0x7fffffff);
      }
      for (var i = 0; i < 12; i++) {
        bit(b.x, b.y, (i * 40503 + b.seat * 977) & 0x7fffffff);
      }
    }

    // Blocks: a flat square with a darker top edge.
    for (var p = 0; p < g.count; p++) {
      if (!g.alive[p]) continue;
      final at = Offset(g.drawX(p), g.drawY(p));
      final r = Rect.fromCenter(center: at, width: 1.25, height: 1.25);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          r.shift(const Offset(0.1, 0.22)),
          const Radius.circular(0.18),
        ),
        Paint()..color = const Color(0x40000000),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(0.18)),
        Paint()..color = colors[p],
      );
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(r.left, r.top, r.width, r.height * 0.28),
          topLeft: const Radius.circular(0.18),
          topRight: const Radius.circular(0.18),
        ),
        Paint()..color = Color.lerp(colors[p], Colors.black, 0.28)!,
      );
    }
    canvas.restore();

    // Names over the blocks, and "+%" popups, drawn in screen space so text stays crisp.
    for (var p = 0; p < g.count; p++) {
      if (!g.alive[p]) continue;
      final at = toScreen(g.drawX(p), g.drawY(p));
      if (at.dx < -60 ||
          at.dy < -30 ||
          at.dx > size.width + 60 ||
          at.dy > size.height + 30) {
        continue;
      }
      _text(
        canvas,
        names[p],
        at - Offset(0, s * 1.25),
        follow ? 12 : 9,
        const Color(0xFF2A3550),
      );
    }
    for (final pop in g.pops) {
      if (m != null && pop.seat != m) continue;
      final t = (g.now - pop.at) / 1100;
      if (t < 0 || t >= 1) continue;
      final at = toScreen(pop.x, pop.y) - Offset(0, s * 2 + 18 + t * 46);
      _text(
        canvas,
        '+${TurfLogic.pct(pop.value)}',
        at,
        20,
        colors[pop.seat].withValues(alpha: 1 - t * t),
        outline: Colors.white.withValues(alpha: 1 - t * t),
      );
    }
  }

  void _text(
    Canvas canvas,
    String s,
    Offset at,
    double size,
    Color color, {
    Color outline = const Color(0xE6FFFFFF),
  }) {
    final style = TextStyle(
      fontFamily: Fonts.display,
      fontSize: size,
      fontWeight: FontWeight.w900,
      height: 1,
    );
    final stroke = TextPainter(
      text: TextSpan(
        text: s,
        style: style.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = outline,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final fill = TextPainter(
      text: TextSpan(
        text: s,
        style: style.copyWith(color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final o = at - Offset(fill.width / 2, fill.height / 2);
    stroke.paint(canvas, o);
    fill.paint(canvas, o);
  }

  @override
  bool shouldRepaint(_WorldPainter old) => true;
}
