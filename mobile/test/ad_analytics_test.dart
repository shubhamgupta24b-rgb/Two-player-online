import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// Use the same channel/codec seams as the cached official SDK's own tests.
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';
import 'package:multiplayer_game/core/ads/ad_analytics.dart';
import 'package:multiplayer_game/core/ads/ad_mob_service.dart';
import 'package:multiplayer_game/core/ads/native_ad_card.dart';
import 'package:multiplayer_game/core/ads/unity_ads_fallback.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Logged {
  _Logged(this.name, this.params);
  final String name;
  final Map<String, Object?> params;
  @override
  String toString() => '$name $params';
}

/// Fake analytics sink. Can be told to throw, to prove ads keep working.
class _FakeLogger implements AdAnalyticsLogger {
  final events = <_Logged>[];
  final impressions = <_Logged>[];
  bool throwing = false;

  List<_Logged> get shown =>
      events.where((e) => e.name == AdShowAnalytics.eventName).toList();

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    if (throwing) throw StateError('analytics down');
    events.add(_Logged(name, parameters));
  }

  @override
  Future<void> logAdImpression({
    required String adPlatform,
    required String adFormat,
    required String adUnitName,
    double? value,
    String? currency,
  }) async {
    if (throwing) throw StateError('analytics down');
    impressions.add(
      _Logged('ad_impression', {
        'ad_platform': adPlatform,
        'ad_format': adFormat,
        'ad_unit_name': adUnitName,
        'value': value,
        'currency': currency,
      }),
    );
  }
}

/// Scriptable stand-in for the Unity (LevelPlay) fallback.
class _FakeUnity implements UnityAdsFallback {
  bool interstitial = false;
  bool rewarded = false;
  bool interstitialShows = true;

  /// What the Unity rewarded ad does when shown.
  UnityFallbackRewardResult? rewardedOutcome =
      UnityFallbackRewardResult.rewarded;
  int interstitialShowsCount = 0;
  int rewardedShows = 0;

  @override
  bool get interstitialReady => interstitial;
  @override
  bool get rewardedReady => rewarded;
  @override
  bool get nativeReady => false;

  @override
  Future<bool> showInterstitial() async {
    interstitialShowsCount++;
    interstitial = false;
    return interstitialShows;
  }

  @override
  Future<UnityFallbackRewardResult?> showRewarded(VoidCallback onReward) async {
    if (!rewarded) return null;
    rewardedShows++;
    rewarded = false;
    if (rewardedOutcome == UnityFallbackRewardResult.rewarded) onReward();
    return rewardedOutcome;
  }
}


class _SdkHarness {
  _SdkHarness() {
    instanceManager = AdInstanceManager('plugins.flutter.io/google_mobile_ads');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(instanceManager.channel, (call) async {
      calls.add(call);
      if (call.method == 'MobileAds#initialize') {
        if (initializeFailures > 0) {
          initializeFailures--;
          throw PlatformException(code: 'init_failed');
        }
        return initializationGate?.future ?? InitializationStatus({});
      }
      if (call.method == 'showAdWithoutView' && showFails) {
        throw PlatformException(code: 'show_failed');
      }
      return null;
    });
    messenger.setMockMethodCallHandler(
      MethodChannel(
        'plugins.flutter.io/google_mobile_ads/ump',
        StandardMethodCodec(UserMessagingCodec()),
      ),
      (call) async {
        if (call.method == 'ConsentInformation#requestConsentInfoUpdate') {
          consentUpdateCalls++;
        }
        if (call.method == 'ConsentInformation#requestConsentInfoUpdate' &&
            consentUpdateFails) {
          throw PlatformException(code: '3', message: 'misconfiguration');
        }
        if (call.method == 'ConsentInformation#canRequestAds') return allowed;
        if (call.method ==
            'ConsentInformation#getPrivacyOptionsRequirementStatus') {
          return 1;
        }
        if (call.method == 'UserMessagingPlatform#showPrivacyOptionsForm' &&
            privacyFormFails) {
          throw PlatformException(code: '1', message: 'form unavailable');
        }
        return null;
      },
    );
  }

  bool allowed = true;
  bool showFails = false;
  bool privacyFormFails = false;
  bool consentUpdateFails = false;
  int consentUpdateCalls = 0;
  int initializeFailures = 0;
  Completer<InitializationStatus>? initializationGate;
  final calls = <MethodCall>[];
  List<MethodCall> callsFor(String method) =>
      calls.where((call) => call.method == method).toList();
  InterstitialAd get interstitial =>
      instanceManager.adFor(
            callsFor('loadInterstitialAd').last.arguments['adId'] as int,
          )
          as InterstitialAd;
  RewardedAd get rewarded =>
      instanceManager.adFor(
            callsFor('loadRewardedAd').last.arguments['adId'] as int,
          )
          as RewardedAd;
  RewardedInterstitialAd get rewardedInterstitial =>
      instanceManager.adFor(
            callsFor('loadRewardedInterstitialAd').last.arguments['adId']
                as int,
          )
          as RewardedInterstitialAd;
  NativeAd get nativeAd =>
      instanceManager.adFor(
            callsFor('loadNativeAd').last.arguments['adId'] as int,
          )
          as NativeAd;
}
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ad analytics unit', () {
    test('rr_ad_shown and ad_impression carry the requested parameters', () async {
      final fake = _FakeLogger();
      final analytics = AdShowAnalytics(logger: fake);
      analytics.adShown(
        format: AdAnalyticsFormat.rewarded,
        network: AdAnalyticsNetwork.unity,
        unitName: 'unit-1',
        value: 0.002,
        currency: 'USD',
      );
      await Future<void>.delayed(Duration.zero);
      expect(fake.shown, hasLength(1));
      expect(fake.shown.single.params, {
        'ad_format': 'rewarded',
        'ad_network': 'unity',
      });
      expect(fake.impressions.single.params, {
        'ad_platform': 'unity',
        'ad_format': 'rewarded',
        'ad_unit_name': 'unit-1',
        'value': 0.002,
        'currency': 'USD',
      });
    });

    test('a failing logger never throws into the caller', () async {
      final fake = _FakeLogger()..throwing = true;
      final analytics = AdShowAnalytics(logger: fake);
      expect(
        () => analytics.adShown(
          format: AdAnalyticsFormat.interstitial,
          network: AdAnalyticsNetwork.admob,
          unitName: 'x',
        ),
        returnsNormally,
      );
      await Future<void>.delayed(Duration.zero);
    });

    test('Firebase logger is silent when Firebase is not initialised', () async {
      const logger = FirebaseAdAnalyticsLogger();
      await expectLater(logger.logEvent('rr_ad_shown', {}), completes);
      await expectLater(
        logger.logAdImpression(
          adPlatform: 'admob',
          adFormat: 'native',
          adUnitName: 'x',
        ),
        completes,
      );
    });

    test('tracker reports once, only when shown, with late revenue', () async {
      final fake = _FakeLogger();
      final analytics = AdShowAnalytics(logger: fake);
      final never = AdImpressionTracker(
        format: AdAnalyticsFormat.interstitial,
        network: AdAnalyticsNetwork.admob,
        unitName: 'u',
        analytics: analytics,
      );
      never.finish();
      final t = AdImpressionTracker(
        format: AdAnalyticsFormat.interstitial,
        network: AdAnalyticsNetwork.admob,
        unitName: 'u',
        analytics: analytics,
      );
      t.markShown();
      t.markShown();
      t.markPaid(1500 / 1000000.0, 'USD');
      t.finish();
      t.report();
      await Future<void>.delayed(Duration.zero);
      expect(fake.shown, hasLength(1));
      expect(fake.impressions.single.params['value'], 0.0015);
      expect(fake.impressions.single.params['currency'], 'USD');
    });
  });

  group('ad analytics from the ad service', () {
    late _SdkHarness sdk;
    late AdMobService service;
    late _FakeUnity unity;
    late _FakeLogger logger;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      sdk = _SdkHarness();
      service = AdMobService.forTesting();
      unity = _FakeUnity();
      service.debugUnityFallback = unity;
      logger = _FakeLogger();
      service.adAnalytics = AdShowAnalytics(logger: logger);
    });

    tearDown(() {
      service.disposeForTest();
    });

    Future<BuildContext> pumpHost(WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const Scaffold();
            },
          ),
        ),
      );
      return context;
    }

    testWidgets('AdMob interstitial shown is counted once as admob', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      final ad = sdk.interstitial;
      ad.adLoadCallback.onAdLoaded(ad);
      final shown = service.showInterstitialAfterGame();
      await tester.pump();
      expect(logger.shown, isEmpty); // not yet on screen
      ad.fullScreenContentCallback!.onAdShowedFullScreenContent!(ad);
      ad.fullScreenContentCallback!.onAdImpression?.call(ad);
      ad.onPaidEvent?.call(ad, 2500, PrecisionType.precise, 'USD');
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      expect(await shown, isTrue);
      await tester.pump(const Duration(seconds: 4));
      expect(logger.shown, hasLength(1));
      expect(logger.shown.single.params, {
        'ad_format': 'interstitial',
        'ad_network': 'admob',
      });
      expect(logger.impressions, hasLength(1));
      expect(logger.impressions.single.params['ad_platform'], 'admob');
      expect(logger.impressions.single.params['ad_format'], 'interstitial');
      expect(
        logger.impressions.single.params['ad_unit_name'],
        'test-interstitial',
      );
      expect(logger.impressions.single.params['value'], 0.0025);
      expect(logger.impressions.single.params['currency'], 'USD');
    });

    testWidgets('AdMob rewarded shown is counted even if closed early', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      final ad = sdk.rewarded;
      ad.rewardedAdLoadCallback.onAdLoaded(ad);
      final result = service.showRewarded(onReward: () {});
      await tester.pump();
      ad.fullScreenContentCallback!.onAdShowedFullScreenContent!(ad);
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      expect(await result, RewardedShowResult.dismissed);
      await tester.pump(const Duration(seconds: 4));
      expect(logger.shown, hasLength(1));
      expect(logger.shown.single.params, {
        'ad_format': 'rewarded',
        'ad_network': 'admob',
      });
      expect(logger.impressions.single.params['value'], isNull);
    });

    testWidgets('AdMob rewarded interstitial shown is counted', (tester) async {
      await service.initialize();
      await tester.pump();
      final context = await pumpHost(tester);
      final ri = sdk.rewardedInterstitial;
      ri.rewardedInterstitialAdLoadCallback.onAdLoaded(ri);
      final offered = service.offerRewardedInterstitial(
        context,
        rewardDescription: 'An optional test reward',
        onReward: () {},
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      ri.fullScreenContentCallback!.onAdShowedFullScreenContent!(ri);
      ri.onUserEarnedRewardCallback!(ri, RewardItem(1, 'bonus'));
      ri.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ri);
      expect(await offered, isTrue);
      await tester.pump(const Duration(seconds: 4));
      expect(logger.shown, hasLength(1));
      expect(logger.shown.single.params, {
        'ad_format': 'rewarded_interstitial',
        'ad_network': 'admob',
      });
    });

    testWidgets('native ad impression is counted once', (tester) async {
      await service.initialize();
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NativeAdCard(service: service)),
        ),
      );
      final nativeAd = sdk.nativeAd;
      nativeAd.listener.onAdLoaded!(nativeAd);
      await tester.pump();
      expect(logger.shown, isEmpty); // loaded is not shown
      nativeAd.listener.onAdImpression!(nativeAd);
      nativeAd.listener.onAdImpression!(nativeAd);
      await tester.pump(const Duration(seconds: 4));
      expect(logger.shown, hasLength(1));
      expect(logger.shown.single.params, {
        'ad_format': 'native',
        'ad_network': 'admob',
      });
      expect(
        logger.impressions.single.params['ad_unit_name'],
        'test-native',
      );
    });

    testWidgets('Unity interstitial fallback is counted as unity', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.interstitial = true;
      expect(await service.showPostGameAd(null), isTrue);
      await tester.pump();
      expect(unity.interstitialShowsCount, 1);
      expect(logger.shown, hasLength(1));
      expect(logger.shown.single.params, {
        'ad_format': 'interstitial',
        'ad_network': 'unity',
      });
    });

    testWidgets('Unity rewarded fallback is counted as unity', (tester) async {
      await service.initialize();
      await tester.pump();
      unity.rewarded = true;
      var rewards = 0;
      expect(
        await service.showRewarded(onReward: () => rewards++),
        RewardedShowResult.rewarded,
      );
      expect(rewards, 1);
      expect(logger.shown, hasLength(1));
      expect(logger.shown.single.params, {
        'ad_format': 'rewarded',
        'ad_network': 'unity',
      });
    });

    testWidgets('a broken analytics logger does not change ad results', (
      tester,
    ) async {
      logger.throwing = true;
      await service.initialize();
      await tester.pump();
      final ad = sdk.interstitial;
      ad.adLoadCallback.onAdLoaded(ad);
      final shown = service.showInterstitialAfterGame();
      await tester.pump();
      ad.fullScreenContentCallback!.onAdShowedFullScreenContent!(ad);
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      expect(await shown, isTrue);
      await tester.pump(const Duration(seconds: 4));
      expect(tester.takeException(), isNull);
    });

    testWidgets('denied consent: no ads, so nothing is counted', (
      tester,
    ) async {
      sdk.allowed = false;
      await service.initialize();
      await tester.pump();
      expect(await service.showInterstitialAfterGame(), isFalse);
      expect(
        await service.showRewarded(onReward: () {}),
        RewardedShowResult.notReady,
      );
      await tester.pump(const Duration(seconds: 4));
      expect(logger.shown, isEmpty);
      expect(logger.impressions, isEmpty);
    });
  });
}
