// Computer seats for Crazy Colours: No Mercy: a "medium" player.
import 'dart:math';

import 'no_mercy_logic.dart';

class NoMercyAi {
  NoMercyAi([Random? rng]) : rng = rng ?? Random();
  final Random rng;

  /// Colour the seat holds most of (ties broken randomly).
  NmColour bestColour(NoMercyGame g, int seat) {
    final counts = {for (final c in NmColour.values) c: 0};
    for (final c in g.players[seat].hand) {
      if (c.colour != null) counts[c.colour!] = counts[c.colour!]! + 1;
    }
    final best = counts.values.reduce(max);
    final opts = counts.entries.where((e) => e.value == best).toList();
    return opts[rng.nextInt(opts.length)].key;
  }

  /// Should this computer call ONE! before playing down to one card?
  /// Computers forget sometimes so people can catch them.
  bool willCallOne() => rng.nextDouble() < 0.8;

  /// Chance a computer catches someone who forgot to call ONE!.
  bool willCatch() => rng.nextDouble() < 0.6;

  /// Performs exactly one decision for whoever must act. Returns false if no
  /// computer decision was needed.
  bool act(NoMercyGame g) {
    if (g.isOver) return false;
    switch (g.phase) {
      case NmPhase.chooseColour:
        return g.chooseColour(g.chooser!, bestColour(g, g.chooser!));
      case NmPhase.rouletteColour:
        return g.chooseColour(g.chooser!, bestColour(g, g.chooser!));
      case NmPhase.chooseSwapTarget:
        final me = g.chooser!;
        var target = -1;
        for (var i = 0; i < g.players.length; i++) {
          if (i == me || g.players[i].eliminated) continue;
          if (target < 0 ||
              g.players[i].hand.length < g.players[target].hand.length) {
            target = i;
          }
        }
        return g.chooseSwapTarget(me, target);
      case NmPhase.play:
        final seat = g.current;
        if (g.pendingDraw > 0) {
          final opts = g.legalCards(seat)
            ..sort((a, b) => a.face.drawValue.compareTo(b.face.drawValue));
          if (opts.isEmpty) return g.takeStack(seat);
          return _playCard(g, seat, opts.first);
        }
        final legal = g.legalCards(seat);
        if (legal.isEmpty) return g.draw(seat);
        legal.sort((a, b) => _score(g, seat, b).compareTo(_score(g, seat, a)));
        return _playCard(g, seat, legal.first);
      case NmPhase.roundOver:
        return false;
    }
  }

  bool _playCard(NoMercyGame g, int seat, NmCard c) {
    if (g.players[seat].hand.length == 2 && willCallOne()) g.callOne(seat);
    return g.play(seat, c.id);
  }

  double _score(NoMercyGame g, int seat, NmCard c) {
    final hand = g.players[seat].hand;
    final next = g.players[g.nextSeat(seat)];
    final nextLow = next.hand.length <= 3;
    var s = rng.nextDouble(); // a little noise
    if (c.isWild) {
      s -= 10; // keep wilds for later
      if (c.face.isDraw && nextLow) s += 8;
      if (hand.length <= 2) s += 12;
      return s;
    }
    s += c.points / 10;
    if (c.colour == bestColour(g, seat)) s += 2;
    if (!c.face.isNumber && nextLow) s += 4;
    if (c.face == NmFace.discardAll) {
      s += 2 * hand.where((h) => h.colour == c.colour).length;
    }
    if (c.face == NmFace.n7) {
      final fewest = g.players
          .where((p) => !p.eliminated && p != g.players[seat])
          .map((p) => p.hand.length)
          .reduce(min);
      s += fewest < hand.length - 1 ? 6 : -6;
    }
    return s;
  }
}
