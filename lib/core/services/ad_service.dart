import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

final adServiceProvider = Provider<AdService>((ref) => AdService.instance);

/// AdMob ad unit ids. Fill in the ids from AdMob (Apps > Wrap Maze > Ad
/// units). Debug builds always use Google's test units; a release build with
/// an empty id shows no ads of that kind (never test ads).
class WmAdIds {
  static const androidRewarded = 'ca-app-pub-5053181094115035/9543969942';
  static const androidInterstitial =
      'ca-app-pub-5053181094115035/7819165593';
  static const iosRewarded = 'ca-app-pub-5053181094115035/1253757247';
  static const iosInterstitial = 'ca-app-pub-5053181094115035/8940675577';

  static const _testAndroidRewarded = 'ca-app-pub-3940256099942544/5224354917';
  static const _testAndroidInterstitial =
      'ca-app-pub-3940256099942544/1033173712';
  static const _testIosRewarded = 'ca-app-pub-3940256099942544/1712485313';
  static const _testIosInterstitial = 'ca-app-pub-3940256099942544/4411468910';

  static String? get rewarded => _pick(
      androidRewarded, iosRewarded, _testAndroidRewarded, _testIosRewarded);

  static String? get interstitial => _pick(androidInterstitial, iosInterstitial,
      _testAndroidInterstitial, _testIosInterstitial);

  /// `--dart-define=ADS_TEST=true` makes a release build (a preview APK)
  /// show Google's test ads. Store builds are made without it.
  static const _forceTestAds = bool.fromEnvironment('ADS_TEST');

  static String? _pick(
      String android, String ios, String testAndroid, String testIos) {
    if (!AdService.supported) return null;
    if (kDebugMode || _forceTestAds) {
      return Platform.isIOS ? testIos : testAndroid;
    }
    final id = Platform.isIOS ? ios : android;
    return id.isEmpty ? null : id;
  }
}

/// Google Mobile Ads with the UMP consent flow (GDPR / KVKK), the iOS
/// tracking prompt, a rewarded ad kept ready and a capped interstitial that
/// only appears between levels.
class AdService extends ChangeNotifier {
  AdService._();

  static final AdService instance = AdService._();

  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  bool _started = false;
  bool _canRequestAds = false;
  bool _privacyOptionsRequired = false;
  bool _adsRemoved = false;
  RewardedAd? _rewarded;
  InterstitialAd? _interstitial;
  bool _loadingRewarded = false;
  bool _loadingInterstitial = false;
  int _rewardedFailures = 0;
  int _interstitialFailures = 0;
  int _winsSinceInterstitial = 0;
  DateTime? _lastFullScreenAd;
  final DateTime _sessionStart = DateTime.now();

  bool get rewardedReady => _rewarded != null;
  bool get privacyOptionsRequired => _privacyOptionsRequired;

  /// Premium / "remove ads" owners get no interstitials. Rewarded ads stay,
  /// because the player chooses them.
  set adsRemoved(bool value) {
    _adsRemoved = value;
    if (value) {
      _interstitial?.dispose();
      _interstitial = null;
    }
  }

  Future<void> initialize() async {
    if (_started || !supported) return;
    _started = true;
    try {
      await _gatherConsent();
      if (Platform.isIOS) await _requestTracking();
      _canRequestAds = await ConsentInformation.instance.canRequestAds();
      if (!_canRequestAds) return;
      await MobileAds.instance.initialize();
      await MobileAds.instance.updateRequestConfiguration(
        // A puzzle for everyone: keep ads family friendly.
        RequestConfiguration(maxAdContentRating: MaxAdContentRating.pg),
      );
      _loadRewarded();
      _loadInterstitial();
    } catch (_) {
      // Ads are optional; the game never depends on them.
    }
  }

  Future<void> _gatherConsent() {
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          try {
            await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
            await _refreshPrivacyStatus();
          } catch (_) {}
          finish();
        },
        (_) => finish(),
      );
    } catch (_) {
      finish();
    }
    return done.future.timeout(const Duration(seconds: 25), onTimeout: () {});
  }

  Future<void> _refreshPrivacyStatus() async {
    _privacyOptionsRequired = await ConsentInformation.instance
            .getPrivacyOptionsRequirementStatus() ==
        PrivacyOptionsRequirementStatus.required;
    notifyListeners();
  }

  Future<void> _requestTracking() async {
    try {
      final status = await AppTrackingTransparency.trackingAuthorizationStatus;
      if (status == TrackingStatus.notDetermined) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await AppTrackingTransparency.requestTrackingAuthorization();
      }
    } catch (_) {}
  }

  /// The "privacy options" entry point the consent rules require.
  Future<void> showPrivacyOptions() async {
    if (!supported) return;
    try {
      await ConsentForm.showPrivacyOptionsForm((_) {});
      _canRequestAds = await ConsentInformation.instance.canRequestAds();
      await _refreshPrivacyStatus();
    } catch (_) {}
  }

  void _loadRewarded() {
    final id = WmAdIds.rewarded;
    if (id == null ||
        !_canRequestAds ||
        _loadingRewarded ||
        _rewarded != null) {
      return;
    }
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: id,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingRewarded = false;
          _rewardedFailures = 0;
          _rewarded = ad;
          notifyListeners();
        },
        onAdFailedToLoad: (_) {
          _loadingRewarded = false;
          _rewardedFailures++;
          Future<void>.delayed(
            Duration(
                seconds: math.min(120, 5 << math.min(5, _rewardedFailures))),
            _loadRewarded,
          );
        },
      ),
    );
  }

  void _loadInterstitial() {
    final id = WmAdIds.interstitial;
    if (id == null ||
        _adsRemoved ||
        !_canRequestAds ||
        _loadingInterstitial ||
        _interstitial != null) {
      return;
    }
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: id,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingInterstitial = false;
          _interstitialFailures = 0;
          _interstitial = ad;
        },
        onAdFailedToLoad: (_) {
          _loadingInterstitial = false;
          _interstitialFailures++;
          Future<void>.delayed(
            Duration(
                seconds:
                    math.min(180, 10 << math.min(4, _interstitialFailures))),
            _loadInterstitial,
          );
        },
      ),
    );
  }

  /// Shows the rewarded ad; true only when the player watched to the reward.
  Future<bool> showRewarded() async {
    final ad = _rewarded;
    if (ad == null) {
      _loadRewarded();
      return false;
    }
    _rewarded = null;
    notifyListeners();
    final result = Completer<bool>();
    var earned = false;
    void finish() {
      // The reward callback can trail the dismissal by a moment.
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (!result.isCompleted) result.complete(earned);
      });
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        finish();
        _loadRewarded();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        if (!result.isCompleted) result.complete(false);
        _loadRewarded();
      },
    );
    try {
      await ad.show(onUserEarnedReward: (_, __) => earned = true);
    } catch (_) {
      if (!result.isCompleted) result.complete(false);
    }
    final watched = await result.future;
    _lastFullScreenAd = DateTime.now();
    return watched;
  }

  /// Called when the player moves on after a won level. An interstitial at
  /// most every 3 wins and 3 minutes, never on the first levels, never in
  /// the first minutes of a session and never after a loss.
  Future<void> maybeShowInterstitial({required int level}) async {
    if (_adsRemoved || !_canRequestAds) return;
    _winsSinceInterstitial++;
    final now = DateTime.now();
    final last = _lastFullScreenAd;
    final ad = _interstitial;
    final allowed = level >= 8 &&
        _winsSinceInterstitial >= 3 &&
        now.difference(_sessionStart) >= const Duration(minutes: 2) &&
        (last == null || now.difference(last) >= const Duration(minutes: 3));
    if (!allowed || ad == null) {
      if (ad == null) _loadInterstitial();
      return;
    }
    _interstitial = null;
    _winsSinceInterstitial = 0;
    _lastFullScreenAd = now;
    final done = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!done.isCompleted) done.complete();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        if (!done.isCompleted) done.complete();
        _loadInterstitial();
      },
    );
    try {
      await ad.show();
      await done.future.timeout(const Duration(minutes: 2), onTimeout: () {});
    } catch (_) {}
  }
}

/// Daily limits for rewarded placements, so ads stay a bonus.
class AdRewards {
  static const hintLimit = 8;
  static const continueLimit = 5;
  static const doubleLimit = 10;
  static const coinsLimit = 5;
  static const coinsReward = 40;

  static String _key(String kind) {
    final now = DateTime.now();
    return 'wm_ad_${kind}_${now.year}-${now.month}-${now.day}';
  }

  static Future<bool> canUse(String kind, int limit) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getInt(_key(kind)) ?? 0) < limit;
  }

  static Future<void> markUsed(String kind) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key(kind), (prefs.getInt(_key(kind)) ?? 0) + 1);
  }

  /// Checks the daily limit, shows the ad and counts it when watched.
  /// Returns null when no ad could be shown (limit reached or not loaded).
  static Future<bool?> watch(String kind, int limit) async {
    if (!await canUse(kind, limit)) return null;
    if (!AdService.instance.rewardedReady) return null;
    final watched = await AdService.instance.showRewarded();
    if (watched) await markUsed(kind);
    return watched;
  }
}
