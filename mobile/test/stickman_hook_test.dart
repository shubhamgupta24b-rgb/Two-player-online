import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/solo/stickman_hook.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void run(StickmanHookLogic g, int fromMs, int toMs) {
    for (var t = fromMs; t <= toMs; t += 16) {
      g.update(t);
    }
  }

  test('a new run is not over right after the start', () {
    final g = StickmanHookLogic(random: Random(1));
    run(g, 16, 600);
    expect(g.over, isFalse);
    expect(g.y, greaterThan(StickmanHookLogic.groundY + 0.3));
  });

  test('the first hook is within reach of the start position', () {
    final g = StickmanHookLogic(random: Random(2));
    g.grab();
    expect(g.attached, isTrue);
  });

  test('holding from the start keeps the stickman swinging, not dead', () {
    final g = StickmanHookLogic(random: Random(3));
    g.grab();
    run(g, 16, 3000);
    expect(g.over, isFalse);
  });

  test('holding grabs the first hook that comes into range', () {
    final g = StickmanHookLogic(random: Random(4));
    g.x = 30;
    g.y = 12; // nothing in range yet
    g.grab();
    expect(g.attached, isFalse);
    for (var t = 16; t < 2000 && !g.attached && !g.over; t += 16) {
      g.update(t);
    }
    expect(g.attached || g.over, isTrue);
  });

  test('without any input the run ends on the ground, after the grace period', () {
    final g = StickmanHookLogic(random: Random(5));
    run(g, 16, 5000);
    expect(g.over, isTrue);
  });

  test('reaching the flag starts the next level instead of ending the run', () {
    final g = StickmanHookLogic(random: Random(6));
    g.x = StickmanHookLogic.levelLength - 0.01;
    g.y = 8;
    g.vy = 0;
    g.update(16);
    g.update(32);
    expect(g.level, 2);
    expect(g.over, isFalse);
    expect(g.finishX, StickmanHookLogic.levelLength * 2);
    expect(g.score, greaterThanOrEqualTo(100));
  });

  test('hooks never hang low enough to swing into the ground', () {
    final g = StickmanHookLogic(random: Random(7));
    for (final h in g.hooks.where((h) => !h.goal && h.x > 3)) {
      expect(h.y - StickmanHookLogic.grabRange,
          greaterThan(StickmanHookLogic.groundY + 0.3));
    }
  });
}
