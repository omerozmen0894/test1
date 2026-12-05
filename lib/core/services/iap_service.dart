// lib/core/services/iap_service.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ad_service.dart';

final iapServiceProvider = Provider<IAPService>((ref) => IAPService.instance);

/// Product ids, created the same in Google Play Console and App Store
/// Connect.
class ProductIds {
  static const premiumBundle = 'wrap_maze_premium_bundle';
  static const removeAds = 'wrap_maze_remove_ads';
  static const hints5 = 'wrap_maze_hints_5';
  static const hints20 = 'wrap_maze_hints_20';
  static const coins600 = 'wrap_maze_coins_600';
  static const coins3000 = 'wrap_maze_coins_3000';

  static const consumables = {hints5, hints20, coins600, coins3000};
  static const Set<String> all = {
    premiumBundle,
    removeAds,
    hints5,
    hints20,
    coins600,
    coins3000,
  };

  static int hintsFor(String id) => switch (id) {
        hints5 => 5,
        hints20 => 20,
        _ => 0,
      };

  static int coinsFor(String id) => switch (id) {
        coins600 => 600,
        coins3000 => 3000,
        _ => 0,
      };

  static String title(String id, bool tr) => switch (id) {
        premiumBundle => 'Wrap Maze Premium',
        removeAds => tr ? 'Reklamsız' : 'Remove ads',
        hints5 => tr ? '5 ipucu' : '5 hints',
        hints20 => tr ? '20 ipucu' : '20 hints',
        coins600 => tr ? '600 jeton' : '600 coins',
        coins3000 => tr ? '3.000 jeton' : '3,000 coins',
        _ => id,
      };
}

/// What this device bought. Kept on the device (purchases belong to the
/// store account, not the game account) and restorable from the store.
class WmEntitlements extends ChangeNotifier {
  WmEntitlements._();

  static final WmEntitlements instance = WmEntitlements._();

  bool premium = false;
  bool adsRemoved = false;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    premium = prefs.getBool('wm_owned_premium') ?? false;
    adsRemoved = prefs.getBool('wm_owned_remove_ads') ?? false;
    AdService.instance.adsRemoved = premium || adsRemoved;
    notifyListeners();
  }

  bool owns(String id) => switch (id) {
        ProductIds.premiumBundle => premium,
        ProductIds.removeAds => adsRemoved,
        _ => false,
      };

  /// Marks [id] as owned; true when it was not owned before.
  Future<bool> grant(String id) async {
    final firstTime = !owns(id);
    final prefs = await SharedPreferences.getInstance();
    if (id == ProductIds.premiumBundle) {
      premium = true;
      await prefs.setBool('wm_owned_premium', true);
    } else if (id == ProductIds.removeAds) {
      adsRemoved = true;
      await prefs.setBool('wm_owned_remove_ads', true);
    }
    AdService.instance.adsRemoved = premium || adsRemoved;
    notifyListeners();
    return firstTime;
  }
}

/// Last purchase message for the store screen.
enum IapNotice {
  pending,
  delivered,
  restored,
  failed,
  startFailed,
  checking,
  checked,
  restoreFailed
}

/// In-app purchases. Rewards go to the game through [attach]; purchases
/// that arrive before that (a pending payment finished at launch) wait.
class IAPService extends ChangeNotifier {
  IAPService._();

  static final IAPService instance = IAPService._();
  static const _deliveredKey = 'wm_iap_delivered';

  final Map<String, ProductDetails> products = {};
  bool available = false;
  bool busy = false;
  IapNotice? notice;
  String? noticeProduct;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  Future<void> Function(String id, bool firstTime)? _grant;
  final List<(String, bool)> _queued = [];

  ProductDetails? product(String id) => products[id];
  bool get isAvailable => available;

  Future<void> initialize() async {
    if (_subscription != null || !AdService.supported) return;
    _subscription = InAppPurchase.instance.purchaseStream.listen(
      _onPurchases,
      onError: (_) {
        busy = false;
        notifyListeners();
      },
    );
    await refresh();
  }

  Future<void> refresh() async {
    if (!AdService.supported) return;
    try {
      final iap = InAppPurchase.instance;
      available = await iap.isAvailable();
      if (available) {
        final response = await iap.queryProductDetails(ProductIds.all);
        products
          ..clear()
          ..addEntries(response.productDetails.map((p) => MapEntry(p.id, p)));
      }
    } catch (_) {
      available = false;
    }
    notifyListeners();
  }

  /// [grant] receives each delivered product; `firstTime` is false when a
  /// restore re-delivers something this device already had.
  void attach(Future<void> Function(String id, bool firstTime) grant) {
    _grant = grant;
    final queued = List<(String, bool)>.of(_queued);
    _queued.clear();
    for (final (id, firstTime) in queued) {
      unawaited(grant(id, firstTime));
    }
  }

  Future<void> buy(String id) async {
    final details = products[id];
    if (details == null || busy) return;
    busy = true;
    notice = null;
    notifyListeners();
    final param = PurchaseParam(productDetails: details);
    try {
      final started = ProductIds.consumables.contains(id)
          ? await InAppPurchase.instance.buyConsumable(purchaseParam: param)
          : await InAppPurchase.instance.buyNonConsumable(purchaseParam: param);
      if (!started) busy = false;
    } catch (_) {
      busy = false;
      notice = IapNotice.startFailed;
    }
    notifyListeners();
  }

  Future<void> restorePurchases() async {
    if (!AdService.supported) return;
    notice = IapNotice.checking;
    notifyListeners();
    try {
      await InAppPurchase.instance.restorePurchases();
      notice = IapNotice.checked;
    } catch (_) {
      notice = IapNotice.restoreFailed;
    }
    notifyListeners();
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          notice = IapNotice.pending;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _deliver(purchase);
          busy = false;
        case PurchaseStatus.error:
          busy = false;
          notice = IapNotice.failed;
        case PurchaseStatus.canceled:
          busy = false;
      }
      if (purchase.pendingCompletePurchase) {
        try {
          await InAppPurchase.instance.completePurchase(purchase);
        } catch (_) {}
      }
    }
    notifyListeners();
  }

  Future<void> _deliver(PurchaseDetails purchase) async {
    final id = purchase.productID;
    if (!ProductIds.all.contains(id)) return;
    var firstTime = true;
    if (ProductIds.consumables.contains(id)) {
      // Never grant a consumable twice, even if the store reports it again
      // after a crash before it was completed.
      final prefs = await SharedPreferences.getInstance();
      final key = purchase.purchaseID ??
          '${purchase.productID}:${purchase.transactionDate}';
      final delivered = prefs.getStringList(_deliveredKey) ?? <String>[];
      if (delivered.contains(key)) return;
      delivered.add(key);
      if (delivered.length > 300) {
        delivered.removeRange(0, delivered.length - 300);
      }
      await prefs.setStringList(_deliveredKey, delivered);
    } else {
      firstTime = await WmEntitlements.instance.grant(id);
    }
    notice = firstTime ? IapNotice.delivered : IapNotice.restored;
    noticeProduct = id;
    final grant = _grant;
    if (grant != null) {
      await grant(id, firstTime);
    } else {
      _queued.add((id, firstTime));
    }
  }
}
