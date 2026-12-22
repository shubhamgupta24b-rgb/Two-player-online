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
import 'package:multiplayer_game/core/ads/native_ad_card.dart';
import 'package:multiplayer_game/features/guess_person/models/gp_player.dart';
import 'package:multiplayer_game/features/local_games/local_games_hub_screen.dart';
import 'package:multiplayer_game/features/local_games/shell/result_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AdMob inventory', () {
    testWidgets('deduplicates pending and cached loads', (tester) async {
      final inventory = _InventoryHarness();
      addTearDown(inventory.inventory.clear);
      inventory.inventory.request();
      inventory.inventory.request();
      expect(inventory.loaded, hasLength(1));
      final ad = Object();
      inventory.loaded.single(ad);
      inventory.inventory.request();
      expect(inventory.loaded, hasLength(1));
      expect(inventory.inventory.take(), same(ad));
      inventory.inventory.request();
      expect(inventory.loaded, hasLength(2));
    });

    testWidgets('retries at 2, 4, 8 seconds then stops', (tester) async {
      final inventory = _InventoryHarness();
      addTearDown(inventory.inventory.clear);
      inventory.inventory.request();
      for (final seconds in [2, 4, 8]) {
        final count = inventory.loaded.length;
        inventory.failed.last(StateError('no fill'));
        inventory.inventory.request();
        await tester.pump(Duration(seconds: seconds - 1));
        expect(inventory.loaded, hasLength(count));
        await tester.pump(const Duration(seconds: 1));
        expect(inventory.loaded, hasLength(count + 1));
      }
      inventory.failed.last(StateError('still no fill'));
      await tester.pump(const Duration(minutes: 5));
      inventory.inventory.request();
      expect(inventory.loaded, hasLength(4));
    });

    testWidgets('successful loads reset the retry budget', (tester) async {
      final inventory = _InventoryHarness();
      addTearDown(inventory.inventory.clear);
      inventory.inventory.request();
      inventory.failed.last(StateError('no fill'));
      await tester.pump(const Duration(seconds: 2));
      inventory.loaded.last(Object());
      inventory.inventory.take();
      inventory.inventory.request();
      inventory.failed.last(StateError('new no fill'));
      await tester.pump(const Duration(seconds: 2));
      expect(inventory.loaded, hasLength(4));
    });

    testWidgets('revocation disposes cache and cancels retries', (
      tester,
    ) async {
      final inventory = _InventoryHarness();
      inventory.inventory.request();
      final ad = Object();
      inventory.loaded.last(ad);
      inventory.allowed = false;
      inventory.inventory.clear();
      await tester.pump();
      expect(inventory.disposed, [ad]);
      expect(inventory.inventory.ready, isFalse);
      inventory.inventory.request();
      expect(inventory.loaded, hasLength(1));

      inventory.allowed = true;
      inventory.inventory.request();
      inventory.failed.last(StateError('no fill'));
      inventory.allowed = false;
      inventory.inventory.clear();
      await tester.pump(const Duration(minutes: 1));
      expect(inventory.loaded, hasLength(2));
    });

    testWidgets('stale callbacks cannot clobber a new pending load', (
      tester,
    ) async {
      final inventory = _InventoryHarness();
      addTearDown(inventory.inventory.clear);
      inventory.inventory.request();
      inventory.inventory.clear();
      inventory.inventory.request();
      final staleAd = Object();
      inventory.loaded.first(staleAd);
      inventory.failed.first(StateError('late failure'));
      inventory.inventory.request();
      expect(inventory.loaded, hasLength(2));
      expect(inventory.inventory.ready, isFalse);
      final currentAd = Object();
      inventory.loaded.last(currentAd);
      await tester.pump();
      expect(inventory.disposed, [staleAd]);
      expect(inventory.inventory.take(), same(currentAd));
    });

    testWidgets('duplicate callbacks do not dispose accepted inventory', (
      tester,
    ) async {
      final inventory = _InventoryHarness();
      addTearDown(inventory.inventory.clear);
      inventory.inventory.request();
      final ad = Object();
      inventory.loaded.single(ad);
      inventory.loaded.single(ad);
      inventory.failed.single(StateError('late failure'));
      await tester.pump(const Duration(seconds: 30));
      expect(inventory.loaded, hasLength(1));
      expect(inventory.disposed, isEmpty);
      inventory.inventory.clear();
      inventory.inventory.clear();
      await tester.pump();
      expect(inventory.disposed, [ad]);
    });

    testWidgets('synchronous load and disposal errors stay contained', (
      tester,
    ) async {
      var attempts = 0;
      final inventory = AdMobInventory<Object>(
        canLoad: () => true,
        load: (_, __) {
          attempts++;
          throw StateError('channel unavailable');
        },
        dispose: (_) async {},
      );
      inventory.request();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(attempts, 2);
      inventory.clear();
      final disposal = AdMobInventory<Object>(
        canLoad: () => true,
        load: (onLoaded, _) async => onLoaded(Object()),
        dispose: (_) => throw StateError('dispose unavailable'),
      );
      disposal.request();
      disposal.clear();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('AdMob service with official SDK channel', () {
    late _SdkHarness sdk;
    late AdMobService service;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      sdk = _SdkHarness();
      service = AdMobService.forTesting();
    });

    tearDown(() {
      service.disposeForTest();
    });

    testWidgets(
      'shared initialization, sample IDs across all formats, no ad while loading',
      (tester) async {
        await Future.wait([service.initialize(), service.initialize()]);
        await tester.pump();
        expect(sdk.callsFor('MobileAds#initialize'), hasLength(1));
        // Small default pools: 1 interstitial + 2 rewarded + 1 rewarded
        // interstitial + 1 native = 5 startup requests (was 23).
        expect(service.interstitialPoolSize, 1);
        expect(service.rewardedPoolSize, 2);
        expect(service.rewardedInterstitialPoolSize, 1);
        expect(service.nativePoolSize, 1);
        expect(sdk.callsFor('loadInterstitialAd'), hasLength(1));
        expect(sdk.callsFor('loadRewardedAd'), hasLength(2));
        expect(sdk.callsFor('loadRewardedInterstitialAd'), hasLength(1));
        expect(sdk.callsFor('loadAppOpenAd'), isEmpty); // App Open removed
        expect(sdk.callsFor('loadNativeAd'), hasLength(1));

        expect(
          sdk.callsFor('loadInterstitialAd').first.arguments['adUnitId'],
          'test-interstitial',
        );
        expect(
          sdk.callsFor('loadRewardedAd').first.arguments['adUnitId'],
          'test-rewarded',
        );
        expect(
          sdk
              .callsFor('loadRewardedInterstitialAd')
              .first
              .arguments['adUnitId'],
          'test-rewarded-interstitial',
        );
        expect(
          sdk.callsFor('loadNativeAd').first.arguments['adUnitId'],
          'test-native',
        );
        expect(
          sdk.callsFor('loadNativeAd').first.arguments['nativeTemplateStyle'],
          isNotNull,
        );
        expect(await service.showInterstitialAfterGame(), isFalse);
      },
    );

    testWidgets('denied consent makes no SDK or ad requests', (tester) async {
      sdk.allowed = false;
      await service.initialize();
      await tester.pump();
      expect(sdk.calls, isEmpty);
      expect(service.interstitialReady, isFalse);
      expect(service.rewardedReady, isFalse);
      expect(service.rewardedInterstitialReady, isFalse);
      expect(service.nativeReady, isFalse);
      expect(await service.showInterstitialAfterGame(), isFalse);
    });

    testWidgets(
      'consent check error still serves non-personalized ads and retries',
      (tester) async {
        sdk.allowed = false;
        sdk.consentUpdateFails = true;
        await service.initialize();
        await tester.pump();
        final first = sdk.callsFor('loadInterstitialAd');
        expect(first, isNotEmpty);
        expect(
          (first.first.arguments['request'] as AdRequest).nonPersonalizedAds,
          isTrue,
        );
        expect(service.interstitialReady, isFalse);

        // Consent recovers on the timed retry: back to normal requests.
        sdk.consentUpdateFails = false;
        sdk.allowed = true;
        await tester.pump(const Duration(seconds: 15));
        await tester.pump();
        await tester.pump();
        expect(sdk.consentUpdateCalls, 2);
      },
    );

    testWidgets(
      'SDK init failure retries on a timer instead of waiting for resume',
      (tester) async {
        sdk.initializeFailures = 2;
        await service.initialize();
        await tester.pump();
        expect(sdk.callsFor('MobileAds#initialize'), hasLength(2));
        expect(sdk.callsFor('loadInterstitialAd'), isEmpty);
        await tester.pump(const Duration(seconds: 15));
        await tester.pump();
        await tester.pump();
        expect(sdk.callsFor('MobileAds#initialize'), hasLength(3));
        expect(sdk.callsFor('loadInterstitialAd'), isNotEmpty);
      },
    );

    testWidgets(
      'privacy withdrawal disposes loaded formats and rejects late loads',
      (tester) async {
        await service.initialize();
        await tester.pump();
        final interstitial = sdk.interstitial;
        final rewarded = sdk.rewarded;
        interstitial.adLoadCallback.onAdLoaded(interstitial);
        rewarded.rewardedAdLoadCallback.onAdLoaded(rewarded);
        sdk.allowed = false;
        await service.showPrivacyOptions();
        await tester.pump();
        expect(service.interstitialReady, isFalse);
        expect(service.rewardedReady, isFalse);
        expect(sdk.callsFor('disposeAd'), hasLength(2));
        expect(await service.showInterstitialAfterGame(), isFalse);
        expect(sdk.callsFor('loadInterstitialAd'), hasLength(1));

        // Start a fresh consent generation, then revoke while loads are pending.
        sdk.allowed = true;
        await service.showPrivacyOptions();
        await tester.pump();
        final pending = sdk.interstitial;
        sdk.allowed = false;
        await service.showPrivacyOptions();
        pending.adLoadCallback.onAdLoaded(pending);
        await tester.pump();
        expect(service.interstitialReady, isFalse);
        expect(sdk.callsFor('disposeAd'), hasLength(3));
      },
    );

    testWidgets('privacy form errors still recheck changed consent', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      final ad = sdk.interstitial;
      ad.adLoadCallback.onAdLoaded(ad);
      sdk.allowed = false;
      sdk.privacyFormFails = true;
      await service.showPrivacyOptions();
      await tester.pump();
      expect(service.interstitialReady, isFalse);
      expect(sdk.callsFor('disposeAd'), hasLength(1));
    });

    testWidgets('late full-screen callbacks dispose and reload only once', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      final ad = sdk.interstitial;
      ad.adLoadCallback.onAdLoaded(ad);
      final shown = service.showInterstitialAfterGame();
      await tester.pump();
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      expect(await shown, isTrue);
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      await tester.pump();
      expect(sdk.callsFor('disposeAd'), hasLength(1));
      expect(sdk.callsFor('loadInterstitialAd'), hasLength(2));
      expect(await service.showInterstitialAfterGame(), isFalse);
    });

    testWidgets(
      'show request failure releases the ad without gating gameplay',
      (tester) async {
        await service.initialize();
        await tester.pump();
        final ad = sdk.interstitial;
        ad.adLoadCallback.onAdLoaded(ad);
        sdk.showFails = true;
        final shown = service.showInterstitialAfterGame();
        await tester.pump();
        expect(await shown, isFalse);
        expect(sdk.callsFor('disposeAd'), hasLength(1));
        expect(sdk.callsFor('loadInterstitialAd'), hasLength(2));
      },
    );

    for (final finish in ['dismiss', 'watchdog', 'dispose', 'revoke']) {
      testWidgets(
        'rewarded interstitial reward is once-only and late reward ignored after $finish',
        (tester) async {
          await service.initialize();
          await tester.pump();
          final ad = sdk.rewardedInterstitial;
          ad.rewardedInterstitialAdLoadCallback.onAdLoaded(ad);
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
          var rewards = 0;
          final shown = service.offerRewardedInterstitial(
            context,
            rewardDescription: 'An optional test reward',
            onReward: () => rewards++,
          );
          await tester.pumpAndSettle();
          expect(find.text('Skip'), findsOneWidget);
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
          if (finish == 'dismiss') {
            ad.onUserEarnedRewardCallback!(ad, RewardItem(1, 'test'));
            ad.onUserEarnedRewardCallback!(ad, RewardItem(1, 'test'));
            expect(rewards, 1);
            ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
          } else if (finish == 'watchdog') {
            await tester.pump(const Duration(minutes: 2));
          } else if (finish == 'dispose') {
            service.disposeForTest();
          } else {
            sdk.allowed = false;
            await service.showPrivacyOptions();
          }
          expect(await shown, finish == 'dismiss');
          ad.onUserEarnedRewardCallback!(ad, RewardItem(1, 'test'));
          ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
          await tester.pump();
          expect(rewards, finish == 'dismiss' ? 1 : 0);
          expect(sdk.callsFor('disposeAd'), hasLength(1));
        },
      );
    }

    testWidgets('showRewarded uses RewardedAd and grants only on reward', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      expect(
        await service.showRewarded(onReward: () {}),
        RewardedShowResult.notReady,
      );
      final ad = sdk.rewarded;
      ad.rewardedAdLoadCallback.onAdLoaded(ad);
      var rewards = 0;
      final shown = service.showRewarded(onReward: () => rewards++);
      await tester.pump();
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
      expect(await shown, RewardedShowResult.dismissed);
      expect(rewards, 0);

      final ad2 = sdk.rewarded;
      ad2.rewardedAdLoadCallback.onAdLoaded(ad2);
      final shown2 = service.showRewarded(onReward: () => rewards++);
      await tester.pump();
      ad2.onUserEarnedRewardCallback!(ad2, RewardItem(1, 'hint'));
      ad2.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad2);
      expect(await shown2, RewardedShowResult.rewarded);
      expect(rewards, 1);
    });

    for (final cancel in ['dispose', 'revoke']) {
      testWidgets('late SDK initialization cannot undo $cancel', (
        tester,
      ) async {
        final gate = Completer<InitializationStatus>();
        sdk.initializationGate = gate;
        final initializing = service.initialize();
        await tester.pump();
        expect(sdk.callsFor('MobileAds#initialize'), hasLength(1));
        if (cancel == 'dispose') {
          service.disposeForTest();
        } else {
          sdk.allowed = false;
          await service.showPrivacyOptions();
        }
        gate.complete(InitializationStatus({}));
        await initializing;
        await tester.pump();
        expect(sdk.callsFor('loadInterstitialAd'), isEmpty);
        expect(sdk.callsFor('loadRewardedAd'), isEmpty);
        expect(sdk.callsFor('loadRewardedInterstitialAd'), isEmpty);
        expect(sdk.callsFor('loadNativeAd'), isEmpty);
        expect(service.interstitialReady, isFalse);
      });
    }

    testWidgets('skipping the disclosure never shows or rewards', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      final ad = sdk.rewardedInterstitial;
      ad.rewardedInterstitialAdLoadCallback.onAdLoaded(ad);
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
      var rewards = 0;
      final shown = service.offerRewardedInterstitial(
        context,
        rewardDescription: 'An optional test reward',
        onReward: () => rewards++,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(await shown, isFalse);
      expect(rewards, 0);
      expect(sdk.callsFor('showAdWithoutView'), isEmpty);
      expect(service.rewardedInterstitialReady, isTrue);
    });

    testWidgets('pool size is clamped 1..10 across all formats', (
      tester,
    ) async {
      service.setPoolSizes(
        interstitial: 10,
        rewarded: 15,
        rewardedInterstitial: 0,
        native: 11,
      );
      expect(service.interstitialPoolSize, 10);
      expect(service.rewardedPoolSize, AdMobService.maxPoolSize);
      expect(service.rewardedInterstitialPoolSize, 1);
      expect(service.nativePoolSize, AdMobService.maxPoolSize);
      await service.initialize();
      await tester.pump();
      expect(sdk.callsFor('loadInterstitialAd'), hasLength(10));
      expect(sdk.callsFor('loadRewardedAd'), hasLength(10));
      expect(sdk.callsFor('loadRewardedInterstitialAd'), hasLength(1));
      expect(sdk.callsFor('loadNativeAd'), hasLength(10));
    });

    testWidgets('expired ads are dropped after 55 min', (tester) async {
      var now = DateTime(2026, 1, 1, 12);
      service.debugSetClock(() => now);
      await service.initialize();
      await tester.pump();
      final inter = sdk.interstitial;
      inter.adLoadCallback.onAdLoaded(inter);
      expect(service.interstitialReady, isTrue);

      now = now.add(AdMobService.adTimeToLive - const Duration(minutes: 1));
      expect(service.interstitialReady, isTrue); // still valid before 55 min

      now = now.add(const Duration(minutes: 1));
      expect(service.interstitialReady, isFalse);
      await tester.pump();
      expect(service.debugInterstitialPoolCount, 0);
    });

    testWidgets('exponential backoff retries failures without spamming', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      final initialCalls = sdk.callsFor('loadNativeAd').length;
      expect(initialCalls, 1);
      final err = LoadAdError(3, 'ads', 'no fill', null);

      // Fail 1 -> 2s, fail 2 -> 4s
      final n1 = sdk.nativeAd;
      n1.listener.onAdFailedToLoad!(n1, err);
      await tester.pump(const Duration(seconds: 1));
      expect(sdk.callsFor('loadNativeAd'), hasLength(initialCalls));
      await tester.pump(const Duration(seconds: 1));
      expect(sdk.callsFor('loadNativeAd'), hasLength(initialCalls + 1));

      final n2 = sdk.nativeAd;
      n2.listener.onAdFailedToLoad!(n2, err);
      await tester.pump(const Duration(seconds: 3));
      expect(sdk.callsFor('loadNativeAd'), hasLength(initialCalls + 1));
      await tester.pump(const Duration(seconds: 1));
      expect(sdk.callsFor('loadNativeAd'), hasLength(initialCalls + 2));
    });

    testWidgets(
      'returning from the background never loads or shows an App Open ad',
      (tester) async {
        await service.initialize();
        await tester.pump();
        final inter = sdk.interstitial;
        inter.adLoadCallback.onAdLoaded(inter);
        for (final pair in [
          [AppLifecycleState.paused, AppLifecycleState.resumed],
          [AppLifecycleState.hidden, AppLifecycleState.resumed],
          [AppLifecycleState.inactive, AppLifecycleState.resumed],
        ]) {
          service.handleLifecycleState(pair[0]);
          service.handleLifecycleState(pair[1]);
          await tester.pump(const Duration(seconds: 6));
        }
        expect(sdk.callsFor('loadAppOpenAd'), isEmpty);
        expect(sdk.callsFor('showAdWithoutView'), isEmpty);
        expect(sdk.callsFor('MobileAds#initialize'), hasLength(1));
      },
    );

    testWidgets(
      'post-game ad runs every game, falls back to rewarded interstitial, skips quietly if empty',
      (tester) async {
        await service.initialize();
        await tester.pump();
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

        // Quiet skip when nothing loaded.
        expect(await service.showPostGameAd(context), isFalse);

        // Two consecutive games both show an interstitial (no throttle).
        // The interstitial pool holds 1, so the second game uses the
        // replacement requested right after the first one was shown.
        expect(sdk.callsFor('loadInterstitialAd'), hasLength(1));
        final inter1 =
            sdk.callsFor('loadInterstitialAd')[0].arguments['adId'] as int;
        final ad1 = instanceManager.adFor(inter1) as InterstitialAd;
        ad1.adLoadCallback.onAdLoaded(ad1);

        final p1 = service.showPostGameAd(context);
        await tester.pump();
        ad1.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad1);
        expect(await p1, isTrue);
        await tester.pump();
        expect(sdk.callsFor('loadInterstitialAd'), hasLength(2));
        final inter2 =
            sdk.callsFor('loadInterstitialAd')[1].arguments['adId'] as int;
        final ad2 = instanceManager.adFor(inter2) as InterstitialAd;
        ad2.adLoadCallback.onAdLoaded(ad2);

        final p2 = service.showPostGameAd(context);
        await tester.pump();
        ad2.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad2);
        expect(await p2, isTrue);
        expect(sdk.callsFor('showAdWithoutView'), hasLength(2));

        // Empty interstitials -> falls back to opt-in rewarded interstitial.
        final ri = sdk.rewardedInterstitial;
        ri.rewardedInterstitialAdLoadCallback.onAdLoaded(ri);
        final p3 = service.showPostGameAd(context);
        await tester.pumpAndSettle();
        expect(find.text('Watch an ad for a reward?'), findsOneWidget);
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        ri.onUserEarnedRewardCallback!(ri, RewardItem(1, 'bonus'));
        ri.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ri);
        expect(await p3, isTrue);
        expect(service.bonusHintCredits.value, 1);
      },
    );

    testWidgets(
      'NativeAdCard renders loaded native ad and disposes on unmount',
      (tester) async {
        await service.initialize();
        await tester.pump();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: NativeAdCard(service: service)),
          ),
        );
        expect(find.text('AD'), findsNothing);

        final nativeAd = sdk.nativeAd;
        nativeAd.listener.onAdLoaded!(nativeAd);
        await tester.pump();
        expect(find.text('AD'), findsOneWidget);
        expect(find.text('Sponsored'), findsOneWidget);
        expect(find.byType(AdWidget), findsOneWidget);

        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        await tester.pump();
        expect(sdk.callsFor('disposeAd'), hasLength(1));
      },
    );

    testWidgets('pending loads after service disposal never become ready', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      final ad = sdk.interstitial;
      service.disposeForTest();
      ad.adLoadCallback.onAdLoaded(ad);
      await tester.pump();
      expect(service.interstitialReady, isFalse);
      expect(sdk.callsFor('disposeAd'), hasLength(1));
      await service.initialize();
      expect(sdk.callsFor('loadInterstitialAd'), hasLength(1));
    });

    testWidgets('ResultScreen shows exactly one ad per game end', (
      tester,
    ) async {
      await service.initialize();
      await tester.pump();
      final inter = sdk.interstitial;
      inter.adLoadCallback.onAdLoaded(inter);

      var rematches = 0;
      final game = localGames.firstWhere((g) => g.id == 'archery');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ResultScreen(
              game: game,
              players: [
                GpPlayer(name: 'A', color: gpPlayerColors[0], score: 10),
                GpPlayer(name: 'B', color: gpPlayerColors[1], score: 8),
              ],
              onRematch: () => rematches++,
              onExit: () {},
              ads: service,
            ),
          ),
        ),
      );

      // Tap Rematch before the 700ms timer: shows once, then dismisses -> rematch runs.
      await tester.tap(find.text('Rematch'));
      await tester.pump();
      expect(sdk.callsFor('showAdWithoutView'), hasLength(1));
      expect(rematches, 0);
      inter.fullScreenContentCallback!.onAdDismissedFullScreenContent!(inter);
      await tester.pump();
      expect(rematches, 1);

      // Even if a second interstitial loads and the timer window passes, no 2nd ad shows.
      final inter2 = sdk.interstitial;
      inter2.adLoadCallback.onAdLoaded(inter2);
      await tester.pump(const Duration(seconds: 2));
      expect(sdk.callsFor('showAdWithoutView'), hasLength(1));
    });
  });
}

class _InventoryHarness {
  bool allowed = true;
  final loaded = <void Function(Object)>[];
  final failed = <void Function(Object)>[];
  final disposed = <Object>[];
  late final inventory = AdMobInventory<Object>(
    canLoad: () => allowed,
    load: (onLoaded, onFailed) async {
      loaded.add(onLoaded);
      failed.add(onFailed);
    },
    dispose: (ad) async => disposed.add(ad),
  );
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
