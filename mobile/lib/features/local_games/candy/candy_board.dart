// Sweet Swap: the animated board. It draws everything on one canvas (cells, jelly, sweets,
// crates, beams, particles, floating points), turns swipes and tap-tap into swaps, and
// plays each move's [CascadeStep]s: swap, pop, fall, then the next wave.
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/ui/components.dart' show haptic, HapticWeight;
import 'candy_logic.dart';

/// Berry, orange, lemon, mint, blueberry, grape.
const sweetColours = [
  Color(0xFFE8334A),
  Color(0xFFFF8A1F),
  Color(0xFFFFCF2E),
  Color(0xFF2FC46B),
  Color(0xFF2E8BFF),
  Color(0xFF9B4DFF),
];
const sweetNames = ['Berry', 'Orange', 'Lemon', 'Mint', 'Blueberry', 'Grape'];

/// Timings (ms).
const swapMs = 150.0, popMs = 210.0, shuffleMs = 420.0;
double fallMs(double rows) => (130 + 55 * rows).clamp(130, 460).toDouble();

enum _Phase { idle, swap, back, pop, fall }

class _Particle {
  final Offset at, v;
  final Color colour;
  final double born, life, size;
  const _Particle(
    this.at,
    this.v,
    this.colour,
    this.born,
    this.life,
    this.size,
  );
}

class _Floater {
  final Offset at;
  final String text;
  final double born, size;
  final Color colour;
  const _Floater(this.at, this.text, this.born, this.size, this.colour);
}

class _Beam {
  final bool row;
  final int index;
  final double born;
  const _Beam(this.row, this.index, this.born);
}

class _Ring {
  final int cell, radius;
  final double born;
  const _Ring(this.cell, this.radius, this.born);
}

class SweetBoard extends StatefulWidget {
  final SweetGame game;
  final ValueListenable<bool>? paused;

  /// The score as the animation reaches it (the HUD counts up with the waves).
  final ValueNotifier<int> shownScore;

  /// Called when a move has finished animating (check for the end of the level).
  final VoidCallback onSettled;

  /// Called whenever the game changed (moves, goals).
  final VoidCallback onMove;
  final double hintAfterMs;
  const SweetBoard({
    super.key,
    required this.game,
    required this.shownScore,
    required this.onSettled,
    required this.onMove,
    this.paused,
    this.hintAfterMs = 5000,
  });

  @override
  State<SweetBoard> createState() => SweetBoardState();
}

class SweetBoardState extends State<SweetBoard>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _repaint = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  double clock = 0;

  SweetGame get g => widget.game;
  late List<Sweet?> shown = List.of(g.board);
  late List<int> shownJelly = List.of(g.jelly), shownCrate = List.of(g.crate);

  _Phase _phase = _Phase.idle;
  double _phaseStart = 0, _phaseLen = 0;
  int _swapA = 0, _swapB = 0;
  SwapResult? _result;
  int _stepIndex = 0;
  int? selected;
  (int, int)? hint;
  double _idleSince = 0;
  double _shakeStart = -1e9, _shakeAmp = 0;
  final _particles = <_Particle>[];
  final _floaters = <_Floater>[];
  final _beams = <_Beam>[];
  final _rings = <_Ring>[];
  final _fx = Random(5);
  String? banner;
  double _bannerBorn = -1e9;

  /// Board geometry, set by layout.
  double cellSize = 40;

  bool get busy => _phase != _Phase.idle;

  /// Immediately pulse a valid move (used by the rewarded Hint button).
  void showHint() {
    if (g.over) return;
    hint = g.findMove();
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didUpdateWidget(SweetBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game != widget.game) {
      shown = List.of(g.board);
      shownJelly = List.of(g.jelly);
      shownCrate = List.of(g.crate);
      _phase = _Phase.idle;
      selected = null;
      hint = null;
      _idleSince = clock;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1000.0;
    _last = now;
    if (widget.paused?.value ?? false) return;
    clock += dt.clamp(0, 1000);
    _advance();
    _particles.removeWhere((p) => clock - p.born > p.life);
    _floaters.removeWhere((f) => clock - f.born > 900);
    _beams.removeWhere((b) => clock - b.born > 320);
    _rings.removeWhere((r) => clock - r.born > 420);
    if (_phase == _Phase.idle &&
        hint == null &&
        !g.over &&
        clock - _idleSince > widget.hintAfterMs) {
      hint = g.findMove();
    }
    _repaint.value++;
  }

  double get _t =>
      _phaseLen <= 0 ? 1 : ((clock - _phaseStart) / _phaseLen).clamp(0.0, 1.0);

  void _go(_Phase p, double len) {
    _phase = p;
    _phaseStart = clock;
    _phaseLen = len;
  }

  void _advance() {
    if (_phase == _Phase.idle || _t < 1) return;
    switch (_phase) {
      case _Phase.swap:
        if (_result!.valid) {
          _startStep(0);
        } else {
          _go(_Phase.back, swapMs);
        }
      case _Phase.back:
        _settle(moved: false);
      case _Phase.pop:
        final s = _result!.steps[_stepIndex];
        shownJelly = s.jellyAfter;
        shownCrate = s.crateAfter;
        var far = 0.0;
        s.fallFrom.forEach((id, from) {
          final to = s.after.indexWhere((x) => x?.id == id);
          if (to >= 0) far = max(far, (to ~/ g.cols - from.$1).abs());
        });
        shown = s.after;
        _go(_Phase.fall, fallMs(far));
      case _Phase.fall:
        if (_stepIndex + 1 < _result!.steps.length) {
          _startStep(_stepIndex + 1);
        } else {
          _settle(moved: true);
        }
      case _Phase.idle:
        break;
    }
  }

  void _startStep(int i) {
    _stepIndex = i;
    final s = _result!.steps[i];
    shown = s.before;
    if (s.shuffle) {
      _banner('No moves: shuffle!');
      GameAudio.sfx('throw');
      shown = s.after;
      shownJelly = s.jellyAfter;
      shownCrate = s.crateAfter;
      _go(_Phase.fall, shuffleMs);
      return;
    }
    _go(_Phase.pop, popMs);
    _effects(s);
    widget.shownScore.value += s.points;
  }

  void _settle({required bool moved}) {
    _phase = _Phase.idle;
    _idleSince = clock;
    shown = List.of(g.board);
    shownJelly = List.of(g.jelly);
    shownCrate = List.of(g.crate);
    if (moved) {
      final bonus = _result?.bonus ?? 0;
      if (bonus > 0) {
        widget.shownScore.value += bonus;
        _floaters.add(
          _Floater(
            Offset(g.cols / 2, g.rows / 2 + 1),
            '+$bonus moves bonus',
            clock,
            0.5,
            Colors.white,
          ),
        );
      }
      widget.shownScore.value = g.score;
      widget.onSettled();
    }
    _result = null;
  }

  void _banner(String text) {
    banner = text;
    _bannerBorn = clock;
  }

  static const _praise = ['', '', 'Nice!', 'Great!', 'Super!', 'Amazing!'];

  void _effects(CascadeStep s) {
    for (final c in s.cleared) {
      final at = Offset(c.cell % g.cols + 0.5, c.cell ~/ g.cols + 0.5);
      final colour = c.sweet.colour >= 0
          ? sweetColours[c.sweet.colour]
          : const Color(0xFFFFFFFF);
      for (var k = 0; k < 7; k++) {
        final a = _fx.nextDouble() * pi * 2;
        final sp = 1.6 + _fx.nextDouble() * 3.2; // cells per second
        _particles.add(
          _Particle(
            at,
            Offset(cos(a) * sp, sin(a) * sp - 2.2),
            colour,
            clock,
            420 + _fx.nextDouble() * 260,
            0.06 + _fx.nextDouble() * 0.07,
          ),
        );
      }
    }
    for (final r in s.beamRows) {
      _beams.add(_Beam(true, r, clock));
    }
    for (final c in s.beamCols) {
      _beams.add(_Beam(false, c, clock));
    }
    for (final (cell, radius) in s.blasts) {
      _rings.add(_Ring(cell, radius, clock));
    }
    if (s.points > 0) {
      final f = s.focus;
      _floaters.add(
        _Floater(
          Offset(f % g.cols + 0.5, f ~/ g.cols + 0.3),
          '+${s.points}',
          clock,
          s.chain > 1 ? 0.46 : 0.38,
          Colors.white,
        ),
      );
    }
    if (s.chain >= 2) {
      _banner(_praise[min(s.chain, _praise.length - 1)]);
    }
    if (s.big) {
      _shakeStart = clock;
      _shakeAmp = min(9, 3 + s.cleared.length / 4);
      haptic(HapticWeight.heavy);
    } else {
      haptic(s.chain > 1 ? HapticWeight.medium : HapticWeight.light);
    }
    final loud =
        s.blasts.isNotEmpty || s.beamRows.isNotEmpty || s.beamCols.isNotEmpty;
    GameAudio.sfx(loud ? 'boom' : (s.created.isNotEmpty ? 'coin' : 'pop'));
  }

  // ─── Input ────────────────────────────────────────────────────────────────

  bool get _blocked => busy || g.over || (widget.paused?.value ?? false);

  int? _cellAt(Offset p) {
    final c = (p.dx / cellSize).floor(), r = (p.dy / cellSize).floor();
    if (r < 0 || c < 0 || r >= g.rows || c >= g.cols) return null;
    final i = r * g.cols + c;
    return g.open[i] ? i : null;
  }

  void tapCell(int i) {
    if (_blocked) return;
    _touch();
    final sel = selected;
    if (sel == null || sel == i) {
      setState(() => selected = sel == i || !g.slot(i) ? null : i);
      if (selected != null) GameAudio.sfx('tap');
      haptic(HapticWeight.selection);
      return;
    }
    if (g.adjacent(sel, i)) {
      trySwap(sel, i);
    } else {
      setState(() => selected = g.slot(i) ? i : null);
      haptic(HapticWeight.selection);
    }
  }

  void _touch() {
    _idleSince = clock;
    hint = null;
  }

  /// Swaps two neighbours (animating back if nothing matches).
  void trySwap(int a, int b) {
    if (_blocked || !g.adjacent(a, b)) return;
    _touch();
    selected = null;
    if (!g.slot(a) || !g.slot(b) || g.board[a] == null || g.board[b] == null) {
      return;
    }
    shown = List.of(g.board);
    _swapA = a;
    _swapB = b;
    _result = g.swap(a, b);
    if (!_result!.valid) {
      GameAudio.sfx('hit');
      haptic(HapticWeight.selection);
    } else {
      GameAudio.sfx('tap');
      widget.onMove();
    }
    _go(_Phase.swap, swapMs);
    setState(() {});
  }

  Offset? _dragFrom;
  int? _dragCell;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        cellSize = min(
          box.maxWidth / g.cols,
          box.maxHeight / g.rows,
        ).floorToDouble();
        final size = Size(cellSize * g.cols, cellSize * g.rows);
        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final i = _cellAt(d.localPosition);
              if (i != null) tapCell(i);
            },
            onPanDown: (d) {
              _dragFrom = d.localPosition;
              _dragCell = _cellAt(d.localPosition);
            },
            onPanUpdate: (d) {
              final from = _dragFrom, cell = _dragCell;
              if (from == null || cell == null) return;
              final delta = d.localPosition - from;
              if (delta.distance < cellSize * 0.3) return;
              final r = cell ~/ g.cols, c = cell % g.cols;
              final horizontal = delta.dx.abs() > delta.dy.abs();
              final nr = horizontal ? r : r + delta.dy.sign.toInt();
              final nc = horizontal ? c + delta.dx.sign.toInt() : c;
              _dragFrom = null;
              if (nr < 0 || nc < 0 || nr >= g.rows || nc >= g.cols) return;
              trySwap(cell, nr * g.cols + nc);
            },
            onPanEnd: (_) => _dragFrom = null,
            child: Semantics(
              label: 'Sweet board, ${g.rows} by ${g.cols}',
              child: CustomPaint(
                size: size,
                painter: _BoardPainter(this, _repaint),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─── Painting ───────────────────────────────────────────────────────────────

class _BoardPainter extends CustomPainter {
  final SweetBoardState s;
  _BoardPainter(this.s, Listenable repaint) : super(repaint: repaint);

  SweetGame get g => s.g;

  @override
  void paint(Canvas canvas, Size size) {
    final u = s.cellSize;
    final clock = s.clock;
    canvas.save();
    final shakeT = (clock - s._shakeStart) / 320;
    if (shakeT >= 0 && shakeT < 1) {
      final a = s._shakeAmp * (1 - shakeT);
      canvas.translate(sin(shakeT * 47) * a, cos(shakeT * 39) * a * 0.6);
    }
    _cells(canvas, u);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _sweets(canvas, u);
    canvas.restore();
    _crates(canvas, u);
    _marks(canvas, u);
    _effects(canvas, u, size);
    canvas.restore();
  }

  Rect _rect(double r, double c, double u) => Rect.fromLTWH(c * u, r * u, u, u);

  void _cells(Canvas canvas, double u) {
    final tile = Paint();
    for (var i = 0; i < g.open.length; i++) {
      if (!g.open[i]) continue;
      final r = i ~/ g.cols, c = i % g.cols;
      final rect = _rect(r.toDouble(), c.toDouble(), u).deflate(u * 0.03);
      tile.color = (r + c).isEven
          ? const Color(0x33FFFFFF)
          : const Color(0x22FFFFFF);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(u * 0.16)),
        tile,
      );
      final j = s.shownJelly[i];
      if (j > 0) {
        final jr = RRect.fromRectAndRadius(
          rect.deflate(u * 0.03),
          Radius.circular(u * 0.16),
        );
        canvas.drawRRect(
          jr,
          Paint()
            ..color = j > 1 ? const Color(0xCCFF4FA3) : const Color(0x88FF7EC0),
        );
        canvas.drawRRect(
          jr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = u * (j > 1 ? 0.07 : 0.04)
            ..color = const Color(0xFFFFC2E2),
        );
      }
    }
  }

  void _sweets(Canvas canvas, double u) {
    final phase = s._phase;
    final t = s._t;
    CascadeStep? step;
    if ((phase == _Phase.pop || phase == _Phase.fall) && s._result != null) {
      step = s._result!.steps[s._stepIndex];
    }
    final popping = <int>{
      if (phase == _Phase.pop && step != null)
        ...step.cleared.map((c) => c.cell),
    };
    final hint = s.hint;
    for (var i = 0; i < s.shown.length; i++) {
      final sw = s.shown[i];
      if (sw == null) continue;
      var r = (i ~/ g.cols).toDouble(), c = (i % g.cols).toDouble();
      var scale = 1.0;
      if (phase == _Phase.swap || phase == _Phase.back) {
        final k = phase == _Phase.swap
            ? Curves.easeInOut.transform(t)
            : 1 - Curves.easeInOut.transform(t);
        final a = s._swapA, b = s._swapB;
        if (i == a || i == b) {
          final other = i == a ? b : a;
          r += ((other ~/ g.cols) - r) * k;
          c += ((other % g.cols) - c) * k;
        }
      } else if (phase == _Phase.fall && step != null) {
        final from = step.fallFrom[sw.id];
        if (from != null) {
          final e = step.shuffle
              ? Curves.easeInOut.transform(t)
              : Curves.easeIn.transform(t);
          r = from.$1 + (r - from.$1) * e;
          c = from.$2 + (c - from.$2) * e;
        }
        if (step.created.values.any((x) => x.id == sw.id)) {
          scale = 1 + 0.35 * (1 - t);
        }
      }
      if (popping.contains(i)) {
        scale = 1 + 0.25 * t;
        final rect = _rect(r, c, u);
        canvas.saveLayer(
          rect.inflate(u),
          Paint()..color = Color.fromRGBO(0, 0, 0, 1 - t),
        );
        paintSweet(canvas, rect.center, u * 0.42 * scale, sw);
        canvas.restore();
        continue;
      }
      if (hint != null &&
          (i == hint.$1 || i == hint.$2) &&
          phase == _Phase.idle) {
        scale = 1 + 0.09 * sin(s.clock / 130);
        canvas.drawCircle(
          _rect(r, c, u).center,
          u * 0.5,
          Paint()
            ..color = Colors.white.withValues(
              alpha: 0.25 + 0.15 * sin(s.clock / 130),
            )
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.12),
        );
      }
      if (s.selected == i) scale = 1.1 + 0.04 * sin(s.clock / 90);
      paintSweet(canvas, _rect(r, c, u).center, u * 0.42 * scale, sw);
    }
  }

  void _crates(Canvas canvas, double u) {
    for (var i = 0; i < s.shownCrate.length; i++) {
      final hp = s.shownCrate[i];
      if (hp <= 0) continue;
      final rect = _rect(
        (i ~/ g.cols).toDouble(),
        (i % g.cols).toDouble(),
        u,
      ).deflate(u * 0.06);
      final rr = RRect.fromRectAndRadius(rect, Radius.circular(u * 0.12));
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFD9A066), Color(0xFF9C6232)],
          ).createShader(rect),
      );
      final plank = Paint()
        ..color = const Color(0xFF7A4A22)
        ..strokeWidth = u * 0.05
        ..style = PaintingStyle.stroke;
      canvas.drawRRect(rr.deflate(u * 0.06), plank);
      canvas.drawLine(
        rect.topLeft + Offset(u * 0.12, u * 0.12),
        rect.bottomRight - Offset(u * 0.12, u * 0.12),
        plank,
      );
      canvas.drawLine(
        rect.topRight + Offset(-u * 0.12, u * 0.12),
        rect.bottomLeft + Offset(u * 0.12, -u * 0.12),
        plank,
      );
      if (hp > 1) {
        final band = Paint()
          ..color = const Color(0xFFB8C4CF)
          ..strokeWidth = u * 0.08
          ..style = PaintingStyle.stroke;
        canvas.drawLine(
          Offset(rect.left, rect.top + rect.height * 0.3),
          Offset(rect.right, rect.top + rect.height * 0.3),
          band,
        );
        canvas.drawLine(
          Offset(rect.left, rect.top + rect.height * 0.7),
          Offset(rect.right, rect.top + rect.height * 0.7),
          band,
        );
      }
    }
  }

  void _marks(Canvas canvas, double u) {
    final sel = s.selected;
    if (sel != null) {
      final rect = _rect(
        (sel ~/ g.cols).toDouble(),
        (sel % g.cols).toDouble(),
        u,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(u * 0.02),
          Radius.circular(u * 0.2),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.07
          ..color = Colors.white,
      );
    }
  }

  void _effects(Canvas canvas, double u, Size size) {
    final clock = s.clock;
    for (final b in s._beams) {
      final t = (clock - b.born) / 320;
      final a = (1 - t).clamp(0.0, 1.0);
      final rect = b.row
          ? Rect.fromLTWH(
              0,
              (b.index + 0.5 - 0.3 * a) * u,
              size.width,
              0.6 * a * u,
            )
          : Rect.fromLTWH(
              (b.index + 0.5 - 0.3 * a) * u,
              0,
              0.6 * a * u,
              size.height,
            );
      canvas.drawRect(
        rect,
        Paint()
          ..color = const Color(0xFFFFF4B0).withValues(alpha: a * 0.9)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.15),
      );
    }
    for (final r in s._rings) {
      final t = (clock - r.born) / 420;
      final centre = Offset(
        (r.cell % g.cols + 0.5) * u,
        (r.cell ~/ g.cols + 0.5) * u,
      );
      canvas.drawCircle(
        centre,
        (r.radius + 0.5) * u * Curves.easeOut.transform(t.clamp(0, 1)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.25 * (1 - t)
          ..color = const Color(
            0xFFFFE27A,
          ).withValues(alpha: (1 - t).clamp(0, 1)),
      );
    }
    final p = Paint();
    for (final q in s._particles) {
      final t = (clock - q.born) / 1000;
      final life = (clock - q.born) / q.life;
      final at = q.at + q.v * t + Offset(0, 4.5 * t * t);
      p.color = q.colour.withValues(alpha: (1 - life).clamp(0, 1));
      canvas.drawCircle(at * u, q.size * u * (1 - life * 0.5), p);
    }
    for (final f in s._floaters) {
      final t = (clock - f.born) / 900;
      _text(
        canvas,
        f.text,
        (f.at - Offset(0, t * 0.8)) * u,
        f.size * u,
        f.colour.withValues(alpha: (1 - t * t).clamp(0, 1)),
      );
    }
    final bt = (clock - s._bannerBorn) / 1100;
    if (s.banner != null && bt >= 0 && bt < 1) {
      final pop = bt < 0.2 ? Curves.easeOutBack.transform(bt / 0.2) : 1.0;
      _text(
        canvas,
        s.banner!,
        Offset(size.width / 2, size.height * 0.42),
        u * 0.75 * pop,
        const Color(0xFFFFE066).withValues(alpha: bt > 0.75 ? (1 - bt) * 4 : 1),
        stroke: true,
      );
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset centre,
    double size,
    Color colour, {
    bool stroke = false,
  }) {
    if (size <= 0) return;
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      color: colour,
      height: 1,
    );
    void draw(TextStyle st) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: st),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout();
      tp.paint(canvas, centre - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }

    draw(
      style.copyWith(
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * (stroke ? 0.16 : 0.12)
          ..color = const Color(0xFF3A1060).withValues(alpha: colour.a),
      ),
    );
    draw(style);
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}

/// The outline of each colour's sweet (all different, so colour-blind players can tell).
Path sweetShape(int colour, Offset c, double r) {
  switch (colour) {
    case 0: // berry: a plump heart / jelly
      return Path()
        ..moveTo(c.dx, c.dy + r * 0.92)
        ..cubicTo(
          c.dx - r * 1.25,
          c.dy + r * 0.12,
          c.dx - r * 0.72,
          c.dy - r * 1.05,
          c.dx,
          c.dy - r * 0.38,
        )
        ..cubicTo(
          c.dx + r * 0.72,
          c.dy - r * 1.05,
          c.dx + r * 1.25,
          c.dy + r * 0.12,
          c.dx,
          c.dy + r * 0.92,
        )
        ..close();
    case 1: // orange: a lozenge / hard drop
      return Path()
        ..addRRect(RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 1.85, height: r * 1.05),
          Radius.circular(r * 0.52),
        ));
    case 2: // lemon: a sharp 5-point star
      final p = Path();
      for (var k = 0; k < 10; k++) {
        final a = -pi / 2 + k * pi / 5;
        final rr = k.isEven ? r * 1.05 : r * 0.42;
        final pt = c + Offset(cos(a) * rr, sin(a) * rr);
        k == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p..close();
    case 3: // mint: a rounded cushion square
      return Path()
        ..addRRect(RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 1.6, height: r * 1.6),
          Radius.circular(r * 0.28),
        ));
    case 4: // blueberry: a round gumdrop
      return Path()..addOval(Rect.fromCircle(center: c, radius: r * 0.92));
    default: // grape: a wrapped sweet body (twists are drawn in paintSweet)
      return Path()
        ..addRRect(RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 1.45, height: r * 1.15),
          Radius.circular(r * 0.4),
        ));
  }
}

/// Draws one sweet (or special) centred on [c] with radius [r].
void paintSweet(Canvas canvas, Offset c, double r, Sweet s) {
  if (r <= 0) return;
  if (s.special == Special.prism) {
    canvas.drawCircle(
      c,
      r * 0.92,
      Paint()
        ..color = const Color(0xFF3B2550),
    );
    for (var k = 0; k < 12; k++) {
      final a = k * pi / 6 + 0.3;
      final d = r * (k.isEven ? 0.55 : 0.3);
      canvas.drawCircle(
        c + Offset(cos(a) * d, sin(a) * d),
        r * 0.11,
        Paint()..color = sweetColours[k % 6],
      );
    }
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(-r * 0.3, -r * 0.42),
        width: r * 0.6,
        height: r * 0.3,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );
    return;
  }
  final base = sweetColours[s.colour];
  final path = sweetShape(s.colour, c, r);
  // A glossy hard candy: soft shadow, lit from the top left, a darker sugar rim.
  canvas.drawPath(
    path.shift(Offset(0, r * 0.1)),
    Paint()..color = Colors.black.withValues(alpha: 0.22),
  );
  canvas.drawPath(
    path,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.3, -0.4),
        radius: 1.0,
        colors: [
          Color.lerp(base, Colors.white, 0.45)!,
          base,
          Color.lerp(base, Colors.black, 0.28)!,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: c, radius: r)),
  );
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.07
      ..color = Color.lerp(base, Colors.black, 0.35)!.withValues(alpha: 0.8),
  );
  _paintSweetDetails(canvas, c, r, s.colour, base, path);
  if (s.isLine) {
    canvas.save();
    canvas.clipPath(path);
    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.85);
    for (var k = -1; k <= 1; k++) {
      final o = k * r * 0.52;
      final band = s.special == Special.lineH
          ? Rect.fromCenter(
              center: c + Offset(0, o),
              width: r * 2.2,
              height: r * 0.2,
            )
          : Rect.fromCenter(
              center: c + Offset(o, 0),
              width: r * 0.2,
              height: r * 2.2,
            );
      canvas.drawRect(band, stripe);
    }
    canvas.restore();
  }
  if (s.special == Special.bomb) {
    // A wrapper: twisted ends and a bright band.
    final wrap = Paint()..color = Color.lerp(base, Colors.white, 0.6)!;
    for (final side in [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(c.dx + side * r * 0.75, c.dy)
          ..lineTo(c.dx + side * r * 1.12, c.dy - r * 0.38)
          ..lineTo(c.dx + side * r * 1.12, c.dy + r * 0.38)
          ..close(),
        wrap,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.16
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }
  canvas.drawOval(
    Rect.fromCenter(
      center: c + Offset(-r * 0.28, -r * 0.4),
      width: r * 0.55,
      height: r * 0.26,
    ),
    Paint()..color = Colors.white.withValues(alpha: 0.5),
  );
}


void _paintSweetDetails(
  Canvas canvas,
  Offset c,
  double r,
  int colour,
  Color base,
  Path path,
) {
  final gloss = Paint()..color = Colors.white.withValues(alpha: 0.55);
  switch (colour) {
    case 0: // heart: a small cleft shine
      canvas.drawOval(
        Rect.fromCenter(
          center: c + Offset(-r * 0.22, -r * 0.28),
          width: r * 0.36,
          height: r * 0.22,
        ),
        gloss,
      );
    case 1: // lozenge: a long sugar ridge
      canvas.drawLine(
        c + Offset(-r * 0.55, -r * 0.08),
        c + Offset(r * 0.55, -r * 0.08),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.45)
          ..strokeWidth = r * 0.08
          ..strokeCap = StrokeCap.round,
      );
    case 2: // star: inner star
      final inner = Path();
      for (var k = 0; k < 10; k++) {
        final a = -pi / 2 + k * pi / 5;
        final rr = k.isEven ? r * 0.55 : r * 0.22;
        final pt = c + Offset(cos(a) * rr, sin(a) * rr);
        k == 0 ? inner.moveTo(pt.dx, pt.dy) : inner.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(
        inner..close(),
        Paint()..color = Colors.white.withValues(alpha: 0.28),
      );
    case 3: // mint: a plus pressed into the cushion
      final ridge = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = r * 0.12
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(c + Offset(-r * 0.32, 0), c + Offset(r * 0.32, 0), ridge);
      canvas.drawLine(c + Offset(0, -r * 0.32), c + Offset(0, r * 0.32), ridge);
    case 4: // gumdrop: sugar grain
      final grain = Paint()..color = Colors.white.withValues(alpha: 0.35);
      for (final (dx, dy, rr) in const [
        (-0.28, -0.3, 0.07),
        (0.18, -0.38, 0.05),
        (-0.08, -0.18, 0.045),
        (0.3, -0.12, 0.05),
      ]) {
        canvas.drawCircle(c + Offset(dx * r, dy * r), rr * r, grain);
      }
    default: // wrapped sweet: twisted foil ends
      final wrap = Paint()..color = Color.lerp(base, Colors.white, 0.55)!;
      for (final side in [-1.0, 1.0]) {
        canvas.drawPath(
          Path()
            ..moveTo(c.dx + side * r * 0.62, c.dy)
            ..lineTo(c.dx + side * r * 1.08, c.dy - r * 0.32)
            ..lineTo(c.dx + side * r * 1.08, c.dy + r * 0.32)
            ..close(),
          wrap,
        );
        canvas.drawLine(
          c + Offset(side * r * 0.95, -r * 0.2),
          c + Offset(side * r * 0.95, r * 0.2),
          Paint()
            ..color = Color.lerp(base, Colors.black, 0.25)!
            ..strokeWidth = r * 0.04,
        );
      }
  }
}

/// A small static sweet for goal chips and the map.
class SweetIcon extends StatelessWidget {
  final Sweet sweet;
  final double size;
  const SweetIcon(this.sweet, {super.key, this.size = 22});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _IconPainter(sweet));
}

class _IconPainter extends CustomPainter {
  final Sweet s;
  _IconPainter(this.s);
  @override
  void paint(Canvas canvas, Size size) =>
      paintSweet(canvas, size.center(Offset.zero), size.shortestSide * 0.42, s);
  @override
  bool shouldRepaint(_IconPainter old) =>
      old.s.colour != s.colour || old.s.special != s.special;
}
