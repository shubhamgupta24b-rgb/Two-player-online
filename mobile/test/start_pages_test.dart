import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/auth/authentication_manager.dart';
import 'package:multiplayer_game/core/network/socket_manager.dart';
import 'package:multiplayer_game/core/room/room_manager.dart';
import 'package:multiplayer_game/core/ui/app_flavor.dart';
import 'package:multiplayer_game/core/ui/app_ui.dart';
import 'package:multiplayer_game/features/create_room/create_room_screen.dart';
import 'package:multiplayer_game/features/home/home_screen.dart';
import 'package:multiplayer_game/features/join_room/join_room_screen.dart';
import 'package:multiplayer_game/features/privacy/privacy_screen.dart';
import 'package:multiplayer_game/features/quick_play/quick_play_screen.dart';
import 'package:multiplayer_game/features/records/records_screen.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/features/login/login_screen.dart';
import 'package:multiplayer_game/features/splash/splash_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'shell_helpers.dart';

/// Never touches the network; remembers who tried to connect.
class FakeSocket extends SocketManager {
  final connects = <String>[];
  @override
  Future<void> connect(String url, String token) async => connects.add(token);
}

class HangingAuth extends AuthenticationManager {
  @override
  Future<bool> restore() => Completer<bool>().future;
}

Future<(AuthenticationManager, FakeSocket)> pumpApp(
  WidgetTester tester,
  Widget home, {
  Map<String, Object> prefs = const {},
  Size size = const Size(411, 914),
  AuthenticationManager? authentication,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final auth = authentication ?? AuthenticationManager();
  final socket = FakeSocket();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        Provider<SocketManager>.value(value: socket),
        ChangeNotifierProvider.value(value: RoomManager(socket)),
      ],
      child: MaterialApp(theme: buildAppTheme(), home: home),
    ),
  );
  return (auth, socket);
}

/// Runs the splash's real async start-up (SharedPreferences) and its intro.
Future<void> bootSplash(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  testWidgets('first launch: splash -> login -> home with your name', (
    tester,
  ) async {
    final (auth, socket) = await pumpApp(
      tester,
      const SplashScreen(minShow: Duration.zero),
    );
    await tester.pump(const Duration(milliseconds: 400)); // the splash fades in
    expect(
      find.bySemanticsLabel(appName),
      findsWidgets,
      reason: 'logo and name',
    );
    expect(find.text(appName), findsOneWidget);
    await bootSplash(tester);
    expect(find.byType(LoginScreen), findsOneWidget);

    expect(find.text('WELCOME!'), findsOneWidget);
    expect(find.text('Play as guest'), findsOneWidget);
    expect(find.text('Log in to play'), findsOneWidget);
    expect(find.text('YOUR NAME'), findsNothing, reason: 'name form comes after Play as guest');
    await tester.tap(find.byKey(const Key('play_as_guest')));
    await tester.pump();
    expect(find.text("Who's playing?"), findsOneWidget);
    expect(find.text('?'), findsOneWidget, reason: 'empty avatar');
    await tester.tap(find.byKey(const Key('guest_continue')));
    await tester.pump();
    expect(find.text('Enter your name to start'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);

    await tester.enterText(find.byKey(const Key('guest_name')), 'asha');
    await tester.pump();
    expect(find.text('A'), findsOneWidget, reason: 'avatar shows the initial');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('guest_continue')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('RivalRooms'), findsOneWidget);
    expect(find.text('A'), findsOneWidget, reason: 'header badge shows initial');
    expect(find.text('SOLO'), findsOneWidget);
    expect(auth.displayName, 'asha');
    expect(
      socket.connects.single,
      auth.token,
      reason: 'connects in the background',
    );
  });

  testWidgets('returning player goes straight to home', (tester) async {
    final (_, socket) = await pumpApp(
      tester,
      const SplashScreen(minShow: Duration.zero),
      prefs: {'uid': 'u1', 'name': 'Ravi'},
    );
    await bootSplash(tester);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      find.text('R'),
      findsOneWidget,
      reason: 'header badge shows initial',
    );
    expect(find.text('SOLO'), findsOneWidget);
    expect(socket.connects, ['dev:u1:Ravi']);
  });

  testWidgets('stalled saved-player restore falls through to guest setup', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const SplashScreen(
        minShow: Duration.zero,
        authRestoreTimeout: Duration(milliseconds: 20),
      ),
      authentication: HangingAuth(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 25));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Play as guest'), findsOneWidget);
    expect(find.text('Log in to play'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  for (final size in const [Size(320, 568), Size(411, 914)]) {
    testWidgets(
      'create room: pick a game, filter, players follow the game limits (${size.width.toInt()})',
      (tester) async {
        await pumpApp(tester, const CreateRoomScreen(), size: size);
        await tester.pump();
        expect(find.text('CREATE A ROOM'), findsOneWidget);
        expect(find.text('Guess the Person (quiz)'), findsNothing);
        // Raja Mantri is first and selected (Colour Clash was replaced by the one-phone
        // Crazy Colours games, which have no online room).
        expect(
          find.bySemanticsLabel(RegExp('^Raja Mantri Chor Sipahi, ')),
          findsOneWidget,
        );
        await setPlayers(tester, 2);

        // Raja Mantri: exactly 4 players.
        await tester.tap(find.text('Raja Mantri Chor Sipahi').first);
        await tester.pump();
        // A room for 6 can still start with Raja Mantri's 4 players later: just a hint, not a block.
        expect(
          find.text('Needs 4 players: you can switch games in the room'),
          findsOneWidget,
        );
        await setPlayers(tester, 4);
        expect(find.text('Can the Mantri catch the Chor?'), findsOneWidget);

        // Filter to action games.
        await tester.ensureVisible(find.text('Action'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Action'));
        await tester.pump();
        expect(find.text('Air Hockey'), findsOneWidget);
        expect(find.text('Ludo'), findsNothing);
        await tester.tap(find.text('Air Hockey'));
        await tester.pump();
        expect(find.text('Create room'), findsOneWidget);
        final chips = find.ancestor(
          of: find.text('Action'),
          matching: find.byType(ListView),
        );
        await tester.dragUntilVisible(
          find.text('All'),
          chips,
          const Offset(120, 0),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('All'));
        await tester.pump();
        expect(
          find.text('Raja Mantri Chor Sipahi'),
          findsWidgets,
          reason: 'back to all games, from the top',
        );
      },
    );
  }

  for (final size in const [Size(320, 568), Size(411, 914), Size(800, 1280)]) {
    testWidgets(
      'home lays out and every section opens on ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        final (auth, _) = await pumpApp(
          tester,
          const HomeScreen(),
          prefs: {'uid': 'u1', 'name': 'A very long player name'},
          size: size,
        );
        await tester.runAsync(auth.restore);
        await tester.pump();
        expect(find.text('Online · off'), findsNothing);
        expect(find.text('How many are playing?'), findsNothing);
        expect(find.textContaining('games · no internet needed'), findsNothing);

        Future<void> open(Finder target) async {
          await tester.scrollUntilVisible(
            target,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        Future<void> openAndBack(Finder target, Type page) async {
          await open(target);
          expect(find.byType(page), findsOneWidget);
          Navigator.of(tester.element(find.byType(page))).pop();
          await tester.pumpAndSettle();
        }

        expect(find.text('3+'), findsNothing);
        expect(find.text('6'), findsNothing,
            reason: 'the 6-player tile is merged into 5–6');
        for (final count in [1, 2, 3, 4]) {
          await open(find.text(count == 1 ? 'SOLO' : '$count'));
          final target = find.byType(LocalGamesHubScreen);
          expect(tester.widget<LocalGamesHubScreen>(target).players, count);
          expect(find.text('$count player games'), findsOneWidget);
          expect(find.byType(ChoiceChip), findsNothing);
          Navigator.of(tester.element(target)).pop();
          await tester.pumpAndSettle();
        }
        await open(find.text('5–6'));
        final merged = find.byType(LocalGamesHubScreen);
        final hub = tester.widget<LocalGamesHubScreen>(merged);
        expect(hub.players, 5);
        expect(hub.playersMax, 6);
        expect(find.text('5 or 6 player games'), findsOneWidget);
        expect(find.byType(ChoiceChip), findsNothing);
        Navigator.of(tester.element(merged)).pop();
        await tester.pumpAndSettle();
        // Players online: a sheet with create, join and quick play.
        for (final (label, page) in const [
          ('Create room', CreateRoomScreen),
          ('Join room', JoinRoomScreen),
          ('Quick play', QuickPlayScreen),
        ]) {
          await open(find.text('Players online'));
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
          expect(find.byType(page), findsOneWidget);
          Navigator.of(tester.element(find.byType(page))).pop();
          await tester.pumpAndSettle();
        }
        await openAndBack(find.text('My records'), RecordsScreen);
        await openAndBack(find.text('Privacy'), PrivacyScreen);
        // No server addresses on screen: just the connection pill.
        expect(find.textContaining('Server: '), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Same Wi-Fi'),
          -120,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Same Wi-Fi'), findsOneWidget);
      },
    );
  }
}
