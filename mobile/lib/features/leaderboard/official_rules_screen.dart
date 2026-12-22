import 'package:flutter/material.dart';
import '../../core/ui/components.dart';
import '../account/account_widgets.dart';
import 'contest_info.dart';

/// Official Rules of the Online Wins leaderboard contest. Also served at the server's /rules page.
class OfficialRulesScreen extends StatelessWidget {
  const OfficialRulesScreen({super.key});

  static const sections = <(String, String)>[
    ('No purchase necessary',
        'No purchase or payment of any kind is needed to enter or be ranked. Buying anything (including '
            'anything in the app) does not improve your chances. Void where prohibited or restricted by law.'),
    ('Organiser',
        'The contest is run by the developer of RivalRooms, as named on the app\'s Google Play page '
            '(the "Organiser"). Contact: the developer email on the app\'s Google Play page.'),
    ('Who can enter',
        'Anyone aged 13 or older with a RivalRooms account (username and password). Players under 18 '
            'need a parent or guardian\'s permission to enter. One account per person: '
            'using more than one account, sharing accounts, arranging results or cheating means disqualification. '
            'The Organiser and their immediate family are not ranked. Guests can play as usual but are not ranked.'),
    ('How the ranking works',
        'You earn 1 point (one Online Win) for each game you win outright while signed in and online: every online '
            'multiplayer game, every game you win against the computer (bots), and every solo game you finish by '
            'reaching its goal (for example solving a puzzle or clearing a level). Games with 1, 2, 3, 4, 5 or 6 '
            'players all count the same, one win each. Ties and lost games do not count. Solo games with no goal '
            '(endless score games, where the game ends when you lose) do not count, and neither do games on one '
            'phone against other people or games over the same Wi-Fi. Online games against people '
            'need at least one other signed-in player; at most ${ContestInfo.dailyCapSameOpponents} wins a day '
            'against the same opponents, and ${ContestInfo.dailyCapTotal} online wins a day in total, count. '
            'A win against the computer is reported by your phone when the game ends, so you must be signed in and '
            'online; at most ${ContestInfo.botDailyCapPerGame} wins a day in each game and ${ContestInfo.botDailyCapTotal} '
            'a day in total count, a game must last at least ${ContestInfo.botMinGameSeconds} seconds, and wins reported '
            'too quickly or in an odd way are ignored (days in India time). Most points ranks highest; on equal '
            'points, whoever reached that total first ranks higher.'),
    ('Fair play and changes',
        'The Organiser may disqualify entries that break these rules, remove wins gained by cheating or exploits, '
            'and change or cancel the contest if it cannot run as planned (for example because of fraud or technical '
            'failure). The Organiser\'s decisions are final.'),
    ('Google', 'Google is not a sponsor of or involved in this contest.'),
    ('Privacy',
        'Entering uses your username, your password (stored only as a secure hash) and your online win count. '
            'You can delete your account any time in Home > Account. See Home > Privacy.'),
  ];

  @override
  Widget build(BuildContext context) {
    return AccountPage(children: [
      const PageHeader(label: 'Contest', title: 'Official Rules'),
      const SizedBox(height: 12),
      for (final (title, text) in sections) InfoCard(title: title, child: Text(text)),
    ]);
  }
}
