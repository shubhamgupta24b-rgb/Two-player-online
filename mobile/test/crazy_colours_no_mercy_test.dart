import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours_no_mercy/no_mercy_ai.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours_no_mercy/no_mercy_logic.dart';

var _id = 10000;
NmCard card(NmFace f, [NmColour? c]) => NmCard(_id++, f, c);
const r = NmColour.red,
    y = NmColour.yellow,
    g = NmColour.green,
    b = NmColour.blue;

NoMercyGame newGame(int n, {int seed = 1}) => NoMercyGame(
  players: [for (var i = 0; i < n; i++) NmPlayer('P$i', isComputer: i > 0)],
  rng: Random(seed),
  dealer: n - 1, // so seat 0 starts
);

/// Puts [top] on the discard pile and gives each seat the listed hand.
void setUp_(NoMercyGame game, NmCard top, List<List<NmCard>> hands) {
  game.discard
    ..clear()
    ..add(top);
  game.activeColour = top.colour ?? r;
  for (var i = 0; i < hands.length; i++) {
    game.players[i].hand = [...hands[i]];
  }
}

int countFace(List<NmCard> d, NmFace f) => d.where((c) => c.face == f).length;

int totalCards(NoMercyGame game) =>
    game.drawPile.length +
    game.discard.length +
    game.setAside.length +
    game.players.fold(0, (s, p) => s + p.hand.length);

void main() {
  group('Crazy Colours: No Mercy rules', () {
    test('No Mercy has the 168-card deck', () {
      final d = buildNoMercyDeck();
      expect(d.length, 168);
      expect(d.where((c) => c.face.isNumber).length, 80);
      expect(countFace(d, NmFace.n0), 8);
      expect(countFace(d, NmFace.skip), 12);
      expect(countFace(d, NmFace.reverse), 12);
      expect(countFace(d, NmFace.draw2), 12);
      expect(countFace(d, NmFace.discardAll), 12);
      expect(countFace(d, NmFace.draw4), 8);
      expect(countFace(d, NmFace.skipEveryone), 8);
      expect(countFace(d, NmFace.wildReverseDraw4), 8);
      expect(countFace(d, NmFace.wildDraw6), 4);
      expect(countFace(d, NmFace.wildDraw10), 4);
      expect(countFace(d, NmFace.wildRoulette), 8);
    });
    test('deal is 7 each and the start card is a number', () {
      for (var s = 0; s < 30; s++) {
        final game = newGame(4, seed: s);
        expect(game.players.every((p) => p.hand.length == 7), isTrue);
        expect(game.top.face.isNumber, isTrue);
        expect(totalCards(game), 168);
      }
    });
    test('card points follow standard scoring', () {
      expect(card(NmFace.n7, r).points, 7);
      expect(card(NmFace.skip, r).points, 20);
      expect(card(NmFace.discardAll, b).points, 20);
      expect(card(NmFace.wildDraw10).points, 50);
    });
    test('No Mercy: cannot draw while holding a playable card', () {
      final game = newGame(2);
      setUp_(game, card(NmFace.n5, r), [
        [card(NmFace.n1, r), card(NmFace.n2, g)],
        [card(NmFace.n1, y)],
      ]);
      expect(game.canDraw(0), isFalse);
    });
    test('No Mercy: draw until playable, then it is played', () {
      final game = newGame(2);
      setUp_(game, card(NmFace.n5, r), [
        [card(NmFace.n2, g), card(NmFace.n3, g)],
        [card(NmFace.n1, y), card(NmFace.n1, y)],
      ]);
      final hit = card(NmFace.n9, r);
      game.drawPile.addAll([hit, card(NmFace.n1, b), card(NmFace.n2, y)]);
      expect(game.draw(0), isTrue);
      expect(game.top.id, hit.id);
      expect(game.players[0].hand.length, 4); // 2 + 3 drawn - 1 played
      expect(game.current, 1);
    });
    test('stack must match or beat the LAST card; take it all', () {
      final game = newGame(3);
      final d4 = card(NmFace.draw4, r);
      final w6 = card(NmFace.wildDraw6);
      final p1d2 = card(NmFace.draw2, y);
      final p2d2 = card(NmFace.draw2, r);
      final p2w6 = card(NmFace.wildDraw6);
      setUp_(game, card(NmFace.n5, r), [
        [d4, card(NmFace.n1, g)],
        [p1d2, w6, card(NmFace.n1, r)],
        [p2d2, p2w6, card(NmFace.n9, b)],
      ]);
      game.play(0, d4.id);
      expect(game.pendingDraw, 4);
      expect(game.current, 1);
      expect(game.canPlay(1, p1d2), isFalse); // +2 < +4
      expect(game.canPlay(1, game.players[1].hand.last), isFalse); // number
      expect(game.canDraw(1), isFalse);
      expect(game.play(1, w6.id), isTrue);
      game.chooseColour(1, b);
      expect(game.pendingDraw, 10);
      expect(game.lastDrawValue, 6);
      expect(game.current, 2);
      // Compared with the last card (+6), not the total (10).
      expect(game.canPlay(2, p2w6), isTrue);
      expect(game.canPlay(2, p2d2), isFalse);
      expect(game.takeStack(2), isTrue);
      expect(game.players[2].hand.length, 13);
      expect(game.pendingDraw, 0);
      expect(game.current, 0);
    });
    test('Wild Reverse +4 flips direction and hits the new next player', () {
      final game = newGame(3);
      final wr4 = card(NmFace.wildReverseDraw4);
      setUp_(game, card(NmFace.n5, r), [
        [wr4, card(NmFace.n1, g)],
        [card(NmFace.n1, y)],
        [card(NmFace.n1, y)],
      ]);
      game.play(0, wr4.id);
      game.chooseColour(0, g);
      expect(game.direction, -1);
      expect(game.current, 2);
      expect(game.pendingDraw, 4);
    });
    test('Wild Reverse +4 with 2 players: you face it (official text)', () {
      final game = newGame(2);
      final wr4 = card(NmFace.wildReverseDraw4);
      setUp_(game, card(NmFace.n5, r), [
        [wr4, card(NmFace.n1, g)],
        [card(NmFace.n1, y)],
      ]);
      game.play(0, wr4.id);
      game.chooseColour(0, g);
      expect(game.current, 0);
      expect(game.pendingDraw, 4);
    });
    test('Mercy Rule: 25 cards knocks you out mid-stack', () {
      final game = newGame(3);
      final w10 = card(NmFace.wildDraw10);
      setUp_(game, card(NmFace.n5, r), [
        [w10, card(NmFace.n1, g)],
        List.generate(20, (i) => card(NmFace.n1, y)),
        [card(NmFace.n1, b)],
      ]);
      final before = totalCards(game);
      game.play(0, w10.id);
      game.chooseColour(0, g);
      game.takeStack(1);
      expect(game.players[1].eliminated, isTrue);
      expect(game.players[1].hand, isEmpty);
      expect(game.setAside.length, 25); // stopped at the 25th card
      expect(game.current, 2);
      expect(game.isOver, isFalse);
      expect(totalCards(game), before);
    });
    test('last player standing wins by knockout (+250)', () {
      final game = newGame(2);
      final w10 = card(NmFace.wildDraw10);
      setUp_(game, card(NmFace.n5, r), [
        [w10, card(NmFace.n1, g)],
        List.generate(16, (i) => card(NmFace.n1, y)),
      ]);
      game.play(0, w10.id);
      game.chooseColour(0, g);
      game.takeStack(1);
      expect(game.isOver, isTrue);
      expect(game.winner, 0);
      expect(game.winnerPoints(), 250);
    });
    test('Discard All drops every card of that colour', () {
      final game = newGame(2);
      final da = card(NmFace.discardAll, r);
      setUp_(game, card(NmFace.n5, r), [
        [
          da,
          card(NmFace.n1, r),
          card(NmFace.n8, r),
          card(NmFace.n2, g),
          card(NmFace.wildDraw6),
        ],
        [card(NmFace.n1, y)],
      ]);
      game.play(0, da.id);
      expect(game.players[0].hand.length, 2);
      expect(game.top.id, da.id); // stays on top
      expect(game.current, 1);
    });
    test('Skip Everyone gives you another turn', () {
      final game = newGame(4);
      final se = card(NmFace.skipEveryone, r);
      setUp_(game, card(NmFace.n5, r), [
        [se, card(NmFace.n1, g)],
        [card(NmFace.n1, y)],
        [card(NmFace.n1, y)],
        [card(NmFace.n1, y)],
      ]);
      game.play(0, se.id);
      expect(game.current, 0);
    });
    test('7 swaps hands with the chosen player', () {
      final game = newGame(3);
      final seven = card(NmFace.n7, r);
      setUp_(game, card(NmFace.n5, r), [
        [seven, card(NmFace.n1, g), card(NmFace.n2, g)],
        [card(NmFace.n1, y)],
        [
          card(NmFace.n1, b),
          card(NmFace.n2, b),
          card(NmFace.n3, b),
          card(NmFace.n4, b),
        ],
      ]);
      game.play(0, seven.id);
      expect(game.phase, NmPhase.chooseSwapTarget);
      expect(game.chooseSwapTarget(0, 1), isTrue);
      expect(game.players[0].hand.length, 1);
      expect(game.players[1].hand.length, 2);
      expect(game.current, 1);
    });
    test('0 passes every hand to the next player', () {
      final game = newGame(3);
      final zero = card(NmFace.n0, r);
      final h1 = [card(NmFace.n1, y)];
      final h2 = [card(NmFace.n2, b), card(NmFace.n3, b)];
      setUp_(game, card(NmFace.n5, r), [
        [zero, card(NmFace.n1, g), card(NmFace.n2, g), card(NmFace.n3, g)],
        h1,
        h2,
      ]);
      game.play(0, zero.id);
      expect(game.players[1].hand.length, 3); // got P0's hand
      expect(game.players[2].hand.length, 1); // got P1's hand
      expect(game.players[0].hand.length, 2); // got P2's hand
    });
    test('Colour Roulette: victim names a colour and flips until it shows', () {
      final game = newGame(3);
      final rou = card(NmFace.wildRoulette);
      setUp_(game, card(NmFace.n5, r), [
        [rou, card(NmFace.n1, g)],
        [card(NmFace.n1, y)],
        [card(NmFace.n1, y)],
      ]);
      // Top of pile is the end of the list: wild (doesn't count), blue, green.
      game.drawPile.addAll([
        card(NmFace.n4, g),
        card(NmFace.n2, b),
        card(NmFace.wildDraw6, null),
      ]);
      game.play(0, rou.id);
      expect(game.phase, NmPhase.rouletteColour);
      expect(game.chooser, 1);
      game.chooseColour(1, g);
      expect(game.players[1].hand.length, 4);
      expect(game.activeColour, g);
      expect(game.current, 2);
    });
    test('there is no plain Wild or Wild Draw Four in this deck', () {
      final faces = buildNoMercyDeck().map((c) => c.face.name).toSet();
      expect(faces.contains('wild'), isFalse);
      expect(faces.contains('wildDraw4'), isFalse);
    });
  });

  group('computer play', () {
    for (var n = 2; n <= 4; n++) {
      test('$n computers always finish', () {
        for (var seed = 0; seed < 40; seed++) {
          final game = NoMercyGame(
            players: [
              for (var i = 0; i < n; i++) NmPlayer('C$i', isComputer: true),
            ],
            rng: Random(seed),
          );
          final ai = NoMercyAi(Random(seed));
          final total = totalCards(game);
          var steps = 0;
          while (!game.isOver && steps < 5000) {
            if (game.catchable != null && ai.willCatch()) {
              game.catchOne(game.nextSeat(game.catchable!));
            }
            expect(ai.act(game), isTrue, reason: 'stuck in ${game.phase}');
            expect(totalCards(game), total);
            for (final p in game.players) {
              expect(p.hand.length, lessThan(25));
            }
            steps++;
          }
          if (game.isOver) expect(game.winner, isNotNull);
        }
      });
    }
  });
}
