import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/auth/authentication_manager.dart';
import 'package:multiplayer_game/core/network/socket_manager.dart';
import 'package:multiplayer_game/core/room/room_manager.dart';
import 'package:multiplayer_game/core/ui/app_ui.dart';
import 'package:multiplayer_game/features/home/home_screen.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/features/local_games/shell/local_game_shell.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'shell_helpers.dart';

// Android 15 draws every app edge to edge: the status bar and the gesture bar sit on
// top of the app. These check that nothing readable or tappable lands under them on a
// tall phone with a notch-sized status bar and a 3-button navigation bar.
const _size = Size(411, 914);
const _top = 48.0, _bottom = 48.0;

void _tallPhone(WidgetTester tester) {
  tester.view.physicalSize = _size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: _top, bottom: _bottom);
  tester.view.viewPadding = const FakeViewPadding(top: _top, bottom: _bottom);
  addTearDown(tester.view.reset);
}

/// Text and buttons must sit between the system bars (scrolling lists may run under
/// the bottom bar: they pad their own end, so the last item can scroll clear).
void _expectInsideBars(WidgetTester tester, String where) {
  for (final f in [find.byType(Text), find.byType(PauseButton)]) {
    for (final e in f.evaluate()) {
      final box = e.renderObject;
      if (box is! RenderBox || !box.hasSize || !box.attached) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.bottom <= 0 || r.top >= _size.height) continue; // off screen
      final label = e.widget is Text
          ? '"${(e.widget as Text).data}"'
          : '${e.widget.runtimeType}';
      expect(
        r.top,
        greaterThanOrEqualTo(_top - 0.5),
        reason: '$where: $label is under the status bar ($r)',
      );
      final scrolls = find.ancestor(
        of: find.byElementPredicate((x) => x == e),
        matching: find.byType(Scrollable),
      );
      if (scrolls.evaluate().isEmpty) {
        expect(
          r.bottom,
          lessThanOrEqualTo(_size.height - _bottom + 0.5),
          reason: '$where: $label is under the navigation bar ($r)',
        );
      }
    }
  }
}

void main() {
  testWidgets('home stays clear of the system bars', (tester) async {
    _tallPhone(tester);
    SharedPreferences.setMockInitialValues({'uid': 'u1', 'name': 'A'});
    final socket = SocketManager();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: AuthenticationManager()),
          Provider<SocketManager>.value(value: socket),
          ChangeNotifierProvider.value(value: RoomManager(socket)),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const HomeScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    _expectInsideBars(tester, 'home');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  for (final players in [null, 1, 2]) {
    testWidgets(
      'games hub (${players ?? 'all'}) stays clear of the system bars',
      (tester) async {
        _tallPhone(tester);
        await tester.pumpWidget(
          MaterialApp(home: LocalGamesHubScreen(players: players)),
        );
        await tester.pump(const Duration(milliseconds: 500));
        _expectInsideBars(tester, 'hub');
      },
    );
  }

  for (final game in localGames) {
    testWidgets('${game.title}: intro and game stay clear of the system bars', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(MaterialApp(home: LocalGameShell(game: game)));
      await tester.pump(const Duration(milliseconds: 300));
      _expectInsideBars(tester, '${game.title} intro');
      await tapStart(tester);
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pump(const Duration(milliseconds: 300));
      final pause = find.byType(PauseButton);
      if (pause.evaluate().isNotEmpty) {
        final r = tester.getRect(pause.first);
        expect(
          r.top,
          greaterThanOrEqualTo(_top - 0.5),
          reason: '${game.title}: pause under the status bar',
        );
        expect(r.bottom, lessThanOrEqualTo(_size.height - _bottom + 0.5));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
