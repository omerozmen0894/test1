// lib/main.dart
import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/database/progress_model.dart';
import 'core/localization/app_localizations.dart';
import 'core/providers/firebase_status_provider.dart';
import 'core/providers/isar_provider.dart';
import 'core/providers/settings_provider.dart';
import 'core/services/ad_service.dart';
import 'core/services/auth_service.dart';
import 'core/services/iap_service.dart';
import 'core/services/play_games_service.dart';
import 'core/services/sound_service.dart';
import 'core/services/wallet_service.dart';
import 'core/ui/game_theme.dart';
import 'core/ui/game_widgets.dart';
import 'firebase_options.dart';
import 'features/auth/auth_screen.dart';
import 'features/settings/kvkk_consent_dialog.dart';

var _appStarted = false;

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setSystemUIOverlayStyle(gameOverlayStyle);

    Isar? isar;
    if (defaultTargetPlatform != TargetPlatform.iOS && !kIsWeb) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        isar = await _openStore(dir.path);
      } catch (error) {
        debugPrint('Local database unavailable: $error');
      }
    }

    var firebaseReady = false;
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      firebaseReady = true;
      if (!kIsWeb) FirebaseDatabase.instance.setPersistenceEnabled(true);
    } catch (_) {
      // Desktop/debug builds can run without Firebase configuration.
    }

    _startApp(isar: isar, firebaseReady: firebaseReady);
  }, (error, stack) {
    // Never restart the whole app because some background task failed; that
    // used to throw players back to the home screen. Only start a safe-mode
    // app if the error happened before the app was running at all.
    debugPrint('Uncaught error: $error\n$stack');
    if (!_appStarted) {
      WidgetsFlutterBinding.ensureInitialized();
      _startApp(isar: null, firebaseReady: false);
    }
  });
}

void _startApp({required Isar? isar, required bool firebaseReady}) {
  _appStarted = true;
  runApp(ProviderScope(
    overrides: [
      isarProvider.overrideWithValue(isar),
      firebaseReadyProvider.overrideWithValue(firebaseReady),
    ],
    child: const _App(),
  ));
}

Future<Isar?> _openStore(String directory) async {
  final schemas = [
    LevelProgressSchema,
    DailyRecordSchema,
    StreakRecordSchema,
    CustomLevelSchema,
    AppSettingsSchema,
    OfflineScoreSchema,
  ];
  for (final name in ['wrap_maze_store_v3', 'wrap_maze_store_recovery_v1']) {
    try {
      return await Isar.open(
        schemas,
        directory: directory,
        name: name,
      );
    } catch (_) {}
  }
  return null;
}

class _App extends ConsumerStatefulWidget {
  const _App();
  @override
  ConsumerState<_App> createState() => _AppState();
}

class _AppState extends ConsumerState<_App> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _postInit());
  }

  Future<void> _postInit() async {
    unawaited(ref.read(soundServiceProvider).preload());
    try {
      await ref.read(playGamesProvider).signIn();
    } catch (_) {}
    // Purchases first: they decide whether interstitials may load.
    try {
      await WmEntitlements.instance.load();
      IAPService.instance.attach(_grantPurchase);
      await ref.read(iapServiceProvider).initialize();
    } catch (_) {}
    unawaited(_migrateHintPerk());
    try {
      await ref.read(adServiceProvider).initialize(askKvkk: _askKvkk);
    } catch (_) {}
  }

  /// The KVKK question about personalised ads (players in Türkiye).
  Future<bool?> _askKvkk() async {
    final context = _navigatorKey.currentContext;
    if (context == null || !context.mounted) return null;
    return showKvkkConsentDialog(context);
  }

  /// Puts a store purchase into the current player's game.
  Future<void> _grantPurchase(String id, bool firstTime) async {
    final uid = ref.read(currentUidProvider);
    final coins = ProductIds.coinsFor(id);
    if (coins > 0) {
      await ref.read(walletServiceProvider).add(uid, coins);
      ref.invalidate(coinBalanceProvider);
    }
    final hints = ProductIds.hintsFor(id);
    if (hints > 0) await ref.read(settingsProvider.notifier).addHints(hints);
    if (id == ProductIds.premiumBundle) {
      // Premium includes the premium themes.
      await ref.read(settingsProvider.notifier).setPremiumUnlocked(true);
    }
  }

  /// Unlimited hints used to come with the 250-coin theme pack; they are
  /// now part of Premium. Players who had the theme pack get a one-time
  /// gift of hints instead.
  Future<void> _migrateHintPerk() async {
    try {
      final uid = ref.read(currentUidProvider);
      final settings = await ref.read(settingsProvider.future);
      final prefs = await SharedPreferences.getInstance();
      final key = 'wm_hint_perk_migrated_$uid';
      if (prefs.getBool(key) == true) return;
      await prefs.setBool(key, true);
      if (settings.premiumUnlocked && !WmEntitlements.instance.premium) {
        await ref.read(settingsProvider.notifier).addHints(15);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final languageCode = ref.watch(languageCodeProvider);
    // Keep the haptics switch from the settings in sync with the UI kit.
    final haptics =
        ref.watch(settingsProvider).valueOrNull?.hapticsEnabled ?? true;
    GameHaptics.enabled = haptics;
    final theme = buildGameTheme();
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Wrap Maze',
      debugShowCheckedModeBanner: false,
      locale: languageCode == null ? null : Locale(languageCode),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      themeMode: ThemeMode.dark,
      theme: theme,
      darkTheme: theme,
      home: const AuthGate(),
    );
  }
}
