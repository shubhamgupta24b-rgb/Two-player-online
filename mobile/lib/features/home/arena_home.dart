/// The Arena: the home screen seen from above. The whole floor is split between the
/// players, one colour each, with rivals at both ends of the phone, and PLAY in the middle.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/audio/game_audio.dart';
import '../../core/ui/components.dart';
import '../../core/ui/flat_art.dart';
import '../../core/ui/logo.dart';
import 'arena_art.dart';

const _ink = Color(0xFF101B29);
const _cream = Color(0xFFFFF2CE);
const _font = 'Barlow Condensed'; // bundled bold, so no fontWeight (it would be thickened again)

/// How many are playing. The order is the order − and + step through.
enum ArenaMode {
  one('1', '1 player', 1),
  two('2', '2 players', 2),
  three('3', '3 players', 3),
  four('4', '4 players', 4),
  teams('2v2', '2 against 2', 4),
  crowd('5-6', '5 or 6 players', 6);

  final String label, spoken;
  final int players;
  const ArenaMode(this.label, this.spoken, this.players);

  /// Rivals in these two stare each other down.
  bool get faceOff => this == two || this == teams;
}

const _toys = [
  Color(0xFF56B4FF), Color(0xFFFF7058), Color(0xFFFFD259), //
  Color(0xFF66DCA1), Color(0xFFB49BFF), Color(0xFFFF85AC),
];
const _floors = [
  Color(0xFF2F7FCB), Color(0xFFCF4531), Color(0xFFD9982A), //
  Color(0xFF2F9C6D), Color(0xFF7763C8), Color(0xFFCC4D7D),
];

/// Players clockwise, from the near right corner.
const _clockwise = [0, 2, 4, 1, 3, 5];

/// Where each slice of floor starts, in [_clockwise] order, in degrees (0 right, 90 near you).
/// A player who isn't there has a slice of no width, waiting where theirs will open.
const _starts = {
  ArenaMode.one: [-90.0, 270.0, 270.0, 270.0, 270.0, 270.0],
  ArenaMode.two: [0.0, 180.0, 180.0, 180.0, 360.0, 360.0],
  ArenaMode.three: [30.0, 150.0, 270.0, 270.0, 390.0, 390.0],
  ArenaMode.four: [0.0, 90.0, 180.0, 180.0, 270.0, 360.0],
  ArenaMode.teams: [0.0, 90.0, 180.0, 180.0, 270.0, 360.0],
  ArenaMode.crowd: [60.0, 120.0, 180.0, 240.0, 300.0, 360.0],
};

/// x and y as a share of half the court, lean in degrees, size. Above the middle (y < 0) is
/// the far end of the phone, so those rivals stand the other way up.
const _corners = [
  (0.5, 0.64, -8.0, 1.0), (-0.5, -0.64, -8.0, 1.0), //
  (-0.5, 0.64, 8.0, 1.0), (0.5, -0.64, 8.0, 1.0),
];
const _seats = {
  ArenaMode.one: [(0.0, 0.66, 0.0, 1.35)],
  ArenaMode.two: [(0.0, 0.66, 0.0, 1.35), (0.0, -0.66, 0.0, 1.35)],
  ArenaMode.three: [(0.0, 0.68, 0.0, 1.2), (0.5, -0.6, -10.0, 1.0), (-0.5, -0.6, 10.0, 1.0)],
  ArenaMode.four: _corners,
  ArenaMode.teams: _corners,
  ArenaMode.crowd: [
    (0.0, 0.72, 0.0, 0.84), (0.0, -0.72, 0.0, 0.84), (-0.66, 0.56, 10.0, 0.8), //
    (0.66, -0.56, 10.0, 0.8), (-0.66, -0.56, -10.0, 0.8), (0.66, 0.56, -10.0, 0.8),
  ],
};

/// Where a player waits, off the screen, before joining.
const _outside = [
  (-0.5, 1.7), (-0.5, -1.7), (-0.5, 1.7), (0.5, -1.7), (-0.5, 1.7), (0.5, 1.7), //
];

@immutable
class _Pose {
  final double x, y, turn, size;
  final Color toy, floor;
  final bool there;
  const _Pose(this.x, this.y, this.turn, this.size, this.toy, this.floor, this.there);

  factory _Pose.of(ArenaMode m, int i) {
    final seats = _seats[m]!, c = m == ArenaMode.teams ? i % 2 : i;
    if (i >= seats.length) {
      final (x, y) = _outside[i];
      return _Pose(x, y, y < 0 ? 180 : 0, 1, _toys[c], _floors[c], false);
    }
    final (x, y, lean, size) = seats[i];
    return _Pose(x, y, (y < 0 ? 180 : 0) + lean, size, _toys[c], _floors[c], true);
  }

  _Pose towards(_Pose b, double move, double paint) => _Pose(
      x + (b.x - x) * move, y + (b.y - y) * move, turn + (b.turn - turn) * move,
      size + (b.size - size) * move, Color.lerp(toy, b.toy, paint)!, Color.lerp(floor, b.floor, paint)!,
      b.there);
}

class ArenaHome extends StatefulWidget {
  final ValueChanged<ArenaMode> onPlay;
  final VoidCallback onCup, onAccount, onOnline, onWifi;
  const ArenaHome({
    super.key,
    required this.onPlay,
    required this.onCup,
    required this.onAccount,
    required this.onOnline,
    required this.onWifi,
  });
  @override
  State<ArenaHome> createState() => _ArenaHomeState();
}

class _ArenaHomeState extends State<ArenaHome> with TickerProviderStateMixin {
  static const _ms = 490.0;
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 490), value: 1);
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 170), value: 1);
  Timer? _blinks;
  var _mode = ArenaMode.two;
  late List<_Pose> _from = _poses(_mode), _to = _from;
  late List<double> _fromStarts = _starts[_mode]!;
  var _arriving = const <int>{};

  static List<_Pose> _poses(ArenaMode m) => [for (var i = 0; i < 6; i++) _Pose.of(m, i)];

  @override
  void initState() {
    super.initState();
    // The rivals stand still; now and then they blink.
    _blinks = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;
      _blink.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _blinks?.cancel();
    _move.dispose();
    _blink.dispose();
    super.dispose();
  }

  /// Progress of one movement that starts [late] ms after the tap and takes [length] ms.
  double _at(double late, double length, Curve curve) =>
      curve.transform(((_move.value * _ms - late) / length).clamp(0.0, 1.0));

  List<_Pose> get _now => [
    for (var i = 0; i < 6; i++)
      _from[i].towards(
        _to[i],
        !_to[i].there
            ? _at(0, 240, Curves.easeInOutCubic)
            : _at(_arriving.contains(i) ? const [0.0, 0.0, 20.0, 60.0, 90.0, 110.0][i] : 0, 380,
                const Cubic(.23, 1, .32, 1)),
        _at(0, 220, Curves.easeOut),
      ),
  ];

  List<double> get _slices {
    final p = _at(0, 300, Curves.easeOutQuart), to = _starts[_mode]!;
    return [for (var i = 0; i < 6; i++) _fromStarts[i] + (to[i] - _fromStarts[i]) * p];
  }

  void _step(int by) {
    final next = _mode.index + by;
    if (next < 0 || next >= ArenaMode.values.length) return;
    haptic(HapticWeight.selection);
    GameAudio.sfx('tap');
    // Start from wherever everyone is right now, so quick taps never make anyone jump.
    final now = _now, slices = _slices;
    setState(() {
      _from = now;
      _fromStarts = slices;
      final there = [for (final p in _to) p.there];
      _mode = ArenaMode.values[next];
      _to = _poses(_mode);
      _arriving = {for (var i = 0; i < 6; i++) if (_to[i].there && !there[i]) i};
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ),
    child: LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest, pad = MediaQuery.paddingOf(context);
        final grow = (MediaQuery.textScalerOf(context).scale(100) / 100).clamp(1.0, 1.5);
        final net = 50 * grow, top = pad.top + 64, bottom = pad.bottom + net + 20;
        final court = Rect.fromLTRB(pad.left, top, size.width - pad.right, math.max(top + 100, size.height - bottom));
        final disc = [court.width * .42, court.height * .27, court.width - 150, 260.0].reduce(math.min).clamp(88.0, 260.0);
        final middle = court.center;
        // Under your thumbs at the edges of a phone, but not a whole tablet away from PLAY.
        final reach = math.min(court.width / 2 - 36, 270.0);
        return Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _CourtPainter(this, court, disc, Listenable.merge([_move, _blink]), _mode),
                  ),
                ),
              ),
            ),
            Positioned(
              top: pad.top,
              left: pad.left,
              right: pad.right,
              height: 64,
              child: _Header(onCup: widget.onCup, onAccount: widget.onAccount),
            ),
            for (final by in const [-1, 1])
              Positioned(
                left: middle.dx + by * reach - 26,
                top: middle.dy - 30,
                width: 52,
                height: 60,
                child: ArenaSlab(
                  key: Key(by < 0 ? 'arena_fewer' : 'arena_more'),
                  label: by < 0 ? 'Fewer players' : 'More players',
                  onTap: _mode.index + by < 0 || _mode.index + by >= ArenaMode.values.length ? null : () => _step(by),
                  child: CustomPaint(size: const Size.square(24), painter: _SignPainter(plus: by > 0)),
                ),
              ),
            Positioned(
              left: middle.dx - disc / 2,
              top: middle.dy - disc / 2,
              width: disc,
              height: disc + 10, // the pad is round; its base stands out below
              child: ArenaSlab(
                key: const Key('arena_play'),
                label: 'Play, ${_mode.spoken}',
                live: true,
                round: true,
                drop: 10,
                border: 5,
                pad: const Color(0xFFFFCB3D),
                shine: const Color(0xFFFFEAA1),
                depth: const Color(0xFFE0972A),
                onTap: () {
                  haptic(HapticWeight.medium);
                  GameAudio.sfx('pop');
                  widget.onPlay(_mode);
                },
                // Already as large as the disc allows, so it doesn't follow the text size.
                child: MediaQuery.withNoTextScaling(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Outlined(_mode.label, size: disc * .36, stroke: 8, height: .88),
                      Text('PLAY', style: TextStyle(fontFamily: _font, fontSize: disc * .29, height: 1, color: _ink)),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: pad.left + 12,
              right: pad.right + 12,
              bottom: pad.bottom + 12,
              height: net,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Row(
                    children: [
                      for (final (text, label, art, onTap) in [
                        ('Online', 'Play online with friends', artGlobe, widget.onOnline),
                        ('Wi-Fi', 'Play on the same Wi-Fi', artWifi, widget.onWifi),
                      ]) ...[
                        if (text == 'Wi-Fi') const SizedBox(width: 9),
                        Expanded(
                          child: SizedBox(
                            height: net,
                            child: ArenaSlab(
                              label: label,
                              onTap: () {
                                haptic(HapticWeight.selection);
                                onTap();
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ArenaIcon(art, size: 25),
                                  const SizedBox(width: 7),
                                  Text(text, style: const TextStyle(fontFamily: _font, fontSize: 23, height: 1.1, color: _ink)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _CourtPainter extends CustomPainter {
  final _ArenaHomeState s;
  final Rect court;
  final double disc;
  final ArenaMode mode;
  _CourtPainter(this.s, this.court, this.disc, Listenable repaint, this.mode) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final c = court.center, far = size.width + size.height;
    final poses = s._now, starts = s._slices;
    Offset point(double deg, double r) =>
        c + Offset(math.cos(deg * math.pi / 180), math.sin(deg * math.pi / 180)) * r;
    double end(int j) => j < 5 ? starts[j + 1] : starts[0] + 360;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var j = 0; j < 6; j++) {
      final a = starts[j], z = end(j);
      if (z - a < .05) continue;
      final n = math.max(1, ((z - a) / 30).ceil());
      final slice = Path()..moveTo(c.dx, c.dy);
      for (var q = 0; q <= n; q++) {
        final p = point(a + (z - a) * q / n, far);
        slice.lineTo(p.dx, p.dy);
      }
      slice.close();
      canvas.drawPath(slice, Paint()..color = poses[_clockwise[j]].floor);
    }
    final line = Paint()
      ..color = _cream
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7;
    for (var j = 0; j < 6; j++) {
      final width = end(j) - starts[j], before = j > 0 ? starts[j] - starts[j - 1] : starts[0] + 360 - starts[5];
      final team = mode == ArenaMode.teams && _clockwise[(j + 5) % 6] % 2 == _clockwise[j] % 2;
      if (width < 1 || width > 359 || (team && before > 1)) continue;
      canvas.drawLine(point(starts[j], disc / 2), point(starts[j], far), line);
    }
    canvas.drawCircle(c, disc * .66, line);

    final unit = math.min(court.width / 2 * .62, court.height / 2 * .36);
    for (var i = 0; i < 6; i++) {
      final p = poses[i];
      if (!p.there && s._move.isCompleted) continue;
      canvas.save();
      canvas.translate(c.dx + p.x * court.width / 2, c.dy + p.y * court.height / 2);
      canvas.rotate(p.turn * math.pi / 180);
      canvas.scale(unit * p.size / 73);
      canvas.translate(-36.5, -43);
      _toy(canvas, i, p.toy);
      canvas.restore();
    }
    canvas.restore();
  }

  void _toy(Canvas canvas, int i, Color tint) {
    void draw(List<FlatShape> art) => paintFlatShapes(canvas, art, tint);
    final wave = !mode.faceOff && (mode == ArenaMode.one || i == 2 || i == 5);
    canvas.drawOval(Rect.fromCenter(center: const Offset(37, 81), width: 60, height: 9), Paint()..color = _ink.withValues(alpha: .4));
    canvas.save();
    canvas.translate(74, 0);
    canvas.scale(-1, 1);
    draw(artToyArm);
    canvas.restore();
    draw(wave ? artToyWave : artToyArm);
    draw(artToyBody);
    if (mode.faceOff) draw(artToyFist);
    if (i > 2) draw(artToyFringe);
    final shut = 1 - math.sin(s._blink.value * math.pi) * .92;
    canvas.save();
    canvas.translate(0, 33 * (1 - shut));
    canvas.scale(1, shut);
    draw(artToyEyes);
    canvas.restore();
    draw(mode.faceOff ? artToyGame : (i.isOdd ? artToySmirk : artToyGrin));
  }

  @override
  bool shouldRepaint(_CourtPainter old) => old.court != court || old.disc != disc || old.mode != mode;
}

class _Header extends StatelessWidget {
  final VoidCallback onCup, onAccount;
  const _Header({required this.onCup, required this.onAccount});

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
        child: Row(
          children: [
            const Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: LogoName(height: 58),
              ),
            ),
            const SizedBox(width: 6),
            for (final (key, label, art, onTap) in [
              ('home_cup', 'My records', artCup, onCup),
              ('home_account', 'Account, settings and privacy', artPerson, onAccount),
            ]) ...[
              const SizedBox(width: 4),
              SizedBox(
                width: 48,
                height: 48,
                child: ArenaSlab(key: Key(key), label: label, colours: _tool, onTap: onTap, child: ArenaIcon(art)),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  static const _tool = (Color(0xFF2F7182), Color(0xFF4F94A2), Color(0xFF1F5262));
}

/// Letters with a thick dark outline. The outline is a second, unread copy behind them.
class Outlined extends StatelessWidget {
  final String text;
  final double size, stroke, height;
  const Outlined(this.text, {super.key, required this.size, required this.stroke, this.height = 1.1});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontFamily: _font, fontSize: size, height: height, letterSpacing: -.02 * size);
    return Stack(
      children: [
        ExcludeSemantics(
          child: RichText(
            textScaler: MediaQuery.textScalerOf(context),
            text: TextSpan(
              text: text,
              style: style.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = stroke
                  ..strokeJoin = StrokeJoin.round
                  ..color = _ink,
              ),
            ),
          ),
        ),
        Text(text, style: style.copyWith(color: _cream)),
      ],
    );
  }
}

/// A thick toy button: a pad standing on a dark base, which sinks under your finger.
class ArenaSlab extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final Widget child;
  final bool round, live;
  final double drop, border;
  final Color pad, shine, depth;
  ArenaSlab({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.round = false,
    this.live = false,
    this.drop = 5,
    this.border = 3,
    Color pad = _cream,
    Color shine = const Color(0xFFFFFAEA),
    Color depth = const Color(0xFFDCC38F),
    (Color, Color, Color)? colours,
  }) : pad = colours?.$1 ?? pad,
       shine = colours?.$2 ?? shine,
       depth = colours?.$3 ?? depth;
  @override
  State<ArenaSlab> createState() => _ArenaSlabState();
}

class _ArenaSlabState extends State<ArenaSlab> {
  var _down = false;
  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, on = w.onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      liveRegion: w.live,
      label: w.label,
      onTap: w.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _set(true) : null,
        onTapUp: on ? (_) => _set(false) : null,
        onTapCancel: () => _set(false),
        onTap: w.onTap,
        child: Opacity(
          opacity: on ? 1 : .35,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: _down ? w.drop - 1 : 0),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            builder: (context, sunk, child) => CustomPaint(
              painter: _SlabPainter(w, sunk),
              child: Padding(
                padding: EdgeInsets.fromLTRB(w.border + 2, w.border + sunk, w.border + 2, w.border + w.drop - sunk),
                child: child,
              ),
            ),
            child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: w.child)),
          ),
        ),
      ),
    );
  }
}

class _SlabPainter extends CustomPainter {
  final ArenaSlab w;
  final double sunk;
  const _SlabPainter(this.w, this.sunk);

  @override
  void paint(Canvas canvas, Size size) {
    final face = Rect.fromLTWH(0, sunk, size.width, size.height - w.drop);
    final r = w.round ? Radius.elliptical(face.width / 2, face.height / 2) : const Radius.circular(14);
    RRect box(Rect rect) => RRect.fromRectAndRadius(rect, r);
    canvas.drawRRect(box(Rect.fromLTRB(0, sunk, size.width, size.height)), Paint()..color = _ink);
    canvas.save();
    canvas.clipRRect(box(face));
    canvas.drawRect(face, Paint()..color = w.depth);
    canvas.drawRRect(box(face.translate(0, -w.border - 4)), Paint()..color = w.shine);
    canvas.drawRRect(
      box(Rect.fromLTRB(face.left, face.top + w.border + 3, face.right, face.bottom - w.border - 4)),
      Paint()..color = w.pad,
    );
    canvas.restore();
    canvas.drawRRect(
      box(face.deflate(w.border / 2)),
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = w.border,
    );
  }

  @override
  bool shouldRepaint(_SlabPainter old) => old.sunk != sunk || old.w.pad != w.pad;
}

class _SignPainter extends CustomPainter {
  final bool plus;
  const _SignPainter({required this.plus});
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = _ink
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;
    final m = size.width / 2;
    canvas.drawLine(Offset(3.5, m), Offset(size.width - 3.5, m), p);
    if (plus) canvas.drawLine(Offset(m, 3.5), Offset(m, size.height - 3.5), p);
  }

  @override
  bool shouldRepaint(_SignPainter old) => old.plus != plus;
}

/// A row of big picture buttons that slides up from the bottom. Pops the chosen index.
Future<int?> showArenaTray(BuildContext context, List<(String, List<FlatShape>, Key?)> items) =>
    showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF2A6172),
      shape: const Border(top: BorderSide(color: _ink, width: 6)),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 20, 14, 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (i, (label, art, key)) in items.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: SizedBox(
                      height: 112,
                      child: ArenaSlab(
                        key: key,
                        label: label,
                        onTap: () {
                          haptic(HapticWeight.selection);
                          Navigator.pop(context, i);
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ArenaIcon(art, size: 42),
                            const SizedBox(height: 8),
                            Text(label, style: const TextStyle(fontFamily: _font, fontSize: 22, height: 1.1, color: _ink)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
