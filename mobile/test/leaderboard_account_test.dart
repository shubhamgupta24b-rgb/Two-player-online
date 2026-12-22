import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/config.dart';
import 'package:multiplayer_game/core/auth/account_api.dart';
import 'package:multiplayer_game/core/auth/authentication_manager.dart';
import 'package:multiplayer_game/core/auth/token_store.dart';
import 'package:multiplayer_game/core/network/socket_manager.dart';
import 'package:multiplayer_game/core/room/room_manager.dart';
import 'package:multiplayer_game/core/ui/app_ui.dart';
import 'package:multiplayer_game/features/account/account_auth_screen.dart';
import 'package:multiplayer_game/features/account/account_screen.dart';
import 'package:multiplayer_game/features/home/home_screen.dart';
import 'package:multiplayer_game/features/leaderboard/leaderboard_screen.dart';
import 'package:multiplayer_game/features/leaderboard/official_rules_screen.dart';
import 'package:multiplayer_game/features/login/login_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Never touches the network; remembers who tried to connect.
class FakeSocket extends SocketManager {
  final connects = <String>[];
  @override
  Future<void> connect(String url, String token) async => connects.add(token);
}

/// A scripted accounts server.
class FakeServer {
  final calls = <String>[];
  final bodies = <Map<String, dynamic>?>[];
  final bearers = <String?>[];
  (int, Map<String, dynamic>) Function(String method, String path, Map<String, dynamic>? body, String? bearer) reply;
  FakeServer(this.reply);
  Future<(int, Map<String, dynamic>)> call(String method, String path,
      {Map<String, dynamic>? body, String? bearer}) async {
    calls.add('$method $path');
    bodies.add(body);
    bearers.add(bearer);
    return reply(method, path, body, bearer);
  }

  AccountApi get api => AccountApi(request: call);
}

const okAuth = (201, {
  'ok': true,
  'token': 'aaa.bbb.ccc',
  'user': {'id': 'acct_abc123', 'username': 'Shubham'}
});

Map<String, dynamic> board({bool frozen = false, Map<String, dynamic>? me}) => {
      'ok': true,
      'contest': {'endsAt': '2026-12-31T18:30:00.000Z', 'timeZone': 'Asia/Kolkata', 'frozen': frozen, 'prizeRanks': 3},
      'top': [
        {'rank': 1, 'username': 'alpha', 'wins': 9},
        {'rank': 2, 'username': 'bravo', 'wins': 7},
        {'rank': 3, 'username': 'charlie', 'wins': 5},
        {'rank': 4, 'username': 'Shubham', 'wins': 2},
      ],
      'me': me,
    };

Future<(AuthenticationManager, FakeSocket)> pump(WidgetTester tester, Widget home,
    {required FakeServer server,
    MemoryTokenStore? store,
    Size size = const Size(411, 914),
    double textScale = 1,
    Map<String, Object> prefs = const {'uid': 'g1', 'name': 'Guest'}}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 48, bottom: 48);
  tester.view.viewPadding = const FakeViewPadding(top: 48, bottom: 48);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final auth = AuthenticationManager(store: store ?? MemoryTokenStore(), api: server.api);
  await tester.runAsync(auth.restore);
  final socket = FakeSocket();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      Provider<SocketManager>.value(value: socket),
      ChangeNotifierProvider.value(value: RoomManager(socket)),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale), padding: const EdgeInsets.only(top: 48, bottom: 48)),
      child: MaterialApp(theme: buildAppTheme(), home: home),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return (auth, socket);
}

void main() {
  setUp(() => AppConfig.mode = ServerMode.online);

  group('AuthenticationManager', () {
    test('guest token is unchanged; accounts use jwt:<id>:<token> online and the guest form on Wi-Fi', () async {
      SharedPreferences.setMockInitialValues({});
      final store = MemoryTokenStore();
      final server = FakeServer((m, p, b, t) => okAuth);
      final auth = AuthenticationManager(store: store, api: server.api);
      await auth.signInAsGuest('Ann');
      expect(auth.token, startsWith('dev:'));
      expect(auth.isAccount, isFalse);
      await auth.register('Shubham', 'secret123');
      expect(server.calls, ['POST /api/auth/register']);
      expect(server.bodies.single, {'username': 'Shubham', 'password': 'secret123'});
      expect(auth.isAccount, isTrue);
      expect(auth.token, 'jwt:acct_abc123:aaa.bbb.ccc');
      expect(auth.token.split(':')[1], 'acct_abc123', reason: 'lobby/game screens read the id this way');
      expect(auth.userId, 'acct_abc123');
      expect(auth.displayName, 'Shubham');
      expect(store.value!.token, 'aaa.bbb.ccc');
      AppConfig.mode = ServerMode.wifi;
      expect(auth.token, 'dev:acct_abc123:Shubham', reason: 'Wi-Fi rooms never count, guest form');
      AppConfig.mode = ServerMode.online;
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().any((k) => (prefs.get(k)?.toString() ?? '').contains('aaa.bbb.ccc')), isFalse,
          reason: 'token never in shared preferences');
    });

    test('restore picks up a stored account; sign out and expiry clear it', () async {
      SharedPreferences.setMockInitialValues({'uid': 'g1', 'name': 'Guest'});
      final store = MemoryTokenStore(const StoredAccount('acct_z', 'Zed', 't.t.t'));
      final auth = AuthenticationManager(store: store, api: FakeServer((m, p, b, t) => okAuth).api);
      expect(await auth.restore(), isTrue);
      expect(auth.isAccount, isTrue);
      expect(auth.displayName, 'Zed');
      await auth.accountExpired();
      expect(store.value, isNull);
      expect(auth.signedIn, isFalse);
      final guest = AuthenticationManager(store: MemoryTokenStore(), api: FakeServer((m, p, b, t) => okAuth).api);
      SharedPreferences.setMockInitialValues({'uid': 'g1', 'name': 'Guest'});
      await guest.restore();
      expect(guest.isAccount, isFalse);
      expect(guest.token, 'dev:g1:Guest');
    });

    test('delete account sends the password with the token, then signs out', () async {
      SharedPreferences.setMockInitialValues({});
      final store = MemoryTokenStore(const StoredAccount('acct_z', 'Zed', 't.t.t'));
      final server = FakeServer((m, p, b, t) => (200, {'ok': true, 'deleted': true}));
      final auth = AuthenticationManager(store: store, api: server.api);
      await auth.restore();
      await auth.deleteAccount('pw123456');
      expect(server.calls, ['DELETE /api/account']);
      expect(server.bearers.single, 't.t.t');
      expect(server.bodies.single, {'password': 'pw123456'});
      expect(store.value, isNull);
      expect(auth.signedIn, isFalse);
    });

    test('server errors become friendly messages; nothing is stored on failure', () async {
      SharedPreferences.setMockInitialValues({});
      final store = MemoryTokenStore();
      final auth = AuthenticationManager(
          store: store,
          api: FakeServer((m, p, b, t) => (401, {'ok': false, 'error': 'INVALID_CREDENTIALS'})).api);
      await expectLater(auth.signIn('a', 'b'),
          throwsA(isA<AccountException>().having((e) => e.message, 'message', 'Wrong username or password.')));
      expect(store.value, isNull);
      final limited = AccountApi(request: FakeServer((m, p, b, t) => (429, {'ok': false, 'error': 'RATE_LIMITED'})).call);
      await expectLater(limited.login('a', 'b'), throwsA(isA<AccountException>().having((e) => e.code, 'code', 'RATE_LIMITED')));
      final offline = AccountApi(request: (m, p, {body, bearer}) async => throw const AccountException('OFFLINE', ''));
      await expectLater(offline.leaderboard(), throwsA(isA<AccountException>().having((e) => e.message, 'message', contains('reach the server'))));
    });

    test('leaderboard JSON parses; the app has no contest end date', () {
      final d = LeaderboardData.fromJson(board(me: {'username': 'Shubham', 'wins': 2, 'rank': 4}));
      expect(d.top.length, 4);
      expect(d.top.first.username, 'alpha');
      expect(d.me!.rank, 4);
      expect(LeaderboardData.fromJson(const {'ok': true}).me, isNull);
    });
  });

  group('Screens', () {
    testWidgets('leaderboard: no contest banner or end date, Online Wins column, my rank, rules link', (tester) async {
      final server = FakeServer((m, p, b, t) => (200, board(me: {'username': 'Shubham', 'wins': 2, 'rank': 4})));
      await pump(tester, const LeaderboardScreen(),
          server: server, store: MemoryTokenStore(const StoredAccount('acct_abc123', 'Shubham', 'aaa.bbb.ccc')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(server.calls.single, 'GET /api/leaderboard?limit=50');
      expect(server.bearers.single, 'aaa.bbb.ccc');
      expect(find.textContaining('Online Wins leaderboard'), findsNothing);
      expect(find.textContaining('Jan 2027'), findsNothing);
      expect(find.text('Rank #4 with 2 Online Wins'), findsOneWidget);
      expect(find.text('👕'), findsNothing);
      expect(find.byKey(const Key('online_wins_header')), findsOneWidget);
      expect(find.text('Shubham'), findsOneWidget);
      expect(find.byKey(const Key('you_tag')), findsOneWidget);
      expect(find.byKey(const Key('contest_status')), findsNothing);
      expect(find.textContaining('final results'), findsNothing);
      await tester.tap(find.byKey(const Key('open_rules')));
      await tester.pumpAndSettle();
      expect(find.byType(OfficialRulesScreen), findsOneWidget);
    });

    testWidgets('leaderboard: guests are asked to sign in; frozen board shows no final-results text', (tester) async {
      final server = FakeServer((m, p, b, t) => (200, board(frozen: true)));
      await pump(tester, const LeaderboardScreen(), server: server);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(server.bearers.single, isNull);
      expect(find.text('Sign in to be ranked'), findsOneWidget);
      expect(find.text('Contest over: these are the final results.'), findsNothing);
      expect(find.textContaining('2027'), findsNothing);
      expect(find.textContaining('(you)'), findsNothing);
      expect(find.byKey(const Key('you_tag')), findsNothing);
    });

    testWidgets('leaderboard: offline shows a retry', (tester) async {
      var fail = true;
      final server = FakeServer((m, p, b, t) => fail ? (503, <String, dynamic>{'ok': false, 'error': 'ACCOUNTS_DISABLED'}) : (200, board()));
      await pump(tester, const LeaderboardScreen(), server: server);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(find.text('Can\'t load the leaderboard'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(find.text('alpha'), findsOneWidget);
    });

    testWidgets('official rules cover every required section', (tester) async {
      await pump(tester, const OfficialRulesScreen(), server: FakeServer((m, p, b, t) => okAuth));
      final all = OfficialRulesScreen.sections.map((s) => '${s.$1} ${s.$2}').join(' ');
      for (final must in [
        'Who can enter', 'How the ranking works', 'No purchase necessary',
        'Void where prohibited', 'Organiser', 'Google is not a sponsor of or involved in this contest',
      ]) {
        expect(all, contains(must), reason: must);
      }
      expect(find.text('Official Rules'), findsOneWidget);
      for (final gone in [
        'T-shirt', 'Prize', 'prize', 'How winners are contacted', 'top 3', 'Top 3',
        'End date and time zone', '1 January 2027', '1 Jan 2027', 'final results',
      ]) {
        expect(all, isNot(contains(gone)), reason: gone);
      }
      await tester.scrollUntilVisible(find.text('Google is not a sponsor of or involved in this contest.'), 300);
      expect(find.text('Google is not a sponsor of or involved in this contest.'), findsOneWidget);
    });

    testWidgets('sign up checks on the phone first, then creates the account and reconnects', (tester) async {
      final server = FakeServer((m, p, b, t) => okAuth);
      bool? popped;
      final (auth, socket) = await pump(
          tester,
          Builder(
              builder: (c) => Scaffold(
                  body: Center(
                      child: TextButton(
                          onPressed: () async => popped = await Navigator.push<bool>(c,
                              MaterialPageRoute(builder: (_) => const AccountAuthScreen(startWithSignUp: true))),
                          child: const Text('open'))))),
          server: server);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('account_username')), 'Shubham');
      await tester.enterText(find.byKey(const Key('account_password')), 'secret123');
      await tester.enterText(find.byKey(const Key('account_password2')), 'secret124');
      await tester.ensureVisible(find.text('Create account').last);
      await tester.tap(find.text('Create account').last);
      await tester.pump();
      expect(find.text('The passwords don\'t match.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('account_password2')), 'secret123');
      await tester.ensureVisible(find.text('Create account').last);
      await tester.tap(find.text('Create account').last);
      await tester.pump();
      expect(find.textContaining('13 or older and accept'), findsWidgets);
      expect(server.calls, isEmpty);
      await tester.ensureVisible(find.byKey(const Key('account_agree')));
      await tester.tap(find.byKey(const Key('account_agree')));
      await tester.pump();
      await tester.ensureVisible(find.text('Create account').last);
      await tester.tap(find.text('Create account').last);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pumpAndSettle();
      expect(server.calls, ['POST /api/auth/register']);
      expect(auth.isAccount, isTrue);
      expect(socket.connects.single, 'jwt:acct_abc123:aaa.bbb.ccc');
      expect(popped, isTrue);
      await tester.pump(const Duration(seconds: 4)); // toast
    });

    testWidgets('sign in shows the server error', (tester) async {
      final server = FakeServer((m, p, b, t) => (401, {'ok': false, 'error': 'INVALID_CREDENTIALS'}));
      await pump(tester, const AccountAuthScreen(), server: server);
      await tester.enterText(find.byKey(const Key('account_username')), 'Shubham');
      await tester.enterText(find.byKey(const Key('account_password')), 'nopenope1');
      await tester.tap(find.text('Sign in').last);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(find.text('Wrong username or password.'), findsOneWidget);
    });

    testWidgets('account page deletes the account after the password and returns to the start', (tester) async {
      final server = FakeServer((m, p, b, t) => (200, {'ok': true, 'deleted': true}));
      final store = MemoryTokenStore(const StoredAccount('acct_abc123', 'Shubham', 'aaa.bbb.ccc'));
      final (auth, _) = await pump(tester, const AccountScreen(), server: server, store: store);
      expect(find.text('Signed in as Shubham'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('account_delete')));
      await tester.tap(find.byKey(const Key('account_delete')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('delete_password')), 'secret123');
      await tester.tap(find.byKey(const Key('delete_confirm')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(server.calls, ['DELETE /api/account']);
      expect(server.bodies.single, {'password': 'secret123'});
      expect(store.value, isNull);
      expect(auth.signedIn, isFalse);
      expect(find.byType(LoginScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('home has no leaderboard banner and opens the leaderboard', (tester) async {
      final server = FakeServer((m, p, b, t) => (200, board()));
      await pump(tester, const HomeScreen(), server: server);
      final scrollable = find.byType(Scrollable).first;
      expect(find.textContaining('final results'), findsNothing);
      expect(find.textContaining('Jan 2027'), findsNothing);
      await tester.scrollUntilVisible(find.byKey(const Key('home_leaderboard')),
          200, scrollable: scrollable);
      expect(find.byKey(const Key('home_account')), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_leaderboard')));
      await tester.pumpAndSettle();
      expect(find.byType(LeaderboardScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('start page offers sign-in next to guest play', (tester) async {
      await pump(tester, const LoginScreen(), server: FakeServer((m, p, b, t) => okAuth), prefs: const {});
      expect(find.byKey(const Key('play_as_guest')), findsOneWidget);
      expect(find.byKey(const Key('log_in_to_play')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('log_in_to_play')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log_in_to_play')));
      await tester.pumpAndSettle();
      expect(find.byType(AccountAuthScreen), findsOneWidget);
    });

    // Small phones and large text: nothing overflows, nothing under the system bars.
    for (final (name, page) in <(String, Widget)>[
      ('leaderboard', const LeaderboardScreen()),
      ('sign up', const AccountAuthScreen(startWithSignUp: true)),
      ('account', const AccountScreen()),
      ('rules', const OfficialRulesScreen()),
    ]) {
      testWidgets('$name fits a small phone with large text', (tester) async {
        final errors = <FlutterErrorDetails>[];
        final old = FlutterError.onError;
        FlutterError.onError = errors.add;
        await pump(tester, page,
            server: FakeServer((m, p, b, t) => (200, board(me: {'username': 'Shubham', 'wins': 2, 'rank': 4}))),
            store: MemoryTokenStore(const StoredAccount('acct_abc123', 'Shubham', 'aaa.bbb.ccc')),
            size: const Size(320, 568),
            textScale: 1.3);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
        FlutterError.onError = old;
        expect(errors.where((e) => e.exceptionAsString().contains('overflow')), isEmpty,
            reason: errors.map((e) => e.exceptionAsString()).join('\n'));
        for (final e in find.byType(Text).evaluate()) {
          final box = e.renderObject;
          if (box is! RenderBox || !box.hasSize || !box.attached) continue;
          final r = box.localToGlobal(Offset.zero) & box.size;
          if (r.bottom <= 0 || r.top >= 568) continue;
          expect(r.top, greaterThanOrEqualTo(47.5), reason: '$name: "${(e.widget as Text).data}" under the status bar');
          expect(r.right, lessThanOrEqualTo(320.5), reason: '$name: "${(e.widget as Text).data}" off the right edge');
        }
      });
    }
  });
}
