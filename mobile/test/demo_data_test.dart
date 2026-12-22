import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/auth/account_api.dart';
import 'package:multiplayer_game/core/debug/demo_data.dart';
import 'package:multiplayer_game/core/ui/components.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The debug-only worst-case / empty data switch (break-ui).
void main() {
  final calls = <String>[];
  late AccountApi api;

  setUp(() {
    calls.clear();
    DemoDataSwitch.mode.value = DemoData.real;
    SharedPreferences.setMockInitialValues({});
    api = AccountApi(request: (m, p, {body, bearer}) async {
      calls.add('$m $p');
      if (p.startsWith('/api/coins')) {
        return (200, {'ok': true, 'coins': 5, 'adViews': 0});
      }
      return (200, {'ok': true, 'top': <Object>[], 'me': null});
    });
  });
  tearDown(() => DemoDataSwitch.mode.value = DemoData.real);

  test('off by default: the real server answers', () async {
    expect(DemoDataSwitch.active, isFalse);
    expect(DemoDataSwitch.reply('GET', '/api/coins'), isNull);
    expect((await api.coins('t')).coins, 5);
    expect(calls, ['GET /api/coins']);
  });

  test('worst case: long names, huge counts, a far-down rank', () async {
    DemoDataSwitch.mode.value = DemoData.worst;
    final board = await api.leaderboard(token: 't');
    expect(board.top, isNotEmpty);
    expect(board.top.map((r) => r.username.length).reduce((a, b) => a > b ? a : b), 20);
    expect(board.top.first.wins, 999999);
    expect(board.me!.rank, 1284);
    final coins = await api.coins('t');
    expect(coins.coins, 999999);
    expect(coins.withdrawals, isNotEmpty);
    expect(calls, isEmpty);
  });

  test('empty: no rows and no coins', () async {
    DemoDataSwitch.mode.value = DemoData.empty;
    expect((await api.leaderboard(token: 't')).top, isEmpty);
    expect((await api.coins('t')).coins, 0);
    expect(calls, isEmpty);
  });

  test('only reads are replaced: writes still reach the server', () {
    DemoDataSwitch.mode.value = DemoData.worst;
    expect(DemoDataSwitch.reply('POST', '/api/coins/withdraw'), isNull);
    expect(DemoDataSwitch.reply('POST', '/api/auth/login'), isNull);
    expect(DemoDataSwitch.reply('GET', '/api/account'), isNull);
  });

  testWidgets('settings shows the picker in debug builds', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: Center(
                    child: TextButton(
                        onPressed: () => showSettingsSheet(context),
                        child: const Text('open')))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('demo_worst')));
    await tester.tap(find.byKey(const Key('demo_worst')));
    await tester.pumpAndSettle();
    expect(DemoDataSwitch.mode.value, DemoData.worst);
  });
}
