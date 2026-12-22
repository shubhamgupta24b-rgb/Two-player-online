import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/config.dart';
import 'package:multiplayer_game/core/auth/account_api.dart';
import 'package:multiplayer_game/core/auth/authentication_manager.dart';
import 'package:multiplayer_game/core/auth/token_store.dart';
import 'package:multiplayer_game/core/ui/app_ui.dart';
import 'package:multiplayer_game/features/leaderboard/contest_info.dart';
import 'package:multiplayer_game/features/leaderboard/leaderboard_screen.dart';
import 'package:multiplayer_game/features/local_games/shell/local_game_info.dart';
import 'package:multiplayer_game/features/local_games/shell/local_game_shell.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'shell_helpers.dart';

class _Server {
  final calls = <String>[];
  final bodies = <Map<String, dynamic>?>[];
  final bearers = <String?>[];
  (int, Map<String, dynamic>) Function(String m, String p, Map<String, dynamic>? b) reply;
  _Server(this.reply);
  Future<(int, Map<String, dynamic>)> call(String method, String path,
      {Map<String, dynamic>? body, String? bearer}) async {
    calls.add('$method $path');
    bodies.add(body);
    bearers.add(bearer);
    return reply(method, path, body);
  }

  AccountApi get api => AccountApi(request: call);
}

Map<String, dynamic> _board({bool bots = true, bool withMine = true}) => {
      'ok': true,
      'contest': {'endsAt': '2026-12-31T18:30:00.000Z', 'timeZone': 'Asia/Kolkata', 'frozen': false, 'prizeRanks': 3},
      'top': [
        {'rank': 1, 'username': 'alpha', 'wins': 9},
        {'rank': 2, 'username': 'Shubham', 'wins': 4},
      ],
      'me': {'username': 'Shubham', 'wins': 4, 'rank': 2},
      if (withMine) 'mine': {'online': 1, 'bots': 3},
      if (bots) 'features': {'botWins': true},
    };

Future<AuthenticationManager> _app(WidgetTester tester, Widget home, _Server server, {bool signedIn = true}) async {
  tester.view.physicalSize = const Size(411, 914);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'uid': 'g1', 'name': 'Guest'});
  final auth = AuthenticationManager(
      store: signedIn ? MemoryTokenStore(const StoredAccount('acct_abc123', 'Shubham', 'aaa.bbb.ccc')) : MemoryTokenStore(),
      api: server.api);
  await tester.runAsync(auth.restore);
  await tester.pumpWidget(ChangeNotifierProvider.value(
      value: auth, child: MaterialApp(theme: buildAppTheme(), home: home)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return auth;
}

/// A tiny 2-player game with a computer opponent: one button ends the match.
LocalGameInfo _fake({required List<int> result}) => LocalGameInfo(
      id: 'fake_duel',
      title: 'Fake Duel',
      emoji: 'X',
      color: Colors.teal,
      tagline: 't',
      rules: const ['r'],
      scoreUnit: 'points',
      splitScreen: false,
      bot: (g, seat, now) {},
      play: (players, onFinished) => Center(
          child: ElevatedButton(onPressed: () => onFinished(result), child: const Text('FINISH'))),
    );

void main() {
  setUp(() => AppConfig.mode = ServerMode.online);

  group('API', () {
    test('reportBotWin sends game, players and duration with the token, and never throws', () async {
      final s = _Server((m, p, b) => (200, {'ok': true, 'counted': true, 'wins': 3}));
      expect(await s.api.reportBotWin('t.t.t', game: 'chess', players: 2, durationMs: 61000), isTrue);
      expect(s.calls.single, 'POST /api/wins/bot');
      expect(s.bodies.single, {'game': 'chess', 'players': 2, 'durationMs': 61000});
      expect(s.bearers.single, 't.t.t');
      final refused = _Server((m, p, b) => (200, {'ok': true, 'counted': false, 'reason': 'TOO_FAST'}));
      expect(await refused.api.reportBotWin('t', game: 'chess', players: 2, durationMs: 5), isFalse);
      final oldServer = _Server((m, p, b) => (404, <String, dynamic>{}));
      expect(await oldServer.api.reportBotWin('t', game: 'chess', players: 2, durationMs: 60000), isFalse,
          reason: 'a server without the endpoint is not an error');
      final offline = AccountApi(request: (m, p, {body, bearer}) async => throw const AccountException('OFFLINE', ''));
      expect(await offline.reportBotWin('t', game: 'chess', players: 2, durationMs: 60000), isFalse);
    });

    test('leaderboard JSON: bot-win support and my split are optional', () {
      final d = LeaderboardData.fromJson(_board());
      expect(d.botWinsCounted, isTrue);
      expect((d.myOnline, d.myBots), (1, 3));
      final old = LeaderboardData.fromJson(_board(bots: false, withMine: false));
      expect(old.botWinsCounted, isFalse);
      expect(old.myBots, isNull);
      expect(LeaderboardData.fromJson(const {'ok': true}).botWinsCounted, isFalse);
    });
  });

  group('Leaderboard screen', () {
    testWidgets('shows how ranking works, and my split when the server sends it', (tester) async {
      final s = _Server((m, p, b) => (200, _board()));
      await _app(tester, const LeaderboardScreen(), s);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(find.byKey(const Key('how_ranking_works')), findsOneWidget);
      expect(find.text(ContestInfo.howRankingWorks), findsOneWidget);
      expect(ContestInfo.howRankingWorks, contains('each game you win while signed in and online counts'));
      expect(find.text('1 against players, 3 against bots'), findsOneWidget);
      expect(find.text('Rank #2 with 4 Online Wins'), findsOneWidget);
      expect(find.byKey(const Key('bot_wins_pending')), findsNothing);
    });

    testWidgets('an older server: board still works, a note says bot wins are coming', (tester) async {
      final s = _Server((m, p, b) => (200, _board(bots: false, withMine: false)));
      await _app(tester, const LeaderboardScreen(), s);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(find.text('alpha'), findsOneWidget);
      expect(find.byKey(const Key('bot_wins_pending')), findsOneWidget);
      expect(find.byKey(const Key('my_split')), findsNothing);
    });
  });

  group('Reporting wins against the computer', () {
    Future<_Server> play(WidgetTester tester, {required List<int> result, bool signedIn = true}) async {
      final s = _Server((m, p, b) => (200, {'ok': true, 'counted': true, 'wins': 1}));
      await _app(tester, LocalGameShell(game: _fake(result: result)), s, signedIn: signedIn);
      await toggleComputer(tester, 1);
      await tapStart(tester);
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('FINISH'));
      await tester.pump(const Duration(milliseconds: 200));
      return s;
    }

    testWidgets('signed in, beat the computer: one report', (tester) async {
      final s = await play(tester, result: [3, 1]);
      expect(s.calls, ['POST /api/wins/bot']);
      expect(s.bodies.single!['game'], 'fake_duel');
      expect(s.bodies.single!['players'], 2);
      expect(s.bearers.single, 'aaa.bbb.ccc');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('lost or drew: nothing is reported', (tester) async {
      final lost = await play(tester, result: [1, 3]);
      expect(lost.calls, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('guests are not ranked: nothing is reported', (tester) async {
      final s = await play(tester, result: [3, 1], signedIn: false);
      expect(s.calls, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });
}