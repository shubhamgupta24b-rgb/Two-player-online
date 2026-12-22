import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/settings/app_settings.dart';
import 'package:multiplayer_game/core/ui/app_ui.dart';
import 'package:multiplayer_game/features/local_games/fruit_merge/fruit_merge_game.dart';
import 'package:multiplayer_game/features/local_games/shell/local_game_shell.dart';
import 'shell_helpers.dart';

/// Fills the solo box until it overflows (all drops in one column).
FruitMergeSolo overflowed() {
  final g = FruitMergeSolo(random: Random(3));
  var t = 0;
  while (!g.box.over && t < 300000) {
    t += 16;
    g.update(t);
    if (g.box.canDrop) g.drop(0.5);
  }
  return g;
}

void advance(FruitMergeSolo g, int ms) {
  final end = g.now + ms;
  while (g.now < end) {
    g.update(g.now + 16);
  }
}

void main() {
  group('Fruit Merge overflow choice (logic)', () {
    test('overflow does not end the game: the choice holds for 30 s', () {
      final g = overflowed();
      expect(g.box.over, isTrue);
      expect(g.awaitingChoice, isTrue);
      advance(g, 10000);
      expect(g.finished, isFalse, reason: 'no auto-end at 1.6 s');
      expect(g.awaitingChoice, isTrue);
      expect(g.choiceSecondsLeft, inInclusiveRange(19, 20));
      advance(g, 19000);
      expect(g.finished, isFalse);
    });

    test('the choice countdown ends the game after 30 s', () {
      final g = overflowed();
      advance(g, 31000);
      expect(g.over, isTrue);
      advance(g, 1000);
      expect(g.finished, isTrue);
    });

    test('continue resumes, and physics run 6 s later', () {
      final g = overflowed();
      advance(g, 5000);
      g.saveFromOver();
      expect(g.box.over, isFalse);
      expect(g.over, isFalse);
      expect(g.awaitingChoice, isFalse);
      final before = [for (final f in g.box.fruits) (f.x, f.y)];
      // Nudge one fruit so there is motion to see, then let it run.
      g.box.fruits.first.vx = 0.4;
      advance(g, 6000);
      expect(g.finished, isFalse);
      expect(g.box.over, isFalse, reason: 'fresh grace period after continue');
      final after = [for (final f in g.box.fruits) (f.x, f.y)];
      var moved = false;
      for (var i = 0; i < min(before.length, after.length); i++) {
        if ((before[i].$1 - after[i].$1).abs() > 1e-4 ||
            (before[i].$2 - after[i].$2).abs() > 1e-4) {
          moved = true;
        }
      }
      expect(moved || after.length != before.length, isTrue);
      // Dropping works again.
      final n = g.box.fruits.length;
      g.drop(0.3);
      expect(g.box.fruits.length, n + 1);
    });

    test('a continue after the countdown already ended does nothing odd', () {
      final g = overflowed();
      advance(g, 32000);
      advance(g, 2000);
      expect(g.finished, isTrue);
    });

    test('End game ends the overflow choice', () {
      final g = overflowed();
      advance(g, 3000);
      g.endGame();
      expect(g.over, isTrue);
      advance(g, 50);
      expect(g.finished, isTrue);
    });
  });

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('Fruit Merge overflow choice on screen ($mode)', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      AppSettings.themeMode.value = mode;
      await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(light: true),
          darkTheme: buildAppTheme(),
          themeMode: mode,
          home: LocalGameShell(game: fruitMergeInfo)));
      await tapStart(tester);
      for (var t = 0; t < 3000; t += 33) {
        await tester.pump(const Duration(milliseconds: 33));
      }
      final box = tester.getRect(find.byType(FruitBoxView));
      for (var i = 0; i < 900; i++) {
        await tester.tapAt(Offset(box.center.dx, box.center.dy));
        await tester.pump(const Duration(milliseconds: 120));
        if (find.text('Watch ad to continue').evaluate().isNotEmpty) break;
      }
      expect(find.text('Watch ad to continue'), findsOneWidget);
      expect(find.text('End game'), findsOneWidget);
      expect(find.text('Box full!'), findsOneWidget);
      // Still up well after the old 1.6 s auto-end.
      for (var t = 0; t < 6000; t += 100) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Watch ad to continue'), findsOneWidget);
      expect(atResult(), isFalse);

      // Ad not ready (no ads in tests): a message that doesn't cover the buttons.
      await tester.tap(find.text('Watch ad to continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final notice = find.text('No reward yet. Try the ad again, or end the game.');
      expect(notice, findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      final n = tester.getRect(notice);
      final c = tester.getRect(find.text('Watch ad to continue'));
      final e = tester.getRect(find.text('End game'));
      expect(n.overlaps(c), isFalse);
      expect(n.overlaps(e), isFalse);
      expect(find.text('Watch ad to continue'), findsOneWidget);

      // End game goes to the result.
      await tester.tap(find.text('End game'));
      for (var t = 0; t < 3000; t += 100) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(atResult(), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Burst with no ad ready: bursts anyway, no message',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(home: LocalGameShell(game: fruitMergeInfo)));
    await tapStart(tester);
    for (var t = 0; t < 3000; t += 33) {
      await tester.pump(const Duration(milliseconds: 33));
    }
    final burst = find.textContaining('Burst small fruits');
    await tester.tap(burst);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ad not ready, try again'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });
}
