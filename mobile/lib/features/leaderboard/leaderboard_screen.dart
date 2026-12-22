import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/auth/account_api.dart';
import '../../core/auth/authentication_manager.dart';
import '../../core/coins/coin_wallet.dart' show CoinRules;
import '../../core/ui/app_ui.dart';
import '../../core/ui/components.dart';
import '../account/account_auth_screen.dart';
import '../account/account_widgets.dart';
import 'contest_info.dart';
import 'official_rules_screen.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  LeaderboardData? data;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthenticationManager>();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      LeaderboardData d;
      try {
        d = await auth.api.leaderboard(token: auth.accountToken);
      } on AccountException catch (e) {
        if (e.code != 'UNAUTHORIZED' || !auth.isAccount) rethrow;
        await auth.accountExpired();
        d = await auth.api.leaderboard();
      }
      if (mounted) setState(() => data = d);
    } on AccountException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = AccountException.messageFor('INTERNAL'));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _rules() =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => const OfficialRulesScreen()));

  Future<void> _signIn() async {
    final ok = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const AccountAuthScreen(startWithSignUp: true)));
    if (ok == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthenticationManager>();
    final t = context.tk;
    final d = data;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  children: [
                    const PageHeader(label: 'Online Wins', title: 'Leaderboard'),
                    const SizedBox(height: 12),
                    Text(ContestInfo.howRankingWorks,
                        key: const Key('how_ranking_works'),
                        style: t.styles.bodySmall.copyWith(color: t.onBgMuted)),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('open_rules'),
                        style: TextButton.styleFrom(minimumSize: const Size(kTouchTarget, kTouchTarget)),
                        onPressed: _rules,
                        child: const Text('Official Rules'),
                      ),
                    ),
                    if (!auth.isAccount)
                      InfoCard(
                        title: 'Playing as guest',
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const Text('Guests are not ranked. Create a free account to collect wins.'),
                          const SizedBox(height: 10),
                          GoldButton('Sign in to be ranked', height: 50, fontSize: 18, onPressed: _signIn),
                        ]),
                      )
                    else if (d?.me != null)
                      InfoCard(
                        title: 'You: ${d!.me!.username}',
                        child: Text(d.me!.rank > 0
                            ? 'Rank #${CoinRules.count(d.me!.rank)} with ${CoinRules.count(d.me!.wins)} Online ${d.me!.wins == 1 ? 'Win' : 'Wins'}'
                            : 'No ranked wins yet. Win a game while online to get on the board.',
                            key: const Key('my_rank')),
                      )
                    else if (loading && d == null)
                      // Same card, same size, while the board loads: nothing below it jumps.
                      const InfoCard(title: '\u00A0', child: _Bar(width: 190)),
                    if (auth.isAccount && d?.myOnline != null && d?.myBots != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('${CoinRules.count(d!.myOnline!)} against players, ${CoinRules.count(d.myBots!)} against bots',
                            key: const Key('my_split'),
                            style: t.styles.bodySmall.copyWith(color: t.onBgMuted)),
                      ),
                    const SizedBox(height: 4),
                    if (loading && d == null) ...[
                      // Placeholder rows the size of real rows instead of a small spinner.
                      const _WinsHeader(),
                      for (var i = 0; i < 6; i++) const _RankRow.loading(),
                    ] else if (error != null && d == null)
                      InfoCard(
                        title: 'Can\'t load the leaderboard',
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(error!),
                          const SizedBox(height: 10),
                          KitButton('Try again', height: 48, onPressed: _load),
                        ]),
                      )
                    else if (d != null && d.top.isEmpty)
                      const InfoCard(
                          title: 'The board is empty',
                          child: Text('The first Online Win puts you at #1.'))
                    else if (d != null) ...[
                      const _WinsHeader(),
                      for (final r in d.top)
                        _RankRow(row: r, me: auth.isAccount && r.username == auth.displayName),
                    ],
                    // At the end, so it can't push the board down when the reply arrives.
                    if (d != null && !d.botWinsCounted)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Wins against bots will start counting as soon as the server is updated.',
                            key: const Key('bot_wins_pending'),
                            textAlign: TextAlign.center,
                            style: t.styles.bodySmall.copyWith(color: t.onBgMuted)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The column title over the wins.
class _WinsHeader extends StatelessWidget {
  const _WinsHeader();
  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(children: [
        const Spacer(),
        Text('ONLINE WINS',
            key: const Key('online_wins_header'),
            style: t.styles.bodySmall.copyWith(
                color: t.onBgMuted, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
      ]),
    );
  }
}

/// A grey bar standing in for a line of text, inside a box of the line's full height.
class _Bar extends StatelessWidget {
  final double width;
  final double height;
  const _Bar({required this.width, this.height = 20});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: Align(
            alignment: Alignment.centerLeft,
            child: Skeleton(width: width, height: 12, radius: 6)),
      );
}

class _RankRow extends StatelessWidget {
  final LeaderboardRow? row;
  final bool me;
  const _RankRow({required LeaderboardRow this.row, required this.me});

  /// The same row while the board loads.
  const _RankRow.loading()
      : row = null,
        me = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final row = this.row;
    final top = row != null && row.rank >= 1 && row.rank <= 3;
    final ink = t.onLight ? FlatPalette.ink : t.text;
    final number = TextStyle(
        fontFamily: Fonts.display, fontSize: 18, color: ink, fontFeatures: kTabular);
    final box = Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: context.skin.surface(
          radius: Radii.lg,
          depth: 0.7,
          tint: top ? Brand.gold.withValues(alpha: 0.35) : null,
          ring: me ? t.accentInk : null),
      child: Row(children: [
        // Room for "#100"; a longer rank shrinks to fit instead of wrapping.
        SizedBox(
          width: 48,
          child: row == null
              ? const _Bar(width: 28, height: 25)
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('#${row.rank}',
                      style: number.copyWith(color: top ? t.accentInk : ink))),
        ),
        Expanded(
          child: row == null
              ? const _Bar(width: 120, height: 25)
              : Text(row.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontFamily: Fonts.body, fontSize: 16, fontWeight: FontWeight.w900, color: ink)),
        ),
        if (me)
          // A tag instead of "(you)" after the name, so a long name can't cut it off.
          Container(
            key: const Key('you_tag'),
            margin: const EdgeInsets.only(left: 8),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: t.accentInk.withValues(alpha: 0.14), borderRadius: Radii.rSm),
            child: Text('YOU',
                style: TextStyle(
                    fontFamily: Fonts.body,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    color: t.accentInk)),
          ),
        const SizedBox(width: 8),
        // Never truncated: the number is what people compare.
        row == null
            ? const _Bar(width: 36, height: 25)
            : Text(CoinRules.count(row.wins), style: number),
      ]),
    );
    if (row == null) return ExcludeSemantics(child: box);
    return Semantics(
      label: 'Rank ${row.rank}, ${row.username}${me ? ' (you)' : ''}, '
          '${row.wins} Online ${row.wins == 1 ? 'Win' : 'Wins'}',
      excludeSemantics: true,
      child: box,
    );
  }
}
