import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'tokens.dart' show Motion;

/// Shared palette and flat surfaces for the app and game screens.
abstract final class Skin {
  static const name = 'RivalRoom Clay';
  static const display = 'Fredoka';
  static const body = 'Nunito';

  // Palette. White and muted text pass 4.5:1 on every background and raised surface;
  // player colours stand out 3:1 from bg (test/design_tokens_test.dart).
  static const bgTop = Color(0xFF242220);
  static const bg = Color(0xFF1C1B19);
  static const bgBottom = Color(0xFF181715);
  static const clay = Color(0xFF383531); // default raised surface
  static const clayHigh = Color(0xFF433F3A); // raised a level (rows on a panel)
  static const clayDeep = Color(0xFF2C2A27); // sunken wells, disabled
  static const sheetColor = Color(0xFF2F2C28);
  static const card = Color(0xFF383531);
  static const cardRaised = Color(0xFF433F3A);
  static const shadow = Color(0xFF0C0B0A); // shadow ink
  static const accent =
      Color(0xFFFFD23F); // candy yellow: primary buttons, highlights
  static const accentDeep = Color(0xFFD69200);
  static const onAccent = Color(0xFF2A1A08);
  static const accentLine = Color(0xFFFFE07A);
  static const hero = Color(
      0xFFAE206C); // raspberry hero panels, card backs (white text 4.5:1 even on the lit corner)
  static const heroDeep = Color(0xFF7E1250);
  static const mint = Color(0xFF2FD39A);
  static const sky = Color(0xFF3FB7F5);
  static const coral = Color(0xFFFF7461);
  static const textMuted = Color(0xFFF3EFE6);
  static const label = Color(0xFFD9D2C5);
  static const overlay = Color(0xE0181715);
  static const stroke = Color(0x38FFFFFF);
  static const strokeStrong = Color(0x5CFFFFFF);
  static const danger = Color(0xFFFF5C6C);

  // Shape.
  static const double rPanel = 26,
      rButton = 24,
      rChip = 18,
      rTile = 26,
      rBoard = 30;

  /// Pressed things squash a little.
  static const double pressScale = 0.95;

  static const confetti = [
    accent,
    Color(0xFFFF5FA8),
    Colors.white,
    Color(0xFF2FD39A),
    Color(0xFF3FB7F5),
    Color(0xFFFF7461),
    Color(0xFFB794FF)
  ];

  /// A raised clay panel (cards, rows, list items). [tint] colours it, [ring] outlines it
  /// (selected / active), [depth] 0..1 is how puffy it is.
  /// The static helpers are the dark look; widgets that follow the player's theme use
  /// `context.skin` (a [SkinSet]) instead.
  static Decoration surface(
          {Color? tint,
          double? radius,
          Color? ring,
          bool pressed = false,
          double depth = 1,
          bool sunken = false}) =>
      SkinSet.dark.surface(
          tint: tint,
          radius: radius,
          ring: ring,
          pressed: pressed,
          depth: depth,
          sunken: sunken);

  /// The big hero panel (Home's "Ready to play?", the room code card).
  static Decoration heroPanel({double? radius}) =>
      SkinSet.dark.heroPanel(radius: radius);

  /// The primary call to action (gold button).
  static Decoration primary(
          {bool enabled = true,
          bool pressed = false,
          Color? color,
          double? radius}) =>
      SkinSet.dark.primary(
          enabled: enabled, pressed: pressed, color: color, radius: radius);

  static Color primaryInk({bool enabled = true, Color? color}) =>
      SkinSet.dark.primaryInk(enabled: enabled, color: color);

  /// Secondary buttons.
  static Decoration secondary(SkinButton kind,
          {bool pressed = false, double? radius, bool enabled = true}) =>
      SkinSet.dark.secondary(kind,
          pressed: pressed, radius: radius, enabled: enabled);

  static Color secondaryInk(SkinButton kind, {bool enabled = true}) =>
      SkinSet.dark.secondaryInk(kind, enabled: enabled);

  /// The round icon buttons of top bars (pause, back, settings).
  static Decoration round({bool dark = false, bool pressed = false}) =>
      SkinSet.dark.round(dark: dark, pressed: pressed);

  /// Filter / choice chips.
  static Decoration chip(
          {required bool selected, bool outline = false, Color? color}) =>
      SkinSet.dark.chip(selected: selected, outline: outline, color: color);

  static Color chipInk({required bool selected, Color? color}) =>
      SkinSet.dark.chipInk(selected: selected, color: color);

  /// A game tile in a grid.
  static Decoration tile({bool selected = false, bool pressed = false}) =>
      SkinSet.dark.tile(selected: selected, pressed: pressed);

  /// Bottom sheets (top corners only) and dialogs.
  static Decoration sheet() => SkinSet.dark.sheet();
  static Decoration dialog() => SkinSet.dark.dialog();

  /// A small pill of info sitting on a scene (score pills, overlay chips).
  static Decoration pill({Color? color, bool glow = false}) =>
      SkinSet.dark.pill(color: color, glow: glow);

  /// Text field fill and focus ring.
  static const fieldFill = Color(0xFF2C2A27);
  static const fieldFocus = accent;

  /// Every page's background.
  static Widget background({required Widget child, Color? color}) =>
      _ClayWorld(color: color, child: child);

  /// Page transitions: rise up with a soft squash.
  static const pageTransitions = PageTransitionsTheme(builders: {
    TargetPlatform.android: _ClayPageTransition(),
    TargetPlatform.iOS: _ClayPageTransition(),
    TargetPlatform.windows: _ClayPageTransition(),
    TargetPlatform.linux: _ClayPageTransition(),
    TargetPlatform.macOS: _ClayPageTransition(),
  });

  static double _lum(Color c) => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
}

enum SkinButton { soft, ghost, outline, danger }

/// One full set of surfaces for the app chrome: [dark] (the original look, used by the
/// static [Skin] helpers and every game) and [light] (the clean white look the player can
/// pick in Settings). Widgets read the one in effect with `context.skin`.
@immutable
class SkinSet {
  final bool isLight;
  final Color bg; // page background
  final Color clay; // default raised surface
  final Color clayHigh; // raised a level (rows on a panel)
  final Color clayDeep; // sunken wells, disabled
  final Color sheetColor;
  final Color card;
  final Color ink; // text and icons on these surfaces
  final Color inkMuted;
  final Color fieldFill;
  final Color? outline; // hairline around raised surfaces (light look only)
  final bool lift; // a soft drop shadow under raised surfaces (light look only)

  const SkinSet._({
    required this.isLight,
    required this.bg,
    required this.clay,
    required this.clayHigh,
    required this.clayDeep,
    required this.sheetColor,
    required this.card,
    required this.ink,
    required this.inkMuted,
    required this.fieldFill,
    this.outline,
    this.lift = false,
  });

  static const dark = SkinSet._(
    isLight: false,
    bg: Skin.bg,
    clay: Skin.clay,
    clayHigh: Skin.clayHigh,
    clayDeep: Skin.clayDeep,
    sheetColor: Skin.sheetColor,
    card: Skin.card,
    ink: Colors.white,
    inkMuted: Skin.textMuted,
    fieldFill: Skin.fieldFill,
  );

  static const light = SkinSet._(
    isLight: true,
    bg: LightColors.bg,
    clay: LightColors.surface,
    clayHigh: LightColors.surfaceHigh,
    clayDeep: LightColors.surfaceDeep,
    sheetColor: LightColors.surface,
    card: LightColors.surface,
    ink: LightColors.ink,
    inkMuted: LightColors.inkMuted,
    fieldFill: LightColors.surfaceDeep,
    outline: LightColors.hairline,
    lift: true,
  );

  /// The selection ring colour (gold reads poorly on white, so light uses the deep gold).
  Color get selectRing => isLight ? Skin.accentDeep : Skin.accent;

  Decoration surface(
          {Color? tint,
          double? radius,
          Color? ring,
          bool pressed = false,
          double depth = 1,
          bool sunken = false}) =>
      ClayDecoration(
        color: sunken
            ? clayDeep
            : (tint == null ? clay : Color.lerp(clay, tint, isLight ? 0.16 : 0.42)!),
        radius: radius ?? Skin.rPanel,
        ring: ring,
        // Light wells stay flat (the pressed shade turns them muddy grey on white).
        pressed: pressed || (sunken && !isLight),
        depth: sunken ? 0 : depth,
        outline: sunken ? null : outline,
        lift: lift && !sunken,
      );

  Decoration heroPanel({double? radius}) =>
      ClayDecoration(color: Skin.hero, radius: radius ?? Skin.rBoard, gloss: true, lift: lift);

  Decoration primary(
          {bool enabled = true,
          bool pressed = false,
          Color? color,
          double? radius}) =>
      enabled
          ? ClayDecoration(
              color: color ?? Skin.accent,
              radius: radius ?? Skin.rButton,
              pressed: pressed,
              gloss: true,
              outline: isLight ? LightColors.hairline : null)
          : ClayDecoration(
              color: clayDeep,
              radius: radius ?? Skin.rButton,
              pressed: !isLight,
              depth: 0);

  Color primaryInk({bool enabled = true, Color? color}) => !enabled
      ? ink.withValues(alpha: 0.5)
      : (color == null
          ? Skin.onAccent
          : (Skin._lum(color) > 0.45 ? Skin.onAccent : Colors.white));

  Decoration secondary(SkinButton kind,
      {bool pressed = false, double? radius, bool enabled = true}) {
    final r = radius ?? Skin.rButton;
    if (!enabled) {
      return ClayDecoration(
          color: clayDeep, radius: r, pressed: !isLight, depth: 0);
    }
    return switch (kind) {
      SkinButton.soft => ClayDecoration(
          color: clayHigh,
          radius: r,
          pressed: pressed,
          depth: 0.8,
          outline: outline),
      SkinButton.ghost => ClayDecoration(
          color: clay, radius: r, pressed: pressed, depth: 0.6, outline: outline),
      SkinButton.outline => ClayDecoration(
          color: clay,
          radius: r,
          pressed: pressed,
          depth: 0.7,
          ring: isLight
              ? LightColors.ink.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.55)),
      SkinButton.danger => ClayDecoration(
          color: isLight ? LightColors.danger : Skin.danger,
          radius: r,
          pressed: pressed,
          depth: 0.8),
    };
  }

  Color secondaryInk(SkinButton kind, {bool enabled = true}) {
    if (!isLight) {
      return !enabled ? Colors.white.withValues(alpha: 0.5) : Colors.white;
    }
    if (!enabled) return ink.withValues(alpha: 0.5);
    return kind == SkinButton.danger ? Colors.white : ink;
  }

  Decoration round({bool dark = false, bool pressed = false}) =>
      ClayDecoration(
          color: dark ? const Color(0xCC1C1B19) : clayHigh,
          radius: 999,
          pressed: pressed,
          depth: 0.7,
          gloss: !dark,
          outline: dark ? null : outline);

  Decoration chip(
          {required bool selected, bool outline = false, Color? color}) =>
      selected
          ? ClayDecoration(
              color: color ?? Skin.accent,
              radius: Skin.rChip,
              depth: 0.55,
              gloss: true)
          : ClayDecoration(
              color: outline ? clayDeep : clayHigh,
              radius: Skin.rChip,
              depth: outline ? 0 : 0.45,
              pressed: outline,
              outline: outline ? null : this.outline);

  Color chipInk({required bool selected, Color? color}) => selected
      ? (color == null || Skin._lum(color) > 0.45 ? Skin.onAccent : Colors.white)
      : ink;

  Decoration tile({bool selected = false, bool pressed = false}) =>
      ClayDecoration(
          color: isLight ? clay : clayHigh,
          radius: Skin.rTile,
          pressed: pressed,
          ring: selected ? selectRing : null,
          ringWidth: 3,
          outline: outline,
          lift: lift);

  Decoration sheet() => ClayDecoration(
      color: sheetColor, radius: 32, topOnly: true, depth: 0.6);
  Decoration dialog() =>
      ClayDecoration(color: card, radius: 30, gloss: true, lift: lift);

  Decoration pill({Color? color, bool glow = false}) => ClayDecoration(
      color: color ?? clay,
      radius: 999,
      depth: 0.5,
      gloss: glow,
      outline: color == null ? outline : null);

  /// A page background in this look.
  Widget background({required Widget child, Color? color}) => isLight
      ? ColoredBox(color: Color.lerp(bg, color ?? bg, 0.06)!, child: child)
      : _ClayWorld(color: color, child: child);
}

/// Raw colours of the light ("white") look. Ink and muted text pass 4.5:1 on every one of
/// these surfaces (test/theme_mode_test.dart).
abstract final class LightColors {
  static const bg = Color(0xFFF7F7F5); // near-white page
  static const surface = Colors.white; // cards, sheets, dialogs
  static const surfaceHigh = Color(0xFFF1F0ED); // rows and chips on a card
  static const surfaceDeep = Color(0xFFE9E7E3); // wells, text fields, disabled
  static const ink = Color(0xFF1C1B19); // body text
  static const inkMuted = Color(0xFF4F4B45); // secondary text
  static const label = Color(0xFF5E5951); // small caps labels
  static const hairline = Color(0x1F000000); // outline of raised surfaces
  static const stroke = Color(0x24000000);
  static const strokeStrong = Color(0x40000000);
  static const accentInk = Color(0xFF8A5A00); // gold as text or icon on white
  static const danger = Color(0xFFD12B3E);
  static const success = Color(0xFF15703D);
}

/// Claymorphism: soft drop shadow + contact shadow, a lit gradient body, an inner
/// highlight along the top-left and an inner shade along the bottom-right. Pressed, it
/// flattens and the shading flips inward. Lerps between states for smooth presses.
class ClayDecoration extends Decoration {
  final Color color;
  final double radius;
  final double depth; // 0 flat .. 1 fully puffed
  final bool pressed;
  final bool gloss; // a soft specular spot (buttons)
  final Color? ring;
  final double ringWidth;
  final bool topOnly; // sheets: only the top corners are round
  final Color? outline; // 1 px hairline (light look)
  final bool lift; // soft drop shadow (light look)
  const ClayDecoration(
      {required this.color,
      this.radius = Skin.rPanel,
      this.depth = 1,
      this.pressed = false,
      this.gloss = false,
      this.ring,
      this.ringWidth = 2.5,
      this.topOnly = false,
      this.outline,
      this.lift = false});

  BorderRadius get _br => topOnly
      ? BorderRadius.vertical(top: Radius.circular(radius))
      : BorderRadius.circular(radius);

  @override
  bool hitTest(Size size, Offset position, {TextDirection? textDirection}) =>
      _br.toRRect(Offset.zero & size).contains(position);

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) =>
      Path()..addRRect(_br.toRRect(rect));

  @override
  ClayDecoration? lerpFrom(Decoration? a, double t) =>
      a is ClayDecoration ? ClayDecoration._lerp(a, this, t) : null;
  @override
  ClayDecoration? lerpTo(Decoration? b, double t) =>
      b is ClayDecoration ? ClayDecoration._lerp(this, b, t) : null;

  static ClayDecoration _lerp(ClayDecoration a, ClayDecoration b, double t) =>
      _ClayMix(a, b, t);

  /// 0 when resting, 1 when fully pressed (blends while animating).
  double get pressAmount => pressed ? 1 : 0;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _ClayPainter(this);

  @override
  bool operator ==(Object other) =>
      other is ClayDecoration &&
      other.runtimeType == runtimeType &&
      other.color == color &&
      other.radius == radius &&
      other.depth == depth &&
      other.pressed == pressed &&
      other.gloss == gloss &&
      other.ring == ring &&
      other.ringWidth == ringWidth &&
      other.topOnly == topOnly &&
      other.outline == outline &&
      other.lift == lift;

  @override
  int get hashCode => Object.hash(color, radius, depth, pressed, gloss, ring,
      ringWidth, topOnly, outline, lift);
}

/// A ClayDecoration part-way between two states (used while a press animates).
class _ClayMix extends ClayDecoration {
  final double press;
  _ClayMix(ClayDecoration a, ClayDecoration b, double t)
      : press = ui.lerpDouble(a.pressAmount, b.pressAmount, t)!,
        super(
          color: Color.lerp(a.color, b.color, t)!,
          radius: ui.lerpDouble(a.radius, b.radius, t)!,
          depth: ui.lerpDouble(a.depth, b.depth, t)!,
          gloss: t < 0.5 ? a.gloss : b.gloss,
          ring: Color.lerp(a.ring ?? a.color.withValues(alpha: 0),
              b.ring ?? b.color.withValues(alpha: 0), t),
          ringWidth: ui.lerpDouble(a.ringWidth, b.ringWidth, t)!,
          topOnly: t < 0.5 ? a.topOnly : b.topOnly,
          outline: (a.outline == null && b.outline == null)
              ? null
              : Color.lerp(a.outline ?? b.outline!.withValues(alpha: 0),
                  b.outline ?? a.outline!.withValues(alpha: 0), t),
          lift: t < 0.5 ? a.lift : b.lift,
        );
  @override
  double get pressAmount => press;
  @override
  bool get pressed => press > 0.5;
}

class _ClayPainter extends BoxPainter {
  final ClayDecoration d;
  _ClayPainter(this.d);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final rect = offset & size;
    final r = math.min(d.radius, size.shortestSide / 2);
    final br = d.topOnly
        ? BorderRadius.vertical(top: Radius.circular(r))
        : BorderRadius.circular(r);
    final rr = br.toRRect(rect);
    if (d.lift && d.pressAmount < 1) {
      canvas.drawRRect(
          rr.shift(Offset(0, 2 * (1 - d.pressAmount))),
          Paint()
            ..color = Color.fromRGBO(0, 0, 0, 0.07 * (1 - d.pressAmount))
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    }
    canvas.drawRRect(rr, Paint()..color = Color.lerp(d.color, Colors.black, 0.10 * d.pressAmount)!);
    final outline = d.outline;
    if (outline != null && outline.a > 0.01) {
      canvas.drawRRect(
          rr.deflate(0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = outline);
    }
    final ring = d.ring;
    if (ring != null && ring.a > 0.01) {
      canvas.drawRRect(
          rr.deflate(d.ringWidth / 2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = d.ringWidth
            ..color = ring);
    }
  }
}

/// The warm charcoal world behind every app page.
/// [color] (a game's colour) may tint it slightly; game screens use [GameBackground] instead.
class _ClayWorld extends StatelessWidget {
  final Color? color;
  final Widget child;
  const _ClayWorld({this.color, required this.child});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: Color.lerp(Skin.bg, color ?? Skin.bg, 0.28)!, child: child);
  }
}

class _ClayPageTransition extends PageTransitionsBuilder {
  const _ClayPageTransition();
  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    // Pages open tens of times a session: a crisp ease-out with no overshoot. Going back
    // plays it in reverse, so it leaves fast too. Reduce motion keeps only the fade.
    if (Motion.reduced(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    final rise = CurvedAnimation(
        parent: animation,
        curve: Motion.easeOut,
        reverseCurve: Motion.easeOut.flipped);
    return FadeTransition(
      opacity:
          CurvedAnimation(parent: animation, curve: const Interval(0, 0.6)),
      child: SlideTransition(
        position:
            Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(rise),
        child: ScaleTransition(
            scale: Tween(begin: 0.96, end: 1.0).animate(rise), child: child),
      ),
    );
  }
}
