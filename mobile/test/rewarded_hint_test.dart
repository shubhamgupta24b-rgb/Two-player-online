import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/ads/rewarded_hint.dart';
import 'package:multiplayer_game/features/local_games/fruit_merge/fruit_merge_logic.dart';
import 'package:multiplayer_game/features/local_games/solo/sudoku.dart';
import 'package:multiplayer_game/features/local_games/solo/word_scramble.dart';
import 'package:multiplayer_game/features/local_games/solo/sliding_puzzle.dart';
import 'package:multiplayer_game/features/local_games/solo/hangman.dart';
import 'package:multiplayer_game/features/local_games/memory/memory_game.dart';
import 'dart:math';

void main() {
  group('HintGate', () {
    test('allows maxPerRound uses, then blocks until the next round', () {
      var now = DateTime(2026, 1, 1);
      final gate = HintGate(
        maxPerRound: 1,
        cooldown: const Duration(seconds: 20),
        clock: () => now,
      );
      expect(gate.canUse, isTrue);
      gate.registerUse();
      expect(gate.canUse, isFalse);
      expect(gate.blockedReason, 'No hints left this round');
      now = now.add(const Duration(minutes: 5));
      expect(gate.canUse, isFalse);
      gate.startRound();
      expect(gate.canUse, isTrue);
    });

    test('cooldown blocks a second use in the same window', () {
      var now = DateTime(2026, 1, 1);
      final gate = HintGate(
        maxPerRound: 2,
        cooldown: const Duration(seconds: 20),
        clock: () => now,
      );
      gate.registerUse();
      expect(gate.canUse, isFalse);
      expect(gate.blockedReason, contains('cooling down'));
      now = now.add(const Duration(seconds: 19));
      expect(gate.canUse, isFalse);
      now = now.add(const Duration(seconds: 1));
      expect(gate.canUse, isTrue);
    });
  });

  group('Fruit burst', () {
    test('removes only the smallest 3 tiers and caps uses per game', () {
      final box = FruitBox(Random(1));
      box.fruits
        ..clear()
        ..addAll([
          Fruit(0.2, 0.8, 0, 0),
          Fruit(0.4, 0.8, 1, 0),
          Fruit(0.6, 0.8, 2, 0),
          Fruit(0.8, 0.8, 3, 0),
        ]);
      expect(box.burstSmallFruits(), 3);
      expect(box.fruits.single.level, 3);
      expect(box.bursts, hasLength(3));

      final solo = FruitMergeSolo(random: Random(2));
      solo.box.fruits
        ..clear()
        ..addAll([Fruit(0.2, 0.8, 0, 0), Fruit(0.5, 0.8, 1, 0)]);
      expect(solo.canBurst, isTrue);
      expect(solo.removeSmallFruits(), 2);
      expect(solo.burstsUsed, 1);
      solo.box.fruits.add(Fruit(0.2, 0.8, 0, 0));
      expect(solo.removeSmallFruits(), 1);
      expect(solo.canBurst, isFalse);
      solo.box.fruits.add(Fruit(0.2, 0.8, 0, 0));
      expect(solo.removeSmallFruits(), 0);
      expect(solo.box.fruits, isNotEmpty);
    });

    test('does not grant a burst after the box has overflowed', () {
      final solo = FruitMergeSolo(random: Random(3));
      solo.box.over = true;
      solo.box.fruits.add(Fruit(0.2, 0.8, 0, 0));
      expect(solo.canBurst, isFalse);
      expect(solo.removeSmallFruits(), 0);
    });
  });

  group('hint methods', () {
    test('sudoku fills one empty cell correctly', () {
      final g = SudokuLogic(random: Random(4), blanks: 20);
      final before = g.cells.where((v) => v == 0).length;
      expect(g.hint(), isTrue);
      expect(g.cells.where((v) => v == 0).length, before - 1);
      expect(g.cells[g.selected!], g.solution[g.selected!]);
    });

    test('word scramble places a correct letter', () {
      final g = WordScrambleLogic(random: Random(5));
      expect(g.hint(), isTrue);
      expect(g.picked, isNotEmpty);
      expect(g.letters[g.picked.first], g.word[0]);
    });

    test('sliding puzzle marks a legal neighbour of the gap', () {
      final g = SlidingLogic(random: Random(6));
      expect(g.hint(), isTrue);
      final gap = g.tiles.indexOf(0);
      expect(g.hintTile, isNotNull);
      expect(
        (g.hintTile! - gap).abs() == 1 || (g.hintTile! - gap).abs() == g.size,
        isTrue,
      );
    });

    test('hangman clue does not cost a life', () {
      final g = HangmanLogic(random: Random(7));
      expect(g.useHint(), isTrue);
      expect(g.wrong, 0);
      expect(g.clue, isNotNull);
      expect(g.useHint(), isFalse);
    });

    test('memory marks an unmatched card', () {
      final g = MemoryLogic(players: 1, random: Random(8));
      expect(g.hint(), isTrue);
      expect(g.hintId, isNotNull);
      expect(g.isFaceUp(g.cards[g.hintId!]), isTrue);
    });
  });
}
