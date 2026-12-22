import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/eight_ball/eight_ball_game.dart';
import 'package:multiplayer_game/features/local_games/table/table_physics.dart';

void pocket(EightBallLogic g, Iterable<int> ids) {
  for (final id in ids) {
    g.table.byId(id).pocketed = true;
  }
}

EightBallLogic afterBreak({int? solidsPlayer}) {
  final g = EightBallLogic(seed: 1);
  g.breakShot = false;
  g.solidsPlayer = solidsPlayer;
  return g;
}

void runShot(EightBallLogic g, {int maxMs = 30000}) {
  var ms = 0;
  while (g.moving && ms < maxMs) {
    ms += 16;
    g.update(ms);
  }
}

void main() {
  group('Eight ball rack (WPA)', () {
    test(
      'Apex 1 on the foot spot, 8 in the middle of the third row, mixed back corners',
      () {
        for (var seed = 0; seed < 20; seed++) {
          final g = EightBallLogic(seed: seed);
          const d = 2 * PoolTable.ballR + 0.0002;
          final apex = g.table.byId(1);
          expect(apex.x, closeTo(PoolTable.footX, 1e-9));
          expect(apex.y, closeTo(0.5, 1e-9));
          final e = g.table.byId(8);
          expect(e.x, closeTo(PoolTable.footX + 2 * d * sqrt(3) / 2, 1e-9));
          expect(e.y, closeTo(0.5, 1e-9));
          final backX = PoolTable.footX + 4 * d * sqrt(3) / 2;
          final corners = g.table.pucks
              .where(
                (p) =>
                    (p.x - backX).abs() < 1e-9 &&
                    (p.y - 0.5).abs() > 2 * d - 1e-6,
              )
              .map((p) => p.id)
              .toList();
          expect(corners.length, 2);
          expect(corners.where(g.solid).length, 1);
          expect(corners.where(g.stripe).length, 1);
          final cue = g.table.byId(0);
          expect(cue.x, closeTo(PoolTable.headX, 1e-9));
        }
      },
    );
  });

  group('Eight ball rules (WPA)', () {
    test(
      'The table stays open after the break; potting on the break continues',
      () {
        final g = EightBallLogic(seed: 2);
        pocket(g, [3, 11]);
        g.resolveShot(pocketed: [3, 11], firstHit: 1);
        expect(g.solidsPlayer, isNull);
        expect(g.turn, 0);
      },
    );

    test('The 8 on the break is re-spotted, not a loss', () {
      final g = EightBallLogic(seed: 3);
      pocket(g, [8]);
      g.resolveShot(pocketed: [8], firstHit: 1);
      expect(g.winner, isNull);
      expect(g.table.byId(8).pocketed, isFalse);
      expect(g.table.byId(8).y, closeTo(0.5, 1e-9));
    });

    test('Scratch on the break: ball in hand behind the head string', () {
      final g = EightBallLogic(seed: 4);
      pocket(g, [0]);
      g.resolveShot(pocketed: [0], firstHit: 1, cushionBalls: {1, 2, 3, 4});
      expect(g.turn, 1);
      expect(g.ballInHand, isTrue);
      expect(g.kitchenOnly, isTrue);
      expect(g.canPlace(1.2, 0.5), isFalse);
      expect(g.canPlace(0.3, 0.3), isTrue);
    });

    test(
      'A weak break with no pot and under four balls to a cushion is a foul',
      () {
        final g = EightBallLogic(seed: 5);
        g.resolveShot(pocketed: [], firstHit: 1, cushionBalls: {1, 2});
        expect(g.turn, 1);
        expect(g.ballInHand, isTrue);
      },
    );

    test(
      'First legal pot after the break assigns the group by the ball potted',
      () {
        final g = afterBreak();
        pocket(g, [10]);
        g.resolveShot(pocketed: [10], firstHit: 10);
        expect(g.hasSolids(0), isFalse, reason: 'player 1 potted a stripe');
        expect(g.hasSolids(1), isTrue);
        expect(g.turn, 0);
      },
    );

    test('A pot on a foul does not assign groups', () {
      final g = afterBreak();
      pocket(g, [10, 0]);
      g.resolveShot(pocketed: [10, 0], firstHit: 10);
      expect(g.solidsPlayer, isNull);
      expect(g.turn, 1);
      expect(g.ballInHand, isTrue);
      expect(
        g.kitchenOnly,
        isFalse,
        reason: 'ball in hand anywhere after the break',
      );
    });

    test('Hitting the 8 first on an open table is a foul', () {
      final g = afterBreak();
      g.resolveShot(pocketed: [], firstHit: 8, cushionAfterContact: {8});
      expect(g.turn, 1);
      expect(g.ballInHand, isTrue);
    });

    test("Hitting the opponent's group first is a foul", () {
      final g = afterBreak(solidsPlayer: 0);
      g.resolveShot(pocketed: [], firstHit: 12, cushionAfterContact: {12});
      expect(g.turn, 1);
      expect(g.ballInHand, isTrue);
    });

    test('No cushion after contact and no pot is a foul', () {
      final g = afterBreak(solidsPlayer: 0);
      g.resolveShot(pocketed: [], firstHit: 3);
      expect(g.turn, 1);
      expect(g.ballInHand, isTrue);
    });

    test('A legal miss passes the turn without ball in hand', () {
      final g = afterBreak(solidsPlayer: 0);
      g.resolveShot(pocketed: [], firstHit: 3, cushionAfterContact: {3});
      expect(g.turn, 1);
      expect(g.ballInHand, isFalse);
    });

    test("Potting your ball and the opponent's keeps your turn", () {
      final g = afterBreak(solidsPlayer: 0);
      pocket(g, [2, 12]);
      g.resolveShot(pocketed: [12, 2], firstHit: 2);
      expect(g.turn, 0);
    });

    test("Potting only the opponent's ball passes the turn", () {
      final g = afterBreak(solidsPlayer: 0);
      pocket(g, [12]);
      g.resolveShot(pocketed: [12], firstHit: 2);
      expect(g.turn, 1);
      expect(g.ballInHand, isFalse);
    });

    test('The 8 before your group is cleared loses', () {
      final g = afterBreak(solidsPlayer: 0);
      pocket(g, [8]);
      g.resolveShot(pocketed: [8], firstHit: 2);
      expect(g.winner, 1);
    });

    test('Clearing your last ball and the 8 on the same shot still loses', () {
      final g = afterBreak(solidsPlayer: 0);
      pocket(g, [1, 2, 3, 4, 5, 6]);
      pocket(g, [7, 8]);
      g.resolveShot(pocketed: [7, 8], firstHit: 7, wasOnEight: false);
      expect(g.winner, 1);
    });

    test('On the 8 you must hit it first', () {
      final g = afterBreak(solidsPlayer: 0);
      pocket(g, [1, 2, 3, 4, 5, 6, 7]);
      g.resolveShot(pocketed: [], firstHit: 12, cushionAfterContact: {12});
      expect(g.turn, 1);
      expect(g.ballInHand, isTrue);
    });

    test('Potting the 8 legally wins; scratching on it loses', () {
      final g = afterBreak(solidsPlayer: 0);
      pocket(g, [1, 2, 3, 4, 5, 6, 7, 8]);
      g.resolveShot(pocketed: [8], firstHit: 8);
      expect(g.winner, 0);
      expect(g.scores, [1, 0]);

      final h = afterBreak(solidsPlayer: 0);
      pocket(h, [1, 2, 3, 4, 5, 6, 7, 8, 0]);
      h.resolveShot(pocketed: [8, 0], firstHit: 8);
      expect(h.winner, 1);
    });

    test('Ball in hand can go anywhere free, but not on another ball', () {
      final g = afterBreak(solidsPlayer: 0);
      pocket(g, [0]);
      g.resolveShot(pocketed: [0], firstHit: 3);
      expect(g.ballInHand, isTrue);
      final b = g.table.byId(5);
      expect(g.canPlace(b.x, b.y), isFalse);
      expect(g.canPlace(1.8, 0.2), isTrue);
      g.placeCue(1, 1.8, 0.2);
      expect(g.table.byId(0).x, closeTo(1.8, 1e-9));
      g.placeCue(0, 1.0, 0.5); // not their turn
      expect(g.table.byId(0).x, closeTo(1.8, 1e-9));
    });
  });

  group('Eight ball physics', () {
    test('A full-power break comes to rest with every ball on the table', () {
      final g = EightBallLogic(seed: 7);
      g.shoot(0, 0, 1.0);
      runShot(g);
      expect(g.moving, isFalse);
      expect(g.breakShot, isFalse);
      for (final p in g.table.pucks) {
        if (p.pocketed) continue;
        expect(p.x, inInclusiveRange(p.r - 1e-9, 2 - p.r + 1e-9));
        expect(p.y, inInclusiveRange(p.r - 1e-9, 1 - p.r + 1e-9));
      }
    });

    test(
      'Balls driven hard into the corners drop or bounce, never leave the table',
      () {
        for (var k = 0; k < 24; k++) {
          final a = k * pi / 12 + 0.07;
          final t = TableSim(
            w: 2,
            h: 1,
            pocketR: PoolTable.cornerR,
            pockets: const [
              Offset(0, 0),
              Offset(2, 0),
              Offset(0, 1),
              Offset(2, 1),
            ],
            pucks: [
              Puck(
                0,
                1,
                0.5,
                r: PoolTable.ballR,
                vx: cos(a) * 9,
                vy: sin(a) * 9,
              ),
            ],
          );
          for (var i = 0; i < 2000 && !t.resting; i++) {
            t.step(1 / 60);
          }
          final p = t.pucks.single;
          expect(t.resting, isTrue);
          if (!p.pocketed) {
            expect(p.x, inInclusiveRange(p.r - 1e-9, 2 - p.r + 1e-9));
            expect(p.y, inInclusiveRange(p.r - 1e-9, 1 - p.r + 1e-9));
          }
        }
      },
    );

    test('The first ball touched and cushions after contact are recorded', () {
      final t = TableSim(
        w: 2,
        h: 1,
        pockets: const [],
        pucks: [
          Puck(0, 0.5, 0.5, r: PoolTable.ballR, vx: 3),
          Puck(4, 1.0, 0.5, r: PoolTable.ballR),
        ],
      );
      t.beginShot();
      for (var i = 0; i < 600 && !t.resting; i++) {
        t.step(1 / 60);
      }
      expect(t.firstHit, 4);
      expect(t.cushionAfterContact, contains(4));
    });
  });
}
