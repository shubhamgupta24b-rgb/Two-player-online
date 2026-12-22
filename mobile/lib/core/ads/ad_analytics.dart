import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Ad format names used in the `ad_format` parameter of `rr_ad_shown`.
abstract final class AdAnalyticsFormat {
  static const interstitial = 'interstitial';
  static const rewarded = 'rewarded';
  static const rewardedInterstitial = 'rewarded_interstitial';
  static const native = 'native';
}

/// Ad network names used in the `ad_network` parameter of `rr_ad_shown`.
abstract final class AdAnalyticsNetwork {
  static const admob = 'admob';
  static const unity = 'unity';
}

/// Sink for ad-shown analytics. Implementations must never throw.
abstract class AdAnalyticsLogger {
  Future<void> logEvent(String name, Map<String, Object> parameters);

  Future<void> logAdImpression({
    required String adPlatform,
    required String adFormat,
    required String adUnitName,
    double? value,
    String? currency,
  });
}

/// Sends events to Firebase Analytics. Every call is best-effort: if Firebase
/// is not initialised yet, or anything fails, the event is dropped silently.
class FirebaseAdAnalyticsLogger implements AdAnalyticsLogger {
  const FirebaseAdAnalyticsLogger();

  FirebaseAnalytics? _firebaseAnalytics() {
    try {
      if (Firebase.apps.isEmpty) return null;
      return FirebaseAnalytics.instance;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    try {
      final analytics = _firebaseAnalytics();
      if (analytics == null) return;
      await analytics.logEvent(name: name, parameters: parameters);
    } catch (error) {
      debugPrint('[RRAds] analytics event $name skipped: $error');
    }
  }

  @override
  Future<void> logAdImpression({
    required String adPlatform,
    required String adFormat,
    required String adUnitName,
    double? value,
    String? currency,
  }) async {
    try {
      final analytics = _firebaseAnalytics();
      if (analytics == null) return;
      final hasRevenue = value != null && currency != null;
      await analytics.logAdImpression(
        adPlatform: adPlatform,
        adFormat: adFormat,
        adUnitName: adUnitName,
        value: hasRevenue ? value : null,
        currency: hasRevenue ? currency : null,
      );
    } catch (error) {
      debugPrint('[RRAds] analytics ad_impression skipped: $error');
    }
  }
}

/// Records one ad that was actually shown / made an impression.
///
/// Each ad is reported once: as the custom event `rr_ad_shown`
/// (`ad_format`, `ad_network`) and as Firebase's standard `ad_impression`
/// (`ad_platform`, `ad_format`, `ad_unit_name`, plus value/currency when the
/// network reported revenue). Nothing here is awaited by the ad code and no
/// error can escape, so analytics can never block or break ads.
class AdShowAnalytics {
  AdShowAnalytics({AdAnalyticsLogger? logger})
    : _logger = logger ?? const FirebaseAdAnalyticsLogger();

  static final instance = AdShowAnalytics();

  static const eventName = 'rr_ad_shown';

  AdAnalyticsLogger _logger;

  @visibleForTesting
  set logger(AdAnalyticsLogger logger) => _logger = logger;

  void adShown({
    required String format,
    required String network,
    required String unitName,
    double? value,
    String? currency,
  }) {
    final logger = _logger;
    unawaited(
      Future<void>.sync(
        () => logger.logEvent(eventName, {
          'ad_format': format,
          'ad_network': network,
        }),
      ).catchError((Object error) {
        debugPrint('[RRAds] analytics $eventName skipped: $error');
      }),
    );
    unawaited(
      Future<void>.sync(
        () => logger.logAdImpression(
          adPlatform: network,
          adFormat: format,
          adUnitName: unitName,
          value: value,
          currency: currency,
        ),
      ).catchError((Object error) {
        debugPrint('[RRAds] analytics ad_impression skipped: $error');
      }),
    );
  }
}

/// Collects the impression and paid (revenue) callbacks of one full-screen ad
/// and reports the ad exactly once, shortly after it was shown, so the paid
/// event (which normally follows the impression) can add value and currency.
class AdImpressionTracker {
  AdImpressionTracker({
    required this.format,
    required this.network,
    required this.unitName,
    this.delay = const Duration(seconds: 3),
    AdShowAnalytics? analytics,
  }) : _analytics = analytics ?? AdShowAnalytics.instance;

  final String format;
  final String network;
  final String unitName;
  final Duration delay;
  final AdShowAnalytics _analytics;

  bool _shown = false;
  bool _reported = false;
  double? _value;
  String? _currency;
  Timer? _timer;

  /// The ad became visible on screen (impression or full-screen shown).
  void markShown() {
    if (_shown) return;
    _shown = true;
    _timer = Timer(delay, report);
  }

  /// Revenue reported by the ad SDK (AdMob `onPaidEvent`).
  void markPaid(double value, String currencyCode) {
    _value = value;
    _currency = currencyCode;
    if (!_shown) markShown();
    if (!_reported && _timer != null) report();
  }

  /// The ad closed or failed after being shown: report now if not yet done.
  void finish({bool shownIfUnknown = false}) {
    if (shownIfUnknown && !_shown) _shown = true;
    report();
  }

  void report() {
    _timer?.cancel();
    _timer = null;
    if (!_shown || _reported) return;
    _reported = true;
    _analytics.adShown(
      format: format,
      network: network,
      unitName: unitName,
      value: _value,
      currency: _currency,
    );
  }
}
