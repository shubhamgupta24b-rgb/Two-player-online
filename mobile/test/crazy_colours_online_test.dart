// Crazy Colours and Crazy Colours: No Mercy over Play online and Same Wi-Fi:
// the host's engine, what each phone receives (only its own hand), moves from
// the right player only, the turn clock that keeps a room moving, the online
// table, and the catalog / Same Wi-Fi wiring.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/lan/lan_host.dart';
import 'package:multiplayer_game/core/lan/lan_rooms.dart';
import 'package:multiplayer_game/core/lan/lan_server.dart';
import 'package:multiplayer_game/core/network/socket_manager.dart';
import 'package:multiplayer_game/features/guess_person/models/gp_player.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours/crazy_colours_game.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours/crazy_colours_online.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours_no_mercy/no_mercy_game.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours_no_mercy/no_mercy_online.dart';
import 'package:multiplayer_game/features/local_games/online/relay_play.dart';
import 'package:multiplayer_game/games/game_catalog.dart';
import 'package:multiplayer_game/games/game_module.dart';

Map<String, dynamic> roundTrip(Map<String, dynamic> s) =>
    jsonDecode(jsonEncode(s)) as Map<String, dynamic>;

/// What the relay (internet server or Same Wi-Fi host) hands one seat.
Map<String, dynamic> copyFor(
  Map<String, dynamic> wire,
  List<Map<String, dynamic>> views,
  int seat,
) => roundTrip({...wire, '_seat': views[seat]});

const _secretKeys = {'hands', 'draw', 'discard', 'aside', 'drawn', 'hidden'};

final ccDeck = buildCrazyColoursDeck();
final nmDeck = buildNoMercyDeck();
CcCard cc(CcFace f, [CcColour? c]) =>
    ccDeck.firstWhere((x) => x.face == f && x.colour == c);
NmCard nm(NmFace f, [NmColour? c]) =>
    nmDeck.firstWhere((x) => x.face == f && x.colour == c);

/// Puts [l]'s game at the start of [seat]'s turn with [hand], colour [colour].
void ccTurn(CcOnlineLogic l, int seat, List<CcCard> hand, CcColour colour) {
  final g = l.game;
  g.players[seat].hand = [...hand];
  g.current = seat;
  g.phase = CcPhase.play;
  g.chooser = null;
  g.drawnCardId = null;
  g.catchable = null;
  g.activeColour = colour;
}

void nmTurn(NmOnlineLogic l, int seat, List<NmCard> hand, NmColour colour) {
  final g = l.game;
  g.players[seat].hand = [...hand];
  g.current = seat;
  g.phase = NmPhase.play;
  g.chooser = null;
  g.pendingDraw = 0;
  g.lastDrawValue = 0;
  g.catchable = null;
  g.activeColour = colour;
}

void phone(WidgetTester tester, [Size size = const Size(411, 914)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget host(Widget Function(BuildContext) child) => MaterialApp(
  home: Scaffold(body: Builder(builder: child)),
);

void main() {
  group('Crazy Colours online: what each phone receives', () {
    test('the public table carries no hand, draw pile or secret', () {
      final l = CcOnlineLogic(4, rng: Random(1));
      final wire = roundTrip(ccWire(l));
      expect(wire.keys.toSet().intersection(_secretKeys), isEmpty);
      expect(wire['counts'], [7, 7, 7, 7]);
      expect(wire['top'], l.game.top.id);
      expect(wire['colour'], l.game.activeColour.index);
      expect(wire['turn'], l.game.current);
      expect(wire['dir'], 1);
    });

    test('each seat view is exactly that seat\'s own hand', () {
      final l = CcOnlineLogic(5, rng: Random(2));
      final views = ccSeatViews(l);
      expect(views.length, 5);
      for (var i = 0; i < 5; i++) {
        expect(views[i]['hand'], [
          for (final c in l.game.players[i].hand) c.id,
        ]);
        expect(views[i].keys.toSet(), {'hand'});
      }
    });

    test(
      'a guest loads its own hand and only card counts for everyone else',
      () {
        final l = CcOnlineLogic(4, rng: Random(3));
        final wire = ccWire(l), views = ccSeatViews(l);
        for (var me = 0; me < 4; me++) {
          final copy = copyFor(wire, views, me);
          // The copy a phone receives holds no other seat's cards.
          expect((copy['_seat'] as Map)['hand'], views[me]['hand']);
          final guest = CcOnlineLogic(4)..isGuest = true;
          ccLoad(guest, copy, me);
          final g = guest.game;
          expect([for (final c in g.players[me].hand) c.id], views[me]['hand']);
          for (var o = 0; o < 4; o++) {
            expect(g.players[o].hand.length, l.game.players[o].hand.length);
            if (o != me) {
              expect(
                g.players[o].hand.every((c) => c.id == ccHiddenCard.id),
                isTrue,
              );
            }
          }
          expect(g.top.id, l.game.top.id);
          expect(g.activeColour, l.game.activeColour);
          expect(g.current, l.game.current);
          expect(g.drawPile.length, l.game.drawPile.length);
        }
      },
    );

    test('the card you just drew is only in your own view', () {
      final l = CcOnlineLogic(3, rng: Random(4));
      final red7 = cc(CcFace.n7, CcColour.red);
      ccTurn(l, 0, [cc(CcFace.n1, CcColour.blue)], CcColour.red);
      l.game.drawPile.add(red7);
      ccApply(l, 0, 'draw', const []);
      expect(l.game.phase, CcPhase.drawnDecision);
      final views = ccSeatViews(l), wire = ccWire(l);
      expect(views[0]['drawn'], red7.id);
      expect(views[1].containsKey('drawn'), isFalse);
      expect(views[2].containsKey('drawn'), isFalse);
      expect(wire.containsKey('drawn'), isFalse);
      final guest = CcOnlineLogic(3)..isGuest = true;
      ccLoad(guest, copyFor(wire, views, 0), 0);
      expect(guest.game.drawnCardId, red7.id);
      ccLoad(guest, copyFor(wire, views, 1), 1);
      expect(guest.game.drawnCardId, isNull);
      // Only the drawer can keep it.
      ccApply(l, 1, 'keep', const []);
      expect(l.game.phase, CcPhase.drawnDecision);
      ccApply(l, 0, 'keep', const []);
      expect(l.game.phase, CcPhase.play);
      expect(l.game.current, isNot(0));
    });

    test(
      'Wild Draw Four: the challenge is public, whether it was legal is not',
      () {
        final l = CcOnlineLogic(3, rng: Random(5));
        final wd4 = cc(CcFace.wildDraw4);
        final red5 = cc(CcFace.n5, CcColour.red),
            blue3 = cc(CcFace.n3, CcColour.blue);
        ccTurn(l, 0, [wd4, red5, blue3], CcColour.red);
        ccApply(l, 0, 'play', [wd4.id]);
        expect(l.game.phase, CcPhase.chooseColour);
        ccApply(l, 1, 'colour', [CcColour.green.index]); // not their choice
        expect(l.game.phase, CcPhase.chooseColour);
        ccApply(l, 0, 'colour', [CcColour.green.index]);
        expect(l.game.phase, CcPhase.challenge);
        final wire = roundTrip(ccWire(l));
        expect(wire['offender'], 0);
        expect(wire['chooser'], l.game.nextSeat(0));
        expect(jsonEncode(wire).contains('guilty'), isFalse);
        for (final v in ccSeatViews(l)) {
          expect(v.containsKey('guilty'), isFalse);
        }
        final victim = l.game.chooser!;
        ccApply(l, 0, 'challenge', [true]); // the offender can't answer
        expect(l.game.phase, CcPhase.challenge);
        ccApply(l, victim, 'challenge', [true]);
        // Guilty (they held a red): the offender draws 4, the victim plays on.
        expect(l.game.players[0].hand.length, 6);
        expect(l.game.current, victim);
        expect(l.game.phase, CcPhase.play);
      },
    );

    test('ONE!: a forgotten call can be caught, but not by yourself', () {
      final l = CcOnlineLogic(3, rng: Random(6));
      final g = l.game;
      g.players[0].hand = [cc(CcFace.n4, CcColour.yellow)];
      g.players[0].declared = false;
      g.catchable = 0;
      ccApply(l, 0, 'catch', const []);
      expect(g.players[0].hand.length, 1);
      ccApply(l, 2, 'catch', const []);
      expect(g.players[0].hand.length, 3);
      expect(g.catchable, isNull);
      // Calling ONE! in time is public.
      g.players[1].hand = [cc(CcFace.n9, CcColour.green)];
      ccApply(l, 1, 'one', const []);
      expect(roundTrip(ccWire(l))['one'][1], isTrue);
    });

    test('the host only plays moves for the player whose turn it is', () {
      final l = CcOnlineLogic(4, rng: Random(7));
      final g = l.game;
      final wild = cc(CcFace.wild);
      ccTurn(l, 2, [wild, cc(CcFace.n2, CcColour.red)], CcColour.blue);
      final before = jsonEncode(ccSave(l));
      for (final from in [0, 1, 3, -1, 9]) {
        ccApply(l, from, 'play', [wild.id]);
        ccApply(l, from, 'draw', const []);
      }
      ccApply(l, 2, 'nonsense', const []);
      ccApply(l, 2, 'play', [9999]); // not in their hand
      expect(jsonEncode(ccSave(l)), before);
      ccApply(l, 2, 'play', [wild.id]);
      expect(g.phase, CcPhase.chooseColour);
      ccApply(l, 2, 'colour', [99]); // junk colour
      expect(g.phase, CcPhase.chooseColour);
      ccApply(l, 2, 'colour', [CcColour.yellow.index]);
      expect(g.activeColour, CcColour.yellow);
      expect(g.current, g.nextSeat(2));
    });

    test('a guest\'s taps are sent to the host, not played locally', () {
      final guest = CcOnlineLogic(3, rng: Random(8))..isGuest = true;
      final sent = <List<Object?>>[];
      guest.sendToHost = (n, a) => sent.add([n, ...a]);
      final before = jsonEncode(ccSave(guest));
      final id = guest.game.players[0].hand.first.id;
      expect(guest.game.play(0, id), isTrue);
      expect(guest.game.draw(0), isTrue);
      expect(guest.game.chooseColour(0, CcColour.blue), isTrue);
      expect(guest.game.answerChallenge(0, challenge: true), isTrue);
      expect(guest.game.callOne(0), isTrue);
      expect(guest.game.catchOne(0), isTrue);
      expect(guest.game.keepDrawn(0), isTrue);
      expect(sent, [
        ['play', id],
        ['draw'],
        ['colour', CcColour.blue.index],
        ['challenge', true],
        ['one'],
        ['catch'],
        ['keep'],
      ]);
      expect(jsonEncode(ccSave(guest)), before);
    });

    test(
      'nobody can stall the room: the turn clock plays for slow players',
      () {
        final l = CcOnlineLogic(4, rng: Random(9));
        var t = 0, changes = 0;
        l.addListener(() => changes++);
        l.update(t);
        for (var i = 0; i < 3000 && !l.finished; i++) {
          t += ccOnlineTurnMs + 1;
          l.update(t);
        }
        expect(l.finished, isTrue);
        expect(l.scores.where((s) => s > 0).length, 1);
        expect(changes, greaterThan(0));
      },
    );

    test('the clock counts down and resets after every move', () {
      final l = CcOnlineLogic(2, rng: Random(10));
      l.update(0);
      l.update(12000);
      expect(l.turnSecondsLeft, 18);
      final seat = l.game.current;
      ccApply(l, seat, 'draw', const []);
      expect(l.turnSecondsLeft, 30);
      l.update(13000);
      expect(l.turnSecondsLeft, 30);
      // Guests never run the clock or play for anyone.
      final guest = CcOnlineLogic(2, rng: Random(11))..isGuest = true;
      final before = jsonEncode(ccSave(guest));
      guest.update(0);
      guest.update(999999);
      expect(jsonEncode(ccSave(guest)), before);
    });

    test('the winner and points reach every phone', () {
      final l = CcOnlineLogic(3, rng: Random(12));
      final last = cc(CcFace.n8, CcColour.red);
      ccTurn(l, 1, [last], CcColour.red);
      l.game.players[1].declared = true;
      ccApply(l, 1, 'play', [last.id]);
      expect(l.finished, isTrue);
      final pts = l.game.winnerPoints();
      final guest = CcOnlineLogic(3)..isGuest = true;
      ccLoad(guest, copyFor(ccWire(l), ccSeatViews(l), 2), 2);
      expect(guest.finished, isTrue);
      expect(guest.scores, [0, max(1, pts), 0]);
      expect(guest.scores, l.scores);
    });
  });

  group('Crazy Colours: No Mercy online', () {
    test('the public table carries no hand and each view is its own hand', () {
      final l = NmOnlineLogic(4, rng: Random(21));
      final wire = roundTrip(nmWire(l));
      expect(wire.keys.toSet().intersection(_secretKeys), isEmpty);
      expect(wire['counts'], [7, 7, 7, 7]);
      expect(wire['out'], [false, false, false, false]);
      final views = nmSeatViews(l);
      for (var i = 0; i < 4; i++) {
        expect(views[i], {
          'hand': [for (final c in l.game.players[i].hand) c.id],
        });
        final guest = NmOnlineLogic(4)..isGuest = true;
        nmLoad(guest, copyFor(nmWire(l), views, i), i);
        expect([
          for (final c in guest.game.players[i].hand) c.id,
        ], views[i]['hand']);
        for (var o = 0; o < 4; o++) {
          if (o == i) continue;
          expect(
            guest.game.players[o].hand.every((c) => c.id == nmHiddenCard.id),
            isTrue,
          );
        }
      }
    });

    test(
      '7 swap: only the player of the 7 picks, and hands go to new owners',
      () {
        final l = NmOnlineLogic(3, rng: Random(22));
        final g = l.game;
        final seven = nm(NmFace.n7, NmColour.red);
        final b1 = nm(NmFace.n1, NmColour.blue),
            b2 = nm(NmFace.n2, NmColour.blue);
        nmTurn(l, 0, [seven, b1, b2], NmColour.red);
        final theirs = [for (final c in g.players[2].hand) c.id];
        nmApply(l, 0, 'play', [seven.id]);
        expect(g.phase, NmPhase.chooseSwapTarget);
        expect(roundTrip(nmWire(l))['chooser'], 0);
        nmApply(l, 1, 'swap', [2]);
        nmApply(l, 0, 'swap', [0]); // not yourself
        nmApply(l, 0, 'swap', [7]); // no such seat
        expect(g.phase, NmPhase.chooseSwapTarget);
        nmApply(l, 0, 'swap', [2]);
        final views = nmSeatViews(l);
        expect(views[0]['hand'], theirs);
        expect(views[2]['hand'], [b1.id, b2.id]);
        expect(g.phase, NmPhase.play);
      },
    );

    test('0 pass: every hand moves on, and each phone gets its new hand', () {
      final l = NmOnlineLogic(3, rng: Random(23));
      final g = l.game;
      final zero = nm(NmFace.n0, NmColour.green);
      nmTurn(l, 0, [zero, nm(NmFace.n3, NmColour.blue)], NmColour.green);
      final h1 = [for (final c in g.players[1].hand) c.id];
      nmApply(l, 0, 'play', [zero.id]);
      final views = nmSeatViews(l);
      expect(views[1]['hand'], [nm(NmFace.n3, NmColour.blue).id]);
      expect(views[2]['hand'], h1);
    });

    test('stacking: answer a draw card or take the whole stack', () {
      final l = NmOnlineLogic(3, rng: Random(24));
      final g = l.game;
      final p2 = nm(NmFace.draw2, NmColour.red);
      final p4 = nm(NmFace.draw4, NmColour.blue);
      nmTurn(l, 0, [p2, nm(NmFace.n5, NmColour.red)], NmColour.red);
      g.players[1].hand = [p4, nm(NmFace.n6, NmColour.yellow)];
      nmApply(l, 0, 'play', [p2.id]);
      expect(g.pendingDraw, 2);
      expect(roundTrip(nmWire(l))['stack'], 2);
      nmApply(l, 1, 'draw', const []); // no drawing on a stack
      expect(g.pendingDraw, 2);
      nmApply(l, 1, 'play', [p4.id]);
      expect(g.pendingDraw, 6);
      final victim = g.current;
      final before = g.players[victim].hand.length;
      nmApply(l, (victim + 1) % 3, 'take', const []); // not theirs to take
      expect(g.pendingDraw, 6);
      nmApply(l, victim, 'take', const []);
      expect(g.pendingDraw, 0);
      expect(g.players[victim].hand.length, before + 6);
    });

    test('Mercy Rule knock-outs are public and the room plays on', () {
      final l = NmOnlineLogic(3, rng: Random(25));
      final g = l.game;
      g.players[1].hand = [for (var i = 0; i < 24; i++) nmDeck[i]];
      final ten = nm(NmFace.wildDraw10);
      nmTurn(l, 0, [ten, nm(NmFace.n1, NmColour.red)], NmColour.red);
      g.direction = 1;
      nmApply(l, 0, 'play', [ten.id]);
      nmApply(l, 0, 'colour', [NmColour.red.index]);
      expect(g.current, 1);
      nmApply(l, 1, 'take', const []);
      expect(g.players[1].eliminated, isTrue);
      final wire = roundTrip(nmWire(l));
      expect(wire['out'], [false, true, false]);
      expect(wire['counts'][1], 0);
      expect(g.isOver, isFalse);
      final guest = NmOnlineLogic(3)..isGuest = true;
      nmLoad(guest, copyFor(nmWire(l), nmSeatViews(l), 2), 2);
      expect(guest.game.players[1].eliminated, isTrue);
    });

    test('a guest\'s taps are sent to the host, not played locally', () {
      final guest = NmOnlineLogic(3, rng: Random(26))..isGuest = true;
      final sent = <List<Object?>>[];
      guest.sendToHost = (n, a) => sent.add([n, ...a]);
      final before = jsonEncode(nmSave(guest));
      final id = guest.game.players[1].hand.first.id;
      guest.game.play(1, id);
      guest.game.draw(1);
      guest.game.takeStack(1);
      guest.game.chooseColour(1, NmColour.yellow);
      guest.game.chooseSwapTarget(1, 2);
      guest.game.callOne(1);
      guest.game.catchOne(1);
      expect(sent, [
        ['play', id],
        ['draw'],
        ['take'],
        ['colour', NmColour.yellow.index],
        ['swap', 2],
        ['one'],
        ['catch'],
      ]);
      expect(jsonEncode(nmSave(guest)), before);
    });

    test(
      'nobody can stall the room: the turn clock plays for slow players',
      () {
        for (final n in [2, 3, 4]) {
          final l = NmOnlineLogic(n, rng: Random(30 + n));
          var t = 0;
          l.update(t);
          for (var i = 0; i < 6000 && !l.finished; i++) {
            t += nmOnlineTurnMs + 1;
            l.update(t);
          }
          expect(l.finished, isTrue, reason: '$n players');
          expect(l.scores.where((s) => s > 0).length, 1);
        }
      },
    );

    test('full state survives host -> JSON -> host', () {
      final l = NmOnlineLogic(4, rng: Random(27));
      var t = 0;
      l.update(t);
      for (var i = 0; i < 25; i++) {
        t += nmOnlineTurnMs + 1;
        l.update(t);
      }
      final saved = roundTrip(nmSave(l));
      final copy = NmOnlineLogic(4);
      nmLoad(copy, saved, -1);
      expect(roundTrip(nmSave(copy)), saved);
    });
  });

  group('Same Wi-Fi host', () {
    test('both games are offered with their player counts', () {
      final games = {for (final g in LanHost.games) g.id: g};
      expect(
        [
          games['crazy_colours']!.minPlayers,
          games['crazy_colours']!.maxPlayers,
        ],
        [2, 6],
      );
      expect(
        [
          games['crazy_colours_no_mercy']!.minPlayers,
          games['crazy_colours_no_mercy']!.maxPlayers,
        ],
        [2, 4],
      );
    });

    for (final id in ['crazy_colours', 'crazy_colours_no_mercy']) {
      test('$id: each phone receives only its own hand', () {
        final players = ['h', 'p', 'q'];
        final relay = LanRelay(id, players, {
          for (final u in players) u: u,
        }, 'h');
        final Map<String, dynamic> wire;
        final List<Map<String, dynamic>> views;
        if (id == 'crazy_colours') {
          final l = CcOnlineLogic(3, rng: Random(40));
          wire = ccWire(l);
          views = ccSeatViews(l);
        } else {
          final l = NmOnlineLogic(3, rng: Random(41));
          wire = nmWire(l);
          views = nmSeatViews(l);
        }
        relay.action(
          'h',
          'relay:state',
          roundTrip({'state': wire, 'views': views, 'ack': 0}),
        );
        for (var seat = 0; seat < 3; seat++) {
          final st = roundTrip(relay.publicState(players[seat]));
          final state = st['state'] as Map;
          expect(state['_seat'], views[seat]);
          expect(state.containsKey('hands'), isFalse);
        }
        // An outsider gets the table and no hand.
        expect(
          (relay.publicState('zz')['state'] as Map).containsKey('_seat'),
          isFalse,
        );
        // A bad publication changes nothing.
        final before = jsonEncode(relay.publicState('p'));
        for (final bad in [
          views.sublist(0, 2),
          [...views, views[0]],
          [views[0], 5, views[2]],
          'x',
        ]) {
          expect(
            () => relay.action('h', 'relay:state', {
              'state': {...wire, 'turn': 2},
              'views': bad,
            }),
            throwsA(isA<LanError>()),
          );
        }
        expect(jsonEncode(relay.publicState('p')), before);
        expect(
          () => relay.action('p', 'relay:state', {'state': wire}),
          throwsA(isA<LanError>()),
        );
      });
    }
  });

  group('rooms: catalog, Create Room, Quick Play and the lobby', () {
    test('both games are CARDS games with the right player counts', () {
      final std = gameCatalog.singleWhere((g) => g.id == 'crazy_colours');
      final nmc = gameCatalog.singleWhere(
        (g) => g.id == 'crazy_colours_no_mercy',
      );
      expect(std.category, GameCategory.cards);
      expect(nmc.category, GameCategory.cards);
      expect([std.minPlayers, std.maxPlayers, std.playersLabel], [2, 6, '2–6']);
      expect([nmc.minPlayers, nmc.maxPlayers, nmc.playersLabel], [2, 4, '2–4']);
      expect(std.name, 'Crazy Colours');
      expect(nmc.name, 'Crazy Colours: No Mercy');
      for (final g in [std, nmc]) {
        expect(g.playable, isTrue);
        expect(g.name.toUpperCase().contains('UNO'), isFalse);
        expect(g.tagline.toUpperCase().contains('UNO'), isFalse);
        expect(gameScreenFor(g.id), isA<RelayPlay>());
      }
      expect(crazyColoursInfo.online, same(crazyColoursRelay));
      expect(crazyColoursNoMercyInfo.online, same(noMercyRelay));
    });
  });

  group('Same Wi-Fi over sockets', () {
    late LanServer server;
    late String url;
    setUp(() async {
      server = LanServer(LanRooms(LanHost.games));
      url = 'http://127.0.0.1:${await server.start(port: 0)}';
    });
    tearDown(() => server.stop());

    Future<Map> next(SocketManager s, String name, bool Function(Map) where) =>
        s.events
            .where((e) => e.name == name && where(Map.from(e.data as Map)))
            .map((e) => Map.from(e.data as Map))
            .first
            .timeout(const Duration(seconds: 5));

    test('a real No Mercy deal: each phone gets only its own hand', () async {
      final h = SocketManager(), p = SocketManager(), q = SocketManager();
      await h.connect(url, 'dev:hostA:Asha');
      await p.connect(url, 'dev:guestB:Ravi');
      await q.connect(url, 'dev:guestC:Meera');
      final created = await h.request('create_room', {
        'gameType': 'crazy_colours_no_mercy',
        'maxPlayers': 4,
      });
      expect(created['ok'], isTrue, reason: '$created');
      final code = (created['room'] as Map)['code'];
      for (final g in [p, q]) {
        expect((await g.request('join_room', {'code': code}))['ok'], isTrue);
        expect((await g.request('player_ready'))['ok'], isTrue);
      }
      expect((await h.request('start_game'))['ok'], isTrue);

      final l = NmOnlineLogic(3, rng: Random(60));
      final views = nmSeatViews(l);
      final got = [
        for (final s in [h, p, q])
          next(s, 'game_state', (st) => st['version'] == 1),
      ];
      final sent = await h.request('game_action', {
        'type': 'relay:state',
        'seq': 1,
        'payload': {'state': nmWire(l), 'views': views, 'ack': 0},
      });
      expect(sent['ok'], isTrue, reason: '$sent');
      final states = await Future.wait(got);
      for (var seat = 0; seat < 3; seat++) {
        final st = roundTrip(Map<String, dynamic>.from(states[seat]));
        final state = st['state'] as Map<String, dynamic>;
        expect(state['_seat'], views[seat]);
        expect(state.containsKey('hands'), isFalse);
        final guest = NmOnlineLogic(3)..isGuest = true;
        nmLoad(guest, state, seat);
        expect(
          [for (final c in guest.game.players[seat].hand) c.id],
          [for (final c in l.game.players[seat].hand) c.id],
        );
      }
      for (final s in [h, p, q]) {
        s.dispose();
      }
    });
  });

  group('online table', () {
    testWidgets('a guest sees their own hand, counts for others, and taps go '
        'to the host', (tester) async {
      phone(tester);
      final h = CcOnlineLogic(3, rng: Random(50));
      final wild = cc(CcFace.wild);
      h.game.players[1].hand = [
        cc(CcFace.n3, CcColour.blue),
        cc(CcFace.n6, CcColour.green),
        wild,
      ];
      h.game.current = 1;
      h.game.phase = CcPhase.play;
      final guest = CcOnlineLogic(3)..isGuest = true;
      ccLoad(guest, copyFor(ccWire(h), ccSeatViews(h), 1), 1);
      final sent = <List<Object?>>[];
      guest.sendToHost = (n, a) => sent.add([n, ...a]);
      final players = defaultPlayers(3);
      await tester.pumpWidget(
        host((c) => crazyColoursRelay.view(c, guest, players, 1)),
      );
      await tester.pump();
      for (final c in h.game.players[1].hand) {
        expect(find.byKey(ValueKey('cc-hand-${c.id}')), findsOneWidget);
      }
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey &&
              '${(w.key as ValueKey).value}'.startsWith('cc-hand-'),
        ),
        findsNWidgets(3),
      );
      expect(find.text('Your turn'), findsOneWidget);
      expect(find.text('7'), findsNWidgets(2)); // both opponents' counts
      expect(find.textContaining('UNO'), findsNothing);
      expect(find.byKey(const ValueKey('online-turn-clock')), findsOneWidget);
      final card = find.byKey(ValueKey('cc-hand-${wild.id}'));
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pump();
      await tester.tap(card);
      await tester.pump();
      expect(sent, [
        ['play', wild.id],
      ]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('No Mercy: a guest sees their own hand and the draw stack', (
      tester,
    ) async {
      phone(tester);
      final h = NmOnlineLogic(4, rng: Random(51));
      final guest = NmOnlineLogic(4)..isGuest = true;
      nmLoad(guest, copyFor(nmWire(h), nmSeatViews(h), 2), 2);
      await tester.pumpWidget(
        host((c) => noMercyRelay.view(c, guest, defaultPlayers(4), 2)),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('nm-online-table')), findsOneWidget);
      final mine = h.game.players[2].hand;
      for (final c in mine) {
        expect(find.byKey(ValueKey('nm-hand-${c.id}')), findsOneWidget);
      }
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey &&
              '${(w.key as ValueKey).value}'.startsWith('nm-hand-'),
        ),
        findsNWidgets(mine.length),
      );
      expect(find.textContaining('UNO'), findsNothing);
      expect(find.byKey(const ValueKey('online-turn-clock')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
