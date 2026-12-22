import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/ui/components.dart';
import '../../guess_person/models/gp_player.dart';
import '../shell/game_hud.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import '../shell/local_game_shell.dart' show ResultScope;
import '../shell/ticking_play.dart';

/// A double-six bone. [a] and [b] are pip counts 0–6; the tile may be played
/// flipped so [a] or [b] meets the chain.
class Bone {
  const Bone(this.a, this.b);
  final int a, b;
  bool get isDouble => a == b;
  int get pips => a + b;
  bool matches(int end) => a == end || b == end;
  int other(int end) => a == end ? b : a;
  @override
  bool operator ==(Object other) => other is Bone && a == other.a && b == other.b;
  @override
  int get hashCode => Object.hash(a, b);
  @override
  String toString() => '[$a|$b]';
}

/// Draw-game Dominoes (block if the boneyard is empty): 2 players take 7 tiles,
/// 3–4 players take 5. Play matching an open end, or draw until you can. First
/// to empty a hand wins the pips left in the others. A blocked table awards
/// the lowest remaining pip total.
class DominoesLogic extends LocalGameLogic {
  final int playerCount;
  final Random rng;
  late final List<List<Bone>> hands;
  final List<Bone> boneyard = [];
  final List<Bone> chain = [];
  int left = 0, right = 0;
  int turn = 0;
  int? winner;
  bool blocked = false;
  String? prompt;

  DominoesLogic({required this.playerCount, Random? random})
      : rng = random ?? Random() {
    assert(playerCount >= 2 && playerCount <= 4);
    final deck = <Bone>[
      for (var a = 0; a <= 6; a++)
        for (var b = a; b <= 6; b++) Bone(a, b)
    ]..shuffle(rng);
    final deal = playerCount == 2 ? 7 : 5;
    hands = [
      for (var p = 0; p < playerCount; p++)
        [for (var i = 0; i < deal; i++) deck.removeLast()]
    ];
    boneyard.addAll(deck);
    // Highest double starts, otherwise the highest tile.
    var starter = 0;
    Bone? open;
    for (var p = 0; p < playerCount; p++) {
      for (final t in hands[p]) {
        if (open == null ||
            (t.isDouble && (!open.isDouble || t.a > open.a)) ||
            (!open.isDouble && !t.isDouble && t.pips > open.pips)) {
          open = t;
          starter = p;
        }
      }
    }
    turn = starter;
    hands[starter].remove(open!);
    chain.add(open);
    left = open.a;
    right = open.b;
    prompt = '${_who(starter)} started with $open';
    _advanceIfNeeded();
  }


  String _who(int p) => 'Player ${p + 1}';

  @override
  bool get finished => winner != null || blocked;
  @override
  List<int> get scores {
    if (winner == null) {
      if (!blocked) return List.filled(playerCount, 0);
      final totals = [for (final h in hands) h.fold<int>(0, (s, t) => s + t.pips)];
      final best = totals.reduce(min);
      return [for (final t in totals) t == best ? 1 : 0];
    }
    final taken = [
      for (var i = 0; i < playerCount; i++)
        if (i != winner)
          hands[i].fold<int>(0, (s, t) => s + t.pips)
    ].fold<int>(0, (s, n) => s + n);
    return [
      for (var i = 0; i < playerCount; i++) i == winner ? max(1, taken) : 0
    ];
  }

  @override
  void update(int elapsedMs) {}

  int endValue(bool onLeft) => onLeft ? left : right;

  List<Bone> playable(int p) => [
        for (final t in hands[p])
          if (t.matches(left) || t.matches(right)) t
      ];

  bool get canDraw =>
      !finished && playable(turn).isEmpty && boneyard.isNotEmpty;

  bool play(Bone tile, {required bool onLeft}) {
    if (forward('play', [tile.a, tile.b, onLeft ? 1 : 0])) return false;
    if (finished || !hands[turn].contains(tile)) return false;
    final end = onLeft ? left : right;
    if (!tile.matches(end)) return false;
    hands[turn].remove(tile);
    // Keep chain.first.a as the left end and chain.last.b as the right end.
    if (onLeft) {
      chain.insert(0, Bone(tile.other(end), end));
      left = tile.other(end);
    } else {
      chain.add(Bone(end, tile.other(end)));
      right = tile.other(end);
    }
    prompt = null;
    if (hands[turn].isEmpty) {
      winner = turn;
      notifyListeners();
      return true;
    }
    turn = (turn + 1) % playerCount;
    _advanceIfNeeded();
    notifyListeners();
    return true;
  }

  bool draw() {
    if (forward('draw', [])) return false;
    if (!canDraw) return false;
    final t = boneyard.removeLast();
    hands[turn].add(t);
    prompt = 'Drew a tile';
    _advanceIfNeeded();
    notifyListeners();
    return true;
  }

  void _advanceIfNeeded() {
    var guards = 0;
    while (!finished && guards++ < playerCount + boneyard.length + 2) {
      if (playable(turn).isNotEmpty) return;
      if (boneyard.isNotEmpty) return; // must draw
      // Pass — everyone is stuck?
      var stuck = 0;
      var seat = turn;
      for (var i = 0; i < playerCount; i++) {
        if (playable(seat).isEmpty && boneyard.isEmpty) {
          stuck++;
          seat = (seat + 1) % playerCount;
        } else {
          break;
        }
      }
      if (stuck == playerCount) {
        blocked = true;
        final totals = [
          for (final h in hands) h.fold<int>(0, (s, t) => s + t.pips)
        ];
        final best = totals.reduce(min);
        if (totals.where((t) => t == best).length == 1) {
          winner = totals.indexOf(best);
          blocked = false;
        }
        return;
      }
      turn = (turn + 1) % playerCount;
    }
  }
}

final dominoesInfo = LocalGameInfo(
  id: 'dominoes',
  title: 'Dominoes',
  emoji: '🀱',
  color: const Color(0xFFD9D2C5),
  tagline: 'Match the pips, empty your hand, count the leftovers!',
  rules: const [
    'A double-six set. Two players start with 7 tiles; three or four start with 5. The rest wait in the boneyard.',
    'The highest double (or highest tile) is played first. Then match either open end.',
    "Can't go? Draw from the boneyard until you can, or pass if it's empty.",
    'First to run out scores the pips left in everyone else\'s hand. If the table is blocked, the lowest remaining total wins.',
  ],
  scoreUnit: 'pips',
  splitScreen: false,
  minPlayers: 2,
  maxPlayers: 4,
  bot: botFor<DominoesLogic>((g, b, now) {
    if (g.finished || g.turn != b.seat) return;
    if (!b.thinkFirst((g.chain.length, g.hands[b.seat].length), now, 400, 900)) {
      return;
    }
    final opts = g.playable(b.seat);
    if (opts.isEmpty) {
      if (g.canDraw) g.draw();
      return;
    }
    opts.sort((a, c) => c.pips.compareTo(a.pips));
    final t = opts.first;
    final onLeft = t.matches(g.left);
    g.play(t, onLeft: onLeft && (!t.matches(g.right) || b.chance(0.5) || t.other(g.left) == g.right));
  }),
  play: (players, onFinished) => TickingPlay<DominoesLogic>(
    create: () => DominoesLogic(playerCount: players.length),
    onFinished: onFinished,
    builder: (context, g) => _DominoTable(players: players, g: g),
  ),
);

class _DominoTable extends StatelessWidget {
  final List<GpPlayer> players;
  final DominoesLogic g;
  const _DominoTable({required this.players, required this.g});

  @override
  Widget build(BuildContext context) {
    ResultScope.of(context)?.subtitle = g.winner != null
        ? '${players[g.winner!].name} wins'
        : (g.blocked ? 'The table is blocked' : null);
    return Container(
      color: const Color(0xFF1C1B19),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(children: [
          ScoreHud(
            title: 'Dominoes',
            state: g.finished
                ? (g.winner != null
                    ? '${players[g.winner!].name} wins'
                    : 'Blocked — tie')
                : '${possessive(players[g.turn].name)} turn'
                    '${g.prompt == null ? '' : ' · ${g.prompt}'}',
            players: players,
            turn: g.finished ? null : g.turn,
            score: (i) => '${g.hands[i].length}',
            tag: (i) => i == g.winner ? 'WINS' : null,
          ),
            const SizedBox(height: 8),
            Expanded(child: _chain(context)),
            if (!g.finished && g.canDraw)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GoldButton('Draw (${g.boneyard.length} left)',
                    height: 48, onPressed: g.draw),
              ),
            _hand(context),
        ]),
      ),
    );
  }

  Widget _chain(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF25211C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x55D69200)),
      ),
      child: LayoutBuilder(builder: (context, c) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: c.maxWidth, minHeight: c.maxHeight),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final t in g.chain)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _BoneView(t, wide: 46),
                  ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _hand(BuildContext context) {
    final i = g.turn;
    final tiles = g.hands[i];
    return SizedBox(
      height: 92,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final t in tiles)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: GestureDetector(
                onTap: g.finished
                    ? null
                    : () {
                        final left = t.matches(g.left);
                        final right = t.matches(g.right);
                        if (left && !right) {
                          g.play(t, onLeft: true);
                        } else if (right && !left) {
                          g.play(t, onLeft: false);
                        } else if (left && right) {
                          // Prefer the higher new end, else left.
                          g.play(t, onLeft: t.other(g.left) >= t.other(g.right));
                        }
                      },
                child: Opacity(
                  opacity: (!g.finished && (t.matches(g.left) || t.matches(g.right)))
                      ? 1
                      : 0.38,
                  child: _BoneView(t, wide: 56),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BoneView extends StatelessWidget {
  final Bone tile;
  final double wide;
  const _BoneView(this.tile, {this.wide = 56});
  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${tile.a} and ${tile.b}',
      child: CustomPaint(
        size: Size(wide, wide * 2 * 0.92),
        painter: _BonePainter(tile),
      ),
    );
  }
}

class _BonePainter extends CustomPainter {
  final Bone tile;
  _BonePainter(this.tile);
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(size.width * 0.16));
    canvas.drawRRect(
        r.shift(const Offset(0, 2)), Paint()..color = const Color(0x33000000));
    canvas.drawRRect(r, Paint()..color = const Color(0xFFF4EFE3));
    canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFB8A98A));
    final mid = size.height / 2;
    canvas.drawLine(
        Offset(size.width * 0.16, mid),
        Offset(size.width * 0.84, mid),
        Paint()
          ..color = const Color(0xFF6B5E48)
          ..strokeWidth = 2);
    _pips(canvas, Rect.fromLTWH(0, 0, size.width, mid), tile.a);
    _pips(canvas, Rect.fromLTWH(0, mid, size.width, mid), tile.b);
  }

  void _pips(Canvas canvas, Rect box, int n) {
    final layout = switch (n) {
      1 => [const Offset(0.5, 0.5)],
      2 => [const Offset(0.3, 0.3), const Offset(0.7, 0.7)],
      3 => [
          const Offset(0.3, 0.3),
          const Offset(0.5, 0.5),
          const Offset(0.7, 0.7)
        ],
      4 => [
          const Offset(0.3, 0.3),
          const Offset(0.7, 0.3),
          const Offset(0.3, 0.7),
          const Offset(0.7, 0.7)
        ],
      5 => [
          const Offset(0.3, 0.3),
          const Offset(0.7, 0.3),
          const Offset(0.5, 0.5),
          const Offset(0.3, 0.7),
          const Offset(0.7, 0.7)
        ],
      6 => [
          const Offset(0.3, 0.25),
          const Offset(0.7, 0.25),
          const Offset(0.3, 0.5),
          const Offset(0.7, 0.5),
          const Offset(0.3, 0.75),
          const Offset(0.7, 0.75)
        ],
      _ => <Offset>[],
    };
    for (final o in layout) {
      final at = Offset(box.left + box.width * o.dx, box.top + box.height * o.dy);
      canvas.drawCircle(at, box.width * 0.09, Paint()..color = const Color(0xFF1C1914));
    }
  }

  @override
  bool shouldRepaint(_BonePainter old) => old.tile != tile;
}
