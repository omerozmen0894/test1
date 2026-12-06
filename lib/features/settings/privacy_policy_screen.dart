import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';

/// The privacy policy inside the app (App Store guideline 5.1.1 asks for it).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const _tr = [
    (
      'Toplanan veriler',
      'E-posta ile girişte e-posta adresin; oyuncu adın; ilerlemeni ayrı tutan kullanıcı kimliği; bölüm, yıldız, seri, jeton ve sıralama verileri; çok oyunculu düellolarda oda bilgileri. Misafir ve yerel oyunda e-posta istenmez.',
    ),
    (
      'Kullanım amacı',
      'Hesap ve giriş, ilerlemenin kaydı, günlük bulmaca ve seriler, sıralamalar, düellolar, güvenlik ve hata ayıklama.',
    ),
    (
      'Reklamlar (Google AdMob)',
      'Oyun ücretsiz kalsın diye isteğe bağlı ödüllü reklamlar ve bölüm aralarında sınırlı sayıda geçiş reklamı gösterilir. Google; reklam kimliği, cihaz ve uygulama bilgileri, IP adresinden çıkarılan yaklaşık konum ve reklam etkileşimleri gibi verileri reklamları göstermek, ölçmek ve izin verdiysen kişiselleştirmek için işleyebilir. Avrupa\'daki kullanıcılardan Google\'ın formuyla, Türkiye\'deki kullanıcılardan uygulamada izin alınır; tercihini Ayarlar > Gizlilik bölümünden değiştirebilirsin. iOS\'ta takip izni vermezsen kişiselleştirilmemiş reklam görürsün. Reklamlar aile dostu içerikle sınırlıdır. Ayrıntı: policies.google.com/technologies/partner-sites',
    ),
    (
      'Satın almalar',
      'Ödemeler tamamen App Store veya Google Play tarafından işlenir; kart bilgilerin bize gelmez. Satın aldıkların bu cihazda tutulur ve "Satın alımları geri yükle" ile geri gelir.',
    ),
    (
      'Paylaşım',
      'Kişisel veriler satılmaz. Yalnızca gereken hizmet sağlayıcılarla (Google Firebase, Google AdMob, Apple ve Google ödeme sistemleri) bu amaçlarla paylaşılır.',
    ),
    (
      'KVKK (Türkiye)',
      'Kişisel verilerin 6698 sayılı KVKK kapsamında yukarıdaki amaçlarla işlenir. Hukuki sebepler: hizmetin sunulması (sözleşme), meşru menfaat (güvenlik, hata ayıklama, kişiselleştirilmemiş reklam) ve kişiselleştirilmiş reklam için açık rızan. Veriler, hizmet sağlayıcıların (Google, Apple) yurt dışındaki sunucularına aktarılır. Kişiselleştirilmiş reklam iznini Android\'de Ayarlar > Gizlilik, iOS\'ta telefonun Ayarlar > Gizlilik ve Güvenlik > Takip bölümünden geri alabilirsin. KVKK 11. maddedeki haklarını (bilgi isteme, düzeltme, silme, itiraz ve diğerleri) kullanmak için mağaza sayfasındaki destek e-postasına yazabilirsin; başvurular en geç 30 gün içinde ücretsiz yanıtlanır. Aydınlatma metninin tamamı: omerozmen0894.github.io/kvkk.html',
    ),
    ('Çocuklar', 'Wrap Maze 13 yaşından küçük çocuklara yönelik değildir.'),
    (
      'Silme ve iletişim',
      'Hesabını Ayarlar > Hesabı sil ile kalıcı olarak silebilirsin. Sorular için mağaza sayfasındaki destek e-postasına yazabilirsin.',
    ),
  ];

  static const _en = [
    (
      'Data we process',
      'Your email address when you sign in with email; your player name; a user ID that keeps your progress separate; levels, stars, streaks, coins and leaderboard data; room details in multiplayer duels. Guest and local play need no email.',
    ),
    (
      'Why',
      'Accounts and sign-in, saving progress, the daily puzzle and streaks, leaderboards, duels, security and debugging.',
    ),
    (
      'Ads (Google AdMob)',
      'To keep the game free it shows optional rewarded ads and a limited number of interstitial ads between levels. Google may process the advertising ID, device and app information, approximate location from the IP address and ad interactions to serve, measure and, with your permission, personalise ads. Users in Europe are asked with Google\'s form and users in Türkiye in the app; change it any time under Settings > Privacy. On iOS, if you do not allow tracking you get non-personalised ads. Ads are limited to family-friendly content. Details: policies.google.com/technologies/partner-sites',
    ),
    (
      'Purchases',
      'Payments are handled entirely by the App Store or Google Play; we never see card details. Purchases are kept on this device and come back with "Restore purchases".',
    ),
    (
      'Sharing',
      'Personal data is not sold. It is shared only with the service providers the app needs (Google Firebase, Google AdMob, Apple and Google payment systems) for these purposes.',
    ),
    (
      'Türkiye (KVKK)',
      'Personal data is processed under Law No. 6698 (KVKK) for the purposes above. Legal grounds: providing the service (contract), legitimate interest (security, debugging, non-personalised ads) and, for personalised ads, your explicit consent. Data is transferred to the service providers\' (Google, Apple) servers abroad. Withdraw consent for personalised ads under Settings > Privacy on Android, or in the phone\'s Settings > Privacy & Security > Tracking on iOS. To use your rights under Article 11 (information, correction, deletion, objection and more), write to the support email on the store page; requests are answered free of charge within 30 days. Full notice: omerozmen0894.github.io/kvkk.html',
    ),
    ('Children', 'Wrap Maze is not directed to children under 13.'),
    (
      'Deletion and contact',
      'Delete your account for good under Settings > Delete account. For questions, write to the support email on the store page.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tr = context.l10n.isTr;
    final sections = tr ? _tr : _en;
    return GameScaffold(
      title: tr ? 'GİZLİLİK' : 'PRIVACY',
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                16, 6, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              Text(
                tr
                    ? 'Wrap Maze gizlilik politikası · 6 Aralık 2026'
                    : 'Wrap Maze privacy policy · December 6, 2026',
                style: GameText.body(12.5, color: GameColors.textMuted),
              ),
              const SizedBox(height: 12),
              for (final (title, body) in sections)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GamePanel(
                    padding: const EdgeInsets.all(14),
                    radius: 18,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: GameText.title(16)),
                        const SizedBox(height: 6),
                        Text(body, style: GameText.body(13.5)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
