import 'package:flutter/material.dart';
import '../../../core/ui/components.dart';
import '../../../core/ui/materials/materials.dart';
import 'tile_scenes.dart';

/// Each game's drawn icon (no emoji in game UI). Used by the intro header, How to play,
/// results, the hub tiles, rooms and records.
const gameIcons = <String, GameIcons>{
  'air_hockey': GameIcons.puck,
  'archery': GameIcons.target,
  'ball_sort': GameIcons.bottle,
  'bike_race': GameIcons.flag,
  'nitro_knockout': GameIcons.bomb,
  'candy_crush': GameIcons.star,
  'carrom': GameIcons.coin,
  'chicken_jump': GameIcons.bird,
  'eight_ball': GameIcons.ball,
  'fruit_cut': GameIcons.apple,
  'basketball_hoops': GameIcons.ball,
  'battleship': GameIcons.bomb,
  'bingo': GameIcons.star,
  'block_drop': GameIcons.stoneBlock,
  'bottle_smash': GameIcons.bottle,
  'brick_breaker': GameIcons.woodBlock,
  'brick_blast': GameIcons.stoneBlock,
  'bubble_shooter': GameIcons.drop,
  'charades': GameIcons.clapper,
  'checkers': GameIcons.crownKing,
  'chess': GameIcons.crown,
  'paper_territory': GameIcons.flag,
  'classic_snake': GameIcons.snake,
  'color_switch': GameIcons.paintBrush,
  'code_breaker': GameIcons.eye,
  'colour_clash': GameIcons.mysteryBox,
  'crazy_colours': GameIcons.mysteryBox,
  'crazy_colours_no_mercy': GameIcons.bomb,
  'connect_four': GameIcons.coin,
  'crush_it': GameIcons.hammer,
  'dino_run': GameIcons.cactus,
  'dominoes': GameIcons.stoneBlock,
  'dots_boxes': GameIcons.pencil,
  'draw_guess': GameIcons.paintBrush,
  'find_spy': GameIcons.eye,
  'flappy_jump': GameIcons.bird,
  'fruit_duel': GameIcons.watermelon,
  'fruit_merge': GameIcons.pineapple,
  'fruit_merge_battle': GameIcons.strawberry,
  'game_2048': GameIcons.stoneBlock,
  'go_fish': GameIcons.drop,
  'guess_person': GameIcons.magnifier,
  'guess_who': GameIcons.magnifier,
  'hand_cricket': GameIcons.bat,
  'hangman': GameIcons.pencil,
  'heads_up': GameIcons.speech,
  'hill_climb': GameIcons.flag,
  'ludo': GameIcons.dice5,
  'mancala': GameIcons.coin,
  'mafia': GameIcons.moon,
  'math_duel': GameIcons.plus,
  'memory': GameIcons.cherry,
  'minesweeper': GameIcons.mine,
  'mini_golf': GameIcons.flag,
  'most_likely': GameIcons.people,
  'paint_fight': GameIcons.paintBrush,
  'penalty': GameIcons.football,
  'piano_tiles': GameIcons.sound,
  'ping_pong': GameIcons.mallet,
  'quiz_battle': GameIcons.lightbulb,
  'raja_mantri': GameIcons.crown,
  'reaction_tap': GameIcons.bolt,
  'ring_sort': GameIcons.target,
  'rock_paper_scissors': GameIcons.rock,
  'shooting_gallery': GameIcons.duck,
  'simon_says': GameIcons.sound,
  'sky_jumper': GameIcons.arrowUp,
  'sliding_puzzle': GameIcons.woodBlock,
  'slingshot': GameIcons.pig,
  'snake_duel': GameIcons.snake,
  'snakes_ladders': GameIcons.ladder,
  'space_shooter': GameIcons.ufo,
  'stack_tower': GameIcons.woodBlock,
  'stickman_hook': GameIcons.arrowUp,
  'sudoku': GameIcons.pencil,
  'tic_tac_toe': GameIcons.cross,
  'tug_of_war': GameIcons.flag,
  'darts': GameIcons.target,
  'hot_potato': GameIcons.bomb,
  'knife_hit': GameIcons.woodBlock,
  'cup_pong': GameIcons.ball,
  'hungry_hippos': GameIcons.drop,
  'penguin_push': GameIcons.bird,
  'truth_dare': GameIcons.bottle,
  'undercover': GameIcons.mask,
  'whack_mole': GameIcons.mole,
  'word_scramble': GameIcons.scroll,
  'would_rather': GameIcons.help,
};

/// The icon for a game id (team versions use their base game's icon).
GameIcons gameIconFor(String id) {
  if (gameIcons[id] case final i?) return i;
  for (final e in gameIcons.entries) {
    if (id.startsWith(e.key)) return e.value;
  }
  return GameIcons.star;
}

/// The surface a game is played on, used as its art background.
enum ArtGround {
  felt,
  wood,
  paper,
  day,
  sunset,
  night,
  grass,
  court,
  ice,
  water,
  track
}

const _grounds = <String, ArtGround>{
  'colour_clash': ArtGround.felt,
  'code_breaker': ArtGround.felt,
  'crazy_colours': ArtGround.felt,
  'dominoes': ArtGround.wood,
  'go_fish': ArtGround.felt,
  'crazy_colours_no_mercy': ArtGround.night,
  'memory': ArtGround.felt,
  'bingo': ArtGround.felt,
  'raja_mantri': ArtGround.felt,
  'guess_person': ArtGround.felt,
  'guess_who': ArtGround.felt,
  'fruit_duel': ArtGround.felt,
  'fruit_merge': ArtGround.wood,
  'fruit_merge_battle': ArtGround.wood,
  'ludo': ArtGround.wood,
  'snakes_ladders': ArtGround.wood,
  'mancala': ArtGround.wood,
  'checkers': ArtGround.wood,
  'chess': ArtGround.wood,
  'tug_of_war': ArtGround.grass,
  'darts': ArtGround.night,
  'hot_potato': ArtGround.sunset,
  'knife_hit': ArtGround.wood,
  'cup_pong': ArtGround.court,
  'hungry_hippos': ArtGround.water,
  'penguin_push': ArtGround.ice,
  'connect_four': ArtGround.wood,
  'dots_boxes': ArtGround.paper,
  'tic_tac_toe': ArtGround.paper,
  'sudoku': ArtGround.paper,
  'sliding_puzzle': ArtGround.wood,
  'game_2048': ArtGround.wood,
  'hangman': ArtGround.paper,
  'word_scramble': ArtGround.paper,
  'ball_sort': ArtGround.wood,
  'bike_race': ArtGround.grass,
  'candy_crush': ArtGround.felt,
  'carrom': ArtGround.wood,
  'chicken_jump': ArtGround.day,
  'eight_ball': ArtGround.felt,
  'fruit_cut': ArtGround.sunset,
  'ring_sort': ArtGround.wood,
  'charades': ArtGround.paper,
  'draw_guess': ArtGround.paper,
  'heads_up': ArtGround.paper,
  'quiz_battle': ArtGround.paper,
  'most_likely': ArtGround.paper,
  'would_rather': ArtGround.paper,
  'truth_dare': ArtGround.felt,
  'math_duel': ArtGround.paper,
  'rock_paper_scissors': ArtGround.paper,
  'find_spy': ArtGround.night,
  'undercover': ArtGround.night,
  'mafia': ArtGround.night,
  'archery': ArtGround.day,
  'slingshot': ArtGround.day,
  'flappy_jump': ArtGround.day,
  'sky_jumper': ArtGround.day,
  'bottle_smash': ArtGround.sunset,
  'shooting_gallery': ArtGround.sunset,
  'dino_run': ArtGround.day,
  'hill_climb': ArtGround.day,
  'stack_tower': ArtGround.day,
  'space_shooter': ArtGround.night,
  'stickman_hook': ArtGround.night,
  'simon_says': ArtGround.night,
  'piano_tiles': ArtGround.night,
  'reaction_tap': ArtGround.night,
  'color_switch': ArtGround.night,
  'bubble_shooter': ArtGround.night,
  'brick_breaker': ArtGround.night,
  'brick_blast': ArtGround.night,
  'block_drop': ArtGround.night,
  'classic_snake': ArtGround.grass,
  'snake_duel': ArtGround.grass,
  'penalty': ArtGround.grass,
  'mini_golf': ArtGround.grass,
  'hand_cricket': ArtGround.grass,
  'whack_mole': ArtGround.grass,
  'minesweeper': ArtGround.grass,
  'crush_it': ArtGround.court,
  'ping_pong': ArtGround.court,
  'basketball_hoops': ArtGround.court,
  'paint_fight': ArtGround.court,
  'paper_territory': ArtGround.paper,
  'air_hockey': ArtGround.ice,
  'battleship': ArtGround.water,
};

ArtGround groundFor(String id) {
  if (_grounds[id] case final g?) return g;
  for (final e in _grounds.entries) {
    if (id.startsWith(e.key)) return e.value;
  }
  return ArtGround.night;
}

/// A painted scene for a game's header. Games register theirs in [gameScenes] as they are
/// redesigned; the rest get [GameArtPainter]: their ground, a glow in the game colour and
/// their icon.
typedef ScenePainterBuilder = CustomPainter Function(Color color);
final gameScenes = <String, ScenePainterBuilder>{};

/// A game's small picture (hub tiles, rooms, records, intro): the surface it's played on,
/// a soft glow in the game colour and its drawn icon, simple but different per game.
class GameArtPainter extends CustomPainter {
  final String id;
  final Color color;
  final double iconScale;
  const GameArtPainter(this.id, this.color, {this.iconScale = 0.5});

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.save();
    canvas.clipRect(r);
    final ground = groundFor(id);
    switch (ground) {
      case ArtGround.felt:
        const FeltPainter(rim: false, radius: 0).paint(canvas, size);
      case ArtGround.wood:
        const WoodPainter(radius: 0).paint(canvas, size);
      case ArtGround.paper:
        const FeltPainter(rim: false, radius: 0).paint(canvas, size);
      case ArtGround.day:
        SkyPainter(hills: true, horizon: 0.74, sun: id != 'stack_tower')
            .paint(canvas, size);
      case ArtGround.sunset:
        const SkyPainter(time: SkyTime.sunset, hills: true, horizon: 0.74)
            .paint(canvas, size);
      case ArtGround.night:
        _night(canvas, size);
      case ArtGround.grass:
        const GrassPainter(stripes: 6).paint(canvas, size);
      case ArtGround.court:
        const CourtPainter(planks: 7).paint(canvas, size);
      case ArtGround.ice:
        _ice(canvas, size);
      case ArtGround.water:
        const WaterPainter(radius: 0).paint(canvas, size);
      case ArtGround.track:
        const SkyPainter(time: SkyTime.sunset, horizon: 0.55, clouds: false)
            .paint(canvas, size);
        canvas.save();
        canvas.clipPath(Path()
          ..moveTo(size.width * 0.2, size.height * 0.6)
          ..lineTo(size.width * 0.8, size.height * 0.6)
          ..lineTo(size.width * 1.15, size.height)
          ..lineTo(-size.width * 0.15, size.height)
          ..close());
        const AsphaltPainter().paint(canvas, size);
        canvas.restore();
    }
    final c = size.center(Offset.zero);
    // Most games draw a little scene of their gameplay; the rest show their icon.
    if (paintTileScene(canvas, size, id, color)) {
      canvas.restore();
      return;
    }
    final s = size.shortestSide * iconScale;
    if (ground == ArtGround.paper) {
      // A paper card, slightly turned, with the icon on it.
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-0.12);
      final card = Rect.fromCenter(
          center: Offset.zero, width: s * 1.25, height: s * 1.6);
      canvas.translate(
          card.left, card.top); // the paper painter draws at the origin
      PaperCardPainter(radius: s * 0.14, tint: color).paint(canvas, card.size);
      canvas.restore();
      paintIcon(canvas, gameIconFor(id),
          Rect.fromCenter(center: c, width: s * 0.85, height: s * 0.85),
          color: fillFor(color));
    } else if (id == 'crazy_colours' || id == 'crazy_colours_no_mercy') {
      _crazyFan(canvas, c, s, mercy: id == 'crazy_colours_no_mercy');
    } else if (id.startsWith('colour_clash')) {
      _cardFan(canvas, c, s);
    } else {
      paintIcon(canvas, gameIconFor(id),
          Rect.fromCenter(center: c, width: s, height: s),
          color: Colors.white);
    }
    canvas.restore();
  }

  /// Colour Clash: two of its cards fanned out (blue behind, red in front), like a hand.
  void _cardFan(Canvas canvas, Offset c, double s) {
    final w = s * 0.74, h = s * 1.08;
    void card(Offset at, double turn, Color fill) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(turn);
      final outer = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          Radius.circular(w * 0.14));
      canvas.drawRRect(outer.shift(Offset(0, s * 0.04)),
          Paint()..color = Colors.black.withValues(alpha: 0.3));
      canvas.drawRRect(outer, Paint()..color = Colors.white);
      canvas.drawRRect(outer.deflate(w * 0.08), Paint()..color = fill);
      canvas.save();
      canvas.rotate(-0.55);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset.zero, width: w * 0.62, height: h * 0.62),
          Paint()..color = Colors.white);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset.zero, width: w * 0.34, height: h * 0.36),
          Paint()..color = fill);
      canvas.restore();
      canvas.restore();
    }

    card(c + Offset(-w * 0.32, s * 0.02), -0.28, const Color(0xFF1E7BE0));
    card(c + Offset(w * 0.30, s * 0.04), 0.2, const Color(0xFFE53935));
  }

  /// Crazy Colours hub icon: four classic cards fanned (blue reverse, green
  /// skip, red 7, black +4) with a tilted white oval — never a trademark wordmark.
  void _crazyFan(Canvas canvas, Offset c, double s, {bool mercy = false}) {
    final w = s * 0.48, h = s * 0.70;
    void glyph(String t, Offset at, double size, Color col) {
      final tp = TextPainter(
          text: TextSpan(
              text: t,
              style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontWeight: FontWeight.w900,
                  fontSize: size,
                  color: col,
                  height: 1)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }

    void skip(Offset at, double size, Color col) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.14
        ..strokeCap = StrokeCap.round
        ..color = col;
      canvas.drawCircle(at, size * 0.34, p);
      canvas.drawLine(at + Offset(-size * 0.26, size * 0.26),
          at + Offset(size * 0.26, -size * 0.26), p);
    }

    void reverse(Offset at, double size, Color col) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.11
        ..strokeCap = StrokeCap.round
        ..color = col;
      canvas.drawArc(Rect.fromCircle(center: at, radius: size * 0.28), 0.8,
          1.8, false, p);
      canvas.drawArc(Rect.fromCircle(center: at, radius: size * 0.28), 3.9,
          1.8, false, p);
    }

    void pips(Offset at, double size) {
      const cols = [
        Color(0xFFE5261F),
        Color(0xFFFFCC00),
        Color(0xFF2BA84A),
        Color(0xFF0B6FCB)
      ];
      final rect = Rect.fromCircle(center: at, radius: size);
      for (var i = 0; i < 4; i++) {
        canvas.drawArc(rect, -1.5708 + i * 1.5708, 1.5708, true,
            Paint()..color = cols[i]);
      }
    }

    void card(Offset at, double turn, Color fill, String kind) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(turn);
      final outer = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          Radius.circular(w * 0.12));
      canvas.drawRRect(outer.shift(Offset(0, s * 0.03)),
          Paint()..color = Colors.black.withValues(alpha: 0.35));
      canvas.drawRRect(outer, Paint()..color = fill);
      canvas.drawRRect(
          outer.deflate(w * 0.06),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.04
            ..color = const Color(0xFFF3EFE6));
      canvas.save();
      canvas.rotate(-0.55);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset.zero, width: w * 0.82, height: h * 0.54),
          Paint()..color = const Color(0xFFF8F4EC));
      canvas.restore();
      final ink = fill.computeLuminance() < 0.2
          ? const Color(0xFF1A1918)
          : fill;
      switch (kind) {
        case '7':
          glyph('7', Offset.zero, w * 0.48, ink);
        case '+4':
          pips(Offset(0, -h * 0.08), w * 0.16);
          glyph('+4', Offset(0, h * 0.16), w * 0.32, ink);
        case 'skip':
          skip(Offset.zero, w * 0.42, ink);
        default:
          reverse(Offset.zero, w * 0.42, ink);
      }
      canvas.restore();
    }

    const blue = Color(0xFF0B6FCB);
    const green = Color(0xFF2BA84A);
    const red = Color(0xFFE5261F);
    const wild = Color(0xFF1A1918);
    card(c + Offset(-w * 0.62, s * 0.05), -0.40, blue, 'rev');
    card(c + Offset(-w * 0.16, s * 0.01), -0.14, green, 'skip');
    card(c + Offset(w * 0.22, s * 0.00), 0.12, red, '7');
    card(c + Offset(w * 0.62, s * 0.04), 0.36, wild, '+4');
    if (mercy) {
      // A thin gold rim so the No Mercy tile reads as the spicier cousin.
      canvas.drawCircle(
          c + Offset(0, s * 0.36),
          s * 0.05,
          Paint()..color = const Color(0xFFFFD23F));
    }
  }

  void _night(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(color, NeonPalette.bgBottom, 0.55)!,
                NeonPalette.bgBottom
              ]).createShader(r));
    SkyPainter.drawStars(canvas, size);
  }

  void _ice(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFE9F4FB), Color(0xFFBFDDEE)]).createShader(r));
    final line = Paint()
      ..color = const Color(0x66E5383B)
      ..strokeWidth = 3;
    canvas.drawLine(
        Offset(0, size.height / 2), Offset(size.width, size.height / 2), line);
    canvas.drawCircle(
        Offset(size.width / 2, size.height / 2),
        size.shortestSide * 0.3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x552E8BFF));
  }

  @override
  bool shouldRepaint(GameArtPainter old) =>
      old.id != id || old.color != color || old.iconScale != iconScale;
}

/// A game's art: its registered scene, or [GameArtPainter], fading into the night
/// background at the bottom when [fade] is on. Used by the intro header and How to play.
class GameArt extends StatelessWidget {
  final String id;
  final Color color;
  final bool fade;
  const GameArt(
      {super.key, required this.id, required this.color, this.fade = true});

  @override
  Widget build(BuildContext context) {
    final scene = gameScenes[id];
    return ExcludeSemantics(
      child: Stack(fit: StackFit.expand, children: [
        CustomPaint(
            painter: scene?.call(color) ??
                GameArtPainter(id, color, iconScale: 0.46)),
        if (fade)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.5, 1],
                  colors: [Color(0x000B0E2E), NeonPalette.bg]),
            ),
          ),
      ]),
    );
  }
}

/// "2–4 players", "2 players" or SOLO.
String playersLabel(int min, int max) =>
    max <= 1 ? 'SOLO' : (max > min ? '$min–$max players' : '$max players');

/// A game in a grid (spec 4.4, Hub mockup): drawn art, name in Lilita, a player-count chip
/// and an optional star. Pressing sinks it; long-press also stars it.
class GameTile extends StatefulWidget {
  final String id, title;
  final Color color;
  final int minPlayers, maxPlayers;
  final bool? favourite; // null: no star button
  final VoidCallback onTap;
  final VoidCallback? onStar;
  final bool selected;
  const GameTile(
      {super.key,
      required this.id,
      required this.title,
      required this.color,
      required this.minPlayers,
      required this.maxPlayers,
      required this.onTap,
      this.favourite,
      this.onStar,
      this.selected = false});

  @override
  State<GameTile> createState() => _GameTileState();
}

class _GameTileState extends State<GameTile> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final solo = w.maxPlayers <= 1;
    final flat = context.tk.flat;
    final tile = Semantics(
      button: true,
      selected: w.selected,
      label:
          '${w.title}, ${solo ? 'solo' : playersLabel(w.minPlayers, w.maxPlayers)}${w.favourite == true ? ', favourite' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: () {
          haptic(HapticWeight.selection);
          w.onTap();
        },
        onLongPress: w.onStar,
        child: AnimatedScale(
          scale: _down ? Skin.pressScale : 1,
          duration: Motion.of(context, Motion.fast),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            decoration: Skin.tile(selected: w.selected, pressed: _down),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Skin.rTile - 6),
                        child:
                            CustomPaint(painter: GameArtPainter(w.id, w.color)),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ShrinkText(w.title,
                              style: TextStyle(
                                  fontFamily: Fonts.display,
                                  fontSize: 17,
                                  height: 1.15,
                                  color:
                                      flat ? FlatPalette.ink : Colors.white)),
                          const SizedBox(height: 4),
                          PlayersChip(min: w.minPlayers, max: w.maxPlayers),
                        ]),
                  ),
                ]),
          ),
        ),
      ),
    );
    if (w.favourite == null) return tile;
    return Stack(children: [
      Positioned.fill(child: tile),
      Positioned(
        top: 0,
        right: 0,
        child: Semantics(
          button: true,
          label: w.favourite! ? 'Unstar ${w.title}' : 'Star ${w.title}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: w.onStar,
            child: SizedBox(
              width: kTouchTarget,
              height: kTouchTarget,
              child: Center(
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: Skin.round(dark: true),
                  child: w.favourite!
                      ? const GameIcon(GameIcons.star,
                          size: 16, color: Brand.gold)
                      // Not a favourite: the same star, greyed out.
                      : ColorFiltered(
                          colorFilter: ColorFilter.mode(
                              Colors.white.withValues(alpha: 0.45),
                              BlendMode.srcIn),
                          child: const GameIcon(GameIcons.star, size: 16)),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// One line of text that steps its font down (to [minSize]) to fit before it ellipsizes,
/// so long game names on narrow tiles ("Snakes & Ladders" at 320 px) stay readable.
class ShrinkText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double minSize;
  const ShrinkText(this.text,
      {super.key, required this.style, this.minSize = 13});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        var size = style.fontSize!;
        while (size > minSize) {
          final tp = TextPainter(
              text: TextSpan(text: text, style: style.copyWith(fontSize: size)),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: 1)
            ..layout();
          final fits = tp.width <= box.maxWidth;
          tp.dispose();
          if (fits) break;
          size -= 1;
        }
        return Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(fontSize: size));
      });
}

/// The small "2–4 players" / SOLO chip on tiles.
class PlayersChip extends StatelessWidget {
  final int min, max;
  const PlayersChip({super.key, required this.min, required this.max});

  @override
  Widget build(BuildContext context) {
    final solo = max <= 1;
    final flat = context.tk.flat;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
          color: solo
              ? Brand.gold.withValues(alpha: flat ? 0.45 : 0.22)
              : (flat
                  ? FlatPalette.option
                  : Colors.white.withValues(alpha: 0.12)),
          borderRadius: BorderRadius.circular(8)),
      child: Text(playersLabel(min, max),
          style: TextStyle(
              fontFamily: Fonts.body,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: flat
                  ? FlatPalette.ink
                  : (solo ? const Color(0xFFFFE08A) : Colors.white))),
    );
  }
}

/// A square of a game's art, e.g. for list rows and the lobby's next-game card.
class GameThumb extends StatelessWidget {
  final String id;
  final Color color;
  final double size;
  final double radius;
  const GameThumb(
      {super.key,
      required this.id,
      required this.color,
      this.size = 52,
      this.radius = 14});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
              width: size,
              height: size,
              child: CustomPaint(
                  painter: GameArtPainter(id, color, iconScale: 0.62))),
        ),
      );
}
