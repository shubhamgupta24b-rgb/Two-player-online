import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/carrom/carrom_game.dart';
import 'package:multiplayer_game/features/local_games/table/table_physics.dart';

void pocket(CarromLogic g, Iterable<int> ids) {
  for (final id in ids) {
    g.table.byId(id).pocketed = true;
  }
}

/// Runs the host-side ticker until the shot settles (or [maxMs] of game time).
void runShot(CarromLogic g, {int maxMs = 20000}) {
  var ms = 0;
  while (g.moving && ms < maxMs) {
    ms += 16;
    g.update(ms);
  }
}

void main() {
  group('Carrom setup (ICF)', () {
    test(
      '9 white, 9 black, the queen in the centre, striker on the base line',
      () {
        final g = CarromLogic();
        final whites = g.table.pucks.where((p) => g.white(p.id)).length;
        final blacks = g.table.pucks.where((p) => g.black(p.id)).length;
        expect(whites, 9);
        expect(blacks, 9);
        final q = g.table.byId(CarromLogic.queen);
        expect(q.x, closeTo(0.5, 1e-9));
        expect(q.y, closeTo(0.5, 1e-9));
        final s = g.table.byId(CarromLogic.striker);
        expect(s.y, closeTo(CarromBoard.baseY(0), 1e-9));
        // No two discs overlap and the rack sits inside the centre circle.
        final ps = g.table.pucks;
        for (var i = 0; i < ps.length; i++) {
          for (var j = i + 1; j < ps.length; j++) {
            final dx = ps[i].x - ps[j].x, dy = ps[i].y - ps[j].y;
            expect(
              dx * dx + dy * dy,
              greaterThanOrEqualTo(
                (ps[i].r + ps[j].r) * (ps[i].r + ps[j].r) - 1e-9,
              ),
            );
          }
          if (ps[i].id != CarromLogic.striker) {
            final dx = ps[i].x - 0.5, dy = ps[i].y - 0.5;
            expect(
              dx * dx + dy * dy,
              lessThan(CarromBoard.centreCircleR * CarromBoard.centreCircleR),
            );
          }
        }
      },
    );

    test('Board geometry follows the ICF sizes', () {
      expect(CarromBoard.coinR * 2 * 74, closeTo(3.18, 1e-6));
      expect(CarromBoard.strikerR * 2 * 74, closeTo(4.13, 1e-6));
      expect(CarromBoard.pocketR * 2 * 74, closeTo(4.45, 1e-6));
      expect(CarromBoard.baseHalfLength * 2 * 74, closeTo(47, 1e-6));
      expect(CarromBoard.baseY(1), closeTo(1 - CarromBoard.baseY(0), 1e-9));
    });
  });

  group('Carrom rules (ICF)', () {
    test(
      'Pocketing your own coin keeps the turn; nothing pocketed passes it',
      () {
        final g = CarromLogic();
        pocket(g, [2]);
        g.resolveShot([2]);
        expect(g.turn, 0);
        g.resolveShot([]);
        expect(g.turn, 1);
      },
    );

    test("Pocketing only the opponent's coin passes the turn", () {
      final g = CarromLogic();
      pocket(g, [12]);
      g.resolveShot([12]);
      expect(g.turn, 1);
      expect(g.pocketed(1), 1, reason: 'their coin stays down');
    });

    test(
      'Striker in a pocket: one pocketed coin comes back and the turn passes',
      () {
        final g = CarromLogic();
        pocket(g, [2, 3]);
        g.resolveShot([CarromLogic.striker]);
        expect(g.pocketed(0), 1);
        expect(g.turn, 1);
        expect(g.table.byId(CarromLogic.striker).pocketed, isFalse);
      },
    );

    test('Striker foul with a coin pocketed on the same shot returns both', () {
      final g = CarromLogic();
      pocket(g, [2, 3]);
      g.resolveShot([3, CarromLogic.striker]);
      // 3 comes back (pocketed in the foul) and 2 is paid as the penalty.
      expect(g.pocketed(0), 0);
      expect(g.owed[0], 0);
      expect(g.turn, 1);
    });

    test('A striker foul with nothing pocketed is owed and paid later', () {
      final g = CarromLogic();
      g.resolveShot([CarromLogic.striker]);
      expect(g.owed[0], 1);
      g.turn = 0;
      pocket(g, [4]);
      g.resolveShot([4]);
      expect(g.owed[0], 0);
      expect(g.pocketed(0), 0, reason: 'the coin pays the debt');
      expect(g.turn, 1, reason: 'a paid-back coin does not earn another shot');
    });

    test('The queen before your first coin goes back to the centre', () {
      final g = CarromLogic();
      pocket(g, [CarromLogic.queen]);
      g.resolveShot([CarromLogic.queen]);
      expect(g.table.byId(CarromLogic.queen).pocketed, isFalse);
      expect(g.queenState, QueenState.onBoard);
      expect(g.turn, 1);
    });

    test('Queen then cover on the next shot', () {
      final g = CarromLogic();
      pocket(g, [2]);
      g.resolveShot([2]);
      pocket(g, [CarromLogic.queen]);
      g.resolveShot([CarromLogic.queen]);
      expect(g.queenState, QueenState.pendingCover);
      expect(g.turn, 0, reason: 'you get a shot to cover it');
      pocket(g, [3]);
      g.resolveShot([3]);
      expect(g.queenState, QueenState.covered);
      expect(g.queenBy, 0);
      expect(g.turn, 0);
    });

    test('Queen and own coin on the same shot covers it at once', () {
      final g = CarromLogic();
      pocket(g, [CarromLogic.queen, 2]);
      g.resolveShot([CarromLogic.queen, 2]);
      expect(g.queenState, QueenState.covered);
      expect(g.queenBy, 0);
    });

    test('Failing to cover returns the queen and passes the turn', () {
      final g = CarromLogic();
      pocket(g, [2]);
      g.resolveShot([2]);
      pocket(g, [CarromLogic.queen]);
      g.resolveShot([CarromLogic.queen]);
      g.resolveShot([]);
      expect(g.queenState, QueenState.onBoard);
      expect(g.table.byId(CarromLogic.queen).pocketed, isFalse);
      expect(g.turn, 1);
    });

    test(
      'Your last coin before the queen is covered is a foul, not a stuck game',
      () {
        final g = CarromLogic();
        pocket(g, [for (var id = 2; id <= 9; id++) id]);
        pocket(g, [10]);
        g.resolveShot([10]);
        expect(g.winner, isNull);
        expect(g.onBoard(0), greaterThanOrEqualTo(1));
        expect(g.turn, 1);
      },
    );

    test("Pocketing the opponent's last coin is a foul", () {
      final g = CarromLogic();
      pocket(g, [for (var id = 11; id <= 19; id++) id]);
      g.resolveShot([19]);
      expect(g.onBoard(1), 1);
      expect(g.winner, isNull);
      expect(g.turn, 1);
    });

    test('Win: all nine after the queen is covered, with ICF board points', () {
      final g = CarromLogic();
      pocket(g, [CarromLogic.queen, 2]);
      g.resolveShot([CarromLogic.queen, 2]);
      pocket(g, [for (var id = 3; id <= 10; id++) id]);
      pocket(g, [11, 12]); // black has 7 left
      g.resolveShot([10]);
      expect(g.winner, 0);
      expect(g.finished, isTrue);
      expect(g.scores, [7 + 3, 0]);
    });

    test('Only the player whose turn it is can shoot', () {
      final g = CarromLogic();
      g.shoot(1, 0.5, -1.57, 0.8);
      expect(g.moving, isFalse);
    });

    test('The striker cannot be shot from on top of a coin', () {
      final g = CarromLogic();
      final c = g.table.byId(5);
      c.x = 0.4;
      c.y = CarromBoard.baseY(0);
      g.shoot(0, 0.4, -1.57, 0.8);
      expect(g.moving, isFalse);
      expect(g.message, contains('cannot sit on a coin'));
    });
  });

  group('Carrom physics', () {
    test(
      'A full-power break settles, keeps every disc on the board, and resets the striker',
      () {
        final g = CarromLogic();
        g.shoot(0, 0.5, -1.5708, 1.0);
        expect(g.moving, isTrue);
        runShot(g);
        expect(g.moving, isFalse, reason: 'motion must end');
        for (final p in g.table.pucks) {
          if (p.pocketed) continue;
          expect(p.x, inInclusiveRange(p.r - 1e-9, 1 - p.r + 1e-9));
          expect(p.y, inInclusiveRange(p.r - 1e-9, 1 - p.r + 1e-9));
        }
        final s = g.table.byId(CarromLogic.striker);
        expect(s.pocketed, isFalse);
        expect(s.y, closeTo(CarromBoard.baseY(g.turn), 1e-9));
      },
    );

    test('A very fast striker does not tunnel through a coin', () {
      final t = TableSim(
        w: 1,
        h: 1,
        pockets: const [],
        pucks: [
          Puck(0, 0.2, 0.5, r: CarromBoard.strikerR, vx: 40),
          Puck(2, 0.5, 0.5, r: CarromBoard.coinR),
        ],
      );
      t.beginShot();
      t.step(0.05);
      expect(t.firstHit, 2);
      expect(t.byId(2).vx, greaterThan(0));
    });
  });
}
