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

  test('no ads off mobile', () async {
    expect(AdService.supported, isFalse);
    expect(WmAdIds.rewarded, isNull);
    expect(await AdRewards.watch('coins', 5), isNull);
  });
}
