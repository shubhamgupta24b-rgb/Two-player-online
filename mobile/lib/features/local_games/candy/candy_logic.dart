// Sweet Swap: the rules engine of the match-3 game (no Flutter, so it is fast to test and
// to simulate). The board is a grid of cells; some are holes (not part of the board), some
// carry jelly under their sweet, some hold a crate that must be broken by matching next to
// it. Every move is resolved into a list of [CascadeStep]s that the board widget animates.
import 'dart:math';

/// What a sweet does when it is cleared.
enum Special { none, lineH, lineV, bomb, prism }

/// One piece on the board. [colour] is 0-5; a prism (colour bomb) has colour -1.
class Sweet {
  final int id;
  final int colour;
  final Special special;
  const Sweet(this.id, this.colour, [this.special = Special.none]);
  bool get isSpecial => special != Special.none;
  bool get isLine => special == Special.lineH || special == Special.lineV;
  @override
  String toString() => 'Sweet($id, $colour, ${special.name})';
}

enum GoalKind { score, collect, jelly, crates }

/// One goal of a level: reach a score, collect N sweets of a colour, clear every jelly or
/// break every crate.
class Goal {
  final GoalKind kind;
  final int colour;
  final int target;
  const Goal.score(this.target) : kind = GoalKind.score, colour = -1;
  const Goal.collect(this.colour, this.target) : kind = GoalKind.collect;
  const Goal.jelly() : kind = GoalKind.jelly, colour = -1, target = 0;
  const Goal.crates() : kind = GoalKind.crates, colour = -1, target = 0;
}

/// A handcrafted level. [layout] rows use: `.` a cell, `#` a hole, `j`/`J` one or two
/// layers of jelly, `c`/`C` a crate with one or two hits left.
class SweetLevel {
  final int number;
  final String world;
  final List<String> layout;
  final int colours;
  final int moves;
  final List<Goal> goals;

  /// Scores for one, two and three stars.
  final List<int> stars;
  const SweetLevel({
    required this.number,
    required this.world,
    required this.layout,
    required this.colours,
    required this.moves,
    required this.goals,
    required this.stars,
  });

  int get rows => layout.length;
  int get cols => layout.first.length;

  /// Score-only levels use every move; the others end as soon as the goals are met.
  bool get scoreOnly => goals.every((g) => g.kind == GoalKind.score);

  int starsFor(int score, {required bool won}) {
    if (!won) return 0;
    var s = 1;
    if (score >= stars[1]) s = 2;
    if (score >= stars[2]) s = 3;
    return s;
  }
}

/// A sweet removed in a step, for its pop and particles.
class Cleared {
  final int cell;
  final Sweet sweet;
  const Cleared(this.cell, this.sweet);
}

/// One wave of a move: what was cleared, what was made, and how everything fell.
class CascadeStep {
  /// 1 for the move's own match, 2+ for cascades (the score multiplier).
  final int chain;
  final List<Sweet?> before, after;
  final List<int> jellyBefore, jellyAfter, crateBefore, crateAfter;
  final List<Cleared> cleared;

  /// Specials made in this step: cell -> sweet (also in [after], maybe fallen).
  final Map<int, Sweet> created;

  /// Where each moved or new sweet starts its fall: id -> (row, col). New sweets start
  /// above the board (negative rows).
  final Map<int, (double, double)> fallFrom;
  final List<int> beamRows, beamCols;

  /// Bomb blasts: centre cell and radius in cells.
  final List<(int, int)> blasts;
  final int points;

  /// The cell the "+points" text rises from.
  final int focus;

  /// A shuffle (no moves were left), not a clear.
  final bool shuffle;
  const CascadeStep({
    required this.chain,
    required this.before,
    required this.after,
    required this.jellyBefore,
    required this.jellyAfter,
    required this.crateBefore,
    required this.crateAfter,
    required this.cleared,
    required this.created,
    required this.fallFrom,
    required this.beamRows,
    required this.beamCols,
    required this.blasts,
    required this.points,
    required this.focus,
    this.shuffle = false,
  });

  /// Big moments shake the screen.
  bool get big =>
      cleared.length >= 12 ||
      blasts.isNotEmpty ||
      beamRows.length + beamCols.length >= 2;
}

class SwapResult {
  final bool valid;
  final List<CascadeStep> steps;

  /// Points from moves left over when the goals were met early.
  final int bonus;
  const SwapResult(this.valid, [this.steps = const [], this.bonus = 0]);
  static const invalid = SwapResult(false);
}

class MatchGroup {
  final Set<int> cells = {};
  final List<List<int>> hRuns = [], vRuns = [];
  int colour = 0;
  int get longest => [
    for (final r in hRuns) r.length,
    for (final r in vRuns) r.length,
  ].fold(0, max);
}

class SweetGame {
  final SweetLevel level;
  final Random rng;
  final int rows, cols;
  late final List<bool> open;
  late List<Sweet?> board;
  late List<int> jelly, crate;
  int score = 0;
  int movesLeft;
  int _nextId = 1;
  final List<int> collected = List.filled(6, 0);
  late final int jellyTotal, crateTotal;
  bool won = false, lost = false;

  /// Points per sweet cleared, before the chain multiplier.
  static const perSweet = 20;
  static const perCrate = 60;
  static const madeBonus = {
    Special.lineH: 120,
    Special.lineV: 120,
    Special.bomb: 200,
    Special.prism: 400,
  };
  static const perMoveLeft = 250;

  SweetGame(this.level, {int? seed, List<String>? colours})
    : rng = Random(seed ?? level.number * 7919),
      rows = level.rows,
      cols = level.cols,
      movesLeft = level.moves {
    final n = rows * cols;
    open = List.filled(n, true);
    jelly = List.filled(n, 0);
    crate = List.filled(n, 0);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final i = r * cols + c;
        switch (level.layout[r][c]) {
          case '#':
            open[i] = false;
          case 'j':
            jelly[i] = 1;
          case 'J':
            jelly[i] = 2;
          case 'c':
            crate[i] = 1;
          case 'C':
            crate[i] = 2;
        }
      }
    }
    jellyTotal = jelly.where((j) => j > 0).length;
    crateTotal = crate.where((c) => c > 0).length;
    board = List.filled(n, null);
    if (colours != null) {
      setColours(colours);
    } else {
      _fillFresh();
    }
  }

  bool get over => won || lost;

  /// A copy to try moves on (hints, the computer player in tests). New sweets in the copy
  /// come from [seed], so they differ from the real game's.
  SweetGame copy({int seed = 1}) {
    final g = SweetGame._blank(level, Random(seed));
    g.board = List.of(board);
    g.jelly = List.of(jelly);
    g.crate = List.of(crate);
    g.score = score;
    g.movesLeft = movesLeft;
    g._nextId = _nextId;
    for (var k = 0; k < 6; k++) {
      g.collected[k] = collected[k];
    }
    return g;
  }

  SweetGame._blank(this.level, this.rng)
    : rows = level.rows,
      cols = level.cols,
      movesLeft = level.moves {
    open = List.generate(
      rows * cols,
      (i) => level.layout[i ~/ cols][i % cols] != '#',
    );
    jellyTotal = 0;
    crateTotal = 0;
  }
  int cell(int r, int c) => r * cols + c;
  int rowOf(int i) => i ~/ cols;
  int colOf(int i) => i % cols;

  /// A cell a sweet can sit in (on the board, no crate).
  bool slot(int i) => open[i] && crate[i] == 0;

  // ─── Board setup ──────────────────────────────────────────────────────────

  Sweet _new(int colour, [Special s = Special.none]) =>
      Sweet(_nextId++, colour, s);

  void _fillFresh() {
    for (var tries = 0; tries < 200; tries++) {
      for (var i = 0; i < board.length; i++) {
        if (!slot(i)) {
          board[i] = null;
          continue;
        }
        final banned = <int>{};
        final r = rowOf(i), c = colOf(i);
        if (c >= 2 && _same(i - 1, i - 2)) banned.add(board[i - 1]!.colour);
        if (r >= 2 && _same(i - cols, i - 2 * cols)) {
          banned.add(board[i - cols]!.colour);
        }
        final choices = [
          for (var k = 0; k < level.colours; k++)
            if (!banned.contains(k)) k,
        ];
        board[i] = _new(choices[rng.nextInt(choices.length)]);
      }
      if (findMove() != null) return;
    }
  }

  bool _same(int a, int b) =>
      board[a] != null &&
      board[b] != null &&
      board[a]!.colour >= 0 &&
      board[a]!.colour == board[b]!.colour;

  /// Tests: sets the board from rows of letters (r o y g b p = colours 0-5, `-` empty,
  /// upper case R/B... = a lineH, `|` after a letter is not supported; use [put]).
  void setColours(List<String> rowsOf) {
    const letters = 'roygbp';
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final i = cell(r, c);
        final ch = rowsOf[r][c];
        final k = letters.indexOf(ch);
        board[i] = slot(i) && k >= 0 ? _new(k) : null;
      }
    }
  }

  /// Tests: puts a sweet (or a special) into a cell.
  void put(int r, int c, int colour, [Special s = Special.none]) =>
      board[cell(r, c)] = _new(colour, s);

  // ─── Matching ─────────────────────────────────────────────────────────────

  List<MatchGroup> findGroups() {
    final runs = <(List<int>, bool)>[];
    for (var r = 0; r < rows; r++) {
      var start = 0;
      for (var c = 1; c <= cols; c++) {
        if (c < cols && _same(cell(r, c), cell(r, start))) continue;
        if (c - start >= 3 &&
            board[cell(r, start)]?.colour != null &&
            board[cell(r, start)]!.colour >= 0) {
          runs.add(([for (var k = start; k < c; k++) cell(r, k)], true));
        }
        start = c;
      }
    }
    for (var c = 0; c < cols; c++) {
      var start = 0;
      for (var r = 1; r <= rows; r++) {
        if (r < rows && _same(cell(r, c), cell(start, c))) continue;
        if (r - start >= 3 &&
            board[cell(start, c)]?.colour != null &&
            board[cell(start, c)]!.colour >= 0) {
          runs.add(([for (var k = start; k < r; k++) cell(k, c)], false));
        }
        start = r;
      }
    }
    // Runs that share a cell (an L, a T or a +) are one group.
    final groups = <MatchGroup>[];
    for (final (run, horizontal) in runs) {
      final joined = groups.where((g) => run.any(g.cells.contains)).toList();
      final g = joined.isEmpty ? MatchGroup() : joined.first;
      for (final other in joined.skip(1)) {
        g.cells.addAll(other.cells);
        g.hRuns.addAll(other.hRuns);
        g.vRuns.addAll(other.vRuns);
        groups.remove(other);
      }
      if (joined.isEmpty) groups.add(g);
      g.cells.addAll(run);
      (horizontal ? g.hRuns : g.vRuns).add(run);
      g.colour = board[run.first]!.colour;
    }
    return groups;
  }

  bool adjacent(int a, int b) {
    final dr = (rowOf(a) - rowOf(b)).abs(), dc = (colOf(a) - colOf(b)).abs();
    return dr + dc == 1;
  }

  bool _comboSwap(Sweet a, Sweet b) =>
      a.special == Special.prism ||
      b.special == Special.prism ||
      (a.isSpecial && b.isSpecial);

  /// A swap that would do something: a match, or two specials (or a prism) together.
  bool wouldWork(int a, int b) {
    if (over || !adjacent(a, b) || !slot(a) || !slot(b)) return false;
    final sa = board[a], sb = board[b];
    if (sa == null || sb == null) return false;
    if (_comboSwap(sa, sb)) return true;
    board[a] = sb;
    board[b] = sa;
    final ok = findGroups().isNotEmpty;
    board[a] = sa;
    board[b] = sb;
    return ok;
  }

  /// The first useful swap, scanning from the top left (null: no moves left).
  (int, int)? findMove() {
    for (var i = 0; i < board.length; i++) {
      if (!slot(i) || board[i] == null) continue;
      if (colOf(i) + 1 < cols && wouldWork(i, i + 1)) return (i, i + 1);
      if (rowOf(i) + 1 < rows && wouldWork(i, i + cols)) return (i, i + cols);
    }
    return null;
  }

  /// Every useful swap (for the computer player in tests and for hints).
  List<(int, int)> allMoves() => [
    for (var i = 0; i < board.length; i++)
      if (slot(i) && board[i] != null) ...[
        if (colOf(i) + 1 < cols && wouldWork(i, i + 1)) (i, i + 1),
        if (rowOf(i) + 1 < rows && wouldWork(i, i + cols)) (i, i + cols),
      ],
  ];

  // ─── A move ───────────────────────────────────────────────────────────────

  SwapResult swap(int a, int b) {
    if (!wouldWork(a, b)) return SwapResult.invalid;
    final sa = board[a]!, sb = board[b]!;
    board[a] = sb;
    board[b] = sa;
    movesLeft--;
    // sa now sits in b, sb in a.
    final clear = <int>{};
    final beamR = <int>[], beamC = <int>[];
    final blasts = <(int, int)>[];
    final consumed = <int>{};
    if (_comboSwap(sa, sb)) {
      consumed.addAll([a, b]);
      _combo(a, sb, b, sa, clear, beamR, beamC, blasts, consumed);
    }
    final steps = _resolve(
      swapCells: {a, b},
      clear: clear,
      beamRows: beamR,
      beamCols: beamC,
      blasts: blasts,
      consumed: consumed,
    );
    var bonus = 0;
    if (_goalsMet() && !level.scoreOnly) {
      bonus = movesLeft * perMoveLeft;
      score += bonus;
      won = true;
    } else if (movesLeft <= 0) {
      won = _goalsMet();
      lost = !won;
    }
    if (!over && findMove() == null) steps.add(_shuffle());
    return SwapResult(true, steps, bonus);
  }

  /// Two specials (or a prism) swapped together.
  void _combo(
    int a,
    Sweet atA,
    int b,
    Sweet atB,
    Set<int> clear,
    List<int> beamR,
    List<int> beamC,
    List<(int, int)> blasts,
    Set<int> consumed,
  ) {
    final p = atA.special == Special.prism
        ? (a, atA, b, atB)
        : atB.special == Special.prism
        ? (b, atB, a, atA)
        : null;
    if (p != null) {
      final (pc, _, oc, other) = p;
      clear.addAll([pc, oc]);
      if (other.special == Special.prism) {
        for (var i = 0; i < board.length; i++) {
          if (slot(i) && board[i] != null) clear.add(i);
          if (crate[i] > 0) clear.add(i);
        }
        blasts.add((pc, max(rows, cols)));
        return;
      }
      final colour = other.colour;
      var flip = false;
      for (var i = 0; i < board.length; i++) {
        final s = board[i];
        if (s == null || s.colour != colour || i == oc) continue;
        if (other.isLine) {
          board[i] = Sweet(s.id, colour, flip ? Special.lineV : Special.lineH);
          flip = !flip;
        } else if (other.special == Special.bomb) {
          board[i] = Sweet(s.id, colour, Special.bomb);
        }
        clear.add(i);
      }
      if (!other.isSpecial) consumed.add(oc);
      beamR.add(rowOf(pc)); // a flash through the prism
      return;
    }
    // Two of line / bomb.
    final lines = [atA, atB].where((s) => s.isLine).length;
    final r = rowOf(b), c = colOf(b);
    if (lines == 2) {
      _row(r, clear, beamR);
      _col(c, clear, beamC);
    } else if (lines == 1) {
      for (var d = -1; d <= 1; d++) {
        if (r + d >= 0 && r + d < rows) _row(r + d, clear, beamR);
        if (c + d >= 0 && c + d < cols) _col(c + d, clear, beamC);
      }
    } else {
      _area(b, 2, clear, blasts);
    }
    clear.addAll([a, b]);
  }

  void _row(int r, Set<int> into, List<int> beams) {
    beams.add(r);
    for (var c = 0; c < cols; c++) {
      if (open[cell(r, c)]) into.add(cell(r, c));
    }
  }

  void _col(int c, Set<int> into, List<int> beams) {
    beams.add(c);
    for (var r = 0; r < rows; r++) {
      if (open[cell(r, c)]) into.add(cell(r, c));
    }
  }

  void _area(int centre, int radius, Set<int> into, List<(int, int)> blasts) {
    blasts.add((centre, radius));
    final r0 = rowOf(centre), c0 = colOf(centre);
    for (var r = r0 - radius; r <= r0 + radius; r++) {
      for (var c = c0 - radius; c <= c0 + radius; c++) {
        if (r >= 0 && r < rows && c >= 0 && c < cols && open[cell(r, c)]) {
          into.add(cell(r, c));
        }
      }
    }
  }

  int _commonColour() {
    final count = List.filled(6, 0);
    for (final s in board) {
      if (s != null && s.colour >= 0) count[s.colour]++;
    }
    var best = 0;
    for (var k = 1; k < 6; k++) {
      if (count[k] > count[best]) best = k;
    }
    return best;
  }

  List<CascadeStep> _resolve({
    required Set<int> swapCells,
    required Set<int> clear,
    required List<int> beamRows,
    required List<int> beamCols,
    required List<(int, int)> blasts,
    required Set<int> consumed,
  }) {
    final steps = <CascadeStep>[];
    var chain = 0;
    var first = true;
    while (true) {
      final groups = findGroups();
      if (groups.isEmpty && clear.isEmpty) break;
      chain++;
      final before = List<Sweet?>.of(board);
      final jb = List<int>.of(jelly), cb = List<int>.of(crate);
      final created = <int, Sweet>{};
      final crateHits = <int>{};
      var points = 0;
      for (final g in groups) {
        clear.addAll(g.cells);
        final long = g.longest;
        final special = long >= 5
            ? Special.prism
            : g.hRuns.isNotEmpty && g.vRuns.isNotEmpty
            ? Special.bomb
            : long == 4
            ? (g.hRuns.isNotEmpty ? Special.lineH : Special.lineV)
            : Special.none;
        if (special != Special.none) {
          final mine = first
              ? g.cells.where(swapCells.contains)
              : const <int>[];
          int place;
          if (mine.isNotEmpty) {
            place = mine.first;
          } else if (special == Special.bomb) {
            place = g.hRuns
                .expand((r) => r)
                .firstWhere((i) => g.vRuns.any((v) => v.contains(i)));
          } else {
            final run = [
              ...g.hRuns,
              ...g.vRuns,
            ].firstWhere((r) => r.length == long);
            place = run[run.length ~/ 2];
          }
          created[place] = _new(
            special == Special.prism ? -1 : g.colour,
            special,
          );
          points += madeBonus[special]!;
        }
        for (final i in g.cells) {
          for (final nb in _neighbours(i)) {
            if (crate[nb] > 0) crateHits.add(nb);
          }
        }
      }
      // Specials caught in the clear go off, and may set off others.
      final queue = [
        for (final i in clear)
          if (board[i]?.isSpecial == true && !consumed.contains(i)) i,
      ];
      final fired = <int>{...consumed};
      while (queue.isNotEmpty) {
        final i = queue.removeLast();
        if (!fired.add(i)) continue;
        final s = board[i]!;
        final hit = <int>{};
        switch (s.special) {
          case Special.lineH:
            _row(rowOf(i), hit, beamRows);
          case Special.lineV:
            _col(colOf(i), hit, beamCols);
          case Special.bomb:
            _area(i, 1, hit, blasts);
          case Special.prism:
            final k = _commonColour();
            for (var j = 0; j < board.length; j++) {
              if (board[j]?.colour == k) hit.add(j);
            }
            beamRows.add(rowOf(i));
          case Special.none:
            break;
        }
        for (final j in hit) {
          if (crate[j] > 0) {
            crateHits.add(j);
            continue;
          }
          if (board[j] == null) continue;
          if (clear.add(j) && board[j]!.isSpecial && !fired.contains(j)) {
            queue.add(j);
          }
        }
      }
      // Crates in the clear (a double prism) are hit too.
      for (final i in clear) {
        if (crate[i] > 0) crateHits.add(i);
      }
      final cleared = <Cleared>[];
      for (final i in clear) {
        final s = board[i];
        if (s == null) continue;
        cleared.add(Cleared(i, s));
        if (s.colour >= 0) collected[s.colour]++;
        if (jelly[i] > 0) {
          jelly[i]--;
          points += perSweet;
        }
        points += perSweet;
        board[i] = null;
      }
      for (final i in crateHits) {
        crate[i]--;
        points += perCrate;
      }
      created.forEach((i, s) => board[i] = s);
      points *= chain;
      score += points;
      final focus = cleared.isEmpty
          ? (crateHits.isEmpty ? 0 : crateHits.first)
          : cleared[cleared.length ~/ 2].cell;
      final fall = _gravity();
      steps.add(
        CascadeStep(
          chain: chain,
          before: before,
          after: List<Sweet?>.of(board),
          jellyBefore: jb,
          jellyAfter: List<int>.of(jelly),
          crateBefore: cb,
          crateAfter: List<int>.of(crate),
          cleared: cleared,
          created: created,
          fallFrom: fall,
          beamRows: List.of(beamRows),
          beamCols: List.of(beamCols),
          blasts: List.of(blasts),
          points: points,
          focus: focus,
        ),
      );
      clear.clear();
      beamRows.clear();
      beamCols.clear();
      blasts.clear();
      consumed.clear();
      first = false;
      if (chain > 60) break; // never loops forever
    }
    return steps;
  }

  Iterable<int> _neighbours(int i) sync* {
    final r = rowOf(i), c = colOf(i);
    if (r > 0) yield i - cols;
    if (r < rows - 1) yield i + cols;
    if (c > 0) yield i - 1;
    if (c < cols - 1) yield i + 1;
  }

  /// Sweets fall down their column (through holes and crates) and new ones drop in.
  Map<int, (double, double)> _gravity() {
    final from = <int, (double, double)>{};
    for (var c = 0; c < cols; c++) {
      final slots = [
        for (var r = rows - 1; r >= 0; r--)
          if (slot(cell(r, c))) cell(r, c),
      ];
      final sweets = [
        for (final i in slots)
          if (board[i] != null) (i, board[i]!),
      ];
      final spawn = slots.length - sweets.length;
      for (var k = 0; k < slots.length; k++) {
        final to = slots[k];
        if (k < sweets.length) {
          final (was, s) = sweets[k];
          board[to] = s;
          if (was != to) from[s.id] = (rowOf(was).toDouble(), c.toDouble());
        } else {
          final s = _new(rng.nextInt(level.colours));
          board[to] = s;
          final j = k - sweets.length; // 0 = the lowest new one
          from[s.id] = ((-spawn + j).toDouble(), c.toDouble());
        }
      }
    }
    return from;
  }

  /// No moves left: mixes the sweets until there is a move and no ready-made match.
  CascadeStep _shuffle() {
    final before = List<Sweet?>.of(board);
    final cells = [
      for (var i = 0; i < board.length; i++)
        if (slot(i) && board[i] != null) i,
    ];
    final where = {for (final i in cells) board[i]!.id: i};
    for (var tries = 0; tries < 300; tries++) {
      final pieces = [for (final i in cells) board[i]!]..shuffle(rng);
      for (var k = 0; k < cells.length; k++) {
        board[cells[k]] = pieces[k];
      }
      if (tries > 100) {
        // Recolour plain sweets when mixing alone cannot help (a tiny board).
        for (final i in cells) {
          final s = board[i]!;
          if (!s.isSpecial) board[i] = Sweet(s.id, rng.nextInt(level.colours));
        }
      }
      if (findGroups().isEmpty && findMove() != null) break;
    }
    final from = <int, (double, double)>{
      for (final i in cells)
        board[i]!.id: (
          rowOf(where[board[i]!.id]!).toDouble(),
          colOf(where[board[i]!.id]!).toDouble(),
        ),
    };
    return CascadeStep(
      chain: 0,
      before: before,
      after: List<Sweet?>.of(board),
      jellyBefore: List.of(jelly),
      jellyAfter: List.of(jelly),
      crateBefore: List.of(crate),
      crateAfter: List.of(crate),
      cleared: const [],
      created: const {},
      fallFrom: from,
      beamRows: const [],
      beamCols: const [],
      blasts: const [],
      points: 0,
      focus: cells.isEmpty ? 0 : cells[cells.length ~/ 2],
      shuffle: true,
    );
  }

  /// Tests: forces a shuffle now.
  CascadeStep shuffleNow() => _shuffle();

  // ─── Goals ────────────────────────────────────────────────────────────────

  int jellyLeft() => jelly.where((j) => j > 0).length;
  int cratesLeft() => crate.where((c) => c > 0).length;

  /// How much of a goal is still to do (0 = done).
  int remaining(Goal g) => switch (g.kind) {
    GoalKind.score => max(0, g.target - score),
    GoalKind.collect => max(0, g.target - collected[g.colour]),
    GoalKind.jelly => jellyLeft(),
    GoalKind.crates => cratesLeft(),
  };

  /// The size of a goal, for its progress bar.
  int total(Goal g) => switch (g.kind) {
    GoalKind.score || GoalKind.collect => g.target,
    GoalKind.jelly => jellyTotal,
    GoalKind.crates => crateTotal,
  };

  bool _goalsMet() => level.goals.every((g) => remaining(g) == 0);
  bool get goalsMet => _goalsMet();

  int get stars => level.starsFor(score, won: won);
}
