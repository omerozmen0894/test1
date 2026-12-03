import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _languagePrefsKey = 'wrapMaze.languageCode.v1';
const _offlineModePrefsKey = 'wrapMaze.offlineMode.v1';

final languageCodeProvider =
    StateNotifierProvider<LanguageCodeNotifier, String?>(
  (ref) => LanguageCodeNotifier()..load(),
);

final offlineModeProvider = StateNotifierProvider<OfflineModeNotifier, bool>(
  (ref) => OfflineModeNotifier()..load(),
);

class LanguageCodeNotifier extends StateNotifier<String?> {
  LanguageCodeNotifier() : super(null);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_languagePrefsKey);
    if (code == 'tr' || code == 'en') state = code;
  }

  Future<void> setLanguage(String? code) async {
    final prefs = await SharedPreferences.getInstance();
    if (code == null || code == 'system') {
      await prefs.remove(_languagePrefsKey);
      state = null;
      return;
    }
    await prefs.setString(_languagePrefsKey, code);
    state = code;
  }
}

class OfflineModeNotifier extends StateNotifier<bool> {
  OfflineModeNotifier() : super(false);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_offlineModePrefsKey) ?? false;
  }

  Future<void> setOfflineMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_offlineModePrefsKey, value);
    state = value;
  }
}

class AppLocalizations {
  final Locale locale;

  const AppLocalizations(this.locale);

  static const supportedLocales = [Locale('tr'), Locale('en')];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('tr'));
  }

  bool get isTr => locale.languageCode == 'tr';

  String t(String key) {
    return (_values[locale.languageCode] ?? _values['tr']!)[key] ??
        _values['tr']![key] ??
        key;
  }

  String level(int level) => isTr ? 'Bölüm $level' : 'Level $level';
  String endlessLevel(int level) => isTr ? 'Sonsuz $level' : 'Endless $level';
  String moves(int moves) => isTr ? '$moves hamle' : '$moves moves';
  String reward(int reward, int coins) => isTr
      ? '+$reward jeton  \u00B7  Toplam $coins'
      : '+$reward coins  \u00B7  Total $coins';
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['tr', 'en'].contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) async {
    final code = isSupported(locale) ? locale.languageCode : 'tr';
    return AppLocalizations(Locale(code));
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) {
    return false;
  }
}

const _values = {
  'tr': {
    'app_title': 'Wrap Maze',
    'tagline': 'Sarmala · çöz · yarış',
    'sign_in_pitch': 'Gerçek oyuncularla yarışmak için giriş yap.',
    'player_name': 'Oyuncu adı',
    'email': 'E-posta',
    'password': 'Şifre',
    'sign_in': 'Giriş yap',
    'register': 'Kayıt ol',
    'forgot_password': 'Şifremi unuttum',
    'have_account': 'Zaten hesabım var',
    'new_account': 'Yeni hesap oluştur',
    'guest': 'Misafir olarak gir',
    'offline_play': 'İnternetsiz oyna',
    'offline_note': 'Bölümler ve ilerlemen bu cihazda kaydedilir.',
    'settings': 'Ayarlar',
    'logout': 'Çıkış yap',
    'sound': 'Ses',
    'haptics': 'Titreşim',
    'theme': 'Tema',
    'language': 'Dil',
    'system_language': 'Sistem dili',
    'turkish': 'Türkçe',
    'english': 'English',
    'home_endless': 'Sonsuz',
    'home_multiplayer': 'Düello',
    'home_daily': 'Günlük',
    'home_streak': 'Seri',
    'home_leaderboard': 'Sıralama',
    'home_local': 'Yerel',
    'home_editor': 'Editör',
    'daily_quests': 'Günlük görevler',
    'levels': 'Bölümler',
    'continue_level': 'Kaldığın yerden devam et',
    'all_levels_done': 'Tüm bölümler tamamlandı',
    'replay_final_level': 'Son bölümü tekrar oyna',
    'completed': 'Tamamlanan',
    'total': 'Toplam',
    'rate': 'Oran',
    'series': 'Seri',
    'moves_label': 'Hamle',
    'progress_label': 'İlerleme',
    'hint': 'İpucu',
    'undo': 'Geri al',
    'rewind': 'Geri',
    'freeze': 'Dondur',
    'cleanse': 'Temizle',
    'restart': 'Baştan',
    'how_to_play': 'Nasıl oynanır?',
    'tutorial_paint_title': 'Tüm kareleri boya',
    'tutorial_paint_text':
        'Parmağını sürükleyerek çizgini açık karelerin hepsinden geçir. Aynı kareye iki kez basma.',
    'tutorial_target_title': 'Yıldız hedef en son',
    'tutorial_target_text':
        'Hedefe erken giremezsin. Önce bütün tahtayı boya, son adımda hedefe ulaş.',
    'tutorial_controls_title': 'Sürükle, kaydır ya da yön tuşları',
    'tutorial_controls_text':
        'Karakterden çizgi çek, ekranda kaydır veya alttaki yön tuşlarını kullan. Boyalı bir kareye dokunursan çizgi oraya kadar geri sarılır.',
    'tutorial_hint_title': 'Takılırsan ipucu al',
    'tutorial_hint_text':
        'İpucu sıradaki kareleri numaralarla gösterir. İleride anahtar, bomba, tuzak, hayalet ve portallar seni bekliyor!',
    'menu': 'Menü',
    'next_level': 'Sonraki bölüm',
    'level_done': 'Bölüm tamamlandı',
    'start': 'Başla',
    'skip': 'Geç',
    'perfect_route': 'Kusursuz Rota',
    'fill_all': 'Tüm kareleri boya',
    'key_exit': 'Anahtarları topla, kilidi aç',
    'crystals': 'Kristalleri sırayla topla',
    'avoid_traps': 'Tuzaklara basmadan bitir',
    'boss': 'Boss: Hayalet Kral\'dan kaç',
    'local_player': 'Yerel oyuncu',
    'no_email': 'E-posta yok',
    'guest_account': 'Misafir hesap',
    'play': 'OYNA',
    'resume': 'Devam et',
    'paused': 'Duraklatıldı',
    'home': 'Ana sayfa',
    'retry': 'Tekrar dene',
    'got_it': 'Anladım!',
    'tap_to_start': 'Başlamak için dokun',
    'new_mechanic': 'YENİ!',
    'goal': 'Hedef',
    'time_up': 'Süre doldu!',
    'out_of_moves': 'Hamlen bitti!',
    'extra_time': '+15 saniye',
    'extra_moves': '+5 hamle',
    'not_enough_coins': 'Yeterli jetonun yok',
    'great': 'Harika!',
    'awesome': 'Muhteşem!',
    'perfect': 'Kusursuz!',
    'done': 'Tamamlandı!',
    'best_combo': 'En iyi kombo',
    'time': 'Süre',
    'coins': 'Jeton',
    'stage_clear': 'Aşama geçildi!',
    'next_stage': 'Sonraki aşama',
    'daily_done': 'Günlük bulmaca çözüldü!',
    'daily_bonus': 'Günlük bonus',
    'replay_reward': 'Tekrar oynama ödülü',
    'quest_bonus': 'Görev bonusu',
    'weekly_bonus': 'Haftalık etkinlik',
    'new_badge': 'Yeni rozet',
    'world': 'Dünya',
    'locked': 'Kilitli',
    'tiles': 'kare',
    'level_short': 'Bölüm',
    'endless_short': 'Aşama',
    'daily_title': 'Günlük Bulmaca',
    'custom_title': 'Özel Bölüm',
    'toast_key': 'ANAHTAR!',
    'toast_gates_open': 'KİLİT AÇILDI!',
    'toast_crystal': 'KRİSTAL',
    'toast_shield': 'KALKAN +1',
    'toast_time': '+6 SN',
    'toast_blast': 'BOOM!',
    'toast_trap': 'TUZAK!',
    'toast_trap_shield': 'KALKAN KORUDU',
    'toast_dodged': 'KIL PAYI!',
    'toast_caught': 'YAKALANDIN!',
    'toast_ghost_shield': 'KALKAN KORUDU',
    'toast_portal': 'IŞINLANDIN!',
    'toast_combo': 'KOMBO',
    'toast_freeze': 'ZAMAN DONDU',
    'toast_cleanse': 'TUZAKLAR TEMİZ',
    'toast_time_shield': 'KALKAN: +10 SN',
    'toast_hint_back': 'BURADAN DEVAM',
    'toast_no_hint': 'Bu tahtada ipucu bulunamadı',
    'tip_locked': 'Önce anahtarları topla!',
    'tip_target_last': 'Hedef en son! Önce tüm kareleri boya.',
    'tip_rubble': 'Kayaları bomba patlatır. Önce bombaya bas!',
    'tip_crystal_order': 'Kristalleri numara sırasıyla topla.',
    'tip_one_way': 'Ok yönünde ilerlemelisin.',
    'tip_painted': 'Bu kare zaten boyalı. Dokunursan oraya geri dönersin.',
    'tip_time_warning': 'Son 10 saniye!',
    'tip_moves_warning': 'Az hamle kaldı!',
    'tip_start': 'Karakterden parmağını sürükle ve tüm kareleri boya!',
    'mech_keys': 'Anahtar & Kilit',
    'mech_keys_text': 'Altın anahtarları topla. Kilitli kapılar ve hedef, tüm anahtarlar alınınca açılır.',
    'mech_bombs': 'Bomba',
    'mech_bombs_text': 'Kayalar yolu kapatır. Bombaya basınca patlar ve kayaları temizler.',
    'mech_timer': 'Zamana Karşı',
    'mech_timer_text': 'Süre bitmeden tahtayı doldur. Yeşil saatler ve kristaller ek süre verir.',
    'mech_traps': 'Diken Tuzakları',
    'mech_traps_text': 'Dikenler inip kalkar. Dikenler aşağıdayken geç; yukarıdayken basarsan geri itilirsin.',
    'mech_ghost': 'Hayalet',
    'mech_ghost_text': 'Hayalet seni kovalar. Yakalanırsan çizgin 3 kare kısalır. Kalkanlar seni korur!',
    'mech_crystals': 'Kristaller',
    'mech_crystals_text': 'Numaralı kristalleri 1, 2, 3 sırasıyla topla.',
    'mech_moveLimit': 'Hamle Sınırı',
    'mech_moveLimit_text': 'Sınırlı hamlen var. Gereksiz geri dönüşler hamle harcar.',
    'mech_oneWay': 'Tek Yön',
    'mech_oneWay_text': 'Oklu karelerden sadece ok yönünde çıkabilirsin.',
    'mech_portal': 'Portal',
    'mech_portal_text': 'Bir portala girince ikizine ışınlanırsın. Çıkış bazen hemen yanında olur!',
    'mech_boss': 'Boss Bölümü',
    'mech_boss_text': 'Hızlı hayalet, kısa süre. Kalkanlarını akıllıca kullan!',
    'cancel': 'İptal',
    'ok': 'Tamam',
    'delete': 'Sil',
    'edit': 'Düzenle',
    'editor_default_name': 'Benim Labirentim',
    'editor_wall': 'Duvar',
    'editor_start': 'Başlangıç',
    'editor_target': 'Hedef',
    'editor_erase': 'Silgi',
    'editor_test': 'Test Et',
    'editor_save': 'Kaydet',
    'editor_publish': 'Yayınla',
    'editor_saved': 'Kaydedildi! Labirentlerim listesinde.',
    'editor_published': 'Yayınlandı! 🌍',
    'editor_publish_failed': 'Yayınlanamadı. İnternet bağlantını kontrol et.',
    'editor_publish_login': 'Yayınlamak için hesabınla giriş yapmalısın.',
    'editor_checking': 'Kontrol ediliyor…',
    'editor_ok': 'Çözülebilir! {n} kare',
    'editor_no_route': 'Çözüm yok: her kareden bir kez geçip hedefte biten yol bulunamadı.',
    'editor_unreachable': 'Bazı karelere ulaşılamıyor.',
    'editor_parity': 'Bu başlangıç ve hedefle tüm kareler gezilemez. Hedefi bir kare kaydır.',
    'editor_dead_end': 'Çıkmaz kare var: tek komşulu kare yalnızca başlangıç ya da hedef olabilir.',
    'editor_too_small': 'En az 4 açık kare gerekli.',
    'editor_unknown': 'Çok karmaşık, doğrulanamadı. Birkaç duvar ekle.',
    'editor_my_mazes': 'Labirentlerim',
    'editor_empty_list': 'Henüz kayıtlı labirent yok. Bir tane yap ve kaydet!',
    'editor_clear': 'Temizle',
    'editor_rename': 'Labirent adı',
    'editor_name_hint': 'Bir ad yaz…',
    'editor_solution': 'Çözüm',
    'editor_help': 'Karelere dokun ya da parmağını sürükle. Başlangıç ve hedefi araçlarla taşı.',
    'editor_published_badge': 'Yayında',
  },
  'en': {
    'app_title': 'Wrap Maze',
    'tagline': 'wrap · solve · race',
    'sign_in_pitch': 'Sign in to race with real players.',
    'player_name': 'Player name',
    'email': 'Email',
    'password': 'Password',
    'sign_in': 'Sign in',
    'register': 'Create account',
    'forgot_password': 'Forgot password',
    'have_account': 'I already have an account',
    'new_account': 'Create a new account',
    'guest': 'Continue as guest',
    'offline_play': 'Play offline',
    'offline_note': 'Levels and progress are saved on this device.',
    'settings': 'Settings',
    'logout': 'Sign out',
    'sound': 'Sound',
    'haptics': 'Haptics',
    'theme': 'Theme',
    'language': 'Language',
    'system_language': 'System language',
    'turkish': 'Turkish',
    'english': 'English',
    'home_endless': 'Endless',
    'home_multiplayer': 'Duel',
    'home_daily': 'Daily',
    'home_streak': 'Streak',
    'home_leaderboard': 'Ranking',
    'home_local': 'Local',
    'home_editor': 'Editor',
    'daily_quests': 'Daily quests',
    'levels': 'Levels',
    'continue_level': 'Continue where you left off',
    'all_levels_done': 'All levels complete',
    'replay_final_level': 'Replay the final level',
    'completed': 'Completed',
    'total': 'Total',
    'rate': 'Rate',
    'series': 'Streak',
    'moves_label': 'Moves',
    'progress_label': 'Progress',
    'hint': 'Hint',
    'undo': 'Undo',
    'rewind': 'Undo',
    'freeze': 'Freeze',
    'cleanse': 'Clean',
    'restart': 'Restart',
    'how_to_play': 'How to play',
    'tutorial_paint_title': 'Paint every tile',
    'tutorial_paint_text':
        'Drag your finger to draw a line through every open tile. Never visit a tile twice.',
    'tutorial_target_title': 'The star target comes last',
    'tutorial_target_text':
        'You cannot enter the target early. Paint the whole board first, then finish on the target.',
    'tutorial_controls_title': 'Drag, swipe or use the buttons',
    'tutorial_controls_text':
        'Draw from the character, swipe anywhere or use the direction pad. Tap a painted tile to rewind the line to it.',
    'tutorial_hint_title': 'Use a hint if stuck',
    'tutorial_hint_text':
        'A hint numbers the next tiles to take. Keys, bombs, traps, ghosts and portals are waiting in later levels!',
    'menu': 'Menu',
    'next_level': 'Next level',
    'level_done': 'Level complete',
    'start': 'Start',
    'skip': 'Skip',
    'perfect_route': 'Perfect Route',
    'fill_all': 'Paint every tile',
    'key_exit': 'Collect the keys to open the lock',
    'crystals': 'Collect crystals in order',
    'avoid_traps': 'Finish without touching spikes',
    'boss': 'Boss: escape the Ghost King',
    'local_player': 'Local player',
    'no_email': 'No email',
    'guest_account': 'Guest account',
    'play': 'PLAY',
    'resume': 'Resume',
    'paused': 'Paused',
    'home': 'Home',
    'retry': 'Try again',
    'got_it': 'Got it!',
    'tap_to_start': 'Tap to start',
    'new_mechanic': 'NEW!',
    'goal': 'Goal',
    'time_up': "Time's up!",
    'out_of_moves': 'Out of moves!',
    'extra_time': '+15 seconds',
    'extra_moves': '+5 moves',
    'not_enough_coins': 'Not enough coins',
    'great': 'Great!',
    'awesome': 'Awesome!',
    'perfect': 'Perfect!',
    'done': 'Complete!',
    'best_combo': 'Best combo',
    'time': 'Time',
    'coins': 'Coins',
    'stage_clear': 'Stage clear!',
    'next_stage': 'Next stage',
    'daily_done': 'Daily puzzle solved!',
    'daily_bonus': 'Daily bonus',
    'replay_reward': 'Replay reward',
    'quest_bonus': 'Quest bonus',
    'weekly_bonus': 'Weekly event',
    'new_badge': 'New badge',
    'world': 'World',
    'locked': 'Locked',
    'tiles': 'tiles',
    'level_short': 'Level',
    'endless_short': 'Stage',
    'daily_title': 'Daily Puzzle',
    'custom_title': 'Custom Level',
    'toast_key': 'KEY!',
    'toast_gates_open': 'UNLOCKED!',
    'toast_crystal': 'CRYSTAL',
    'toast_shield': 'SHIELD +1',
    'toast_time': '+6 SEC',
    'toast_blast': 'BOOM!',
    'toast_trap': 'SPIKES!',
    'toast_trap_shield': 'SHIELD SAVED YOU',
    'toast_dodged': 'CLOSE CALL!',
    'toast_caught': 'CAUGHT!',
    'toast_ghost_shield': 'SHIELD SAVED YOU',
    'toast_portal': 'TELEPORT!',
    'toast_combo': 'COMBO',
    'toast_freeze': 'TIME FROZEN',
    'toast_cleanse': 'SPIKES CLEARED',
    'toast_time_shield': 'SHIELD: +10 SEC',
    'toast_hint_back': 'CONTINUE HERE',
    'toast_no_hint': 'No hint found for this board',
    'tip_locked': 'Collect the keys first!',
    'tip_target_last': 'Target comes last! Paint every tile first.',
    'tip_rubble': 'Rocks are cleared by a bomb. Step on the bomb first!',
    'tip_crystal_order': 'Collect crystals in number order.',
    'tip_one_way': 'Leave this tile in the arrow direction.',
    'tip_painted': 'Already painted. Tap it to rewind the line there.',
    'tip_time_warning': 'Last 10 seconds!',
    'tip_moves_warning': 'Few moves left!',
    'tip_start': 'Drag from the character and paint every tile!',
    'mech_keys': 'Keys & Locks',
    'mech_keys_text': 'Collect the golden keys. Locked gates and the target open once every key is taken.',
    'mech_bombs': 'Bombs',
    'mech_bombs_text': 'Rocks block the way. Step on the bomb to blow them up.',
    'mech_timer': 'Beat the Clock',
    'mech_timer_text': 'Fill the board before time runs out. Green clocks and crystals add time.',
    'mech_traps': 'Spike Traps',
    'mech_traps_text': 'Spikes go up and down. Cross while they are down, or you get pushed back.',
    'mech_ghost': 'Ghost',
    'mech_ghost_text': 'A ghost chases you. Getting caught shortens your line by 3 tiles. Shields protect you!',
    'mech_crystals': 'Crystals',
    'mech_crystals_text': 'Collect the numbered crystals in order: 1, 2, 3.',
    'mech_moveLimit': 'Move Limit',
    'mech_moveLimit_text': 'Moves are limited. Unneeded detours cost moves.',
    'mech_oneWay': 'One-Way',
    'mech_oneWay_text': 'You can only leave arrow tiles in the arrow direction.',
    'mech_portal': 'Portals',
    'mech_portal_text': 'Step into a portal to jump to its twin. The exit may be right next to you!',
    'mech_boss': 'Boss Level',
    'mech_boss_text': 'A fast ghost and a short clock. Use your shields wisely!',
    'cancel': 'Cancel',
    'ok': 'OK',
    'delete': 'Delete',
    'edit': 'Edit',
    'editor_default_name': 'My Maze',
    'editor_wall': 'Wall',
    'editor_start': 'Start',
    'editor_target': 'Target',
    'editor_erase': 'Eraser',
    'editor_test': 'Test',
    'editor_save': 'Save',
    'editor_publish': 'Publish',
    'editor_saved': 'Saved! Find it in My mazes.',
    'editor_published': 'Published! 🌍',
    'editor_publish_failed': 'Could not publish. Check your connection.',
    'editor_publish_login': 'Sign in with your account to publish.',
    'editor_checking': 'Checking…',
    'editor_ok': 'Solvable! {n} tiles',
    'editor_no_route': 'No solution: no route visits every tile once and ends on the target.',
    'editor_unreachable': 'Some tiles cannot be reached.',
    'editor_parity': 'With this start and target not every tile can be visited. Move the target by one tile.',
    'editor_dead_end': 'Dead end: a tile with one neighbour can only be the start or the target.',
    'editor_too_small': 'At least 4 open tiles are needed.',
    'editor_unknown': 'Too complex to verify. Add a few walls.',
    'editor_my_mazes': 'My mazes',
    'editor_empty_list': 'No saved mazes yet. Build one and save it!',
    'editor_clear': 'Clear',
    'editor_rename': 'Maze name',
    'editor_name_hint': 'Type a name…',
    'editor_solution': 'Solution',
    'editor_help': 'Tap tiles or drag your finger. Move the start and target with the tools.',
    'editor_published_badge': 'Live',
  },
};

extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
