import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours/crazy_colours_ai.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours/crazy_colours_logic.dart';

var _id = 10000;
CcCard card(CcFace f, [CcColour? c]) => CcCard(_id++, f, c);
const r = CcColour.red,
    y = CcColour.yellow,
    g = CcColour.green,
    b = CcColour.blue;

CrazyColoursGame newGame(int n, {int seed = 1}) => CrazyColoursGame(
  players: [for (var i = 0; i < n; i++) CcPlayer('P$i', isComputer: i > 0)],
  rng: Random(seed),
  dealer: n - 1, // so seat 0 starts
);

/// Puts [top] on the discard pile and gives each seat the listed hand.
void setUp_(CrazyColoursGame game, CcCard top, List<List<CcCard>> hands) {
  game.discard
    ..clear()
    ..add(top);
  game.activeColour = top.colour ?? r;
  for (var i = 0; i < hands.length; i++) {
    game.players[i].hand = [...hands[i]];
  }
}

int countFace(List<CcCard> d, CcFace f) => d.where((c) => c.face == f).length;

int totalCards(CrazyColoursGame game) =>
    game.drawPile.length +
    game.discard.length +
    game.players.fold(0, (s, p) => s + p.hand.length);

void main() {
  group('Crazy Colours rules', () {
    test('deals 7 cards each to 5 and 6 players from the 108-card deck', () {
      for (final n in [5, 6]) {
        final game = newGame(n, seed: n * 11);
        expect(game.players, hasLength(n));
        for (final p in game.players) {
          expect(p.hand, hasLength(7));
        }
        expect(totalCards(game), 108);
        expect(game.isOver, isFalse);
      }
    });

    test('Classic has the standard 108 cards', () {
      final d = buildCrazyColoursDeck();
      expect(d.length, 108);
      expect(d.where((c) => c.face.isNumber).length, 76);
      expect(countFace(d, CcFace.n0), 4);
      expect(countFace(d, CcFace.n5), 8);
      expect(countFace(d, CcFace.skip), 8);
      expect(countFace(d, CcFace.reverse), 8);
      expect(countFace(d, CcFace.draw2), 8);
      expect(countFace(d, CcFace.wild), 4);
      expect(countFace(d, CcFace.wildDraw4), 4);
      for (final c in CcColour.values) {
        expect(d.where((x) => x.colour == c).length, 25);
      }
      expect(d.map((c) => c.id).toSet().length, 108);
    });
    test('match colour, face, or play a wild', () {
      final game = newGame(2);
      final red3 = card(CcFace.n3, r), blue5 = card(CcFace.n5, b);
      final green9 = card(CcFace.n9, g), wild = card(CcFace.wild);
      setUp_(game, card(CcFace.n5, r), [
        [red3, blue5, green9, wild],
        [card(CcFace.n1, y)],
      ]);
      expect(game.canPlay(0, red3), isTrue);
      expect(game.canPlay(0, blue5), isTrue);
      expect(game.canPlay(0, green9), isFalse);
      expect(game.canPlay(0, wild), isTrue);
      expect(game.canPlay(1, game.players[1].hand.first), isFalse); // not turn
      expect(game.play(0, green9.id), isFalse);
    });
    test('after a wild the chosen colour is what must be matched', () {
      final game = newGame(3);
      final wild = card(CcFace.wild);
      final p1blue = card(CcFace.n2, b), p1red = card(CcFace.n9, r);
      setUp_(game, card(CcFace.n4, r), [
        [wild, card(CcFace.n1, g)],
        [p1blue, p1red],
        [card(CcFace.n1, y)],
      ]);
      expect(game.play(0, wild.id), isTrue);
      expect(game.phase, CcPhase.chooseColour);
      expect(game.chooseColour(0, b), isTrue);
      expect(game.current, 1);
      expect(game.canPlay(1, p1blue), isTrue);
      expect(game.canPlay(1, p1red), isFalse);
    });
    test('Classic: draw one; only that card may then be played', () {
      final game = newGame(2);
      final keep = card(CcFace.n1, r);
      final drawn = card(CcFace.n8, r);
      setUp_(game, card(CcFace.n5, r), [
        [keep, card(CcFace.n2, g)],
        [card(CcFace.n1, y)],
      ]);
      game.drawPile.add(drawn);
      expect(game.canDraw(0), isTrue); // classic allows drawing anyway
      expect(game.draw(0), isTrue);
      expect(game.phase, CcPhase.drawnDecision);
      expect(game.canPlay(0, keep), isFalse);
      expect(game.canPlay(0, drawn), isTrue);
      expect(game.keepDrawn(0), isTrue);
      expect(game.current, 1);
    });
    test('Skip and Reverse in 2-player let you go again', () {
      final game = newGame(2);
      final skip = card(CcFace.skip, r), rev = card(CcFace.reverse, r);
      setUp_(game, card(CcFace.n5, r), [
        [skip, rev, card(CcFace.n1, g)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, skip.id);
      expect(game.current, 0);
      game.play(0, rev.id);
      expect(game.current, 0);
    });
    test('Reverse in 3-player changes direction', () {
      final game = newGame(3);
      final rev = card(CcFace.reverse, r);
      setUp_(game, card(CcFace.n5, r), [
        [rev, card(CcFace.n1, g)],
        [card(CcFace.n1, y)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, rev.id);
      expect(game.direction, -1);
      expect(game.current, 2);
    });
    test('Draw Two: next draws 2 and is skipped', () {
      final game = newGame(3);
      final d2 = card(CcFace.draw2, r);
      setUp_(game, card(CcFace.n5, r), [
        [d2, card(CcFace.n1, g)],
        [card(CcFace.n1, y)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, d2.id);
      expect(game.players[1].hand.length, 3);
      expect(game.current, 2);
    });
    test('Wild Draw Four challenge: guilty and innocent', () {
      // Guilty: P0 held a red card.
      var game = newGame(3);
      var wd4 = card(CcFace.wildDraw4);
      setUp_(game, card(CcFace.n5, r), [
        [wd4, card(CcFace.n1, r), card(CcFace.n2, g)],
        [card(CcFace.n1, y)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, wd4.id);
      game.chooseColour(0, b);
      expect(game.phase, CcPhase.challenge);
      expect(game.chooser, 1);
      game.answerChallenge(1, challenge: true);
      expect(game.players[0].hand.length, 6);
      expect(game.players[1].hand.length, 1);
      expect(game.current, 1);
      expect(game.activeColour, b); // colour stands

      // Innocent: challenger draws 6 and is skipped.
      game = newGame(3);
      wd4 = card(CcFace.wildDraw4);
      setUp_(game, card(CcFace.n5, r), [
        [wd4, card(CcFace.n5, g), card(CcFace.wild)],
        [card(CcFace.n1, y)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, wd4.id);
      game.chooseColour(0, b);
      game.answerChallenge(1, challenge: true);
      expect(game.players[1].hand.length, 7);
      expect(game.current, 2);

      // Accept: draw 4, skipped.
      game = newGame(3);
      wd4 = card(CcFace.wildDraw4);
      setUp_(game, card(CcFace.n5, r), [
        [wd4, card(CcFace.n5, g)],
        [card(CcFace.n1, y)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, wd4.id);
      game.chooseColour(0, g);
      game.answerChallenge(1, challenge: false);
      expect(game.players[1].hand.length, 5);
      expect(game.current, 2);
    });
    test('Classic has no stacking: +2 on a pending +2 is not a thing', () {
      final game = newGame(3);
      final d2 = card(CcFace.draw2, r);
      setUp_(game, card(CcFace.n5, r), [
        [d2, card(CcFace.n1, g)],
        [card(CcFace.draw2, y), card(CcFace.n3, b)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, d2.id);
      expect(game.players[1].hand.length, 4);
    });
    test('ONE!: forgetting gets you caught for 2; calling keeps you safe', () {
      var game = newGame(3);
      var c = card(CcFace.n1, r);
      setUp_(game, card(CcFace.n5, r), [
        [c, card(CcFace.n2, g)],
        [card(CcFace.n1, y)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, c.id);
      expect(game.catchable, 0);
      expect(game.catchOne(1), isTrue);
      expect(game.players[0].hand.length, 3);

      game = newGame(3);
      c = card(CcFace.n1, r);
      setUp_(game, card(CcFace.n5, r), [
        [c, card(CcFace.n2, g)],
        [card(CcFace.n1, y)],
        [card(CcFace.n1, y)],
      ]);
      expect(game.callOne(0), isTrue);
      game.play(0, c.id);
      expect(game.catchable, isNull);
      expect(game.catchOne(1), isFalse);
      expect(game.players[0].hand.length, 1);
    });
    test('catch window closes when the next player acts', () {
      final game = newGame(3);
      final c = card(CcFace.n1, r);
      final p1 = card(CcFace.n1, y);
      setUp_(game, card(CcFace.n5, r), [
        [c, card(CcFace.n2, g)],
        [p1, card(CcFace.n6, b), card(CcFace.n7, b)],
        [card(CcFace.n1, y)],
      ]);
      game.play(0, c.id);
      game.play(1, p1.id);
      expect(game.catchable, isNull);
      expect(game.catchOne(2), isFalse);
    });
    test('playing the last card wins and scores the other hands', () {
      final game = newGame(2);
      final c = card(CcFace.wild);
      setUp_(game, card(CcFace.n5, r), [
        [c],
        [card(CcFace.n7, y), card(CcFace.skip, b), card(CcFace.wildDraw4)],
      ]);
      game.play(0, c.id);
      expect(game.isOver, isTrue);
      expect(game.winner, 0);
      expect(game.winnerPoints(), 77);
    });
    test('deal is 7 each and the start card is a number', () {
      for (var s = 0; s < 30; s++) {
        final game = newGame(4, seed: s);
        expect(game.players.every((p) => p.hand.length == 7), isTrue);
        expect(game.top.face.isNumber, isTrue);
        expect(totalCards(game), 108);
      }
    });

    test('card points follow standard scoring', () {
      expect(card(CcFace.n7, r).points, 7);
      expect(card(CcFace.skip, r).points, 20);
      expect(card(CcFace.draw2, b).points, 20);
      expect(card(CcFace.wildDraw4).points, 50);
    });
  });

  group('computer play', () {
    for (var n = 2; n <= 4; n++) {
      test('$n computers always finish', () {
        for (var seed = 0; seed < 40; seed++) {
          final game = CrazyColoursGame(
            players: [
              for (var i = 0; i < n; i++) CcPlayer('C$i', isComputer: true),
            ],
            rng: Random(seed),
          );
          final ai = CrazyColoursAi(Random(seed));
          final total = totalCards(game);
          var steps = 0;
          while (!game.isOver && steps < 5000) {
            if (game.catchable != null && ai.willCatch()) {
              game.catchOne(game.nextSeat(game.catchable!));
            }
            expect(ai.act(game), isTrue, reason: 'stuck in ${game.phase}');
            expect(totalCards(game), total);
            steps++;
          }
          if (game.isOver) expect(game.winner, isNotNull);
        }
      });
    }
  });
}
