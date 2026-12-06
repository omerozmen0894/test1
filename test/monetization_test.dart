import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wrap_maze/core/services/ad_service.dart';
import 'package:wrap_maze/core/services/iap_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('products map to the right rewards', () {
    expect(ProductIds.hintsFor(ProductIds.hints5), 5);
    expect(ProductIds.hintsFor(ProductIds.hints20), 20);
    expect(ProductIds.coinsFor(ProductIds.coins600), 600);
    expect(ProductIds.coinsFor(ProductIds.coins3000), 3000);
    expect(ProductIds.consumables.contains(ProductIds.premiumBundle), isFalse);
    expect(ProductIds.all, containsAll(ProductIds.consumables));
  });

  test('premium and remove ads are granted once and survive a restart',
      () async {
    final owned = WmEntitlements.instance;
    await owned.load();
    expect(owned.premium, isFalse);
    expect(await owned.grant(ProductIds.premiumBundle), isTrue);
    expect(await owned.grant(ProductIds.premiumBundle), isFalse);
    await owned.load();
    expect(owned.premium, isTrue);
  });

  test('rewarded ads have a daily limit per placement', () async {
    expect(await AdRewards.canUse('hint', 1), isTrue);
    await AdRewards.markUsed('hint');
    expect(await AdRewards.canUse('hint', 1), isFalse);
    expect(await AdRewards.canUse('continue', 1), isTrue);
  });

  test('KVKK applies to Türkiye by device locale', () {
    expect(AdService.isTurkey('tr_TR', const []), isTrue);
    expect(AdService.isTurkey('en_TR', const []), isTrue);
    expect(AdService.isTurkey('tr', const []), isTrue);
    expect(AdService.isTurkey('en_US', const [Locale('en', 'US')]), isFalse);
    expect(AdService.isTurkey('de_DE.UTF-8', const [Locale('de', 'DE')]),
        isFalse);
    expect(
        AdService.isTurkey('en_US', const [Locale('en', 'US'), Locale('tr')]),
        isTrue);
    expect(AdService.isTurkey('en_GB', const [Locale('en', 'TR')]), isTrue);
  });

  test('the KVKK choice is saved and can be changed', () async {
    final prefs = await SharedPreferences.getInstance();
    await AdService.instance.setKvkkConsent(false);
    expect(AdService.instance.kvkkConsent, isFalse);
    expect(prefs.getBool('wm_kvkk_personalized_ads'), isFalse);
    await AdService.instance.setKvkkConsent(true);
    expect(AdService.instance.kvkkConsent, isTrue);
    expect(prefs.getBool('wm_kvkk_personalized_ads'), isTrue);
  });

  test('no ads off mobile', () async {
    expect(AdService.supported, isFalse);
    expect(WmAdIds.rewarded, isNull);
    expect(await AdRewards.watch('coins', 5), isNull);
  });
}
