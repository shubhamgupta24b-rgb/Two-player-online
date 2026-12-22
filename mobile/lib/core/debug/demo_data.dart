import 'package:flutter/foundation.dart';

/// Debug builds only: swaps the server's coin and leaderboard replies for worst-case or
/// empty data, so every screen can be checked against long names, huge counts and empty
/// lists. Switched from Settings in debug builds; release builds never read it
/// ([kDebugMode] is a compile-time false there, so the fixtures are tree-shaken out).
enum DemoData {
  real('Real'),
  worst('Worst case'),
  empty('Empty');

  const DemoData(this.label);
  final String label;
}

abstract final class DemoDataSwitch {
  static final mode = ValueNotifier<DemoData>(DemoData.real);

  /// True when a debug build is showing fixture data instead of the server's.
  static bool get active => kDebugMode && mode.value != DemoData.real;

  /// The fixture reply for a GET to [path], or null to ask the real server.
  /// Only reads are replaced: sign-in, wins and withdrawals always go to the server.
  static Map<String, dynamic>? reply(String method, String path) {
    if (!active || method != 'GET') return null;
    final worst = mode.value == DemoData.worst;
    if (path.startsWith('/api/leaderboard')) {
      return worst ? worstLeaderboard() : emptyLeaderboard;
    }
    if (path.startsWith('/api/coins')) {
      return worst ? worstCoins() : emptyCoins;
    }
    return null;
  }

  /// Usernames are 3 to 20 characters: a letter, then letters, digits or _
  /// (account_auth_screen.dart). Each row breaks something different.
  static Map<String, dynamic> worstLeaderboard() => {
        'ok': true,
        'features': {'botWins': true},
        'mine': {'online': 1, 'bots': 0},
        'top': [
          {'rank': 1, 'username': 'Subramanian_Venkat99', 'wins': 999999},
          {'rank': 2, 'username': 'Jo1', 'wins': 120450},
          {'rank': 3, 'username': 'Konstantinos_Papado', 'wins': 98304},
          {'rank': 4, 'username': 'aleksandra_wisniewsk', 'wins': 12034},
          {'rank': 5, 'username': 'MMMMMMMMMMMMMMMMMMMM', 'wins': 1284},
          {'rank': 6, 'username': 'Christopher_Alexand', 'wins': 1000},
          {'rank': 7, 'username': 'dana', 'wins': 1},
        ],
        'me': {'username': 'Muthukrishnan_Ravi', 'wins': 1, 'rank': 1284},
      };

  static const emptyLeaderboard = <String, dynamic>{
    'ok': true,
    'features': {'botWins': true},
    'top': <Object>[],
    'me': {'username': 'Jo1', 'wins': 0, 'rank': 0},
  };

  static Map<String, dynamic> worstCoins() {
    final t = DateTime(2026, 11, 2, 21, 40).millisecondsSinceEpoch;
    return {
      'ok': true,
      'coins': 999999,
      'adViews': 99999,
      'onlineWins': 999999,
      'coinsRequested': 250000,
      'withdrawals': [
        {'id': 'w3', 'coins': 250000, 'rupees': 2500, 'upi': 'bartholomew.fitzgerald****@okhdfcbank', 'status': 'pending', 'createdAt': t},
        {'id': 'w2', 'coins': 1000, 'rupees': 10, 'upi': 'jo****@ybl', 'status': 'paid', 'createdAt': t},
        {'id': 'w1', 'coins': 5000, 'rupees': 50, 'upi': 'muthukrishnan.ravi****@oksbi', 'status': 'rejected'},
      ],
    };
  }

  static const emptyCoins = <String, dynamic>{
    'ok': true,
    'coins': 0,
    'adViews': 0,
    'onlineWins': 0,
    'coinsRequested': 0,
    'withdrawals': <Object>[],
  };
}
