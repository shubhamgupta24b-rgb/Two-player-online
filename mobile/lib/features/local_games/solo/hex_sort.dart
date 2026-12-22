import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/records/level_progress.dart';
import '../../../core/ui/components.dart';
import '../ring_sort/ring_sort_logic.dart';
import '../shell/local_game_shell.dart' show PauseButton;
import '../shell/local_game_logic.dart';
import '../../../core/ads/rewarded_hint.dart';

const _ballColors = [
  Color(0xFFFF4D6D),
  Color(0xFF3A86FF),
  Color(0xFF2EC4B6),
  Color(0xFFFFBE0B),
  Color(0xFF9B5DE5),
  Color(0xFFFF8C42),
  Color(0xFF00BBF9),
  Color(0xFFF15BB5),
  Color(0xFF8D6346),
  Color(0xFF80ED99),
  Color(0xFF4B5563), // slate
  Color(0xFF14532D), // hunter green
];

/// 50 hand-scaled puzzles per difficulty. Each one is mixed from a solved board by
/// legal pours only, so every level is solvable. Colour counts and scramble length
/// rise with the tier and level number.
const hexLevelsEach = 50;

/// Spare empty buffer tubes kept on every difficulty (including Hard).
const hexEmptyTubes = 2;

/// Colours on a campaign puzzle: Easy 5–7, Medium 7–9, Hard 10–12.
int hexColorsFor(int difficulty, int level) {
  final lv = level.clamp(1, hexLevelsEach);
  return switch (difficulty) {
    0 => 5 + (lv - 1) ~/ 17, // 1–17: 5, 18–34: 6, 35–50: 7
    1 => 7 + (lv - 1) ~/ 17, // 1–17: 7, 18–34: 8, 35–50: 9
    _ => 10 + (lv - 1) ~/ 17, // 1–17: 10, 18–34: 11, 35–50: 12
  };
}

int hexMaxRun(List<int> tube) {
  if (tube.isEmpty) return 0;
  var best = 1, cur = 1;
  for (var i = 1; i < tube.length; i++) {
    if (tube[i] == tube[i - 1]) {
      cur++;
      best = max(best, cur);
    } else {
      cur = 1;
    }
  }
  return best;
}

bool hexTubeComplete(List<int> tube) =>
    tube.length == 4 && tube.every((b) => b == tube.first);

/// No finished tubes and no 3-in-a-row of the same colour (top, bottom, or middle).
bool hexWellMixed(List<List<int>> tubes) {
  if (tubes.every((t) => t.isEmpty || hexTubeComplete(t))) return false;
  for (final t in tubes) {
    if (hexTubeComplete(t)) return false;
    if (hexMaxRun(t) >= 3) return false;
  }
  return true;
}

/// Deal [colors] × 4 balls plus [hexEmptyTubes] empty buffers, then mix by
/// *backward* pours from a solved board.
///
/// A backward pour is the inverse of a legal player pour: a prefix of the top
/// run may land on a different colour, but taking a whole top run is only
/// allowed when it empties the source (otherwise the inverse would have been an
/// illegal pour onto a different colour). Every puzzle is therefore solvable.
List<List<int>> mixBallTubes(int colors, Random rng, {int pours = 80}) {
  final tubes = <List<int>>[
    for (var c = 0; c < colors; c++) [c, c, c, c],
    for (var i = 0; i < hexEmptyTubes; i++) <int>[],
  ];

  int topRun(List<int> t) {
    if (t.isEmpty) return 0;
    var n = 1;
    while (n < t.length && t[t.length - 1 - n] == t.last) {
      n++;
    }
    return n;
  }

  /// How many balls may move from [from] to [to] as a backward (un-pour) step.
  int backwardCount(int from, int to) {
    if (from == to) return 0;
    final a = tubes[from], b = tubes[to];
    if (a.isEmpty || b.length >= 4) return 0;
    final run = topRun(a);
    var maxK = min(run, 4 - b.length);
    // Can't take the whole run if a different colour sits below — that would
    // not invert a legal forward pour.
    if (maxK == run && a.length != run) maxK = run - 1;
    return max(0, maxK);
  }

  void apply(int from, int to, int k) {
    for (var i = 0; i < k; i++) {
      tubes[to].add(tubes[from].removeLast());
    }
  }

  // Moving a whole uniform tube onto an empty one changes nothing useful.
  bool isNoOp(int from, int to, int k) {
    final a = tubes[from], b = tubes[to];
    return b.isEmpty && k == a.length && a.every((c) => c == a.first);
  }

  bool buriedLong(List<int> t) =>
      hexMaxRun(t) >= 3 && topRun(t) < hexMaxRun(t);

  /// Stacking a new colour on a run of 3+ can't be undone by a backward pour.
  bool wouldBury(int from, int to, int k) {
    apply(from, to, k);
    final bad = buriedLong(tubes[from]) || buriedLong(tubes[to]);
    apply(to, from, k);
    return bad;
  }

  void scramble(int steps) {
    for (var s = 0; s < steps; s++) {
      final opts = <(int, int, int, int)>[];
      for (var f = 0; f < tubes.length; f++) {
        for (var t = 0; t < tubes.length; t++) {
          final n = backwardCount(f, t);
          if (n == 0) continue;
          for (var k = 1; k <= n; k++) {
            if (isNoOp(f, t, k)) continue;
            if (wouldBury(f, t, k)) continue;
            final src = tubes[f];
            final dst = tubes[t];
            var w = 4;
            if (dst.isNotEmpty && dst.last != src.last) w += 8;
            if (hexTubeComplete(src)) w += 6;
            if (k == 1) w += 4;
            if (k >= 3) w -= 8;
            final destRun = dst.isEmpty || dst.last != src.last ? k : topRun(dst) + k;
            if (destRun >= 3) w -= 10;
            final srcLeft = src.length - k;
            if (srcLeft >= 3 &&
                src.sublist(0, srcLeft).every((b) => b == src[0])) {
              w -= 5;
            }
            if (w < 1) w = 1;
            opts.add((f, t, k, w));
          }
        }
      }
      if (opts.isEmpty) break;
      var total = 0;
      for (final o in opts) {
        total += o.$4;
      }
      var pick = rng.nextInt(total);
      late (int, int, int, int) chosen;
      for (final o in opts) {
        pick -= o.$4;
        if (pick < 0) {
          chosen = o;
          break;
        }
      }
      apply(chosen.$1, chosen.$2, chosen.$3);
    }
  }

  scramble(pours);

  bool destRunOk(int from, int to, int k) {
    if (backwardCount(from, to) < k || wouldBury(from, to, k)) return false;
    final src = tubes[from], dst = tubes[to];
    final destRun =
        dst.isEmpty || dst.last != src.last ? k : topRun(dst) + k;
    return destRun < 3;
  }

  /// Peel long runs and finished tubes with safe backward pours.
  /// Buried 3-runs (e.g. [0,0,0,5]) are exposed by first parking the cap.
  void peel(int steps) {
    for (var i = 0; i < steps && !hexWellMixed(tubes); i++) {
      var from = -1;
      var kind = 0; // 2 = exposed long run, 1 = buried long run, 3 = complete
      for (var f = 0; f < tubes.length; f++) {
        final t = tubes[f];
        if (t.isEmpty) continue;
        if (topRun(t) >= 3) {
          from = f;
          kind = 2;
          break;
        }
        if (hexTubeComplete(t)) {
          if (kind < 3) {
            from = f;
            kind = 3;
          }
        } else if (hexMaxRun(t) >= 3 && kind < 1) {
          from = f;
          kind = 1;
        }
      }
      if (from < 0) break;

      final n = [
        for (var t = 0; t < tubes.length; t++)
          if (backwardCount(from, t) > 0 && !isNoOp(from, t, 1)) t
      ];
      if (n.isEmpty) break;

      (int, int)? pick; // to, k
      for (final t in n) {
        final maxK = backwardCount(from, t);
        final want = kind == 3 ? min(2, maxK) : 1;
        if (want <= maxK && destRunOk(from, t, want)) {
          pick = (t, want);
          if (tubes[t].isEmpty || tubes[t].last != tubes[from].last) break;
        } else if (pick == null && destRunOk(from, t, 1)) {
          pick = (t, 1);
        }
      }
      pick ??= (n[rng.nextInt(n.length)], 1);
      final maxK = backwardCount(from, pick.$1);
      apply(from, pick.$1, min(pick.$2, max(1, maxK)));
    }
  }

  peel(80);

  if (tubes.every((t) => t.isEmpty || hexTubeComplete(t))) {
    final src = tubes.indexWhere((t) => t.length == 4);
    final dst = tubes.indexWhere((t) => t.isEmpty);
    if (src >= 0 && dst >= 0 && backwardCount(src, dst) >= 1) {
      apply(src, dst, 1);
    }
  }

  return [for (final t in tubes) List<int>.of(t)];
}

class HexPuzzle {
  final int colors;
  final List<List<int>> tubes;
  const HexPuzzle(this.colors, this.tubes);
  bool get solved => tubes.every(
    (t) => t.isEmpty || (t.length == 4 && t.every((b) => b == t.first)),
  );
}

int hexPourCount(List<List<int>> tubes, int from, int to) {
  if (from == to) return 0;
  final a = tubes[from], b = tubes[to];
  if (a.isEmpty || b.length >= 4) return 0;
  if (b.isNotEmpty && b.last != a.last) return 0;
  var run = 1;
  while (run < a.length && a[a.length - 1 - run] == a.last) {
    run++;
  }
  return min(run, 4 - b.length);
}

/// [difficulty] 0 easy, 1 medium, 2 hard. [level] is 1–50.
/// Always produced by backward pours from a solved board, so every puzzle is solvable.
HexPuzzle hexPuzzle(int difficulty, int level) {
  final lv = level.clamp(1, hexLevelsEach);
  final colors = hexColorsFor(difficulty, lv);
  final pours = switch (difficulty) {
    0 => 28 + lv * 2,
    1 => 52 + lv * 3,
    _ => 88 + lv * 4,
  };
  for (var attempt = 0; attempt < 48; attempt++) {
    final rng = Random(difficulty * 10007 + lv * 97 + attempt * 13);
    final tubes = mixBallTubes(colors, rng, pours: pours + attempt * 4);
    if (hexWellMixed(tubes)) return HexPuzzle(colors, tubes);
  }
  // Still generated by legal pours (solvable); quality retries exhausted.
  final tubes = mixBallTubes(
    colors,
    Random(difficulty * 10007 + lv * 97 + 991),
    pours: pours + 80,
  );
  return HexPuzzle(colors, tubes);
}

class HexSortScreen extends StatefulWidget {
  final void Function(List<int> scores) onFinished;
  const HexSortScreen({super.key, required this.onFinished});
  @override
  State<HexSortScreen> createState() => _HexSortScreenState();
}

class _HexSortScreenState extends State<HexSortScreen> {
  static const _names = ['Easy', 'Medium', 'Hard'];
  int difficulty = 0;
  int? level;
  int unlocked = 1;
  HexPuzzle? puzzle;
  int? selected;
  int moves = 0;
  /// A level was solved on this visit (the Exit score also counts earlier visits).
  bool clearedThisVisit = false;
  final List<List<List<int>>> _history = [];
  String? hint;
  final hintGate = HintGate();

  String get _key => 'ball_sort_${_names[difficulty].toLowerCase()}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final n = await LevelProgress.unlocked(_key);
    if (mounted) setState(() => unlocked = n.clamp(1, hexLevelsEach));
  }

  void _open(int lv) {
    if (lv > unlocked) return;
    setState(() {
      level = lv;
      puzzle = hexPuzzle(difficulty, lv);
      selected = null;
      moves = 0;
      hint = null;
      hintGate.startRound();
      _history.clear();
    });
  }

  void _tap(int tube) {
    final p = puzzle;
    if (p == null || p.solved) return;
    final s = selected;
    if (s == null) {
      if (p.tubes[tube].isNotEmpty) setState(() => selected = tube);
      return;
    }
    if (s == tube) {
      setState(() => selected = null);
      return;
    }
    final n = hexPourCount(p.tubes, s, tube);
    if (n == 0) {
      setState(() => selected = p.tubes[tube].isNotEmpty ? tube : null);
      HapticFeedback.heavyImpact().ignore();
      return;
    }
    setState(() {
      _history.add([for (final t in p.tubes) List<int>.of(t)]);
      for (var i = 0; i < n; i++) {
        p.tubes[tube].add(p.tubes[s].removeLast());
      }
      moves++;
      selected = null;
      hint = null;
    });
    HapticFeedback.selectionClick().ignore();
    if (p.solved) {
      clearedThisVisit = true;
      LevelProgress.unlock(_key, min(hexLevelsEach, (level ?? 1) + 1)).then((
        n,
      ) {
        if (mounted) setState(() => unlocked = n);
      });
    }
  }

  void _undo() {
    if (_history.isEmpty || puzzle == null) return;
    setState(() {
      puzzle = HexPuzzle(puzzle!.colors, _history.removeLast());
      moves = max(0, moves - 1);
      selected = null;
    });
  }

  void _restart() {
    if (level == null) return;
    setState(() {
      puzzle = hexPuzzle(difficulty, level!);
      _history.clear();
      moves = 0;
      selected = null;
      hint = null;
    });
  }

  void _hint() {
    final p = puzzle;
    if (p == null || p.solved) return;
    final plan = solveRings([
      for (final t in p.tubes) List<int>.of(t),
    ], limit: 8000);
    setState(
      () => hint = plan == null || plan.isEmpty
          ? 'No short hint for this one'
          : 'Try tube ${plan.first.$1 + 1} → ${plan.first.$2 + 1}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = puzzle;
    if (p == null || level == null) return _picker();
    final solvedCount = max(0, unlocked - 1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        children: [
          _SortHud(
            leading: const PauseButton(),
            difficulty: _names[difficulty],
            level: level!,
            total: hexLevelsEach,
            moves: moves,
            solved: solvedCount,
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                hint!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFFFD23F),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Expanded(
            child: _TubeBoard(tubes: p.tubes, selected: selected, onTap: _tap),
          ),
          const SizedBox(height: 10),
          if (p.solved)
            Row(
              children: [
                Expanded(
                  child: KitButton(
                    'Levels',
                    style: KitButtonStyle.soft,
                    height: 56,
                    onPressed: () => setState(() => puzzle = null),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: KitButton(
                    'Retry',
                    style: KitButtonStyle.soft,
                    height: 56,
                    onPressed: _restart,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GoldButton(
                    'Next',
                    height: 56,
                    onPressed: level! >= hexLevelsEach
                        ? null
                        : () => _open(level! + 1),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: KitButton(
                    'Undo',
                    icon: GameIcons.undo,
                    style: KitButtonStyle.soft,
                    height: 56,
                    onPressed: _undo,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: KitButton(
                    'Restart',
                    icon: GameIcons.restart,
                    style: KitButtonStyle.soft,
                    height: 56,
                    onPressed: _restart,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: KitButton(
                    'Hint',
                    icon: GameIcons.help,
                    style: KitButtonStyle.soft,
                    height: 56,
                    onPressed: () => requestRewardedHint(
                      context: context,
                      gate: hintGate,
                      onHint: _hint,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _picker() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(alignment: Alignment.centerLeft, child: PauseButton()),
          const SizedBox(height: 10),
          const Text(
            'Ball Sort',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: Fonts.display,
              color: Color(0xFFF3EFE6),
              fontSize: 28,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Unlocked $unlocked of $hexLevelsEach',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFFD9D2C5),
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: KitButton(
                      _names[i],
                      style: difficulty == i
                          ? KitButtonStyle.soft
                          : KitButtonStyle.outline,
                      height: 56,
                      onPressed: () {
                        setState(() => difficulty = i);
                        _load();
                      },
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: hexLevelsEach,
              itemBuilder: (_, i) {
                final lv = i + 1;
                final open = lv <= unlocked;
                return Material(
                  color: open
                      ? const Color(0xFF3A3632)
                      : const Color(0xFF2C2A27),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: open ? () => _open(lv) : null,
                    borderRadius: BorderRadius.circular(12),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: open
                              ? const Color(0xFFFFD23F)
                              : const Color(0x33D9D2C5),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          open ? '$lv' : '•',
                          style: TextStyle(
                            fontFamily: Fonts.display,
                            color: open
                                ? const Color(0xFFF3EFE6)
                                : const Color(0x66D9D2C5),
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          GoldButton(
            'Exit',
            height: 56,
            onPressed: () {
              SoloGoal.reached = clearedThisVisit;
              widget.onFinished([max(0, unlocked - 1)]);
            },
          ),
        ],
      ),
    );
  }
}

class _SortHud extends StatelessWidget {
  final Widget leading;
  final String difficulty;
  final int level, total, moves, solved;
  const _SortHud({
    required this.leading,
    required this.difficulty,
    required this.level,
    required this.total,
    required this.moves,
    required this.solved,
  });

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value, {int flex = 1}) => Expanded(
          flex: flex,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: Fonts.body,
                  fontSize: 10,
                  letterSpacing: 0.7,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFD9D2C5),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 18,
                    height: 1.1,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF3EFE6),
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 8, 10, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2A27),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x40D9D2C5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(children: [
        leading,
        const SizedBox(width: 6),
        stat('LEVEL', '$difficulty $level/$total', flex: 3),
        _vDiv(),
        stat('MOVES', '$moves'),
        _vDiv(),
        stat('SOLVED', '$solved'),
      ]),
    );
  }

  static Widget _vDiv() => Container(
        width: 1,
        height: 28,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        color: const Color(0x33F3EFE6),
      );
}

class _TubeBoard extends StatelessWidget {
  final List<List<int>> tubes;
  final int? selected;
  final void Function(int) onTap;
  const _TubeBoard({
    required this.tubes,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final n = tubes.length;
        final rows = n <= 6 ? 1 : 2;
        final per = rows == 1 ? n : (n / 2).ceil();
        final gap = n >= 13 ? 6.0 : (n >= 10 ? 8.0 : 10.0);
        final run = n >= 13 ? 12.0 : 16.0;
        var w = min((c.maxWidth - gap * (per - 1)) / per, 78.0);
        final maxH = c.maxHeight / (rows == 2 ? 2.08 : 1.0) - 4;
        if (maxH > 0 && w * 2.9 > maxH) w = maxH / 2.9;
        final h = min(maxH, w * 2.9);
        return Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: gap,
            runSpacing: run,
            children: [
              for (var i = 0; i < n; i++)
                Semantics(
                  button: true,
                  label: 'Tube ${i + 1}',
                  child: GestureDetector(
                    onTap: () => onTap(i),
                    child: CustomPaint(
                      painter: _TubePainter(
                        tubes[i],
                        selected == i,
                        selected != i &&
                            tubes[i].length == 4 &&
                            tubes[i].every((b) => b == tubes[i].first),
                      ),
                      size: Size(w, h),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A rounded-bottom glass test tube with stacked 3D balls.
class _TubePainter extends CustomPainter {
  final List<int> balls;
  final bool picked, done;
  _TubePainter(this.balls, this.picked, this.done);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    // Room above the lip for a lifted selected ball.
    final lift = w * 0.62;
    final bodyTop = lift;
    final bodyBot = h - w * 0.08;
    final innerW = w * 0.70;
    final lipW = w * 0.88;
    final rBottom = innerW / 2;
    final ballR = innerW * 0.40;

    Path tubePath() {
      final left = cx - innerW / 2;
      final right = cx + innerW / 2;
      final path = Path();
      // Flared lip, straight sides, rounded bottom.
      path.moveTo(cx - lipW / 2, bodyTop);
      path.quadraticBezierTo(
          cx - innerW / 2, bodyTop + w * 0.10, left, bodyTop + w * 0.16);
      path.lineTo(left, bodyBot - rBottom);
      path.arcToPoint(
        Offset(right, bodyBot - rBottom),
        radius: Radius.circular(rBottom),
        clockwise: false,
      );
      path.lineTo(right, bodyTop + w * 0.16);
      path.quadraticBezierTo(
          cx + innerW / 2, bodyTop + w * 0.10, cx + lipW / 2, bodyTop);
      path.close();
      return path;
    }

    final tube = tubePath();

    // Selection / completed glow behind the glass.
    if (picked || done) {
      canvas.drawPath(
        tube,
        Paint()
          ..color = (done ? const Color(0xFF2ECC71) : const Color(0xFFFFD23F))
              .withValues(alpha: 0.45)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.10),
      );
    }

    // Soft contact shadow on the rack.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, bodyBot + w * 0.04),
        width: innerW * 0.95,
        height: w * 0.12,
      ),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.05),
    );

    // Warm glass fill (no blue chrome).
    canvas.drawPath(
      tube,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x55F3EFE6),
            Color(0x22D9D2C5),
            Color(0x332C2A27),
          ],
        ).createShader(Rect.fromLTWH(0, bodyTop, w, bodyBot - bodyTop)),
    );

    // Inner tint well.
    final well = Rect.fromLTRB(
      cx - innerW / 2 + 1.5,
      bodyTop + w * 0.18,
      cx + innerW / 2 - 1.5,
      bodyBot - 2,
    );
    canvas.save();
    canvas.clipPath(tube);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        well,
        bottomLeft: Radius.circular(rBottom - 1),
        bottomRight: Radius.circular(rBottom - 1),
      ),
      Paint()..color = const Color(0x14000000),
    );
    canvas.restore();

    // Balls, bottom to top. The selected top ball lifts above the lip.
    final seat0 = bodyBot - rBottom * 0.15 - ballR;
    for (var i = 0; i < balls.length; i++) {
      final isTop = i == balls.length - 1;
      final lifted = picked && isTop;
      final y = lifted
          ? bodyTop - ballR * 0.15
          : seat0 - i * (ballR * 2 + w * 0.03);
      _ball(canvas, Offset(cx, y), ballR, balls[i],
          shadow: !lifted, hover: lifted);
    }

    // Glass stroke and flared lip.
    canvas.drawPath(
      tube,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = picked || done ? 2.4 : 1.6
        ..color = done
            ? const Color(0xFFFFD23F)
            : (picked ? const Color(0xFFFFE07A) : const Color(0xAAF3EFE6)),
    );
    // Lip highlight ring.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, bodyTop + 1),
        width: lipW,
        height: w * 0.16,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.7),
    );

    // Vertical specular on the left wall.
    final highlight = Path()
      ..moveTo(cx - innerW / 2 + w * 0.10, bodyTop + w * 0.22)
      ..lineTo(cx - innerW / 2 + w * 0.16, bodyBot - rBottom * 0.6)
      ..lineTo(cx - innerW / 2 + w * 0.22, bodyBot - rBottom * 0.6)
      ..lineTo(cx - innerW / 2 + w * 0.16, bodyTop + w * 0.22)
      ..close();
    canvas.drawPath(
      highlight,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.05),
          ],
        ).createShader(Rect.fromLTWH(0, bodyTop, w, bodyBot - bodyTop)),
    );

    if (done) {
      // Gold cork in the mouth.
      final cork = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, bodyTop - w * 0.02),
          width: innerW * 0.72,
          height: w * 0.22,
        ),
        Radius.circular(w * 0.08),
      );
      canvas.drawRRect(
        cork,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFE07A), Color(0xFFD69200)],
          ).createShader(cork.outerRect),
      );
      canvas.drawRRect(
        cork,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFFFD23F),
      );
      // Tiny check.
      final ck = Path()
        ..moveTo(cx - w * 0.10, bodyTop - w * 0.02)
        ..lineTo(cx - w * 0.02, bodyTop + w * 0.05)
        ..lineTo(cx + w * 0.12, bodyTop - w * 0.08);
      canvas.drawPath(
        ck,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF2A1A08),
      );
    }
  }

  void _ball(Canvas canvas, Offset at, double r, int colour,
      {required bool shadow, required bool hover}) {
    final col = _ballColors[colour % _ballColors.length];
    if (shadow || hover) {
      canvas.drawOval(
        Rect.fromCenter(
          center: at + Offset(0, r * (hover ? 0.85 : 0.72)),
          width: r * (hover ? 1.4 : 1.7),
          height: r * (hover ? 0.35 : 0.45),
        ),
        Paint()
          ..color = Colors.black.withValues(alpha: hover ? 0.28 : 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.18),
      );
    }
    canvas.drawCircle(
      at,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.05,
          colors: [
            Color.lerp(col, Colors.white, 0.55)!,
            col,
            Color.lerp(col, const Color(0xFF1C1914), 0.35)!,
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromCircle(center: at, radius: r)),
    );
    // Warm rim bounce.
    canvas.drawCircle(
      at,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.08
        ..color = Color.lerp(col, const Color(0xFFFFE07A), 0.25)!
            .withValues(alpha: 0.55),
    );
    // Specular.
    canvas.drawOval(
      Rect.fromCenter(
        center: at + Offset(-r * 0.28, -r * 0.32),
        width: r * 0.42,
        height: r * 0.28,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
    // Colour-blind emblem (tiny, high-contrast mark).
    _emblem(canvas, at, r, colour);
  }

  void _emblem(Canvas canvas, Offset at, double r, int colour) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.2, r * 0.12)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (colour) {
      case 0: // none: solid red is already distinct
        break;
      case 1:
        canvas.drawArc(Rect.fromCircle(center: at, radius: r * 0.32), -0.2, 2.4,
            false, p);
      case 2:
        canvas.drawLine(at + Offset(-r * 0.22, 0), at + Offset(r * 0.22, 0), p);
        canvas.drawLine(at + Offset(0, -r * 0.22), at + Offset(0, r * 0.22), p);
      case 3:
        final tri = Path()
          ..moveTo(at.dx, at.dy - r * 0.26)
          ..lineTo(at.dx + r * 0.24, at.dy + r * 0.18)
          ..lineTo(at.dx - r * 0.24, at.dy + r * 0.18)
          ..close();
        canvas.drawPath(tri, p);
      case 4:
        canvas.drawRect(
          Rect.fromCenter(center: at, width: r * 0.36, height: r * 0.36),
          p,
        );
      case 5:
        canvas.drawLine(
            at + Offset(-r * 0.2, -r * 0.16), at + Offset(r * 0.2, r * 0.16), p);
        canvas.drawLine(
            at + Offset(r * 0.2, -r * 0.16), at + Offset(-r * 0.2, r * 0.16), p);
      case 6:
        canvas.drawCircle(at, r * 0.22, p);
      case 7:
        canvas.drawLine(at + Offset(-r * 0.24, r * 0.16),
            at + Offset(0, -r * 0.22), p);
        canvas.drawLine(at + Offset(0, -r * 0.22),
            at + Offset(r * 0.24, r * 0.16), p);
      case 8:
        for (final dy in [-0.16, 0.0, 0.16]) {
          canvas.drawLine(
              at + Offset(-r * 0.2, r * dy), at + Offset(r * 0.2, r * dy), p);
        }
      case 10:
        final dia = Path()
          ..moveTo(at.dx, at.dy - r * 0.26)
          ..lineTo(at.dx + r * 0.20, at.dy)
          ..lineTo(at.dx, at.dy + r * 0.26)
          ..lineTo(at.dx - r * 0.20, at.dy)
          ..close();
        canvas.drawPath(dia, p);
      case 11:
        canvas.drawCircle(at + Offset(-r * 0.16, 0), r * 0.11, p);
        canvas.drawCircle(at + Offset(r * 0.16, 0), r * 0.11, p);
      default:
        final fill = Paint()..color = Colors.white.withValues(alpha: 0.7);
        for (final o in [
          Offset(0, -r * 0.18),
          Offset(r * 0.16, r * 0.12),
          Offset(-r * 0.16, r * 0.12),
        ]) {
          canvas.drawCircle(at + o, r * 0.07, fill);
        }
    }
  }

  @override
  bool shouldRepaint(_TubePainter old) =>
      old.balls != balls || old.picked != picked || old.done != done;
}
