import 'dart:math';
import '../shell/local_game_logic.dart';

enum LudoPhase { roll, move, finished }

/// Ludo for 2-4 players. Each player has 4 tokens; progress per token:
/// -1 in the yard, 0-50 on the shared track (relative to their start), 51-55 their home
/// column, 56 home. Roll a 6 to bring a token out; a 6, a capture or reaching home earns
/// another roll; three 6s in a row lose the turn. Landing on an opponent (off the safe
/// squares) sends it back to the yard. The first player with all four tokens home wins and
/// everyone else is ranked by how far their tokens got.
///
/// Board corners (seats): 0 top-left (red), 1 top-right (green), 2 bottom-right (yellow),
/// 3 bottom-left (blue). Play goes clockwise. The first player always sits bottom-left.
///
/// When [paced] (the real game, not plain rule tests), actions wait for the dice to finish
/// shaking and the tokens to finish hopping, a single possible move plays by itself, and
/// a turn timer rolls and moves for a player who runs out of time.
class LudoLogic extends LocalGameLogic {
  static const tokensEach = 4;
  static const home = 56;
  static const safeCells = {0, 8, 13, 21, 26, 34, 39, 47};

  // Pacing (ms of game time). The board animation uses the same numbers.
  static const shakeMs = 500; // the dice shakes before it shows its value
  static const hopMs = 120; // one square per hop
  static const flyBackMs = 360; // a captured token flies back to its yard
  static const homeMs = 600; // a short celebration when a token gets home
  static const noteMs =
      900; // "No moves" / "Three 6s" note before the turn passes
  static const autoDelayMs = 220; // pause before a forced move plays itself
  static const turnMs = 15000; // the turn timer for each roll or move

  /// The 52 track squares (col, row) on the 15x15 board, clockwise from seat 0's start.
  static const track = [
    (1, 6),
    (2, 6),
    (3, 6),
    (4, 6),
    (5, 6),
    (6, 5),
    (6, 4),
    (6, 3),
    (6, 2),
    (6, 1),
    (6, 0),
    (7, 0),
    (8, 0),
    (8, 1),
    (8, 2),
    (8, 3),
    (8, 4),
    (8, 5),
    (9, 6),
    (10, 6),
    (11, 6),
    (12, 6),
    (13, 6),
    (14, 6),
    (14, 7),
    (14, 8),
    (13, 8),
    (12, 8),
    (11, 8),
    (10, 8),
    (9, 8),
    (8, 9),
    (8, 10),
    (8, 11),
    (8, 12),
    (8, 13),
    (8, 14),
    (7, 14),
    (6, 14),
    (6, 13),
    (6, 12),
    (6, 11),
    (6, 10),
    (6, 9),
    (5, 8),
    (4, 8),
    (3, 8),
    (2, 8),
    (1, 8),
    (0, 8),
    (0, 7),
    (0, 6),
  ];

  /// Home column squares for each seat (top-left, top-right, bottom-right, bottom-left).
  static const homeColumns = [
    [(1, 7), (2, 7), (3, 7), (4, 7), (5, 7)],
    [(7, 1), (7, 2), (7, 3), (7, 4), (7, 5)],
    [(13, 7), (12, 7), (11, 7), (10, 7), (9, 7)],
    [(7, 13), (7, 12), (7, 11), (7, 10), (7, 9)],
  ];

  /// Board corner of each player, by player count. The first player is bottom-left (blue);
  /// with two players the second sits opposite (top-right, green).
  static List<int> seatsFor(int players) => switch (players) {
    2 => const [3, 1],
    3 => const [3, 0, 1],
    _ => const [3, 0, 1, 2],
  };

  final int players;

  /// 2 vs 2: players 1+3 against 2+4 (opposite corners). Partners never capture each other,
  /// a player whose tokens are all home moves their partner's, and a team wins together.
  final bool teams;
  final bool paced;
  final List<int> seats; // seat (board corner) of each player
  final List<List<int>> tokens;
  final Random _random;
  int turn = 0;
  LudoPhase phase = LudoPhase.roll;
  int? lastRoll;
  int rolls = 0;
  int sixesInARow = 0;
  int? winner;
  String message = 'Roll a 6 to bring a token out';

  /// Who rolled the dice last (its panel keeps the dice while it shakes).
  int rolledBy = 0;

  /// Game clock and pacing.
  int now = 0;
  int busyUntil = 0; // no actions before this (dice shaking, tokens hopping)
  int deadline = turnMs; // the current player must act before this
  int? autoAt; // a forced move plays itself at this time

  LudoLogic({
    this.players = 2,
    bool teams = false,
    this.paced = false,
    Random? random,
  }) : assert(players >= 2 && players <= 4),
       teams = teams && players == 4,
       seats = seatsFor(players),
       tokens = List.generate(players, (_) => List.filled(tokensEach, -1)),
       _random = random ?? Random();

  @override
  bool get finished => winner != null;

  /// The winner (or the winning team) scores 100; everyone else scores how far their
  /// tokens got (0-99 %), so the rest are ranked too.
  @override
  List<int> get scores => [
    for (var i = 0; i < players; i++)
      winner != null && (winner == i || (teams && sameTeam(winner!, i)))
          ? 100
          : teams && players == 4
          // Partners share one score: their average progress.
          ? (progressPercent(i) + progressPercent(partnerOf(i))) ~/ 2
          : progressPercent(i),
  ];

  /// How far a player's tokens got, 0-99 (100 only for the winner).
  int progressPercent(int p) {
    var sum = 0;
    for (final t in tokens[p]) {
      sum += t < 0 ? 0 : t + 1;
    }
    return min(99, sum * 100 ~/ ((home + 1) * tokensEach));
  }

  bool sameTeam(int a, int b) => teams && a % 2 == b % 2;
  int partnerOf(int p) => (p + 2) % 4;
  bool allHome(int p) => tokens[p].every((x) => x == home);

  /// Whose tokens move this turn: yours, or your partner's once all of yours are home.
  int get mover => teams && allHome(turn) ? partnerOf(turn) : turn;

  /// True while the dice shakes or tokens hop: taps are ignored, not queued.
  bool get busy => paced && now < busyUntil;

  /// Turn timer: 1 when the turn starts, 0 when it runs out.
  double get timeLeft =>
      ((deadline - max(now, busyUntil)) / turnMs).clamp(0.0, 1.0);

  @override
  void update(int elapsedMs) {
    now = elapsedMs;
    if (!paced || isGuest || finished || now < busyUntil) return;
    final auto = autoAt;
    if (auto != null && now >= auto && phase == LudoPhase.move) {
      autoAt = null;
      final best = bestMove();
      if (best != null) move(best);
      return;
    }
    if (now >= deadline) {
      // Out of time: roll and make the best simple move for them.
      if (phase == LudoPhase.roll) {
        roll();
        // ...and then move for them too.
        if (phase == LudoPhase.move) autoAt = busyUntil + autoDelayMs;
      } else if (phase == LudoPhase.move) {
        final best = bestMove();
        if (best != null) move(best);
      }
    }
  }

  int startOf(int player) => seats[player] * 13;

  /// Absolute track index (0-51) of a token, or null when it isn't on the shared track.
  int? trackIndex(int player, int progress) => progress >= 0 && progress <= 50
      ? (startOf(player) + progress) % 52
      : null;

  bool canMove(int player, int token) {
    final r = lastRoll;
    if (r == null || phase != LudoPhase.move || player != mover) return false;
    final p = tokens[player][token];
    if (p == -1) return r == 6;
    return p != home && p + r <= home;
  }

  List<int> get movable => [
    for (var t = 0; t < tokensEach; t++)
      if (canMove(mover, t)) t,
  ];

  /// True when every possible move is the same move (one token, or tokens stacked on one
  /// square or all in the yard): it then plays by itself.
  bool get forcedMove {
    final m = movable;
    if (m.isEmpty) return false;
    final from = tokens[mover][m.first];
    return m.every((t) => tokens[mover][t] == from);
  }

  /// Where [token] would land with the current roll.
  int landing(int player, int token) {
    final p = tokens[player][token];
    return p == -1 ? 0 : p + (lastRoll ?? 0);
  }

  /// Would moving [token] capture a rival?
  bool captures(int player, int token) {
    final cell = trackIndex(player, landing(player, token));
    if (cell == null || safeCells.contains(cell)) return false;
    for (var o = 0; o < players; o++) {
      if (o == player || sameTeam(o, player)) continue;
      if (tokens[o].any((x) => trackIndex(o, x) == cell)) return true;
    }
    return false;
  }

  /// A simple good move: capture, then get home, then leave the yard, then a safe square,
  /// then the furthest-along token.
  int? bestMove() {
    final m = movable;
    if (m.isEmpty) return null;
    final me = mover;
    int value(int t) {
      final p = tokens[me][t];
      final np = landing(me, t);
      final cell = trackIndex(me, np);
      var v = np;
      if (captures(me, t)) v += 200;
      if (np == home) v += 150;
      if (p == -1) v += 100;
      if (cell != null && safeCells.contains(cell)) v += 40;
      return v;
    }

    return m.reduce((a, c) => value(c) > value(a) ? c : a);
  }

  int? roll([int? value]) {
    if (forward('roll', const [])) return null;
    if (phase != LudoPhase.roll || busy) return null;
    final r = value ?? _random.nextInt(6) + 1;
    lastRoll = r;
    rolls++;
    rolledBy = turn;
    autoAt = null;
    busyUntil = now + shakeMs;
    sixesInARow = r == 6 ? sixesInARow + 1 : 0;
    if (sixesInARow == 3) {
      message = 'Three 6s in a row! Turn lost';
      busyUntil += noteMs;
      _next(extra: false);
      return r;
    }
    phase = LudoPhase.move;
    if (movable.isEmpty) {
      message = r == 6 ? 'No moves. Roll again!' : 'No moves with a $r';
      busyUntil += noteMs;
      _next(extra: r == 6);
    } else {
      message = 'Tap a glowing token to move $r';
      deadline = busyUntil + turnMs;
      if (paced && forcedMove) autoAt = busyUntil + autoDelayMs;
      notifyListeners();
    }
    return r;
  }

  bool move(int token) {
    if (forward('move', [token])) return false;
    if (busy) return false;
    final who = mover;
    if (!canMove(who, token)) return false;
    final r = lastRoll!;
    final p = tokens[who][token];
    final np = p == -1 ? 0 : p + r;
    tokens[who][token] = np;
    autoAt = null;
    var captured = false;
    final cell = trackIndex(who, np);
    if (cell != null && !safeCells.contains(cell)) {
      for (var o = 0; o < players; o++) {
        if (o == who || sameTeam(o, who)) {
          continue; // partners share squares safely
        }
        for (var t = 0; t < tokensEach; t++) {
          if (trackIndex(o, tokens[o][t]) == cell) {
            tokens[o][t] = -1;
            captured = true;
          }
        }
      }
    }
    final reachedHome = np == home;
    busyUntil =
        now +
        (p == -1 ? 1 : np - p) * hopMs +
        (captured ? flyBackMs : 0) +
        (reachedHome ? homeMs : 0);
    if (allHome(who) && (!teams || allHome(partnerOf(who)))) {
      winner = who;
      phase = LudoPhase.finished;
      message = teams
          ? 'Both partners home: the team wins!'
          : 'All tokens home!';
      notifyListeners();
      return true;
    }
    message = captured
        ? '💥 Captured! Roll again'
        : teams && reachedHome && who == turn && allHome(turn)
        ? '🏠 All home! Now you move your partner\'s tokens'
        : reachedHome
        ? '🏠 Token home! Roll again'
        : r == 6
        ? 'Rolled a 6: roll again'
        : '';
    _next(extra: r == 6 || captured || reachedHome);
    return true;
  }

  void _next({required bool extra}) {
    if (!extra) {
      turn = (turn + 1) % players;
      sixesInARow = 0;
    }
    phase = LudoPhase.roll;
    autoAt = null;
    deadline = max(now, busyUntil) + turnMs;
    notifyListeners();
  }

  /// Board square (col, row) of a token that is on the board (not in the yard, not home).
  (int, int)? squareOf(int player, int progress) {
    if (progress < 0 || progress >= home) return null;
    if (progress <= 50) return track[trackIndex(player, progress)!];
    return homeColumns[seats[player]][progress - 51];
  }
}
