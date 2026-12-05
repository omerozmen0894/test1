import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/services/ad_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/iap_service.dart';
import '../../core/services/wallet_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import '../settings/privacy_policy_screen.dart';

/// The shop: Premium, remove ads, hint and coin packs, a free-coins ad and
/// "restore purchases". Prices always come from the store.
class IAPScreen extends ConsumerWidget {
  const IAPScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = context.l10n.isTr;
    final coins = ref.watch(coinBalanceProvider).valueOrNull ?? 0;
    return GameScaffold(
      title: tr ? 'MAĞAZA' : 'SHOP',
      actions: [CoinPill(coins: coins)],
      body: ListenableBuilder(
        listenable: Listenable.merge([
          IAPService.instance,
          WmEntitlements.instance,
          AdService.instance,
        ]),
        builder: (context, _) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                  16, 6, 16, 24 + MediaQuery.paddingOf(context).bottom),
              children: _items(context, ref, tr),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _items(BuildContext context, WidgetRef ref, bool tr) {
    final store = IAPService.instance;
    final owned = WmEntitlements.instance;
    final ready =
        AdService.supported && store.available && store.products.isNotEmpty;
    VoidCallback? buy(String id) =>
        store.busy || store.product(id) == null ? null : () => store.buy(id);
    String price(String id) => store.product(id)?.price ?? '—';
    final items = <Widget>[
      if (!ready)
        _Offer(
          icon: Icons.cloud_off_rounded,
          color: GameColors.textSoft,
          title: tr ? 'Mağaza yüklenemedi' : 'Shop unavailable',
          body: tr
              ? 'Ürünler şu an yüklenemedi. İnternet bağlantını kontrol edip tekrar dene.'
              : 'Products could not be loaded. Check your connection and try again.',
          action: tr ? 'Yenile' : 'Retry',
          onTap: AdService.supported ? () => store.refresh() : null,
        )
      else ...[
        _PremiumCard(
          tr: tr,
          owned: owned.premium,
          price: price(ProductIds.premiumBundle),
          onBuy: owned.premium ? null : buy(ProductIds.premiumBundle),
        ),
        if (!owned.premium)
          _Offer(
            icon: Icons.block_rounded,
            color: GameColors.cyan,
            title: ProductIds.title(ProductIds.removeAds, tr),
            body: tr
                ? 'Araya giren reklamları kalıcı olarak kapatır. Ödüllü reklamlar isteğe bağlı kalır.'
                : 'Turns off interstitial ads for good. Rewarded ads stay optional.',
            action: owned.adsRemoved
                ? (tr ? 'Aktif' : 'Active')
                : price(ProductIds.removeAds),
            onTap: owned.adsRemoved ? null : buy(ProductIds.removeAds),
          ),
        if (!owned.premium)
          for (final id in const [ProductIds.hints5, ProductIds.hints20])
            _Offer(
              icon: Icons.lightbulb_rounded,
              color: GameColors.yellow,
              title: ProductIds.title(id, tr),
              body: tr
                  ? 'Takıldığın bölümde yolu gösterir.'
                  : 'Shows the way when you are stuck.',
              action: price(id),
              onTap: buy(id),
            ),
        for (final id in const [ProductIds.coins600, ProductIds.coins3000])
          _Offer(
            icon: Icons.toll_rounded,
            color: GameColors.gold,
            title: ProductIds.title(id, tr),
            body: tr
                ? 'Ek hamle, ipucu ve temalar için.'
                : 'For extra moves, hints and themes.',
            action: price(id),
            onTap: buy(id),
          ),
      ],
      if (AdService.instance.rewardedReady)
        _Offer(
          icon: Icons.ondemand_video_rounded,
          color: GameColors.mint,
          title: tr ? 'Ücretsiz jeton' : 'Free coins',
          body: tr
              ? 'Kısa bir reklam izle, +${AdRewards.coinsReward} jeton kazan. Günde ${AdRewards.coinsLimit} kez.'
              : 'Watch a short ad for +${AdRewards.coinsReward} coins. ${AdRewards.coinsLimit} times a day.',
          action: tr ? 'İzle' : 'Watch',
          onTap: () => _freeCoins(context, ref, tr),
        ),
      if (store.notice != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            _noticeText(store, tr),
            textAlign: TextAlign.center,
            style: GameText.body(12.5, color: GameColors.textSoft),
          ),
        ),
      if (AdService.supported)
        GameButton(
          onPressed: () => store.restorePurchases(),
          variant: GameButtonVariant.ghost,
          width: double.infinity,
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.restore_rounded, size: 20),
              const SizedBox(width: 8),
              Text(tr ? 'Satın alımları geri yükle' : 'Restore purchases'),
            ],
          ),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const PrivacyPolicyScreen())),
        child: Text(tr ? 'Gizlilik politikası' : 'Privacy policy',
            style: GameText.body(12.5, color: GameColors.textMuted)),
      ),
    ];
    return [
      for (final item in items)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: item),
    ];
  }

  Future<void> _freeCoins(BuildContext context, WidgetRef ref, bool tr) async {
    final watched = await AdRewards.watch('coins', AdRewards.coinsLimit);
    if (!context.mounted) return;
    if (watched == null) {
      _snack(
          context,
          tr
              ? 'Bugünlük reklam hakkın doldu ya da reklam hazır değil.'
              : 'No ad available right now, or today\'s limit is reached.');
      return;
    }
    if (!watched) return;
    final uid = ref.read(currentUidProvider);
    await ref.read(walletServiceProvider).add(uid, AdRewards.coinsReward);
    ref.invalidate(coinBalanceProvider);
    if (context.mounted) {
      _snack(
          context,
          tr
              ? '+${AdRewards.coinsReward} jeton eklendi.'
              : '+${AdRewards.coinsReward} coins added.');
    }
  }

  static String _noticeText(IAPService store, bool tr) {
    final name = store.noticeProduct == null
        ? ''
        : ProductIds.title(store.noticeProduct!, tr);
    return switch (store.notice!) {
      IapNotice.pending => tr
          ? 'Ödeme onay bekliyor. Onaylanınca ürün otomatik gelir.'
          : 'Payment pending. The item arrives once it is approved.',
      IapNotice.delivered =>
        tr ? '$name eklendi. Teşekkürler!' : '$name added. Thank you!',
      IapNotice.restored => tr ? '$name geri yüklendi.' : '$name restored.',
      IapNotice.failed =>
        tr ? 'Satın alma tamamlanamadı.' : 'The purchase did not complete.',
      IapNotice.startFailed => tr
          ? 'Satın alma başlatılamadı. Biraz sonra tekrar dene.'
          : 'Could not start the purchase. Try again shortly.',
      IapNotice.checking =>
        tr ? 'Satın alımlar kontrol ediliyor…' : 'Checking purchases…',
      IapNotice.checked =>
        tr ? 'Satın alımların kontrol edildi.' : 'Purchases checked.',
      IapNotice.restoreFailed =>
        tr ? 'Geri yükleme şu an yapılamadı.' : 'Restore failed right now.',
    };
  }
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text, style: GameText.label(14))));
}

class _Offer extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final String action;
  final VoidCallback? onTap;

  const _Offer({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GamePanel(
      padding: const EdgeInsets.all(14),
      radius: 20,
      child: Row(
        children: [
          GameIconTile(icon: icon, color: color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GameText.title(16)),
                const SizedBox(height: 2),
                Text(body, style: GameText.body(12.5)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          GameButton(
            onPressed: onTap,
            color: color,
            variant: onTap == null
                ? GameButtonVariant.ghost
                : GameButtonVariant.solid,
            height: 44,
            radius: 14,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(action,
                style: GameText.label(14,
                    color:
                        onTap == null ? GameColors.textMuted : GameColors.ink)),
          ),
        ],
      ),
    );
  }
}

class _PremiumCard extends StatelessWidget {
  final bool tr;
  final bool owned;
  final String price;
  final VoidCallback? onBuy;

  const _PremiumCard({
    required this.tr,
    required this.owned,
    required this.price,
    required this.onBuy,
  });

  @override
  Widget build(BuildContext context) {
    final perks = [
      (
        Icons.block_rounded,
        tr ? 'Araya giren reklamlar kapanır' : 'No interstitial ads'
      ),
      (Icons.lightbulb_rounded, tr ? 'Sınırsız ipucu' : 'Unlimited hints'),
      (
        Icons.palette_rounded,
        tr ? 'Tüm premium temalar' : 'All premium themes'
      ),
    ];
    return GamePanel(
      padding: const EdgeInsets.all(16),
      radius: 22,
      borderColor: GameColors.purple.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const GameIconTile(
                  icon: Icons.workspace_premium_rounded,
                  color: GameColors.purple,
                  size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Wrap Maze Premium', style: GameText.title(18)),
                    Text(
                      owned
                          ? (tr ? 'Aktif. Teşekkürler!' : 'Active. Thank you!')
                          : (tr
                              ? 'Tek seferlik satın alma'
                              : 'One-time purchase'),
                      style: GameText.body(12.5,
                          color: owned ? GameColors.mint : GameColors.textSoft),
                    ),
                  ],
                ),
              ),
              GameButton(
                onPressed: onBuy,
                color: GameColors.purple,
                variant: onBuy == null
                    ? GameButtonVariant.ghost
                    : GameButtonVariant.solid,
                height: 44,
                radius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(owned ? (tr ? 'Aktif' : 'Active') : price,
                    style: GameText.label(14,
                        color: onBuy == null
                            ? GameColors.textMuted
                            : GameColors.ink)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final (icon, text) in perks)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: GameColors.purple),
                  const SizedBox(width: 10),
                  Expanded(child: Text(text, style: GameText.label(13.5))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens the shop on top of the current screen.
void openShop(BuildContext context) {
  unawaited(Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const IAPScreen())));
}
