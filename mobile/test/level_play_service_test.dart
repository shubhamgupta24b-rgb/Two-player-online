import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/ads/level_play_service.dart';

void main() {
  test('LevelPlay values come from build-time configuration', () {
    expect(LevelPlayService.interstitialUnitId,
        const String.fromEnvironment('LEVELPLAY_INTERSTITIAL_ID'));
    expect(LevelPlayService.rewardedUnitId,
        const String.fromEnvironment('LEVELPLAY_REWARDED_ID'));
    expect(LevelPlayService.nativeUnitId,
        const String.fromEnvironment('LEVELPLAY_NATIVE_ID'));
    expect(LevelPlayService.appKey,
        const String.fromEnvironment('LEVELPLAY_APP_KEY'));
  });

  test(
    'LevelPlay stays off outside release builds, so AdMob is used',
    () async {
      final lp = LevelPlayService.instance;
      expect(lp.enabled, isFalse);
      await lp.initialize();
      expect(lp.isReady, isFalse);
      expect(lp.interstitialReady, isFalse);
      expect(lp.rewardedReady, isFalse);
      expect(await lp.showInterstitial(), isFalse);
      expect(await lp.showRewarded(() {}), isNull);
    },
  );
}
