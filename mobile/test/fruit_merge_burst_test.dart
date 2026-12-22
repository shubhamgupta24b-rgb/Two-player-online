import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/ads/ad_mob_service.dart';
import 'package:multiplayer_game/features/local_games/fruit_merge/fruit_merge_game.dart';
import 'package:multiplayer_game/features/local_games/shell/local_game_shell.dart';
import 'shell_helpers.dart';

Future<void> frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 33) {
    await tester.pump(const Duration(milliseconds: 33));
  }
}


Future<void> open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(411, 914);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: LocalGameShell(game: fruitMergeInfo)));
  await tapStart(tester);
  await frames(tester, 3200);
  final view = tester.widget<FruitBoxView>(find.byType(FruitBoxView));
  // Put a known pile in: 4 small fruits (levels 0-2) and 1 big one (level 4).
  final box = view.box;
  box.fruits
    ..clear()
    ..addAll([
      Fruit(0.15, 1.4, 0, 0),
      Fruit(0.35, 1.4, 1, 0),
      Fruit(0.55, 1.4, 2, 0),
      Fruit(0.75, 1.4, 0, 0),
      Fruit(0.5, 1.1, 4, 0),
    ]);
  await tester.pump();
  return;
}

int small(FruitBox b) => b.fruits.where((f) => f.level <= burstMaxLevel).length;

void main() {
  final realAd = debugBurstAd;
  tearDown(() => debugBurstAd = realAd);

  testWidgets('notReady: bursts anyway, no message', (tester) async {
    debugBurstAd = ({required onReward}) async => RewardedShowResult.notReady;
    await open(tester);
    final box = tester.widget<FruitBoxView>(find.byType(FruitBoxView)).box;
    expect(small(box), 4);
    await tester.tap(find.textContaining('Burst small fruits'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(small(box), 0);
    expect(box.fruits.length, 1, reason: 'the big fruit stays');
    expect(find.text('Ad not ready, try again'), findsNothing);
    expect(find.text('Watch the full ad to burst'), findsNothing);
  });

  testWidgets('failed to show: bursts anyway', (tester) async {
    debugBurstAd = ({required onReward}) async => RewardedShowResult.failed;
    await open(tester);
    final box = tester.widget<FruitBoxView>(find.byType(FruitBoxView)).box;
    await tester.tap(find.textContaining('Burst small fruits'));
    await tester.pump();
    expect(small(box), 0);
  });

  testWidgets('reward earned: bursts once', (tester) async {
    debugBurstAd = ({required onReward}) async {
      onReward();
      return RewardedShowResult.rewarded;
    };
    await open(tester);
    final box = tester.widget<FruitBoxView>(find.byType(FruitBoxView)).box;
    await tester.tap(find.textContaining('Burst small fruits'));
    await tester.pump();
    expect(small(box), 0);
    expect(find.textContaining('1 left'), findsOneWidget);
  });

  testWidgets('dismissed without reward: no burst, inline note', (tester) async {
    debugBurstAd = ({required onReward}) async => RewardedShowResult.dismissed;
    await open(tester);
    final box = tester.widget<FruitBoxView>(find.byType(FruitBoxView)).box;
    await tester.tap(find.textContaining('Burst small fruits'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(small(box), 4);
    final note = find.text('Watch the full ad to burst');
    expect(note, findsOneWidget);
    final button = tester.getRect(find.ancestor(
        of: find.textContaining('Burst small fruits'),
        matching: find.byType(OutlinedButton)));
    expect(tester.getRect(note).overlaps(button), isFalse);
  });

  testWidgets('limit: 2 bursts per game, then "Burst used up"', (tester) async {
    debugBurstAd = ({required onReward}) async => RewardedShowResult.notReady;
    await open(tester);
    final box = tester.widget<FruitBoxView>(find.byType(FruitBoxView)).box;
    for (var i = 0; i < 2; i++) {
      box.fruits.add(Fruit(0.2, 1.4, 0, 0));
      await tester.tap(find.textContaining('Burst small fruits'));
      await tester.pump();
      expect(small(box), 0, reason: 'burst ${i + 1}');
    }
    expect(find.text('Burst used up'), findsOneWidget);
    box.fruits.add(Fruit(0.2, 1.4, 0, 0));
    await tester.pump();
    final btn = tester.widget<OutlinedButton>(find.ancestor(
        of: find.text('Burst used up'), matching: find.byType(OutlinedButton)));
    expect(btn.onPressed, isNull);
    expect(small(box), 1);
  });
}
