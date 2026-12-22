import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/auth/account_api.dart';
import 'package:multiplayer_game/core/auth/authentication_manager.dart';
import 'package:multiplayer_game/core/auth/token_store.dart';
import 'package:multiplayer_game/core/network/socket_manager.dart';
import 'package:multiplayer_game/core/room/room_manager.dart';
import 'package:multiplayer_game/core/ui/app_ui.dart';
import 'package:multiplayer_game/features/account/account_auth_screen.dart';
import 'package:multiplayer_game/features/account/account_screen.dart';
import 'package:multiplayer_game/features/home/home_screen.dart';
import 'package:multiplayer_game/features/login/login_screen.dart';
import 'package:multiplayer_game/features/splash/splash_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSocket extends SocketManager {
  final connects = <String>[];
  @override
  Future<void> connect(String url, String token) async => connects.add(token);
}

class SilentApi extends AccountApi {
  SilentApi()
      : super(
            request: (m, p, {body, bearer}) async =>
                (200, {'ok': true, 'top': [], 'contest': const {}}));
}

Future<(AuthenticationManager, FakeSocket)> pump(
  WidgetTester tester,
  Widget home, {
  AuthenticationManager? authentication,
  Size size = const Size(411, 914),
  double textScale = 1,
  Map<String, Object> prefs = const {},
  EdgeInsets padding = const EdgeInsets.only(top: 48, bottom: 48),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding =
      FakeViewPadding(top: padding.top, bottom: padding.bottom);
  tester.view.viewPadding =
      FakeViewPadding(top: padding.top, bottom: padding.bottom);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final auth = authentication ??
      AuthenticationManager(store: MemoryTokenStore(), api: SilentApi());
  final socket = FakeSocket();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      Provider<SocketManager>.value(value: socket),
      ChangeNotifierProvider.value(value: RoomManager(socket)),
    ],
    child: MediaQuery(
      data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          padding: padding),
      child: MaterialApp(theme: buildAppTheme(), home: home),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return (auth, socket);
}

Future<void> bootSplash(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  testWidgets('launch shows Play as guest and Log in to play, then the name form',
      (tester) async {
    await pump(tester, const LoginScreen(), prefs: const {});
    expect(find.byKey(const Key('play_as_guest')), findsOneWidget);
    expect(find.byKey(const Key('log_in_to_play')), findsOneWidget);
    expect(find.text('YOUR NAME'), findsNothing);

    await tester.tap(find.byKey(const Key('play_as_guest')));
    await tester.pump();
    expect(find.text('YOUR NAME'), findsOneWidget);
    expect(find.byKey(const Key('log_in_to_play')), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(find.byKey(const Key('play_as_guest')), findsOneWidget);
    expect(find.byKey(const Key('log_in_to_play')), findsOneWidget);
  });

  testWidgets('Log in to play opens the sign-in screen', (tester) async {
    await pump(tester, const LoginScreen(), prefs: const {});
    await tester.tap(find.byKey(const Key('log_in_to_play')));
    await tester.pumpAndSettle();
    expect(find.byType(AccountAuthScreen), findsOneWidget);
  });

  testWidgets('a saved guest skips the entry screen; sign-out shows it again',
      (tester) async {
    final (auth, _) = await pump(
      tester,
      const SplashScreen(minShow: Duration.zero),
      prefs: {'uid': 'u1', 'name': 'Asha'},
    );
    await bootSplash(tester);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(auth.displayName, 'Asha');
    expect(auth.isAccount, isFalse);

    await tester.runAsync(auth.signOut);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, const LoginScreen(), authentication: auth);
    expect(find.byKey(const Key('play_as_guest')), findsOneWidget);
    expect(find.byKey(const Key('log_in_to_play')), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('a signed-in account skips the entry screen', (tester) async {
    final auth = AuthenticationManager(
        store: MemoryTokenStore(
            const StoredAccount('acct_a', 'Ann', 'tok.tok.tok')),
        api: SilentApi());
    await pump(tester, const SplashScreen(minShow: Duration.zero),
        authentication: auth);
    await bootSplash(tester);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(auth.isAccount, isTrue);
    expect(auth.displayName, 'Ann');
  });

  testWidgets('signing out from Account returns to the two-button screen',
      (tester) async {
    final auth = AuthenticationManager(
        store: MemoryTokenStore(
            const StoredAccount('acct_a', 'Ann', 'tok.tok.tok')),
        api: SilentApi());
    await auth.restore();
    await pump(tester, const AccountScreen(), authentication: auth);
    expect(find.text('Signed in as Ann'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byKey(const Key('play_as_guest')), findsOneWidget);
    expect(find.byKey(const Key('log_in_to_play')), findsOneWidget);
    expect(auth.signedIn, isFalse);
  });

  for (final (name, firstTap) in [
    ('choose', null),
    ('guest form', 'play_as_guest'),
  ]) {
    testWidgets('$name fits a small phone with large text', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final old = FlutterError.onError;
      FlutterError.onError = errors.add;
      await pump(tester, const LoginScreen(),
          prefs: const {},
          size: const Size(320, 568),
          textScale: 1.3);
      if (firstTap != null) {
        await tester.ensureVisible(find.byKey(Key(firstTap)));
        await tester.pump();
        await tester.tap(find.byKey(Key(firstTap)));
        await tester.pump();
      }
      FlutterError.onError = old;
      expect(errors.where((e) => e.exceptionAsString().contains('overflow')),
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'));
      for (final e in find.byType(Text).evaluate()) {
        final box = e.renderObject;
        if (box is! RenderBox || !box.hasSize || !box.attached) continue;
        final r = box.localToGlobal(Offset.zero) & box.size;
        if (r.bottom <= 0 || r.top >= 568) continue;
        expect(r.top, greaterThanOrEqualTo(47.5),
            reason: '$name: "${(e.widget as Text).data}" under the status bar');
        expect(r.right, lessThanOrEqualTo(320.5),
            reason: '$name: "${(e.widget as Text).data}" off the right edge');
      }
    });
  }
}
