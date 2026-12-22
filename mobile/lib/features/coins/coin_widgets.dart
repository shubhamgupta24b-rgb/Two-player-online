import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/coins/coin_wallet.dart';
import '../../core/ui/components.dart';

/// A small gold coin, drawn (no image, no emoji).
class CoinGlyph extends StatelessWidget {
  final double size;
  const CoinGlyph({super.key, this.size = 24});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _CoinPainter()),
    ),
  );
}

class _CoinPainter extends CustomPainter {
  const _CoinPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = Skin.accentDeep);
    canvas.drawCircle(
      c - Offset(0, r * 0.06),
      r * 0.86,
      Paint()..color = Skin.accent,
    );
    canvas.drawCircle(
      c - Offset(0, r * 0.06),
      r * 0.56,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.14
        ..color = Skin.accentDeep.withValues(alpha: 0.55),
    );
    canvas.drawCircle(
      c + Offset(-r * 0.32, -r * 0.4),
      r * 0.14,
      Paint()..color = Colors.white.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(_CoinPainter oldDelegate) => false;
}

/// "100 coins = Rs 1. Withdraw to UPI from 1,000 coins (Rs 10)."
class CoinRateBanner extends StatelessWidget {
  const CoinRateBanner({super.key});
  static final text =
      '${CoinRules.coinsPerRupee} coins = ${CoinRules.rupees(CoinRules.coinsPerRupee)}. '
      'Coins can be withdrawn to UPI from ${CoinRules.count(CoinRules.minWithdrawCoins)} coins '
      '(${CoinRules.rupees(CoinRules.minWithdrawCoins)}).';
  @override
  Widget build(BuildContext context) => Container(
    key: const Key('coin_rate_banner'),
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: Brand.gold,
      borderRadius: BorderRadius.circular(Radii.tile + 2),
      border: const Border(
        bottom: BorderSide(color: Skin.accentDeep, width: 3),
      ),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontFamily: Fonts.body,
        fontSize: 13.5,
        height: 1.3,
        fontWeight: FontWeight.w900,
        color: Skin.onAccent,
      ),
    ),
  );
}

/// The coin balance on Home. Signed in: balance, rupee value, Online Wins, progress to the
/// first withdrawal. Guest: a prompt to sign in to earn coins (play is never blocked).
class CoinCard extends StatelessWidget {
  final VoidCallback onOpen;
  final VoidCallback onSignIn;
  final CoinWallet? wallet;
  const CoinCard({
    super.key,
    required this.onOpen,
    required this.onSignIn,
    this.wallet,
  });

  @override
  Widget build(BuildContext context) {
    final w = wallet ?? CoinWallet.instance;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final title = TextStyle(
          fontFamily: Fonts.display,
          fontSize: 24,
          fontWeight: FontWeight.w900,
          color: context.skin.ink,
        );
        final sub = TextStyle(
          fontFamily: Fonts.body,
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: context.tk.label,
        );
        if (!w.active) {
          return SkinPanel(
            key: const Key('coin_card_guest'),
            radius: Radii.card,
            onTap: onSignIn,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const CoinGlyph(size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Earn coins for Online Wins', style: title),
                          const SizedBox(height: 2),
                          Text(
                            'Sign in: every Online Win = ${CoinRules.coinsPerWin} coin.',
                            style: sub,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _Pill(
                      const ['Sign in'],
                      onTap: onSignIn,
                      key: const Key('coin_sign_in'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const CoinRateBanner(),
              ],
            ),
          );
        }
        final progress = (w.coins / CoinRules.minWithdrawCoins).clamp(0.0, 1.0);
        // Until the first reply (nothing cached yet) the numbers are placeholders of the
        // same size, so the card doesn't change height or jump when they arrive.
        final known = w.known;
        Widget line(String text, TextStyle style, double barWidth, {Key? key}) => known
            ? Text(text, key: key, style: style)
            : Stack(children: [
                Text('\u00A0', style: style),
                Positioned.fill(
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: Skeleton(
                            width: barWidth,
                            height: (style.fontSize ?? 14) * 0.7,
                            radius: 6))),
              ]);
        return SkinPanel(
          key: const Key('coin_card'),
          radius: Radii.card,
          onTap: onOpen,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const CoinGlyph(size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        line(
                          CoinRules.coinsLabel(w.coins),
                          title.copyWith(fontFeatures: kTabular),
                          120,
                          key: const Key('coin_balance'),
                        ),
                        const SizedBox(height: 2),
                        line(
                          '${CoinRules.rupees(w.coins)}  |  ${CoinRules.count(w.onlineWins)} '
                          'Online ${w.onlineWins == 1 ? 'Win' : 'Wins'}',
                          sub,
                          150,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // As wide as its longest label, so it doesn't resize when it changes.
                  _Pill(
                    const ['Coins', 'Withdraw'],
                    index: w.canWithdraw ? 1 : 0,
                    onTap: onOpen,
                    key: const Key('coin_open'),
                  ),
                ],
              ),
              // Always there (full when you can withdraw), so the card keeps its height.
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(Radii.pill),
                child: LinearProgressIndicator(
                  value: known ? progress : 0,
                  minHeight: 8,
                  color: Brand.gold,
                  backgroundColor: context.skin.clayDeep,
                ),
              ),
              const SizedBox(height: 5),
              line(
                w.canWithdraw
                    ? 'Ready to withdraw ${CoinRules.rupees(w.withdrawableCoins)}'
                    : '${CoinRules.count(w.coinsToMinimum)} more '
                        '${w.coinsToMinimum == 1 ? 'coin' : 'coins'} to withdraw',
                sub.copyWith(fontSize: 12.5),
                170,
              ),
              const SizedBox(height: 10),
              const CoinRateBanner(),
            ],
          ),
        );
      },
    );
  }
}

/// The coin count in the Home app bar.
class CoinChip extends StatelessWidget {
  final VoidCallback onTap;
  final CoinWallet? wallet;
  const CoinChip({super.key, required this.onTap, this.wallet});
  @override
  Widget build(BuildContext context) {
    final w = wallet ?? CoinWallet.instance;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) => Semantics(
        button: true,
        label: w.active ? CoinRules.coinsLabel(w.coins) : 'Coins: sign in to earn',
        excludeSemantics: true,
        // A 48 dp tall target around the 40 dp chip; same squash as the other buttons.
        child: Squash(
          key: const Key('coin_chip'),
          enabled: true,
          onTap: onTap,
          builder: (_) => Container(
          constraints: const BoxConstraints(minHeight: kTouchTarget),
          alignment: Alignment.center,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
            decoration: BoxDecoration(
              color: context.skin.clay,
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(
                color: context.tk.light
                    ? Skin.accentDeep
                    : Brand.gold.withValues(alpha: 0.7),
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CoinGlyph(size: 24),
                const SizedBox(width: 6),
                if (w.active && !w.known)
                  const Skeleton(width: 28, height: 12, radius: 6)
                else
                  Text(
                    w.active ? CoinRules.count(w.coins) : '0',
                    style: TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      fontFeatures: kTabular,
                      color: context.skin.ink,
                    ),
                  ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// The gold pill on the coin card. Sized to the longest of [labels] and shows
/// [labels][index], so switching label never changes its width.
class _Pill extends StatelessWidget {
  final List<String> labels;
  final int index;
  final VoidCallback onTap;
  const _Pill(this.labels, {super.key, this.index = 0, required this.onTap});
  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontFamily: Fonts.body,
      fontSize: 14,
      fontWeight: FontWeight.w900,
      color: Skin.onAccent,
    );
    return Semantics(
      button: true,
      label: labels[index],
      excludeSemantics: true,
      child: Squash(
        enabled: true,
        onTap: onTap,
        builder: (down) => Container(
          constraints: const BoxConstraints(minHeight: kTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: down ? Skin.accentDeep : Brand.gold,
            shape: const StadiumBorder(
              side: BorderSide(color: Skin.accentDeep, width: 2),
            ),
          ),
          child: IndexedStack(
            index: index,
            alignment: Alignment.center,
            children: [for (final l in labels) Text(l, style: style)],
          ),
        ),
      ),
    );
  }
}

/// Shows "+1 coin" for a moment when the coin balance went up (an Online Win was credited).
/// Waits until a full-screen ad has closed.
class CoinToastLayer extends StatefulWidget {
  final Widget child;
  final CoinWallet? wallet;
  final bool Function()? adShowing;
  const CoinToastLayer({
    super.key,
    required this.child,
    this.wallet,
    this.adShowing,
  });
  @override
  State<CoinToastLayer> createState() => _CoinToastLayerState();
}

class _CoinToastLayerState extends State<CoinToastLayer> {
  late final CoinWallet _w = widget.wallet ?? CoinWallet.instance;
  int _seenEarned = 0;
  String? _text;
  int _owed = 0;
  Timer? _wait, _hide;

  @override
  void initState() {
    super.initState();
    _seenEarned = _w.earned.value;
    _w.earned.addListener(_onEarned);
  }

  @override
  void dispose() {
    _w.earned.removeListener(_onEarned);
    _wait?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  void _onEarned() {
    final v = _w.earned.value;
    _owed += (v - _seenEarned).clamp(0, 1 << 20);
    _seenEarned = v;
    _whenAdClosed(() {
      if (_owed <= 0) return;
      final n = _owed;
      _owed = 0;
      _show('+$n ${n == 1 ? 'coin' : 'coins'}');
    });
  }

  void _whenAdClosed(VoidCallback then, [int tries = 0]) {
    final busy = widget.adShowing?.call() ?? false;
    if (!busy || tries > 720) {
      _wait?.cancel();
      _wait = Timer(const Duration(milliseconds: 400), () {
        if (mounted) then();
      });
      return;
    }
    _wait?.cancel();
    _wait = Timer(
      const Duration(milliseconds: 250),
      () => _whenAdClosed(then, tries + 1),
    );
  }

  void _show(String text) {
    setState(() => _text = text);
    _hide?.cancel();
    _hide = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _text = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.maybePaddingOf(context)?.top ?? 0;
    final text = _text;
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: top + 10,
          left: 16,
          right: 16,
          child: IgnorePointer(
            // Drops in from the top edge it sits under and goes back up; a fade only with
            // Reduce motion. Interruptible: a new "+n" retargets instead of restarting.
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              reverseDuration: const Duration(milliseconds: 160),
              switchInCurve: Motion.easeOut,
              switchOutCurve: Motion.easeOut,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: Motion.reduced(context)
                    ? child
                    : SlideTransition(
                        position: Tween(begin: const Offset(0, -0.4), end: Offset.zero)
                            .animate(a),
                        child: child),
              ),
              child: text == null
                  ? const SizedBox.shrink()
                  : Center(
                      key: ValueKey(text),
                      child: Semantics(
                        liveRegion: true,
                        label: text,
                        excludeSemantics: true,
                        child: Material(
                          key: const Key('coin_toast'),
                          color: Skin.clay,
                          elevation: 6,
                          shape: const StadiumBorder(
                            side: BorderSide(color: Brand.gold, width: 2),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CoinGlyph(size: 26),
                                const SizedBox(width: 8),
                                Text(
                                  text,
                                  style: const TextStyle(
                                    fontFamily: Fonts.display,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
