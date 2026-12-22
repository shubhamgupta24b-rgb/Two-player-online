// Crazy Colours: No Mercy - the 168-card "show no mercy" shedding game.
// Stacking draws (+2/+4/+6/+10, compared with the LAST card played), Skip
// Everyone, Discard All, Wild Reverse Draw 4, Colour Roulette, 7 swap / 0 pass,
// draw-until-playable and the Mercy Rule (25+ cards = knocked out).
//
// Pure Dart (no Flutter imports) so it can be unit-tested directly.
// Independent of the standard Crazy Colours engine (../crazy_colours/).
import 'dart:math';

enum NmColour { red, yellow, green, blue }

enum NmFace {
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
  draw4,
  discardAll,
  skipEveryone,
  wildReverseDraw4,
  wildDraw6,
  wildDraw10,
  wildRoulette,
}

enum NmPhase {
  /// [NoMercyGame.current] must play, draw, or (with a stack) take it.
  play,

  /// [NoMercyGame.chooser] picks the colour for the wild just played.
  chooseColour,

  /// 7: [NoMercyGame.chooser] picks a player to swap hands with.
  chooseSwapTarget,

  /// Colour Roulette: the victim ([NoMercyGame.chooser]) names a colour.
  rouletteColour,
  roundOver,
}

extension NmFaceX on NmFace {
  bool get isWild => index >= NmFace.wildReverseDraw4.index;
  int? get number => index <= NmFace.n9.index ? index : null;
  bool get isNumber => number != null;
  int get drawValue => switch (this) {
    NmFace.draw2 => 2,
    NmFace.draw4 || NmFace.wildReverseDraw4 => 4,
    NmFace.wildDraw6 => 6,
    NmFace.wildDraw10 => 10,
    _ => 0,
  };
  bool get isDraw => drawValue > 0;

  /// Short label printed on the card.
  String get label => switch (this) {
    NmFace.skip => 'Skip',
    NmFace.reverse => 'Reverse',
    NmFace.draw2 => '+2',
    NmFace.draw4 => '+4',
    NmFace.discardAll => 'Discard All',
    NmFace.skipEveryone => 'Skip Everyone',
    NmFace.wildReverseDraw4 => 'Wild Reverse +4',
    NmFace.wildDraw6 => 'Wild +6',
    NmFace.wildDraw10 => 'Wild +10',
    NmFace.wildRoulette => 'Colour Roulette',
    _ => '$number',
  };
}

extension NmColourX on NmColour {
  String get label => switch (this) {
    NmColour.red => 'Red',
    NmColour.yellow => 'Yellow',
    NmColour.green => 'Green',
    NmColour.blue => 'Blue',
  };
}

class NmCard {
  const NmCard(this.id, this.face, [this.colour]);
  final int id;
  final NmFace face;
  final NmColour? colour; // null for wild cards
  bool get isWild => face.isWild;

  /// Points: face value, 20 for coloured actions, 50 for wild actions.
  int get points {
    final n = face.number;
    if (n != null) return n;
    return isWild ? 50 : 20;
  }

  String get name => isWild ? face.label : '${colour!.label} ${face.label}';
  @override
  String toString() => name;
}

class NmPlayer {
  NmPlayer(this.name, {this.isComputer = false});
  final String name;
  final bool isComputer;
  List<NmCard> hand = [];
  bool declared = false; // has called ONE! for the current 1-card hand
  bool eliminated = false; // knocked out by the Mercy Rule
}

class NmRules {
  const NmRules({
    this.dealSize = 7,
    this.onePenalty = 2,
    this.mercyLimit = 25,
    this.twoPlayerWR4HitsOpponent = false,
  });
  final int dealSize;
  final int onePenalty; // cards drawn when caught not calling ONE!
  final int mercyLimit; // this many cards (or more) and you are out
  /// House toggle; the official text makes the player of a Wild Reverse +4
  /// face it themselves in a 2-player game.
  final bool twoPlayerWR4HitsOpponent;
}

/// The 168-card deck. Per colour: two each of 0-9, three Skip, Reverse,
/// Draw Two and Discard All, two Draw Four and Skip Everyone. Wilds: 8 Wild
/// Reverse Draw Four, 4 Wild Draw Six, 4 Wild Draw Ten, 8 Colour Roulette.
List<NmCard> buildNoMercyDeck() {
  final out = <NmCard>[];
  var id = 0;
  void add(NmFace f, NmColour? c, int n) {
    for (var i = 0; i < n; i++) {
      out.add(NmCard(id++, f, c));
    }
  }

  for (final c in NmColour.values) {
    for (var n = 0; n <= 9; n++) {
      add(NmFace.values[n], c, 2);
    }
    add(NmFace.skip, c, 3);
    add(NmFace.reverse, c, 3);
    add(NmFace.draw2, c, 3);
    add(NmFace.discardAll, c, 3);
    add(NmFace.draw4, c, 2);
    add(NmFace.skipEveryone, c, 2);
  }
  add(NmFace.wildReverseDraw4, null, 8);
  add(NmFace.wildDraw6, null, 4);
  add(NmFace.wildDraw10, null, 4);
  add(NmFace.wildRoulette, null, 8);
  return out;
}

/// One hand of Crazy Colours: No Mercy. Every public action validates the
/// acting seat and returns false (doing nothing) when the move is illegal.
class NoMercyGame {
  NoMercyGame({
    this.rules = const NmRules(),
    required this.players,
    Random? rng,
    int? dealer,
    List<NmCard>? deck, // for tests: used as-is (top of pile = last card)
  }) : rng = rng ?? Random() {
    assert(players.length >= 2);
    this.dealer = dealer ?? this.rng.nextInt(players.length);
    drawPile = deck ?? (buildNoMercyDeck()..shuffle(this.rng));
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
    current = _nextActive(this.dealer);
    log('${players[current].name} starts');
  }

  final NmRules rules;
  final List<NmPlayer> players;
  final Random rng;
  late final int dealer;
  late List<NmCard> drawPile;
  final List<NmCard> discard = [];
  final List<NmCard> setAside = []; // hands of knocked-out players
  late NmColour activeColour;
  int direction = 1; // +1 clockwise, -1 counter-clockwise
  late int current;
  NmPhase phase = NmPhase.play;
  int? chooser; // seat that must answer a colour / target prompt
  int pendingDraw = 0; // stack total
  int lastDrawValue = 0; // value of the last draw card in the stack
  int? catchable; // seat that can be caught for not calling ONE!
  int? winner;
  final List<String> events = [];

  NmCard? _pendingCard;
  int? _pendingSeat;

  NmCard get top => discard.last;
  bool get isOver => phase == NmPhase.roundOver;
  int get activeCount => players.where((p) => !p.eliminated).length;
  String get lastEvent => events.isEmpty ? '' : events.last;

  void log(String s) {
    events.add(s);
    if (events.length > 40) events.removeAt(0);
  }

  int _nextActive(int from) {
    var i = from;
    for (var k = 0; k < players.length; k++) {
      i = (i + direction) % players.length;
      if (i < 0) i += players.length;
      if (!players[i].eliminated) return i;
    }
    return from;
  }

  /// The seat that plays after [seat] (in the current direction).
  int nextSeat(int seat) => _nextActive(seat);

  // ---------------------------------------------------------------- legality

  bool _matches(NmCard c) =>
      c.isWild || c.colour == activeColour || c.face == top.face;

  /// Whether [seat] may play [card] right now. On a live stack only a draw
  /// card of equal or higher value than the last one can be played.
  bool canPlay(int seat, NmCard card) {
    if (isOver || seat != current || phase != NmPhase.play) return false;
    if (!players[seat].hand.any((c) => c.id == card.id)) return false;
    if (pendingDraw > 0) {
      return card.face.isDraw && card.face.drawValue >= lastDrawValue;
    }
    return _matches(card);
  }

  List<NmCard> legalCards(int seat) =>
      players[seat].hand.where((c) => canPlay(seat, c)).toList();

  /// You may only draw when nothing in your hand can be played (never on a
  /// stack: take it instead).
  bool canDraw(int seat) {
    if (isOver || seat != current || phase != NmPhase.play) return false;
    if (pendingDraw > 0) return false;
    return legalCards(seat).isEmpty;
  }

  bool canTakeStack(int seat) =>
      !isOver && seat == current && phase == NmPhase.play && pendingDraw > 0;

  // ----------------------------------------------------------------- drawing

  bool _refill() {
    if (drawPile.isNotEmpty) return true;
    if (discard.length <= 1 && setAside.isEmpty) return false;
    final keep = discard.removeLast();
    drawPile = [...discard, ...setAside]..shuffle(rng);
    discard
      ..clear()
      ..add(keep);
    setAside.clear();
    log('Discard pile reshuffled');
    return drawPile.isNotEmpty;
  }

  /// Gives [seat] one card. Returns null when no card is available or the
  /// player was knocked out by the Mercy Rule while taking it.
  NmCard? _give(int seat) {
    if (!_refill()) return null;
    final c = drawPile.removeLast();
    final p = players[seat];
    p.hand.add(c);
    if (p.hand.length > 1) p.declared = false;
    if (p.hand.length >= rules.mercyLimit) {
      _eliminate(seat);
      return null;
    }
    return c;
  }

  /// Gives [n] cards; stops early (cancelling the rest) on a knockout.
  void _giveMany(int seat, int n) {
    for (var i = 0; i < n; i++) {
      if (players[seat].eliminated || _give(seat) == null) return;
    }
  }

  void _eliminate(int seat) {
    final p = players[seat];
    p.eliminated = true;
    setAside.addAll(p.hand);
    p.hand = [];
    p.declared = false;
    if (catchable == seat) catchable = null;
    log('${p.name} is knocked out by the Mercy Rule!');
    if (activeCount == 1) {
      _win(players.indexWhere((q) => !q.eliminated));
    }
  }

  void _win(int seat) {
    winner = seat;
    phase = NmPhase.roundOver;
    chooser = null;
    catchable = null;
    log('${players[seat].name} wins!');
  }

  /// Points scored by the winner: cards left in hands, +250 per knockout.
  int winnerPoints() {
    var pts = 0;
    for (var i = 0; i < players.length; i++) {
      if (i == winner) continue;
      final p = players[i];
      if (p.eliminated) {
        pts += 250;
      } else {
        for (final c in p.hand) {
          pts += c.points;
        }
      }
    }
    return pts;
  }

  /// Players knocked out so far.
  int get knockouts => players.where((p) => p.eliminated).length;

  void _beginAction(int seat) {
    // The catch window closes once the next player begins their turn.
    if (catchable != null && catchable != seat) catchable = null;
  }

  void _endTurnFrom(int seat, [int steps = 1]) {
    var s = seat;
    for (var i = 0; i < steps; i++) {
      s = _nextActive(s);
    }
    current = s;
    phase = NmPhase.play;
    chooser = null;
  }

  /// Draw until a playable card shows; that card is then played.
  bool draw(int seat) {
    if (!canDraw(seat)) return false;
    _beginAction(seat);
    final p = players[seat];
    var n = 0;
    while (true) {
      final c = _give(seat);
      if (c == null) {
        if (isOver) return true;
        if (!p.eliminated) log('${p.name} drew $n and found nothing playable');
        _endTurnFrom(seat);
        return true;
      }
      n++;
      if (_matches(c)) {
        log('${p.name} drew $n card${n == 1 ? '' : 's'}');
        _play(seat, c);
        return true;
      }
    }
  }

  /// Take the whole pending stack and lose the turn.
  bool takeStack(int seat) {
    if (!canTakeStack(seat)) return false;
    _beginAction(seat);
    final n = pendingDraw;
    pendingDraw = 0;
    lastDrawValue = 0;
    log('${players[seat].name} takes +$n');
    _giveMany(seat, n); // a knockout cancels the rest of the stack
    if (!isOver) _endTurnFrom(seat);
    return true;
  }

  // ----------------------------------------------------------------- playing

  bool play(int seat, int cardId) {
    final idx = players[seat].hand.indexWhere((c) => c.id == cardId);
    if (idx < 0) return false;
    final card = players[seat].hand[idx];
    if (!canPlay(seat, card)) return false;
    _beginAction(seat);
    _play(seat, card);
    return true;
  }

  void _play(int seat, NmCard card) {
    final p = players[seat];
    p.hand.removeWhere((c) => c.id == card.id);
    discard.add(card);
    if (card.colour != null) activeColour = card.colour!;
    log('${p.name} played ${card.name}');

    if (card.face == NmFace.discardAll) {
      final extra = p.hand.where((c) => c.colour == card.colour).toList();
      if (extra.isNotEmpty) {
        p.hand.removeWhere((c) => c.colour == card.colour);
        discard.insertAll(discard.length - 1, extra);
        log('${p.name} discarded ${extra.length} more ${card.colour!.label}');
      }
    }
    if (p.hand.isEmpty) {
      _win(seat);
      return;
    }
    if (p.hand.length == 1 && !p.declared) catchable = seat;

    if (card.isWild && card.face != NmFace.wildRoulette) {
      _pendingCard = card;
      _pendingSeat = seat;
      phase = NmPhase.chooseColour;
      chooser = seat;
      return;
    }
    if (card.face == NmFace.n7) {
      final others = [
        for (var i = 0; i < players.length; i++)
          if (i != seat && !players[i].eliminated) i,
      ];
      if (others.length == 1) {
        _swap(seat, others.first);
        _endTurnFrom(seat);
      } else {
        phase = NmPhase.chooseSwapTarget;
        chooser = seat;
      }
      return;
    }
    _applyEffect(seat, card);
  }

  void _applyEffect(int seat, NmCard card) {
    final two = activeCount == 2;
    switch (card.face) {
      case NmFace.skip:
        log('${players[_nextActive(seat)].name} is skipped');
        _endTurnFrom(seat, 2);
      case NmFace.reverse:
        direction = -direction;
        log('Direction reversed');
        _endTurnFrom(seat, two ? 2 : 1);
      case NmFace.skipEveryone:
        log('Everyone else is skipped');
        _endTurnFrom(seat, 0);
      case NmFace.wildRoulette:
        phase = NmPhase.rouletteColour;
        chooser = _nextActive(seat);
        current = chooser!;
      case NmFace.n0:
        _rotateHands(seat);
        _endTurnFrom(seat);
      default:
        if (card.face.isDraw) {
          var victim = _nextActive(seat);
          if (card.face == NmFace.wildReverseDraw4) {
            direction = -direction;
            victim = (two && !rules.twoPlayerWR4HitsOpponent)
                ? seat
                : _nextActive(seat);
          }
          pendingDraw += card.face.drawValue;
          lastDrawValue = card.face.drawValue;
          current = victim;
          phase = NmPhase.play;
          chooser = null;
          log('Stack is +$pendingDraw for ${players[victim].name}');
        } else {
          _endTurnFrom(seat);
        }
    }
  }

  // ------------------------------------------------------------- choices

  bool chooseColour(int seat, NmColour colour) {
    if (seat != chooser) return false;
    if (phase == NmPhase.chooseColour) {
      activeColour = colour;
      log('${players[seat].name} chose ${colour.label}');
      final card = _pendingCard!;
      _pendingCard = null;
      _applyEffect(_pendingSeat!, card);
      return true;
    }
    if (phase == NmPhase.rouletteColour) {
      _beginAction(seat);
      activeColour = colour;
      var n = 0;
      while (true) {
        final c = _give(seat);
        if (c == null) break;
        n++;
        if (!c.isWild && c.colour == colour) break;
      }
      log('${players[seat].name} named ${colour.label} and flipped $n');
      if (!isOver) _endTurnFrom(seat);
      return true;
    }
    return false;
  }

  bool chooseSwapTarget(int seat, int target) {
    if (phase != NmPhase.chooseSwapTarget || seat != chooser) return false;
    if (target == seat || players[target].eliminated) return false;
    _swap(seat, target);
    _endTurnFrom(seat);
    return true;
  }

  void _swap(int a, int b) {
    final pa = players[a], pb = players[b];
    final t = pa.hand;
    pa.hand = pb.hand;
    pb.hand = t;
    // A hand received through a swap counts as declared.
    pa.declared = pa.hand.length == 1;
    pb.declared = pb.hand.length == 1;
    if (catchable == a || catchable == b) catchable = null;
    log('${pa.name} swapped hands with ${pb.name}');
  }

  void _rotateHands(int from) {
    final seats = <int>[];
    var s = from;
    for (var i = 0; i < activeCount; i++) {
      seats.add(s);
      s = _nextActive(s);
    }
    final hands = [for (final i in seats) players[i].hand];
    for (var k = 0; k < seats.length; k++) {
      final p = players[seats[(k + 1) % seats.length]];
      p.hand = hands[k];
      p.declared = p.hand.length == 1;
    }
    catchable = null;
    log('Everyone passed their hand on');
  }

  // ------------------------------------------------------------ online play

  /// The wild waiting for its colour, for the online host's save / restore
  /// (no_mercy_online.dart).
  ({int? pendingCard, int? pendingSeat}) get hiddenState =>
      (pendingCard: _pendingCard?.id, pendingSeat: _pendingSeat);

  void restoreHiddenState({NmCard? pendingCard, int? pendingSeat}) {
    _pendingCard = pendingCard;
    _pendingSeat = pendingSeat;
  }

  // ----------------------------------------------------------------- ONE!

  bool callOne(int seat) {
    final p = players[seat];
    if (isOver || p.eliminated) return false;
    if (p.hand.length == 1 || (p.hand.length == 2 && seat == current)) {
      p.declared = true;
      if (catchable == seat) catchable = null;
      log('${p.name} calls ONE!');
      return true;
    }
    return false;
  }

  bool catchOne(int by) {
    final off = catchable;
    if (off == null || by == off || players[by].eliminated) return false;
    catchable = null;
    log(
      '${players[by].name} caught ${players[off].name}! +${rules.onePenalty}',
    );
    _giveMany(off, rules.onePenalty);
    if (players[off].eliminated && !isOver && current == off) {
      _endTurnFrom(off);
    }
    return true;
  }
}
