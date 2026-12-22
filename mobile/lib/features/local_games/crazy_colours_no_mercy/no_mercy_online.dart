// Crazy Colours: No Mercy over Play online and Same Wi-Fi (2-4 players).
//
// Same set-up as the standard game (../crazy_colours/crazy_colours_online.dart):
// the room host's phone runs the real No Mercy engine, every phone gets the
// public table (top card, colour, direction, turn, draw stack, colour / swap /
// roulette chooser, card counts, ONE! calls, knock-outs, scores) and only its
// own hand. Hands that move with a 7 swap or a 0 pass are re-sent to their new
// owners only.
import 'dart:math';

import 'package:flutter/material.dart';

import '../../guess_person/models/gp_player.dart';
import '../crazy_colours/crazy_colours_online.dart' show OnlineTurnClock;
import '../shell/local_game_info.dart';
import '../shell/local_game_logic.dart';
import 'no_mercy_ai.dart';
import 'no_mercy_logic.dart';
import 'no_mercy_table.dart';

/// Time for each decision before the host plays it for that player.
const nmOnlineTurnMs = 30000;

/// Most players in an online No Mercy room.
const nmOnlineMaxPlayers = 4;

final Map<int, NmCard> _nmById = {for (final c in buildNoMercyDeck()) c.id: c};

/// Stands in for cards a phone may not see (other hands, the draw pile).
const nmHiddenCard = NmCard(-1, NmFace.n0, NmColour.red);

class NmOnlineLogic extends LocalGameLogic {
  NmOnlineLogic(int players, {Random? rng, List<NmCard>? deck, int? dealer})
    : rng = rng ?? Random() {
    game = NmNetGame._(
      this,
      players: [for (var i = 0; i < players; i++) NmPlayer('Player ${i + 1}')],
      rng: this.rng,
      deck: deck,
      dealer: dealer,
    );
    ai = NoMercyAi(this.rng);
  }

  final Random rng;
  late final NmNetGame game;
  late final NoMercyAi ai;

  int get seats => game.players.length;

  int get actor => switch (game.phase) {
    NmPhase.chooseColour ||
    NmPhase.chooseSwapTarget ||
    NmPhase.rouletteColour => game.chooser!,
    _ => game.current,
  };

  int _moves = 0, _clockMoves = -1, _turnStart = 0;
  int turnMsLeft = nmOnlineTurnMs;
  int get turnSecondsLeft => (turnMsLeft / 1000).ceil();

  int? _netPoints;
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
    turnMsLeft = max(0, nmOnlineTurnMs - (elapsedMs - _turnStart));
    if (turnMsLeft == 0) {
      _autoPlay();
      if (_moves == _clockMoves) _turnStart = elapsedMs;
      return;
    }
    if (turnSecondsLeft != before) notifyListeners();
  }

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
      turnMsLeft = nmOnlineTurnMs;
      notifyListeners();
    }
    return ok;
  }

  void nameSeats(List<String> names) {
    if (_named || names.length != seats) return;
    _named = true;
    for (var i = 0; i < seats; i++) {
      final old = game.players[i];
      if (old.name == names[i]) continue;
      game.players[i] = NmPlayer(names[i])
        ..hand = old.hand
        ..declared = old.declared
        ..eliminated = old.eliminated;
      for (var e = 0; e < game.events.length; e++) {
        game.events[e] = game.events[e].replaceAll(old.name, names[i]);
      }
    }
  }
}

class NmNetGame extends NoMercyGame {
  NmNetGame._(
    this.owner, {
    required super.players,
    super.rng,
    super.deck,
    super.dealer,
  });

  final NmOnlineLogic owner;

  @override
  bool draw(int seat) =>
      owner._send('draw', const []) || owner._did(super.draw(seat));

  @override
  bool takeStack(int seat) =>
      owner._send('take', const []) || owner._did(super.takeStack(seat));

  @override
  bool play(int seat, int cardId) =>
      owner._send('play', [cardId]) || owner._did(super.play(seat, cardId));

  @override
  bool chooseColour(int seat, NmColour colour) =>
      owner._send('colour', [colour.index]) ||
      owner._did(super.chooseColour(seat, colour));

  @override
  bool chooseSwapTarget(int seat, int target) =>
      owner._send('swap', [target]) ||
      owner._did(super.chooseSwapTarget(seat, target));

  @override
  bool callOne(int seat) =>
      owner._send('one', const []) || owner._did(super.callOne(seat));

  @override
  bool catchOne(int by) =>
      owner._send('catch', const []) || owner._did(super.catchOne(by));
}

/// The public table, sent to every phone.
Map<String, dynamic> nmWire(NmOnlineLogic l) {
  final g = l.game;
  return {
    'counts': [for (final p in g.players) p.hand.length],
    'one': [for (final p in g.players) p.declared],
    'out': [for (final p in g.players) p.eliminated],
    'pile': g.drawPile.length,
    'discN': g.discard.length,
    'asideN': g.setAside.length,
    'top': g.top.id,
    'colour': g.activeColour.index,
    'dir': g.direction,
    'turn': g.current,
    'phase': g.phase.index,
    'chooser': g.chooser,
    'stack': g.pendingDraw,
    'last': g.lastDrawValue,
    'catchable': g.catchable,
    'winner': g.winner,
    'points': g.isOver ? g.winnerPoints() : null,
    'msg': g.lastEvent,
    'left': l.turnMsLeft,
  };
}

List<Map<String, dynamic>> nmSeatViews(NmOnlineLogic l) => [
  for (final p in l.game.players)
    {
      'hand': [for (final c in p.hand) c.id],
    },
];

Map<String, dynamic> nmSave(NmOnlineLogic l) {
  final g = l.game;
  final h = g.hiddenState;
  return {
    ...nmWire(l),
    'hands': [
      for (final p in g.players) [for (final c in p.hand) c.id],
    ],
    'draw': [for (final c in g.drawPile) c.id],
    'discard': [for (final c in g.discard) c.id],
    'aside': [for (final c in g.setAside) c.id],
    'hidden': {'pendingCard': h.pendingCard, 'pendingSeat': h.pendingSeat},
    'events': [...g.events],
  };
}

void nmLoad(NmOnlineLogic l, Map<String, dynamic> s, int me) {
  final g = l.game;
  final n = g.players.length;
  final counts = ints(s['counts']);
  final one = [for (final x in s['one'] as List) x == true];
  final out = [for (final x in s['out'] as List) x == true];
  if (s['hands'] != null) {
    final hands = (s['hands'] as List).map(ints).toList();
    for (var i = 0; i < n; i++) {
      g.players[i].hand = [for (final id in hands[i]) _nmById[id]!];
    }
    g.drawPile = [for (final id in ints(s['draw'])) _nmById[id]!];
    g.discard
      ..clear()
      ..addAll([for (final id in ints(s['discard'])) _nmById[id]!]);
    g.setAside
      ..clear()
      ..addAll([for (final id in ints(s['aside'])) _nmById[id]!]);
    final h = Map<String, dynamic>.from(s['hidden'] as Map);
    final pc = nInt(h['pendingCard']);
    g.restoreHiddenState(
      pendingCard: pc == null ? null : _nmById[pc],
      pendingSeat: nInt(h['pendingSeat']),
    );
    g.events
      ..clear()
      ..addAll([for (final e in s['events'] as List) '$e']);
  } else {
    final seat = s['_seat'];
    final mine = seat is Map ? ints(seat['hand']) : const <int>[];
    for (var i = 0; i < n; i++) {
      g.players[i].hand = i == me
          ? [for (final id in mine) _nmById[id]!]
          : List.filled(counts[i], nmHiddenCard, growable: true);
    }
    g.drawPile = List.filled(asInt(s['pile']), nmHiddenCard, growable: true);
    g.discard
      ..clear()
      ..addAll(List.filled(max(0, asInt(s['discN']) - 1), nmHiddenCard))
      ..add(_nmById[asInt(s['top'])]!);
    g.setAside
      ..clear()
      ..addAll(List.filled(asInt(s['asideN']), nmHiddenCard));
    final msg = '${s['msg'] ?? ''}';
    if (msg.isNotEmpty && g.lastEvent != msg) g.log(msg);
  }
  for (var i = 0; i < n; i++) {
    g.players[i]
      ..declared = one[i]
      ..eliminated = out[i];
  }
  g.activeColour = NmColour.values[asInt(s['colour'])];
  g.direction = asInt(s['dir']);
  g.current = asInt(s['turn']);
  g.phase = NmPhase.values[asInt(s['phase'])];
  g.chooser = nInt(s['chooser']);
  g.pendingDraw = asInt(s['stack']);
  g.lastDrawValue = asInt(s['last']);
  g.catchable = nInt(s['catchable']);
  g.winner = nInt(s['winner']);
  l._netPoints = nInt(s['points']);
  l.turnMsLeft = nInt(s['left']) ?? nmOnlineTurnMs;
}

void nmApply(NmOnlineLogic l, int from, String name, List<Object?> a) {
  if (from < 0 || from >= l.seats) return;
  final g = l.game;
  switch (name) {
    case 'play':
      g.play(from, asInt(a[0]));
    case 'draw':
      g.draw(from);
    case 'take':
      g.takeStack(from);
    case 'colour':
      final i = asInt(a[0]);
      if (i >= 0 && i < NmColour.values.length) {
        g.chooseColour(from, NmColour.values[i]);
      }
    case 'swap':
      final t = asInt(a[0]);
      if (t >= 0 && t < l.seats) g.chooseSwapTarget(from, t);
    case 'one':
      g.callOne(from);
    case 'catch':
      g.catchOne(from);
  }
}

Widget nmOnlineView(
  BuildContext context,
  NmOnlineLogic l,
  List<GpPlayer> players,
  int me,
) {
  l.nameSeats([for (final p in players) p.name]);
  return NoMercyTable(
    key: const ValueKey('nm-online-table'),
    seats: [for (final p in players) NmSeat(p.name)],
    game: l.game,
    localSeat: me,
    header: OnlineTurnClock(
      secondsLeft: l.game.isOver ? null : l.turnSecondsLeft,
      mine: l.actor == me,
      name: l.game.players[l.actor].name,
    ),
  );
}

final noMercyRelay = RelaySpec<NmOnlineLogic>(
  create: (n) => NmOnlineLogic(n),
  save: nmSave,
  wire: nmWire,
  views: nmSeatViews,
  load: nmLoad,
  apply: nmApply,
  view: nmOnlineView,
);
