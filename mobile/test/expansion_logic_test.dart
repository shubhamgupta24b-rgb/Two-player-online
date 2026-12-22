import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/fruit_cut/fruit_cut_game.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/features/local_games/solo/hex_sort.dart';
import 'package:multiplayer_game/features/local_games/ring_sort/ring_sort_logic.dart';
import 'package:multiplayer_game/features/local_games/solo/game_2048.dart';
import 'package:multiplayer_game/features/local_games/solo/minesweeper.dart';
import 'package:multiplayer_game/games/game_catalog.dart';

void main() {
  test('removed games stay out of the catalog and the one-phone hub', () {
    const gone = [
      'classic_snake',
      'penalty',
      'fruit_duel',
      'snake_duel',
      'crush_it'
    ];
    expect(gameCatalog.map((g) => g.id), isNot(containsAll(gone)));
    expect(localGames.where((g) => !g.remoteOnly).map((g) => g.id),
        isNot(containsAll(gone)));
  });

  test('minesweeper levels grow the board and the mine count', () {
    expect(MinesweeperLogic.levelSpecs, [(9, 10), (12, 22), (16, 40)]);
    expect(MinesweeperLogic(level: 1).board, 9);
    expect(MinesweeperLogic(level: 2).board, 12);
    expect(MinesweeperLogic(level: 3).budget, 40);
    final classic = MinesweeperLogic(fixedMines: {0});
    expect(classic.board, 9);
  });

  test('hex sort has 50 solvable puzzles per difficulty and they get fuller',
      () {
    expect(hexLevelsEach, 50);
    expect(hexEmptyTubes, 2);
    expect(hexColorsFor(0, 1), 5);
    expect(hexColorsFor(0, 50), 7);
    expect(hexColorsFor(1, 1), 7);
    expect(hexColorsFor(1, 50), 9);
    expect(hexColorsFor(2, 1), 10);
    expect(hexColorsFor(2, 50), 12);
    for (final d in [0, 1, 2]) {
      final first = hexPuzzle(d, 1);
      final last = hexPuzzle(d, 50);
      expect(first.solved, isFalse, reason: 'difficulty $d level 1');
      expect(last.solved, isFalse, reason: 'difficulty $d level 50');
      expect(last.colors, greaterThan(first.colors));
      expect(first.tubes.length, first.colors + hexEmptyTubes);
      expect(last.tubes.length, last.colors + hexEmptyTubes);
      for (var lv = 1; lv <= hexLevelsEach; lv++) {
        final p = hexPuzzle(d, lv);
        final why = 'difficulty $d level $lv';
        expect(p.solved, isFalse, reason: why);
        expect(p.colors, hexColorsFor(d, lv), reason: why);
        expect(p.tubes.length, p.colors + hexEmptyTubes, reason: why);
        expect(hexWellMixed(p.tubes), isTrue, reason: why);
        final all = [for (final t in p.tubes) ...t];
        expect(all.length, p.colors * 4, reason: why);
        for (var c = 0; c < p.colors; c++) {
          expect(all.where((b) => b == c).length, 4, reason: '$why colour $c');
        }
        for (final t in p.tubes) {
          expect(hexTubeComplete(t), isFalse, reason: '$why pre-solved $t');
          expect(hexMaxRun(t), lessThan(3), reason: '$why run in $t');
        }
        // Easy boards are small enough to also prove a long solution exists.
        if (d == 0) {
          final plan = solveRings(
            [for (final t in p.tubes) List<int>.of(t)],
            limit: 80000,
          );
          expect(plan, isNotNull, reason: '$why solver missed a solvable board');
          expect(plan!.length, greaterThanOrEqualTo(8),
              reason: '$why only ${plan.length} moves');
        }
      }
    }
  });

  test('slicing a bomb ends Fruit Cut', () {
    final g = FruitCutLogic(random: Random(1));
    g.fruits.add(CutFruit(0.5, 0.8, 0, -1, -1, 0.05));
    g.swipe(0.2, 0.8, 0.8, 0.8);
    expect(g.over, isTrue);
    expect(g.fruits.single.sliced, isTrue);
  });

  test('2048 merges a pair once and undo restores the board', () {
    final g =
        Game2048Logic(start: [2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    expect(g.move(3), isTrue); // left: the pair merges once
    expect(g.grid[0], 4);
    expect(g.grid[1] == 4 || g.grid[1] == 2 || g.grid[1] == 0, isTrue);
    g.undo();
    expect(g.grid[0], 2);
    expect(g.grid[1], 2);
    expect(g.score, 0);
  });
}
