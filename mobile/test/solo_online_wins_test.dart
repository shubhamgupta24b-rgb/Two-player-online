import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/leaderboard/contest_info.dart';
import 'package:multiplayer_game/features/local_games/code_breaker/code_breaker_game.dart';
import 'package:multiplayer_game/features/local_games/shell/local_game_logic.dart';
import 'package:multiplayer_game/features/local_games/solo/dino_run.dart';
import 'package:multiplayer_game/features/local_games/solo/game_2048.dart';
import 'package:multiplayer_game/features/local_games/solo/sliding_puzzle.dart';
import 'package:multiplayer_game/features/local_games/solo/sudoku.dart';

void main() {
  test('a solo puzzle counts as an Online Win only when it is solved', () {
    final g = SudokuLogic(random: Random(7), blanks: 30);
    expect(g.soloGoalReached, isFalse);
    for (var i = 0; i < 81; i++) {
      if (g.cells[i] == 0) {
        g.select(i);
        g.enter(g.solution[i]);
      }
    }
    expect(g.solved, isTrue);
    expect(g.soloGoalReached, isTrue);
  });

  test('a solo puzzle lost (3 mistakes) is not an Online Win', () {
    final g = SudokuLogic(random: Random(7), blanks: 30);
    final blank = g.puzzle.indexOf(0);
    g.select(blank);
    for (var k = 0; k < 3; k++) {
      g.enter(g.solution[blank] % 9 + 1);
    }
    expect(g.over, isTrue);
    expect(g.soloGoalReached, isFalse);
  });

  test('Code Breaker: cracked = Online Win, ten misses = not', () {
    final win = CodeBreakerLogic(code: [0, 1, 2, 3], random: Random(1));
    win.draft.setAll(0, [0, 1, 2, 3]);
    win.submit();
    expect(win.soloGoalReached, isTrue);
    final lose = CodeBreakerLogic(code: [0, 1, 2, 3], random: Random(1));
    for (var i = 0; i < CodeBreakerLogic.tries; i++) {
      lose.draft.setAll(0, [5, 5, 5, 5]);
      lose.submit();
    }
    expect(lose.soloGoalReached, isFalse);
  });

  test('2048: only reaching the 2048 tile counts', () {
    expect(Game2048Logic(start: [1024, 1024] + List.filled(14, 0)).soloGoalReached, isFalse);
    final g = Game2048Logic(start: [2048] + List.filled(15, 0));
    expect(g.soloGoalReached, isTrue);
  });

  test('endless solo games (no goal) never count', () {
    expect(DinoLogic().soloGoalReached, isFalse);
    expect(SlidingLogic().soloGoalReached, isFalse);
    SoloGoal.reached = false;
    expect(SoloGoal.reached, isFalse);
  });

  test('the leaderboard explanation is named Online Wins and includes solo goals', () {
    expect(ContestInfo.howRankingWorks, contains('Online Wins'));
    expect(ContestInfo.howRankingWorks, contains('1 to 6 players'));
    expect(ContestInfo.howRankingWorks, isNot(contains('Solo games are not ranked')));
  });
}
