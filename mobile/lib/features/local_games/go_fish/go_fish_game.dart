import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/ui/components.dart';
import '../../guess_person/models/gp_player.dart';
import '../shell/game_hud.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import '../shell/local_game_shell.dart' show ResultScope;
import '../shell/ticking_play.dart';
import '../party/party_widgets.dart' show GameTopBar;

const _ranks = ['A', '2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K'];
const _suits = ['♠', '♥', '♦', '♣'];
const _suitCol = [
  Color(0xFF1C1914),
  Color(0xFFE5261F),
  Color(0xFFE5261F),
  Color(0xFF1C1914),
];

class FishCard {
  const FishCard(this.suit, this.rank);
  final int suit, rank; // 0–3, 0–12
  @override
  bool operator ==(Object other) => other is FishCard && suit == other.suit && rank == other.rank;
  @override
  int get hashCode => Object.hash(suit, rank);
  String get label => '${_ranks[rank]}${_suits[suit]}';
}

/// Classic Go Fish with a standard 52-card deck. Two or three players are dealt
/// 7; four to six are dealt 5. Ask someone for a rank you hold. They hand over
/// every card of that rank and you ask again; if they have none, you draw from
/// the pond. Fishing the rank you asked lets you go again. Four of a rank become
/// a book. Most books wins.
class GoFishLogic extends LocalGameLogic {
  final int playerCount;
  final Random rng;
  late final List<List<FishCard>> hands;
  final List<FishCard> pond = [];
  late final List<List<int>> books;
  int turn = 0;
  bool goAgain = false;
  String? log;
  int? lastAskFrom, lastAskRank;
  bool justFished = false;

  GoFishLogic({required this.playerCount, Random? random})
      : rng = random ?? Random() {
    assert(playerCount >= 2 && playerCount <= 6);
    final deck = <FishCard>[
      for (var s = 0; s < 4; s++)
        for (var r = 0; r < 13; r++) FishCard(s, r)
    ]..shuffle(rng);
    final deal = playerCount <= 3 ? 7 : 5;
    hands = [
      for (var p = 0; p < playerCount; p++)
        [for (var i = 0; i < deal; i++) deck.removeLast()]
    ];
    pond.addAll(deck);
    books = [for (var p = 0; p < playerCount; p++) []];
    for (var p = 0; p < playerCount; p++) {
      _collectBooks(p);
    }
    log = 'Ask someone for a rank you hold';
  }

  @override
  bool get finished =>
      books.fold<int>(0, (s, b) => s + b.length) == 13 ||
      (pond.isEmpty && hands.every((h) => h.isEmpty));
  @override
  List<int> get scores {
    final counts = [for (final b in books) b.length];
    if (!finished) return List.filled(playerCount, 0);
    final best = counts.reduce(max);
    return [for (final c in counts) c == best ? max(1, c) : 0];
  }

  @override
  void update(int elapsedMs) {}

  List<int> ranksHeld(int p) =>
      {for (final c in hands[p]) c.rank}.toList()..sort();

  List<int> targets(int p) => [
        for (var i = 0; i < playerCount; i++)
          if (i != p && hands[i].isNotEmpty) i
      ];

  bool canAsk(int from, int to, int rank) =>
      !finished &&
      from == turn &&
      to != from &&
      hands[to].isNotEmpty &&
      hands[from].any((c) => c.rank == rank);

  /// [from] asks [to] for [rank]. Returns how many cards were taken (0 = go fish).
  int? ask(int from, int to, int rank) {
    if (forward('ask', [from, to, rank])) return null;
    if (!canAsk(from, to, rank)) return null;
    lastAskFrom = from;
    lastAskRank = rank;
    final taken = hands[to].where((c) => c.rank == rank).toList();
    justFished = false;
    if (taken.isNotEmpty) {
      hands[to].removeWhere((c) => c.rank == rank);
      hands[from].addAll(taken);
      _collectBooks(from);
      goAgain = !finished;
      log =
          'Got ${taken.length} ${_ranks[rank]}${taken.length == 1 ? '' : 's'} from Player ${to + 1}';
      if (!goAgain) _next();
      notifyListeners();
      return taken.length;
    }
    log = 'Go fish!';
    if (pond.isEmpty) {
      goAgain = false;
      _next();
      notifyListeners();
      return 0;
    }
    final c = pond.removeLast();
    hands[from].add(c);
    justFished = true;
    final lucky = c.rank == rank;
    _collectBooks(from);
    if (lucky && !finished) {
      goAgain = true;
      log = 'Fished a ${_ranks[rank]} — go again!';
    } else {
      goAgain = false;
      _next();
    }
    notifyListeners();
    return 0;
  }

  void _collectBooks(int p) {
    for (var r = 0; r < 13; r++) {
      if (hands[p].where((c) => c.rank == r).length == 4) {
        hands[p].removeWhere((c) => c.rank == r);
        books[p].add(r);
        log = 'Player ${p + 1} laid down ${_ranks[r]}s';
      }
    }
  }

  void _next() {
    if (finished) return;
    var n = turn;
    for (var i = 0; i < playerCount; i++) {
      n = (n + 1) % playerCount;
      if (hands[n].isNotEmpty || pond.isNotEmpty) {
        turn = n;
        // Empty hand with cards in the pond: draw one to stay in.
        if (hands[n].isEmpty && pond.isNotEmpty) {
          hands[n].add(pond.removeLast());
          _collectBooks(n);
        }
        return;
      }
    }
  }
}

final goFishInfo = LocalGameInfo(
  id: 'go_fish',
  title: 'Go Fish',
  emoji: '🎣',
  color: const Color(0xFF0B6FCB),
  tagline: 'Ask for ranks, fish the pond, collect four of a kind!',
  rules: const [
    'A standard 52-card deck. Two or three players get 7 cards; four to six get 5.',
    'On your turn, ask another player for a rank you already hold. They must give you every card of that rank, and you ask again.',
    'If they have none, go fish: draw one from the pond. If it is the rank you asked for, you go again.',
    'Four of a rank make a book. When the cards run out, the most books wins.',
  ],
  scoreUnit: 'books',
  splitScreen: false,
  minPlayers: 2,
  maxPlayers: 6,
  bot: botFor<GoFishLogic>((g, b, now) {
    if (g.finished || g.turn != b.seat) return;
    final ranks = g.ranksHeld(b.seat);
    final targets = g.targets(b.seat);
    if (ranks.isEmpty || targets.isEmpty) return;
    if (!b.thinkFirst((g.books.expand((x) => x).length, g.hands[b.seat].length), now, 450, 1000)) {
      return;
    }
    ranks.sort((a, c) => g.hands[b.seat]
        .where((x) => x.rank == c)
        .length
        .compareTo(g.hands[b.seat].where((x) => x.rank == a).length));
    final rank = ranks.last;
    g.ask(b.seat, b.pick(targets), rank);
  }),
  play: (players, onFinished) => TickingPlay<GoFishLogic>(
    create: () => GoFishLogic(playerCount: players.length),
    onFinished: onFinished,
    builder: (context, g) => _GoFishTable(players: players, g: g),
  ),
);

class _GoFishTable extends StatefulWidget {
  final List<GpPlayer> players;
  final GoFishLogic g;
  const _GoFishTable({required this.players, required this.g});
  @override
  State<_GoFishTable> createState() => _GoFishTableState();
}

class _GoFishTableState extends State<_GoFishTable> {
  int? _askWhom;
  int? _askRank;

  @override
  Widget build(BuildContext context) {
    final g = widget.g, players = widget.players;
    ResultScope.of(context)?.subtitle = g.finished
        ? 'Most books: ${g.books.map((b) => b.length).reduce(max)}'
        : null;
    return Container(
      color: const Color(0xFF1C1B19),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(children: [
          GameTopBar(
              title: 'Go Fish',
              subtitle: g.finished
                  ? 'Game over'
                  : '${possessive(players[g.turn].name)} turn'
                      '${g.log == null ? '' : ' · ${g.log}'}',
            ),
            const SizedBox(height: 6),
            Expanded(
              child: SingleChildScrollView(
                child: Column(children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < players.length; i++)
                  GestureDetector(
                    onTap: !g.finished &&
                            i != g.turn &&
                            g.hands[i].isNotEmpty
                        ? () => setState(() => _askWhom = i)
                        : null,
                    child: Container(
                      width: players.length >= 5 ? 56 : (players.length >= 4 ? 80 : 96),
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2C2A27),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _askWhom == i
                              ? const Color(0xFFFFD23F)
                              : (i == g.turn
                                  ? const Color(0xFFFFD23F)
                                  : const Color(0x33D9D2C5)),
                          width: i == g.turn || _askWhom == i ? 2 : 1,
                        ),
                      ),
                      child: Column(children: [
                        Text(players[i].name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Color(0xFFF3EFE6),
                                fontWeight: FontWeight.w800,
                                fontSize: 12)),
                        Text('${g.hands[i].length} cards',
                            style: const TextStyle(
                                color: Color(0xFFD9D2C5), fontSize: 11)),
                        Text('${g.books[i].length} books',
                            style: const TextStyle(
                                color: Color(0xFFFFD23F),
                                fontWeight: FontWeight.w800,
                                fontSize: 11)),
                      ]),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Pond: ${g.pond.length}',
              style: const TextStyle(
                  color: Color(0xFFD9D2C5), fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (!g.finished && g.ranksHeld(g.turn).isNotEmpty)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                children: [
                  for (final r in g.ranksHeld(g.turn))
                    ChoiceChip(
                      label: Text(_ranks[r],
                          style: const TextStyle(fontWeight: FontWeight.w900)),
                      selected: _askRank == r,
                      onSelected: (_) => setState(() => _askRank = r),
                      selectedColor: const Color(0xFFFFD23F),
                      backgroundColor: const Color(0xFF2C2A27),
                      labelStyle: TextStyle(
                          color: _askRank == r
                              ? const Color(0xFF1C1914)
                              : const Color(0xFFF3EFE6)),
                    ),
                ],
              ),
            if (!g.finished)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                child: GoldButton(
                  'Ask',
                  height: 52,
                  onPressed: _askWhom != null &&
                          _askRank != null &&
                          g.canAsk(g.turn, _askWhom!, _askRank!)
                      ? () {
                          g.ask(g.turn, _askWhom!, _askRank!);
                          setState(() {
                            _askWhom = null;
                            _askRank = null;
                          });
                        }
                      : null,
                ),
              ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            _hand(g),
        ]),
      ),
    );
  }

  Widget _hand(GoFishLogic g) {
    final cards = List<FishCard>.of(g.hands[g.turn])
      ..sort((a, c) => a.rank != c.rank ? a.rank.compareTo(c.rank) : a.suit.compareTo(c.suit));
    return SizedBox(
      height: 100,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final c in cards)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: GestureDetector(
                onTap: () => setState(() => _askRank = c.rank),
                child: _PlayingCard(c, width: 62),
              ),
            ),
        ],
      ),
    );
  }
}


void _paintSuit(Canvas canvas, Offset c, double s, int suit, Color col) {
  final p = Paint()..color = col..style = PaintingStyle.fill;
  final path = Path();
  switch (suit) {
    case 0: // spade
      path.moveTo(c.dx, c.dy - s);
      path.cubicTo(c.dx + s * 0.95, c.dy - s * 0.1, c.dx + s * 0.7, c.dy + s * 0.15,
          c.dx, c.dy + s * 0.35);
      path.cubicTo(c.dx - s * 0.7, c.dy + s * 0.15, c.dx - s * 0.95, c.dy - s * 0.1,
          c.dx, c.dy - s);
      path.addOval(Rect.fromCircle(center: Offset(c.dx - s * 0.38, c.dy + s * 0.05), radius: s * 0.42));
      path.addOval(Rect.fromCircle(center: Offset(c.dx + s * 0.38, c.dy + s * 0.05), radius: s * 0.42));
      final stem = Path()
        ..moveTo(c.dx, c.dy + s * 0.1)
        ..lineTo(c.dx + s * 0.32, c.dy + s)
        ..lineTo(c.dx - s * 0.32, c.dy + s)
        ..close();
      canvas.drawPath(path, p);
      canvas.drawPath(stem, p);
      return;
    case 1: // heart
      path.addOval(Rect.fromCircle(center: Offset(c.dx - s * 0.38, c.dy - s * 0.15), radius: s * 0.48));
      path.addOval(Rect.fromCircle(center: Offset(c.dx + s * 0.38, c.dy - s * 0.15), radius: s * 0.48));
      path.moveTo(c.dx - s * 0.82, c.dy - s * 0.05);
      path.lineTo(c.dx, c.dy + s);
      path.lineTo(c.dx + s * 0.82, c.dy - s * 0.05);
      path.close();
      canvas.drawPath(path, p);
      return;
    case 2: // diamond
      path.moveTo(c.dx, c.dy - s);
      path.lineTo(c.dx + s * 0.7, c.dy);
      path.lineTo(c.dx, c.dy + s);
      path.lineTo(c.dx - s * 0.7, c.dy);
      path.close();
      canvas.drawPath(path, p);
      return;
    default: // club
      canvas.drawCircle(Offset(c.dx, c.dy - s * 0.38), s * 0.42, p);
      canvas.drawCircle(Offset(c.dx - s * 0.42, c.dy + s * 0.12), s * 0.42, p);
      canvas.drawCircle(Offset(c.dx + s * 0.42, c.dy + s * 0.12), s * 0.42, p);
      canvas.drawCircle(c, s * 0.22, p);
      final stem = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + s * 0.32, c.dy + s)
        ..lineTo(c.dx - s * 0.32, c.dy + s)
        ..close();
      canvas.drawPath(stem, p);
  }
}

class _PlayingCard extends StatelessWidget {
  final FishCard card;
  final double width;
  const _PlayingCard(this.card, {this.width = 62});
  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: card.label,
      child: CustomPaint(
        size: Size(width, width * 1.4),
        painter: _PlayingCardPainter(card),
      ),
    );
  }
}

class _PlayingCardPainter extends CustomPainter {
  final FishCard card;
  _PlayingCardPainter(this.card);
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(size.width * 0.1));
    canvas.drawRRect(r.shift(const Offset(0, 2)), Paint()..color = const Color(0x33000000));
    canvas.drawRRect(r, Paint()..color = const Color(0xFFF8F4EC));
    canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFB8A98A));
    final col = _suitCol[card.suit];
    void rank(Offset at, double s) {
      final tp = TextPainter(
          text: TextSpan(
              text: _ranks[card.rank],
              style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontWeight: FontWeight.w800,
                  fontSize: s,
                  color: col,
                  height: 1)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }

    void suitAt(Offset at, double s) => _paintSuit(canvas, at, s, card.suit, col);

    void index(Offset at, double s) {
      rank(at, s);
      suitAt(at + Offset(0, s * 0.72), s * 0.62);
    }

    index(Offset(size.width * 0.22, size.height * 0.16), size.width * 0.26);
    suitAt(Offset(size.width * 0.5, size.height * 0.52), size.width * 0.28);
    canvas.save();
    canvas.translate(size.width * 0.78, size.height * 0.84);
    canvas.rotate(pi);
    index(Offset.zero, size.width * 0.26);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlayingCardPainter old) => old.card != card;
}
