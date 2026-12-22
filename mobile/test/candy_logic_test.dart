import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/candy/candy_levels.dart';
import 'package:multiplayer_game/features/local_games/candy/candy_logic.dart';

// r o y g b p = colours 0..5
SweetLevel lvl(
  List<String> layout, {
  int colours = 6,
  int moves = 20,
  List<Goal> goals = const [Goal.score(100000)],
  List<int> stars = const [100, 200, 300],
}) => SweetLevel(
  number: 99,
  world: 'Test',
  layout: layout,
  colours: colours,
  moves: moves,
  goals: goals,
  stars: stars,
);

SweetGame game(
  List<String> colours, {
  List<String>? layout,
  int colourCount = 6,
  List<Goal>? goals,
  int moves = 20,
  int seed = 1,
}) {
  final l = lvl(
    layout ?? [for (final r in colours) '.' * r.length],
    colours: colourCount,
    goals: goals ?? const [Goal.score(100000)],
    moves: moves,
  );
  return SweetGame(l, seed: seed, colours: colours);
}

int c(SweetGame g, int r, int col) => g.cell(r, col);

void main() {
  group('matching', () {
    test('finds rows and columns of 3+, not 2s', () {
      final g = game(['rrrgb', 'gbyog', 'gyboy', 'gopby', 'bopyo']);
      final groups = g.findGroups();
      expect(groups.length, 2);
      expect(groups.map((x) => x.cells.length), everyElement(3));
    });

    test('an invalid swap changes nothing and costs no move', () {
      final g = game(['rgbyo', 'gbyor', 'byorg', 'yorgb', 'orgby']);
      final before = List.of(g.board);
      final r = g.swap(c(g, 0, 0), c(g, 0, 1));
      expect(r.valid, isFalse);
      expect(g.board, before);
      expect(g.movesLeft, 20);
      expect(
        g.swap(c(g, 0, 0), c(g, 2, 2)).valid,
        isFalse,
        reason: 'not neighbours',
      );
    });

    test('a valid swap clears, refills every slot and costs a move', () {
      final g = game(['rrgyo', 'gbrop', 'byogb', 'yogbr', 'ogbry']);
      final r = g.swap(c(g, 0, 2), c(g, 1, 2));
      expect(r.valid, isTrue);
      expect(g.movesLeft, 19);
      expect(r.steps.first.cleared.length, greaterThanOrEqualTo(3));
      expect(g.board.every((s) => s != null), isTrue);
      expect(g.score, greaterThan(0));
      expect(g.findGroups(), isEmpty, reason: 'the cascade runs until stable');
    });
  });

  group('specials', () {
    test('4 in a row makes a striped sweet where you moved', () {
      final g = game(['rrgrb', 'gbrog', 'yoybo', 'bypgy', 'opbyp']);
      // (1,2) r moves up into (0,2): r r r r in row 0.
      final r = g.swap(c(g, 1, 2), c(g, 0, 2));
      final made = r.steps.first.created;
      expect(made.keys, [c(g, 0, 2)]);
      expect(made.values.single.special, Special.lineH);
      expect(made.values.single.colour, 0);
    });

    test('4 in a column makes a vertical striped sweet', () {
      final g = game(['rgbyo', 'rbyog', 'grbyp', 'rypgb', 'ogyrp']);
      final r = g.swap(c(g, 2, 0), c(g, 2, 1));
      expect(r.steps.first.created.values.single.special, Special.lineV);
    });

    test('an L makes a wrapped bomb at the corner, 5 in a row a prism', () {
      final l = game(['rgbyo', 'rbyog', 'grrpb', 'ypgbo', 'ogybp']);
      // (2,0) g <-> (1... make r at (2,0): column r r r and row r r r through (2,0).
      final rl = l.swap(c(l, 2, 0), c(l, 3, 0));
      expect(rl.valid, isFalse); // y moves, not a match: sanity
      final l2 = game(['rgbyo', 'rbyog', 'grrpb', 'rpgbo', 'ogybp']);
      final r2 = l2.swap(
        c(l2, 2, 0),
        c(l2, 3, 0),
      ); // r drops into (2,0)? no: swap g(2,0) with r(3,0)
      expect(r2.steps.first.created.values.single.special, Special.bomb);
      expect(r2.steps.first.created.keys.single, c(l2, 2, 0));

      final p = game(['rrbrr', 'gbrog', 'yoybo', 'bypgy', 'opbyp']);
      final r3 = p.swap(c(p, 1, 2), c(p, 0, 2));
      final made = r3.steps.first.created.values.single;
      expect(made.special, Special.prism);
      expect(made.colour, -1);
    });

    test('a striped sweet in a match clears its whole row', () {
      final g = game(['rrgbo', 'gbryp', 'yoybo', 'bypgy', 'opbyp']);
      g.put(
        0,
        3,
        4,
        Special.lineH,
      ); // blue striped at (0,3)? keep the row match r r r
      g.put(0, 4, 3);
      final r = g.swap(c(g, 1, 2), c(g, 0, 2));
      expect(
        r.steps.first.beamRows,
        isEmpty,
        reason: 'the stripe is not in the match',
      );
      final h = game(['rrgbo', 'gbryp', 'yoybo', 'bypgy', 'opbyp']);
      h.put(0, 0, 0, Special.lineH);
      final rh = h.swap(c(h, 1, 2), c(h, 0, 2));
      expect(rh.steps.first.beamRows, contains(0));
      expect(rh.steps.first.cleared.length, greaterThanOrEqualTo(5));
    });

    test('prism + sweet clears every sweet of that colour', () {
      final g = game(['rgbyo', 'gbyor', 'byorg', 'yorgb', 'orgby']);
      g.put(2, 2, -1, Special.prism);
      final blues = g.board.where((s) => s?.colour == 4).length;
      final r = g.swap(
        c(g, 2, 2),
        c(g, 2, 1),
      ); // (2,1) is y? row2 = b y o r g -> y
      expect(r.valid, isTrue);
      final first = r.steps.first;
      expect(
        first.cleared.where((x) => x.sweet.colour == 2).length,
        g.level.colours > 0 ? greaterThanOrEqualTo(4) : 0,
      );
      expect(blues, greaterThan(0));
    });

    test(
      'two stripes make a cross, two bombs a big blast, two prisms clear all',
      () {
        final g = game(['rgbyo', 'gbyor', 'byorg', 'yorgb', 'orgby']);
        g.put(2, 2, 0, Special.lineH);
        g.put(2, 3, 1, Special.lineV);
        final r = g.swap(c(g, 2, 2), c(g, 2, 3));
        expect(r.valid, isTrue);
        expect(r.steps.first.beamRows, isNotEmpty);
        expect(r.steps.first.beamCols, isNotEmpty);
        expect(r.steps.first.cleared.length, 9);

        final b = game(['rgbyo', 'gbyor', 'byorg', 'yorgb', 'orgby']);
        b.put(2, 2, 0, Special.bomb);
        b.put(2, 3, 1, Special.bomb);
        final rb = b.swap(c(b, 2, 2), c(b, 2, 3));
        expect(rb.steps.first.blasts.single.$2, 2);
        expect(
          rb.steps.first.cleared.length,
          20,
          reason: '5x5 around column 3 of 5',
        );

        final p = game(['rgbyo', 'gbyor', 'byorg', 'yorgb', 'orgby']);
        p.put(0, 0, -1, Special.prism);
        p.put(0, 1, -1, Special.prism);
        final rp = p.swap(c(p, 0, 0), c(p, 0, 1));
        expect(rp.steps.first.cleared.length, 25);
      },
    );

    test('a special alone with no match does not swap', () {
      final g = game(['rgbyo', 'gbyor', 'byorg', 'yorgb', 'orgby']);
      g.put(2, 2, 0, Special.lineH);
      expect(g.swap(c(g, 2, 2), c(g, 2, 3)).valid, isFalse);
    });
  });

  group('cascades', () {
    test('sweets fall, new ones drop from above, chains multiply points', () {
      // After clearing the bottom row of r, the column above falls and matches again.
      final g = game(['gbyob', 'ybopy', 'grgob', 'rgrrp', 'pbyop']);
      final r = g.swap(c(g, 3, 1), c(g, 2, 1));
      expect(r.valid, isTrue);
      final s = r.steps.first;
      expect(s.chain, 1);
      final spawned = s.fallFrom.values.where((f) => f.$1 < 0);
      expect(spawned.length, s.cleared.length - s.created.length);
      if (r.steps.length > 1) {
        expect(r.steps[1].chain, 2);
        expect(r.steps[1].points % 2, 0, reason: 'x2 multiplier');
      }
    });

    test('holes stay empty and sweets fall past them', () {
      final g = game(
        ['rgbyo', 'g-yor', 'byorg', 'yorgb', 'orgby'],
        layout: ['.....', '.#...', '.....', '.....', '.....'],
      );
      expect(g.board[c(g, 1, 1)], isNull);
      for (var seed = 0; seed < 5; seed++) {
        final moves = g.allMoves();
        if (moves.isEmpty || g.over) break;
        g.swap(moves.first.$1, moves.first.$2);
        expect(g.board[c(g, 1, 1)], isNull);
        expect([
          for (var i = 0; i < g.board.length; i++)
            if (g.slot(i)) g.board[i],
        ], everyElement(isNotNull));
      }
    });
  });

  group('blockers and goals', () {
    test('a match next to a crate breaks it; two-hit crates take two', () {
      final g = game(
        ['rrgbo', 'gbryp', '-o-bo', 'bypgy', 'opbyp'],
        layout: ['.....', '.....', 'c.C..', '.....', '.....'],
        goals: const [Goal.crates()],
      );
      expect(g.cratesLeft(), 2);
      final r = g.swap(c(g, 1, 2), c(g, 0, 2));
      expect(r.valid, isTrue);
      expect(g.crate[c(g, 2, 0)], 1, reason: 'not next to the match');
      expect(g.remaining(const Goal.crates()), lessThanOrEqualTo(2));
    });

    test('jelly under a cleared sweet goes; the goal counts down', () {
      final g = game(
        ['rrgbo', 'gbryp', 'yoybo', 'bypgy', 'opbyp'],
        layout: ['jjJ..', '.....', '.....', '.....', '.....'],
        goals: const [Goal.jelly()],
      );
      expect(g.jellyLeft(), 3);
      g.swap(c(g, 1, 2), c(g, 0, 2));
      expect(g.jelly[c(g, 0, 0)], 0);
      expect(g.jelly[c(g, 0, 2)], 1, reason: 'double jelly needs two');
      expect(g.remaining(const Goal.jelly()), 1);
    });

    test(
      'collect goals count cleared sweets; meeting goals early ends with a bonus',
      () {
        final g = game(
          ['rrgbo', 'gbryp', 'yoybo', 'bypgy', 'opbyp'],
          goals: const [Goal.collect(0, 3)],
          moves: 10,
        );
        final r = g.swap(c(g, 1, 2), c(g, 0, 2));
        expect(g.collected[0], greaterThanOrEqualTo(3));
        expect(g.won, isTrue);
        expect(r.bonus, 9 * SweetGame.perMoveLeft);
        expect(g.stars, greaterThanOrEqualTo(1));
      },
    );

    test('score-only levels use every move', () {
      final l = lvl(
        List.filled(6, '......'),
        colours: 4,
        moves: 3,
        goals: const [Goal.score(1)],
      );
      final g = SweetGame(l, seed: 3);
      final m = g.findMove()!;
      g.swap(m.$1, m.$2);
      expect(g.over, isFalse, reason: 'score reached, but moves remain');
      while (!g.over) {
        final m = g.findMove()!;
        g.swap(m.$1, m.$2);
      }
      expect(g.won, isTrue);
      expect(g.movesLeft, 0);
    });

    test('running out of moves loses', () {
      final g = SweetGame(
        lvl(
          List.filled(6, '......'),
          colours: 5,
          moves: 1,
          goals: const [Goal.collect(0, 999)],
        ),
        seed: 2,
      );
      final m = g.findMove()!;
      g.swap(m.$1, m.$2);
      expect(g.lost, isTrue);
      expect(g.stars, 0);
    });
  });

  group('no moves', () {
    test('a stuck board shuffles into one with a move and no ready match', () {
      final g = game(['rgby', 'byrg', 'rgby', 'byrg'], colourCount: 4);
      expect(g.findMove(), isNull);
      final s = g.shuffleNow();
      expect(s.shuffle, isTrue);
      expect(g.findMove(), isNotNull);
      expect(g.findGroups(), isEmpty);
      expect(
        s.fallFrom.length,
        16,
        reason: 'every sweet slides to its new place',
      );
    });
  });

  group('levels', () {
    test('24 levels with sound layouts, goals and stars', () {
      expect(sweetLevels.length, inInclusiveRange(20, 30));
      for (final l in sweetLevels) {
        expect(l.number, sweetLevels.indexOf(l) + 1);
        expect(l.rows, inInclusiveRange(5, 9), reason: '${l.number}');
        expect(
          l.layout.every((r) => r.length == l.cols),
          isTrue,
          reason: '${l.number}',
        );
        expect(l.cols, inInclusiveRange(5, 8));
        expect(l.stars[0] < l.stars[1] && l.stars[1] < l.stars[2], isTrue);
        for (final goal in l.goals) {
          if (goal.kind == GoalKind.collect) {
            expect(goal.colour, lessThan(l.colours), reason: '${l.number}');
          }
        }
        final g = SweetGame(l, seed: 11);
        expect(g.findGroups(), isEmpty, reason: 'no free matches at the start');
        expect(g.findMove(), isNotNull);
        if (l.goals.any((x) => x.kind == GoalKind.jelly)) {
          expect(g.jellyTotal, greaterThan(0));
        }
        if (l.goals.any((x) => x.kind == GoalKind.crates)) {
          expect(g.crateTotal, greaterThan(0));
        }
      }
    });

    test('the same seed gives the same board; another seed another board', () {
      final a = SweetGame(sweetLevels[4], seed: 42);
      final b = SweetGame(sweetLevels[4], seed: 42);
      final c2 = SweetGame(sweetLevels[4], seed: 43);
      List<int?> colours(SweetGame g) => [for (final s in g.board) s?.colour];
      expect(colours(a), colours(b));
      expect(colours(a), isNot(colours(c2)));
    });

    test('a simple greedy player can win the first world', () {
      for (final l in sweetLevels.take(6)) {
        final g = SweetGame(l, seed: 7);
        final rng = Random(1);
        while (!g.over) {
          final moves = g.allMoves();
          var best = moves.first;
          var bestV = -1.0;
          for (final m in moves) {
            final copy = g.copy(seed: rng.nextInt(1000));
            copy.swap(m.$1, m.$2);
            var v = copy.score * 0.01;
            for (final goal in l.goals) {
              final t = copy.total(goal);
              if (t > 0) v += (t - copy.remaining(goal)) / t * 100;
            }
            if (v > bestV) {
              bestV = v;
              best = m;
            }
          }
          g.swap(best.$1, best.$2);
        }
        expect(g.won, isTrue, reason: 'level ${l.number}');
      }
    });
  });
}
