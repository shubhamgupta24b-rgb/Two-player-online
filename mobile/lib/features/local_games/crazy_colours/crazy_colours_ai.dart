// Computer seats for Crazy Colours (standard rules): a "medium" player.
import 'dart:math';

import 'crazy_colours_logic.dart';

class CrazyColoursAi {
  CrazyColoursAi([Random? rng]) : rng = rng ?? Random();
  final Random rng;

  /// Colour the seat holds most of (ties broken randomly).
  CcColour bestColour(CrazyColoursGame g, int seat) {
    final counts = {for (final c in CcColour.values) c: 0};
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
  bool act(CrazyColoursGame g) {
    if (g.isOver) return false;
    switch (g.phase) {
      case CcPhase.chooseColour:
        return g.chooseColour(g.chooser!, bestColour(g, g.chooser!));
      case CcPhase.challenge:
        return g.answerChallenge(g.chooser!, challenge: rng.nextDouble() < 0.3);
      case CcPhase.drawnDecision:
        return g.play(g.current, g.drawnCardId!);
      case CcPhase.play:
        final seat = g.current;
        final legal = g.legalCards(seat);
        if (legal.isEmpty) return g.draw(seat);
        legal.sort((a, b) => _score(g, seat, b).compareTo(_score(g, seat, a)));
        return _playCard(g, seat, legal.first);
      case CcPhase.roundOver:
        return false;
    }
  }

  bool _playCard(CrazyColoursGame g, int seat, CcCard c) {
    if (g.players[seat].hand.length == 2 && willCallOne()) g.callOne(seat);
    return g.play(seat, c.id);
  }

  double _score(CrazyColoursGame g, int seat, CcCard c) {
    final hand = g.players[seat].hand;
    final next = g.players[g.nextSeat(seat)];
    final nextLow = next.hand.length <= 3;
    var s = rng.nextDouble(); // a little noise
    if (c.isWild) {
      s -= 10; // keep wilds for later
      if (c.face == CcFace.wildDraw4 && nextLow) s += 8;
      if (hand.length <= 2) s += 12;
      if (c.face == CcFace.wildDraw4) {
        // Avoid playing an illegal Wild Draw Four (it can be challenged).
        if (hand.any((h) => h.colour == g.activeColour)) s -= 20;
      }
      return s;
    }
    s += c.points / 10;
    if (c.colour == bestColour(g, seat)) s += 2;
    if (!c.face.isNumber && nextLow) s += 4;
    return s;
  }
}
