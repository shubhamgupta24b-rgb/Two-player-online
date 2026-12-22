/// The online-winners contest, shown on Home, the leaderboard and the Official Rules.
/// Keep in step with server/src/accounts/contest.js and server/src/pages/contest.js.
abstract final class ContestInfo {
  static const rankedGames = 'every online multiplayer game';
  /// The one-line explanation shown on the leaderboard.
  static const howRankingWorks =
      'How Online Wins work: each game you win while signed in and online counts as 1 Online Win, whether you beat other players or bots, or finish a solo game by reaching its goal, in games of 1 to 6 players. Ranked by number of Online Wins.';
  static const botDailyCapTotal = 20;
  static const botDailyCapPerGame = 5;
  static const botMinGameSeconds = 10;
  static const dailyCapSameOpponents = 5;
  static const dailyCapTotal = 40;
}
