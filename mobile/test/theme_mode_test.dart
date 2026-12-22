import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/settings/app_settings.dart';
import 'package:multiplayer_game/core/ui/app_ui.dart';
import 'package:multiplayer_game/core/ui/components.dart';
import 'package:multiplayer_game/features/login/login_screen.dart';
import 'package:multiplayer_game/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records the tokens in effect where it is built.
class _Probe extends StatelessWidget {
  final void Function(BuildContext) seen;
  const _Probe(this.seen);
  @override
  Widget build(BuildContext context) {
    seen(context);
    return const SizedBox.shrink();
  }
}

Widget _app({required Widget home}) => ValueListenableBuilder<ThemeMode>(
      valueListenable: AppSettings.themeMode,
      builder: (_, mode, __) => MaterialApp(
        theme: buildAppTheme(light: true),
        darkTheme: buildAppTheme(),
        themeMode: mode,
        home: home,
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppSettings.themeMode.value = ThemeMode.dark;
  });
  tearDown(() => AppSettings.themeMode.value = ThemeMode.dark);

  group('Theme preference', () {
    test('defaults to dark, the original look, when nothing is saved', () async {
      await AppSettings.init();
      expect(AppSettings.themeMode.value, ThemeMode.dark);
    });

    test('loads the saved choice; anything unknown falls back to dark', () async {
      for (final (saved, want) in [
        ('light', ThemeMode.light),
        ('system', ThemeMode.system),
        ('dark', ThemeMode.dark),
        ('purple', ThemeMode.dark),
      ]) {
        SharedPreferences.setMockInitialValues({AppSettings.themeKey: saved});
        AppSettings.themeMode.value = ThemeMode.dark;
        await AppSettings.init();
        expect(AppSettings.themeMode.value, want, reason: saved);
      }
    });

    test('a change is saved on the phone and survives a restart', () async {
      await AppSettings.setThemeMode(ThemeMode.light);
      final p = await SharedPreferences.getInstance();
      expect(p.getString(AppSettings.themeKey), 'light');
      AppSettings.themeMode.value = ThemeMode.dark; // "restart"
      await AppSettings.init();
      expect(AppSettings.themeMode.value, ThemeMode.light);
      await AppSettings.setThemeMode(ThemeMode.system);
      expect(p.getString(AppSettings.themeKey), 'system');
    });
  });

  group('Palettes', () {
    test('dark theme is unchanged: night tokens and the original surfaces', () {
      final t = buildAppTheme().extension<GameTokens>()!;
      expect(t.light, isFalse);
      expect(identical(t, GameTokens.neon), isTrue);
      expect(t.accentInk, Brand.gold);
      expect(SkinSet.dark.clay, Skin.clay);
      expect(SkinSet.dark.surface(), Skin.surface());
      expect(SkinSet.dark.primary(), Skin.primary());
      expect(SkinSet.dark.secondary(SkinButton.outline), Skin.secondary(SkinButton.outline));
      expect(SkinSet.dark.chip(selected: false), Skin.chip(selected: false));
      expect(SkinSet.dark.tile(selected: true), Skin.tile(selected: true));
      expect(SkinSet.dark.dialog(), Skin.dialog());
      expect(SkinSet.dark.sheet(), Skin.sheet());
    });

    test('light theme: white surfaces, readable ink, accents kept', () {
      final theme = buildAppTheme(light: true);
      final t = theme.extension<GameTokens>()!;
      expect(theme.brightness, Brightness.light);
      expect(t.light, isTrue);
      expect(t.onLight, isTrue);
      expect(t.gold, Brand.gold);
      expect(SkinSet.light.clay, Colors.white);
      expect(luminance(LightColors.bg), greaterThan(0.9));
      for (final bg in [
        LightColors.bg,
        LightColors.surface,
        LightColors.surfaceHigh,
        LightColors.surfaceDeep,
      ]) {
        for (final ink in [LightColors.ink, LightColors.inkMuted, LightColors.label]) {
          expect(contrast(ink, bg), greaterThanOrEqualTo(4.5), reason: '$ink on $bg');
        }
      }
      for (final bg in [LightColors.bg, LightColors.surface]) {
        expect(contrast(LightColors.accentInk, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(LightColors.danger, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(LightColors.success, bg), greaterThanOrEqualTo(4.5));
      }
      // Text on the gold button and on danger buttons.
      expect(contrast(Skin.onAccent, Brand.gold), greaterThanOrEqualTo(4.5));
      expect(contrast(Colors.white, LightColors.danger), greaterThanOrEqualTo(4.5));
    });

    test('largeTextOn deepens bright colours only as much as needed', () {
      const yellow = Color(0xFFFFBF00);
      final deep = largeTextOn(yellow, Colors.white);
      expect(contrast(deep, Colors.white), greaterThanOrEqualTo(3));
      expect(largeTextOn(LightColors.ink, Colors.white), LightColors.ink);
    });
  });

  group('Switching', () {
    testWidgets('the app follows the setting live and keeps the open page', (tester) async {
      await tester.pumpWidget(const App());
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      BuildContext page() => tester.element(find.byType(LoginScreen));
      expect(page().tk.light, isFalse);
      expect(Theme.of(page()).brightness, Brightness.dark);

      AppSettings.themeMode.value = ThemeMode.light;
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(page().tk.light, isTrue);
      expect(page().skin.isLight, isTrue);
      expect(Theme.of(page()).scaffoldBackgroundColor, LightColors.bg);

      AppSettings.themeMode.value = ThemeMode.dark;
      await tester.pumpAndSettle();
      expect(page().tk.light, isFalse);
    });

    testWidgets('System follows the phone', (tester) async {
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      late BuildContext ctx;
      AppSettings.themeMode.value = ThemeMode.system;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpWidget(_app(home: _Probe((c) => ctx = c)));
      await tester.pumpAndSettle();
      expect(ctx.tk.light, isTrue);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(ctx.tk.light, isFalse);
    });

    testWidgets('settings: Dark / Light / System picker saves the choice', (tester) async {
      await tester.pumpWidget(_app(
          home: Builder(
              builder: (context) => Scaffold(
                  body: Center(
                      child: TextButton(
                          onPressed: () => showSettingsSheet(context),
                          child: const Text('open')))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Theme'), findsOneWidget);
      for (final m in ['dark', 'light', 'system']) {
        expect(find.byKey(Key('theme_$m')), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('theme_light')));
      await tester.pumpAndSettle();
      expect(AppSettings.themeMode.value, ThemeMode.light);
      expect(tester.element(find.text('Theme')).tk.light, isTrue);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      expect((await SharedPreferences.getInstance()).getString(AppSettings.themeKey), 'light');
      await tester.tap(find.byKey(const Key('theme_system')));
      await tester.pumpAndSettle();
      expect(AppSettings.themeMode.value, ThemeMode.system);
      await tester.tap(find.byKey(const Key('theme_dark')));
      await tester.pumpAndSettle();
      expect(AppSettings.themeMode.value, ThemeMode.dark);
    });

    testWidgets('games hide the picker; app screens show it', (tester) async {
      await tester.pumpWidget(_app(
          home: Builder(
              builder: (context) => Scaffold(
                  body: Center(
                      child: TextButton(
                          onPressed: () => showSettingsSheet(context, profile: false),
                          child: const Text('open')))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(ThemeModePicker), findsNothing);
    });

    testWidgets('home quick toggle flips dark and light', (tester) async {
      await tester.pumpWidget(_app(home: const Scaffold(body: Center(child: ThemeToggleButton()))));
      await tester.tap(find.byKey(const Key('theme_toggle')));
      await tester.pumpAndSettle();
      expect(AppSettings.themeMode.value, ThemeMode.light);
      await tester.tap(find.byKey(const Key('theme_toggle')));
      await tester.pumpAndSettle();
      expect(AppSettings.themeMode.value, ThemeMode.dark);
    });

    testWidgets('games keep the dark look in the light theme, dialogs included', (tester) async {
      AppSettings.themeMode.value = ThemeMode.light;
      BuildContext? game, dialog;
      await tester.pumpWidget(_app(
          home: Builder(
              builder: (context) => Scaffold(
                  body: Center(
                      child: TextButton(
                          onPressed: () => Navigator.push(
                              context,
                              gameRoute((_) => Scaffold(
                                  body: Builder(builder: (c) {
                                    game = c;
                                    return TextButton(
                                        onPressed: () => showAppDialog<void>(c,
                                            title: 'Quit?',
                                            body: _Probe((d) => dialog = d),
                                            actions: const []),
                                        child: const Text('dialog'));
                                  })))),
                          child: const Text('play')))))));
      expect(tester.element(find.text('play')).tk.light, isTrue);
      await tester.tap(find.text('play'));
      await tester.pumpAndSettle();
      expect(game!.tk.light, isFalse);
      expect(game!.skin.isLight, isFalse);
      expect(Theme.of(game!).brightness, Brightness.dark);
      await tester.tap(find.text('dialog'));
      await tester.pumpAndSettle();
      expect(dialog!.tk.light, isFalse);
    });
  });
}
