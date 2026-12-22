import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/auth/account_api.dart';
import 'package:multiplayer_game/core/auth/authentication_manager.dart';
import 'package:multiplayer_game/core/auth/token_store.dart';
import 'package:multiplayer_game/core/coins/coin_wallet.dart';
import 'package:multiplayer_game/core/network/socket_manager.dart';
import 'package:multiplayer_game/core/room/room_manager.dart';
import 'package:multiplayer_game/features/coins/coin_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A coins server whose balance only changes when the test says the server credited a win.
class Srv {
  int coins = 10, wins = 4, reads = 0;
  Future<(int, Map<String, dynamic>)> call(String m, String p,
      {Map<String, dynamic>? body, String? bearer}) async {
    if (p == '/api/coins') {
      reads++;
      return (200, {'ok': true, 'coins': coins, 'adViews': 0, 'onlineWins': wins, 'coinsRequested': 0, 'withdrawals': []});
    }
    return (404, {'ok': false});
  }
}

class EventSocket extends SocketManager {
  final stream = StreamController<SocketEvent>.broadcast();
  @override
  Stream<SocketEvent> get events => stream.stream;
  @override
  Future<void> connect(String url, String token) async {}
}

Future<void> pump() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<(CoinWallet, AuthenticationManager)> signedIn(Srv s) async {
  final auth = AuthenticationManager(
    store: MemoryTokenStore(const StoredAccount('acct_abc123', 'Shubham', 'aaa.bbb.ccc')),
    api: AccountApi(request: s.call),
  );
  await auth.restore();
  final w = CoinWallet(api: AccountApi(request: s.call))..attach(auth);
  await pump();
  return (w, auth);
}

Map<String, dynamic> roomJson(String status) => {
      'code': 'ABCD',
      'gameType': 'memory',
      'hostId': 'h',
      'status': status,
      'maxPlayers': 2,
      'players': [
        {'userId': 'h', 'username': 'Host', 'ready': true, 'connected': true},
        {'userId': 'g', 'username': 'Guest', 'ready': true, 'connected': true},
      ],
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a loss or a refused win: the balance is re-read but no coin is announced', () async {
    final s = Srv();
    final (w, _) = await signedIn(s);
    expect(w.coins, 10);
    final before = s.reads;
    w.winReported();
    await pump();
    expect(s.reads, greaterThan(before), reason: 'the balance is read again');
    expect(w.coins, 10);
    expect(w.earned.value, 0, reason: 'nothing credited, so no "+1 coin"');
    w.dispose();
  });

  test('a credited win shows in the total right after the re-read, and is announced once', () async {
    final s = Srv();
    final (w, _) = await signedIn(s);
    s.coins = 11;
    s.wins = 5;
    w.winReported();
    await pump();
    expect(w.coins, 11);
    expect(w.onlineWins, 5);
    expect(w.earned.value, 1);
    await w.refresh(announce: true);   // the later follow-up read finds nothing new
    expect(w.earned.value, 1);
    w.dispose();
  });

  test('a coin credited a moment after the first read is caught by the follow-up read', () async {
    final s = Srv();
    final (w, _) = await signedIn(s);
    w.winReported();
    await pump();
    expect(w.coins, 10);
    s.coins = 11;   // the server finished crediting after the first read
    s.wins = 5;
    await w.refresh(announce: true);   // what the 4 second follow-up does
    expect(w.coins, 11);
    expect(w.earned.value, 1);
    w.dispose();
  });

  test('guests never read or announce coins', () async {
    final s = Srv();
    final auth = AuthenticationManager(store: MemoryTokenStore(null), api: AccountApi(request: s.call));
    await auth.restore();
    await auth.signInAsGuest('Guesty');
    final w = CoinWallet(api: AccountApi(request: s.call))..attach(auth);
    await pump();
    w.winReported();
    await pump();
    expect(s.reads, 0);
    expect(w.earned.value, 0);
    w.dispose();
  });

  test('the room tells the app once when its game finishes', () async {
    final socket = EventSocket();
    var finished = 0;
    final rooms = RoomManager(socket, onMatchFinished: () => finished++);
    socket.stream.add(SocketEvent('room_state', roomJson('lobby')));
    socket.stream.add(SocketEvent('room_state', roomJson('playing')));
    await pump();
    expect(finished, 0);
    socket.stream.add(SocketEvent('room_state', roomJson('finished')));
    await pump();
    expect(finished, 1);
    socket.stream.add(SocketEvent('room_state', roomJson('finished')));   // a repeat of the same state
    await pump();
    expect(finished, 1);
    socket.stream.add(SocketEvent('room_state', roomJson('lobby')));
    socket.stream.add(SocketEvent('room_state', roomJson('playing')));
    socket.stream.add(SocketEvent('room_state', roomJson('finished')));   // the next game
    await pump();
    expect(finished, 2);
    rooms.dispose();
    await socket.stream.close();
  });

  testWidgets('"+1 coin" appears only when the balance really went up', (tester) async {
    final s = Srv();
    final (w, _) = (await tester.runAsync(() => signedIn(s)))!;
    await tester.pumpWidget(MaterialApp(home: CoinToastLayer(wallet: w, child: const Scaffold())));
    await tester.runAsync(() async {
      w.winReported();
      await pump();
      await Future<void>.delayed(const Duration(milliseconds: 700));
    });
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('+1 coin'), findsNothing, reason: 'no credit, no note');
    s.coins = 11;
    await tester.runAsync(() async {
      await w.refresh(announce: true);
      await Future<void>.delayed(const Duration(milliseconds: 700));   // the note waits 400 ms
    });
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('+1 coin'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2600)));
    await tester.pump(const Duration(milliseconds: 400));
    w.dispose();
  });
}
