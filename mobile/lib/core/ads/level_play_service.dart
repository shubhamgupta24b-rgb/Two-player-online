import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

/// Outcome of [LevelPlayService.showRewarded].
enum LevelPlayRewardResult { rewarded, failed, dismissed }

/// Unity LevelPlay (ironSource) mediation, run next to AdMob as the Unity Ads
/// fallback (see unity_ads_fallback.dart). [AdMobService] asks AdMob first for every
/// placement and uses this service only when the AdMob ad is not ready or failed to show.
///
/// LevelPlay only runs in release builds (or with --dart-define=LEVELPLAY_ENABLE=true)
/// so debug sessions never produce live-ad impressions or clicks. It starts only after
/// the Google UMP consent flow has allowed ad requests.
class LevelPlayService {
  LevelPlayService._();

  static final instance = LevelPlayService._();

  static const appKey = String.fromEnvironment('LEVELPLAY_APP_KEY');
  static const interstitialUnitId = String.fromEnvironment(
    'LEVELPLAY_INTERSTITIAL_ID',
  );
  static const nativeUnitId = String.fromEnvironment('LEVELPLAY_NATIVE_ID');
  static const rewardedUnitId = String.fromEnvironment('LEVELPLAY_REWARDED_ID');

  static const bool _enabledByBuild =
      kReleaseMode || bool.fromEnvironment('LEVELPLAY_ENABLE');

  /// Interstitials LevelPlay keeps loaded (AdMob fills the rest of the pool).
  static const int interstitialPoolTarget = 3;
  static const int rewardedPoolTarget = 1;
  static const Duration adTimeToLive = Duration(minutes: 45);

  static const _retryDelays = [
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 120),
    Duration(seconds: 300),
  ];

  bool get enabled =>
      _enabledByBuild &&
      appKey.isNotEmpty &&
      interstitialUnitId.isNotEmpty &&
      rewardedUnitId.isNotEmpty &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  bool _initStarted = false;
  bool _ready = false;
  bool _stopped = false;
  bool _showing = false;

  final List<_LpInterstitial> _interstitials = [];
  final List<_LpRewarded> _rewarded = [];
  int _loadingInterstitials = 0;
  int _loadingRewarded = 0;
  int _interstitialFails = 0;
  int _rewardedFails = 0;
  Timer? _interstitialRetry;
  Timer? _rewardedRetry;

  /// True once LevelPlay finished init and can load ads.
  bool get isReady => _ready;

  bool get interstitialReady {
    _expire();
    return enabled && _ready && !_stopped && _interstitials.isNotEmpty;
  }

  bool get rewardedReady {
    _expire();
    return enabled && _ready && !_stopped && _rewarded.isNotEmpty;
  }

  @visibleForTesting
  int get debugInterstitialPoolCount => _interstitials.length;

  /// Starts the SDK. Call only after consent allows ad requests.
  Future<void> initialize() async {
    if (!enabled) return;
    if (_initStarted) {
      if (_stopped && _ready) {
        _stopped = false;
        _fill();
      }
      return;
    }
    _initStarted = true;
    _stopped = false;
    try {
      // The app is not directed at children (COPPA: No).
      await LevelPlayPrivacySettings.setCOPPA(false);
      final request = LevelPlayInitRequest.builder(appKey).build();
      await LevelPlay.init(
        initRequest: request,
        initListener: _InitListener(
          onSuccess: () {
            _ready = true;
            _fill();
          },
          onFailure: (error) {
            debugPrint('LevelPlay init failed: $error');
            // Allow another attempt on the next consent / start-up pass.
            _initStarted = false;
          },
        ),
      );
    } catch (error) {
      debugPrint('LevelPlay init unavailable: $error');
      _initStarted = false;
    }
  }

  /// Consent was withdrawn: drop everything loaded and stop loading.
  void stop() {
    _stopped = true;
    _interstitialRetry?.cancel();
    _rewardedRetry?.cancel();
    for (final ad in _interstitials) {
      ad.dispose();
    }
    for (final ad in _rewarded) {
      ad.dispose();
    }
    _interstitials.clear();
    _rewarded.clear();
  }

  void _expire() {
    final now = DateTime.now();
    bool stale(DateTime t) => now.difference(t) >= adTimeToLive;
    final oldI = _interstitials.where((a) => stale(a.loadedAt)).toList();
    for (final a in oldI) {
      _interstitials.remove(a);
      a.dispose();
    }
    final oldR = _rewarded.where((a) => stale(a.loadedAt)).toList();
    for (final a in oldR) {
      _rewarded.remove(a);
      a.dispose();
    }
    if ((oldI.isNotEmpty || oldR.isNotEmpty) && _ready && !_stopped) _fill();
  }

  void _fill() {
    if (!enabled || !_ready || _stopped) return;
    while (_interstitials.length + _loadingInterstitials <
        interstitialPoolTarget) {
      _loadInterstitial();
    }
    while (_rewarded.length + _loadingRewarded < rewardedPoolTarget) {
      _loadRewarded();
    }
  }

  void _loadInterstitial() {
    _loadingInterstitials++;
    final ad = _LpInterstitial();
    ad.listener.onLoaded = () {
      _loadingInterstitials--;
      _interstitialFails = 0;
      if (_stopped) {
        ad.dispose();
        return;
      }
      ad.loadedAt = DateTime.now();
      _interstitials.add(ad);
    };
    ad.listener.onLoadFailed = (error) {
      _loadingInterstitials--;
      debugPrint('LevelPlay interstitial load failed: $error');
      ad.dispose();
      _interstitialFails++;
      _scheduleRetry(
        _interstitialFails,
        _interstitialRetry,
        (t) => _interstitialRetry = t,
      );
    };
    Future<void>.sync(ad.ad.loadAd).catchError((Object error) {
      if (!ad.settled) {
        ad.settled = true;
        ad.listener.onLoadFailed?.call(error);
      }
    });
  }

  void _loadRewarded() {
    _loadingRewarded++;
    final ad = _LpRewarded();
    ad.listener.onLoaded = () {
      _loadingRewarded--;
      _rewardedFails = 0;
      if (_stopped) {
        ad.dispose();
        return;
      }
      ad.loadedAt = DateTime.now();
      _rewarded.add(ad);
    };
    ad.listener.onLoadFailed = (error) {
      _loadingRewarded--;
      debugPrint('LevelPlay rewarded load failed: $error');
      ad.dispose();
      _rewardedFails++;
      _scheduleRetry(_rewardedFails, _rewardedRetry, (t) => _rewardedRetry = t);
    };
    Future<void>.sync(ad.ad.loadAd).catchError((Object error) {
      if (!ad.settled) {
        ad.settled = true;
        ad.listener.onLoadFailed?.call(error);
      }
    });
  }

  void _scheduleRetry(int fails, Timer? current, void Function(Timer?) assign) {
    if (current?.isActive ?? false) return;
    final delay = _retryDelays[(fails - 1).clamp(0, _retryDelays.length - 1)];
    assign(Timer(delay, _fill));
  }

  /// Shows one loaded LevelPlay interstitial. Resolves true if it was shown.
  Future<bool> showInterstitial() async {
    _expire();
    if (!interstitialReady || _showing) return false;
    final pooled = _interstitials.removeAt(0);
    var ready = false;
    try {
      ready = await pooled.ad.isAdReady();
    } catch (_) {}
    if (!ready) {
      pooled.dispose();
      _fill();
      return false;
    }
    _showing = true;
    final done = Completer<bool>();
    var displayed = false;
    pooled.listener.onDisplayed = () => displayed = true;
    pooled.listener.onClosed = () {
      if (!done.isCompleted) done.complete(true);
    };
    pooled.listener.onDisplayFailed = (error) {
      debugPrint('LevelPlay interstitial display failed: $error');
      if (!done.isCompleted) done.complete(false);
    };
    final watchdog = Timer(const Duration(minutes: 2), () {
      if (!done.isCompleted) done.complete(displayed);
    });
    Future<void>.sync(pooled.ad.showAd).catchError((Object error) {
      debugPrint('LevelPlay interstitial show failed: $error');
      if (!done.isCompleted) done.complete(false);
    });
    final shown = await done.future;
    watchdog.cancel();
    _showing = false;
    pooled.dispose();
    _fill();
    return shown;
  }

  /// Shows one loaded LevelPlay rewarded ad, or returns null when none is ready.
  /// [onReward] runs at most once, only when LevelPlay reports the reward.
  Future<LevelPlayRewardResult?> showRewarded(VoidCallback onReward) async {
    _expire();
    if (!rewardedReady || _showing) return null;
    final pooled = _rewarded.removeAt(0);
    var ready = false;
    try {
      ready = await pooled.ad.isAdReady();
    } catch (_) {}
    if (!ready) {
      pooled.dispose();
      _fill();
      return null;
    }
    _showing = true;
    final done = Completer<LevelPlayRewardResult>();
    var rewardGranted = false;
    pooled.listener.onRewarded = () {
      if (rewardGranted) return;
      rewardGranted = true;
      try {
        onReward();
      } catch (error) {
        debugPrint('LevelPlay reward callback failed: $error');
      }
    };
    pooled.listener.onClosed = () {
      if (!done.isCompleted) {
        done.complete(
          rewardGranted
              ? LevelPlayRewardResult.rewarded
              : LevelPlayRewardResult.dismissed,
        );
      }
    };
    pooled.listener.onDisplayFailed = (error) {
      debugPrint('LevelPlay rewarded display failed: $error');
      if (!done.isCompleted) done.complete(LevelPlayRewardResult.failed);
    };
    final watchdog = Timer(const Duration(minutes: 2), () {
      if (!done.isCompleted) {
        done.complete(
          rewardGranted
              ? LevelPlayRewardResult.rewarded
              : LevelPlayRewardResult.failed,
        );
      }
    });
    Future<void>.sync(pooled.ad.showAd).catchError((Object error) {
      debugPrint('LevelPlay rewarded show failed: $error');
      if (!done.isCompleted) done.complete(LevelPlayRewardResult.failed);
    });
    final result = await done.future;
    watchdog.cancel();
    _showing = false;
    pooled.dispose();
    _fill();
    return result;
  }
}

class _InitListener implements LevelPlayInitListener {
  _InitListener({required this.onSuccess, required this.onFailure});
  final VoidCallback onSuccess;
  final void Function(Object error) onFailure;

  @override
  void onInitSuccess(LevelPlayConfiguration configuration) => onSuccess();

  @override
  void onInitFailed(LevelPlayInitError error) => onFailure(error);
}

/// Mutable callbacks so one ad object can be loaded, then shown, with one listener.
class _FullScreenListener {
  VoidCallback? onLoaded;
  void Function(Object error)? onLoadFailed;
  VoidCallback? onDisplayed;
  void Function(Object error)? onDisplayFailed;
  VoidCallback? onClosed;
  VoidCallback? onRewarded;
}

class _LpInterstitial {
  _LpInterstitial() {
    ad = LevelPlayInterstitialAd(adUnitId: LevelPlayService.interstitialUnitId);
    ad.setListener(_InterstitialListener(this));
  }
  late final LevelPlayInterstitialAd ad;
  final listener = _FullScreenListener();
  DateTime loadedAt = DateTime.now();
  bool settled = false;
  void dispose() {
    Future<void>.sync(ad.dispose).catchError((Object error) {
      debugPrint('LevelPlay interstitial dispose failed: $error');
    });
  }
}

class _LpRewarded {
  _LpRewarded() {
    ad = LevelPlayRewardedAd(adUnitId: LevelPlayService.rewardedUnitId);
    ad.setListener(_RewardedListener(this));
  }
  late final LevelPlayRewardedAd ad;
  final listener = _FullScreenListener();
  DateTime loadedAt = DateTime.now();
  bool settled = false;
  void dispose() {
    Future<void>.sync(ad.dispose).catchError((Object error) {
      debugPrint('LevelPlay rewarded dispose failed: $error');
    });
  }
}

class _InterstitialListener implements LevelPlayInterstitialAdListener {
  _InterstitialListener(this.o);
  final _LpInterstitial o;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) {
    if (o.settled) return;
    o.settled = true;
    o.listener.onLoaded?.call();
  }

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    if (o.settled) return;
    o.settled = true;
    o.listener.onLoadFailed?.call(error);
  }

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) {}

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) => o.listener.onDisplayed?.call();

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) =>
      o.listener.onDisplayFailed?.call(error);

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) {}

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) => o.listener.onClosed?.call();
}

class _RewardedListener implements LevelPlayRewardedAdListener {
  _RewardedListener(this.o);
  final _LpRewarded o;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) {
    if (o.settled) return;
    o.settled = true;
    o.listener.onLoaded?.call();
  }

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    if (o.settled) return;
    o.settled = true;
    o.listener.onLoadFailed?.call(error);
  }

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) => o.listener.onDisplayed?.call();

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) =>
      o.listener.onDisplayFailed?.call(error);

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) => o.listener.onClosed?.call();

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) {}

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) {}

  @override
  void onAdRewarded(LevelPlayReward reward, LevelPlayAdInfo adInfo) =>
      o.listener.onRewarded?.call();
}
