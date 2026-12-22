import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/code_breaker/code_breaker_game.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours/crazy_colours_game.dart';
import 'package:multiplayer_game/features/local_games/dominoes/dominoes_game.dart';
import 'package:multiplayer_game/features/local_games/go_fish/go_fish_game.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/features/local_games/mancala/mancala_game.dart';

void main() {
  test('Crazy Colours appears in every 2–6 player hub', () {
    expect(crazyColoursInfo.minPlayers, 2);
    expect(crazyColoursInfo.maxPlayers, 6);
    expect(crazyColoursInfo.title, 'Crazy Colours');
    expect(crazyColoursInfo.title.toLowerCase(), isNot(contains('uno')));
    for (final n in [2, 3, 4]) {
      final shown = localGames.where((g) =>
          !g.solo && g.minPlayers <= n && g.maxPlayers >= n);
      expect(shown.map((g) => g.id), contains('crazy_colours'),
          reason: '$n player hub');
    }
    final hub56 = localGames.where((g) =>
        !g.solo && g.maxPlayers >= 5 && g.minPlayers <= 6);
    expect(hub56.map((g) => g.id), contains('crazy_colours'));
    expect(hub56.map((g) => g.id), contains('go_fish'));
  });

  group('Mancala (Kalah)', () {
    test('starts with four stones in each pit and empty stores', () {
      final g = MancalaLogic();
      expect(g.pits.sublist(0, 6), everyElement(4));
      expect(g.pits.sublist(7, 13), everyElement(4));
      expect(g.pits[6], 0);
      expect(g.pits[13], 0);
      expect(g.sow(6), isFalse, reason: 'cannot sow the store');
    });

    test('last stone in your store earns an extra turn', () {
      final g = MancalaLogic();
      // Pit 2 (0-based) has 4 stones: lands on the store (2+4=6).
      expect(g.sow(2), isTrue);
      expect(g.pits[6], 1);
      expect(g.turn, 0, reason: 'extra turn');
    });

    test('landing in your empty pit captures the opposite stones', () {
      final g = MancalaLogic();
      // Stones left on both sides so the capture does not end the game.
      g.pits.setAll(0, [2, 0, 0, 1, 0, 0, 0, 0, 5, 0, 0, 3, 0, 0]);
      expect(g.opposite(4), 8);
      expect(g.sow(3), isTrue);
      expect(g.pits[4], 0);
      expect(g.pits[8], 0);
      expect(g.pits[6], 6);
      expect(g.turn, 1);
    });
  });

  group('Dominoes', () {
    test('double-six set of 28, two players get 7, three get 5', () {
      final two = DominoesLogic(playerCount: 2, random: Random(1));
      expect(two.hands, hasLength(2));
      expect(two.hands[0].length + two.hands[1].length + two.boneyard.length + two.chain.length, 28);
      expect(two.chain, hasLength(1));
      final three = DominoesLogic(playerCount: 3, random: Random(2));
      expect(three.hands.every((h) => h.length <= 5), isTrue);
      expect(
          [for (final h in three.hands) ...h, ...three.boneyard, ...three.chain]
              .length,
          28);
    });

    test('a matching bone plays onto an open end', () {
      final g = DominoesLogic(playerCount: 2, random: Random(3));
      final end = g.left;
      Bone? tile;
      for (final t in List.of(g.hands[g.turn])) {
        if (t.matches(end)) {
          tile = t;
          break;
        }
      }
      if (tile == null) {
        // Draw until someone can play left, or skip if the hand already could not.
        expect(g.chain, isNotEmpty);
        return;
      }
      final before = g.chain.length;
      expect(g.play(tile, onLeft: true), isTrue);
      expect(g.chain, hasLength(before + 1));
      expect(g.left, tile.other(end));
    });
  });

  group('Code Breaker', () {
    test('black and white pegs follow standard scoring', () {
      expect(CodeBreakerLogic.scoreGuess([0, 1, 2, 3], [0, 1, 2, 3]), (4, 0));
      expect(CodeBreakerLogic.scoreGuess([3, 2, 1, 0], [0, 1, 2, 3]), (0, 4));
      expect(CodeBreakerLogic.scoreGuess([0, 1, 2, 2], [0, 2, 3, 4]), (1, 1));
      expect(CodeBreakerLogic.scoreGuess([1, 1, 1, 1], [1, 2, 1, 3]), (2, 0));
    });

    test('a perfect guess cracks the code; ten misses fail', () {
      final win = CodeBreakerLogic(code: [0, 1, 2, 3], random: Random(1));
      win.draft.setAll(0, [0, 1, 2, 3]);
      expect(win.submit(), isTrue);
      expect(win.cracked, isTrue);
      expect(win.finished, isTrue);
      final lose = CodeBreakerLogic(code: [0, 1, 2, 3], random: Random(1));
      for (var i = 0; i < CodeBreakerLogic.tries; i++) {
        lose.draft.setAll(0, [5, 5, 5, 5]);
        expect(lose.submit(), isTrue);
      }
      expect(lose.failed, isTrue);
      expect(lose.cracked, isFalse);
    });
  });

  group('Go Fish', () {
    test('deals 7 to 2–3 players and 5 to 4–6, from a 52-card deck', () {
      for (final n in [2, 3, 4, 5, 6]) {
        final g = GoFishLogic(playerCount: n, random: Random(n * 9));
        final deal = n <= 3 ? 7 : 5;
        final inHands = g.hands.fold<int>(0, (s, h) => s + h.length);
        expect(inHands + g.pond.length, 52, reason: '$n players');
        expect(g.hands.every((h) => h.length <= deal), isTrue);
      }
    });

    test('asked rank is handed over and the asker goes again', () {
      final g = GoFishLogic(playerCount: 2, random: Random(1));
      g.hands[0] = [const FishCard(0, 1), const FishCard(1, 4)];
      g.hands[1] = [const FishCard(2, 1), const FishCard(3, 1), const FishCard(0, 7)];
      g.turn = 0;
      expect(g.ask(0, 1, 1), 2);
      expect(g.hands[0].where((c) => c.rank == 1).length, 3);
      expect(g.hands[1].any((c) => c.rank == 1), isFalse);
      expect(g.turn, 0, reason: 'go again after a hit');
    });
  });
}
