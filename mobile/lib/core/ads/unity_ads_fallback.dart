import 'package:flutter/foundation.dart';

import 'level_play_service.dart';

/// Result of showing a Unity fallback rewarded ad.
enum UnityFallbackRewardResult {
  /// The Unity ad was watched to completion and Unity reported the reward.
  rewarded,

  /// The Unity ad was shown but closed before the reward was earned.
  dismissed,

  /// The Unity ad could not be shown.
  failed,
}

/// The Unity Ads fallback used only when the matching AdMob ad is not ready or
/// failed to show. In this app Unity Ads is reached through Unity LevelPlay
/// mediation (the LevelPlay Unity Ads network adapter), which already ships in
/// the code 43 release.
///
/// AdMob stays first for every placement. A fallback is asked only after AdMob
/// has nothing ready or its ad failed to show, and a rewarded fallback grants
/// the reward only when Unity reports it.
abstract class UnityAdsFallback {
  /// Whether a Unity interstitial is loaded and can be shown now.
  bool get interstitialReady;

  /// Whether a Unity rewarded ad is loaded and can be shown now.
  bool get rewardedReady;

  /// Whether a Unity native ad can be requested and shown now.
  bool get nativeReady;

  /// Shows one Unity interstitial. Resolves true only if it was displayed.
  Future<bool> showInterstitial();

  /// Shows one Unity rewarded ad, or returns null when none is ready.
  /// [onReward] must run at most once, only when Unity reports the reward.
  Future<UnityFallbackRewardResult?> showRewarded(VoidCallback onReward);
}

/// Default fallback: the LevelPlay Unity Ads mediation already in the app.
class LevelPlayUnityFallback implements UnityAdsFallback {
  const LevelPlayUnityFallback();

  LevelPlayService get _lp => LevelPlayService.instance;

  @override
  bool get interstitialReady => _lp.interstitialReady;

  @override
  bool get rewardedReady => _lp.rewardedReady;

  /// LevelPlay native ads are not wired into the native card yet (see
  /// [LevelPlayService.nativeUnitId]); the AdMob native card is unchanged.
  @override
  bool get nativeReady => false;

  @override
  Future<bool> showInterstitial() => _lp.showInterstitial();

  @override
  Future<UnityFallbackRewardResult?> showRewarded(VoidCallback onReward) async {
    final result = await _lp.showRewarded(onReward);
    return switch (result) {
      null => null,
      LevelPlayRewardResult.rewarded => UnityFallbackRewardResult.rewarded,
      LevelPlayRewardResult.dismissed => UnityFallbackRewardResult.dismissed,
      LevelPlayRewardResult.failed => UnityFallbackRewardResult.failed,
    };
  }
}

/// A fallback that never has an ad, for tests or builds without Unity.
class NoUnityFallback implements UnityAdsFallback {
  const NoUnityFallback();

  @override
  bool get interstitialReady => false;
  @override
  bool get rewardedReady => false;
  @override
  bool get nativeReady => false;
  @override
  Future<bool> showInterstitial() async => false;
  @override
  Future<UnityFallbackRewardResult?> showRewarded(
    VoidCallback onReward,
  ) async => null;
}
