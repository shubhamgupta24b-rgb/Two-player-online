import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../ui/app_ui.dart';
import 'ad_mob_service.dart';

/// Displays one preloaded [NativeAd] (using [NativeTemplateStyle]) inside a
/// clearly labelled, overflow-safe card. Renders nothing when no ad is ready.
class NativeAdCard extends StatefulWidget {
  const NativeAdCard({super.key, this.service, this.margin = EdgeInsets.zero});

  final AdMobService? service;
  final EdgeInsetsGeometry margin;

  @override
  State<NativeAdCard> createState() => _NativeAdCardState();
}

class _NativeAdCardState extends State<NativeAdCard> {
  AdMobService get _ads => widget.service ?? AdMobService.instance;
  NativeAd? _ad;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _claim();
  }

  void _claim() {
    if (_ad != null) return;
    final taken = _ads.takeNativeAd();
    if (taken != null) {
      _stopListening();
      if (mounted) {
        setState(() => _ad = taken);
      } else {
        taken.dispose();
      }
      return;
    }
    if (!_listening) {
      _listening = true;
      _ads.nativeReadyVersion.addListener(_onReady);
    }
  }

  void _onReady() {
    if (!mounted || _ad != null) {
      _stopListening();
      return;
    }
    _claim();
  }

  void _stopListening() {
    if (!_listening) return;
    _listening = false;
    _ads.nativeReadyVersion.removeListener(_onReady);
  }

  @override
  void dispose() {
    _stopListening();
    _ad?.dispose();
    _ad = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null) return const SizedBox.shrink();
    final t = context.tk;
    return Semantics(
      label: 'Advertisement',
      container: true,
      child: Container(
        margin: widget.margin,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: Skin.surface(radius: Radii.card, depth: 0.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Brand.gold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Brand.gold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    'AD',
                    style: TextStyle(
                      fontFamily: Fonts.body,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: t.flat ? FlatPalette.ink : Brand.gold,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Sponsored',
                  style: TextStyle(
                    fontFamily: Fonts.body,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: t.onBgMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 108,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AdWidget(ad: ad),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
