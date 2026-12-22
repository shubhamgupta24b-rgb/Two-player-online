import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_flavor.dart';
import 'app_theme_ext.dart';
import 'party_logo.dart';

export 'app_theme_ext.dart';
export 'party_logo.dart';

/// Colours taken from the app logo: deep navy, neon blue vs red, and gold.
/// The flat app swaps the navy for board-game blues (sky background, dark-blue panels).
/// Thin aliases to the design tokens (tokens.dart); new code reads `context.tk` instead.
class AppColors {
  static const navy = flatStyle ? FlatPalette.board : Brand.navy;
  static const night = flatStyle ? Color(0xFF1D5276) : Brand.night;
  static const deep = flatStyle ? Color(0xFF17435F) : Brand.deep;
  static const blue = Brand.blue;
  static const red = Brand.red;
  static const gold = Brand.gold;
  static const purple = Brand.purple;
  static const green = Brand.green;
  static const text = Colors.white;
  static const muted = flatStyle ? Color(0xFFEAF4FB) : NeonPalette.textMuted;
  static const glass = flatStyle ? Color(0x2EFFFFFF) : Color(0x1AFFFFFF);
  static const stroke = flatStyle ? Color(0x4DFFFFFF) : NeonPalette.stroke;
}

/// The token set for app screens in this build.
final appTokens = flatStyle ? GameTokens.flatSet : GameTokens.neon;

/// The app theme. [light] is the white look the player can pick in Settings; the
/// default (dark) is the original look.
ThemeData buildAppTheme({bool light = false}) {
  if (light && !flatStyle) return _buildLightTheme();
  final scheme = ColorScheme.fromSeed(
          seedColor: AppColors.gold, brightness: Brightness.dark)
      .copyWith(
    primary: AppColors.gold,
    onPrimary: Skin.onAccent,
    secondary: AppColors.gold,
    surface: AppColors.night,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: Fonts.body,
    colorScheme: scheme.copyWith(shadow: Colors.transparent),
    shadowColor: Colors.transparent,
    cardTheme: const CardThemeData(elevation: 0),
    bottomSheetTheme: const BottomSheetThemeData(elevation: 0, modalElevation: 0),
    popupMenuTheme: const PopupMenuThemeData(elevation: 0),
    // Pointer hover waits a moment so passing over a button doesn't flash its label;
    // touch shows it on long press.
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 500)),
    elevatedButtonTheme: const ElevatedButtonThemeData(style: ButtonStyle(elevation: WidgetStatePropertyAll(0))),
    extensions: [appTokens],
    scaffoldBackgroundColor: AppColors.deep,
    pageTransitionsTheme: Skin.pageTransitions,
    appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.night,
        foregroundColor: Colors.white,
        centerTitle: true,
        // Icon brightness only: a status-bar colour (Material 3 defaults to transparent)
        // makes Flutter call the deprecated Window.setStatusBarColor on Android 15+.
        systemOverlayStyle: SystemUiOverlayStyle(
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark)),
    snackBarTheme: const SnackBarThemeData(
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy,
        contentTextStyle:
            TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
    dialogTheme: const DialogThemeData(elevation: 0, backgroundColor: AppColors.night),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Skin.fieldFill,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Skin.rChip),
          borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Skin.rChip),
          borderSide: const BorderSide(color: Skin.fieldFocus, width: 2)),
      hintStyle: const TextStyle(color: Colors.white54),
    ),
  );
}

ThemeData _buildLightTheme() {
  final scheme = ColorScheme.fromSeed(
          seedColor: AppColors.gold, brightness: Brightness.light)
      .copyWith(
    // Gold as text (links, text buttons) needs the deep gold to read on white.
    primary: LightColors.accentInk,
    onPrimary: Colors.white,
    secondary: LightColors.accentInk,
    surface: LightColors.surface,
    onSurface: LightColors.ink,
    onSurfaceVariant: LightColors.inkMuted,
    outline: LightColors.strokeStrong,
    outlineVariant: LightColors.stroke,
    error: LightColors.danger,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: Fonts.body,
    colorScheme: scheme.copyWith(shadow: Colors.transparent),
    shadowColor: Colors.transparent,
    cardTheme: const CardThemeData(elevation: 0),
    bottomSheetTheme: const BottomSheetThemeData(elevation: 0, modalElevation: 0),
    popupMenuTheme: const PopupMenuThemeData(elevation: 0),
    // Pointer hover waits a moment so passing over a button doesn't flash its label;
    // touch shows it on long press.
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 500)),
    elevatedButtonTheme: const ElevatedButtonThemeData(style: ButtonStyle(elevation: WidgetStatePropertyAll(0))),
    extensions: [GameTokens.lightSet],
    scaffoldBackgroundColor: LightColors.bg,
    pageTransitionsTheme: Skin.pageTransitions,
    dividerTheme: const DividerThemeData(color: LightColors.stroke),
    iconTheme: const IconThemeData(color: LightColors.ink),
    textTheme: Typography.blackMountainView.apply(
        bodyColor: LightColors.ink, displayColor: LightColors.ink),
    appBarTheme: const AppBarTheme(
        backgroundColor: LightColors.bg,
        foregroundColor: LightColors.ink,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        systemOverlayStyle: SystemUiOverlayStyle(
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light)),
    snackBarTheme: const SnackBarThemeData(
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        backgroundColor: LightColors.ink,
        contentTextStyle:
            TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
    dialogTheme: const DialogThemeData(elevation: 0, backgroundColor: LightColors.surface),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? Colors.white : LightColors.inkMuted),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? Colors.transparent : LightColors.inkMuted),
    ),
    textSelectionTheme: const TextSelectionThemeData(
        cursorColor: LightColors.ink, selectionHandleColor: Skin.accentDeep),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: LightColors.surfaceDeep,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Skin.rChip),
          borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Skin.rChip),
          borderSide: const BorderSide(color: Skin.accentDeep, width: 2)),
      hintStyle: const TextStyle(color: LightColors.inkMuted),
      labelStyle: const TextStyle(color: LightColors.inkMuted),
    ),
  );
}

/// Keeps [child] (a game and everything it opens) in the original dark look, whatever
/// theme the player picked for the app. Boards and game chrome are designed for it.
class GameThemeScope extends StatelessWidget {
  final Widget child;
  const GameThemeScope({super.key, required this.child});

  static final _dark = buildAppTheme();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<GameTokens>();
    final inner = (tokens == null || !tokens.light)
        ? child
        : Theme(data: _dark, child: child);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarIconBrightness: Brightness.light),
      child: inner,
    );
  }
}

/// A route for a game screen: always the dark look (see [GameThemeScope]).
MaterialPageRoute<T> gameRoute<T>(WidgetBuilder builder) => MaterialPageRoute<T>(
    builder: (context) => GameThemeScope(child: Builder(builder: builder)));

/// Every app page's background: the skin's world.
class AppBackground extends StatelessWidget {
  final Widget child;
  const AppBackground({super.key, required this.child});
  @override
  Widget build(BuildContext context) => flatStyle
      ? FlatBackground(child: child)
      : context.skin.background(child: child);
}

/// The app logo with a soft neon glow behind it.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 180});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
        ),
        child: PartyLogoIcon(size: size),
      );
}

/// Small caps heading for a section of a page.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10, left: 2),
        child: Row(children: [
          Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      color: context.tk.onBg,
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      letterSpacing: 1.6))),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Rounded gradient card that sinks slightly when pressed.
class PressableCard extends StatefulWidget {
  final List<Color> colors;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;
  const PressableCard(
      {super.key,
      required this.colors,
      required this.child,
      this.onTap,
      this.padding = const EdgeInsets.all(16),
      this.semanticLabel});
  @override
  State<PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<PressableCard> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? Skin.pressScale : 1,
          duration: Motion.of(context, Motion.fast),
          curve: Motion.easeOut,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            padding: widget.padding,
            decoration: context.skin.surface(tint: widget.colors.first, pressed: _down),
            child: Opacity(opacity: enabled ? 1 : 0.55, child: widget.child),
          ),
        ),
      ),
    );
  }
}
