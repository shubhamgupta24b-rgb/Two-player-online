// Crazy Colours (standard rules) over Play online and Same Wi-Fi.
//
// The room host's phone runs the real game (the same engine as the one-device
// table); the server, or the host phone itself on Same Wi-Fi, relays it. Every
// phone receives the public table (top card, colour, direction, turn, card
// counts, ONE! calls, scores) and, merged into its own copy only, its own hand.
// Opponents' cards never leave the host.
import 'dart:math';

import 'package:flutter/material.dart';

import '../../guess_person/models/gp_player.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import 'crazy_colours_ai.dart';
import 'crazy_colours_logic.dart';
import 'crazy_colours_table.dart';

/// Time for each decision before the host plays it for that player, so a slow
/// or disconnected player never stalls the room.
const ccOnlineTurnMs = 30000;

final Map<int, CcCard> _ccById = {
  for (final c in buildCrazyColoursDeck()) c.id: c,
};

/// Stands in for cards a phone may not see (other hands, the draw pile).
const ccHiddenCard = CcCard(-1, CcFace.n0, CcColour.red);

class CcOnlineLogic extends LocalGameLogic {
  CcOnlineLogic(int players, {Random? rng, List<CcCard>? deck, int? dealer})
    : rng = rng ?? Random() {
    game = CcNetGame._(
      this,
      players: [for (var i = 0; i < players; i++) CcPlayer('Player ${i + 1}')],
      rng: this.rng,
      deck: deck,
      dealer: dealer,
    );
    ai = CrazyColoursAi(this.rng);
  }

  final Random rng;
  late final CcNetGame game;
  late final CrazyColoursAi ai;

  int get seats => game.players.length;

  /// The seat that must act now.
  int get actor => switch (game.phase) {
    CcPhase.chooseColour || CcPhase.challenge => game.chooser!,
    _ => game.current,
  };

  // Turn clock, run by the host.
  int _moves = 0, _clockMoves = -1, _turnStart = 0;
  int turnMsLeft = ccOnlineTurnMs;
  int get turnSecondsLeft => (turnMsLeft / 1000).ceil();

  int? _netPoints; // winner's points as published by the host
  bool _named = false;

  @override
  bool get finished => game.isOver;

  @override
  List<int> get scores {
    final w = game.winner;
    if (!game.isOver || w == null) return List.filled(seats, 0);
    final pts = _netPoints ?? game.winnerPoints();
    return [for (var i = 0; i < seats; i++) i == w ? max(1, pts) : 0];
  }

  @override
  void update(int elapsedMs) {
    if (isGuest || game.isOver) return;
    if (_moves != _clockMoves) {
      _clockMoves = _moves;
      _turnStart = elapsedMs;
    }
    final before = turnSecondsLeft;
    turnMsLeft = max(0, ccOnlineTurnMs - (elapsedMs - _turnStart));
    if (turnMsLeft == 0) {
      _autoPlay();
      if (_moves == _clockMoves) {
        _turnStart = elapsedMs; // nothing to do: wait again
      }
      return;
    }
    if (turnSecondsLeft != before) notifyListeners();
  }

  /// Out of time: the computer makes this one decision for the player.
  void _autoPlay() {
    final hook = sendToHost;
    sendToHost = null;
    try {
      ai.act(game);
    } finally {
      sendToHost = hook;
    }
  }

  bool _send(String name, List<Object?> args) => forward(name, args);

  bool _did(bool ok) {
    if (ok) {
      _moves++;
      turnMsLeft = ccOnlineTurnMs;
      notifyListeners();
    }
    return ok;
  }

  /// Puts the room's names on the seats (the host only learns them when the
  /// table is first drawn).
  void nameSeats(List<String> names) {
    if (_named || names.length != seats) return;
    _named = true;
    for (var i = 0; i < seats; i++) {
      final old = game.players[i];
      if (old.name == names[i]) continue;
      game.players[i] = CcPlayer(names[i])
        ..hand = old.hand
        ..declared = old.declared;
      for (var e = 0; e < game.events.length; e++) {
        game.events[e] = game.events[e].replaceAll(old.name, names[i]);
      }
    }
  }
}

/// The engine with every player action routed through the online host.
class CcNetGame extends CrazyColoursGame {
  CcNetGame._(
    this.owner, {
    required super.players,
    super.rng,
    super.deck,
    super.dealer,
  });

  final CcOnlineLogic owner;

  @override
  bool draw(int seat) =>
      owner._send('draw', const []) || owner._did(super.draw(seat));

  @override
  bool keepDrawn(int seat) =>
      owner._send('keep', const []) || owner._did(super.keepDrawn(seat));

  @override
  bool play(int seat, int cardId) =>
      owner._send('play', [cardId]) || owner._did(super.play(seat, cardId));

  @override
  bool chooseColour(int seat, CcColour colour) =>
      owner._send('colour', [colour.index]) ||
      owner._did(super.chooseColour(seat, colour));

  @override
  bool answerChallenge(int seat, {required bool challenge}) =>
      owner._send('challenge', [challenge]) ||
      owner._did(super.answerChallenge(seat, challenge: challenge));

  @override
  bool callOne(int seat) =>
      owner._send('one', const []) || owner._did(super.callOne(seat));

  @override
  bool catchOne(int by) =>
      owner._send('catch', const []) || owner._did(super.catchOne(by));
}

/// The public table, sent to every phone. No hand, draw pile order, drawn card
/// or Wild Draw Four guilt in here.
Map<String, dynamic> ccWire(CcOnlineLogic l) {
  final g = l.game;
  return {
    'counts': [for (final p in g.players) p.hand.length],
    'one': [for (final p in g.players) p.declared],
    'pile': g.drawPile.length,
    'discN': g.discard.length,
    'top': g.top.id,
    'colour': g.activeColour.index,
    'dir': g.direction,
    'turn': g.current,
    'phase': g.phase.index,
    'chooser': g.chooser,
    'catchable': g.catchable,
    'offender': g.phase == CcPhase.challenge ? g.challengeOffender : null,
    'winner': g.winner,
    'points': g.isOver ? g.winnerPoints() : null,
    'msg': g.lastEvent,
    'left': l.turnMsLeft,
  };
}

/// Each seat's secrets: its own hand and, while deciding, the card it drew.
List<Map<String, dynamic>> ccSeatViews(CcOnlineLogic l) {
  final g = l.game;
  return [
    for (var i = 0; i < g.players.length; i++)
      {
        'hand': [for (final c in g.players[i].hand) c.id],
        if (i == g.current && g.drawnCardId != null) 'drawn': g.drawnCardId,
      },
  ];
}

/// Everything, for tests and host bookkeeping (never published as is).
Map<String, dynamic> ccSave(CcOnlineLogic l) {
  final g = l.game;
  final h = g.hiddenState;
  return {
    ...ccWire(l),
    'hands': [
      for (final p in g.players) [for (final c in p.hand) c.id],
    ],
    'draw': [for (final c in g.drawPile) c.id],
    'discard': [for (final c in g.discard) c.id],
    'drawn': g.drawnCardId,
    'hidden': {
      'pendingCard': h.pendingCard,
      'pendingSeat': h.pendingSeat,
      'guilty': h.wd4Guilty,
      'offender': h.wd4Offender,
    },
    'events': [...g.events],
  };
}

void ccLoad(CcOnlineLogic l, Map<String, dynamic> s, int me) {
  final g = l.game;
  final n = g.players.length;
  final counts = ints(s['counts']);
  final one = [for (final x in s['one'] as List) x == true];
  if (s['hands'] != null) {
    final hands = (s['hands'] as List).map(ints).toList();
    for (var i = 0; i < n; i++) {
      g.players[i].hand = [for (final id in hands[i]) _ccById[id]!];
    }
    g.drawPile = [for (final id in ints(s['draw'])) _ccById[id]!];
    g.discard
      ..clear()
      ..addAll([for (final id in ints(s['discard'])) _ccById[id]!]);
    g.drawnCardId = nInt(s['drawn']);
    final h = Map<String, dynamic>.from(s['hidden'] as Map);
    final pc = nInt(h['pendingCard']);
    g.restoreHiddenState(
      pendingCard: pc == null ? null : _ccById[pc],
      pendingSeat: nInt(h['pendingSeat']),
      wd4Guilty: h['guilty'] == true,
      wd4Offender: nInt(h['offender']),
    );
    g.events
      ..clear()
      ..addAll([for (final e in s['events'] as List) '$e']);
  } else {
    final seat = s['_seat'];
    final mine = seat is Map ? ints(seat['hand']) : const <int>[];
    for (var i = 0; i < n; i++) {
      g.players[i].hand = i == me
          ? [for (final id in mine) _ccById[id]!]
          : List.filled(counts[i], ccHiddenCard, growable: true);
    }
    g.drawPile = List.filled(asInt(s['pile']), ccHiddenCard, growable: true);
    g.discard
      ..clear()
      ..addAll(List.filled(max(0, asInt(s['discN']) - 1), ccHiddenCard))
      ..add(_ccById[asInt(s['top'])]!);
    g.drawnCardId = seat is Map ? nInt(seat['drawn']) : null;
    g.restoreHiddenState(wd4Offender: nInt(s['offender']));
    final msg = '${s['msg'] ?? ''}';
    if (msg.isNotEmpty && g.lastEvent != msg) g.log(msg);
  }
  for (var i = 0; i < n; i++) {
    g.players[i].declared = one[i];
  }
  g.activeColour = CcColour.values[asInt(s['colour'])];
  g.direction = asInt(s['dir']);
  g.current = asInt(s['turn']);
  g.phase = CcPhase.values[asInt(s['phase'])];
  g.chooser = nInt(s['chooser']);
  g.catchable = nInt(s['catchable']);
  g.winner = nInt(s['winner']);
  l._netPoints = nInt(s['points']);
  l.turnMsLeft = nInt(s['left']) ?? ccOnlineTurnMs;
}

/// A move from seat [from]; the engine ignores anything that isn't theirs to make.
void ccApply(CcOnlineLogic l, int from, String name, List<Object?> a) {
  if (from < 0 || from >= l.seats) return;
  final g = l.game;
  switch (name) {
    case 'play':
      g.play(from, asInt(a[0]));
    case 'draw':
      g.draw(from);
    case 'keep':
      g.keepDrawn(from);
    case 'colour':
      final i = asInt(a[0]);
      if (i >= 0 && i < CcColour.values.length) {
        g.chooseColour(from, CcColour.values[i]);
      }
    case 'challenge':
      g.answerChallenge(from, challenge: a[0] == true);
    case 'one':
      g.callOne(from);
    case 'catch':
      g.catchOne(from);
  }
}

Widget ccOnlineView(
  BuildContext context,
  CcOnlineLogic l,
  List<GpPlayer> players,
  int me,
) {
  l.nameSeats([for (final p in players) p.name]);
  return CrazyColoursTable(
    key: const ValueKey('cc-online-table'),
    seats: [for (final p in players) CcSeat(p.name)],
    game: l.game,
    localSeat: me,
    header: OnlineTurnClock(
      secondsLeft: l.game.isOver ? null : l.turnSecondsLeft,
      mine: l.actor == me,
      name: l.game.players[l.actor].name,
    ),
  );
}

final crazyColoursRelay = RelaySpec<CcOnlineLogic>(
  create: (n) => CcOnlineLogic(n),
  save: ccSave,
  wire: ccWire,
  views: ccSeatViews,
  load: ccLoad,
  apply: ccApply,
  view: ccOnlineView,
);

/// A slim "whose move, how long left" line over an online card table.
class OnlineTurnClock extends StatelessWidget {
  const OnlineTurnClock({
    super.key,
    required this.secondsLeft,
    required this.mine,
    required this.name,
  });

  /// Null once the hand is over.
  final int? secondsLeft;
  final bool mine;
  final String name;

  @override
  Widget build(BuildContext context) {
    final left = secondsLeft;
    if (left == null) return const SizedBox(height: 22);
    final low = left <= 10;
    final colour = low ? const Color(0xFFFF4D6D) : Colors.white70;
    final who = mine ? 'Your move' : "$name's move";
    return SizedBox(
      height: 22,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.timer_outlined, size: 16, color: colour),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              low ? '$who · auto-play in ${left}s' : '$who · ${left}s',
              key: const ValueKey('online-turn-clock'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colour,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
