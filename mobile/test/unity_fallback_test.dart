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
import 'package:multiplayer_game/core/ads/ad_mob_service.dart';
import 'package:multiplayer_game/core/ads/unity_ads_fallback.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AdMob first, Unity fallback (code 44)', () {
    late _SdkHarness sdk;
    late AdMobService service;
    late _FakeUnity unity;

    setUp(() {
      SharedPreferences.setMockInitialValues({'ads_seen_first_launch': true});
      sdk = _SdkHarness();
      service = AdMobService.forTesting();
      unity = _FakeUnity();
      service.debugUnityFallback = unity;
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

    testWidgets('post-game: AdMob interstitial wins when it is ready', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.interstitial = true;
      final ad = sdk.interstitial;
      ad.adLoadCallback.onAdLoaded(ad);
      final post = service.showPostGameAd(null);
      await tester.pump();
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      expect(await post, isTrue);
      expect(unity.interstitialShowsCount, 0);
    });

    testWidgets('post-game: Unity interstitial only when AdMob has none', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.interstitial = true;
      expect(service.interstitialReady, isTrue);
      expect(await service.showPostGameAd(null), isTrue);
      expect(unity.interstitialShowsCount, 1);
      expect(sdk.callsFor('showAdWithoutView'), isEmpty);
    });

    testWidgets('post-game: Unity interstitial when the AdMob show fails', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.interstitial = true;
      final ad = sdk.interstitial;
      ad.adLoadCallback.onAdLoaded(ad);
      sdk.showFails = true;
      expect(await service.showPostGameAd(null), isTrue);
      expect(unity.interstitialShowsCount, 1);
    });

    testWidgets('rewarded: AdMob rewarded wins when it is ready', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.rewarded = true;
      final ad = sdk.rewarded;
      ad.rewardedAdLoadCallback.onAdLoaded(ad);
      var rewards = 0;
      final shown = service.showRewarded(onReward: () => rewards++);
      await tester.pump();
      ad.onUserEarnedRewardCallback!(ad, RewardItem(1, 'hint'));
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      expect(await shown, RewardedShowResult.rewarded);
      expect(rewards, 1);
      expect(unity.rewardedShows, 0);
    });

    testWidgets('rewarded: Unity fallback grants only when completed', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.rewarded = true;
      var rewards = 0;
      expect(
        await service.showRewarded(onReward: () => rewards++),
        RewardedShowResult.rewarded,
      );
      expect(rewards, 1);

      unity.rewarded = true;
      unity.rewardedOutcome = UnityFallbackRewardResult.dismissed;
      expect(
        await service.showRewarded(onReward: () => rewards++),
        RewardedShowResult.dismissed,
      );
      expect(rewards, 1);
    });

    testWidgets('rewarded: AdMob dismissed early does not fall back to Unity', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.rewarded = true;
      final ad = sdk.rewarded;
      ad.rewardedAdLoadCallback.onAdLoaded(ad);
      var rewards = 0;
      final shown = service.showRewarded(onReward: () => rewards++);
      await tester.pump();
      ad.fullScreenContentCallback!.onAdShowedFullScreenContent!(ad);
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      expect(await shown, RewardedShowResult.dismissed);
      expect(rewards, 0);
      expect(unity.rewardedShows, 0);
    });

    testWidgets(
      'rewarded interstitial: Unity rewarded fallback after the disclosure',
      (tester) async {
        await service.initialize();
        await tester.pump();
        unity.rewarded = true;
        expect(service.rewardedInterstitialReady, isTrue);
        final context = await pumpHost(tester);
        var rewards = 0;
        final shown = service.offerRewardedInterstitial(
          context,
          rewardDescription: 'Continue playing after overflow',
          onReward: () => rewards++,
        );
        await tester.pumpAndSettle();
        expect(find.text('Watch an ad for a reward?'), findsOneWidget);
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(await shown, isTrue);
        expect(rewards, 1);
        expect(unity.rewardedShows, 1);
        expect(sdk.callsFor('showAdWithoutView'), isEmpty);
      },
    );

    testWidgets(
      'rewarded interstitial: skipping the disclosure shows no Unity ad',
      (tester) async {
        await service.initialize();
        await tester.pump();
        unity.rewarded = true;
        final context = await pumpHost(tester);
        var rewards = 0;
        final shown = service.offerRewardedInterstitial(
          context,
          rewardDescription: 'Continue playing after overflow',
          onReward: () => rewards++,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
        expect(await shown, isFalse);
        expect(rewards, 0);
        expect(unity.rewardedShows, 0);
      },
    );

    testWidgets(
      'rewarded interstitial: Unity fallback that is not completed gives no reward',
      (tester) async {
        await service.initialize();
        await tester.pump();
        unity.rewarded = true;
        unity.rewardedOutcome = UnityFallbackRewardResult.dismissed;
        final context = await pumpHost(tester);
        var rewards = 0;
        final shown = service.offerRewardedInterstitial(
          context,
          rewardDescription: 'Continue playing after overflow',
          onReward: () => rewards++,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(await shown, isFalse);
        expect(rewards, 0);
        expect(unity.rewardedShows, 1);
      },
    );

    testWidgets('rewarded interstitial: AdMob one is used before Unity', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.rewarded = true;
      final ri = sdk.rewardedInterstitial;
      ri.rewardedInterstitialAdLoadCallback.onAdLoaded(ri);
      final context = await pumpHost(tester);
      var rewards = 0;
      final shown = service.offerRewardedInterstitial(
        context,
        rewardDescription: 'Continue playing after overflow',
        onReward: () => rewards++,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      ri.onUserEarnedRewardCallback!(ri, RewardItem(1, 'continue'));
      ri.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ri);
      expect(await shown, isTrue);
      expect(rewards, 1);
      expect(unity.rewardedShows, 0);
    });
  });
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
