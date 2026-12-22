import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/ui/components.dart';
import '../../guess_person/models/gp_player.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import '../shell/local_game_shell.dart' show ResultScope;
import '../shell/ticking_play.dart';
import '../party/party_widgets.dart' show GameTopBar;

/// Classic 4-peg code deduction. Six colours, ten tries. After each guess the
/// board scores black pegs (right colour, right place) and white pegs (right
/// colour, wrong place). Duplicates are allowed; each secret peg is counted once.
class CodeBreakerLogic extends LocalGameLogic {
  static const slots = 4, tries = 10, colourCount = 6;
  final Random rng;
  final int playerCount;
  late List<int> secret;
  final List<List<int>> guesses = [];
  final List<(int black, int white)> marks = [];
  List<int> draft = List.filled(slots, -1);
  int? setting; // 2P: seat currently hiding the code, else null and secret is ready
  bool cracked = false;

  /// True when this one-player game ended with its goal reached (puzzle solved, level
  /// cleared, code cracked...). Endless score games never set it. Used for Online Wins.
  @override
  bool get soloGoalReached => cracked;
  bool failed = false;

  CodeBreakerLogic({this.playerCount = 1, Random? random, List<int>? code})
      : rng = random ?? Random() {
    if (code != null) {
      secret = List.of(code);
    } else if (playerCount >= 2) {
      secret = List.filled(slots, -1);
      setting = 0;
    } else {
      secret = [for (var i = 0; i < slots; i++) rng.nextInt(colourCount)];
    }
  }

  @override
  bool get finished => cracked || failed;
  @override
  List<int> get scores {
    if (playerCount < 2) return [cracked ? (tries - guesses.length + 1) : 0];
    // Setter is 0, breaker is 1. Breaker scores remaining tries; setter scores if unbroken.
    if (cracked) return [0, max(1, tries - guesses.length + 1)];
    if (failed) return [1, 0];
    return [0, 0];
  }

  @override
  void update(int elapsedMs) {}

  bool lockSecret() {
    if (setting == null || secret.any((c) => c < 0)) return false;
    setting = null;
    notifyListeners();
    return true;
  }

  void setSecretPeg(int i, int colour) {
    if (setting == null || i < 0 || i >= slots) return;
    secret[i] = colour;
    notifyListeners();
  }

  void setDraft(int i, int colour) {
    if (finished || setting != null) return;
    draft[i] = colour;
    notifyListeners();
  }

  /// Black/white marks for [guess] against [code] (standard Mastermind scoring).
  static (int, int) scoreGuess(List<int> guess, List<int> code) {
    var black = 0;
    final gLeft = <int>[];
    final cLeft = <int>[];
    for (var i = 0; i < slots; i++) {
      if (guess[i] == code[i]) {
        black++;
      } else {
        gLeft.add(guess[i]);
        cLeft.add(code[i]);
      }
    }
    var white = 0;
    for (final c in List<int>.of(gLeft)) {
      if (cLeft.contains(c)) {
        white++;
        cLeft.remove(c);
      }
    }
    return (black, white);
  }

  bool submit() {
    if (forward('submit', [List.of(draft)])) return false;
    if (finished || setting != null || draft.any((c) => c < 0)) return false;
    final guess = List<int>.of(draft);
    final mark = scoreGuess(guess, secret);
    guesses.add(guess);
    marks.add(mark);
    draft = List.filled(slots, -1);
    if (mark.$1 == slots) {
      cracked = true;
    } else if (guesses.length >= tries) {
      failed = true;
    }
    notifyListeners();
    return true;
  }
}

const codePegs = [
  Color(0xFFE5261F),
  Color(0xFFFFCC00),
  Color(0xFF2BA84A),
  Color(0xFF0B6FCB),
  Color(0xFF9B5DE5),
  Color(0xFFFF8C42),
];

final codeBreakerInfo = LocalGameInfo(
  id: 'code_breaker',
  title: 'Code Breaker',
  emoji: '🔐',
  color: const Color(0xFF5B4B8A),
  tagline: 'Crack the 4-colour code in ten tries!',
  rules: const [
    'A secret row of four coloured pegs is hidden (duplicates allowed).',
    'Place four pegs and submit. A black mark means right colour in the right place; a white mark means right colour in the wrong place.',
    'Each secret peg is only counted once. You have ten tries.',
    'Solo: the code is chosen for you. With two players, one hides the code and the other breaks it.',
  ],
  scoreUnit: 'points',
  splitScreen: false,
  minPlayers: 1,
  maxPlayers: 2,
  bot: botFor<CodeBreakerLogic>((g, b, now) {
    if (g.finished) return;
    if (g.setting == b.seat) {
      if (!b.thinkFirst('set', now, 300, 700)) return;
      for (var i = 0; i < CodeBreakerLogic.slots; i++) {
        if (g.secret[i] < 0) g.setSecretPeg(i, b.rng.nextInt(CodeBreakerLogic.colourCount));
      }
      g.lockSecret();
      return;
    }
    if (g.setting != null || (g.playerCount >= 2 && b.seat == 0)) return;
    if (!b.thinkFirst(g.guesses.length, now, 400, 900)) return;
    // Random consistent guess: matches all previous black/white marks.
    for (var n = 0; n < 80; n++) {
      final cand = [
        for (var i = 0; i < CodeBreakerLogic.slots; i++)
          b.rng.nextInt(CodeBreakerLogic.colourCount)
      ];
      var ok = true;
      for (var k = 0; k < g.guesses.length; k++) {
        if (CodeBreakerLogic.scoreGuess(cand, g.guesses[k]) != g.marks[k] &&
            CodeBreakerLogic.scoreGuess(g.guesses[k], cand) != g.marks[k]) {
          // A consistent secret would reproduce the same marks against each past guess.
        }
        if (CodeBreakerLogic.scoreGuess(g.guesses[k], cand) != g.marks[k]) {
          ok = false;
          break;
        }
      }
      // Wait: scoreGuess(guess, secret). Past marks are score(pastGuess, secret).
      // cand is a candidate SECRET, so compare score(pastGuess, cand) to marks. Yes.
      if (ok) {
        for (var i = 0; i < 4; i++) {
          g.setDraft(i, cand[i]);
        }
        g.submit();
        return;
      }
    }
    for (var i = 0; i < 4; i++) {
      if (g.draft[i] < 0) g.setDraft(i, b.rng.nextInt(6));
    }
    g.submit();
  }),
  play: (players, onFinished) => TickingPlay<CodeBreakerLogic>(
    create: () => CodeBreakerLogic(playerCount: players.length),
    onFinished: onFinished,
    builder: (context, g) => _CodeBoard(players: players, g: g),
  ),
);

class _CodeBoard extends StatelessWidget {
  final List<GpPlayer> players;
  final CodeBreakerLogic g;
  const _CodeBoard({required this.players, required this.g});

  @override
  Widget build(BuildContext context) {
    ResultScope.of(context)?.subtitle = g.cracked
        ? 'Code cracked'
        : (g.failed ? 'Out of tries' : null);
    final setter = g.setting != null;
    return Container(
      color: const Color(0xFF1C1B19),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
        child: Column(children: [
          GameTopBar(
              title: 'Code Breaker',
              subtitle: setter
                  ? '${players[g.setting!].name}: hide a 4-peg code'
                  : (g.cracked
                      ? 'Cracked in ${g.guesses.length}!'
                      : (g.failed
                          ? 'The code was hidden'
                          : 'Try ${g.guesses.length + 1} of ${CodeBreakerLogic.tries}')),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: CodeBreakerLogic.tries,
                itemBuilder: (_, row) => _row(row),
              ),
            ),
            if (setter) ...[
              _pegs(g.secret, (i, c) => g.setSecretPeg(i, c), secret: true),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: GoldButton('Hide the code',
                    height: 52,
                    onPressed: g.secret.any((c) => c < 0) ? null : g.lockSecret),
              ),
            ] else if (!g.finished) ...[
              _pegs(g.draft, g.setDraft, secret: false),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: GoldButton('Check',
                    height: 52,
                    onPressed: g.draft.any((c) => c < 0) ? null : g.submit),
              ),
            ],
        ]),
      ),
    );
  }

  Widget _row(int row) {
    final filled = row < g.guesses.length;
    final current = !g.finished && g.setting == null && row == g.guesses.length;
    final pegs = filled
        ? g.guesses[row]
        : (current ? g.draft : List.filled(4, -1));
    final mark = filled ? g.marks[row] : (0, 0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: SizedBox(
        height: 40,
        child: Row(children: [
          SizedBox(
            width: 22,
            child: Text('${row + 1}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFFD9D2C5), fontWeight: FontWeight.w800)),
          ),
          const Spacer(),
          for (final c in pegs)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _peg(c, small: true),
            ),
          const SizedBox(width: 8),
          SizedBox(width: 48, height: 32, child: CustomPaint(painter: _MarkPainter(mark))),
        ]),
      ),
    );
  }

  Widget _pegs(List<int> row, void Function(int, int) onSet, {required bool secret}) {
    return Column(children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < 4; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: _peg(row[i], big: true),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var c = 0; c < 6; c++)
            GestureDetector(
              onTap: () {
                final slot = row.indexOf(-1);
                if (slot >= 0) {
                  onSet(slot, c);
                } else {
                  onSet(3, c);
                }
              },
              child: Semantics(
                button: true,
                label: 'colour $c',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: _peg(c, big: true),
                ),
              ),
            ),
        ]),
      ),
    ]);
  }

  Widget _peg(int colour, {bool small = false, bool big = false}) {
    final s = big ? 42.0 : (small ? 28.0 : 34.0);
    return CustomPaint(size: Size(s, s), painter: _PegPainter(colour));
  }
}

class _PegPainter extends CustomPainter {
  final int colour;
  _PegPainter(this.colour);
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final at = Offset(r, r);
    canvas.drawCircle(at + const Offset(0, 1.5), r, Paint()..color = const Color(0x66000000));
    if (colour < 0) {
      canvas.drawCircle(at, r * 0.92, Paint()..color = const Color(0xFF2C2A27));
      canvas.drawCircle(
          at,
          r * 0.92,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0x55D9D2C5));
      return;
    }
    final col = codePegs[colour];
    canvas.drawCircle(
        at,
        r * 0.94,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            colors: [Color.lerp(col, Colors.white, 0.5)!, col, Color.lerp(col, Colors.black, 0.25)!],
          ).createShader(Rect.fromCircle(center: at, radius: r)));
  }

  @override
  bool shouldRepaint(_PegPainter old) => old.colour != colour;
}

class _MarkPainter extends CustomPainter {
  final (int, int) mark;
  _MarkPainter(this.mark);
  @override
  void paint(Canvas canvas, Size size) {
    final cells = [
      ...List.filled(mark.$1, const Color(0xFF1A1918)),
      ...List.filled(mark.$2, const Color(0xFFF3EFE6)),
    ];
    const spots = [
      Offset(0.32, 0.32),
      Offset(0.68, 0.32),
      Offset(0.32, 0.68),
      Offset(0.68, 0.68),
    ];
    for (var i = 0; i < 4; i++) {
      final at = Offset(size.width * spots[i].dx, size.height * spots[i].dy);
      final fill = i < cells.length ? cells[i] : const Color(0xFF3A3632);
      canvas.drawCircle(at, size.shortestSide * 0.14, Paint()..color = fill);
      canvas.drawCircle(
          at,
          size.shortestSide * 0.14,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0x55D9D2C5));
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.mark != mark;
}
