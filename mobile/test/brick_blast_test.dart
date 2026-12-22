import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/features/local_games/solo/brick_blast.dart';

void main() {
  test('a volley damages bricks, returns, and starts the next wave', () {
    final game = BrickBlastLogic(random: Random(4));
    addTearDown(game.dispose);

    game.aim(const Offset(4, 0));
    game.launch();
    expect(game.ballsInPlay, 32);

    for (var time = 16; time <= 16000 && game.firing; time += 16) {
      game.update(time);
    }

    expect(game.score, greaterThan(0));
    expect(game.firing, isFalse);
    expect(game.wave, 2);
  });

  test('recall advances one wave and danger ends the game once', () {
    final game = BrickBlastLogic(random: Random(7));
    addTearDown(game.dispose);

    game.recall();
    expect(game.wave, 1);
    for (var shot = 0; shot < 6; shot++) {
      game.aim(const Offset(4, 0));
      game.launch();
      game.recall();
      expect(game.wave, shot + 2);
    }
    expect(game.over, isFalse);

    game.aim(const Offset(1, 0));
    game.launch();
    game.recall();
    expect(game.over, isTrue);
    expect(game.wave, 7);
    game.update(200);
    expect(game.finished, isTrue);
  });

  for (final size in [const Size(360, 640), const Size(640, 360)]) {
    testWidgets('opens from the catalog and fires at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final entry = localGames.singleWhere((game) => game.id == 'brick_blast');
      expect(entry.solo, isTrue);
      expect(localGames.any((game) => game.id == 'brick_breaker'), isTrue);

      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: entry.play([], (_) {}))),
      );
      final board = find.bySemanticsLabel(
        'Brick Blast board. Aim and release to shoot.',
      );
      expect(board, findsOneWidget);
      await tester.tap(board);
      await tester.pump();
      expect(find.textContaining('Recall'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
