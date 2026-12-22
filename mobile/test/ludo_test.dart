import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/ui/game_kit.dart';
import 'package:multiplayer_game/features/guess_person/models/gp_player.dart';
import 'package:multiplayer_game/features/local_games/ludo/ludo_game.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/features/local_games/shell/result_screen.dart';

/// Rules, pacing (timer, auto-moves, busy) and single-tap handling of Ludo.
void main() {
  group('rules', () {
    test('seats: blue starts bottom-left, play goes clockwise', () {
      expect(LudoLogic(players: 2).seats, [3, 1]);
      expect(LudoLogic(players: 3).seats, [3, 0, 1]);
      expect(LudoLogic(players: 4).seats, [3, 0, 1, 2]);
    });

    test('a token enters only on a 6, and the 6 rolls again', () {
      final g = LudoLogic(players: 2);
      for (var r = 1; r <= 5; r++) {
        final t = LudoLogic(players: 2)..roll(r);
        expect(t.turn, 1, reason: 'no token can leave the yard on a $r');
      }
      g.roll(6);
      expect(g.movable, [0, 1, 2, 3]);
      g.move(2);
      expect(g.tokens[0][2], 0, reason: 'on its start square');
      expect(g.turn, 0, reason: 'a 6 gives another roll');
      expect(g.phase, LudoPhase.roll);
    });

    test('three 6s in a row forfeit the turn', () {
      final g = LudoLogic(players: 2);
      g.tokens[0][0] = 0;
      g.roll(6);
      g.move(0);
      g.roll(6);
      g.move(0);
      expect(g.turn, 0);
      g.roll(6);
      expect(g.message, contains('Three 6s'));
      expect(g.turn, 1);
      expect(g.phase, LudoPhase.roll);
      expect(g.sixesInARow, 0);
    });

    test('capturing off a safe square sends it home and rolls again', () {
      final g = LudoLogic(players: 2);
      g.tokens[0][0] = 12;
      final cell = g.trackIndex(0, 15)!;
      expect(LudoLogic.safeCells.contains(cell), isFalse);
      g.tokens[1][0] = (cell - g.startOf(1) + 52) % 52;
      g.roll(3);
      expect(g.captures(0, 0), isTrue);
      g.move(0);
      expect(g.tokens[1][0], -1);
      expect(g.message, contains('Captured'));
      expect(g.turn, 0, reason: 'extra turn');
    });

    test('rivals share safe squares (start squares and stars)', () {
      for (final cell in LudoLogic.safeCells) {
        final g = LudoLogic(players: 2);
        final from = (cell - g.startOf(0) - 2 + 52) % 52;
        if (from > 48) continue;
        g.tokens[0][0] = from;
        g.tokens[1][0] = (cell - g.startOf(1) + 52) % 52;
        g.roll(2);
        g.move(0);
        expect(g.tokens[1][0], isNot(-1), reason: 'safe cell $cell');
      }
    });

    test('getting home needs the exact roll and gives an extra turn', () {
      final g = LudoLogic(players: 2);
      g.tokens[0] = [LudoLogic.home - 3, -1, -1, -1];
      g.roll(4);
      expect(g.turn, 1, reason: 'overshoot: no move');
      g.roll(1);
      g.roll(3);
      g.move(0);
      expect(g.tokens[0][0], LudoLogic.home);
      expect(g.message, contains('home'));
      expect(g.turn, 0, reason: 'home earns another roll');
    });

    test('first with all four home wins; the rest are ranked by progress', () {
      final g = LudoLogic(players: 3);
      g.tokens[0] = [56, 56, 56, 55];
      g.tokens[1] = [30, 20, -1, -1];
      g.tokens[2] = [5, -1, -1, -1];
      g.roll(1);
      g.move(3);
      expect(g.finished, isTrue);
      expect(g.winner, 0);
      final s = g.scores;
      expect(s[0], 100);
      expect(s[1], greaterThan(s[2]));
      expect(s[1], lessThan(100));
    });

    test('the best simple move prefers a capture', () {
      final g = LudoLogic(players: 2);
      g.tokens[0] = [10, 30, -1, -1];
      final cell = g.trackIndex(0, 14)!;
      g.tokens[1][0] = (cell - g.startOf(1) + 52) % 52;
      g.roll(4);
      expect(g.bestMove(), 0);
    });
  });

  group('pacing', () {
    test('nothing can be done while the dice shakes or tokens hop', () {
      final g = LudoLogic(players: 2, paced: true)..tokens[0][0] = 4;
      g.tokens[0][1] = 9;
      g.update(0);
      expect(g.roll(3), 3);
      expect(g.busy, isTrue);
      expect(g.move(0), isFalse, reason: 'dice still shaking');
      g.update(LudoLogic.shakeMs);
      expect(g.move(0), isTrue);
      expect(g.busy, isTrue, reason: '3 hops');
      g.update(LudoLogic.shakeMs + 100);
      expect(g.roll(), isNull, reason: 'still hopping');
      g.update(LudoLogic.shakeMs + 3 * LudoLogic.hopMs);
      expect(g.busy, isFalse);
    });

    test('a single possible move plays itself', () {
      final g = LudoLogic(players: 2, paced: true)..tokens[0][0] = 4;
      g.update(0);
      g.roll(2);
      expect(g.forcedMove, isTrue);
      g.update(LudoLogic.shakeMs + LudoLogic.autoDelayMs);
      expect(g.tokens[0][0], 6);
    });

    test('all tokens in the yard on a 6 is one move too', () {
      final g = LudoLogic(players: 2, paced: true);
      g.update(0);
      g.roll(6);
      expect(g.forcedMove, isTrue);
      g.update(LudoLogic.shakeMs + LudoLogic.autoDelayMs);
      expect(g.tokens[0].where((t) => t == 0).length, 1);
    });

    test('a real choice waits for the player', () {
      final g = LudoLogic(players: 2, paced: true)
        ..tokens[0][0] = 4
        ..tokens[0][1] = 9;
      g.update(0);
      g.roll(2);
      expect(g.forcedMove, isFalse);
      g.update(LudoLogic.shakeMs + 2000);
      expect(g.tokens[0].take(2), [4, 9]);
    });

    test('no moves: a short note, then the turn passes', () {
      final g = LudoLogic(players: 2, paced: true);
      g.update(0);
      g.roll(3);
      expect(g.message, 'No moves with a 3');
      expect(g.turn, 1);
      expect(g.busy, isTrue, reason: 'the note shows first');
      g.update(LudoLogic.shakeMs + LudoLogic.noteMs);
      expect(g.busy, isFalse);
    });

    test('when the turn timer runs out it rolls and moves for them', () {
      final g = LudoLogic(players: 2, paced: true, random: Random(1))
        ..tokens[0] = [4, 9, 20, 30];
      g.update(0);
      g.update(LudoLogic.turnMs - 1);
      expect(g.rolls, 0);
      g.update(LudoLogic.turnMs);
      expect(g.rolls, 1, reason: 'auto-roll');
      final before = List.of(g.tokens[0]);
      final best = g.bestMove();
      g.update(g.busyUntil + LudoLogic.autoDelayMs);
      expect(best, isNotNull);
      expect(g.tokens[0][best!], isNot(before[best]), reason: 'auto-move');
    });

    test('when the timer runs out mid-choice it plays the best move', () {
      final g = LudoLogic(players: 2, paced: true)..tokens[0] = [4, 9, -1, -1];
      final cell = g.trackIndex(0, 11)!;
      g.tokens[1][0] = (cell - g.startOf(1) + 52) % 52;
      g.update(0);
      g.roll(2);
      g.update(g.deadline);
      expect(g.tokens[0][1], 11, reason: 'the capture');
      expect(g.tokens[1][0], -1);
    });

    test('relay save/load keeps the pacing', () {
      final spec = ludoInfo.online!;
      final host = spec.create(2) as LudoLogic;
      host.tokens[0][0] = 4;
      host.update(1000);
      host.roll(2);
      final saved = jsonDecode(jsonEncode(spec.save(host)));
      final guest = spec.create(2) as LudoLogic;
      spec.load(guest, saved, 1);
      expect(jsonEncode(spec.save(guest)), jsonEncode(saved));
      expect(guest.busyUntil, host.busyUntil);
      expect(guest.deadline, host.deadline);
      expect(guest.autoAt, host.autoAt);
    });
  });

  group('taps', () {
    final players = defaultPlayers(2);

    Future<LudoTableState> show(
      WidgetTester tester,
      LudoLogic g, {
      int me = 0,
    }) async {
      tester.view.physicalSize = const Size(411, 914);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: g,
              builder: (context, _) =>
                  ludoInfo.online!.view(context, g, players, me),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      return tester.state<LudoTableState>(find.byType(LudoTable));
    }

    Finder painted<T>() =>
        find.byWidgetPredicate((w) => w is CustomPaint && w.painter is T);

    Future<void> tapCell(WidgetTester tester, Offset cell) async {
      final r = tester.getRect(painted<LudoBoardPainter>());
      await tester.tapAt(r.topLeft + cell * (r.width / 15));
      await tester.pump();
    }

    testWidgets('one tap rolls; more taps while it shakes are ignored', (
      tester,
    ) async {
      final g = LudoLogic(players: 2);
      final t = await show(tester, g);
      expect(t.canRoll, isTrue);
      await tester.tap(painted<DiePainter>());
      await tester.pump();
      expect(g.rolls, 1);
      expect(t.animating, isTrue);
      await tester.tap(painted<DiePainter>(), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(g.rolls, 1, reason: 'not queued');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'a tap near a glowing token moves it; taps while it hops do nothing',
      (tester) async {
        final g = LudoLogic(players: 2)
          ..tokens[0][0] = 4
          ..tokens[0][1] = 20;
        final t = await show(tester, g);
        g.roll(3);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(t.canPick, isTrue);
        final c = t.restAt(0, 0, 4);
        await tapCell(
          tester,
          c + const Offset(0.6, 0.3),
        ); // a little off-centre
        expect(g.tokens[0][0], 7);
        expect(t.animating, isTrue);
        g.turn = 0; // pretend it's still this player's go
        g.phase = LudoPhase.move;
        g.lastRoll = 3;
        await tapCell(tester, t.restAt(0, 1, 20));
        expect(g.tokens[0][1], 20, reason: 'ignored during the hop');
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('a tap on a stacked square moves exactly one token', (
      tester,
    ) async {
      final g = LudoLogic(players: 2)
        ..tokens[0][0] = 4
        ..tokens[0][1] = 4
        ..tokens[0][2] = 20;
      final t = await show(tester, g);
      g.roll(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tapCell(tester, t.restAt(0, 0, 4));
      expect(g.tokens[0].where((x) => x == 6).length, 1);
      expect(g.tokens[0].where((x) => x == 4).length, 1);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a tap on the yard brings a token out on a 6', (tester) async {
      final g = LudoLogic(players: 2)..tokens[0][0] = 10;
      final t = await show(tester, g);
      g.roll(6);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tapCell(tester, const Offset(1.2, 13.8)); // corner of the blue yard
      expect(g.tokens[0].where((x) => x == 0).length, 1);
      expect(t.canPick, isFalse);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets("taps do nothing on someone else's turn", (tester) async {
      final g = LudoLogic(players: 2);
      final t = await show(tester, g, me: 1);
      expect(t.canRoll, isFalse);
      await tester.tap(painted<DiePainter>());
      await tester.pump();
      expect(g.rolls, 0);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('a capture shake does not restart the game below it', (
    tester,
  ) async {
    final g = LudoLogic(players: 2);
    await tester.pumpWidget(
      MaterialApp(
        home: FeedbackLayer(
          child: ListenableBuilder(
            listenable: g,
            builder: (context, _) =>
                ludoInfo.online!.view(context, g, defaultPlayers(2), 0),
          ),
        ),
      ),
    );
    final before = tester.state<LudoTableState>(find.byType(LudoTable));
    tester.state<GameFeedback>(find.byType(FeedbackLayer)).shake();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester.state<LudoTableState>(find.byType(LudoTable)),
      same(before),
      reason: 'same table state: nothing was rebuilt from scratch',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'results heading: "You win!" for the local player, "<Name> wins!" for others',
    (tester) async {
      final game = localGames.firstWhere((g) => g.id == 'ludo');
      Future<void> show(String winner) async {
        final players = [
          GpPlayer(name: winner, color: gpPlayerColors[0], score: 100),
          GpPlayer(name: 'Other', color: gpPlayerColors[1], score: 40),
        ];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ResultScreen(
                game: game,
                players: players,
                extras: ResultExtras(),
                onRematch: () {},
                onChangePlayers: () {},
                onExit: () {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 3));
      }

      await show('You');
      expect(find.textContaining('You win!', findRichText: true), findsWidgets);
      expect(find.textContaining('You wins', findRichText: true), findsNothing);
      await show('Meera');
      expect(
        find.textContaining('Meera wins!', findRichText: true),
        findsWidgets,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final size in const [
    Size(800, 600),
    Size(360, 800),
    Size(411, 914),
    Size(320, 480),
    Size(360, 360),
  ]) {
    testWidgets(
      'the table fits a ${size.width.toInt()}x${size.height.toInt()} screen',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final n in [2, 4]) {
          final g = LudoLogic(players: n);
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (c) =>
                      ludoInfo.online!.view(c, g, defaultPlayers(n), 0),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull, reason: '$n players');
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
