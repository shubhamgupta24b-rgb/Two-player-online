// Crazy Colours (standard rules), wired into the one-device game shell:
// 2-6 seats, people first, computer seats last.
import 'package:flutter/material.dart';

import '../shell/game_pause.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_shell.dart' show PauseButton, HelpButton;
import 'crazy_colours_online.dart';
import 'crazy_colours_table.dart';

export 'crazy_colours_logic.dart';
export 'crazy_colours_online.dart' show crazyColoursRelay, CcOnlineLogic;
export 'crazy_colours_table.dart';

final crazyColoursInfo = LocalGameInfo(
  id: 'crazy_colours',
  title: 'Crazy Colours',
  emoji: '🃏',
  color: const Color(0xFFE5261F),
  tagline: 'Match colours, play Skips and Wilds, call ONE!',
  rules: const [
    '108 cards, 7 each. Match the top card by colour, number or symbol, or play a Wild.',
    "Can't play (or don't want to)? Draw one. If it fits you may play it straight away.",
    'Skip misses the next player, Reverse turns play around (with 2 players it works like Skip), Draw Two makes the next player draw 2 and miss a turn.',
    'Wild picks the colour. Wild Draw Four does too and the next player draws 4, but it may only be played when you have no card of the current colour. They can challenge you!',
    'Down to one card? Tap ONE! before anyone catches you, or draw 2.',
    "First to empty their hand wins and scores the cards left in everyone else's hand.",
  ],
  scoreUnit: 'points',
  splitScreen: false,
  minPlayers: 2,
  maxPlayers: 6,
  // The table runs its own computer players; this only tells the shell that
  // computer seats are available.
  bot: (_, _, _) {},
  // Play online / Same Wi-Fi: the host's phone deals, everyone sees only their own hand.
  online: crazyColoursRelay,
  play: (players, onFinished) => Builder(
    builder: (context) {
      final seats = [
        for (var i = 0; i < players.length; i++)
          CcSeat(players[i].name, computer: BotScope.isBot(context, i)),
      ];
      return CrazyColoursTable(
        seats: seats,
        paused: GamePause.maybeOf(context),
        header: const Row(children: [PauseButton(), Spacer(), HelpButton()]),
        onFinished: (winner, points, _) => onFinished([
          for (var i = 0; i < players.length; i++)
            i == winner ? (points < 1 ? 1 : points) : 0,
        ]),
      );
    },
  ),
);
