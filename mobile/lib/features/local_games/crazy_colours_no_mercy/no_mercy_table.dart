// Crazy Colours: No Mercy table screen: one device, 2-4 seats, any seat can
// be a person (pass-and-play) or a computer.
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'no_mercy_ai.dart';
import 'no_mercy_logic.dart';

const nmColours = {
  NmColour.red: Color(0xFFE5261F),
  NmColour.yellow: Color(0xFFFFCC00),
  NmColour.green: Color(0xFF2BA84A),
  NmColour.blue: Color(0xFF0B6FCB),
};
const nmWild = Color(0xFF2C2C36);
const nmAccent = Color(0xFFFFCC00);
const nmDanger = Color(0xFFFF4D6D);

/// Colour-blind marks (shape + letter) used on the picker and colour ring.
const nmMarks = {
  NmColour.red: '▲ R',
  NmColour.yellow: '★ Y',
  NmColour.green: '◆ G',
  NmColour.blue: '● B',
};

String nmAsset(NmCard c) {
  final face = switch (c.face) {
    NmFace.skip => 'skip',
    NmFace.reverse => 'reverse',
    NmFace.draw2 => 'draw2',
    NmFace.draw4 => 'draw4',
    NmFace.discardAll => 'discard_all',
    NmFace.skipEveryone => 'skip_everyone',
    NmFace.wildReverseDraw4 => 'wild_reverse_draw4',
    NmFace.wildDraw6 => 'wild_draw6',
    NmFace.wildDraw10 => 'wild_draw10',
    NmFace.wildRoulette => 'wild_colour_roulette',
    _ => '${c.face.number}',
  };
  if (c.isWild) return 'assets/crazy_colours/$face.png';
  return 'assets/crazy_colours/${c.colour!.name}_$face.png';
}

class NmSeat {
  const NmSeat(this.name, {this.computer = false});
  final String name;
  final bool computer;
}

class NmCardView extends StatelessWidget {
  const NmCardView({
    super.key,
    this.card,
    this.width = 64,
    this.back,
    this.dim = false,
  });
  final NmCard? card; // null = face down
  final double width;
  final String? back;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final path = card == null ? back! : nmAsset(card!);
    Widget img = Image.asset(
      path,
      width: width,
      height: width * 1.4,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => _fallback(),
    );
    if (dim) {
      img = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.30, 0.10, 0.02, 0, 0, //
          0.05, 0.35, 0.02, 0, 0, //
          0.05, 0.10, 0.27, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
        child: img,
      );
    }
    return Semantics(
      label: card?.name ?? 'Face-down card',
      child: SizedBox(width: width, height: width * 1.4, child: img),
    );
  }

  Widget _fallback() {
    final c = card;
    return Container(
      decoration: BoxDecoration(
        color: c == null || c.isWild ? nmWild : nmColours[c.colour],
        borderRadius: BorderRadius.circular(width * 0.09),
      ),
      alignment: Alignment.center,
      child: Text(
        c?.face.label ?? '',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: width * 0.2,
        ),
      ),
    );
  }
}

class NoMercyTable extends StatefulWidget {
  const NoMercyTable({
    super.key,
    required this.seats,
    this.onFinished,
    this.seed,
    this.paused,
    this.header,
    this.game,
    this.localSeat,
  });

  final List<NmSeat> seats;

  /// Called once when the hand ends: winner seat, points scored, final game.
  final void Function(int winner, int points, NoMercyGame game)? onFinished;
  final int? seed;

  /// The shell's pause menu: computers wait while it is open.
  final ValueListenable<bool>? paused;

  /// Optional top bar (the shell's pause / help buttons).
  final Widget? header;

  /// Online play (Play online / Same Wi-Fi): the game is run by the room host
  /// and mirrored on this phone, and [localSeat] is this phone's own seat.
  /// No computer seats, no pass-the-phone cover: every player holds their own
  /// hand, and moves go to the host through the game's overridden actions.
  final NoMercyGame? game;
  final int? localSeat;

  @override
  State<NoMercyTable> createState() => _NoMercyTableState();
}

class _NoMercyTableState extends State<NoMercyTable> {
  late NoMercyGame g;
  late NoMercyAi ai;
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
    NmPhase.chooseColour ||
    NmPhase.chooseSwapTarget ||
    NmPhase.rouletteColour => g.chooser!,
    _ => g.current,
  };

  @override
  void initState() {
    super.initState();
    final rng = widget.seed == null ? Random() : Random(widget.seed);
    ai = NoMercyAi(rng);
    g = widget.game ?? NoMercyGame(
      players: [
        for (final s in widget.seats) NmPlayer(s.name, isComputer: s.computer),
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
  void didUpdateWidget(covariant NoMercyTable oldWidget) {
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
    const felt = Color(0xFF4A1022);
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
    final meter = n >= 20
        ? nmDanger
        : n >= 15
        ? const Color(0xFFFFB800)
        : const Color(0xFF2BC48D);
    return Container(
      constraints: const BoxConstraints(maxWidth: 110),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active ? nmAccent : Colors.white24,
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
          if (p.eliminated)
            const Text(
              'KO',
              style: TextStyle(
                color: nmDanger,
                fontWeight: FontWeight.w900,
                fontSize: 20,
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                NmCardView(back: _back, width: 18),
                const SizedBox(width: 4),
                Text(
                  '$n',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
                if (p.hand.length == 1 && p.declared)
                  const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Text(
                      'ONE!',
                      style: TextStyle(
                        color: nmAccent,
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          if (!p.eliminated) ...[
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (n / g.rules.mercyLimit).clamp(0.0, 1.0),
                minHeight: 5,
                color: meter,
                backgroundColor: Colors.white12,
              ),
            ),
          ],
          if (g.catchable == s && _canSomeHumanCatch(s))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _smallButton('Catch!', nmDanger, () => _catch(s)),
            ),
        ],
      ),
    );
  }

  bool _canSomeHumanCatch(int offender) =>
      _humans.any((h) => h != offender && !g.players[h].eliminated);

  void _catch(int offender) {
    final by = _humans.firstWhere(
      (h) => h != offender && !g.players[h].eliminated,
      orElse: () => -1,
    );
    if (by < 0) return;
    // Prefer the viewer as the catcher.
    final who = (_viewer != null && _viewer != offender) ? _viewer! : by;
    _do(() => g.catchOne(who));
  }

  String get _back => 'assets/crazy_colours/back_nomercy.png';

  Widget _centre() {
    final colour = nmColours[g.activeColour]!;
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
                      NmCardView(back: _back, width: 80),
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
                    child: NmCardView(card: g.top, width: 80),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Colour: ${g.activeColour.label}  ${nmMarks[g.activeColour]}',
              style: TextStyle(
                color: colour,
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
            if (g.pendingDraw > 0)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: nmDanger,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '+${g.pendingDraw}  ·  play +${g.lastDrawValue} or higher',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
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
        NmPhase.play when you && g.pendingDraw > 0 =>
          'Stack a draw card or take +${g.pendingDraw}',
        _ => '$name turn',
      };
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: nmAccent,
          fontWeight: FontWeight.w900,
          fontSize: 18,
        ),
      ),
    );
  }

  List<NmCard> _sorted(List<NmCard> hand) => [...hand]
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
    if (p.eliminated) {
      return SizedBox(
        height: hh,
        child: const Center(
          child: Text(
            'Knocked out by the Mercy Rule',
            style: TextStyle(color: nmDanger, fontWeight: FontWeight.w900),
          ),
        ),
      );
    }
    final myTurn = !g.isOver && _actor == v && g.phase == NmPhase.play;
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

  Widget _handCard(NmCard c, bool legal, bool myTurn) {
    final lifted = _lifted == c.id;
    return GestureDetector(
      key: ValueKey('nm-hand-${c.id}'),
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
          child: NmCardView(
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
    if (mine && g.canTakeStack(v)) {
      buttons.add(
        _bigButton(
          'Take +${g.pendingDraw}',
          nmDanger,
          () => _do(() => g.takeStack(v)),
        ),
      );
    }
    final p = g.players[v];
    final oneReady =
        !p.declared &&
        !p.eliminated &&
        (p.hand.length == 1 || (p.hand.length == 2 && mine));
    return SizedBox(
      height: 72,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ...buttons.expand((b) => [b, const SizedBox(width: 12)]),
          _NmOneButton(
            pulse: oneReady,
            onTap: oneReady ? () => _do(() => g.callOne(v)) : null,
          ),
        ],
      ),
    );
  }

  Widget _bigButton(String label, Color c, VoidCallback onTap) =>
      ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: c,
          foregroundColor: c == Colors.white ? Colors.black : Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
        ),
        child: Text(label),
      );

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
      case NmPhase.chooseColour:
        return [_colourPicker('Pick a colour', (c) => g.chooseColour(v, c))];
      case NmPhase.rouletteColour:
        return [
          _colourPicker(
            'Colour Roulette! Pick a colour, then flip until it shows',
            (c) => g.chooseColour(v, c),
          ),
        ];
      case NmPhase.chooseSwapTarget:
        return [_swapPicker(v)];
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

  Widget _colourPicker(String title, bool Function(NmColour) pick) {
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
              for (final c in NmColour.values)
                Semantics(
                  button: true,
                  label: c.label,
                  child: GestureDetector(
                    onTap: () => _do(() => pick(c)),
                    child: Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        color: nmColours[c],
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white,
                          width: c == best ? 4 : 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        nmMarks[c]!,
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

  Widget _swapPicker(int v) {
    return _scrim(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Swap hands with…',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < g.players.length; i++)
            if (i != v && !g.players[i].eliminated)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _bigButton(
                  '${g.players[i].name} · ${g.players[i].hand.length} cards',
                  Colors.white,
                  () => _do(() => g.chooseSwapTarget(v, i)),
                ),
              ),
        ],
      ),
    );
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
                  nmDanger,
                  () => _do(() => g.catchOne(_viewer!)),
                ),
              ),
            _bigButton(
              'Tap when ready',
              nmAccent,
              () => setState(() => _curtain = false),
            ),
          ],
        ),
      ),
    );
  }
}

class _NmOneButton extends StatefulWidget {
  const _NmOneButton({required this.pulse, this.onTap});
  final bool pulse;
  final VoidCallback? onTap;
  @override
  State<_NmOneButton> createState() => _NmOneButtonState();
}

class _NmOneButtonState extends State<_NmOneButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didUpdateWidget(covariant _NmOneButton old) {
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
                color: widget.onTap == null ? Colors.white24 : nmAccent,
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
