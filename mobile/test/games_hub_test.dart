import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/games/game_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pumpHub(
  WidgetTester tester, [
  Map<String, Object> prefs = const {},
]) async {
  tester.view.physicalSize = const Size(411, 914);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  await tester.pumpWidget(const MaterialApp(home: LocalGamesHubScreen()));
  await tester.pumpAndSettle();
}

void main() {
  test('Smash Karts is absent from online and local game catalogs', () {
    expect(gameCatalog.any((game) => game.id == 'smash_karts'), isFalse);
    expect(localGames.any((game) => game.id == 'smash_karts'), isFalse);
  });

  test('Brick Blast is solo and both removed racing games are absent', () {
    final local = localGames.map((game) => game.id);
    final online = gameCatalog.map((game) => game.id);
    expect(local, contains('brick_blast'));
    expect(online, isNot(contains('brick_blast')));
    for (final id in ['hill_climb', 'bike_race']) {
      expect(local, isNot(contains(id)));
      expect(online, isNot(contains(id)));
    }
  });

  testWidgets('solo catalogue shows games without search or category buttons', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(home: LocalGamesHubScreen(players: 1)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Fruit Merge'), findsOneWidget);
    expect(find.text('2048'), findsOneWidget);
  });

  testWidgets('long pressing a game stars it', (tester) async {
    await pumpHub(tester);
    await tester.ensureVisible(find.text('Ludo'));
    await tester.longPress(find.text('Ludo'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Unstar Ludo'), findsOneWidget);
  });

  testWidgets('recently played games come first', (tester) async {
    await pumpHub(tester, {
      'recent_games': ['bingo', 'ludo'],
    });
    expect(find.text('RECENTLY PLAYED'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Play .* again\$')), findsNWidgets(2));
  });
}
