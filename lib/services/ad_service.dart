import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob setup.
/// These are Google official Android TEST IDs. They are safe for testing and
/// will not earn money. Replace them with your own AdMob IDs after your AdMob
/// account/app/ad units are created and approved.
class AdService {
  static const String androidAppId = 'ca-app-pub-7377609480198522~4411204676';
  static const String bannerAdUnitId = 'ca-app-pub-7377609480198522/2805111984';
  static const String interstitialAdUnitId =
      'ca-app-pub-7377609480198522/7129545970';

  InterstitialAd? _interstitialAd;
  bool _isInterstitialLoading = false;
  int _calculationCount = 0;

  static Future<void> initialize() async {
    await MobileAds.instance.initialize();
  }

  void loadInterstitial() {
    if (_isInterstitialLoading || _interstitialAd != null) return;
    _isInterstitialLoading = true;

    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _isInterstitialLoading = false;
          _interstitialAd = ad;
          _interstitialAd!.fullScreenContentCallback =
              FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) {
              ad.dispose();
              _interstitialAd = null;
              loadInterstitial();
            },
            onAdFailedToShowFullScreenContent: (ad, error) {
              ad.dispose();
              _interstitialAd = null;
              loadInterstitial();
            },
          );
        },
        onAdFailedToLoad: (error) {
          _isInterstitialLoading = false;
          _interstitialAd = null;
        },
      ),
    );
  }

  /// Shows one interstitial after every successful calculation.
  void onCalculationCompleted() {
    _calculationCount++;
    showInterstitial();
  }

  void showInterstitial() {
    final ad = _interstitialAd;
    if (ad == null) {
      loadInterstitial();
      return;
    }
    _interstitialAd = null;
    ad.show();
  }

  void dispose() {
    _interstitialAd?.dispose();
    _interstitialAd = null;
  }
}
