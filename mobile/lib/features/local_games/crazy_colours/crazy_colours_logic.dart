// Crazy Colours: the standard 108-card shedding game.
// Skip, Reverse, Draw Two, Wild and Wild Draw Four (with challenge), a "ONE!"
// call with a 2-card penalty, and standard scoring.
//
// Pure Dart (no Flutter imports) so it can be unit-tested directly.
// Crazy Colours: No Mercy is a separate game with its own engine
// (../crazy_colours_no_mercy/).
import 'dart:math';

enum CcColour { red, yellow, green, blue }

enum CcFace {
  n0,
  n1,
  n2,
  n3,
  n4,
  n5,
  n6,
  n7,
  n8,
  n9,
  skip,
  reverse,
  draw2,
  wild,
  wildDraw4,
}

enum CcPhase {
  /// [CrazyColoursGame.current] must play or draw.
  play,

  /// The card just drawn is playable; play it or keep it.
  drawnDecision,

  /// [CrazyColoursGame.chooser] picks the colour for the wild just played.
  chooseColour,

  /// Wild Draw Four: the victim ([CrazyColoursGame.chooser]) may challenge.
  challenge,
  roundOver,
}

extension CcFaceX on CcFace {
  bool get isWild => index >= CcFace.wild.index;
  int? get number => index <= CcFace.n9.index ? index : null;
  bool get isNumber => number != null;

  /// Short label printed on the card.
  String get label => switch (this) {
    CcFace.skip => 'Skip',
    CcFace.reverse => 'Reverse',
    CcFace.draw2 => '+2',
    CcFace.wild => 'Wild',
    CcFace.wildDraw4 => 'Wild +4',
    _ => '$number',
  };
}

extension CcColourX on CcColour {
  String get label => switch (this) {
    CcColour.red => 'Red',
    CcColour.yellow => 'Yellow',
    CcColour.green => 'Green',
    CcColour.blue => 'Blue',
  };
}

class CcCard {
  const CcCard(this.id, this.face, [this.colour]);
  final int id;
  final CcFace face;
  final CcColour? colour; // null for wild cards
  bool get isWild => face.isWild;

  /// Points left in a loser's hand: face value, 20 for actions, 50 for wilds.
  int get points {
    final n = face.number;
    if (n != null) return n;
    return isWild ? 50 : 20;
  }

  String get name => isWild ? face.label : '${colour!.label} ${face.label}';
  @override
  String toString() => name;
}

class CcPlayer {
  CcPlayer(this.name, {this.isComputer = false});
  final String name;
  final bool isComputer;
  List<CcCard> hand = [];
  bool declared = false; // has called ONE! for the current 1-card hand
}

class CcRules {
  const CcRules({this.dealSize = 7, this.onePenalty = 2});
  final int dealSize;
  final int onePenalty; // cards drawn when caught not calling ONE!
}

/// The 108-card deck: per colour one 0, two each of 1-9, Skip, Reverse and
/// Draw Two; plus 4 Wild and 4 Wild Draw Four.
List<CcCard> buildCrazyColoursDeck() {
  final out = <CcCard>[];
  var id = 0;
  void add(CcFace f, CcColour? c, int n) {
    for (var i = 0; i < n; i++) {
      out.add(CcCard(id++, f, c));
    }
  }

  for (final c in CcColour.values) {
    add(CcFace.n0, c, 1);
    for (var n = 1; n <= 9; n++) {
      add(CcFace.values[n], c, 2);
    }
    add(CcFace.skip, c, 2);
    add(CcFace.reverse, c, 2);
    add(CcFace.draw2, c, 2);
  }
  add(CcFace.wild, null, 4);
  add(CcFace.wildDraw4, null, 4);
  return out;
}

/// One hand of Crazy Colours. Every public action validates the acting seat
/// and returns false (doing nothing) when the move is illegal.
class CrazyColoursGame {
  CrazyColoursGame({
    this.rules = const CcRules(),
    required this.players,
    Random? rng,
    int? dealer,
    List<CcCard>? deck, // for tests: used as-is (top of pile = last card)
  }) : rng = rng ?? Random() {
    assert(players.length >= 2);
    this.dealer = dealer ?? this.rng.nextInt(players.length);
    drawPile = deck ?? (buildCrazyColoursDeck()..shuffle(this.rng));
    for (var r = 0; r < rules.dealSize; r++) {
      for (final p in players) {
        p.hand.add(drawPile.removeLast());
      }
    }
    // Start card: re-flip action and wild cards until a number shows.
    while (true) {
      final c = drawPile.removeLast();
      if (c.face.isNumber) {
        discard.add(c);
        activeColour = c.colour!;
        break;
      }
      drawPile.insert(
        deck != null ? 0 : this.rng.nextInt(drawPile.length + 1),
        c,
      );
    }
    current = _next(this.dealer);
    log('${players[current].name} starts');
  }

  final CcRules rules;
  final List<CcPlayer> players;
  final Random rng;
  late final int dealer;
  late List<CcCard> drawPile;
  final List<CcCard> discard = [];
  late CcColour activeColour;
  int direction = 1; // +1 clockwise, -1 counter-clockwise
  late int current;
  CcPhase phase = CcPhase.play;
  int? chooser; // seat that must answer a colour / challenge prompt
  int? drawnCardId; // the card just drawn (drawnDecision)
  int? catchable; // seat that can be caught for not calling ONE!
  int? winner;
  final List<String> events = [];

  CcCard? _pendingCard;
  int? _pendingSeat;
  bool _wd4Guilty = false;
  int? _wd4Offender;

  CcCard get top => discard.last;
  bool get isOver => phase == CcPhase.roundOver;
  String get lastEvent => events.isEmpty ? '' : events.last;

  void log(String s) {
    events.add(s);
    if (events.length > 40) events.removeAt(0);
  }

  int _next(int from) {
    var i = (from + direction) % players.length;
    if (i < 0) i += players.length;
    return i;
  }

  /// The seat that plays after [seat] (in the current direction).
  int nextSeat(int seat) => _next(seat);

  // ---------------------------------------------------------------- legality

  bool _matches(CcCard c) =>
      c.isWild || c.colour == activeColour || c.face == top.face;

  /// Whether [seat] may play [card] right now.
  bool canPlay(int seat, CcCard card) {
    if (isOver || seat != current) return false;
    if (!players[seat].hand.any((c) => c.id == card.id)) return false;
    if (phase == CcPhase.drawnDecision) return card.id == drawnCardId;
    if (phase != CcPhase.play) return false;
    return _matches(card);
  }

  List<CcCard> legalCards(int seat) =>
      players[seat].hand.where((c) => canPlay(seat, c)).toList();

  /// You may draw instead of playing, even with a playable card.
  bool canDraw(int seat) => !isOver && seat == current && phase == CcPhase.play;

  // ----------------------------------------------------------------- drawing

  bool _refill() {
    if (drawPile.isNotEmpty) return true;
    if (discard.length <= 1) return false;
    final keep = discard.removeLast();
    drawPile = [...discard]..shuffle(rng);
    discard
      ..clear()
      ..add(keep);
    log('Discard pile reshuffled');
    return drawPile.isNotEmpty;
  }

  CcCard? _give(int seat) {
    if (!_refill()) return null;
    final c = drawPile.removeLast();
    final p = players[seat];
    p.hand.add(c);
    if (p.hand.length > 1) p.declared = false;
    return c;
  }

  void _giveMany(int seat, int n) {
    for (var i = 0; i < n; i++) {
      if (_give(seat) == null) return;
    }
  }

  void _win(int seat) {
    winner = seat;
    phase = CcPhase.roundOver;
    chooser = null;
    catchable = null;
    log('${players[seat].name} wins!');
  }

  /// Points scored by the winner: the cards left in everyone else's hands.
  int winnerPoints() {
    var pts = 0;
    for (var i = 0; i < players.length; i++) {
      if (i == winner) continue;
      for (final c in players[i].hand) {
        pts += c.points;
      }
    }
    return pts;
  }

  void _beginAction(int seat) {
    // The catch window closes once the next player begins their turn.
    if (catchable != null && catchable != seat) catchable = null;
  }

  void _endTurnFrom(int seat, [int steps = 1]) {
    var s = seat;
    for (var i = 0; i < steps; i++) {
      s = _next(s);
    }
    current = s;
    phase = CcPhase.play;
    chooser = null;
    drawnCardId = null;
  }

  /// Draw one card. If it can be played the player may play it or keep it.
  bool draw(int seat) {
    if (!canDraw(seat)) return false;
    _beginAction(seat);
    final p = players[seat];
    final c = _give(seat);
    if (c == null) {
      log('${p.name} could not draw (no cards left)');
      _endTurnFrom(seat);
      return true;
    }
    log('${p.name} drew a card');
    if (_matches(c)) {
      phase = CcPhase.drawnDecision;
      drawnCardId = c.id;
    } else {
      _endTurnFrom(seat);
    }
    return true;
  }

  /// Keep the card just drawn and end the turn.
  bool keepDrawn(int seat) {
    if (isOver || seat != current || phase != CcPhase.drawnDecision) {
      return false;
    }
    _endTurnFrom(seat);
    return true;
  }

  // ----------------------------------------------------------------- playing

  bool play(int seat, int cardId) {
    final idx = players[seat].hand.indexWhere((c) => c.id == cardId);
    if (idx < 0) return false;
    final card = players[seat].hand[idx];
    if (!canPlay(seat, card)) return false;
    _beginAction(seat);
    final p = players[seat];
    if (card.face == CcFace.wildDraw4) {
      // Guilty if they held a card of the active colour (wilds don't count).
      _wd4Guilty = p.hand.any(
        (c) => c.id != card.id && c.colour == activeColour,
      );
      _wd4Offender = seat;
    }
    p.hand.removeWhere((c) => c.id == card.id);
    discard.add(card);
    drawnCardId = null;
    if (card.colour != null) activeColour = card.colour!;
    log('${p.name} played ${card.name}');
    if (p.hand.isEmpty) {
      _win(seat);
      return true;
    }
    if (p.hand.length == 1 && !p.declared) catchable = seat;
    if (card.isWild) {
      _pendingCard = card;
      _pendingSeat = seat;
      phase = CcPhase.chooseColour;
      chooser = seat;
      return true;
    }
    _applyEffect(seat, card);
    return true;
  }

  void _applyEffect(int seat, CcCard card) {
    final two = players.length == 2;
    switch (card.face) {
      case CcFace.skip:
        log('${players[_next(seat)].name} is skipped');
        _endTurnFrom(seat, 2);
      case CcFace.reverse:
        direction = -direction;
        log('Direction reversed');
        _endTurnFrom(seat, two ? 2 : 1);
      case CcFace.draw2:
        final v = _next(seat);
        _giveMany(v, 2);
        log('${players[v].name} draws 2 and is skipped');
        _endTurnFrom(seat, 2);
      case CcFace.wildDraw4:
        phase = CcPhase.challenge;
        chooser = _next(seat);
        current = chooser!;
      default:
        _endTurnFrom(seat);
    }
  }

  // ------------------------------------------------------------- choices

  bool chooseColour(int seat, CcColour colour) {
    if (phase != CcPhase.chooseColour || seat != chooser) return false;
    activeColour = colour;
    log('${players[seat].name} chose ${colour.label}');
    final card = _pendingCard!;
    _pendingCard = null;
    _applyEffect(_pendingSeat!, card);
    return true;
  }

  /// Wild Draw Four: the victim accepts (draws 4, loses turn) or challenges.
  /// Guilty: the offender draws 4 and the victim plays on.
  /// Innocent: the victim draws 6 and loses the turn. The colour stands.
  bool answerChallenge(int seat, {required bool challenge}) {
    if (phase != CcPhase.challenge || seat != chooser) return false;
    _beginAction(seat);
    final off = _wd4Offender!;
    if (!challenge) {
      _giveMany(seat, 4);
      log('${players[seat].name} draws 4 and is skipped');
      _endTurnFrom(seat);
    } else if (_wd4Guilty) {
      _giveMany(off, 4);
      log('Challenge! ${players[off].name} was guilty and draws 4');
      current = seat;
      phase = CcPhase.play;
      chooser = null;
    } else {
      _giveMany(seat, 6);
      log('Challenge failed: ${players[seat].name} draws 6');
      _endTurnFrom(seat);
    }
    return true;
  }

  bool get lastChallengeGuilty => _wd4Guilty;

  /// Seat that played the Wild Draw Four being answered.
  int? get challengeOffender => _wd4Offender;

  // ------------------------------------------------------------ online play

  /// The bookkeeping kept between playing a wild and its effect, for the
  /// online host's save / restore (crazy_colours_online.dart). Never sent to
  /// other players: [wd4Guilty] would reveal the offender's hand.
  ({int? pendingCard, int? pendingSeat, bool wd4Guilty, int? wd4Offender})
  get hiddenState => (
    pendingCard: _pendingCard?.id,
    pendingSeat: _pendingSeat,
    wd4Guilty: _wd4Guilty,
    wd4Offender: _wd4Offender,
  );

  void restoreHiddenState({
    CcCard? pendingCard,
    int? pendingSeat,
    bool wd4Guilty = false,
    int? wd4Offender,
  }) {
    _pendingCard = pendingCard;
    _pendingSeat = pendingSeat;
    _wd4Guilty = wd4Guilty;
    _wd4Offender = wd4Offender;
  }

  // ----------------------------------------------------------------- ONE!

  /// Calls ONE! Allowed with 2 cards on your turn (before playing) or with
  /// 1 card before anyone catches you.
  bool callOne(int seat) {
    final p = players[seat];
    if (isOver) return false;
    if (p.hand.length == 1 || (p.hand.length == 2 && seat == current)) {
      p.declared = true;
      if (catchable == seat) catchable = null;
      log('${p.name} calls ONE!');
      return true;
    }
    return false;
  }

  /// Another player catches [catchable]; the offender draws the penalty.
  bool catchOne(int by) {
    final off = catchable;
    if (off == null || by == off) return false;
    catchable = null;
    log(
      '${players[by].name} caught ${players[off].name}! +${rules.onePenalty}',
    );
    _giveMany(off, rules.onePenalty);
    return true;
  }
}
