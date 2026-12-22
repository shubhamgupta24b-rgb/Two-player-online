import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/ui/components.dart';
import '../../guess_person/models/gp_player.dart';
import '../shell/corner_pods.dart';
import '../shell/game_hud.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import '../shell/local_game_shell.dart' show ResultScope;
import '../shell/ticking_play.dart';
import '../party/party_widgets.dart' show GameTopBar;

/// Kalah (universal Mancala): six pits a side, four glass stones each, a store
/// at each end. Sow counter-clockwise, skip the opponent's store. Last stone in
/// your store earns an extra turn. Last stone in your empty pit captures that
/// stone and the opposite pit into your store. When one side is empty, leftover
/// stones go to their owner's store. Higher store wins.
class MancalaLogic extends LocalGameLogic {
  /// 0–5 P0 pits, 6 P0 store, 7–12 P1 pits, 13 P1 store.
  final List<int> pits = List<int>.from(_start);
  int turn = 0;
  int? winner;
  bool draw = false;
  int? lastSown;
  final List<int> highlight = [];

  static const _start = [4, 4, 4, 4, 4, 4, 0, 4, 4, 4, 4, 4, 4, 0];

  int store(int p) => p == 0 ? 6 : 13;
  List<int> side(int p) => p == 0 ? [0, 1, 2, 3, 4, 5] : [7, 8, 9, 10, 11, 12];
  int opposite(int i) => 12 - i;
  bool isOwnPit(int p, int i) => side(p).contains(i);

  @override
  bool get finished => winner != null || draw;
  @override
  List<int> get scores => [
        pits[6],
        pits[13],
      ];
  @override
  void update(int elapsedMs) {}

  bool canSow(int pit) =>
      !finished && isOwnPit(turn, pit) && pits[pit] > 0;

  /// Sows [pit] for the current player. Returns false if the move is illegal.
  bool sow(int pit) {
    if (forward('sow', [pit])) return false;
    if (!canSow(pit)) return false;
    var n = pits[pit];
    pits[pit] = 0;
    highlight
      ..clear()
      ..add(pit);
    var i = pit;
    final skip = store(1 - turn);
    while (n > 0) {
      i = (i + 1) % 14;
      if (i == skip) continue;
      pits[i]++;
      n--;
    }
    lastSown = i;
    highlight.add(i);
    var extra = false;
    if (i == store(turn)) {
      extra = true;
    } else if (isOwnPit(turn, i) && pits[i] == 1) {
      final opp = opposite(i);
      if (pits[opp] > 0) {
        pits[store(turn)] += pits[opp] + 1;
        pits[opp] = 0;
        pits[i] = 0;
        highlight.addAll([opp, store(turn)]);
      }
    }
    _maybeEnd();
    if (!finished && !extra) turn = 1 - turn;
    notifyListeners();
    return true;
  }

  void _maybeEnd() {
    final empty0 = side(0).every((i) => pits[i] == 0);
    final empty1 = side(1).every((i) => pits[i] == 0);
    if (!empty0 && !empty1) return;
    if (empty0) {
      for (final i in side(1)) {
        pits[13] += pits[i];
        pits[i] = 0;
      }
    } else {
      for (final i in side(0)) {
        pits[6] += pits[i];
        pits[i] = 0;
      }
    }
    if (pits[6] > pits[13]) {
      winner = 0;
    } else if (pits[13] > pits[6]) {
      winner = 1;
    } else {
      draw = true;
    }
  }
}

final mancalaInfo = LocalGameInfo(
  id: 'mancala',
  title: 'Mancala',
  emoji: '🌿',
  color: const Color(0xFF8B5A2B),
  tagline: 'Sow stones, capture pits, fill your store!',
  rules: const [
    'Each player has six pits with four stones and a store on their right.',
    'Pick one of your pits and drop its stones one by one counter-clockwise, skipping the other store.',
    'If your last stone lands in your store, you play again.',
    'If it lands in one of your empty pits, you capture that stone and the stones opposite, into your store.',
    'When a player has no stones left to sow, the other keeps what remains. Most stones in a store wins.',
  ],
  scoreUnit: 'stones',
  splitScreen: false,
  minPlayers: 2,
  maxPlayers: 2,
  bot: botFor<MancalaLogic>((g, b, now) {
    if (g.finished || g.turn != b.seat) return;
    final open = [for (final i in g.side(b.seat)) if (g.pits[i] > 0) i];
    if (open.isEmpty) return;
    if (!b.thinkFirst(List.of(g.pits), now, 450, 1000)) return;
    int score(int pit) {
      // Prefer an extra turn, then a capture, then stones delivered to the store.
      final copy = List<int>.of(g.pits);
      var n = copy[pit];
      copy[pit] = 0;
      var i = pit;
      final skip = g.store(1 - b.seat);
      while (n > 0) {
        i = (i + 1) % 14;
        if (i == skip) continue;
        copy[i]++;
        n--;
      }
      var s = copy[g.store(b.seat)] * 3;
      if (i == g.store(b.seat)) s += 20;
      if (g.isOwnPit(b.seat, i) && copy[i] == 1 && copy[g.opposite(i)] > 0) {
        s += 12 + copy[g.opposite(i)];
      }
      return s;
    }

    open.sort((a, c) => score(c).compareTo(score(a)));
    g.sow(b.chance(0.15) ? b.pick(open) : open.first);
  }),
  play: (players, onFinished) => TickingPlay<MancalaLogic>(
    create: () => MancalaLogic(),
    onFinished: onFinished,
    builder: (context, g) => _MancalaBoard(players: players, g: g),
  ),
);

const _wood = [Color(0xFF6B3F22), Color(0xFF3E2414)];
const _rim = Color(0xFFD69200);
const _marbles = [
  Color(0xFFE5261F),
  Color(0xFF0B6FCB),
  Color(0xFF2BA84A),
  Color(0xFFFFCC00),
  Color(0xFF9B5DE5),
  Color(0xFFFF8C42),
];

class _MancalaBoard extends StatelessWidget {
  final List<GpPlayer> players;
  final MancalaLogic g;
  const _MancalaBoard({required this.players, required this.g});

  @override
  Widget build(BuildContext context) {
    ResultScope.of(context)?.subtitle = g.winner != null
        ? '${players[g.winner!].name} wins'
        : (g.draw ? 'The stores are tied' : null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.s, Space.xs, Space.s, Space.l),
      child: Column(children: [
        GameTopBar(
          title: 'Mancala',
          subtitle: g.finished
              ? (g.draw
                  ? 'Draw'
                  : '${players[g.winner!].name} wins ${g.pits[g.store(g.winner!)]}-${g.pits[g.store(1 - g.winner!)]}')
              : '${possessive(players[g.turn].name)} turn',
        ),
        const SizedBox(height: Space.s),
        Expanded(
          child: CornerPodsAround(
            players: players,
            seats: CornerSeats.facing(2),
            turn: g.finished ? null : g.turn,
            tag: (i) => g.winner == i ? 'WINNER' : null,
            action: (i) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${g.pits[g.store(i)]}',
                    style: const TextStyle(
                        color: Color(0xFFFFD23F),
                        fontFamily: Fonts.display,
                        fontWeight: FontWeight.w900,
                        fontSize: 20)),
                TurnBadge(active: !g.finished && i == g.turn),
              ],
            ),
            board: Center(
              child: AspectRatio(
                aspectRatio: 2.15,
                child: CustomPaint(
                  painter: _MancalaPainter(g),
                  child: LayoutBuilder(builder: (context, c) {
                    return Stack(children: [
                      for (final i in [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12])
                        Positioned.fromRect(
                          rect: _MancalaPainter.pitRect(Size(c.maxWidth, c.maxHeight), i),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => g.sow(i),
                            child: Semantics(
                              button: true,
                              enabled: g.canSow(i),
                              label: 'Pit ${i < 6 ? i + 1 : i - 6} with ${g.pits[i]} stones',
                            ),
                          ),
                        ),
                    ]);
                  }),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _MancalaPainter extends CustomPainter {
  final MancalaLogic g;
  _MancalaPainter(this.g);

  static Rect pitRect(Size size, int i) {
    final w = size.width, h = size.height;
    final pad = w * 0.015;
    final storeW = w * 0.14;
    final innerL = storeW + pad * 2;
    final innerW = w - storeW * 2 - pad * 4;
    final pitW = innerW / 6;
    final pitH = (h - pad * 3) / 2;
    if (i <= 5) {
      final x = innerL + i * pitW;
      return Rect.fromLTWH(x + pad, pad * 2 + pitH, pitW - pad * 2, pitH - pad);
    }
    // P1 pits run right-to-left along the top so they sit opposite P0.
    final k = 12 - i;
    final x = innerL + k * pitW;
    return Rect.fromLTWH(x + pad, pad, pitW - pad * 2, pitH - pad);
  }

  static Rect storeRect(Size size, int p) {
    final w = size.width, h = size.height;
    final pad = w * 0.02;
    final storeW = w * 0.14;
    if (p == 0) {
      return Rect.fromLTWH(w - storeW - pad, pad * 2, storeW, h - pad * 4);
    }
    return Rect.fromLTWH(pad, pad * 2, storeW, h - pad * 4);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final board = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(size.height * 0.18));
    canvas.drawRRect(
        board,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: _wood,
          ).createShader(Offset.zero & size));
    canvas.drawRRect(
        board.deflate(size.width * 0.008),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.01
          ..color = _rim);
    void bowl(Rect r, int count, {bool store = false, bool lit = false}) {
      final rr = RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide * 0.45));
      canvas.drawRRect(
          rr,
          Paint()
            ..color = lit
                ? const Color(0xFF5A3A22)
                : const Color(0xFF2A160C));
      canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = lit ? const Color(0xFFFFD23F) : const Color(0x66D69200));
      final rad = min(r.width, r.height) * (store ? 0.07 : 0.125);
      final spread = min(r.width, r.height) * (store ? 0.28 : 0.26);
      for (var n = 0; n < count; n++) {
        final a = n * 2.199 + 0.35;
        final ring = n == 0 ? 0.35 : (0.85 + (n ~/ 6) * 0.35);
        final cx = r.center.dx + cos(a) * spread * ring;
        final cy = r.center.dy - r.height * 0.06 + sin(a) * spread * ring * 0.85;
        final col = _marbles[n % _marbles.length];
        canvas.drawCircle(Offset(cx, cy + 1), rad, Paint()..color = const Color(0x66000000));
        canvas.drawCircle(
            Offset(cx, cy),
            rad,
            Paint()
              ..shader = RadialGradient(
                center: const Alignment(-0.35, -0.4),
                colors: [Color.lerp(col, Colors.white, 0.55)!, col],
              ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: rad)));
      }
      final tp = TextPainter(
          text: TextSpan(
              text: '$count',
              style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontWeight: FontWeight.w800,
                  fontSize: store ? r.width * 0.28 : r.height * 0.22,
                  color: const Color(0xFFF3EFE6))),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(r.center.dx - tp.width / 2, r.bottom - tp.height - 2));
      tp.dispose();
    }

    for (final i in [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12]) {
      bowl(pitRect(size, i), g.pits[i], lit: g.canSow(i) || g.highlight.contains(i));
    }
    bowl(storeRect(size, 0), g.pits[6], store: true, lit: g.highlight.contains(6));
    bowl(storeRect(size, 1), g.pits[13], store: true, lit: g.highlight.contains(13));
  }

  @override
  bool shouldRepaint(_MancalaPainter old) => true;
}
