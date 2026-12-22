import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/ui/components.dart';
import '../../guess_person/models/gp_player.dart';
import '../party/party_widgets.dart' show GameTopBar;
import '../shell/game_hud.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_shell.dart' show ResultScope;
import '../shell/ticking_play.dart';
import 'ludo_logic.dart';

export 'ludo_logic.dart';

/// Ludo: everyone for themselves.
final ludoInfo = _ludo(teams: false);

/// Ludo 2 vs 2 (in rooms as its own game; on one phone it's the TEAMS switch on Ludo).
final ludoTeamsInfo = _ludo(teams: true);

/// The board's corner colours: red top-left, green top-right, yellow bottom-right,
/// blue bottom-left. Each player plays the colour of their corner.
const ludoCornerColors = [
  Color(0xFFE91B24),
  Color(0xFF00A04A),
  Color(0xFFFDDD17),
  Color(0xFF28ABFD),
];
const ludoCornerNames = ['Red', 'Green', 'Yellow', 'Blue'];

LocalGameInfo _ludo({required bool teams}) => LocalGameInfo(
  id: teams ? 'ludo_teams' : 'ludo',
  title: teams ? 'Ludo 2 vs 2' : 'Ludo',
  emoji: teams ? '🤝' : '🎲',
  color: const Color(0xFF1E7BE0),
  tagline: teams
      ? 'Team up with your partner across the board!'
      : 'Race all four tokens home!',
  rules: [
    'Tap the dice to roll. Roll a 6 to bring a token out of your yard, then tap a glowing token to move it round the board and up your coloured path to the centre.',
    'Land on a rival token to send it back to its yard and roll again (not on ★ safe squares).',
    'A 6 or getting a token home gives you another roll. Three 6s in a row lose your turn. You need the exact number to get home.',
    'Only one move? It plays by itself. Run out of time and the game rolls and moves for you.',
    if (!teams)
      'First to bring all four tokens home wins; everyone else is ranked by how far they got. 2 to 4 players. With 4 players you can play in teams.',
    if (teams)
      'Teams: Player 1 + 3 against Player 2 + 4. Partners never capture each other.',
    if (teams)
      'All your tokens home? Your turns now move your partner\'s. Both partners home and the team wins!',
  ],
  scoreUnit: '% of the way home',
  splitScreen: false,
  minPlayers: teams ? 4 : 2,
  maxPlayers: 4,
  teamVariant: teams ? null : ludoTeamsInfo,
  bot: botFor<LudoLogic>((g, b, now) {
    if (g.finished || g.turn != b.seat || g.busy || g.autoAt != null) {
      return;
    }
    if (!b.thinkFirst((g.rolls, g.phase), now, 500, 1100)) return;
    if (g.phase == LudoPhase.roll) {
      g.roll();
      return;
    }
    final moves = g.movable;
    if (moves.isEmpty) return;
    // Mostly the sensible move, now and then a different one so bots feel human.
    final best = g.bestMove()!;
    g.move(moves.length > 1 && b.chance(0.12) ? b.pick(moves) : best);
  }),
  online: RelaySpec<LudoLogic>(
    create: (n) => LudoLogic(players: n, teams: teams, paced: true),
    save: (g) => {
      'tokens': [for (final t in g.tokens) ...t],
      'turn': g.turn,
      'phase': g.phase.index,
      'roll': g.lastRoll,
      'rolls': g.rolls,
      'sixes': g.sixesInARow,
      'winner': g.winner,
      'msg': g.message,
      'by': g.rolledBy,
      'now': g.now,
      'busy': g.busyUntil,
      'dl': g.deadline,
      'auto': g.autoAt,
    },
    load: (g, s, me) {
      final t = ints(s['tokens']);
      for (var p = 0; p < g.players; p++) {
        g.tokens[p].setAll(
          0,
          t.sublist(p * LudoLogic.tokensEach, (p + 1) * LudoLogic.tokensEach),
        );
      }
      g.turn = asInt(s['turn']);
      g.phase = LudoPhase.values[asInt(s['phase'])];
      g.lastRoll = nInt(s['roll']);
      g.rolls = asInt(s['rolls']);
      g.sixesInARow = asInt(s['sixes']);
      g.winner = nInt(s['winner']);
      g.message = s['msg'] as String;
      g.rolledBy = nInt(s['by']) ?? g.turn;
      g.now = nInt(s['now']) ?? 0;
      g.busyUntil = nInt(s['busy']) ?? 0;
      g.deadline = nInt(s['dl']) ?? g.now + LudoLogic.turnMs;
      g.autoAt = nInt(s['auto']);
    },
    apply: (g, from, name, a) {
      if (from != g.turn) return;
      if (name == 'roll') g.roll();
      if (name == 'move') g.move(asInt(a[0]));
    },
    view: (context, g, players, me) =>
        LudoTable(players: players, g: g, me: me),
  ),
  play: (players, onFinished) => TickingPlay<LudoLogic>(
    create: () => LudoLogic(players: players.length, teams: teams, paced: true),
    onFinished: onFinished,
    builder: (context, g) => LudoTable(players: players, g: g),
  ),
);

// ------------------------------------------------------------------ the table

/// The Ludo table: a dark blue patterned background, the square board in the middle and a
/// player panel at each playing corner (outside the board), with the dice beside the
/// player whose turn it is. Everything is single-tap: tap the dice to roll, tap a glowing
/// token (or anywhere near it) to move it. Taps during an animation are ignored.
class LudoTable extends StatefulWidget {
  final List<GpPlayer> players;
  final LudoLogic g;

  /// Online: which player this phone is (it may only act on its own turn).
  final int? me;
  const LudoTable({super.key, required this.players, required this.g, this.me});

  @override
  State<LudoTable> createState() => LudoTableState();
}

/// A token on its way somewhere: hopping along [path] (progress values), or flying back
/// to its yard from [path].first when [flyBack].
class _Anim {
  final List<int> path;
  final int start;
  final bool flyBack;
  int lastHop = 0;
  _Anim(this.path, this.start, {this.flyBack = false});
  int get duration =>
      flyBack ? LudoLogic.flyBackMs : (path.length - 1) * LudoLogic.hopMs;
  int get end => start + duration;
}

class LudoTableState extends State<LudoTable>
    with SingleTickerProviderStateMixin {
  LudoLogic get g => widget.g;
  late final Ticker _ticker;

  /// Local animation clock (ms since this table appeared).
  final clock = ValueNotifier<int>(0);
  late List<List<int>> _seen = _copyTokens();
  late List<List<_Anim?>> _anims = _noAnims();
  late int _seenRolls = g.rolls;
  int _shakeStart = -100000, _revealAt = 0, _holdDiceUntil = 0;
  int _diceOwner = 0;
  String _seenMessage = '';
  String? _note;
  int _noteUntil = 0;
  int _timerSeenAt = 0, _timerLeftMs = LudoLogic.turnMs;
  (int, int, int)? _timerKey;

  List<List<int>> _copyTokens() => [for (final t in g.tokens) List.of(t)];
  List<List<_Anim?>> _noAnims() => [
    for (var p = 0; p < g.players; p++)
      List<_Anim?>.filled(LudoLogic.tokensEach, null),
  ];

  @override
  void initState() {
    super.initState();
    _diceOwner = g.turn;
    _seenMessage = g.message;
    _ticker = createTicker((e) {
      clock.value = e.inMilliseconds;
      _hopSounds();
    })..start();
  }

  @override
  void didUpdateWidget(LudoTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.g, g)) {
      _seen = _copyTokens();
      _anims = _noAnims();
      _seenRolls = g.rolls;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    clock.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- watching the game

  int get _animEnd {
    var end = 0;
    for (final row in _anims) {
      for (final a in row) {
        if (a != null) end = max(end, a.end);
      }
    }
    return end;
  }

  /// True while the dice shakes or a token is moving: taps are ignored (never queued).
  bool get animating {
    final c = clock.value;
    return c < _revealAt || c < _animEnd;
  }

  /// Compares the game with what's on screen and starts the animations for any change.
  void _observe() {
    final c = clock.value;
    if (g.rolls != _seenRolls) {
      _seenRolls = g.rolls;
      _shakeStart = c;
      _revealAt = c + LudoLogic.shakeMs;
      _diceOwner = g.rolledBy;
      // If the turn passed straight away (no moves), the dice stays with the roller a moment.
      _holdDiceUntil = g.turn != g.rolledBy
          ? _revealAt + LudoLogic.noteMs
          : _revealAt;
      GameAudio.sfx('throw');
      haptic(HapticWeight.medium);
    }
    if (g.message != _seenMessage) {
      _seenMessage = g.message;
      if (g.message.startsWith('No moves') ||
          g.message.startsWith('Three 6s')) {
        _note = g.message;
        _noteUntil = max(c, _revealAt) + LudoLogic.noteMs + 200;
      }
    }
    // Walkers first, then captured tokens fly back once the walkers have landed.
    var walkEnd = max(c, _revealAt);
    final startAt = max(c, _revealAt);
    for (var p = 0; p < g.players; p++) {
      for (var t = 0; t < LudoLogic.tokensEach; t++) {
        final want = g.tokens[p][t], was = _seen[p][t];
        if (want > was && was >= -1) {
          final from = _shownProgress(p, t, c) ?? was;
          final path = [for (var x = from; x <= want; x++) x];
          if (path.length < 2) path.insert(0, from);
          final a = _Anim(path, startAt);
          _anims[p][t] = a;
          walkEnd = max(walkEnd, a.end);
          _seen[p][t] = want;
        }
      }
    }
    for (var p = 0; p < g.players; p++) {
      for (var t = 0; t < LudoLogic.tokensEach; t++) {
        final want = g.tokens[p][t], was = _seen[p][t];
        if (want == was) continue;
        if (want == -1 && was >= 0) {
          _anims[p][t] = _Anim([was], walkEnd, flyBack: true);
        } else {
          _anims[p][t] = null; // a jump (online catching up): just snap there
        }
        _seen[p][t] = want;
      }
    }
    // Turn timer: restart the countdown ring whenever the game's deadline moves.
    final key = (g.turn, g.deadline, g.rolls);
    if (key != _timerKey) {
      _timerKey = key;
      _timerSeenAt = c;
      _timerLeftMs = g.deadline - max(g.now, g.busyUntil);
    }
  }

  int? _shownProgress(int p, int t, int c) {
    final a = _anims[p][t];
    if (a == null || a.flyBack || c >= a.end) return null;
    final k = ((c - a.start) / LudoLogic.hopMs).floor().clamp(
      0,
      a.path.length - 1,
    );
    return a.path[k];
  }

  void _hopSounds() {
    final c = clock.value;
    for (final row in _anims) {
      for (final a in row) {
        if (a == null || a.flyBack || c < a.start || c > a.end + 40) continue;
        final hop = ((c - a.start) / LudoLogic.hopMs).floor() + 1;
        if (hop > a.lastHop && hop < a.path.length) {
          a.lastHop = hop;
          GameAudio.sfx('tap');
        }
      }
    }
  }

  /// Turn timer for the ring: 1 → 0.
  double timerFraction(int c) =>
      ((_timerLeftMs - max(0, c - max(_timerSeenAt, _revealAt))) /
              LudoLogic.turnMs)
          .clamp(0.0, 1.0);

  // ------------------------------------------------------------------- input

  BotScope? _bots;

  /// May this phone act right now?
  bool get _myTurn {
    if (g.finished) return false;
    final me = widget.me;
    if (me != null) return me == g.turn;
    final bots = _bots;
    if (bots == null) return true;
    return !bots.seats.any((b) => b.seat == g.turn);
  }

  bool get _blocked => animating || (!g.isGuest && g.busy);

  bool get canRoll => _myTurn && g.phase == LudoPhase.roll && !_blocked;
  bool get canPick =>
      _myTurn && g.phase == LudoPhase.move && g.autoAt == null && !_blocked;

  /// One tap on the dice rolls (a second tap while it shakes does nothing).
  void tapDice() {
    if (!canRoll) return;
    g.roll();
  }

  /// One tap on (or near) a glowing token moves it. A tap on a square with stacked tokens
  /// moves one of them. Returns the token moved.
  int? tapBoard(Offset local, double boardSize) {
    if (!canPick) return null;
    final s = boardSize / 15;
    final who = g.mover;
    final reach = max(0.8 * s, kTouchTarget / 2 + 4); // ≥ 48 dp across
    int? best;
    var bestD = double.infinity;
    for (final t in g.movable) {
      final at = tokenCentre(who, t, clock.value) * s;
      var d = (at - local).distance;
      // In the yard, anywhere on the yard picks a token that can come out.
      if (g.tokens[who][t] == -1 &&
          _yardRect(g.seats[who], s).contains(local)) {
        d = min(d, reach * 0.99);
      }
      if (d <= reach && d < bestD) {
        bestD = d;
        best = t;
      }
    }
    if (best != null) {
      haptic(HapticWeight.selection);
      g.move(best);
    }
    return best;
  }

  static const _yardOrigins = [(0, 0), (9, 0), (9, 9), (0, 9)];
  Rect _yardRect(int seat, double s) {
    final (bx, by) = _yardOrigins[seat];
    return Rect.fromLTWH(bx * s, by * s, 6 * s, 6 * s);
  }

  // --------------------------------------------------------------- positions

  /// Resting place (cell units, centre) of a token at [progress].
  Offset restAt(int p, int t, int progress) {
    final seat = g.seats[p];
    if (progress == -1) {
      final (bx, by) = _yardOrigins[seat];
      return Offset(bx + (t % 2 == 0 ? 2.0 : 4.0), by + (t < 2 ? 2.0 : 4.0));
    }
    if (progress == LudoLogic.home) {
      const dirs = [Offset(-1, 0), Offset(0, -1), Offset(1, 0), Offset(0, 1)];
      final d = dirs[seat];
      final across = Offset(-d.dy, d.dx);
      return const Offset(7.5, 7.5) + d * 0.95 + across * ((t - 1.5) * 0.34);
    }
    final (c, r) = g.squareOf(p, progress)!;
    return Offset(c + 0.5, r + 0.5);
  }

  /// Where a token is drawn now (cell units), following its animation.
  Offset tokenCentre(int p, int t, int c) {
    final a = _anims[p][t];
    if (a == null || c >= a.end) return restAt(p, t, g.tokens[p][t]);
    if (c < a.start) {
      return restAt(p, t, a.flyBack ? a.path.first : a.path.first);
    }
    if (a.flyBack) {
      final f = Curves.easeInOut.transform((c - a.start) / a.duration);
      return Offset.lerp(restAt(p, t, a.path.first), restAt(p, t, -1), f)!;
    }
    final x = (c - a.start) / LudoLogic.hopMs;
    final k = x.floor().clamp(0, a.path.length - 2);
    final f = (x - k).clamp(0.0, 1.0);
    return Offset.lerp(
      restAt(p, t, a.path[k]),
      restAt(p, t, a.path[k + 1]),
      f,
    )!;
  }

  /// Height of a hop or fly-back arc (cell units).
  double lift(int p, int t, int c) {
    final a = _anims[p][t];
    if (a == null || c < a.start || c >= a.end) return 0;
    if (a.flyBack) return sin(pi * (c - a.start) / a.duration) * 1.2;
    final x = (c - a.start) / LudoLogic.hopMs;
    return sin(pi * (x - x.floor())) * 0.42;
  }

  bool moving(int p, int t, int c) {
    final a = _anims[p][t];
    // Waiting to start (dice still shaking) counts too: it isn't resting yet.
    return a != null && c < a.end;
  }

  // ------------------------------------------------------------------- build

  Color colorOf(int p) => ludoCornerColors[g.seats[p]];
  int _homeCount(int p) => g.tokens[p].where((t) => t == LudoLogic.home).length;

  @override
  Widget build(BuildContext context) {
    _bots = BotScope.maybeOf(context);
    _observe();
    final players = widget.players;
    final current = players[g.turn];
    ResultScope.of(context)
      ?..subtitle = g.winner == null
          ? null
          : (g.teams ? 'Both partners home' : 'All four tokens home')
      ..detail = (context, i) => Pips(
        filled: _homeCount(i),
        total: LudoLogic.tokensEach,
        color: colorOf(i),
        size: 11,
      );
    return MomentWatcher<String>(
      value: '${g.rolls}|${g.message}',
      onChange: (fx, _, now) {
        final m = g.message;
        if (m.contains('Captured')) {
          keyMoment(
            fx,
            'CAPTURED!',
            sound: 'hit',
            buzz: HapticWeight.heavy,
            shake: true,
          );
        } else if (m.contains('All home')) {
          keyMoment(
            fx,
            'ALL HOME!',
            sub: 'Now move your partner\'s tokens',
            sound: 'coin',
          );
        } else if (m.contains('Token home')) {
          keyMoment(fx, 'HOME!', sound: 'coin', confetti: true);
        } else if (m.contains('Three 6s')) {
          GameAudio.sfx('lose');
        }
      },
      child: Stack(
        children: [
          const Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _TablePattern()),
            ),
          ),
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.s,
                  Space.xs,
                  Space.s,
                  0,
                ),
                child: GameTopBar(
                  title: g.teams ? 'Ludo 2 vs 2' : 'Ludo',
                  subtitle: g.finished
                      ? 'Game over'
                      : (g.phase == LudoPhase.move
                            ? '${current.name}: move ${g.lastRoll}'
                            : '${possessive(current.name)} roll'),
                ),
              ),
              const SizedBox(height: Space.xs),
              Expanded(child: _arena(context)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _arena(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      const margin = 6.0, gap = 4.0;
      // Panels take 56-64 dp (less on very short screens); the board gets what's left.
      var minStrip = 56.0;
      var board = min(w - 2 * margin, h - 2 * (minStrip + gap));
      if (board < 160) {
        minStrip = 46.0;
        board = min(w - 2 * margin, h - 2 * (minStrip + gap));
      }
      board = max(100.0, board);
      var strip = (board / 15 * 2.2).clamp(minStrip, 64.0);
      if (board + 2 * (strip + gap) > h) {
        board = max(100.0, h - 2 * (strip + gap));
        strip = (board / 15 * 2.2).clamp(minStrip, strip);
      }
      final cell = board / 15;
      Widget panel(int seat, {required bool top}) {
        final p = g.seats.indexOf(seat);
        if (p < 0) return const SizedBox.shrink();
        final right = seat == 1 || seat == 2;
        return Positioned(
          left: right ? null : cell,
          right: right ? cell : null,
          top: top ? null : gap,
          bottom: top ? gap : null,
          child: _Panel(
            table: this,
            player: p,
            name: widget.players[p].name,
            color: ludoCornerColors[seat],
            rightSide: right,
            strip: strip,
          ),
        );
      }

      return Stack(
        children: [
          Center(
            child: SizedBox(
              width: board,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: board,
                    height: strip + gap,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [panel(0, top: true), panel(1, top: true)],
                    ),
                  ),
                  _boardBox(board),
                  SizedBox(
                    width: board,
                    height: strip + gap,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [panel(3, top: false), panel(2, top: false)],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Settings, bottom-left (sound, music, vibration...).
          Positioned(
            left: 8,
            bottom: 8,
            child: Semantics(
              button: true,
              label: 'Settings',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showSettingsSheet(context, profile: false),
                child: SizedBox(
                  width: kTouchTarget,
                  height: kTouchTarget,
                  child: Center(
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF1B3F8F), Color(0xFF0A1B52)],
                        ),
                        border: Border.all(
                          color: const Color(0xFFF5C518),
                          width: 2.5,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: GameIcon(
                          GameIcons.settings,
                          size: 22,
                          color: Color(0xFFF5C518),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _boardBox(double size) {
    final seatColors = [
      // All four corners keep their colours, even with fewer players.
      for (var seat = 0; seat < 4; seat++) ludoCornerColors[seat],
    ];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Color(0x80000814),
            blurRadius: 16,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Semantics(
        label:
            'Ludo board. ${widget.players[g.turn].name} to ${g.phase == LudoPhase.move ? 'move ${g.lastRoll}' : 'roll'}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => tapBoard(d.localPosition, size),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: RepaintBoundary(
                    child: CustomPaint(painter: LudoBoardPainter(seatColors)),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: _YardNames(table: this, size: size),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(painter: _TokensPainter(this)),
              ),
              Positioned.fill(child: _NoteOverlay(table: this)),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ panels

/// A player's panel, just outside the board: a compact yellow-bordered strip with a tile
/// showing their pin and the dice box (on the side facing the middle). On their turn the
/// countdown line traces the strip's border and an arrow points at the dice.
class _Panel extends StatelessWidget {
  final LudoTableState table;
  final int player;
  final String name;
  final Color color;

  /// Right-hand panels put the dice on the left of the pin tile, left-hand ones on the right.
  final bool rightSide;
  final double strip;
  const _Panel({
    required this.table,
    required this.player,
    required this.name,
    required this.color,
    required this.rightSide,
    required this.strip,
  });

  @override
  Widget build(BuildContext context) {
    final g = table.g;
    return ValueListenableBuilder<int>(
      valueListenable: table.clock,
      builder: (context, c, _) {
        final diceHere =
            !g.finished &&
            (c < table._holdDiceUntil ? table._diceOwner : g.turn) == player;
        final active = !g.finished && g.turn == player;
        final prompt = diceHere && table.canRoll && g.turn == player;
        final tileW = strip * 0.9, tileH = strip - 6, d = strip - 8;
        final tile = Container(
          width: tileW,
          height: tileH,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            gradient: LinearGradient(
              begin: rightSide ? Alignment.centerRight : Alignment.centerLeft,
              end: rightSide ? Alignment.centerLeft : Alignment.centerRight,
              colors: const [Color(0xFF0A3A9E), Color(0xFF3A93E6)],
            ),
          ),
          child: CustomPaint(
            painter: _PinIconPainter(color, table._homeCount(player)),
          ),
        );
        final dice = _DiceBox(
          table: table,
          player: player,
          size: d,
          show: diceHere,
          prompt: prompt,
        );
        final stripBox = SizedBox(
          width: tileW + d + 8,
          height: strip,
          child: Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B2A6B),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x55000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: rightSide
                      ? [dice, const SizedBox(width: 2), tile]
                      : [tile, const SizedBox(width: 2), dice],
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _StripBorderPainter(
                      color,
                      active ? table.timerFraction(c) : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        final arrowW = max(30.0, strip * 0.55);
        final bob = (sin(c / 150)).abs() * 4;
        final arrow = SizedBox(
          width: arrowW,
          height: strip,
          child: prompt
              ? Center(
                  child: Transform.translate(
                    offset: Offset((rightSide ? 1 : -1) * bob, 0),
                    child: CustomPaint(
                      size: Size(arrowW - 4, arrowW * 0.95),
                      painter: _SideArrowPainter(pointRight: rightSide),
                    ),
                  ),
                )
              : null,
        );
        return Semantics(
          label:
              '$name, ${ludoCornerNames[g.seats[player]]}${active ? ', playing' : ''}, ${table._homeCount(player)} home',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: rightSide ? [arrow, stripBox] : [stripBox, arrow],
          ),
        );
      },
    );
  }
}

/// The dice box: a rose box holding a white cube with black pips. On your turn it glows
/// orange (with the arrow beside it); one tap rolls (it shakes ~0.5 s, then shows the number).
class _DiceBox extends StatelessWidget {
  final LudoTableState table;
  final int player;
  final double size;
  final bool show, prompt;
  const _DiceBox({
    required this.table,
    required this.player,
    required this.size,
    required this.show,
    required this.prompt,
  });

  @override
  Widget build(BuildContext context) {
    final g = table.g;
    final c = table.clock.value;
    final shaking = show && c < table._revealAt;
    var face = g.rolls > 0 && g.rolledBy == player ? (g.lastRoll ?? 6) : 6;
    final t = ((c - table._shakeStart) / LudoLogic.shakeMs).clamp(0.0, 1.0);
    if (shaking) face = 1 + ((c - table._shakeStart) ~/ 70) % 6;
    final wobble = shaking
        ? sin((c - table._shakeStart) / 35) * 0.35 * (1 - t)
        : 0.0;
    final pop = shaking ? 1 + 0.32 * sin(pi * t) : 1.0;
    return Semantics(
      button: true,
      enabled: prompt,
      label: prompt ? 'Roll the dice' : 'Dice: $face',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: table.tapDice,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFBE6E6), Color(0xFFE5A9A9)],
                    ),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: prompt
                          ? const Color(0xFFFF8A1F)
                          : const Color(0xFFF0C4C4),
                      width: prompt ? 3 : 1.5,
                    ),
                    boxShadow: prompt
                        ? [
                            BoxShadow(
                              color: const Color(
                                0xFFFF8A1F,
                              ).withValues(alpha: 0.55 + 0.25 * sin(c / 200)),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
              if (show)
                Positioned.fill(
                  child: Center(
                    child: Transform.scale(
                      scale: pop,
                      child: Transform.rotate(
                        angle: wobble,
                        child: SizedBox(
                          width: size * 0.78,
                          height: size * 0.78,
                          child: CustomPaint(painter: DiePainter(face)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A short note over the board ("No moves with a 3") before the turn passes.
class _NoteOverlay extends StatelessWidget {
  final LudoTableState table;
  const _NoteOverlay({required this.table});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder<int>(
      valueListenable: table.clock,
      builder: (context, c, _) {
        final note = table._note;
        if (note == null || c >= table._noteUntil || c < table._revealAt) {
          return const SizedBox.shrink();
        }
        return Align(
          alignment: const Alignment(0, 0.42),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xE61A2347),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              note,
              style: const TextStyle(
                fontFamily: Fonts.display,
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      },
    ),
  );
}

// ------------------------------------------------------------------ painters

/// The blue table cloth behind everything: a big, tilted, faded dice pattern.
class _TablePattern extends CustomPainter {
  const _TablePattern();
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2268C8), Color(0xFF123F96), Color(0xFF0B2B72)],
          stops: [0, 0.55, 1],
        ).createShader(r),
    );
    final side = max(120.0, size.width * 0.36);
    final pitch = side * 1.5;
    canvas.save();
    canvas.clipRect(r);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.42);
    final reach = (size.longestSide / pitch).ceil() + 2;
    for (var j = -reach; j <= reach; j++) {
      for (var i = -reach; i <= reach; i++) {
        final o = Offset(
          i * pitch + (j.isOdd ? pitch / 2 : 0),
          j * pitch * 0.72,
        );
        final box = RRect.fromRectAndRadius(
          Rect.fromCenter(center: o, width: side, height: side),
          Radius.circular(side * 0.14),
        );
        final tint = (i + j).isEven;
        canvas.drawRRect(
          box,
          Paint()..color = Colors.white.withValues(alpha: tint ? 0.13 : 0.075),
        );
        canvas.drawRRect(
          box,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = side * 0.025
            ..color = Colors.white.withValues(alpha: 0.12),
        );
        final pip = Paint()
          ..color = const Color(0xFF06205A).withValues(alpha: 0.2);
        for (final (dx, dy) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
          canvas.drawCircle(
            o + Offset(dx * side * 0.24, dy * side * 0.24),
            side * 0.085,
            pip,
          );
        }
      }
    }
    canvas.restore();
    canvas.drawRect(
      r,
      Paint()
        ..shader = const RadialGradient(
          radius: 1.05,
          colors: [Color(0x00000000), Color(0x44000824)],
          stops: [0.55, 1],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_TablePattern old) => false;
}

/// The orange-yellow arrow that points at the dice box on your turn.
class _SideArrowPainter extends CustomPainter {
  final bool pointRight;
  _SideArrowPainter({required this.pointRight});
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Path()
      ..moveTo(0, h * 0.3)
      ..lineTo(w * 0.52, h * 0.3)
      ..lineTo(w * 0.52, 0)
      ..lineTo(w, h / 2)
      ..lineTo(w * 0.52, h)
      ..lineTo(w * 0.52, h * 0.7)
      ..lineTo(0, h * 0.7)
      ..close();
    canvas.save();
    if (!pointRight) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawPath(
      p.shift(const Offset(0, 2)),
      Paint()..color = const Color(0x66000000),
    );
    canvas.drawPath(
      p,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE04A), Color(0xFFFF8A00)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.6
        ..color = const Color(0xFF7A3B00),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SideArrowPainter old) => old.pointRight != pointRight;
}

/// A white dice face with black pips and a light bevel so it reads as a cube.
class DiePainter extends CustomPainter {
  final int value;
  DiePainter(this.value);
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final r = RRect.fromRectAndRadius(
      Offset.zero & Size.square(s),
      Radius.circular(s * 0.2),
    );
    canvas.drawRRect(
      r.shift(Offset(0, s * 0.06)),
      Paint()..color = const Color(0xFF9AA3B5),
    );
    canvas.drawRRect(
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFE3E7EF)],
        ).createShader(Offset.zero & Size.square(s)),
    );
    canvas.drawRRect(
      r.deflate(s * 0.05),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.025
        ..color = const Color(0x22000000),
    );
    final pip = Paint()..color = const Color(0xFF15161C);
    const a = 0.27, b = 0.5, cc = 0.73;
    final spots = switch (value) {
      1 => const [(b, b)],
      2 => const [(a, a), (cc, cc)],
      3 => const [(a, a), (b, b), (cc, cc)],
      4 => const [(a, a), (cc, a), (a, cc), (cc, cc)],
      5 => const [(a, a), (cc, a), (b, b), (a, cc), (cc, cc)],
      _ => const [(a, a), (cc, a), (a, b), (cc, b), (a, cc), (cc, cc)],
    };
    for (final (x, y) in spots) {
      canvas.drawCircle(Offset(x * s, y * s), s * 0.085, pip);
    }
  }

  @override
  bool shouldRepaint(DiePainter old) => old.value != value;
}

/// The strip's yellow border; on the player's turn the countdown traces it clockwise.
class _StripBorderPainter extends CustomPainter {
  final Color color;
  final double? timer;
  _StripBorderPainter(this.color, this.timer);

  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(10),
    );
    final border = outer.deflate(1.6);
    canvas.drawRRect(
      border,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..color = const Color(0xFFF5C518),
    );
    canvas.drawRRect(
      outer.deflate(0.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = const Color(0xFF8A6A00),
    );
    final t = timer;
    if (t == null) return;
    final metric = (Path()..addRRect(border)).computeMetrics().first;
    final len = metric.length;
    // addRRect starts at the end of the top-left corner; begin at the top middle.
    final start = border.width / 2 - border.tlRadiusX;
    final total = len * t;
    final live = t < 0.25
        ? const Color(0xFFFF4D4D)
        : Color.lerp(color, Colors.white, 0.2)!;
    for (final (width, col) in [(6.0, const Color(0xFF0A1640)), (3.6, live)]) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width
        ..color = col;
      canvas.drawPath(
        metric.extractPath(start, min(len, start + total)),
        paint,
      );
      if (start + total > len) {
        canvas.drawPath(metric.extractPath(0, start + total - len), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_StripBorderPainter old) =>
      old.timer != timer || old.color != color;
}

/// The pin icon on a player's tile, with four dots for the tokens already home.
class _PinIconPainter extends CustomPainter {
  final Color color;
  final int home;
  _PinIconPainter(this.color, this.home);

  @override
  void paint(Canvas canvas, Size size) {
    final u = min(size.width * 0.62, size.height * 0.52);
    paintPin(
      canvas,
      Offset(size.width / 2, size.height * 0.80),
      u,
      color,
      ring: false,
    );
    for (var i = 0; i < LudoLogic.tokensEach; i++) {
      canvas.drawCircle(
        Offset(
          size.width / 2 + (i - 1.5) * size.width * 0.14,
          size.height - 4.5,
        ),
        2.2,
        Paint()..color = i < home ? Colors.white : const Color(0x55000000),
      );
    }
  }

  @override
  bool shouldRepaint(_PinIconPainter old) =>
      old.color != color || old.home != home;
}

/// Player names printed inside each yard's coloured border (the top ones upside down so
/// they face the player on the other side).
class _YardNames extends StatelessWidget {
  final LudoTableState table;
  final double size;
  const _YardNames({required this.table, required this.size});

  @override
  Widget build(BuildContext context) {
    final g = table.g;
    final s = size / 15;
    const origins = [(0, 0), (9, 0), (9, 9), (0, 9)];
    final style = TextStyle(
      fontFamily: Fonts.display,
      fontSize: max(9.0, s * 0.6),
      fontWeight: FontWeight.w800,
      color: Colors.white,
      height: 1,
      shadows: const [
        Shadow(
          color: Color(0xCC000000),
          blurRadius: 1.5,
          offset: Offset(0.8, 0.8),
        ),
        Shadow(
          color: Color(0xCC000000),
          blurRadius: 1.5,
          offset: Offset(-0.8, -0.8),
        ),
        Shadow(
          color: Color(0xCC000000),
          blurRadius: 1.5,
          offset: Offset(0.8, -0.8),
        ),
        Shadow(
          color: Color(0xCC000000),
          blurRadius: 1.5,
          offset: Offset(-0.8, 0.8),
        ),
      ],
    );
    return Stack(
      children: [
        for (var p = 0; p < g.players; p++)
          () {
            final seat = g.seats[p];
            final (bx, by) = origins[seat];
            final top = seat <= 1;
            final tag = g.teams ? (p.isEven ? 'TEAM A' : 'TEAM B') : null;
            return Positioned(
              left: bx * s,
              top: (top ? by - 0.1 : by + 5) * s,
              width: 6 * s,
              height: s,
              child: RotatedBox(
                quarterTurns: top ? 2 : 0,
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          table.widget.players[p].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                      ),
                      if (tag != null) ...[
                        SizedBox(width: s * 0.2),
                        Text(
                          tag,
                          style: style.copyWith(
                            fontSize: max(7.0, s * 0.34),
                            color: const Color(0xFFFFE04A),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

/// All the tokens: classic pins (round head, neck and base) with light shading. Tokens
/// that can move bounce gently with a soft white glow. Same-colour tokens on one square
/// are offset diagonally; different colours sharing a safe square shrink a little.
class _TokensPainter extends CustomPainter {
  final LudoTableState table;
  _TokensPainter(this.table) : super(repaint: table.clock);

  @override
  void paint(Canvas canvas, Size size) {
    final g = table.g;
    final c = table.clock.value;
    final s = size.width / 15;
    final glowOn = table.canPick;
    // Group resting tokens by square.
    final groups = <String, List<(int, int)>>{};
    for (var p = 0; p < g.players; p++) {
      for (var t = 0; t < LudoLogic.tokensEach; t++) {
        final prog = g.tokens[p][t];
        if (table.moving(p, t, c) || prog == -1 || prog == LudoLogic.home) {
          continue;
        }
        final at = table.restAt(p, t, prog);
        groups.putIfAbsent('${at.dx},${at.dy}', () => []).add((p, t));
      }
    }
    final items = <(double, VoidCallback)>[];
    for (var p = 0; p < g.players; p++) {
      for (var t = 0; t < LudoLogic.tokensEach; t++) {
        var at = table.tokenCentre(p, t, c);
        var scale = g.tokens[p][t] == LudoLogic.home && !table.moving(p, t, c)
            ? 0.62
            : 1.0;
        final prog = g.tokens[p][t];
        if (!table.moving(p, t, c) && prog >= 0 && prog != LudoLogic.home) {
          final group = groups['${at.dx},${at.dy}'] ?? const <(int, int)>[];
          if (group.length > 1) {
            final k = group.indexOf((p, t));
            final mixed = group.any((e) => e.$1 != p);
            if (mixed) {
              scale = 0.72;
              const quads = [
                Offset(-0.22, -0.18),
                Offset(0.22, -0.18),
                Offset(-0.22, 0.2),
                Offset(0.22, 0.2),
              ];
              at += quads[k % 4] * (group.length > 4 ? 0.8 : 1.0);
            } else {
              scale = 0.9;
              final d = k - (group.length - 1) / 2;
              at += Offset(d * 0.17, -d * 0.17);
            }
          }
        }
        final selectable = glowOn && g.canMove(p, t) && g.autoAt == null;
        var up = table.lift(p, t, c);
        if (selectable) up += (sin(c / 190 + t) * 0.5 + 0.5) * 0.16;
        final centre = at * s;
        final color = table.colorOf(p);
        final glow = selectable ? 0.55 + 0.45 * sin(c / 230) : 0.0;
        items.add((
          at.dy + (table.moving(p, t, c) ? 100 : 0),
          () => paintPin(
            canvas,
            centre,
            s * scale * 1.1,
            color,
            lift: up * s,
            glow: glow,
          ),
        ));
      }
    }
    items.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, draw) in items) {
      draw();
    }
  }

  @override
  bool shouldRepaint(_TokensPainter old) => true;
}

/// One map-pin token: a silver-white teardrop with a coloured glossy disc in its head and
/// a dark ring on the square under its tip. [centre] is the square's centre (where the tip
/// points), [u] is the square size, [lift] raises the pin (a hop).
void paintPin(
  Canvas canvas,
  Offset centre,
  double u,
  Color color, {
  double lift = 0,
  double glow = 0,
  bool ring = true,
}) {
  final dark = Color.lerp(color, const Color(0xFF6B1A1A), 0.62)!;
  if (ring) {
    canvas.drawCircle(
      centre,
      u * 0.42,
      Paint()..color = color.withValues(alpha: 0.4),
    );
    canvas.drawCircle(
      centre,
      u * 0.31,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.4, u * 0.1)
        ..color = dark,
    );
  }
  if (glow > 0) {
    // Selectable: a pulsing yellow ring on the square and a soft white glow round the pin.
    canvas.drawCircle(
      centre,
      u * (0.46 + 0.06 * glow),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.5, u * 0.07)
        ..color = const Color(0xFFFFD21F).withValues(alpha: 0.55 + 0.45 * glow),
    );
    final gc = centre - Offset(0, u * 0.7 + lift);
    canvas.drawCircle(
      gc,
      u * 0.78,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.7 * glow),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: gc, radius: u * 0.78)),
    );
  }
  canvas.save();
  canvas.translate(0, -lift);
  final tip = centre + Offset(0, u * 0.02);
  final r = u * 0.44;
  final h = tip + Offset(0, -u * 0.8);
  final d = (tip - h).distance;
  final th = acos(r / d);
  final p1 = h + Offset(sin(th), cos(th)) * r;
  final body = Path()
    ..moveTo(tip.dx, tip.dy)
    ..lineTo(p1.dx, p1.dy)
    ..arcTo(
      Rect.fromCircle(center: h, radius: r),
      pi / 2 - th,
      -(2 * pi - 2 * th),
      false,
    )
    ..close();
  // Soft shadow.
  canvas.drawPath(
    body.shift(Offset(u * 0.05, u * 0.05)),
    Paint()
      ..color = const Color(0x66000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, u * 0.05),
  );
  canvas.drawPath(
    body,
    Paint()
      ..shader =
          const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFFFFFFFF), Color(0xFFE6E9EF), Color(0xFFAEB5C2)],
            stops: [0, 0.5, 1],
          ).createShader(
            Rect.fromCircle(
              center: h,
              radius: r,
            ).expandToInclude(Rect.fromCircle(center: tip, radius: 1)),
          ),
  );
  canvas.drawPath(
    body,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = max(0.8, u * 0.035)
      ..color = const Color(0xCC4A5160),
  );
  // White inner ring, then the coloured glossy disc.
  final dr = r * 0.68;
  canvas.drawCircle(
    h,
    dr + u * 0.03,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.0, u * 0.045)
      ..color = Colors.white,
  );
  canvas.drawCircle(
    h,
    dr,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.4),
        radius: 1.0,
        colors: [
          Color.lerp(color, Colors.white, 0.5)!,
          color,
          Color.lerp(color, Colors.black, 0.35)!,
        ],
        stops: const [0, 0.55, 1],
      ).createShader(Rect.fromCircle(center: h, radius: dr)),
  );
  canvas.drawCircle(
    h,
    dr,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(0.8, u * 0.04)
      ..color = Color.lerp(color, Colors.black, 0.6)!,
  );
  // Glossy highlight.
  canvas.save();
  canvas.translate(h.dx - dr * 0.3, h.dy - dr * 0.42);
  canvas.rotate(-0.5);
  canvas.drawOval(
    Rect.fromCenter(center: Offset.zero, width: dr * 0.8, height: dr * 0.42),
    Paint()..color = Colors.white.withValues(alpha: 0.6),
  );
  canvas.restore();
  canvas.restore();
}

/// The board: flat solid colours. Red top-left, green top-right, yellow bottom-right and
/// blue bottom-left; each yard is a coloured square holding a white rounded square with four
/// coloured circles. The track is a white cross with the home column in the middle of each
/// arm, a coloured start square linked to it, grey star outlines on the safe squares, a small
/// coloured arrow on the edge square before each home column, and four triangles in the centre.
class LudoBoardPainter extends CustomPainter {
  final List<Color?> seatColors;
  LudoBoardPainter(this.seatColors);

  static const _grid = Color(0xFFC4C4C4);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 15;
    Color seat(int i) => seatColors[i] ?? const Color(0xFFB3B8C4);
    Rect cell(int c, int r) => Rect.fromLTWH(c * s, r * s, s, s);
    final line = max(0.7, s * 0.035);
    final grid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line
      ..color = _grid;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);

    // Yards.
    const origins = [(0, 0), (9, 0), (9, 9), (0, 9)];
    for (var i = 0; i < 4; i++) {
      final (bx, by) = origins[i];
      canvas.drawRect(
        Rect.fromLTWH(bx * s, by * s, 6 * s, 6 * s),
        Paint()..color = seat(i),
      );
      final inset = RRect.fromRectAndRadius(
        Rect.fromLTWH((bx + 1) * s, (by + 1) * s, 4 * s, 4 * s),
        Radius.circular(s * 0.1),
      );
      canvas.drawRRect(inset, Paint()..color = Colors.white);
      canvas.drawRRect(
        inset,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line
          ..color = const Color(0xFFB9B9B9),
      );
      for (var t = 0; t < 4; t++) {
        final c = Offset(
          (bx + (t % 2 == 0 ? 2 : 4)) * s,
          (by + (t < 2 ? 2 : 4)) * s,
        );
        canvas.drawCircle(c, s * 0.54, Paint()..color = seat(i));
        canvas.drawCircle(
          c,
          s * 0.54,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = line
            ..color = Color.lerp(seat(i), Colors.black, 0.3)!,
        );
      }
    }

    // Track squares: white, with the start squares in their colour.
    for (var i = 0; i < 52; i++) {
      final (c, r) = LudoLogic.track[i];
      final start = i % 13 == 0 ? i ~/ 13 : null;
      final rect = cell(c, r);
      canvas.drawRect(
        rect,
        Paint()..color = start != null ? seat(start) : Colors.white,
      );
      canvas.drawRect(rect, grid);
      if (LudoLogic.safeCells.contains(i) && start == null) {
        _starOutline(canvas, rect.center, s * 0.36, const Color(0xFF9A9A9A));
      }
    }
    // Home columns.
    for (var i = 0; i < 4; i++) {
      for (final (c, r) in LudoLogic.homeColumns[i]) {
        canvas.drawRect(cell(c, r), Paint()..color = seat(i));
        canvas.drawRect(cell(c, r), grid);
      }
    }
    // Entry arrows on the edge square in front of each home column.
    const arrows = [(0, 7, 1, 0), (7, 0, 0, 1), (14, 7, -1, 0), (7, 14, 0, -1)];
    for (var i = 0; i < 4; i++) {
      final (c, r, dx, dy) = arrows[i];
      _entryArrow(
        canvas,
        cell(c, r).center,
        Offset(dx.toDouble(), dy.toDouble()),
        s,
        seat(i),
      );
    }
    // Centre: four triangles, each facing its home column.
    final centre = Offset(7.5 * s, 7.5 * s);
    final corners = [
      Offset(6 * s, 6 * s),
      Offset(9 * s, 6 * s),
      Offset(9 * s, 9 * s),
      Offset(6 * s, 9 * s),
    ];
    final sides = [
      (corners[3], corners[0]),
      (corners[0], corners[1]),
      (corners[1], corners[2]),
      (corners[2], corners[3]),
    ];
    for (var i = 0; i < 4; i++) {
      final (a, b) = sides[i];
      final tri = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(centre.dx, centre.dy)
        ..close();
      canvas.drawPath(tri, Paint()..color = seat(i));
      canvas.drawPath(
        tri,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line
          ..color = const Color(0x55000000),
      );
    }
    canvas.drawRect(
      (Offset.zero & size).deflate(line / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line * 1.4
        ..color = const Color(0xFF9A9A9A),
    );
  }

  void _starOutline(Canvas canvas, Offset c, double r, Color color) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r : r * 0.45;
      final a = -pi / 2 + i * pi / 5;
      final pt = c + Offset(cos(a) * rr, sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(
      p..close(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = r * 0.16
        ..color = color,
    );
  }

  /// A thin arrow in [color] pointing along [d] (towards the home column).
  void _entryArrow(Canvas canvas, Offset c, Offset d, double s, Color color) {
    final n = Offset(-d.dy, d.dx);
    final tail = c - d * s * 0.3;
    final tip = c + d * s * 0.3;
    final head = s * 0.17;
    canvas.drawPath(
      Path()
        ..moveTo(tail.dx, tail.dy)
        ..lineTo(tip.dx, tip.dy)
        ..moveTo((tip - d * head + n * head).dx, (tip - d * head + n * head).dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(
          (tip - d * head - n * head).dx,
          (tip - d * head - n * head).dy,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = max(1.2, s * 0.07)
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(LudoBoardPainter old) {
    for (var i = 0; i < 4; i++) {
      if (old.seatColors[i] != seatColors[i]) return true;
    }
    return false;
  }
}
