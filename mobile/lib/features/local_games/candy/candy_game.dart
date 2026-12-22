// Sweet Swap: a one-player match-3 with 24 handcrafted levels. This file is the app
// hookup: the hub entry, the level map (stars saved on this phone), the level screen with
// its HUD, and the hand-off to the shell's result screen (which shows the ad).
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/records/level_progress.dart';
import '../../../core/ui/components.dart';
import '../shell/game_pause.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_shell.dart' show PauseButton, HelpButton;
import '../shell/result_screen.dart';
import 'candy_board.dart';
import 'candy_levels.dart';
import 'candy_logic.dart';
import '../../../core/ads/rewarded_hint.dart';

const sweetSwapId =
    'candy_crush'; // kept so saved progress and records carry over

final candyCrushInfo = LocalGameInfo(
  id: sweetSwapId,
  title: 'Sweet Swap',
  emoji: '🍬',
  color: const Color(0xFFFF4F8B),
  tagline: 'Swap sweets, set off combos, clear 24 levels!',
  rules: const [
    'Swipe a sweet into its neighbour (or tap one, then the other) to line up 3 or more of the same kind.',
    'Match 4 in a line for a Striped sweet (clears its row or column), an L or T for a Wrapped bomb, and 5 in a line for a Prism that clears a whole colour.',
    'Swap two specials together for a giant blast. Falling sweets that match again score more each wave.',
    'Meet the goals before you run out of moves: points, sweets of a colour, jelly or crates. Earn up to 3 stars.',
  ],
  scoreUnit: 'points',
  splitScreen: false,
  minPlayers: 1,
  maxPlayers: 1,
  play: (players, onFinished) => SweetSwapPlay(onFinished: onFinished),
);

/// Stars per level and the highest open level, on this phone.
class SweetProgress {
  static String _key(int level) => 'sweet_swap_stars_$level';

  static Future<Map<int, int>> stars() async {
    final p = await SharedPreferences.getInstance();
    return {
      for (final l in sweetLevels)
        if ((p.getInt(_key(l.number)) ?? 0) > 0)
          l.number: p.getInt(_key(l.number))!,
    };
  }

  static Future<int> unlocked() => LevelProgress.unlocked(sweetSwapId);

  /// Keeps the best stars and opens the next level after a win.
  static Future<void> finish(int level, int stars) async {
    if (stars <= 0) return;
    final p = await SharedPreferences.getInstance();
    final best = p.getInt(_key(level)) ?? 0;
    if (stars > best) await p.setInt(_key(level), stars);
    await LevelProgress.unlock(sweetSwapId, level + 1);
  }
}

class SweetSwapPlay extends StatefulWidget {
  final void Function(List<int>) onFinished;

  /// Tests: start straight in a level, with a fixed seed.
  final int? startLevel;
  final int? seed;
  const SweetSwapPlay({
    super.key,
    required this.onFinished,
    this.startLevel,
    this.seed,
  });

  @override
  State<SweetSwapPlay> createState() => _SweetSwapPlayState();
}

class _SweetSwapPlayState extends State<SweetSwapPlay> {
  Map<int, int> stars = {};
  int unlocked = 1;
  bool loaded = false;
  SweetLevel? playing;

  @override
  void initState() {
    super.initState();
    if (widget.startLevel != null) {
      playing = sweetLevels[widget.startLevel! - 1];
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await SweetProgress.stars();
      final u = await SweetProgress.unlocked();
      if (!mounted) return;
      setState(() {
        stars = s;
        unlocked = u.clamp(1, sweetLevels.length);
        loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = playing;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2A2426), Color(0xFF3A2A30), Color(0xFF8A3A58)],
        ),
      ),
      child: SafeArea(
        child: level == null
            ? _SweetMap(
                stars: stars,
                unlocked: unlocked,
                onPlay: (l) => setState(() => playing = l),
              )
            : _SweetLevelScreen(
                key: ValueKey('level${level.number}'),
                level: level,
                seed: widget.seed,
                onQuit: () => setState(() => playing = null),
                onFinished: (score, starCount) async {
                  final won = starCount > 0;
                  final extras = ResultScope.of(context);
                  if (extras != null) {
                    extras.label = won
                        ? 'Level ${level.number} clear'
                        : 'Level ${level.number}';
                    extras.subtitle = won
                        ? '$starCount of 3 stars · $score points'
                              '${level.number < sweetLevels.length ? ' · Level ${level.number + 1} is open' : ''}'
                        : 'Out of moves on level ${level.number}: try again!';
                    extras.hero = (_) => StarRow(stars: starCount, size: 46);
                  }
                  await SweetProgress.finish(
                    level.number,
                    starCount,
                  ).catchError((_) {});
                  widget.onFinished([score]);
                },
              ),
      ),
    );
  }
}

/// Three stars, filled up to [stars].
class StarRow extends StatelessWidget {
  final int stars;
  final double size;
  const StarRow({super.key, required this.stars, this.size = 16});
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$stars of 3 stars',
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var k = 0; k < 3; k++)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: size * 0.06),
              child: GameIcon(
                GameIcons.star,
                size: size,
                color: k < stars
                    ? const Color(0xFFFFD23F)
                    : Colors.white.withValues(alpha: 0.25),
              ),
            ),
        ],
      ),
    ),
  );
}

// ─── The level map ──────────────────────────────────────────────────────────

class _SweetMap extends StatefulWidget {
  final Map<int, int> stars;
  final int unlocked;
  final ValueChanged<SweetLevel> onPlay;
  const _SweetMap({
    required this.stars,
    required this.unlocked,
    required this.onPlay,
  });
  @override
  State<_SweetMap> createState() => _SweetMapState();
}

class _SweetMapState extends State<_SweetMap> {
  final _scroll = ScrollController();
  static const nodeHeight = 92.0, headerHeight = 52.0;

  @override
  void didUpdateWidget(_SweetMap old) {
    super.didUpdateWidget(old);
    if (old.unlocked != widget.unlocked) _jump();
  }

  @override
  void initState() {
    super.initState();
    _jump();
  }

  void _jump() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final i = widget.unlocked - 1;
      final worlds = i ~/ 6 + 1;
      final y = i * nodeHeight + worlds * headerHeight - 160;
      _scroll.jumpTo(y.clamp(0, _scroll.position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.stars.values.fold(0, (a, b) => a + b);
    final items = <Widget>[];
    for (final l in sweetLevels) {
      if (l.number == 1 || sweetLevels[l.number - 2].world != l.world) {
        items.add(_WorldHeader(l.world));
      }
      items.add(
        _LevelNode(
          level: l,
          stars: widget.stars[l.number] ?? 0,
          open: l.number <= widget.unlocked,
          current: l.number == widget.unlocked,
          onTap: () => widget.onPlay(l),
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
          child: Row(
            children: [
              const PauseButton(),
              const SizedBox(width: 6),
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Sweet Swap',
                    style: TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: 26,
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const GameIcon(
                          GameIcons.star,
                          size: 18,
                          color: Color(0xFFFFD23F),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$total / ${sweetLevels.length * 3}',
                          style: const TextStyle(
                            fontFamily: Fonts.body,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const HelpButton(),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: items,
          ),
        ),
      ],
    );
  }
}

class _WorldHeader extends StatelessWidget {
  final String name;
  const _WorldHeader(this.name);
  @override
  Widget build(BuildContext context) => SizedBox(
    height: _SweetMapState.headerHeight,
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Semantics(
            header: true,
            child: Text(
              name.toUpperCase(),
              style: const TextStyle(
                fontFamily: Fonts.body,
                fontSize: 14,
                letterSpacing: 1.6,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _LevelNode extends StatelessWidget {
  final SweetLevel level;
  final int stars;
  final bool open, current;
  final VoidCallback onTap;
  const _LevelNode({
    required this.level,
    required this.stars,
    required this.open,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // A winding path: left, centre, right, centre...
    const xs = [-0.55, 0.0, 0.55, 0.0];
    final colour = sweetColours[(level.number - 1) % 6];
    return SizedBox(
      height: _SweetMapState.nodeHeight,
      child: Align(
        alignment: Alignment(xs[(level.number - 1) % 4], 0),
        child: Semantics(
          button: open,
          label: open
              ? 'Level ${level.number}, $stars of 3 stars'
              : 'Level ${level.number}, locked',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: open ? onTap : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: open ? colour : Colors.black.withValues(alpha: 0.3),
                    border: Border.all(
                      color: current ? const Color(0xFFFFD23F) : Colors.white70,
                      width: current ? 4 : 2,
                    ),
                  ),
                  child: open
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Text(
                              '${level.number}',
                              style: const TextStyle(
                                fontFamily: Fonts.display,
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        )
                      : const GameIcon(
                          GameIcons.lock,
                          size: 22,
                          color: Colors.white70,
                        ),
                ),
                const SizedBox(height: 3),
                StarRow(stars: stars, size: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── A level ────────────────────────────────────────────────────────────────

class _SweetLevelScreen extends StatefulWidget {
  final SweetLevel level;
  final int? seed;
  final VoidCallback onQuit;
  final Future<void> Function(int score, int stars) onFinished;
  const _SweetLevelScreen({
    super.key,
    required this.level,
    required this.onQuit,
    required this.onFinished,
    this.seed,
  });
  @override
  State<_SweetLevelScreen> createState() => _SweetLevelScreenState();
}

class _SweetLevelScreenState extends State<_SweetLevelScreen> {
  late final SweetGame game = SweetGame(
    widget.level,
    seed: widget.seed ?? DateTime.now().microsecondsSinceEpoch,
  );
  final shownScore = ValueNotifier<int>(0);
  final hintGate = HintGate();
  final boardKey = GlobalKey<SweetBoardState>();
  Timer? _end;
  bool ending = false;
  ValueNotifier<bool>? _paused;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _paused = GamePause.maybeOf(context);
  }

  @override
  void dispose() {
    _end?.cancel();
    shownScore.dispose();
    super.dispose();
  }

  void _settled() {
    setState(() {});
    if (!game.over || ending) return;
    ending = true;
    final stars = game.stars;
    _end = Timer(const Duration(milliseconds: 1700), () {
      if (mounted) widget.onFinished(game.score, stars);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.level;
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
              child: Row(
                children: [
                  const PauseButton(),
                  RoundButton(
                    icon: GameIcons.back,
                    label: 'Levels',
                    onPressed: widget.onQuit,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Level ${l.number} · ${l.world}',
                        maxLines: 1,
                        style: const TextStyle(
                          fontFamily: Fonts.display,
                          fontSize: 20,
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const HelpButton(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: IntrinsicHeight(
                child: SweetHud(game: game, shownScore: shownScore),
              ),
            ),
            RewardedHintButton(
              gate: hintGate,
              enabled: !game.over,
              onHint: () => boardKey.currentState?.showHint(),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                child: SweetBoard(
                  key: boardKey,
                  game: game,
                  shownScore: shownScore,
                  paused: _paused,
                  onMove: () => setState(() {}),
                  onSettled: _settled,
                ),
              ),
            ),
          ],
        ),
        if (ending) Positioned.fill(child: _EndBanner(game: game)),
      ],
    );
  }
}

/// Moves left, score with its star bar, and each goal's progress.
class SweetHud extends StatelessWidget {
  final SweetGame game;
  final ValueListenable<int> shownScore;
  const SweetHud({super.key, required this.game, required this.shownScore});

  @override
  Widget build(BuildContext context) {
    final l = game.level;
    // One enamel plaque: moves, score + star bar, goal. No nested tinted pills.
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2A27),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x40D9D2C5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Semantics(
            label: '${game.movesLeft} moves left',
            excludeSemantics: true,
            child: SizedBox(
              width: 58,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    child: Text(
                      '${game.movesLeft}',
                      key: const ValueKey('sweet-moves'),
                      style: TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 30,
                        height: 1,
                        fontWeight: FontWeight.w900,
                        color: game.movesLeft <= 3
                            ? const Color(0xFFFF8A8A)
                            : const Color(0xFFF3EFE6),
                      ),
                    ),
                  ),
                  const FittedBox(
                    child: Text(
                      'MOVES',
                      style: TextStyle(
                        fontFamily: Fonts.body,
                        fontSize: 10,
                        letterSpacing: 0.6,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFD9D2C5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            width: 1,
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            color: const Color(0x33F3EFE6),
          ),
          Expanded(
            child: ValueListenableBuilder<int>(
              valueListenable: shownScore,
              builder: (context, score, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$score',
                      key: const ValueKey('sweet-score'),
                      style: const TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 22,
                        height: 1.1,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF3EFE6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _StarBar(score: score, stars: l.stars),
                  const SizedBox(height: 5),
                  Wrap(
                    alignment: WrapAlignment.start,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final goal in l.goals)
                        _GoalChip(game: game, goal: goal),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StarBar extends StatelessWidget {
  final int score;
  final List<int> stars;
  const _StarBar({required this.score, required this.stars});
  @override
  Widget build(BuildContext context) {
    final top = stars[2] * 1.05;
    return SizedBox(
      height: 14,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 4,
                height: 6,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: (score / top).clamp(0.0, 1.0),
                    backgroundColor: Colors.white24,
                    valueColor: const AlwaysStoppedAnimation(Color(0xFFFFD23F)),
                  ),
                ),
              ),
              for (final s in stars)
                Positioned(
                  left: (s / top * w - 7).clamp(0.0, w > 14 ? w - 14 : 0.0),
                  top: 0,
                  child: GameIcon(
                    GameIcons.star,
                    size: 14,
                    color: score >= s
                        ? const Color(0xFFFFD23F)
                        : Colors.white38,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _GoalChip extends StatelessWidget {
  final SweetGame game;
  final Goal goal;
  const _GoalChip({required this.game, required this.goal});

  @override
  Widget build(BuildContext context) {
    final left = game.remaining(goal);
    final done = left == 0;
    final Widget icon = switch (goal.kind) {
      GoalKind.collect => SweetIcon(Sweet(0, goal.colour), size: 20),
      GoalKind.score => const GameIcon(GameIcons.target, size: 16),
      GoalKind.jelly => Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: const Color(0xCCFF4FA3),
          border: Border.all(color: const Color(0xFFFFC2E2), width: 2),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      GoalKind.crates => Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: const Color(0xFFB87A40),
          border: Border.all(color: const Color(0xFF7A4A22), width: 2),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    };
    final what = switch (goal.kind) {
      GoalKind.collect => '${sweetNames[goal.colour]} sweets',
      GoalKind.score => 'points',
      GoalKind.jelly => 'jelly',
      GoalKind.crates => 'crates',
    };
    final text = goal.kind == GoalKind.score
        ? (done ? '${goal.target}' : '${game.score}/${goal.target}')
        : '$left';
    return Semantics(
      label: done ? 'Goal done: $what' : '$left $what to go',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: done ? const Color(0xFF245C38) : const Color(0xFF3A3632),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: done ? const Color(0xFF7CFF9B) : const Color(0x40D9D2C5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 4),
            done
                ? const GameIcon(
                    GameIcons.check,
                    size: 14,
                    color: Color(0xFF7CFF9B),
                  )
                : Text(
                    text,
                    style: const TextStyle(
                      fontFamily: Fonts.body,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class _EndBanner extends StatelessWidget {
  final SweetGame game;
  const _EndBanner({required this.game});
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Container(
        color: Colors.black.withValues(alpha: 0.45 * t.clamp(0, 1)),
        alignment: Alignment.center,
        child: Transform.scale(scale: 0.6 + 0.4 * t, child: child),
      ),
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        decoration: BoxDecoration(
          color: const Color(0xFF2C2A27),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFFFD23F), width: 3),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                game.won ? 'Level complete!' : 'Out of moves',
                style: const TextStyle(
                  fontFamily: Fonts.display,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 10),
            StarRow(stars: game.stars, size: 38),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${game.score} points',
                style: const TextStyle(
                  fontFamily: Fonts.body,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: Colors.white70,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
