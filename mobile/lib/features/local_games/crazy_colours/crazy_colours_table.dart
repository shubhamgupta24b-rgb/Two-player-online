// Crazy Colours table screen (standard rules): one device, 2-6 seats, any
// seat can be a person (pass-and-play) or a computer.
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'crazy_colours_ai.dart';
import 'crazy_colours_logic.dart';

const ccColours = {
  CcColour.red: Color(0xFFE5261F),
  CcColour.yellow: Color(0xFFFFCC00),
  CcColour.green: Color(0xFF2BA84A),
  CcColour.blue: Color(0xFF0B6FCB),
};
const ccWild = Color(0xFF2C2C36);
const ccAccent = Color(0xFFFFCC00);
const ccDanger = Color(0xFFFF4D6D);

/// Colour-blind marks (shape + letter) used on the picker and colour ring.
const ccMarks = {
  CcColour.red: 'R',
  CcColour.yellow: 'Y',
  CcColour.green: 'G',
  CcColour.blue: 'B',
};

String ccAsset(CcCard c) {
  final face = switch (c.face) {
    CcFace.skip => 'skip',
    CcFace.reverse => 'reverse',
    CcFace.draw2 => 'draw2',
    CcFace.wild => 'wild',
    CcFace.wildDraw4 => 'wild_draw4',
    _ => '${c.face.number}',
  };
  if (c.isWild) return 'assets/crazy_colours/$face.png';
  return 'assets/crazy_colours/${c.colour!.name}_$face.png';
}

class CcSeat {
  const CcSeat(this.name, {this.computer = false});
  final String name;
  final bool computer;
}

class CcCardView extends StatelessWidget {
  const CcCardView({
    super.key,
    this.card,
    this.width = 64,
    this.back,
    this.dim = false,
  });
  final CcCard? card; // null = face down
  final double width;
  final String? back;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: card?.name ?? 'Face-down card',
      child: Opacity(
        opacity: dim ? 0.42 : 1,
        child: CustomPaint(
          size: Size(width, width * 1.4),
          painter: CcCardPainter(card),
        ),
      ),
    );
  }
}

/// Crisp classic 4-colour shedding card (or the espresso-and-gold RivalRooms back).
/// No trademark wordmarks — just numbers, Skip / Reverse / +2 / Wild / +4 icons.
class CcCardPainter extends CustomPainter {
  const CcCardPainter(this.card);
  final CcCard? card;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(w * 0.11),
    );
    canvas.drawRRect(
      r.shift(Offset(0, w * 0.04)),
      Paint()..color = const Color(0x66000000),
    );
    if (card == null) {
      _back(canvas, r, w, h);
      return;
    }
    _face(canvas, r, w, h, card!);
  }

  void _back(Canvas canvas, RRect r, double w, double h) {
    canvas.drawRRect(
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A3632), Color(0xFF1C1B19), Color(0xFF161412)],
        ).createShader(r.outerRect),
    );
    canvas.drawRRect(
      r.deflate(w * 0.055),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.045
        ..color = const Color(0xFFFFD23F),
    );
    canvas.drawRRect(
      r.deflate(w * 0.10),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.012
        ..color = const Color(0x88D69200),
    );
    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(-0.55);
    final oval = Rect.fromCenter(
      center: Offset.zero,
      width: w * 0.78,
      height: h * 0.52,
    );
    canvas.drawOval(oval, Paint()..color = const Color(0xFF2C2A27));
    canvas.drawOval(
      oval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.03
        ..color = const Color(0xFFFFD23F),
    );
    canvas.restore();
    // Gold monogram — not a product name.
    _glyph(canvas, 'R', Offset(w / 2, h / 2), w * 0.34, const Color(0xFFFFD23F));
    const pips = [
      Color(0xFFE5261F),
      Color(0xFFFFCC00),
      Color(0xFF2BA84A),
      Color(0xFF0B6FCB),
    ];
    final spots = [
      Offset(w * 0.22, h * 0.18),
      Offset(w * 0.78, h * 0.18),
      Offset(w * 0.22, h * 0.82),
      Offset(w * 0.78, h * 0.82),
    ];
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(spots[i], w * 0.055, Paint()..color = pips[i]);
    }
  }

  void _face(Canvas canvas, RRect r, double w, double h, CcCard c) {
    final fill = c.isWild ? const Color(0xFF1A1918) : ccColours[c.colour]!;
    canvas.drawRRect(r, Paint()..color = fill);
    canvas.drawRRect(
      r.deflate(w * 0.055),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.035
        ..color = const Color(0xFFF3EFE6),
    );
    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(-0.58);
    final oval = Rect.fromCenter(
      center: Offset.zero,
      width: w * 0.84,
      height: h * 0.56,
    );
    canvas.drawOval(oval, Paint()..color = const Color(0xFFF8F4EC));
    canvas.restore();
    _emblem(canvas, Offset(w / 2, h / 2), w * 0.46, c, fill);
    _corner(canvas, Offset(w * 0.18, h * 0.16), w, c, upsideDown: false);
    _corner(canvas, Offset(w * 0.82, h * 0.84), w, c, upsideDown: true);
  }

  void _corner(Canvas canvas, Offset at, double w, CcCard c,
      {required bool upsideDown}) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    if (upsideDown) canvas.rotate(pi);
    _emblem(canvas, Offset.zero, w * 0.22, c, const Color(0xFFF8F4EC),
        corner: true);
    canvas.restore();
  }

  void _emblem(Canvas canvas, Offset at, double s, CcCard c, Color col,
      {bool corner = false}) {
    final ink = c.isWild
        ? (corner ? const Color(0xFFF8F4EC) : const Color(0xFF1A1918))
        : (corner ? const Color(0xFFF8F4EC) : col);
    switch (c.face) {
      case CcFace.skip:
        _skip(canvas, at, s, ink);
      case CcFace.reverse:
        _reverse(canvas, at, s, ink);
      case CcFace.draw2:
        _glyph(canvas, '+2', at, s * 0.95, ink);
      case CcFace.wild:
        _wildPips(canvas, at, s * (corner ? 0.9 : 0.72));
      case CcFace.wildDraw4:
        if (corner) {
          _glyph(canvas, '+4', at, s * 0.85, ink);
        } else {
          _glyph(canvas, '+4', at + Offset(0, s * 0.22), s * 0.85, ink);
          _wildPips(canvas, at + Offset(0, -s * 0.28), s * 0.5);
        }
      default:
        _glyph(canvas, '${c.face.number}', at, s, ink);
    }
  }

  void _glyph(Canvas canvas, String text, Offset at, double size, Color col) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Fredoka',
          fontWeight: FontWeight.w900,
          fontSize: size,
          color: col,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  void _skip(Canvas canvas, Offset at, double s, Color col) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.14
      ..strokeCap = StrokeCap.round
      ..color = col;
    canvas.drawCircle(at, s * 0.36, p);
    canvas.drawLine(
      at + Offset(-s * 0.28, s * 0.28),
      at + Offset(s * 0.28, -s * 0.28),
      p,
    );
  }

  void _reverse(Canvas canvas, Offset at, double s, Color col) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = col;
    final a = Path()
      ..moveTo(at.dx - s * 0.28, at.dy + s * 0.02)
      ..quadraticBezierTo(
          at.dx - s * 0.28, at.dy - s * 0.32, at.dx, at.dy - s * 0.32)
      ..quadraticBezierTo(
          at.dx + s * 0.22, at.dy - s * 0.32, at.dx + s * 0.22, at.dy - s * 0.1);
    canvas.drawPath(a, p);
    final b = Path()
      ..moveTo(at.dx + s * 0.28, at.dy - s * 0.02)
      ..quadraticBezierTo(
          at.dx + s * 0.28, at.dy + s * 0.32, at.dx, at.dy + s * 0.32)
      ..quadraticBezierTo(
          at.dx - s * 0.22, at.dy + s * 0.32, at.dx - s * 0.22, at.dy + s * 0.1);
    canvas.drawPath(b, p);
    final f = Paint()..color = col;
    canvas.drawPath(
      Path()
        ..moveTo(at.dx + s * 0.22, at.dy - s * 0.22)
        ..lineTo(at.dx + s * 0.08, at.dy - s * 0.02)
        ..lineTo(at.dx + s * 0.36, at.dy - s * 0.02)
        ..close(),
      f,
    );
    canvas.drawPath(
      Path()
        ..moveTo(at.dx - s * 0.22, at.dy + s * 0.22)
        ..lineTo(at.dx - s * 0.08, at.dy + s * 0.02)
        ..lineTo(at.dx - s * 0.36, at.dy + s * 0.02)
        ..close(),
      f,
    );
  }

  void _wildPips(Canvas canvas, Offset at, double s) {
    const cols = [
      Color(0xFFE5261F),
      Color(0xFFFFCC00),
      Color(0xFF2BA84A),
      Color(0xFF0B6FCB),
    ];
    final rect = Rect.fromCircle(center: at, radius: s * 0.42);
    canvas.drawArc(rect, -pi / 2, pi / 2, true, Paint()..color = cols[0]);
    canvas.drawArc(rect, 0, pi / 2, true, Paint()..color = cols[1]);
    canvas.drawArc(rect, pi / 2, pi / 2, true, Paint()..color = cols[2]);
    canvas.drawArc(rect, pi, pi / 2, true, Paint()..color = cols[3]);
    canvas.drawCircle(
      at,
      s * 0.42,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.05
        ..color = const Color(0xFFF8F4EC),
    );
  }

  @override
  bool shouldRepaint(CcCardPainter old) => old.card != card;
}

class CrazyColoursTable extends StatefulWidget {
  const CrazyColoursTable({
    super.key,
    required this.seats,
    this.onFinished,
    this.seed,
    this.paused,
    this.header,
    this.game,
    this.localSeat,
  });

  final List<CcSeat> seats;

  /// Called once when the hand ends: winner seat, points scored, final game.
  final void Function(int winner, int points, CrazyColoursGame game)?
  onFinished;
  final int? seed;

  /// The shell's pause menu: computers wait while it is open.
  final ValueListenable<bool>? paused;

  /// Optional top bar (the shell's pause / help buttons).
  final Widget? header;

  /// Online play (Play online / Same Wi-Fi): the game is run by the room host
  /// and mirrored on this phone, and [localSeat] is this phone's own seat.
  /// No computer seats, no pass-the-phone cover: every player holds their own
  /// hand, and moves go to the host through the game's overridden actions.
  final CrazyColoursGame? game;
  final int? localSeat;

  @override
  State<CrazyColoursTable> createState() => _CrazyColoursTableState();
}

class _CrazyColoursTableState extends State<CrazyColoursTable> {
  late CrazyColoursGame g;
  late CrazyColoursAi ai;
  Timer? _timer;
  int? _viewer; // human seat whose hand is shown
  bool _curtain = false; // pass-and-play hand-off cover
  int? _lifted; // card id lifted in the hand
  bool _finished = false;

  /// Smaller hand on short screens.
  bool _compact(BuildContext c) => MediaQuery.sizeOf(c).height < 700;
  double _cardW(BuildContext c) => _compact(c) ? 54 : 70;
  double _handH(BuildContext c) => _cardW(c) * 1.4 + 32;
  List<int> get _humans => [
    for (var i = 0; i < widget.seats.length; i++)
      if (!widget.seats[i].computer) i,
  ];

  int get _actor => switch (g.phase) {
    CcPhase.chooseColour || CcPhase.challenge => g.chooser!,
    _ => g.current,
  };

  @override
  void initState() {
    super.initState();
    final rng = widget.seed == null ? Random() : Random(widget.seed);
    ai = CrazyColoursAi(rng);
    g = widget.game ?? CrazyColoursGame(
      players: [
        for (final s in widget.seats) CcPlayer(s.name, isComputer: s.computer),
      ],
      rng: rng,
    );
    _viewer = widget.localSeat ?? (_humans.isEmpty ? null : _humans.first);
    widget.paused?.addListener(_onPause);
    _afterChange();
  }

  void _onPause() {
    if (widget.paused?.value ?? false) {
      _timer?.cancel();
    } else {
      _afterChange();
    }
  }

  @override
  void dispose() {
    widget.paused?.removeListener(_onPause);
    _timer?.cancel();
    super.dispose();
  }

  bool get _online => widget.localSeat != null;

  @override
  void didUpdateWidget(covariant CrazyColoursTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    final game = widget.game;
    if (game != null && !identical(game, g)) g = game;
    if (widget.localSeat != null) _viewer = widget.localSeat;
  }

  void _do(bool Function() action) {
    if (!action()) return;
    _lifted = null;
    _afterChange();
  }

  /// Schedules computer moves, the hand-off curtain and the finish callback.
  void _afterChange() {
    _timer?.cancel();
    if (!mounted) return;
    setState(() {});
    // Online, the host runs the game: no computer moves, curtain or finish here.
    if (_online) return;
    if (g.isOver) {
      if (!_finished) {
        _finished = true;
        _timer = Timer(const Duration(milliseconds: 1400), () {
          widget.onFinished?.call(g.winner!, g.winnerPoints(), g);
        });
      }
      return;
    }
    final actor = _actor;
    if (widget.paused?.value ?? false) return;
    if (widget.seats[actor].computer) {
      // Give people a fair chance to catch a missing ONE! call.
      final wait = g.catchable != null ? 2500 : 900;
      _timer = Timer(Duration(milliseconds: wait), () {
        if (!mounted || g.isOver) return;
        final off = g.catchable;
        if (off != null && off != actor && ai.willCatch()) {
          g.catchOne(actor);
        }
        if (!g.isOver && widget.seats[_actor].computer) ai.act(g);
        _afterChange();
      });
      return;
    }
    if (_humans.length > 1 && _viewer != actor) {
      _curtain = true;
      _viewer = actor;
    }
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    const felt = Color(0xFF1C1B19);
    return Container(
      decoration: const BoxDecoration(
        color: felt,
      ),
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                if (widget.header != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                    child: widget.header!,
                  ),
                _opponents(),
                Expanded(child: _centre()),
                _prompt(),
                _hand(),
                _controls(),
                const SizedBox(height: 8),
              ],
            ),
            if (_curtain) _handOff(),
            if (!_curtain) ..._overlays(),
          ],
        ),
      ),
    );
  }

  List<int> get _seatOrder {
    // Opponents clockwise from the viewer.
    final v = _viewer ?? 0;
    final n = widget.seats.length;
    return [for (var k = 1; k < n; k++) (v + k) % n];
  }

  Widget _opponents() {
    final seats = _seatOrder;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final s in seats)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: seats.length >= 4 ? 96 : 110,
              ),
              child: _seatBadge(s),
            ),
        ],
      ),
    );
  }

  Widget _seatBadge(int s) {
    final p = g.players[s];
    final active = !g.isOver && _actor == s;
    final n = p.hand.length;
    return Container(
      constraints: const BoxConstraints(maxWidth: 110),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active ? ccAccent : Colors.white24,
          width: active ? 3 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                p.isComputer ? Icons.smart_toy : Icons.person,
                size: 14,
                color: Colors.white70,
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  p.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              CcCardView(back: _back, width: 16),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '$n',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ),
              if (p.hand.length == 1 && p.declared)
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Text(
                    'ONE!',
                    style: TextStyle(
                      color: ccAccent,
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
          if (g.catchable == s && _canSomeHumanCatch(s))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _smallButton('Catch!', ccDanger, () => _catch(s)),
            ),
        ],
      ),
    );
  }

  bool _canSomeHumanCatch(int offender) => _humans.any((h) => h != offender);

  void _catch(int offender) {
    final by = _humans.firstWhere((h) => h != offender, orElse: () => -1);
    if (by < 0) return;
    // Prefer the viewer as the catcher.
    final who = (_viewer != null && _viewer != offender) ? _viewer! : by;
    _do(() => g.catchOne(who));
  }

  String get _back => 'assets/crazy_colours/back_classic.png';

  Widget _centre() {
    final colour = ccColours[g.activeColour]!;
    final human = _viewer != null && _actor == _viewer && !g.isOver;
    final canDraw = human && g.canDraw(_viewer!);
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  g.direction == 1 ? Icons.rotate_right : Icons.rotate_left,
                  color: Colors.white70,
                  size: 30,
                ),
                const SizedBox(width: 4),
                Text(
                  g.direction == 1 ? 'Clockwise' : 'Anticlockwise',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: canDraw ? () => _do(() => g.draw(_viewer!)) : null,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CcCardView(back: _back, width: 80),
                      Positioned(
                        bottom: 4,
                        child: Text(
                          '${g.drawPile.length}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: colour, width: 5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: CcCardView(card: g.top, width: 80),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
                ),
                Text(
                  'Colour: ${g.activeColour.label}',
                  style: TextStyle(
                    color: colour,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 300,
              child: Text(
                g.lastEvent,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _prompt() {
    String text;
    if (g.isOver) {
      text = '${g.players[g.winner!].name} wins!';
    } else {
      final a = _actor;
      final you = a == _viewer;
      final name = you ? 'Your' : "${g.players[a].name}'s";
      text = switch (g.phase) {
        CcPhase.drawnDecision when you => 'Play the card you drew, or keep it',
        _ => '$name turn',
      };
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: ccAccent,
          fontWeight: FontWeight.w900,
          fontSize: 18,
        ),
      ),
    );
  }

  List<CcCard> _sorted(List<CcCard> hand) => [...hand]
    ..sort((a, b) {
      final ca = a.colour?.index ?? 9, cb = b.colour?.index ?? 9;
      if (ca != cb) return ca.compareTo(cb);
      return a.face.index.compareTo(b.face.index);
    });

  Widget _hand() {
    final v = _viewer;
    final hh = _handH(context);
    if (v == null) return SizedBox(height: hh);
    final p = g.players[v];
    final myTurn =
        !g.isOver &&
        _actor == v &&
        (g.phase == CcPhase.play || g.phase == CcPhase.drawnDecision);
    final hand = _sorted(p.hand);
    final overlap = hand.length > 6;
    return SizedBox(
      height: hh,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final c in hand)
            Align(
              widthFactor: overlap ? 0.62 : 1.05,
              alignment: Alignment.bottomCenter,
              child: _handCard(c, myTurn && g.canPlay(v, c), myTurn),
            ),
        ],
      ),
    );
  }

  Widget _handCard(CcCard c, bool legal, bool myTurn) {
    final lifted = _lifted == c.id;
    return GestureDetector(
      key: ValueKey('cc-hand-${c.id}'),
      onTap: legal
          ? () {
              if (lifted) {
                _do(() => g.play(_viewer!, c.id));
              } else {
                setState(() => _lifted = c.id);
              }
            }
          : null,
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.only(bottom: lifted ? 26 : (legal ? 12 : 0)),
        child: Container(
          decoration: lifted
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                )
              : null,
          child: CcCardView(
            card: c,
            width: _cardW(context),
            dim: myTurn && !legal,
          ),
        ),
      ),
    );
  }

  Widget _controls() {
    final v = _viewer;
    if (v == null || g.isOver) return const SizedBox(height: 72);
    final mine = _actor == v;
    final buttons = <Widget>[];
    if (mine && g.canDraw(v)) {
      buttons.add(_bigButton('Draw', Colors.white, () => _do(() => g.draw(v))));
    }
    if (mine && g.phase == CcPhase.drawnDecision) {
      buttons.add(
        _bigButton('Keep', Colors.white, () => _do(() => g.keepDrawn(v))),
      );
    }
    final p = g.players[v];
    final oneReady =
        !p.declared && (p.hand.length == 1 || (p.hand.length == 2 && mine));
    return SizedBox(
      height: 72,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ...buttons.expand((b) => [b, const SizedBox(width: 12)]),
          _OneButton(
            pulse: oneReady,
            onTap: oneReady ? () => _do(() => g.callOne(v)) : null,
          ),
        ],
      ),
    );
  }

  Widget _bigButton(String label, Color c, VoidCallback onTap) {
    final fg = c.computeLuminance() > 0.45
        ? const Color(0xFF1C1914)
        : Colors.white;
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: c,
        foregroundColor: fg,
        disabledForegroundColor: fg,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w900,
          fontSize: 16,
        ),
      ),
    );
  }

  Widget _smallButton(String label, Color c, VoidCallback onTap) => SizedBox(
    height: 28,
    child: ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: c,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
      ),
      child: Text(label),
    ),
  );

  // -------------------------------------------------------------- overlays

  List<Widget> _overlays() {
    if (g.isOver || _viewer == null || _actor != _viewer) return const [];
    final v = _viewer!;
    switch (g.phase) {
      case CcPhase.chooseColour:
        return [_colourPicker('Pick a colour', (c) => g.chooseColour(v, c))];
      case CcPhase.challenge:
        return [_challenge(v)];
      default:
        return const [];
    }
  }

  Widget _scrim(Widget child) => Positioned.fill(
    child: Container(
      color: Colors.black.withValues(alpha: 0.6),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: child,
    ),
  );

  Widget _colourPicker(String title, bool Function(CcColour) pick) {
    final best = ai.bestColour(g, _viewer!);
    return _scrim(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final c in CcColour.values)
                Semantics(
                  button: true,
                  label: c.label,
                  child: GestureDetector(
                    onTap: () => _do(() => pick(c)),
                    child: Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        color: ccColours[c],
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white,
                          width: c == best ? 4 : 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        ccMarks[c]!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 22,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _challenge(int v) {
    final off = g.players[g.challengeOffender ?? _previousOf(v)].name;
    return _scrim(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$off played Wild +4',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Challenge if you think they had a card of the previous colour. '
            'Guilty: they draw 4. Innocent: you draw 6.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _bigButton(
                'Draw 4',
                Colors.white,
                () => _do(() => g.answerChallenge(v, challenge: false)),
              ),
              const SizedBox(width: 12),
              _bigButton(
                'Challenge',
                ccDanger,
                () => _do(() => g.answerChallenge(v, challenge: true)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  int _previousOf(int seat) {
    final n = g.players.length;
    var i = (seat - g.direction) % n;
    if (i < 0) i += n;
    return i;
  }

  Widget _handOff() {
    final name = g.players[_viewer!].name;
    final off = g.catchable;
    return Positioned.fill(
      child: Container(
        color: const Color(0xF0101018),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Pass to $name',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 26,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              g.lastEvent,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 20),
            if (off != null && off != _viewer)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _bigButton(
                  'Catch ${g.players[off].name}! (no ONE!)',
                  ccDanger,
                  () => _do(() => g.catchOne(_viewer!)),
                ),
              ),
            _bigButton(
              'Tap when ready',
              ccAccent,
              () => setState(() => _curtain = false),
            ),
          ],
        ),
      ),
    );
  }
}

class _OneButton extends StatefulWidget {
  const _OneButton({required this.pulse, this.onTap});
  final bool pulse;
  final VoidCallback? onTap;
  @override
  State<_OneButton> createState() => _OneButtonState();
}

class _OneButtonState extends State<_OneButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didUpdateWidget(covariant _OneButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  void _sync() {
    if (widget.pulse && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.pulse && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Call ONE',
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Transform.scale(
            scale: 1 + _c.value * 0.12,
            child: Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.onTap == null ? Colors.white24 : ccAccent,
              ),
              alignment: Alignment.center,
              child: const Text(
                'ONE!',
                style: TextStyle(
                  color: Color(0xFF1A1A22),
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
