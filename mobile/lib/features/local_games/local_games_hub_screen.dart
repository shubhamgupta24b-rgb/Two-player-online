import 'package:flutter/material.dart';

import '../../core/records/records.dart';
import '../../core/ui/app_ui.dart' show gameRoute;
import '../../core/ui/components.dart';
import '../guess_person/screens/guess_person_menu_screen.dart';
import '../raja_mantri/rmcs_screen.dart';
import 'archery/archery_game.dart';
import 'basketball/basketball_game.dart';
import 'bottle_smash/bottle_smash_game.dart';
import 'mini_golf/mini_golf_game.dart';
import 'shooting_gallery/shooting_gallery_game.dart';
import 'slingshot/slingshot_game.dart';
import 'memory/memory_game.dart';
import 'paint_fight/paint_fight_game.dart';
import 'turf_takeover/turf_takeover_game.dart';
import 'air_hockey/air_hockey_game.dart';
import 'connect_four/connect_four_game.dart';
import 'math_duel/math_duel_game.dart';
import 'ping_pong/ping_pong_game.dart';
import 'reaction_tap/reaction_tap_game.dart';
import 'tic_tac_toe/tic_tac_toe_game.dart';
import 'crazy_colours/crazy_colours_game.dart';
import 'crazy_colours_no_mercy/no_mercy_game.dart';
import 'mancala/mancala_game.dart';
import 'dominoes/dominoes_game.dart';
import 'code_breaker/code_breaker_game.dart';
import 'go_fish/go_fish_game.dart';
import 'battleship/battleship_game.dart';
import 'bingo/bingo_game.dart';
import 'checkers/checkers_game.dart';
import 'chess/chess_game.dart';
import 'tug_of_war/tug_of_war_game.dart';
import 'darts/darts_game.dart';
import 'hot_potato/hot_potato_game.dart';
import 'knife_hit/knife_hit_game.dart';
import 'cup_pong/cup_pong_game.dart';
import 'hungry_hippos/hungry_hippos_game.dart';
import 'penguin_push/penguin_push_game.dart';
import 'dots_boxes/dots_boxes_game.dart';
import 'fruit_merge/fruit_merge_game.dart';
import 'ludo/ludo_game.dart';
import 'snakes_ladders/snakes_ladders_game.dart';
import 'truth_dare/truth_dare_game.dart';
import 'charades/charades_game.dart';
import 'draw_guess/draw_guess_game.dart';
import 'find_spy/find_spy_game.dart';
import 'hand_cricket/hand_cricket_game.dart';
import 'heads_up/heads_up_game.dart';
import 'mafia/mafia_game.dart';
import 'most_likely/most_likely_game.dart';
import 'quiz_battle/quiz_battle_game.dart';
import 'undercover/undercover_game.dart';
import 'would_rather/would_rather_game.dart';
import 'rps/rps_game.dart';
import 'ring_sort/ring_sort_game.dart';
import 'nitro_knockout/nitro_knockout_game.dart';
import 'candy/candy_game.dart';
import 'carrom/carrom_game.dart';
import 'chicken_jump/chicken_jump_game.dart';
import 'eight_ball/eight_ball_game.dart';
import 'fruit_cut/fruit_cut_game.dart';
import 'solo/stickman_hook.dart';
import 'solo/ball_sort.dart';
import 'solo/block_drop.dart';
import 'solo/bubble_shooter.dart';
import 'solo/color_switch.dart';
import 'solo/sky_jumper.dart';
import 'solo/space_shooter.dart';
import 'solo/brick_breaker.dart';
import 'solo/brick_blast.dart';
import 'solo/dino_run.dart';
import 'solo/hangman.dart';
import 'solo/sliding_puzzle.dart';
import 'solo/sudoku.dart';
import 'solo/flappy_jump.dart';
import 'solo/game_2048.dart';
import 'solo/minesweeper.dart';
import 'solo/piano_tiles.dart';
import 'solo/simon_says.dart';
import 'solo/stack_tower.dart';
import 'solo/whack_mole.dart';
import 'solo/word_scramble.dart';
import 'shell/local_game_info.dart';
import 'shell/game_art.dart';
import 'shell/local_game_shell.dart';

final localGames = <LocalGameInfo>[
  crazyColoursInfo,
  crazyColoursNoMercyInfo,
  findSpyInfo,
  ludoInfo,
  mafiaInfo,
  undercoverInfo,
  charadesInfo, snakesLaddersInfo,
  drawGuessInfo, headsUpInfo, quizBattleInfo, handCricketInfo, basketballInfo,
  memoryInfo, paintFightInfo, turfTakeoverInfo,
  ticTacToeInfo, airHockeyInfo, pingPongInfo, reactionTapInfo, mathDuelInfo,
  connectFourInfo, dotsBoxesInfo,
  mostLikelyInfo, wouldRatherInfo, truthDareInfo, rpsInfo, fruitBattleInfo,
  bingoInfo, battleshipInfo, checkersInfo,
  goFishInfo, mancalaInfo, dominoesInfo, codeBreakerInfo,
  golfInfo,
  slingInfo,
  archeryInfo,
  galleryInfo,
  bottleInfo,
  chessInfo,
  tugOfWarInfo,
  dartsInfo,
  hotPotatoInfo,
  knifeHitInfo,
  cupPongInfo,
  hungryHipposInfo,
  penguinPushInfo,
  ringSortInfo,
  // Solo games (shown in their own section).
  fruitMergeInfo,
  game2048Info,
  flappyInfo,
  minesweeperInfo,
  brickBreakerInfo, brickBlastInfo,
  whackInfo, pianoInfo, wordScrambleInfo, stackInfo, simonInfo,
  fruitCutInfo, chickenJumpInfo, carromInfo, eightBallInfo, candyCrushInfo,
  nitroKartsInfo,
  ballSortInfo, slidingInfo, sudokuInfo, hangmanInfo, dinoInfo,
  blockDropInfo, bubbleInfo, skyInfo, spaceInfo, colorSwitchInfo,
  stickmanHookInfo,
];

/// The hub's games plus their team versions (e.g. Ludo 2 vs 2), for online rooms.
List<LocalGameInfo> get allLocalGames => [
  ...localGames,
  for (final g in localGames)
    if (g.teamVariant != null) g.teamVariant!,
];

/// Everything in the hub: the shell games plus Guess the Person and Raja Mantri.
int get totalGameCount => localGames.where((g) => !g.remoteOnly).length + 2;

/// A game in the list: one of the shell games, or Guess the Person / Raja Mantri.
class _Entry {
  final String id, title;
  final int minPlayers, maxPlayers;
  final Color color;
  final WidgetBuilder open;
  const _Entry({
    required this.id,
    required this.title,
    required this.minPlayers,
    required this.maxPlayers,
    required this.color,
    required this.open,
  });
  bool get solo => maxPlayers <= 1;
}

List<_Entry> _entries() {
  return [
    _Entry(
      id: 'guess_person',
      title: 'Guess the Person',
      minPlayers: 2,
      maxPlayers: 6,
      color: const Color(0xFFFFC93C),
      open: (_) => const GuessPersonMenuScreen(),
    ),
    _Entry(
      id: 'raja_mantri',
      title: 'Raja Mantri Chor Sipahi',
      minPlayers: 4,
      maxPlayers: 4,
      color: const Color(0xFF8A1C3A),
      open: (_) => const RmcsMenuScreen(),
    ),
    for (final g in localGames.where((g) => !g.remoteOnly))
      _Entry(
        id: g.id,
        title: g.title,
        minPlayers: g.solo ? 1 : g.minPlayers,
        maxPlayers: g.maxPlayers,
        color: g.color,
        open: (_) => LocalGameShell(game: g),
      ),
  ];
}

/// Games available for the selected local player mode.
class LocalGamesHubScreen extends StatefulWidget {
  /// The count selected on Home, or null for the full catalogue.
  /// When [playersMax] is set (the "5 or 6 Players" tile), the hub lists every
  /// game whose player range overlaps [[players], [playersMax]].
  final int? players;
  final int? playersMax;
  final bool teamOnly;

  const LocalGamesHubScreen(
      {super.key, this.players, this.playersMax, this.teamOnly = false})
    : assert(players == null || (players >= 1 && players <= 6)),
      assert(playersMax == null || (playersMax >= 1 && playersMax <= 6));
  @override
  State<LocalGamesHubScreen> createState() => _LocalGamesHubScreenState();
}

class _LocalGamesHubScreenState extends State<LocalGamesHubScreen> {
  final _entriesList = _entries();
  int? get players => widget.players;
  Set<String> favourites = {};
  List<String> recent = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final f = await Records.favourites(), r = await Records.recent();
    if (mounted) {
      setState(() {
        favourites = f;
        recent = r;
      });
    }
  }

  Future<void> _open(_Entry e) async {
    final game = localGames.where((g) => g.id == e.id).firstOrNull;
    // Games keep the dark look whatever theme the app uses.
    await Navigator.push(
      context,
      gameRoute(
        game == null
            ? e.open
            : (_) => LocalGameShell(
                game: game,
                initialPlayerCount: players,
                initialTeams: widget.teamOnly,
              ),
      ),
    );
    _load(); // a game may have just been played
  }

  Future<void> _toggleFavourite(_Entry e) async {
    haptic(HapticWeight.medium);
    final f = await Records.toggleFavourite(e.id);
    if (!mounted) return;
    setState(() => favourites = f);
    showToast(
      context,
      f.contains(e.id)
          ? '${e.title} added to favourites'
          : '${e.title} removed from favourites',
      tone: Tone.info,
      duration: const Duration(milliseconds: 1400),
    );
  }

  bool _matches(_Entry e) {
    if (widget.teamOnly &&
        !localGames.any((g) => g.id == e.id && g.teamVariant != null)) {
      return false;
    }
    if (widget.players == 1 && widget.playersMax == null) {
      // Only the 1-player route may show solo games.
      if (!e.solo) return false;
    } else if (players case final lo?) {
      // Multi-player routes never show solo games.
      final hi = widget.playersMax ?? lo;
      if (e.solo || e.maxPlayers < lo || e.minPlayers > hi) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final shown = _entriesList.where(_matches).toList();
    final bg = context.skin.bg;
    final ink = context.tk.light ? LightColors.ink : const Color(0xFFF3EFE6);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          widget.teamOnly
              ? 'Team play'
              : players == null
              ? 'All games'
              : (widget.playersMax != null && widget.playersMax != players)
                  ? '$players or ${widget.playersMax} player games'
                  : '$players player games',
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => showSettingsSheet(context),
            icon: const Icon(Icons.settings),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${shown.length} ${shown.length == 1 ? 'game' : 'games'}',
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            if (players == null && recent.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'RECENTLY PLAYED',
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 68,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final id in recent)
                      for (final e in shown.where((e) => e.id == id))
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _RecentTile(entry: e, onTap: () => _open(e)),
                        ),
                  ],
                ),
              ),
            ],
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('No games for this mode'))
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 1,
                          ),
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final e = shown[i];
                        return Material(
                          color: e.color,
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: InkWell(
                                  onTap: () => _open(e),
                                  onLongPress: () => _toggleFavourite(e),
                                  child: Column(
                                    children: [
                                      Expanded(
                                        child: LayoutBuilder(
                                          builder: (context, constraints) =>
                                              Center(
                                                child: GameThumb(
                                                  id: e.id,
                                                  color: e.color,
                                                  size: constraints
                                                      .biggest
                                                      .shortestSide,
                                                  radius: 10,
                                                ),
                                              ),
                                        ),
                                      ),
                                      Container(
                                        width: double.infinity,
                                        color: Colors.black.withValues(
                                          alpha: .35,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 8,
                                        ),
                                        child: Text(
                                          e.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 2,
                                right: 2,
                                child: Semantics(
                                  container: true,
                                  button: true,
                                  label: favourites.contains(e.id)
                                      ? 'Unstar ${e.title}'
                                      : 'Star ${e.title}',
                                  child: ExcludeSemantics(
                                    child: IconButton(
                                      tooltip: favourites.contains(e.id)
                                          ? 'Unstar ${e.title}'
                                          : 'Star ${e.title}',
                                      onPressed: () => _toggleFavourite(e),
                                      icon: Icon(
                                        favourites.contains(e.id)
                                            ? Icons.star
                                            : Icons.star_border,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A recently played game: its art, name and "Play again".
class _RecentTile extends StatelessWidget {
  final _Entry entry;
  final VoidCallback onTap;
  const _RecentTile({required this.entry, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Semantics(
      button: true,
      label: 'Play ${entry.title} again',
      excludeSemantics: true,
      child: Material(
        color: t.onLight ? Colors.white : Colors.white.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: Radii.rLg,
          side: BorderSide(
            color: t.onLight
                ? FlatPalette.stroke
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 196,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  GameThumb(
                    id: entry.id,
                    color: entry.color,
                    size: 52,
                    radius: 12,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: Fonts.display,
                            fontSize: 15,
                            color: t.onLight ? FlatPalette.ink : t.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            GameIcon(
                              GameIcons.play,
                              size: 12,
                              color: t.onLight ? FlatPalette.ink : t.accentInk,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Play again',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: Fonts.body,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: t.onLight ? FlatPalette.ink : t.accentInk,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
