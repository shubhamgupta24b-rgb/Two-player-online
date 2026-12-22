import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// Use the same channel/codec seams as the cached official SDK's own tests.
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';
import 'package:multiplayer_game/core/ads/ad_mob_service.dart';
import 'package:multiplayer_game/core/ads/rewarded_hint.dart';
import 'package:multiplayer_game/core/ads/unity_ads_fallback.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Scriptable stand-in for the Unity (LevelPlay) rewarded fallback.
class _FakeUnity implements UnityAdsFallback {
  bool rewarded = false;
  int rewardedShows = 0;
  UnityFallbackRewardResult? outcome = UnityFallbackRewardResult.rewarded;

  @override
  bool get interstitialReady => false;
  @override
  bool get rewardedReady => rewarded;
  @override
  bool get nativeReady => false;
  @override
  Future<bool> showInterstitial() async => false;

  @override
  Future<UnityFallbackRewardResult?> showRewarded(VoidCallback onReward) async {
    if (!rewarded) return null;
    rewardedShows++;
    rewarded = false;
    if (outcome == UnityFallbackRewardResult.rewarded) onReward();
    return outcome;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('hint placements all go through the rewarded hint flow', () {
    final users = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final text = f.readAsStringSync();
      final path = f.path.replaceAll('\\', '/');
      if (path.endsWith('core/ads/rewarded_hint.dart')) continue;
      if (text.contains('RewardedHintButton(') ||
          text.contains('requestRewardedHint(')) {
        users.add(path);
      }
    }
    users.sort();
    expect(users, [
      'lib/features/local_games/candy/candy_game.dart',
      'lib/features/local_games/memory/memory_game.dart',
      'lib/features/local_games/solo/hangman.dart',
      'lib/features/local_games/solo/hex_sort.dart',
      'lib/features/local_games/solo/minesweeper.dart',
      'lib/features/local_games/solo/sliding_puzzle.dart',
      'lib/features/local_games/solo/sudoku.dart',
      'lib/features/local_games/solo/word_scramble.dart',
    ]);
    final hint = File('lib/core/ads/rewarded_hint.dart').readAsStringSync();
    expect(hint, contains('AdMobService.instance.showRewarded('));
    final ads = File('lib/core/ads/ad_mob_service.dart').readAsStringSync();
    expect(ads, contains("'ADMOB_REWARDED_ID'"));
  });

  test('rewarded pool default is 2 (lowered from 10 to cut ad requests)', () {
    expect(AdMobService.defaultRewardedPoolSize, 2);
    expect(
      AdMobService.defaultRewardedPoolSize,
      lessThanOrEqualTo(AdMobService.maxPoolSize),
    );
  });

  group('rewarded preload and hint fallback', () {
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

    List<RewardedAd> loadedRewarded() {
      final ads = <RewardedAd>[];
      for (final call in sdk.callsFor('loadRewardedAd')) {
        final ad = instanceManager.adFor(call.arguments['adId'] as int);
        if (ad is RewardedAd && !ads.contains(ad)) ads.add(ad);
      }
      return ads;
    }

    testWidgets('preloads 2 rewarded ads and refills after one is shown', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      expect(service.rewardedPoolSize, 2);
      expect(sdk.callsFor('loadRewardedAd'), hasLength(2));
      final ads = loadedRewarded();
      for (final ad in ads) {
        ad.rewardedAdLoadCallback.onAdLoaded(ad);
      }
      await tester.pump();
      expect(service.debugRewardedPoolCount, 2);

      var rewards = 0;
      final shown = service.showRewarded(onReward: () => rewards++);
      await tester.pump();
      final first = ads.first;
      first.onUserEarnedRewardCallback!(first, RewardItem(1, 'hint'));
      first.fullScreenContentCallback!.onAdDismissedFullScreenContent!(first);
      expect(await shown, RewardedShowResult.rewarded);
      expect(rewards, 1);
      await tester.pump();
      // One used: the pool asks for exactly one replacement.
      expect(sdk.callsFor('loadRewardedAd'), hasLength(3));
      final refill = loadedRewarded().last;
      refill.rewardedAdLoadCallback.onAdLoaded(refill);
      await tester.pump();
      expect(service.debugRewardedPoolCount, 2);
    });

    testWidgets('hint uses the Unity rewarded fallback when AdMob has none', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.rewarded = true;
      final gate = HintGate();
      var hints = 0;
      // requestRewardedHint grants the hint from this reward callback.
      final result = await service.showRewarded(
        onReward: () {
          gate.registerUse();
          hints++;
        },
      );
      expect(result, RewardedShowResult.rewarded);
      expect(hints, 1);
      expect(unity.rewardedShows, 1);
      expect(gate.usedThisRound, 1);
    });

    testWidgets('hint is not granted when the Unity fallback is closed early', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      unity.rewarded = true;
      unity.outcome = UnityFallbackRewardResult.dismissed;
      final gate = HintGate();
      var hints = 0;
      final result = await service.showRewarded(
        onReward: () {
          gate.registerUse();
          hints++;
        },
      );
      expect(result, RewardedShowResult.dismissed);
      expect(hints, 0);
      expect(gate.usedThisRound, 0);
    });

    testWidgets('no rewarded ad from AdMob or Unity reports notReady', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      var hints = 0;
      // requestRewardedHint shows "Ad not ready, try again" for notReady.
      expect(
        await service.showRewarded(onReward: () => hints++),
        RewardedShowResult.notReady,
      );
      expect(hints, 0);
      final hint = File('lib/core/ads/rewarded_hint.dart').readAsStringSync();
      expect(hint, contains("'Ad not ready, try again'"));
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
