import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/auth/account_api.dart';
import 'package:multiplayer_game/core/auth/authentication_manager.dart';
import 'package:multiplayer_game/core/auth/token_store.dart';
import 'package:multiplayer_game/core/coins/coin_wallet.dart';
import 'package:multiplayer_game/features/coins/coin_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A scripted coins server that credits each view id once, like the real one.
class CoinServer {
  final calls = <String>[];
  final bodies = <Map<String, dynamic>?>[];
  final seen = <String>{};
  int coins = 0, views = 0, wins = 0;
  bool offline = false;
  Map<String, dynamic>? withdrawn;

  Future<(int, Map<String, dynamic>)> call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? bearer,
  }) async {
    calls.add('$method $path');
    bodies.add(body);
    if (offline) throw const AccountException('OFFLINE', '');
    if (bearer != 'aaa.bbb.ccc') {
      return (401, {'ok': false, 'error': 'UNAUTHORIZED'});
    }
    if (path == '/api/coins/ads') {
      for (final v in body!['views'] as List) {
        if (seen.add(v['id'] as String)) {
          coins++;
          views++;
        }
      }
      return (200, {'ok': true, 'coins': coins, 'adViews': views});
    }
    if (path == '/api/coins/withdraw') {
      if (withdrawn != null && withdrawn!['requestId'] == body!['requestId']) {
        return (
          201,
          {
            'ok': true,
            'coins': coins,
            'withdrawal': withdrawn,
            'repeated': true,
          },
        );
      }
      final n = body!['coins'] as int;
      coins -= n;
      withdrawn = {
        'id': 'wd_1',
        'coins': n,
        'rupees': n / 100,
        'upi': 'sh*****@okaxis',
        'status': 'pending',
        'createdAt': 1765000000000,
        'requestId': body['requestId'],
      };
      return (201, {'ok': true, 'coins': coins, 'withdrawal': withdrawn});
    }
    return (
      200,
      {
        'ok': true,
        'coins': coins,
        'adViews': views,
        'onlineWins': wins,
        'coinsRequested': 0,
        'withdrawals': [],
      },
    );
  }

  AccountApi get api => AccountApi(request: call);
  int get adCalls => calls.where((c) => c == 'POST /api/coins/ads').length;
}

Future<(CoinWallet, AuthenticationManager)> wallet(
  CoinServer s, {
  bool signedIn = true,
}) async {
  final auth = AuthenticationManager(
    store: MemoryTokenStore(
      signedIn
          ? const StoredAccount('acct_abc123', 'Shubham', 'aaa.bbb.ccc')
          : null,
    ),
    api: s.api,
  );
  await auth.restore();
  if (!signedIn) await auth.signInAsGuest('Guesty');
  final w = CoinWallet(api: s.api);
  w.attach(auth);
  await pumpAsync();
  return (w, auth);
}

Future<void> pumpAsync() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the rules are 1 coin per Online Win, 100 coins = Rs 1, withdraw from 1000', () {
    expect(CoinRules.coinsPerWin, 1);
    expect(CoinRules.coinsPerRupee, 100);
    expect(CoinRules.minWithdrawCoins, 1000);
    expect(CoinRules.rupees(1250), '\u20B912.50');
    expect(CoinRules.rupees(1000), '\u20B910');
    expect(CoinRules.rupees(7), '\u20B90.07');
    expect(CoinRules.count(1234567), '1,234,567');
    expect(CoinRules.count(999), '999');
  });

  test('guests earn nothing, read nothing and store nothing', () async {
    final s = CoinServer()..coins = 5..wins = 5;
    final (w, _) = await wallet(s, signedIn: false);
    expect(w.active, isFalse);
    await w.refresh(announce: true);
    w.winReported();
    await pumpAsync();
    expect(w.coins, 0);
    expect(w.onlineWins, 0);
    expect(w.earned.value, 0);
    expect(s.calls, isEmpty);
    final p = await SharedPreferences.getInstance();
    expect(p.getKeys().where((k) => k.startsWith('coins_')), isEmpty);
  });

  test('signed in: the phone only reads the balance and Online Wins the server recorded', () async {
    final s = CoinServer()..coins = 12..wins = 5;   // 7 coins from ads before the change stay
    final (w, _) = await wallet(s);
    expect(w.active, isTrue);
    await pumpAsync();
    expect(w.coins, 12);
    expect(w.onlineWins, 5);
    expect(s.adCalls, 0, reason: 'no ad views are sent any more');
  });

  test('after a reported Online Win the new coin is read and announced', () async {
    final s = CoinServer()..coins = 3..wins = 3;
    final (w, _) = await wallet(s);
    await pumpAsync();
    expect(w.earned.value, 0);
    s.coins++;   // the server recorded the win and added its coin
    s.wins++;
    w.winReported();
    await pumpAsync();
    expect(w.coins, 4);
    expect(w.onlineWins, 4);
    expect(w.earned.value, 1);
    await w.refresh();   // a plain refresh does not announce again
    expect(w.earned.value, 1);
    w.dispose();
  });

  test('offline: the last known totals stay on the phone', () async {
    final s = CoinServer()..coins = 8..wins = 8;
    final (w, auth) = await wallet(s);
    await pumpAsync();
    s.offline = true;
    await w.refresh();
    expect(w.coins, 8);
    final w2 = CoinWallet(api: s.api)..attach(auth);
    await pumpAsync();
    expect(w2.coins, 8);
    expect(w2.onlineWins, 8);
    w.dispose();
  });

  test('signing out clears the shown balance', () async {
    final s = CoinServer()..coins = 8..wins = 8;
    final (w, auth) = await wallet(s);
    await pumpAsync();
    expect(w.coins, 8);
    await auth.signOut();
    await pumpAsync();
    expect(w.active, isFalse);
    expect(w.coins, 0);
  });

  test(
    'withdraw: needs 1000 coins, sends whole rupees, a retry reuses the request id',
    () async {
      final s = CoinServer()
        ..coins = 900
        ..views = 900;
      final (w, _) = await wallet(s);
      await w.refresh();
      expect(w.canWithdraw, isFalse);
      expect(w.coinsToMinimum, 100);
      await expectLater(
        w.withdraw('shubham@okaxis'),
        throwsA(
          isA<AccountException>().having(
            (e) => e.code,
            'code',
            'NOT_ENOUGH_COINS',
          ),
        ),
      );
      s.coins = 1250;
      await w.refresh();
      expect(w.withdrawableCoins, 1200);
      s.offline = true;
      await expectLater(
        w.withdraw('shubham@okaxis'),
        throwsA(isA<AccountException>()),
      );
      final firstId = s.bodies.last!['requestId'];
      s.offline = false;
      final r = await w.withdraw('shubham@okaxis');
      expect(s.bodies.last!['requestId'], firstId);
      expect(s.bodies.last!['coins'], 1200);
      expect(r.coins, 1200);
      expect(w.coins, 50);
      expect(w.withdrawals.single.upi, 'sh*****@okaxis');
      // A second request uses a new id (and is refused by the server for lack of coins).
      expect(w.canWithdraw, isFalse);
    },
  );

  testWidgets('home card: guest sees the sign-in prompt and the rate banner', (
    tester,
  ) async {
    final s = CoinServer();
    final (w, _) = (await tester.runAsync(() => wallet(s, signedIn: false)))!;
    var signIn = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoinCard(wallet: w, onOpen: () {}, onSignIn: () => signIn++),
        ),
      ),
    );
    expect(find.text('Earn coins for Online Wins'), findsOneWidget);
    expect(find.textContaining('100 coins = \u20B91'), findsOneWidget);
    expect(find.textContaining('withdrawn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('coin_sign_in')));
    expect(signIn, 1);
  });

  testWidgets('home card: signed in shows balance, rupees, Online Wins and progress', (
    tester,
  ) async {
    final s = CoinServer()
      ..coins = 250
      ..wins = 250;
    final (w, _) = (await tester.runAsync(() => wallet(s)))!;
    await tester.runAsync(w.refresh);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoinCard(wallet: w, onOpen: () {}, onSignIn: () {}),
        ),
      ),
    );
    expect(find.text('250 coins'), findsOneWidget);
    expect(find.textContaining('\u20B92.50'), findsOneWidget);
    expect(find.textContaining('250 Online Wins'), findsOneWidget);
    expect(find.text('750 more coins to withdraw'), findsOneWidget);
    expect(find.text('Coins'), findsOneWidget);
    s.coins = 1300;
    await tester.runAsync(w.refresh);
    await tester.pump();
    expect(find.text('Withdraw'), findsOneWidget);
    expect(find.textContaining('Ready to withdraw'), findsOneWidget);
  });

  testWidgets('"+1 coin" shows after the ad has closed', (tester) async {
    final s = CoinServer();
    final (w, _) = (await tester.runAsync(() => wallet(s)))!;
    var adOpen = true;
    await tester.pumpWidget(
      MaterialApp(
        home: CoinToastLayer(
          wallet: w,
          adShowing: () => adOpen,
          child: const Scaffold(),
        ),
      ),
    );
    w.earned.value++;
    await tester.pump(const Duration(seconds: 2));
    expect(
      find.byKey(const Key('coin_toast')),
      findsNothing,
      reason: 'ad still on screen',
    );
    adOpen = false;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('+1 coin'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('coin_toast')), findsNothing);
  });

}
