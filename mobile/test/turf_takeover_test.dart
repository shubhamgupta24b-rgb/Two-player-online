import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/guess_person/models/gp_player.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/features/local_games/turf_takeover/turf_takeover_game.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'shell_helpers.dart';

/// Seat 0 starts at the bottom of the map, at (48, 74.4), facing up; nothing starts
/// until the first update.
TurfLogic arena({int players = 2, int fillers = 0, int durationMs = 600000}) =>
    TurfLogic(
      players: players,
      fillers: fillers,
      startDelayMs: 0,
      durationMs: durationMs,
    );

void run(TurfLogic g, int ms) {
  final end = g.now + ms;
  while (g.now < end && !g.ended) {
    g.update(g.now + 16);
  }
}

/// Steers seat 0 to (x, y) at the capped turn rate.
void goTo(TurfLogic g, double x, double y, {int maxMs = 6000}) {
  final end = g.now + maxMs;
  while (g.now < end && g.alive[0] && !g.ended) {
    if ((Offset(g.px[0], g.py[0]) - Offset(x, y)).distance < 0.8) return;
    g.aimAt(0, atan2(y - g.py[0], x - g.px[0]));
    g.update(g.now + 16);
  }
}

int cell(TurfLogic g, double x, double y) => g.cellAt(x, y);

void main() {
  test('everyone starts with a round patch of land inside a big round map', () {
    for (var n = 2; n <= 10; n++) {
      final g = arena(players: min(n, 6), fillers: max(0, n - 6));
      expect(g.count, n);
      expect(g.arenaCells, closeTo(pi * 48 * 48, 200));
      for (var p = 0; p < n; p++) {
        expect(g.land[p], greaterThan(25));
        expect(g.owner[cell(g, g.px[p], g.py[p])], p);
        expect(g.alive[p], isTrue);
      }
    }
    final g = arena();
    expect(g.px[0], closeTo(48, 0.01));
    expect(g.py[0], greaterThan(70), reason: 'seat 1 starts at the bottom');
    expect(g.ang[0], closeTo(-pi / 2, 0.01), reason: 'facing up, into the map');
  });

  test(
    'movement is smooth: the block turns toward its aim at a capped rate',
    () {
      final g = arena()..parked.add(1);
      g.aimAt(0, 0); // right, from facing up
      g.update(33);
      final turned = g.ang[0] + pi / 2;
      expect(turned, greaterThan(0));
      expect(
        turned,
        lessThanOrEqualTo(TurfLogic.maxCatchUp * 5.0 * 0.033 + 1e-6),
        reason: 'capped turn rate',
      );
      run(g, 1000);
      expect(g.ang[0], closeTo(0, 0.01));
      expect(g.px[0], greaterThan(50));
    },
  );

  test('a loop out and back claims the trail plus everything inside it', () {
    final g = arena()..parked.add(1);
    final before = g.land[0];
    goTo(g, 48, 64);
    goTo(g, 55, 64);
    goTo(g, 55, 72);
    final trail = g.trailCount[0];
    expect(trail, greaterThan(15));
    expect(g.trailPts[0].length, greaterThan(20));
    goTo(g, 48, 74.4);
    expect(g.alive[0], isTrue);
    expect(g.trailCount[0], 0);
    expect(g.lastEvent?.kind, 'capture');
    final gained = g.land[0] - before;
    expect(
      gained,
      greaterThan(trail + 20),
      reason: 'the inside of the loop too',
    );
    expect(g.owner[cell(g, 52, 68)], 0);
    expect(g.lastEvent!.value, (gained * 10000 / g.arenaCells).round());
    expect(g.pops, isNotEmpty, reason: 'the +% popup');
  });

  test('flood fill takes rival land inside the loop', () {
    final g = arena()..parked.add(1);
    final n = g.size;
    for (var y = 67; y <= 69; y++) {
      for (var x = 51; x <= 53; x++) {
        g.owner[y * n + x] = 1;
      }
    }
    g.recount();
    final rival = g.land[1];
    goTo(g, 48, 64);
    goTo(g, 55, 64);
    goTo(g, 55, 72);
    goTo(g, 48, 74.4);
    expect(g.owner[67 * n + 52], 0);
    expect(g.land[1], rival - 9);
    expect(g.alive[1], isTrue);
  });

  test('taking a rival\'s last land knocks them out', () {
    final g = arena(players: 3)..parked.addAll([1, 2]);
    final n = g.size;
    for (var i = 0; i < g.owner.length; i++) {
      if (g.owner[i] == 1) g.owner[i] = -1;
    }
    for (var y = 67; y <= 69; y++) {
      for (var x = 51; x <= 53; x++) {
        g.owner[y * n + x] = 1;
      }
    }
    g.recount();
    goTo(g, 48, 64);
    goTo(g, 55, 64);
    goTo(g, 55, 72);
    goTo(g, 48, 74.4);
    expect(g.alive[1], isFalse);
    expect(g.outBy[1], 0);
    expect(g.kills[0], 1);
    expect(g.lastEvent?.cause, 'land');
    expect(
      g.bursts.any((b) => b.seat == 1),
      isTrue,
      reason: 'breaks into squares',
    );
  });

  test('running into a rival\'s trail knocks them out (you get the kill)', () {
    final g = arena(players: 3)..parked.addAll([1, 2]);
    final n = g.size;
    for (var x = 40; x <= 56; x++) {
      final c = 66 * n + x;
      g.trail[c] = 1;
      g.trailSeq[c] = g.trailCount[1]++;
      g.trailPts[1].addAll([x + 0.5, 66.5]);
    }
    goTo(g, 48, 60);
    expect(g.alive[0], isTrue);
    expect(g.alive[1], isFalse);
    expect(g.outBy[1], 0);
    expect(g.kills[0], 1);
    expect(
      g.trail.where((t) => t == 1),
      isEmpty,
      reason: 'their trail is gone',
    );
    expect(g.land[1], 0, reason: 'their land is gone');
  });

  test('touching your own trail knocks you out', () {
    final g = arena(players: 3)..parked.addAll([1, 2]);
    goTo(g, 48, 63);
    g.turn(0, 1); // hold right: a tight circle back across the trail
    run(g, 3000);
    expect(g.alive[0], isFalse);
    expect(g.lastEvent?.cause, 'self');
    expect(g.outBy[0], -1);
  });

  test('the edge of the map knocks you out', () {
    final g = arena(players: 3)..parked.addAll([1, 2]);
    g.aimAt(0, pi / 2); // down, toward the near edge
    run(g, 8000);
    expect(g.alive[0], isFalse);
    expect(g.lastEvent?.cause, 'wall');
  });

  test('the circular rim stays playable up to the wall on every side', () {
    for (var side = 0; side < 8; side++) {
      final g = arena()..parked.add(1);
      final a = side * pi / 4;
      g.px[0] = g.radius + cos(a) * (g.radius - 0.4);
      g.py[0] = g.radius + sin(a) * (g.radius - 0.4);
      g.ang[0] = a;
      g.step();
      g.step();
      expect(g.alive[0], isTrue, reason: 'approach $side');
      g.step();
      expect(g.alive[0], isFalse, reason: 'approach $side');
      expect(g.lastEvent?.cause, 'wall');
    }
  });

  test('a near-corner move only hits the side it passes through', () {
    final g = arena()..parked.add(1);
    g.px[0] = 47.9;
    g.py[0] = 47.97;
    g.ang[0] = pi / 4;
    final missed = cell(g, 48, 47);
    final crossed = cell(g, 47, 48);
    g.trail[missed] = 1;
    g.step();
    expect(g.alive[1], isTrue);
    expect(g.trail[missed], 1);
    expect(g.trail[crossed], 0);
    expect(g.trail[cell(g, 48, 48)], 0);
  });

  test('an exact corner leaves an orthogonally connected trail', () {
    final g = arena()..parked.add(1);
    g.px[0] = g.py[0] = 47.9;
    g.ang[0] = pi / 4;
    g.step();
    expect(g.trail[cell(g, 48, 48)], 0);
    expect(g.trail[cell(g, 48, 47)], 0);
    expect(g.trail[cell(g, 47, 48)], -1);
  });

  test('an exact rim corner uses the playable side cell', () {
    final g = arena()..parked.add(1);
    g.px[0] = 54.9;
    g.py[0] = 0.9;
    g.ang[0] = pi / 4;
    g.step();
    expect(g.trail[cell(g, 55, 1)], 0);
    expect(g.trail[cell(g, 54, 1)], 0);
    expect(g.trail[cell(g, 55, 0)], -1);
  });

  test('a clipped rim cell can be crossed without painting outside', () {
    final g = arena()..parked.add(1);
    g.px[0] = 48.9;
    g.py[0] = 0.7;
    g.ang[0] = 0;
    // The cell at (55, 0) overlaps the circle, but its centre is outside it.
    final fringe = cell(g, 55, 0);
    expect(g.inside[fringe], 0);
    for (var i = 0; i < 31; i++) {
      g.step();
    }
    expect(g.cellAt(g.px[0], g.py[0]), fringe);
    expect(g.alive[0], isTrue);
    expect(g.trail[fringe], -1);
    expect(g.owner[fringe], -1);
  });

  test('the grid border can still reach the exterior during capture', () {
    final g = arena();
    final opening = cell(g, 48, 0);
    expect(g.inside[opening], 1);
    g.owner[cell(g, 47, 0)] = 0;
    g.owner[cell(g, 49, 0)] = 0;
    g.trail[cell(g, 48, 1)] = 0;
    expect(g.capture(0), 1);
    expect(g.owner[opening], -1);
  });

  test('time up: the biggest share of the map wins', () {
    final g = TurfLogic(players: 2, startDelayMs: 0, durationMs: 1000)
      ..parked.addAll([0, 1]);
    final n = g.size;
    for (var x = 40; x < 50; x++) {
      g.owner[50 * n + x] = 0;
    }
    g.recount();
    run(g, 1200);
    expect(g.finished, isTrue);
    expect(g.scores[0], greaterThan(g.scores[1]));
    expect(g.scores.length, 2);
    expect(g.percent(0), endsWith('%'));
  });

  test('last one standing ends the round; knocked-out players score 0', () {
    final g = arena(players: 2)..parked.add(1);
    g.aimAt(0, pi / 2);
    run(g, 8000);
    expect(g.finished, isTrue);
    expect(g.scores[0], 0);
    expect(g.scores[1], greaterThan(0));
  });

  test('one person: the game-over card holds the results until CONTINUE', () {
    final g = arena(players: 3, fillers: 2)
      ..watchSeats = 1
      ..holdForCard = true
      ..parked.addAll([1, 2, 3, 4]);
    g.aimAt(0, pi / 2);
    run(g, 8000);
    expect(g.ended, isTrue);
    expect(g.finished, isFalse);
    g.acknowledge();
    expect(g.finished, isTrue);

    final h = arena(players: 3)
      ..watchSeats = 1
      ..holdForCard = true
      ..parked.addAll([1, 2]);
    h.aimAt(0, pi / 2);
    run(h, 8000);
    final at = h.now;
    while (!h.finished && h.now < at + 20000) {
      h.update(h.now + 100);
    }
    expect(h.finished, isTrue, reason: 'continues by itself after a while');
  });

  test('a 1.5 s frame stall runs at most 2 steps: no mass knock-outs', () {
    final g = arena(players: 2, fillers: 6);
    g.botSeats.addAll([0, 1]);
    run(g, 3000);
    final alive = List.of(g.alive);
    final steps = g.stepNo;
    final x = List.of(g.px), y = List.of(g.py);
    g.update(g.now + 1500); // the phone froze for 1.5 s
    expect(g.stepNo - steps, lessThanOrEqualTo(TurfLogic.maxCatchUp));
    expect(g.alive, alive, reason: 'nobody ran blind into a wall');
    for (var p = 0; p < g.count; p++) {
      if (!g.alive[p]) continue;
      expect(
        (Offset(g.px[p], g.py[p]) - Offset(x[p], y[p])).distance,
        lessThan(0.5),
        reason: 'moved two steps at most',
      );
      expect(
        (Offset(g.px[p], g.py[p]) - const Offset(48, 48)).distance,
        lessThan(48),
      );
    }
    final before = g.stepNo;
    g.update(g.now + 16);
    expect(g.stepNo, before, reason: 'the missed time was dropped');
    run(g, 1000);
    expect(g.stepNo - before, inInclusiveRange(25, 35));
  });

  test(
    'computer players loop out, grab land and finish, 2 to 8 on the map',
    () {
      for (var n = 2; n <= 6; n++) {
        final g = arena(players: n, fillers: 8 - n, durationMs: 30000);
        g.botSeats.addAll(List.generate(n, (i) => i));
        final start = List.of(g.land);
        run(g, 5000);
        expect(g.aliveCount, greaterThanOrEqualTo(3), reason: 'not a massacre');
        run(g, 30000);
        expect(g.finished, isTrue);
        var grew = false;
        for (var p = 0; p < g.count; p++) {
          if (g.peak[p] > (start[p] * 10000 / g.arenaCells).round() + 20) {
            grew = true;
          }
        }
        expect(grew, isTrue, reason: 'someone captured land ($n seats)');
      }
    },
  );

  test('online: state survives the trip host -> JSON -> guest', () {
    final info = localGames.firstWhere((g) => g.id == 'paper_territory');
    expect(info.title, 'Area Capture');
    expect(info.maxPlayers, 6);
    final spec = info.online!;
    final host = spec.create(4) as TurfLogic;
    host.botSeats.addAll([0, 1, 2, 3]);
    run(host, 4000);
    final json = jsonEncode(spec.save(host));
    expect(json.length, lessThan(64 * 1024), reason: 'fits the relay limit');
    final saved = jsonDecode(json) as Map<String, dynamic>;
    final guest = spec.create(4) as TurfLogic;
    spec.load(guest, saved, 1);
    expect(guest.owner, host.owner);
    expect(guest.alive, host.alive);
    expect(guest.land, host.land);
    expect(guest.kills, host.kills);
    for (var p = 0; p < 4; p++) {
      expect(guest.px[p], closeTo(host.px[p], 0.01));
      expect(guest.trailPts[p].length, host.trailPts[p].length);
    }
    expect(guest.now, host.now);

    final h = spec.create(2) as TurfLogic;
    spec.apply(h, 1, 'aim', [0, 1571]);
    expect(h.aim[0], isNull, reason: 'only your own block');
    spec.apply(h, 0, 'aim', [0, 1571]);
    expect(h.aim[0], closeTo(1.571, 0.001));
  });

  test('land runs survive a round trip', () {
    final g = arena(players: 3);
    final copy = arena(players: 3);
    copy.owner.fillRange(0, copy.owner.length, -1);
    copy.loadOwnerRuns(g.ownerRuns());
    expect(copy.owner, g.owner);
  });

  testWidgets(
    'one person: drag anywhere to steer; HUD shows %, best, kills, top 5',
    (tester) async {
      tester.view.physicalSize = const Size(411, 914);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final g = arena(players: 3, fillers: 5);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TurfView(g: g, players: defaultPlayers(3), me: 0),
          ),
        ),
      );
      expect(find.textContaining('BEST'), findsOneWidget);
      expect(find.text('KILLS'), findsOneWidget);
      expect(
        find.text('Pixel'),
        findsWidgets,
        reason: 'roaming players are named',
      );
      final gesture = await tester.startGesture(const Offset(200, 500));
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(g.aim[0], closeTo(0, 0.01), reason: 'drag right: head right');
      await gesture.moveBy(const Offset(0, 80));
      await tester.pump();
      expect(g.aim[0]!, greaterThan(0.5));
      await gesture.up();
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('game-over card: score, best, time played, kills and CONTINUE', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final g = arena(players: 2, fillers: 2)
      ..watchSeats = 1
      ..holdForCard = true
      ..parked.addAll([1, 2, 3]);
    g.aimAt(0, pi / 2);
    run(g, 8000);
    g.update(g.now + 1000);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TurfView(g: g, players: defaultPlayers(2), me: 0),
        ),
      ),
    );
    for (final t in [
      'YOUR SCORE',
      'BEST SCORE',
      'TIME PLAYED',
      'PLAYERS KILLED',
    ]) {
      expect(find.text(t), findsOneWidget);
    }
    await tester.tap(find.text('CONTINUE'));
    await tester.pump();
    expect(g.finished, isTrue);
  });

  testWidgets(
    'friends on one phone see the whole map and hold arrows to turn',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final g = arena(players: 4);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TurfView(g: g, players: defaultPlayers(4), people: 4),
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(RegExp(r'turn (left|right)$')),
        findsNWidgets(8),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.bySemanticsLabel('Player 1: turn right')),
      );
      await tester.pump();
      expect(g.turning[0], 1);
      await gesture.up();
      await tester.pump();
      expect(g.turning[0], 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final vsBot in [false, true]) {
    testWidgets('Area Capture setup to result (vs bot: $vsBot)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        const MaterialApp(home: LocalGamesHubScreen(players: 2)),
      );
      await tester.pumpAndSettle();
      final entry = find.text('Area Capture');
      await tester.scrollUntilVisible(entry, 260);
      await tapFound(tester, entry);
      await tester.pumpAndSettle();
      if (vsBot) await toggleComputer(tester, 1);
      await tapStart(tester);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 700));
      final finder = find.byType(TurfView);
      final views = tester.widgetList<TurfView>(finder).toList();
      expect(views.map((view) => view.me), vsBot ? [0] : [1, 0]);
      final g = views.last.g;
      expect(views.every((view) => identical(view.g, g)), isTrue);
      expect(g.count, vsBot ? 8 : 2);
      expect(g.botSeats, vsBot ? {1} : isEmpty);
      final gestures = <TestGesture>[];
      for (var i = 0; i < views.length; i++) {
        final touch = await tester.startGesture(tester.getCenter(finder.at(i)));
        gestures.add(touch);
        final right = views[i].me == 0 ? 1.0 : -1.0;
        await touch.moveBy(Offset(30 * right, 0));
        await touch.moveBy(Offset(30 * right, 0));
      }
      await tester.pump();
      for (final view in views) {
        expect(g.aim[view.me!], closeTo(0, 0.01));
      }
      for (final gesture in gestures) {
        await gesture.up();
      }
      // Place seat 0 one step from the wall and let the live ticker resolve it.
      g.px[0] = g.size - 0.1;
      g.py[0] = g.radius.toDouble();
      g.ang[0] = 0;
      for (var i = 0; i < 22; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(g.lastEvent?.cause, 'wall');
      if (vsBot) {
        expect(find.text('CONTINUE'), findsOneWidget);
        await tester.tap(find.text('CONTINUE'));
        await tester.pump();
      }
      for (var i = 0; i < 24 && !atResult(); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(atResult(), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
