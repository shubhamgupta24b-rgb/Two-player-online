import 'package:flutter/material.dart';

import '../../core/auth/account_api.dart';
import '../../core/coins/coin_wallet.dart';
import '../../core/ui/components.dart';
import '../account/account_screen.dart';
import '../account/account_widgets.dart';
import 'coin_widgets.dart';

/// Home > Coins: the balance, how coins are earned, and the withdrawal request.
/// No money is sent from the app: a request holds the coins and records the UPI ID.
class CoinsScreen extends StatefulWidget {
  final CoinWallet? wallet;
  const CoinsScreen({super.key, this.wallet});
  @override
  State<CoinsScreen> createState() => _CoinsScreenState();
}

class _CoinsScreenState extends State<CoinsScreen> {
  late final CoinWallet w = widget.wallet ?? CoinWallet.instance;
  final upi = TextEditingController();
  bool busy = false;

  static final _upiRe = RegExp(
    r'^[A-Za-z0-9][A-Za-z0-9._-]{1,63}@[A-Za-z][A-Za-z0-9.]{1,31}$',
  );

  @override
  void initState() {
    super.initState();
    w.refresh();
  }

  @override
  void dispose() {
    upi.dispose();
    super.dispose();
  }

  Future<void> _withdraw() async {
    final id = upi.text.trim();
    if (!_upiRe.hasMatch(id)) {
      showToast(
        context,
        'Enter a valid UPI ID, like name@bank',
        tone: Tone.warn,
      );
      return;
    }
    final coins = w.withdrawableCoins;
    final sure = await confirmAction(
      context,
      title: 'Withdraw ${CoinRules.rupees(coins)}?',
      message:
          '${CoinRules.count(coins)} coins will be held for a payout to $id. '
          'Check the UPI ID: payouts go to this ID.',
      confirm: 'Request',
      cancel: 'Back',
      emoji: null,
    );
    if (!sure || !mounted) return;
    setState(() => busy = true);
    try {
      final r = await w.withdraw(id);
      if (!mounted) return;
      upi.clear();
      showToast(
        context,
        'Request sent: ${CoinRules.rupees(r.coins)} to ${r.upi}',
        tone: Tone.success,
      );
    } on AccountException catch (e) {
      if (mounted) {
        showToast(
          context,
          e.message,
          tone: Tone.warn,
          duration: const Duration(seconds: 4),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static String _date(DateTime? d) {
    if (d == null) return '';
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  static String _status(String s) => switch (s) {
    'pending' => 'Requested',
    'paid' => 'Paid',
    'rejected' => 'Not paid, coins returned',
    _ => s,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: w,
    builder: (context, _) => AccountPage(children: _children(context)),
  );

  List<Widget> _children(BuildContext context) {
    final t = context.tk;
    final note = t.styles.bodySmall.copyWith(
      color: t.onLight ? t.onBg : t.label,
    );
    if (!w.active) {
      return [
        const PageHeader(label: 'Earn coins for Online Wins', title: 'Coins'),
        const SizedBox(height: 12),
        const CoinRateBanner(),
        const SizedBox(height: 10),
        const InfoCard(
          title: 'Sign in to earn',
          child: Text(
            'Signed-in players get ${CoinRules.coinsPerWin} coin for every Online Win: a game '
            'won online against other players, a game won against the computer, or a solo game '
            'finished by reaching its goal. Guests can play every game, but do not earn coins.',
          ),
        ),
        GoldButton(
          'Sign in',
          height: 54,
          fontSize: 19,
          onPressed: () => Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const AccountScreen()),
          ),
        ),
      ];
    }
    return [
      const PageHeader(label: 'Coins', title: 'Your coins'),
      const SizedBox(height: 12),
      InfoCard(
        child: Row(
          children: [
            const CoinGlyph(size: 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Placeholders of the same size until the first reply, so nothing jumps.
                  _Known(
                    known: w.known,
                    bar: 150,
                    child: Text(
                      CoinRules.coinsLabel(w.coins),
                      key: const Key('coins_screen_balance'),
                      style: TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        fontFeatures: kTabular,
                        color: t.text,
                      ),
                    ),
                  ),
                  _Known(
                    known: w.known,
                    bar: 170,
                    child: Text(
                      'Worth ${CoinRules.rupees(w.coins)}  |  ${CoinRules.count(w.onlineWins)} Online ${w.onlineWins == 1 ? 'Win' : 'Wins'}',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const CoinRateBanner(),
      const SizedBox(height: 10),
      const InfoCard(
        title: 'How you earn',
        child: Text(
          '${CoinRules.coinsPerWin} coin for every Online Win while signed in: games won online '
          'against other players or the computer, and solo games finished by reaching their goal '
          '(for example solving a puzzle). Ads do not earn coins. Up to 200 coins a day from wins.',
        ),
      ),
      if (w.canWithdraw) ...[
        InfoCard(
          title: 'Withdraw ${CoinRules.rupees(w.withdrawableCoins)}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Request a payout of ${CoinRules.coinsLabel(w.withdrawableCoins)} to your UPI ID.',
              ),
              const SizedBox(height: 10),
              AccountField(
                fieldKey: const Key('coins_upi'),
                controller: upi,
                hint: 'UPI ID, like name@okaxis',
                maxLength: 96,
                // UPI IDs look like emails: the keyboard with @ and no capitals, and the
                // Withdraw button kept in view above it.
                keyboard: TextInputType.emailAddress,
                keepVisibleBelow: 96,
                action: TextInputAction.done,
                onSubmitted: (_) => busy ? null : _withdraw(),
              ),
            ],
          ),
        ),
        GoldButton(
          busy
              ? 'Sending…'
              : 'Withdraw ${CoinRules.rupees(w.withdrawableCoins)}',
          key: const Key('coins_withdraw'),
          height: 54,
          fontSize: 19,
          onPressed: busy ? null : _withdraw,
        ),
      ] else
        InfoCard(
          title:
              'Withdraw from ${CoinRules.count(CoinRules.minWithdrawCoins)} coins',
          child: Text(
            w.coins >= CoinRules.minWithdrawCoins
                ? 'Your newest coins are still being added. Open this page again in a moment.'
                : 'You need ${CoinRules.count(w.coinsToMinimum)} more ${w.coinsToMinimum == 1 ? 'coin' : 'coins'} '
                      '(${CoinRules.rupees(CoinRules.minWithdrawCoins)} is the smallest withdrawal).',
          ),
        ),
      if (w.withdrawals.isNotEmpty) ...[
        const SizedBox(height: 16),
        const SectionTitle('Your requests'),
        for (final r in w.withdrawals)
          InfoCard(
            title: '${CoinRules.rupees(r.coins)} to ${r.upi}',
            // Parts joined only when present: no dangling "|" when the date is missing.
            child: Text(
              [_status(r.status), CoinRules.coinsLabel(r.coins), _date(r.createdAt)]
                  .where((s) => s.isNotEmpty)
                  .join('  |  '),
            ),
          ),
      ],
      const SizedBox(height: 8),
      Text(
        'Coins have no cash value until a withdrawal request is approved and paid.',
        textAlign: TextAlign.center,
        style: note,
      ),
    ];
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontFamily: Fonts.body,
        fontSize: 13,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.6,
        color: context.tk.onBg,
      ),
    ),
  );
}

/// [child] once the wallet has heard from the server (or has a saved balance); before
/// that, a grey bar in a box of the same line height.
class _Known extends StatelessWidget {
  final bool known;
  final double bar;
  final Text child;
  const _Known({required this.known, required this.bar, required this.child});
  @override
  Widget build(BuildContext context) {
    if (known) return child;
    final size = child.style?.fontSize ?? DefaultTextStyle.of(context).style.fontSize ?? 14;
    return Stack(children: [
      Text('\u00A0', style: child.style),
      Positioned.fill(
        child: Align(
          alignment: Alignment.centerLeft,
          child: Skeleton(width: bar, height: size * 0.7, radius: 6),
        ),
      ),
    ]);
  }
}
