import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// App Open ads were removed at Shubham's request: no App Open unit ID and no
/// App Open loading, preloading or show code may remain anywhere in lib/.
void main() {
  test('lib/ contains no App Open ad unit ID or App Open code', () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue, reason: 'run from the mobile/ folder');

    final forbidden = <RegExp>[
      // AppOpen / AppOpenAd, loadAppOpenAd, _appOpen, showAppOpen..., app_open.
      // Case-sensitive on purpose: ordinary UI text such as "Keep this app
      // open while you play" is not App Open ad code.
      RegExp(r'AppOpen|appOpen|app_open|_APP_OPEN'),
    ];

    final offenders = <String>[];
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        for (final pattern in forbidden) {
          if (pattern.hasMatch(lines[i])) {
            offenders.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
          }
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('ad service accepts the four supported AdMob formats', () {
    final source = File('lib/core/ads/ad_mob_service.dart').readAsStringSync();
    for (final format in [
      'INTERSTITIAL',
      'REWARDED',
      'REWARDED_INTERSTITIAL',
      'NATIVE',
    ]) {
      expect(source, contains('ADMOB_${format}_ID'));
      expect(source, contains('ADMOB_TEST_${format}_ID'));
    }
  });
}
