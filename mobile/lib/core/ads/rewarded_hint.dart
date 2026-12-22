import 'package:flutter/material.dart';
import '../ui/components.dart';
import '../ui/icons/game_icons.dart';
import 'ad_mob_service.dart';

/// Limits how often a rewarded hint can be granted: [maxPerRound] uses per
/// level or word, plus a short [cooldown] after each grant so it cannot be looped.
class HintGate {
  HintGate({
    this.maxPerRound = 1,
    this.cooldown = const Duration(seconds: 20),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int maxPerRound;
  final Duration cooldown;
  final DateTime Function() _clock;

  int usedThisRound = 0;
  DateTime? lastUsed;

  void startRound() {
    usedThisRound = 0;
  }

  bool get canUse {
    if (usedThisRound >= maxPerRound) return false;
    final last = lastUsed;
    if (last != null && _clock().difference(last) < cooldown) return false;
    return true;
  }

  String get blockedReason {
    if (usedThisRound >= maxPerRound) {
      return 'No hints left this round';
    }
    return 'Hint cooling down, try again shortly';
  }

  void registerUse() {
    usedThisRound++;
    lastUsed = _clock();
  }
}

/// Watch a rewarded ad and grant [onHint] only when the SDK pays out the reward.
/// Shows "Ad not ready, try again" (or [gate.blockedReason]) when it cannot.
Future<bool> requestRewardedHint({
  required BuildContext context,
  required HintGate gate,
  required VoidCallback onHint,
  String notReadyMessage = 'Ad not ready, try again',
}) async {
  if (!gate.canUse) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(gate.blockedReason)));
    }
    return false;
  }
  if (AdMobService.instance.consumeBonusHint()) {
    gate.registerUse();
    onHint();
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Used your bonus hint!')));
    }
    return true;
  }
  final result = await AdMobService.instance.showRewarded(
    onReward: () {
      gate.registerUse();
      onHint();
    },
  );
  if (!context.mounted) return result == RewardedShowResult.rewarded;
  if (result == RewardedShowResult.notReady) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(notReadyMessage)));
  }
  return result == RewardedShowResult.rewarded;
}

/// Compact hint control: a lightbulb plus a play/ad mark.
class RewardedHintButton extends StatelessWidget {
  final HintGate gate;
  final VoidCallback onHint;
  final String label;
  final bool enabled;
  const RewardedHintButton({
    super.key,
    required this.gate,
    required this.onHint,
    this.label = 'Hint',
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final open = enabled && gate.canUse;
    return TextButton.icon(
      onPressed: !enabled
          ? null
          : () => requestRewardedHint(
              context: context,
              gate: gate,
              onHint: onHint,
            ),
      icon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameIcon(
            GameIcons.lightbulb,
            size: 18,
            color: open ? const Color(0xFFFFE08A) : Colors.white38,
          ),
          const SizedBox(width: 2),
          GameIcon(
            GameIcons.play,
            size: 14,
            color: open ? Colors.white70 : Colors.white38,
          ),
        ],
      ),
      label: Text(open ? label : (enabled ? 'Hint used' : label)),
    );
  }
}
