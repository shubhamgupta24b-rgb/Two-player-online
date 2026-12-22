import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../coins/coin_wallet.dart';
import 'ad_analytics.dart';
import 'level_play_service.dart';
import 'unity_ads_fallback.dart';

/// Result of [AdMobService.showRewarded]. The reward callback runs only when
/// the SDK reports [onUserEarnedReward].
enum RewardedShowResult { rewarded, notReady, failed, dismissed }

/// Owns the app's ad inventory across all formats so each ad unit is loaded
/// only in its matching format and only one full-screen ad can show at a time.
class AdMobService {
  AdMobService._()
    : _testing = false,
      interstitialPoolSize = defaultInterstitialPoolSize,
      rewardedPoolSize = defaultRewardedPoolSize,
      rewardedInterstitialPoolSize = defaultRewardedInterstitialPoolSize,
      nativePoolSize = defaultNativePoolSize;

  @visibleForTesting
  AdMobService.forTesting({
    int interstitialPoolSize = defaultInterstitialPoolSize,
    int rewardedPoolSize = defaultRewardedPoolSize,
    int rewardedInterstitialPoolSize = defaultRewardedInterstitialPoolSize,
    int nativePoolSize = defaultNativePoolSize,
    DateTime Function()? clock,
  }) : _testing = true,
       interstitialPoolSize = _clampPool(interstitialPoolSize),
       rewardedPoolSize = _clampPool(rewardedPoolSize),
       rewardedInterstitialPoolSize = _clampPool(rewardedInterstitialPoolSize),
       nativePoolSize = _clampPool(nativePoolSize),
       _clock = clock ?? DateTime.now;

  static final instance = AdMobService._();

  final bool _testing;

  /// Told once for each ad the player really saw that earns a coin: an interstitial that
  /// was displayed (counted when it closes), or a rewarded / rewarded-interstitial ad whose
  /// reward was earned. Banners and native ads are not reported.
  void Function(AdViewKind kind)? onAdViewed;

  /// True while a full-screen ad is on screen.
  bool get fullScreenShowing => _showing;

  /// Analytics for ads that were actually shown. Defaults to Firebase Analytics
  /// ([AdShowAnalytics.instance]); tests inject a fake logger.
  AdShowAnalytics adAnalytics = AdShowAnalytics.instance;

  final Map<Ad, AdImpressionTracker> _adTrackers =
      Map<Ad, AdImpressionTracker>.identity();

  /// Starts tracking one AdMob full-screen ad and attaches the revenue callback.
  AdImpressionTracker _trackAdMob(AdWithoutView ad, String format) {
    final tracker = AdImpressionTracker(
      format: format,
      network: AdAnalyticsNetwork.admob,
      unitName: ad.adUnitId,
      analytics: adAnalytics,
    );
    _adTrackers[ad] = tracker;
    try {
      ad.onPaidEvent = (_, valueMicros, precision, currencyCode) {
        tracker.markPaid(valueMicros / 1000000.0, currencyCode);
      };
    } catch (error) {
      _log('Paid event callback unavailable: $error');
    }
    return tracker;
  }

  /// Reports the ad if it was shown, then forgets it. Safe to call twice.
  void _finishTracking(Ad ad, {bool shownIfUnknown = false}) {
    final tracker = _adTrackers.remove(ad);
    tracker?.finish(shownIfUnknown: shownIfUnknown);
  }

  final Map<NativeAd, _NativeAnalytics> _nativeAnalytics =
      Map<NativeAd, _NativeAnalytics>.identity();

  /// Called by the SDK when a native ad records an impression. Reported once
  /// per ad, a moment later so a paid (revenue) event can add value/currency.
  void _onNativeImpression(Ad ad) {
    if (ad is! NativeAd) return;
    final info = _nativeAnalytics[ad];
    if (info == null || info.reported) return;
    info.shown = true;
    info.timer?.cancel();
    info.timer = Timer(_nativeRevenueWait, () => _reportNative(ad));
  }

  void _onNativePaid(Ad ad, double valueMicros, String currencyCode) {
    if (ad is! NativeAd) return;
    final info = _nativeAnalytics[ad];
    if (info == null || info.reported) return;
    info.value = valueMicros / 1000000.0;
    info.currency = currencyCode;
    if (info.shown) _reportNative(ad);
  }

  void _reportNative(NativeAd ad) {
    final info = _nativeAnalytics.remove(ad);
    if (info == null || info.reported || !info.shown) return;
    info.reported = true;
    info.timer?.cancel();
    adAnalytics.adShown(
      format: AdAnalyticsFormat.native,
      network: AdAnalyticsNetwork.admob,
      unitName: ad.adUnitId,
      value: info.value,
      currency: info.currency,
    );
  }

  static const _nativeRevenueWait = Duration(seconds: 3);

  void _counted(AdViewKind kind) {
    final f = onAdViewed;
    if (f == null) return;
    try {
      f(kind);
    } catch (error) {
      _log('Ad view counter failed: $error');
    }
  }

  /// Default preloaded ads per format. A setting may raise these up to
  /// [maxPoolSize] (the most we keep warm at once).
  /// Kept small on purpose (Shubham, Dec 17): few startup requests keep the
  /// show rate and eCPM healthy. Each pool only tops back up to its size when
  /// an ad is used or expires.
  /// Interstitials kept preloaded (one is shown after every game and replaced
  /// immediately).
  static const int defaultInterstitialPoolSize = 1;

  /// Rewarded ads kept preloaded ahead of time (hints, Burst, rewarded
  /// fallbacks), so a hint can show an ad straight away. Two keeps back-to-back
  /// hints ready. Within the 1..10 clamp.
  static const int defaultRewardedPoolSize = 2;
  static const int defaultRewardedInterstitialPoolSize = 1;
  static const int defaultNativePoolSize = 1;
  static const int maxPoolSize = 10;

  /// Loaded ads older than this are discarded and replaced (AdMob's ~1 hour window).
  static const Duration adTimeToLive = Duration(minutes: 55);

  static int _clampPool(int n) => n.clamp(1, maxPoolSize);

  static const _useTestAds =
      !kReleaseMode || bool.fromEnvironment('ADMOB_USE_TEST_ADS');
  static const _disableAdsForTesting =
      kDebugMode && bool.fromEnvironment('RIVALROOMS_DISABLE_ADS');
  static const _appId = String.fromEnvironment('ADMOB_APP_ID');

  static const _interstitialId = _useTestAds
      ? String.fromEnvironment('ADMOB_TEST_INTERSTITIAL_ID')
      : String.fromEnvironment('ADMOB_INTERSTITIAL_ID');
  static const _rewardedId = _useTestAds
      ? String.fromEnvironment('ADMOB_TEST_REWARDED_ID')
      : String.fromEnvironment('ADMOB_REWARDED_ID');
  static const _rewardedInterstitialId = _useTestAds
      ? String.fromEnvironment('ADMOB_TEST_REWARDED_INTERSTITIAL_ID')
      : String.fromEnvironment('ADMOB_REWARDED_INTERSTITIAL_ID');
  static const _nativeId = _useTestAds
      ? String.fromEnvironment('ADMOB_TEST_NATIVE_ID')
      : String.fromEnvironment('ADMOB_NATIVE_ID');

  static const _retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 16),
    Duration(seconds: 32),
    // Long tail so a run of no-fill responses never hammers AdMob.
    Duration(seconds: 64),
    Duration(seconds: 128),
    Duration(seconds: 300),
  ];

  int interstitialPoolSize;
  int rewardedPoolSize;
  int rewardedInterstitialPoolSize;
  int nativePoolSize;
  DateTime Function() _clock = DateTime.now;

  /// Unity Ads fallback, used only when the matching AdMob ad is not ready or
  /// failed to show. Defaults to the LevelPlay Unity Ads mediation.
  UnityAdsFallback _unity = const LevelPlayUnityFallback();

  /// Replaces the Unity Ads fallback (tests inject a fake).
  @visibleForTesting
  set debugUnityFallback(UnityAdsFallback fallback) => _unity = fallback;

  final List<_PooledAd<InterstitialAd>> _interstitials = [];
  final List<_PooledAd<RewardedAd>> _rewarded = [];
  final List<_PooledAd<RewardedInterstitialAd>> _rewardedInterstitials = [];
  final List<_PooledAd<NativeAd>> _native = [];

  int _loadingInterstitials = 0;
  int _loadingRewarded = 0;
  int _loadingRewardedInterstitials = 0;
  int _loadingNative = 0;

  int _interstitialFails = 0;
  int _rewardedFails = 0;
  int _rewardedInterstitialFails = 0;
  int _nativeFails = 0;

  Timer? _interstitialRetry;
  Timer? _rewardedRetry;
  Timer? _rewardedInterstitialRetry;
  Timer? _nativeRetry;

  bool _disposed = false;
  int _consentGeneration = 0;
  VoidCallback? _finishActiveAd;
  Future<void>? _initializing;
  bool _initialized = false;
  Future<InitializationStatus>? _sdkInitialization;
  bool _canRequestAds = false;
  bool _showing = false;

  bool _wasInBackground = false;

  final ValueNotifier<bool> _privacyOptionsAvailable = ValueNotifier(false);

  /// True while consent could not be determined (UMP error / no network) and
  /// ads are requested as non-personalized so the app still earns. A user who
  /// declines consent never lands here: that keeps ad requests off.
  bool _limitedAds = false;
  Timer? _initRetryTimer;
  int _initRetryAttempts = 0;
  static const _initRetryDelays = [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 120),
    Duration(seconds: 300),
  ];
  static const _initRetryMax = 8;

  /// Release-visible log line (shows in `adb logcat -s flutter`).
  static void _log(String message) => debugPrint('RRAds: $message');

  AdRequest _adRequest() => _limitedAds
      ? const AdRequest(nonPersonalizedAds: true)
      : const AdRequest();

  void _cancelInitRetry() {
    _initRetryTimer?.cancel();
    _initRetryTimer = null;
  }

  void _scheduleInitRetry(String reason) {
    if (_disposed || !_supported) return;
    if (_initRetryAttempts >= _initRetryMax) {
      _log(
        'init retry: giving up after $_initRetryAttempts attempts ($reason)',
      );
      return;
    }
    _initRetryTimer?.cancel();
    final delay =
        _initRetryDelays[_initRetryAttempts.clamp(
          0,
          _initRetryDelays.length - 1,
        )];
    _initRetryAttempts++;
    _log('init retry #$_initRetryAttempts in ${delay.inSeconds}s ($reason)');
    _initRetryTimer = Timer(delay, () {
      _initRetryTimer = null;
      unawaited(initialize());
    });
  }

  /// Increments whenever a preloaded [NativeAd] becomes available.
  final ValueNotifier<int> nativeReadyVersion = ValueNotifier(0);

  /// Bonus hint credits earned from opt-in rewarded interstitial ads.
  final ValueNotifier<int> bonusHintCredits = ValueNotifier(0);

  bool get _supported =>
      (_testing || _appId.isNotEmpty) &&
      !_disableAdsForTesting &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  bool get interstitialReady {
    _expire();
    return _canRequestAds &&
        (_interstitials.isNotEmpty || _unity.interstitialReady);
  }

  bool get rewardedReady {
    _expire();
    return _canRequestAds && (_rewarded.isNotEmpty || _unity.rewardedReady);
  }

  bool get rewardedInterstitialReady {
    _expire();
    return _canRequestAds &&
        (_rewardedInterstitials.isNotEmpty || _unity.rewardedReady);
  }

  bool get nativeReady {
    _expire();
    return _canRequestAds && _native.isNotEmpty;
  }

  ValueListenable<bool> get privacyOptionsAvailable => _privacyOptionsAvailable;

  @visibleForTesting
  int get debugInterstitialPoolCount {
    _expire();
    return _interstitials.length;
  }

  @visibleForTesting
  int get debugRewardedPoolCount {
    _expire();
    return _rewarded.length;
  }

  @visibleForTesting
  int get debugRewardedInterstitialPoolCount {
    _expire();
    return _rewardedInterstitials.length;
  }

  @visibleForTesting
  @visibleForTesting
  int get debugNativePoolCount {
    _expire();
    return _native.length;
  }

  /// Raise or lower how many ads we keep preloaded per format (1..[maxPoolSize]).
  void setPoolSizes({
    int? interstitial,
    int? rewarded,
    int? rewardedInterstitial,
    int? native,
  }) {
    if (interstitial != null) interstitialPoolSize = _clampPool(interstitial);
    if (rewarded != null) rewardedPoolSize = _clampPool(rewarded);
    if (rewardedInterstitial != null) {
      rewardedInterstitialPoolSize = _clampPool(rewardedInterstitial);
    }
    if (native != null) nativePoolSize = _clampPool(native);
    _fillPools();
  }

  @visibleForTesting
  void debugSetClock(DateTime Function() clock) => _clock = clock;

  void grantBonusHint([int count = 1]) {
    if (count > 0) bonusHintCredits.value += count;
  }

  bool consumeBonusHint() {
    if (bonusHintCredits.value <= 0) return false;
    bonusHintCredits.value--;
    return true;
  }

  Future<void> initialize() {
    if (!_supported || _disposed) return Future.value();
    if (_initialized && !_limitedAds) return Future.value();
    return _initializing ??= _initialize().whenComplete(() {
      _initializing = null;
    });
  }

  Future<void> _initialize() async {
    final generation = _consentGeneration;
    if (_disposed || generation != _consentGeneration) return;
    _log(
      'init: start (releaseIds=${!_useTestAds}, attempt=$_initRetryAttempts)',
    );
    try {
      final consentUpdated = Completer<void>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () => consentUpdated.complete(),
        (error) => consentUpdated.completeError(error),
      );
      await consentUpdated.future.timeout(const Duration(seconds: 10));
      if (_disposed || generation != _consentGeneration) return;
      await _refreshPrivacyOptionsRequirement();
      var allowed = await ConsentInformation.instance.canRequestAds().timeout(
        const Duration(seconds: 3),
      );
      _log('consent info updated: canRequestAds=$allowed');
      if (_disposed || generation != _consentGeneration) return;
      // Show UMP form after first frame if consent is still required.
      var formUnavailable = false;
      var formPending = false;
      if (!allowed) {
        try {
          final form = Completer<void>();
          ConsentForm.loadAndShowConsentFormIfRequired((error) {
            if (error == null) {
              form.complete();
            } else {
              form.completeError(error);
            }
          });
          await form.future.timeout(const Duration(seconds: 15));
        } on TimeoutException {
          // The form may still be on screen waiting for the user's choice.
          formPending = true;
          _log('consent form still open after 15s');
        } catch (error) {
          formUnavailable = true;
          _log('consent form unavailable: $error');
        }
        if (_disposed || generation != _consentGeneration) return;
        allowed = await ConsentInformation.instance.canRequestAds().timeout(
          const Duration(seconds: 3),
        );
        _log('after consent form: canRequestAds=$allowed');
        await _refreshPrivacyOptionsRequirement();
      }
      if (!allowed && formPending) {
        _scheduleInitRetry('consent form pending');
        return;
      }
      if (!allowed && formUnavailable) {
        // The form could not be shown (error, not a refusal): serve
        // non-personalized ads instead of none.
        _limitedAds = true;
        _setConsent(true);
        await _startSdkAndPreload(generation);
        _scheduleInitRetry(
          'consent form unavailable; running non-personalized',
        );
        return;
      }
      _limitedAds = false;
      _initRetryAttempts = 0;
      _cancelInitRetry();
      _setConsent(allowed);
      if (!_canRequestAds) {
        _log('consent declined/not granted: no ad requests');
        return;
      }
      await _startSdkAndPreload(generation);
    } catch (error, stack) {
      _log('initialization error: $error\n$stack');
      if (_disposed || generation != _consentGeneration) return;
      try {
        var allowed = false;
        try {
          allowed = await ConsentInformation.instance.canRequestAds().timeout(
            const Duration(seconds: 3),
          );
        } catch (e) {
          _log('canRequestAds unavailable: $e');
        }
        if (_disposed || generation != _consentGeneration) return;
        var limited = false;
        if (!allowed) {
          // Consent check failed (network, timeout, UMP misconfiguration).
          // Do not go dark: request non-personalized ads and keep retrying.
          limited = true;
          allowed = true;
          _log('consent check failed -> non-personalized ads');
        }
        _limitedAds = limited;
        _setConsent(allowed);
        await _startSdkAndPreload(generation);
        if (limited) _scheduleInitRetry('consent check failed');
      } catch (fallbackError) {
        _log('fallback init failed: $fallbackError');
        _scheduleInitRetry('sdk init failed');
      }
    }
  }

  Future<void> _startSdkAndPreload(int generation) async {
    try {
      // Not directed at children (COPPA: No): no child or teen treatment tag.
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          ageRestrictedTreatment: AgeRestrictedTreatment.unspecified,
        ),
      );
    } catch (error) {
      _log('AdMob request configuration unavailable: $error');
    }
    _sdkInitialization ??= MobileAds.instance.initialize();
    try {
      final status = await _sdkInitialization!.timeout(
        const Duration(seconds: 20),
        onTimeout: () =>
            throw TimeoutException('Mobile Ads SDK initialization timed out'),
      );
      _log(
        'MobileAds initialized: ${status.adapterStatuses.entries.map((e) => '${e.key}=${e.value.state.name}').join(', ')}',
      );
    } catch (error) {
      // Don't keep a failed/timed-out future: the next retry starts afresh.
      _sdkInitialization = null;
      rethrow;
    }
    if (_disposed || generation != _consentGeneration) return;
    _initialized = true;
    await _refreshPrivacyOptionsRequirement();
    _fillPools();
    // Consent allows ad requests: start LevelPlay too (release builds only).
    unawaited(LevelPlayService.instance.initialize());
  }

  /// Forward app lifecycle transitions. Returning from the background retries
  /// ad start-up if it has not finished. No full-screen ad is shown on resume.
  void handleLifecycleState(AppLifecycleState state) {
    if (_disposed || !_supported) return;
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _wasInBackground = true;
      case AppLifecycleState.resumed:
        if (_wasInBackground) {
          _wasInBackground = false;
          if (!_initialized && _initializing == null) {
            unawaited(initialize());
          }
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _fillPools() {
    _expire();
    _fillInterstitials();
    _fillRewarded();
    _fillRewardedInterstitials();
    _fillNative();
  }

  void _expire() {
    final now = _clock();
    bool staleStandard(_PooledAd ad) =>
        now.difference(ad.loadedAt) >= adTimeToLive;

    var droppedInterstitial = false;
    for (final ad in _interstitials.where(staleStandard).toList()) {
      _interstitials.remove(ad);
      _disposeAd(ad.ad);
      droppedInterstitial = true;
    }
    var droppedRewarded = false;
    for (final ad in _rewarded.where(staleStandard).toList()) {
      _rewarded.remove(ad);
      _disposeAd(ad.ad);
      droppedRewarded = true;
    }
    var droppedRewardedInterstitial = false;
    for (final ad in _rewardedInterstitials.where(staleStandard).toList()) {
      _rewardedInterstitials.remove(ad);
      _disposeAd(ad.ad);
      droppedRewardedInterstitial = true;
    }
    var droppedNative = false;
    for (final ad in _native.where(staleStandard).toList()) {
      _native.remove(ad);
      _disposeAd(ad.ad);
      droppedNative = true;
    }

    if (droppedInterstitial) _fillInterstitials();
    if (droppedRewarded) _fillRewarded();
    if (droppedRewardedInterstitial) _fillRewardedInterstitials();
    if (droppedNative) _fillNative();
  }

  void _fillInterstitials() {
    if (_disposed || !_canRequestAds) return;
    final needed =
        interstitialPoolSize - _interstitials.length - _loadingInterstitials;
    for (var i = 0; i < needed; i++) {
      _loadOneInterstitial();
    }
  }

  void _fillRewarded() {
    if (_disposed || !_canRequestAds) return;
    final needed = rewardedPoolSize - _rewarded.length - _loadingRewarded;
    for (var i = 0; i < needed; i++) {
      _loadOneRewarded();
    }
  }

  void _fillRewardedInterstitials() {
    if (_disposed || !_canRequestAds) return;
    final needed =
        rewardedInterstitialPoolSize -
        _rewardedInterstitials.length -
        _loadingRewardedInterstitials;
    for (var i = 0; i < needed; i++) {
      _loadOneRewardedInterstitial();
    }
  }

  void _fillNative() {
    if (_disposed || !_canRequestAds) return;
    final needed = nativePoolSize - _native.length - _loadingNative;
    for (var i = 0; i < needed; i++) {
      _loadOneNative();
    }
  }

  Duration _delayFor(int failures) {
    if (failures <= 0) return Duration.zero;
    final i = (failures - 1).clamp(0, _retryDelays.length - 1);
    return _retryDelays[i];
  }

  void _schedule(
    Timer? current,
    void Function(Timer?) assign,
    int failures,
    void Function() load,
  ) {
    current?.cancel();
    assign(
      Timer(_delayFor(failures), () {
        assign(null);
        load();
      }),
    );
  }

  void _loadOneInterstitial() {
    if (_disposed ||
        !_canRequestAds ||
        _interstitials.length + _loadingInterstitials >= interstitialPoolSize) {
      return;
    }
    final generation = _consentGeneration;
    final adUnitId = _testing ? 'test-interstitial' : _interstitialId;
    if (adUnitId.isEmpty) return;
    _loadingInterstitials++;
    InterstitialAd.load(
      adUnitId: adUnitId,
      request: _adRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingInterstitials = (_loadingInterstitials - 1).clamp(0, 999);
          if (_disposed ||
              !_canRequestAds ||
              generation != _consentGeneration) {
            _disposeAd(ad);
            return;
          }
          _interstitialFails = 0;
          _log('interstitial loaded unit=$adUnitId');
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (_) {},
            onAdFailedToShowFullScreenContent: (ad, error) {
              _log('Interstitial show failed: $error');
            },
          );
          _interstitials.add(_PooledAd(ad, _clock()));
        },
        onAdFailedToLoad: (error) {
          _loadingInterstitials = (_loadingInterstitials - 1).clamp(0, 999);
          _log(
            'Interstitial load FAILED unit=$adUnitId code=${error.code} domain=${error.domain} msg=${error.message}',
          );
          if (_disposed ||
              !_canRequestAds ||
              generation != _consentGeneration) {
            return;
          }
          _interstitialFails++;
          _schedule(
            _interstitialRetry,
            (t) => _interstitialRetry = t,
            _interstitialFails,
            _fillInterstitials,
          );
        },
      ),
    );
  }

  void _loadOneRewarded() {
    if (_disposed ||
        !_canRequestAds ||
        _rewarded.length + _loadingRewarded >= rewardedPoolSize) {
      return;
    }
    final generation = _consentGeneration;
    final adUnitId = _testing ? 'test-rewarded' : _rewardedId;
    if (adUnitId.isEmpty) return;
    _loadingRewarded++;
    RewardedAd.load(
      adUnitId: adUnitId,
      request: _adRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingRewarded = (_loadingRewarded - 1).clamp(0, 999);
          if (_disposed ||
              !_canRequestAds ||
              generation != _consentGeneration) {
            _disposeAd(ad);
            return;
          }
          _rewardedFails = 0;
          _log('rewarded loaded unit=$adUnitId');
          _rewarded.add(_PooledAd(ad, _clock()));
        },
        onAdFailedToLoad: (error) {
          _loadingRewarded = (_loadingRewarded - 1).clamp(0, 999);
          _log(
            'Rewarded load FAILED unit=$adUnitId code=${error.code} domain=${error.domain} msg=${error.message}',
          );
          if (_disposed ||
              !_canRequestAds ||
              generation != _consentGeneration) {
            return;
          }
          _rewardedFails++;
          _schedule(
            _rewardedRetry,
            (t) => _rewardedRetry = t,
            _rewardedFails,
            _fillRewarded,
          );
        },
      ),
    );
  }

  void _loadOneRewardedInterstitial() {
    if (_disposed ||
        !_canRequestAds ||
        _rewardedInterstitials.length + _loadingRewardedInterstitials >=
            rewardedInterstitialPoolSize) {
      return;
    }
    final generation = _consentGeneration;
    final adUnitId = _testing
        ? 'test-rewarded-interstitial'
        : _rewardedInterstitialId;
    if (adUnitId.isEmpty) return;
    _loadingRewardedInterstitials++;
    RewardedInterstitialAd.load(
      adUnitId: adUnitId,
      request: _adRequest(),
      rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingRewardedInterstitials = (_loadingRewardedInterstitials - 1)
              .clamp(0, 999);
          if (_disposed ||
              !_canRequestAds ||
              generation != _consentGeneration) {
            _disposeAd(ad);
            return;
          }
          _rewardedInterstitialFails = 0;
          _log('rewarded interstitial loaded unit=$adUnitId');
          _rewardedInterstitials.add(_PooledAd(ad, _clock()));
        },
        onAdFailedToLoad: (error) {
          _loadingRewardedInterstitials = (_loadingRewardedInterstitials - 1)
              .clamp(0, 999);
          _log(
            'Rewarded interstitial load FAILED unit=$adUnitId code=${error.code} domain=${error.domain} msg=${error.message}',
          );
          if (_disposed ||
              !_canRequestAds ||
              generation != _consentGeneration) {
            return;
          }
          _rewardedInterstitialFails++;
          _schedule(
            _rewardedInterstitialRetry,
            (t) => _rewardedInterstitialRetry = t,
            _rewardedInterstitialFails,
            _fillRewardedInterstitials,
          );
        },
      ),
    );
  }

  void _loadOneNative() {
    if (_disposed ||
        !_canRequestAds ||
        _native.length + _loadingNative >= nativePoolSize) {
      return;
    }
    final generation = _consentGeneration;
    final adUnitId = _testing ? 'test-native' : _nativeId;
    if (adUnitId.isEmpty) return;
    _loadingNative++;
    late final NativeAd nativeAd;
    var nativeCounted = false;
    nativeAd = NativeAd(
      adUnitId: adUnitId,
      request: _adRequest(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.small,
        mainBackgroundColor: const Color(0xFF1A1E36),
        cornerRadius: 16.0,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF1A1400),
          backgroundColor: const Color(0xFFFFD23F),
          style: NativeTemplateFontStyle.bold,
          size: 13.0,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          style: NativeTemplateFontStyle.bold,
          size: 14.0,
        ),
        secondaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFFB8C0D8),
          size: 12.0,
        ),
        tertiaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF94A0BE),
          size: 11.0,
        ),
      ),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          _loadingNative = (_loadingNative - 1).clamp(0, 999);
          if (_disposed ||
              !_canRequestAds ||
              generation != _consentGeneration) {
            _disposeAd(ad);
            return;
          }
          _nativeFails = 0;
          _log('native loaded unit=$adUnitId');
          if (!nativeCounted) {
            nativeCounted = true;
            _nativeAnalytics[ad as NativeAd] = _NativeAnalytics();
          }
          _native.add(_PooledAd(ad as NativeAd, _clock()));
          nativeReadyVersion.value++;
        },
        onAdFailedToLoad: (ad, error) {
          _loadingNative = (_loadingNative - 1).clamp(0, 999);
          _disposeAd(ad);
          _log(
            'Native load FAILED unit=$adUnitId code=${error.code} domain=${error.domain} msg=${error.message}',
          );
          if (_disposed ||
              !_canRequestAds ||
              generation != _consentGeneration) {
            return;
          }
          _nativeFails++;
          _schedule(
            _nativeRetry,
            (t) => _nativeRetry = t,
            _nativeFails,
            _fillNative,
          );
        },
        onAdImpression: _onNativeImpression,
        onPaidEvent: (ad, valueMicros, precision, currencyCode) =>
            _onNativePaid(ad, valueMicros, currencyCode),
      ),
    );
    unawaited(
      nativeAd.load().catchError((Object error) {
        _loadingNative = (_loadingNative - 1).clamp(0, 999);
        _log('Native load request unavailable: $error');
      }),
    );
  }

  /// Takes one preloaded [NativeAd] from the pool and triggers a refill.
  /// The caller owns the returned ad and must call `ad.dispose()` when done.
  NativeAd? takeNativeAd() {
    _expire();
    if (_disposed || !_canRequestAds || _native.isEmpty) {
      _fillNative();
      return null;
    }
    final ad = _native.removeAt(0).ad;
    _fillNative();
    return ad;
  }

  void _setConsent(bool allowed) {
    _canRequestAds = allowed && !_disposed;
    if (_canRequestAds) return;
    LevelPlayService.instance.stop();
    _clearPools();
    _finishActiveAd?.call();
  }

  void _clearPools() {
    _interstitialRetry?.cancel();
    _rewardedRetry?.cancel();
    _rewardedInterstitialRetry?.cancel();
    _nativeRetry?.cancel();
    _interstitialRetry = _rewardedRetry = _rewardedInterstitialRetry =
        _nativeRetry = null;
    _loadingInterstitials = _loadingRewarded = _loadingRewardedInterstitials =
        _loadingNative = 0;
    _interstitialFails = _rewardedFails = _rewardedInterstitialFails =
        _nativeFails = 0;
    for (final ad in _interstitials) {
      _disposeAd(ad.ad);
    }
    for (final ad in _rewarded) {
      _disposeAd(ad.ad);
    }
    for (final ad in _rewardedInterstitials) {
      _disposeAd(ad.ad);
    }
    for (final ad in _native) {
      _disposeAd(ad.ad);
    }
    _interstitials.clear();
    _rewarded.clear();
    _rewardedInterstitials.clear();
    _native.clear();
  }

  void _disposeAd(Ad ad) {
    unawaited(
      Future<void>.sync(ad.dispose).catchError((Object error) {
        _log('Ad disposal unavailable: $error');
      }),
    );
  }

  /// Show one full-screen ad after a game finishes. Try the AdMob interstitial,
  /// then the Unity interstitial fallback, then offer an opt-in rewarded
  /// interstitial (AdMob, or the Unity rewarded fallback) when [context] is
  /// mounted.
  Future<bool> showPostGameAd(
    BuildContext? context, {
    String rewardDescription =
        'Watch a short ad to earn a bonus hint for your next round',
    VoidCallback? onReward,
  }) async {
    _expire();
    if (_disposed || !_canRequestAds || _showing) return false;
    final generation = _consentGeneration;
    if (_interstitials.isNotEmpty && await showInterstitialAfterGame()) {
      return true;
    }
    if (!_canRequestAds || _showing || generation != _consentGeneration) {
      return false;
    }
    if (await _showUnityInterstitial()) return true;
    if (!_canRequestAds || _showing || generation != _consentGeneration) {
      return false;
    }
    if (context != null &&
        context.mounted &&
        generation == _consentGeneration &&
        (_rewardedInterstitials.isNotEmpty || _unity.rewardedReady)) {
      return offerRewardedInterstitial(
        context,
        rewardDescription: rewardDescription,
        onReward: () {
          grantBonusHint();
          onReward?.call();
        },
      );
    }
    _fillPools();
    return false;
  }

  Future<bool> _showUnityInterstitial() async {
    if (!_unity.interstitialReady || _showing) return false;
    _showing = true;
    var shown = false;
    try {
      shown = await _unity.showInterstitial();
    } catch (error) {
      _log('Unity fallback interstitial failed: $error');
    }
    _showing = false;
    if (shown) {
      _counted(AdViewKind.interstitial);
      adAnalytics.adShown(
        format: AdAnalyticsFormat.interstitial,
        network: AdAnalyticsNetwork.unity,
        unitName: LevelPlayService.interstitialUnitId,
      );
    }
    return shown;
  }

  /// Show an interstitial ad at the end of a game.
  /// Returns true if an ad was shown, false if none available.
  Future<bool> showInterstitialAfterGame() async {
    _expire();
    if (!_canRequestAds || _showing || _interstitials.isEmpty) return false;

    final pooled = _interstitials.removeAt(0);
    final ad = pooled.ad;
    final tracker = _trackAdMob(ad, AdAnalyticsFormat.interstitial);

    _showing = true;
    final done = Completer<bool>();
    var finished = false;
    var displayed = false;
    Timer? watchdog;

    void finish(bool shown) {
      if (finished) return;
      finished = true;
      watchdog?.cancel();
      if (!done.isCompleted) done.complete(shown);
      _showing = false;
      _finishActiveAd = null;
      _disposeAd(ad);
      _fillPools();
      if (shown) _counted(AdViewKind.interstitial);
      _finishTracking(ad, shownIfUnknown: shown);
    }

    _finishActiveAd = () => finish(false);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        displayed = true;
        tracker.markShown();
      },
      onAdImpression: (_) => tracker.markShown(),
      onAdDismissedFullScreenContent: (_) => finish(true),
      onAdFailedToShowFullScreenContent: (_, error) {
        _log('Interstitial show failed: $error');
        finish(displayed);
      },
    );
    watchdog = Timer(const Duration(minutes: 2), () {
      _log('Interstitial did not finish within two minutes; releasing it.');
      finish(displayed);
    });

    unawaited(
      Future<void>.sync(ad.show).catchError((Object error, StackTrace stack) {
        _log('Interstitial show request failed: $error');
        finish(displayed);
      }),
    );

    return done.future;
  }

  /// Tries an AdMob rewarded ad first, then the Unity rewarded fallback if the
  /// AdMob ad is not ready or failed to show. [onReward] runs only from the
  /// SDK's earned-reward callback, at most once. Callers should tell the user
  /// [RewardedShowResult.notReady] means "Ad not ready, try again".
  Future<RewardedShowResult> showRewarded({
    required VoidCallback onReward,
  }) async {
    _expire();
    if (_disposed || !_canRequestAds || _showing) {
      return RewardedShowResult.notReady;
    }
    final generation = _consentGeneration;
    var result = RewardedShowResult.notReady;
    if (_rewarded.isNotEmpty) {
      result = await _presentRewarded(_rewarded.removeAt(0).ad, onReward);
      if (result != RewardedShowResult.failed) return result;
    }
    final fallback = await _showUnityRewarded(
      onReward,
      generation: generation,
      kind: AdViewKind.rewarded,
    );
    if (fallback != null) return fallback;
    _fillPools();
    return result;
  }

  /// Shows the Unity rewarded fallback when one is ready and nothing else is on
  /// screen. Returns null when no Unity ad was shown, so the caller keeps its
  /// own AdMob result. The reward runs only when Unity reports it.
  Future<RewardedShowResult?> _showUnityRewarded(
    VoidCallback onReward, {
    required int generation,
    required AdViewKind kind,
  }) async {
    if (!_canRequestAds ||
        _disposed ||
        _showing ||
        generation != _consentGeneration ||
        !_unity.rewardedReady) {
      return null;
    }
    _showing = true;
    UnityFallbackRewardResult? unityResult;
    try {
      unityResult = await _unity.showRewarded(onReward);
    } catch (error) {
      _log('Unity fallback rewarded failed: $error');
    }
    _showing = false;
    if (unityResult == UnityFallbackRewardResult.rewarded ||
        unityResult == UnityFallbackRewardResult.dismissed) {
      adAnalytics.adShown(
        format: kind == AdViewKind.rewardedInterstitial
            ? AdAnalyticsFormat.rewardedInterstitial
            : AdAnalyticsFormat.rewarded,
        network: AdAnalyticsNetwork.unity,
        unitName: LevelPlayService.rewardedUnitId,
      );
    }
    if (unityResult == UnityFallbackRewardResult.rewarded) {
      _counted(kind);
      return RewardedShowResult.rewarded;
    }
    if (unityResult == UnityFallbackRewardResult.dismissed) {
      return RewardedShowResult.dismissed;
    }
    return null;
  }

  /// Presents Google's required reward disclosure and skip option before showing
  /// a [RewardedInterstitialAd]. [onReward] runs only from [onUserEarnedReward].
  ///
  /// When no AdMob rewarded interstitial is ready, or it fails to show, the
  /// Unity rewarded fallback is used instead, after the same disclosure. The
  /// reward then runs only when Unity reports the ad was completed.
  Future<bool> offerRewardedInterstitial(
    BuildContext context, {
    required String rewardDescription,
    required VoidCallback onReward,
  }) async {
    _expire();
    if (!context.mounted ||
        !_canRequestAds ||
        _showing ||
        (_rewardedInterstitials.isEmpty && !_unity.rewardedReady)) {
      _fillPools();
      return false;
    }
    final generation = _consentGeneration;

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Watch an ad for a reward?'),
        content: Text('$rewardDescription. You can skip this ad.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Skip'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (accepted != true ||
        !context.mounted ||
        generation != _consentGeneration ||
        !_canRequestAds ||
        _showing ||
        (_rewardedInterstitials.isEmpty && !_unity.rewardedReady)) {
      return false;
    }

    var result = RewardedShowResult.notReady;
    if (_rewardedInterstitials.isNotEmpty) {
      result = await _presentRewardedInterstitial(
        _rewardedInterstitials.removeAt(0).ad,
        onReward,
      );
      if (result == RewardedShowResult.rewarded) return true;
      // Closed early by the player: no fallback, same as before.
      if (result == RewardedShowResult.dismissed) return false;
    }
    final fallback = await _showUnityRewarded(
      onReward,
      generation: generation,
      kind: AdViewKind.rewardedInterstitial,
    );
    _fillPools();
    return fallback == RewardedShowResult.rewarded;
  }

  Future<RewardedShowResult> _presentRewarded(
    RewardedAd ad,
    VoidCallback onReward,
  ) {
    final generation = _consentGeneration;
    _showing = true;
    var rewardGranted = false;
    var displayed = false;
    final tracker = _trackAdMob(ad, AdAnalyticsFormat.rewarded);
    final done = Completer<RewardedShowResult>();
    var finished = false;
    Timer? watchdog;
    void finish(RewardedShowResult result) {
      if (finished) return;
      finished = true;
      watchdog?.cancel();
      if (!done.isCompleted) {
        done.complete(
          rewardGranted
              ? RewardedShowResult.rewarded
              : displayed
              ? RewardedShowResult.dismissed
              : result,
        );
      }
      _showing = false;
      _finishActiveAd = null;
      _disposeAd(ad);
      _fillPools();
      _finishTracking(ad, shownIfUnknown: rewardGranted || displayed);
    }

    _finishActiveAd = () => finish(RewardedShowResult.failed);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        displayed = true;
        tracker.markShown();
      },
      onAdImpression: (_) => tracker.markShown(),
      onAdDismissedFullScreenContent: (_) =>
          finish(RewardedShowResult.dismissed),
      onAdFailedToShowFullScreenContent: (_, error) {
        _log('Rewarded ad show failed: $error');
        finish(RewardedShowResult.failed);
      },
    );
    watchdog = Timer(const Duration(minutes: 2), () {
      _log('Rewarded ad did not finish within two minutes; releasing it.');
      finish(RewardedShowResult.failed);
    });
    unawaited(
      Future<void>.sync(
        () => ad.show(
          onUserEarnedReward: (_, __) {
            if (finished ||
                rewardGranted ||
                !_canRequestAds ||
                generation != _consentGeneration) {
              return;
            }
            rewardGranted = true;
            _counted(AdViewKind.rewarded);
            try {
              onReward();
            } catch (error, stack) {
              _log('Reward callback failed: $error');
              debugPrintStack(stackTrace: stack);
            }
          },
        ),
      ).catchError((Object error, StackTrace stack) {
        _log('Rewarded ad show request failed: $error');
        finish(RewardedShowResult.failed);
      }),
    );
    return done.future;
  }

  Future<RewardedShowResult> _presentRewardedInterstitial(
    RewardedInterstitialAd ad,
    VoidCallback onReward,
  ) {
    final generation = _consentGeneration;
    _showing = true;
    var rewardGranted = false;
    final tracker = _trackAdMob(ad, AdAnalyticsFormat.rewardedInterstitial);
    final done = Completer<RewardedShowResult>();
    var finished = false;
    Timer? watchdog;
    void finish(RewardedShowResult result) {
      if (finished) return;
      finished = true;
      watchdog?.cancel();
      if (!done.isCompleted) {
        done.complete(rewardGranted ? RewardedShowResult.rewarded : result);
      }
      _showing = false;
      _finishActiveAd = null;
      _disposeAd(ad);
      _fillPools();
      _finishTracking(ad, shownIfUnknown: rewardGranted);
    }

    _finishActiveAd = () => finish(RewardedShowResult.failed);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => tracker.markShown(),
      onAdImpression: (_) => tracker.markShown(),
      onAdDismissedFullScreenContent: (_) =>
          finish(RewardedShowResult.dismissed),
      onAdFailedToShowFullScreenContent: (_, error) {
        _log('Rewarded interstitial show failed: $error');
        finish(RewardedShowResult.failed);
      },
    );
    watchdog = Timer(const Duration(minutes: 2), () {
      _log(
        'Rewarded interstitial ad did not finish within two minutes; releasing.',
      );
      finish(RewardedShowResult.failed);
    });
    unawaited(
      Future<void>.sync(
        () => ad.show(
          onUserEarnedReward: (_, __) {
            if (finished ||
                rewardGranted ||
                !_canRequestAds ||
                generation != _consentGeneration) {
              return;
            }
            rewardGranted = true;
            _counted(AdViewKind.rewardedInterstitial);
            try {
              onReward();
            } catch (error, stack) {
              _log('Reward callback failed: $error');
              debugPrintStack(stackTrace: stack);
            }
          },
        ),
      ).catchError((Object error, StackTrace stack) {
        _log('Rewarded interstitial show request failed: $error');
        finish(RewardedShowResult.failed);
      }),
    );
    return done.future;
  }

  Future<void> showPrivacyOptions() async {
    if (!_supported || _disposed) return;
    final generation = ++_consentGeneration;
    _setConsent(false);
    try {
      final formDone = Completer<void>();
      await ConsentForm.showPrivacyOptionsForm(
        (error) =>
            error == null ? formDone.complete() : formDone.completeError(error),
      );
      await formDone.future.timeout(const Duration(seconds: 10));
    } catch (error, stack) {
      _log('Ad privacy form unavailable: $error');
      debugPrintStack(stackTrace: stack);
    }
    try {
      final allowed = await ConsentInformation.instance.canRequestAds().timeout(
        const Duration(seconds: 3),
      );
      if (_disposed || generation != _consentGeneration) return;
      _setConsent(allowed);
      await _refreshPrivacyOptionsRequirement();
      if (_canRequestAds) {
        if (!_initialized) {
          await _initializing;
          if (_disposed || generation != _consentGeneration) return;
          await initialize();
        } else {
          _fillPools();
        }
      }
    } catch (error, stack) {
      _log('Ad privacy options unavailable: $error');
      debugPrintStack(stackTrace: stack);
    }
  }

  Future<void> _refreshPrivacyOptionsRequirement() async {
    if (!_supported) return;
    try {
      final status = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus()
          .timeout(const Duration(seconds: 3));
      if (_disposed) return;
      _privacyOptionsAvailable.value =
          status == PrivacyOptionsRequirementStatus.required;
    } catch (error) {
      _log('AdMob privacy status unavailable: $error');
      if (!_disposed) _privacyOptionsAvailable.value = false;
    }
  }

  @visibleForTesting
  void disposeForTest() {
    _disposed = true;
    _cancelInitRetry();
    _consentGeneration++;
    _setConsent(false);
    _wasInBackground = false;
    for (final tracker in _adTrackers.values) {
      tracker.finish();
    }
    _adTrackers.clear();
    for (final info in _nativeAnalytics.values) {
      info.timer?.cancel();
    }
    _nativeAnalytics.clear();
    bonusHintCredits.value = 0;
  }
}

class _NativeAnalytics {
  bool shown = false;
  bool reported = false;
  double? value;
  String? currency;
  Timer? timer;
}

class _PooledAd<T extends Ad> {
  final T ad;
  final DateTime loadedAt;
  _PooledAd(this.ad, this.loadedAt);
}

/// One cached ad and one pending request per format and consent generation.
@visibleForTesting
class AdMobInventory<T extends Object> {
  AdMobInventory({
    required this.canLoad,
    required this.load,
    required this.dispose,
  });

  final bool Function() canLoad;
  final Future<void> Function(
    void Function(T) onLoaded,
    void Function(Object) onFailed,
  )
  load;
  final Future<void> Function(T) dispose;
  static const _retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
  ];
  T? _ad;
  bool _loading = false;
  int _generation = 0;
  int _failures = 0;
  Timer? _retry;

  bool get ready => _ad != null;

  T? take() {
    final ad = _ad;
    _ad = null;
    return ad;
  }

  void request() {
    if (!canLoad() ||
        _ad != null ||
        _loading ||
        _retry != null ||
        _failures > _retryDelays.length) {
      return;
    }
    _loading = true;
    final generation = _generation;
    var settled = false;
    T? delivered;

    void failed(Object error) {
      if (settled || generation != _generation) return;
      settled = true;
      _loading = false;
      debugPrint('RRAds: Ad inventory load unavailable: $error');
      if (!canLoad()) return;
      _failures++;
      if (_failures > _retryDelays.length) return;
      _retry = Timer(_retryDelays[_failures - 1], () {
        _retry = null;
        request();
      });
    }

    void loaded(T ad) {
      if (settled) {
        if (!identical(ad, delivered)) _dispose(ad);
        return;
      }
      settled = true;
      delivered = ad;
      // Native loads cannot be cancelled. Reject results from old consent.
      if (generation != _generation || !canLoad()) {
        _dispose(ad);
        if (generation == _generation) _loading = false;
        return;
      }
      _loading = false;
      _failures = 0;
      _ad = ad;
    }

    unawaited(
      Future<void>.sync(
        () => load(loaded, failed),
      ).catchError((Object error) => failed(error)),
    );
  }

  void clear() {
    _generation++;
    _retry?.cancel();
    _retry = null;
    _loading = false;
    _failures = 0;
    final ad = take();
    if (ad != null) _dispose(ad);
  }

  void _dispose(T ad) {
    unawaited(
      Future<void>.sync(() => dispose(ad)).catchError((Object error) {
        debugPrint('RRAds: Ad inventory disposal unavailable: $error');
      }),
    );
  }
}
