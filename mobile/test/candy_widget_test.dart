import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/candy/candy_board.dart';
import 'package:multiplayer_game/features/local_games/candy/candy_game.dart';
import 'package:multiplayer_game/features/local_games/candy/candy_levels.dart';
import 'package:multiplayer_game/features/local_games/candy/candy_logic.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _rows = ['rrgyo', 'gbrop', 'byogb', 'yogbr', 'ogbry'];

SweetGame _game() => SweetGame(
  const SweetLevel(
    number: 99,
    world: 'Test',
    layout: ['.....', '.....', '.....', '.....', '.....'],
    colours: 5,
    moves: 20,
    goals: [Goal.score(100000)],
    stars: [1, 2, 3],
  ),
  seed: 1,
  colours: _rows,
);

Future<SweetGame> _pumpBoard(WidgetTester tester) async {
  final g = _game();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            height: 300,
            child: SweetBoard(
              game: g,
              shownScore: ValueNotifier(0),
              onSettled: () {},
              onMove: () {},
            ),
          ),
        ),
      ),
    ),
  );
  return g;
}

Offset _centre(WidgetTester tester, int r, int c) {
  final box = tester.getTopLeft(find.byType(CustomPaint).last);
  return box + Offset(c * 60 + 30, r * 60 + 30);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a swipe swaps, matches, cascades and costs a move', (
    tester,
  ) async {
    final g = await _pumpBoard(tester);
    await tester.dragFrom(_centre(tester, 0, 2), const Offset(0, 40));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(g.movesLeft, 19);
    expect(g.score, greaterThan(0));
    final s = tester.state<SweetBoardState>(find.byType(SweetBoard));
    expect(s.busy, isFalse, reason: 'all waves played');
    expect(s.shown, g.board);
  });

  testWidgets('a swipe that matches nothing slides back for free', (
    tester,
  ) async {
    final g = await _pumpBoard(tester);
    final before = List.of(g.board);
    await tester.dragFrom(_centre(tester, 4, 0), const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 100));
    final s = tester.state<SweetBoardState>(find.byType(SweetBoard));
    expect(s.busy, isTrue, reason: 'animating there and back');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(s.busy, isFalse);
    expect(g.movesLeft, 20);
    expect(g.board, before);
  });

  testWidgets('tap one sweet, then its neighbour, to swap', (tester) async {
    final g = await _pumpBoard(tester);
    await tester.tapAt(_centre(tester, 0, 2));
    await tester.pump();
    final s = tester.state<SweetBoardState>(find.byType(SweetBoard));
    expect(s.selected, 2);
    await tester.tapAt(_centre(tester, 1, 2));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(g.movesLeft, 19);
    expect(s.selected, isNull);
  });

  testWidgets('a hint appears after a few idle seconds', (tester) async {
    await _pumpBoard(tester);
    final s = tester.state<SweetBoardState>(find.byType(SweetBoard));
    expect(s.hint, isNull);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(s.hint, isNotNull);
  });

  testWidgets('the map lists every level; only level 1 is open at first', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SweetSwapPlay(onFinished: (_) {})),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Sweet Swap'), findsOneWidget);
    expect(find.text('SUGAR MEADOW'), findsOneWidget);
    expect(find.bySemanticsLabel('Level 1, 0 of 3 stars'), findsOneWidget);
    expect(find.bySemanticsLabel('Level 2, locked'), findsOneWidget);
    await tester.tap(
      find.bySemanticsLabel('Level 2, locked'),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(
      find.text('MOVES'),
      findsNothing,
      reason: 'locked levels do not open',
    );
    await tester.tap(find.text('1'));
    await tester.pump();
    expect(find.text('Level 1 · Sugar Meadow'), findsOneWidget);
    expect(find.text('MOVES'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Levels'));
    await tester.pump();
    expect(find.text('Sweet Swap'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('finishing a level saves its stars and opens the next', (
    tester,
  ) async {
    List<int>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SweetSwapPlay(
            startLevel: 2,
            seed: 4,
            onFinished: (s) => result = s,
          ),
        ),
      ),
    );
    await tester.pump();
    final s = tester.state<SweetBoardState>(find.byType(SweetBoard));
    final g = s.g;
    var guard = 0;
    while (!g.over && guard++ < 40) {
      final m = g.findMove()!;
      s.trySwap(m.$1, m.$2);
      for (var i = 0; i < 80 && s.busy; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    expect(g.over, isTrue);
    expect(
      find.text(g.won ? 'Level complete!' : 'Out of moves'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(result, [g.score]);
    final p = await SharedPreferences.getInstance();
    if (g.won) {
      expect(p.getInt('sweet_swap_stars_2'), g.stars);
      expect(p.getInt('level_candy_crush'), 3);
    } else {
      expect(p.getInt('sweet_swap_stars_2'), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in const [Size(320, 568), Size(411, 914)]) {
    for (final scale in const [1.0, 1.3]) {
      testWidgets(
        'map and levels fit ${size.width.toInt()}x${size.height.toInt()} at ${scale}x text',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          Widget app(Widget child) => MaterialApp(
            builder: (context, c) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: c!,
            ),
            home: Scaffold(body: child),
          );
          await tester.pumpWidget(app(SweetSwapPlay(onFinished: (_) {})));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          for (final n in [1, 11, 13, 21, 24]) {
            await tester.pumpWidget(
              app(
                SweetSwapPlay(
                  key: ValueKey(n),
                  startLevel: n,
                  seed: n,
                  onFinished: (_) {},
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 300));
            expect(
              find.text('Level $n · ${sweetLevels[n - 1].world}'),
              findsOneWidget,
            );
            final board = tester.getSize(find.byType(SweetBoard));
            expect(board.width, greaterThan(200));
          }
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
