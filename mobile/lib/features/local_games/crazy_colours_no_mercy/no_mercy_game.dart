// Crazy Colours: No Mercy, wired into the one-device game shell:
// 2-6 seats, people first, computer seats last.
import 'package:flutter/material.dart';

import '../shell/game_pause.dart';
import '../shell/local_game_info.dart';
import '../shell/local_game_shell.dart' show PauseButton, HelpButton;
import 'no_mercy_online.dart';
import 'no_mercy_table.dart';

export 'no_mercy_logic.dart';
export 'no_mercy_online.dart' show noMercyRelay, NmOnlineLogic;
export 'no_mercy_table.dart';

final crazyColoursNoMercyInfo = LocalGameInfo(
  id: 'crazy_colours_no_mercy',
  title: 'Crazy Colours: No Mercy',
  emoji: '🃏',
  color: const Color(0xFF8A1C3A),
  tagline: 'Stack the draws, swap hands, 25 cards and you are out!',
  rules: const [
    '168 cards, 7 each. Match the top card by colour, number or symbol, or play a Wild.',
    "Can't play? Keep drawing until you can, then you must play that card.",
    'Draw cards stack: answer a +2, +4, +6 or +10 with one of equal or higher value, or take the whole pile.',
    'Skip Everyone gives you another turn. Discard All drops every card of its colour. Wild Reverse +4 turns play around and hits the next player.',
    'Colour Roulette: the next player names a colour and flips cards until it shows, keeping them all.',
    'Play a 7 to swap hands with anyone. Play a 0 and everyone passes their hand on.',
    'Mercy Rule: 25 cards or more and you are knocked out. Empty your hand, or be the last one standing, to win.',
    'Down to one card? Tap ONE! or get caught for 2.',
  ],
  scoreUnit: 'points',
  splitScreen: false,
  minPlayers: 2,
  maxPlayers: 6,
  // The table runs its own computer players; this only tells the shell that
  // computer seats are available.
  bot: (_, _, _) {},
  // Play online / Same Wi-Fi (2-4 players, see game_catalog.dart): the host's
  // phone deals, everyone sees only their own hand.
  online: noMercyRelay,
  play: (players, onFinished) => Builder(
    builder: (context) {
      final seats = [
        for (var i = 0; i < players.length; i++)
          NmSeat(players[i].name, computer: BotScope.isBot(context, i)),
      ];
      return NoMercyTable(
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
