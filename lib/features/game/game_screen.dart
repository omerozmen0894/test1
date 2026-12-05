// lib/features/game/game_screen.dart
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/game_constants.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/maze_model.dart';
import '../../core/models/theme_model.dart';
import '../../core/models/streak_model.dart';
import '../../core/providers/firebase_status_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/ad_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/daily_quest_service.dart';
import '../../core/services/iap_service.dart';
import '../../core/services/leaderboard_service.dart';
import '../../core/services/offline_leaderboard_service.dart';
import '../../core/services/progress_service.dart';
import '../../core/services/sound_service.dart';
import '../../core/services/streak_service.dart';
import '../../core/services/wallet_service.dart';
import '../../core/services/weekly_event_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import 'game_board.dart';
import 'game_provider.dart';
import 'game_session.dart';
import 'how_to_play.dart';
import 'level_setup.dart';

const _extraCost = 30;
const _hintCost = 25;

class GameScreen extends ConsumerStatefulWidget {
  final int level;
  final MazeConfig? maze;
  final bool endless;

  const GameScreen({
    super.key,
    required this.level,
    this.maze,
    this.endless = false,
  });

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

enum _Layer { none, intro, pause, win, fail }

class _Toast {
  final int id;
  final String text;
  final Color color;
  const _Toast(this.id, this.text, this.color);
}

class _WinData {
  final int stars;
  final int moves;
  final int seconds;
  final int bestCombo;
  final bool perfect;
  final int levelCoins;
  final int dailyBonus;
  final int questCoins;
  final int weeklyCoins;
  final bool replay;
  final List<BadgeInfo> badges;
  final int streak;

  const _WinData({
    required this.stars,
    required this.moves,
    required this.seconds,
    required this.bestCombo,
    required this.perfect,
    required this.levelCoins,
    required this.dailyBonus,
    required this.questCoins,
    required this.weeklyCoins,
    required this.replay,
    required this.badges,
    required this.streak,
  });

  int get total => levelCoins + dailyBonus + questCoins + weeklyCoins;
}

class _GameScreenState extends ConsumerState<GameScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _tutorialKey = 'wrap_maze_tutorial_seen_v4';

  late GameMode _mode;
  late int _level;
  late final int _runSeed;
  late LevelSetup _setup;
  late GameSession _session;
  late final Ticker _ticker;
  final _clock = ValueNotifier<double>(0);
  final _fx = BoardEffects();
  Duration _lastTick = Duration.zero;
  double _now = 0;
  _Layer _layer = _Layer.intro;
  int _coins = 0;
  int _toastId = 0;
  _Toast? _toast;
  Timer? _toastTimer;
  String? _tip;
  Timer? _tipTimer;
  _WinData? _win;
  int _shownSecond = -1;
  int _shownGhostKey = 0;
  bool _celebrate = false;
  // A sheet is open over the board: the clock waits.
  bool _modalOpen = false;
  bool _advancing = false;
  Timer? _introTimer;
  bool _showPad = false;

  static const _padKey = 'wrap_maze_dpad_v1';

  AppLocalizations get _l10n => context.l10n;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final maze = widget.maze;
    _mode = widget.endless
        ? GameMode.endless
        : maze == null
            ? GameMode.campaign
            : maze.isDaily
                ? GameMode.daily
                : GameMode.custom;
    _level = widget.level;
    _runSeed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
    _setup = _buildSetup();
    _session = GameSession(_setup);
    _ticker = createTicker(_onTick)..start();
    _loadCoins();
    _loadPadPreference();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startIntro());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _toastTimer?.cancel();
    _tipTimer?.cancel();
    _introTimer?.cancel();
    _clock.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        _layer == _Layer.none &&
        _session.isPlaying) {
      setState(() => _layer = _Layer.pause);
    }
  }

  LevelSetup _buildSetup() {
    return switch (_mode) {
      GameMode.campaign => LevelSetup.forCampaign(_level),
      GameMode.daily => LevelSetup.forDaily(DateTime.now()),
      GameMode.endless => LevelSetup.forEndless(_level, _runSeed),
      GameMode.custom => LevelSetup.forCustom(widget.maze!),
    };
  }

  Future<void> _loadPadPreference() async {
    final prefs = await SharedPreferences.getInstance();
    final show = prefs.getBool(_padKey) ?? false;
    if (mounted && show != _showPad) setState(() => _showPad = show);
  }

  Future<void> _togglePad() async {
    setState(() => _showPad = !_showPad);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_padKey, _showPad);
  }

  Future<void> _loadCoins() async {
    final uid = ref.read(currentUidProvider);
    final coins = await ref.read(walletServiceProvider).balance(uid);
    if (mounted) setState(() => _coins = coins);
  }

  // ------------------------------------------------------------------ flow
  Future<void> _startIntro() async {
    if (!mounted) return;
    if (_mode == GameMode.campaign && _level == 1) {
      final prefs = await SharedPreferences.getInstance();
      if (!(prefs.getBool(_tutorialKey) ?? false)) {
        await prefs.setBool(_tutorialKey, true);
        if (!mounted) return;
        await showHowToPlay(context);
        if (!mounted) return;
        _beginPlay();
        _showTip(_l10n.t('tip_start'), seconds: 5);
        return;
      }
    }
    setState(() => _layer = _Layer.intro);
    final needsRead = _setup.newMechanic != null || _setup.isBoss;
    if (!needsRead) {
      _introTimer?.cancel();
      _introTimer = Timer(const Duration(milliseconds: 1700), () {
        if (mounted && _layer == _Layer.intro) _beginPlay();
      });
    }
  }

  void _beginPlay() {
    _introTimer?.cancel();
    setState(() => _layer = _Layer.none);
    if (_mode == GameMode.campaign && _level == 1 && _session.moves == 0) {
      _showTip(_l10n.t('tip_start'), seconds: 5);
    }
  }

  void _restart({bool intro = false}) {
    _fx.clear();
    setState(() {
      _session = GameSession(_setup);
      _win = null;
      _celebrate = false;
      _toast = null;
      _tip = null;
      _layer = intro ? _Layer.intro : _Layer.none;
    });
    if (intro) _startIntro();
  }

  Future<void> _goNext() async {
    if (_mode == GameMode.campaign && _level >= totalCampaignLevels) {
      Navigator.pop(context);
      return;
    }
    if (_advancing) return;
    _advancing = true;
    try {
      // The only place an interstitial may appear, under AdService's caps.
      await AdService.instance.maybeShowInterstitial(level: _level);
    } finally {
      _advancing = false;
    }
    if (!mounted) return;
    _level++;
    _setup = _buildSetup();
    _restart(intro: true);
  }

  // ------------------------------------------------------------------ tick
  void _onTick(Duration elapsed) {
    final dt =
        ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, 0.1).toDouble();
    _lastTick = elapsed;
    _now += dt;
    if (_layer == _Layer.none && _session.isPlaying && !_modalOpen) {
      final events = _session.tick(dt);
      if (events.isNotEmpty) _handleEvents(events);
      final left = _session.timeLeft;
      final second = left == null ? -1 : left.ceil();
      final ghostKey = _session.ghost?.hashCode ?? 0;
      if (second != _shownSecond || ghostKey != _shownGhostKey) {
        _shownSecond = second;
        _shownGhostKey = ghostKey;
        if (mounted) setState(() {});
      }
    }
    _fx.prune(_now);
    _clock.value = _now;
  }

  // ---------------------------------------------------------------- events
  void _sound(SoundCue cue) => unawaited(ref.read(soundServiceProvider).play(cue));

  /// The line plays a rising scale: the fuller the board, the higher the note.
  void _note() {
    final total = math.max(2, _session.total);
    final index = ((_session.painted - 1) / (total - 1) * (SoundService.noteCount - 1))
        .round();
    unawaited(ref.read(soundServiceProvider).playNote(index));
  }

  void _showToast(String text, Color color) {
    _toastTimer?.cancel();
    setState(() => _toast = _Toast(++_toastId, text, color));
    _toastTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  void _showTip(String text, {int seconds = 3}) {
    _tipTimer?.cancel();
    setState(() => _tip = text);
    _tipTimer = Timer(Duration(seconds: seconds), () {
      if (mounted) setState(() => _tip = null);
    });
  }

  Cell? _cellBefore(Cell cell) {
    final path = _session.path;
    final i = path.lastIndexOf(cell);
    return i > 0 ? path[i - 1] : null;
  }

  void _handleEvents(List<GameEvent> events) {
    if (!mounted) return;
    final l10n = _l10n;
    for (final e in events) {
      final cell = e.cell;
      switch (e.type) {
        case GameEventType.step:
          final from = cell == null ? null : _cellBefore(cell);
          if (from != null) _fx.moved(from, _now);
          _note();
          GameHaptics.selection();
          if (_tip != null && _mode == GameMode.campaign && _level == 1 &&
              _session.moves >= 3) {
            _tip = null;
          }
        case GameEventType.backtrack:
          if (cell != null) _fx.moved(cell, _now);
          _note();
          GameHaptics.selection();
        case GameEventType.rewind:
          _sound(SoundCue.tap);
          GameHaptics.light();
        case GameEventType.blocked:
          _sound(SoundCue.blocked);
          GameHaptics.light();
          _fx.shake(_now, strength: 3);
        case GameEventType.blockedPainted:
          _sound(SoundCue.blocked);
          GameHaptics.light();
          if (cell != null) _fx.flash(cell, _now);
          _showTip(l10n.t('tip_painted'));
        case GameEventType.blockedTargetLast:
          _blockedTip(cell, l10n.t('tip_target_last'));
        case GameEventType.blockedLocked:
          _blockedTip(cell, l10n.t('tip_locked'));
        case GameEventType.blockedRubble:
          _blockedTip(cell, l10n.t('tip_rubble'));
        case GameEventType.blockedCrystalOrder:
          _blockedTip(cell, l10n.t('tip_crystal_order'));
        case GameEventType.blockedOneWay:
          _blockedTip(cell, l10n.t('tip_one_way'));
        case GameEventType.key:
          _sound(SoundCue.key);
          GameHaptics.medium();
          if (cell != null) {
            _fx.burst(cell, GameColors.yellow, _now, stars: true, count: 14);
          }
          _showToast(
              '${l10n.t('toast_key')} ${e.value}/${_setup.keys.length}',
              GameColors.yellow);
        case GameEventType.gatesOpen:
          _sound(SoundCue.gate);
          for (final g in e.cells) {
            _fx.burst(g, GameColors.mint, _now, count: 10);
          }
          _fx.burst(_setup.maze.end, GameColors.yellow, _now, count: 12);
          _showToast(l10n.t('toast_gates_open'), GameColors.mint);
        case GameEventType.crystal:
          _sound(SoundCue.combo);
          GameHaptics.medium();
          if (cell != null) {
            _fx.burst(cell, GameColors.cyan, _now, stars: true, count: 16);
          }
          _showToast(
              '${l10n.t('toast_crystal')} ${e.value}/${_setup.crystals.length}',
              GameColors.cyan);
        case GameEventType.gem:
          _sound(SoundCue.coin);
          if (cell != null) _fx.burst(cell, GameColors.pink, _now, count: 9);
        case GameEventType.shield:
          _sound(SoundCue.gate);
          GameHaptics.medium();
          if (cell != null) _fx.burst(cell, GameColors.cyan, _now, count: 12);
          _showToast(l10n.t('toast_shield'), GameColors.cyan);
        case GameEventType.timeBonus:
          _sound(SoundCue.gate);
          GameHaptics.medium();
          if (cell != null) _fx.burst(cell, GameColors.mint, _now, count: 12);
          _showToast(l10n.t('toast_time'), GameColors.mint);
        case GameEventType.bomb:
          _sound(SoundCue.blast);
          GameHaptics.heavy();
          if (cell != null) {
            _fx.blast(cell, _now);
            _fx.burst(cell, GameColors.orange, _now, count: 22, speed: 2.4);
          }
          for (final r in e.cells) {
            _fx.burst(r, const Color(0xFF8A7F99), _now, count: 8);
          }
          _fx.shake(_now, strength: 9);
          _showToast(l10n.t('toast_blast'), GameColors.orange);
        case GameEventType.trapHit:
          _hurt(cell, l10n.t('toast_trap'), GameColors.red);
        case GameEventType.trapBlocked:
          _shielded(cell, l10n.t('toast_trap_shield'));
        case GameEventType.trapDodged:
          GameHaptics.light();
        case GameEventType.ghostCatch:
          _hurt(cell, l10n.t('toast_caught'), GameColors.purple);
        case GameEventType.ghostBlocked:
          _shielded(cell, l10n.t('toast_ghost_shield'));
        case GameEventType.portal:
          _sound(SoundCue.portal);
          GameHaptics.medium();
          for (final c in e.cells) {
            _fx.burst(c, GameColors.pink, _now, count: 12, stars: true);
          }
          _showToast(l10n.t('toast_portal'), GameColors.pink);
        case GameEventType.combo:
          _sound(SoundCue.combo);
          _showToast('${l10n.t('toast_combo')} x${e.value}', GameColors.orange);
        case GameEventType.hint:
          _sound(SoundCue.hint);
          GameHaptics.medium();
        case GameEventType.hintRewind:
          _showToast(l10n.t('toast_hint_back'), GameColors.yellow);
        case GameEventType.noHint:
          _showTip(l10n.t('toast_no_hint'));
        case GameEventType.freeze:
          _sound(SoundCue.gate);
          GameHaptics.medium();
          _showToast(l10n.t('toast_freeze'), GameColors.cyan);
        case GameEventType.freezeEnd:
          break;
        case GameEventType.cleanse:
          _sound(SoundCue.gate);
          for (final c in e.cells) {
            _fx.burst(c, GameColors.mint, _now, count: 10);
          }
          _showToast(l10n.t('toast_cleanse'), GameColors.mint);
        case GameEventType.timeShield:
          _shielded(_session.head, l10n.t('toast_time_shield'));
        case GameEventType.timeWarning:
          _sound(SoundCue.enemy);
          _showTip(l10n.t('tip_time_warning'));
        case GameEventType.movesWarning:
          _showTip(l10n.t('tip_moves_warning'));
        case GameEventType.win:
          unawaited(_onWin());
        case GameEventType.fail:
          _onFail();
      }
    }
    setState(() {});
  }

  void _blockedTip(Cell? cell, String text) {
    _sound(SoundCue.blocked);
    GameHaptics.light();
    _fx.shake(_now, strength: 3);
    if (cell != null) _fx.flash(cell, _now);
    _showTip(text);
  }

  void _hurt(Cell? cell, String text, Color color) {
    _sound(SoundCue.enemy);
    GameHaptics.heavy();
    _fx.shake(_now, strength: 10);
    if (cell != null) _fx.burst(cell, color, _now, count: 16, speed: 2);
    _showToast(text, color);
  }

  void _shielded(Cell? cell, String text) {
    _sound(SoundCue.gate);
    GameHaptics.heavy();
    _fx.shake(_now, strength: 5);
    if (cell != null) _fx.burst(cell, GameColors.cyan, _now, count: 16);
    _showToast(text, GameColors.cyan);
  }

  // ----------------------------------------------------------------- input
  bool get _inputEnabled => _layer == _Layer.none && _session.isPlaying;

  void _onBoardEvents(List<GameEvent> events) => _handleEvents(events);

  void _move(Direction d) {
    if (!_inputEnabled) return;
    _handleEvents(_session.move(d));
  }

  void _undo() {
    if (!_inputEnabled) return;
    final events = _session.undo();
    if (events.isEmpty) {
      GameHaptics.light();
      return;
    }
    _handleEvents(events);
  }

  int get _hintStock {
    final settings = ref.read(settingsProvider).valueOrNull;
    if (WmEntitlements.instance.premium) return 99;
    return _session.freeHintsLeft + (settings?.totalHints ?? 0);
  }

  Future<void> _useHint() async {
    if (!_inputEnabled) return;
    final settings = ref.read(settingsProvider).valueOrNull;
    final premium = WmEntitlements.instance.premium;
    final stock = settings?.totalHints ?? 0;
    if (_session.freeHintsLeft > 0) {
      _handleEvents(_session.useHint());
      return;
    }
    if (premium) {
      _handleEvents(_session.useHint(consumeFree: false));
      return;
    }
    if (stock > 0) {
      final events = _session.useHint(consumeFree: false);
      if (events.any((e) => e.type == GameEventType.hint)) {
        unawaited(ref.read(settingsProvider.notifier).useHint());
      }
      _handleEvents(events);
      return;
    }
    // Out of hints: a short ad, or coins.
    if (await _offerHintAd()) return;
    if (!mounted) return;
    final uid = ref.read(currentUidProvider);
    final ok = await ref.read(walletServiceProvider).spend(uid, _hintCost);
    if (!mounted) return;
    if (!ok) {
      GameHaptics.light();
      _showTip(_l10n.t('not_enough_coins'));
      return;
    }
    ref.invalidate(coinBalanceProvider);
    setState(() => _coins = math.max(0, _coins - _hintCost));
    _sound(SoundCue.coin);
    _handleEvents(_session.useHint(consumeFree: false));
  }

  /// Offers "watch an ad for a hint" when one is ready. True when the hint
  /// was handled here (given, or the player closed the sheet).
  Future<bool> _offerHintAd() async {
    if (!AdService.instance.rewardedReady ||
        !await AdRewards.canUse('hint', AdRewards.hintLimit)) {
      return false;
    }
    if (!mounted) return true;
    final tr = _l10n.isTr;
    setState(() => _modalOpen = true);
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF0E1428),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr ? 'İpucun kalmadı' : 'Out of hints',
                  textAlign: TextAlign.center, style: GameText.display(24)),
              const SizedBox(height: 8),
              Text(
                tr
                    ? 'Kısa bir reklam izle ya da $_hintCost jeton kullan.'
                    : 'Watch a short ad or use $_hintCost coins.',
                textAlign: TextAlign.center,
                style: GameText.body(14),
              ),
              const SizedBox(height: 18),
              GameButton(
                onPressed: () => Navigator.of(context).pop('ad'),
                color: GameColors.mint,
                glow: true,
                width: double.infinity,
                height: 54,
                child: _buttonLabel(Icons.ondemand_video_rounded,
                    tr ? 'Reklam izle · ücretsiz' : 'Watch ad · free'),
              ),
              const SizedBox(height: 10),
              GameButton(
                onPressed: () => Navigator.of(context).pop('coins'),
                variant: GameButtonVariant.ghost,
                width: double.infinity,
                height: 50,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CoinIcon(size: 18),
                    const SizedBox(width: 6),
                    Text('$_hintCost ${tr ? 'jeton' : 'coins'}'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice != 'ad') {
      if (mounted) setState(() => _modalOpen = false);
      return choice != 'coins';
    }
    // The clock stays stopped while the ad plays (on iOS the game keeps
    // running underneath it).
    final watched = await AdRewards.watch('hint', AdRewards.hintLimit);
    if (!mounted) return true;
    setState(() => _modalOpen = false);
    if (watched == true) {
      _handleEvents(_session.useHint(consumeFree: false));
    } else if (watched == null) {
      _showTip(tr ? 'Reklam şu an hazır değil.' : 'No ad available right now.');
    }
    return true;
  }

  Future<void> _continueWithAd() async {
    final watched = await AdRewards.watch('continue', AdRewards.continueLimit);
    if (!mounted) return;
    if (watched == true && _session.status == SessionStatus.failed) {
      setState(() {
        _session.continueWithExtra();
        _layer = _Layer.none;
      });
    } else if (watched == null) {
      _showTip(_l10n.isTr
          ? 'Bugünlük reklam hakkın doldu ya da reklam hazır değil.'
          : 'No ad available, or today\'s limit is reached.');
    }
  }

  /// The level's coins once more for watching an ad; true when granted.
  Future<bool> _doubleCoinsWithAd() async {
    final win = _win;
    if (win == null || win.total <= 0) return false;
    final watched = await AdRewards.watch('double', AdRewards.doubleLimit);
    if (watched != true) return false;
    final uid = ref.read(currentUidProvider);
    final next = await ref.read(walletServiceProvider).add(uid, win.total);
    ref.invalidate(coinBalanceProvider);
    if (mounted) setState(() => _coins = next);
    return true;
  }

  void _useFreeze() {
    if (!_inputEnabled) return;
    _handleEvents(_session.useFreeze());
  }

  void _useCleanse() {
    if (!_inputEnabled) return;
    _handleEvents(_session.useCleanse());
  }

  // ------------------------------------------------------------- win/fail
  Future<void> _safe(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // Online services are optional; never break the win screen.
    }
  }

  Future<void> _onWin() async {
    final s = _session;
    _sound(SoundCue.win);
    GameHaptics.heavy();
    _fx.confetti(_setup.maze.size, _now, color: _accent);
    setState(() => _celebrate = true);

    final uid = ref.read(currentUidProvider);
    final stars = s.stars;
    final seconds = s.elapsed.round();
    var levelCoins = stars * 10 +
        s.gemsCollected * 2 +
        (s.isPerfect ? 10 : 0) +
        (s.hintsUsed == 0 ? 5 : 0) +
        math.min(s.bestCombo ~/ 5 * 2, 12).toInt();
    if (_mode == GameMode.campaign) levelCoins += math.min(15, _level ~/ 5);
    var replay = false;
    var dailyBonus = 0;
    var badges = <BadgeInfo>[];
    var streak = 0;
    final firebaseReady = ref.read(firebaseReadyProvider);

    switch (_mode) {
      case GameMode.campaign:
        await _safe(() async {
          final result = await ref.read(progressServiceProvider).recordLevelWin(
                uid: uid,
                level: _level,
                moves: s.moves,
                stars: stars,
              );
          if (!result.firstClear && stars <= result.previousStars) {
            replay = true;
          }
        });
        ref.invalidate(completedLevelsProvider);
        ref.invalidate(levelStarsProvider);
        if (firebaseReady) {
          unawaited(_safe(() => ref.read(leaderboardServiceProvider)
              .submitLevelScore(level: _level, moves: s.moves, seconds: seconds)));
        }
      case GameMode.daily:
        await _safe(() async {
          final first = await ref.read(progressServiceProvider).recordDailyWin(
                uid: uid,
                day: DateTime.now(),
                moves: s.moves,
                seconds: seconds,
              );
          if (first) {
            dailyBonus = 40;
            badges = await ref.read(streakServiceProvider).markToday();
          } else {
            replay = true;
          }
          streak = (await ref.read(streakServiceProvider).load()).currentStreak;
        });
        ref.invalidate(streakDataProvider);
        ref.invalidate(dailyStatusProvider);
      case GameMode.endless:
        if (firebaseReady) {
          unawaited(_safe(() => ref.read(leaderboardServiceProvider)
              .submitEndlessScore(stage: _level, moves: s.moves, seconds: seconds)));
        }
      case GameMode.custom:
        levelCoins = 0;
    }
    if (replay) levelCoins = math.max(3, levelCoins ~/ 4);

    var questCoins = 0;
    var weeklyCoins = 0;
    if (_mode == GameMode.campaign || _mode == GameMode.daily) {
      await _safe(() async {
        final quest = await ref.read(dailyQuestServiceProvider).recordLevelWin(
              uid: uid,
              stars: stars,
              noHint: s.hintsUsed == 0,
            );
        questCoins = quest.coins;
        weeklyCoins = await ref
            .read(weeklyEventServiceProvider)
            .recordLevelWin(uid: uid, stars: stars);
      });
      ref.invalidate(dailyQuestSnapshotProvider);
      ref.invalidate(weeklyEventSnapshotProvider);
      unawaited(_safe(_submitOfflineScore));
    }

    final data = _WinData(
      stars: stars,
      moves: s.moves,
      seconds: seconds,
      bestCombo: s.bestCombo,
      perfect: s.isPerfect,
      levelCoins: levelCoins,
      dailyBonus: dailyBonus,
      questCoins: questCoins,
      weeklyCoins: weeklyCoins,
      replay: replay,
      badges: badges,
      streak: streak,
    );
    await _safe(() async {
      if (data.total > 0) {
        final next =
            await ref.read(walletServiceProvider).add(uid, data.total);
        ref.invalidate(coinBalanceProvider);
        if (mounted) setState(() => _coins = next);
      }
    });

    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _win = data;
      _layer = _Layer.win;
    });
  }

  Future<void> _submitOfflineScore() async {
    final uid = ref.read(currentUidProvider);
    final settings = ref.read(settingsProvider).valueOrNull;
    final user = ref.read(authStateProvider).valueOrNull;
    final name = (user?.displayName?.trim().isNotEmpty == true
            ? user!.displayName!
            : settings?.displayName) ??
        'Oyuncu';
    final completed = await loadCompletedLevelNumbers(uid);
    final streak = await ref.read(streakServiceProvider).load();
    final daily = await ref.read(progressServiceProvider).dailyCompletedCount(uid);
    await ref.read(offlineLeaderboardProvider).submitScore(
          displayName: name,
          totalCompleted: completed.length,
          bestStreak: streak.bestStreak,
          dailyCompleted: daily,
        );
  }

  void _onFail() {
    _sound(SoundCue.fail);
    GameHaptics.heavy();
    _fx.shake(_now, strength: 8);
    Timer(const Duration(milliseconds: 450), () {
      if (mounted && _session.status == SessionStatus.failed) {
        setState(() => _layer = _Layer.fail);
      }
    });
  }

  Future<void> _buyExtra() async {
    final uid = ref.read(currentUidProvider);
    final ok = await ref.read(walletServiceProvider).spend(uid, _extraCost);
    if (!mounted) return;
    if (!ok) {
      GameHaptics.light();
      _showTip(_l10n.t('not_enough_coins'));
      return;
    }
    ref.invalidate(coinBalanceProvider);
    _sound(SoundCue.coin);
    setState(() {
      _coins = math.max(0, _coins - _extraCost);
      _session.continueWithExtra();
      _layer = _Layer.none;
    });
  }

  // ------------------------------------------------------------------- ui
  bool get _tr => _l10n.isTr;

  String get _title => switch (_mode) {
        GameMode.campaign => _l10n.level(_level),
        GameMode.endless => _l10n.endlessLevel(_level),
        GameMode.daily => _l10n.t('daily_title'),
        GameMode.custom => _l10n.t('custom_title'),
      };

  /// Small line above the title: the region, or the mode.
  String get _kicker {
    final text = switch (_mode) {
      GameMode.campaign => GameRegion.forLevel(_level).name(_tr),
      GameMode.endless => _tr ? 'Sonsuz mod' : 'Endless run',
      GameMode.daily => _tr ? 'Günün bulmacası' : 'Puzzle of the day',
      GameMode.custom => _tr ? 'Topluluk' : 'Community',
    };
    return upperCase(text, _tr);
  }

  String get _goalText => switch (_setup.goal) {
        LevelGoal.keys => _l10n.t('key_exit'),
        LevelGoal.crystals => _l10n.t('crystals'),
        LevelGoal.cleanRun => _l10n.t('avoid_traps'),
        LevelGoal.boss => _l10n.t('boss'),
        LevelGoal.fill => _l10n.t('fill_all'),
      };

  Color get _accent {
    if (_setup.isBoss) return GameColors.red;
    return switch (_mode) {
      GameMode.daily => GameColors.orange,
      GameMode.endless => GameColors.cyan,
      GameMode.custom => GameColors.mint,
      GameMode.campaign => GameRegion.forLevel(_level).accent,
    };
  }

  /// The default skin follows the region; bought skins keep their colours.
  MazeTheme _boardTheme(MazeTheme theme) {
    if (!theme.followsRegion) return theme;
    return switch (_mode) {
      GameMode.campaign => theme.withLight(
          GameRegion.forLevel(_level).accent, GameRegion.forLevel(_level).accent2),
      GameMode.daily => theme.withLight(GameColors.orange, GameColors.pink),
      GameMode.endless => theme.withLight(GameColors.cyan, GameColors.purple),
      GameMode.custom => theme.withLight(GameColors.mint, GameColors.cyan),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = _boardTheme(ref.watch(activeThemeProvider));
    ref.watch(settingsProvider);
    final media = MediaQuery.of(context);
    final wide = media.size.width > media.size.height * 1.15;
    final accent = _accent;

    final board = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: GameBoard(
              session: _session,
              theme: theme,
              clock: _clock,
              effects: _fx,
              enabled: _inputEnabled,
              celebrate: _celebrate,
              onEvents: _onBoardEvents,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 14,
          child: IgnorePointer(child: _ToastView(toast: _toast)),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 14,
          child: IgnorePointer(child: _TipBubble(text: _tip, accent: accent)),
        ),
      ],
    );

    final hud = _Hud(
      session: _session,
      setup: _setup,
      kicker: _kicker,
      title: _title,
      coins: _coins,
      accent: accent,
      boss: _setup.isBoss,
      onPause: () {
        if (_layer == _Layer.none) setState(() => _layer = _Layer.pause);
      },
    );

    final controls = _Controls(
      session: _session,
      hintStock: _hintStock,
      hintCost: _hintCost,
      accent: accent,
      showPad: _showPad,
      onUndo: _undo,
      onHint: _useHint,
      onFreeze: _useFreeze,
      onCleanse: _useCleanse,
      onRestart: () => _restart(),
      onTogglePad: _togglePad,
    );

    final pad = AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: _showPad
          ? Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _DPad(onMove: _move),
            )
          : const SizedBox(width: double.infinity),
    );

    Widget content;
    if (wide) {
      content = Row(
        children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 16),
              child: board,
            ),
          ),
          SizedBox(
            width: math.min(400, media.size.width * 0.42),
            child: Column(
              children: [
                hud,
                const Spacer(),
                pad,
                controls,
                const SizedBox(height: 14),
              ],
            ),
          ),
        ],
      );
    } else {
      content = Column(
        children: [
          hud,
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
              child: board,
            ),
          ),
          pad,
          controls,
          SizedBox(height: math.max(12, media.padding.bottom)),
        ],
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: gameOverlayStyle,
      child: PopScope(
        canPop: _layer != _Layer.none && _layer != _Layer.pause ||
            (_layer == _Layer.none && !_session.isPlaying),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_layer == _Layer.none) {
            setState(() => _layer = _Layer.pause);
          } else if (_layer == _Layer.pause) {
            setState(() => _layer = _Layer.none);
          }
        },
        child: Scaffold(
          backgroundColor: GameColors.bgBottom,
          body: GameBackground(
            accent: accent,
            child: BoardKeyboard(
              onMove: _move,
              onUndo: _undo,
              child: Stack(
                children: [
                  SafeArea(bottom: false, child: content),
                  if (_layer == _Layer.intro)
                    Positioned.fill(
                      child: _IntroLayer(
                        kicker: _kicker,
                        title: _title,
                        goal: _goalText,
                        setup: _setup,
                        accent: accent,
                        onStart: _beginPlay,
                      ),
                    ),
                  if (_layer == _Layer.pause)
                    Positioned.fill(
                      child: _PauseLayer(
                        title: _title,
                        accent: accent,
                        onResume: () => setState(() => _layer = _Layer.none),
                        onRestart: () => _restart(),
                        onHelp: () => showHowToPlay(context),
                        onHome: () => Navigator.pop(context),
                      ),
                    ),
                  if (_layer == _Layer.fail)
                    Positioned.fill(
                      child: _FailLayer(
                        reason: _session.failReason ?? FailReason.time,
                        coins: _coins,
                        cost: _extraCost,
                        accent: accent,
                        onExtra: _buyExtra,
                        onWatchAd: _continueWithAd,
                        onRetry: () => _restart(),
                        onHome: () => Navigator.pop(context),
                      ),
                    ),
                  if (_layer == _Layer.win && _win != null)
                    Positioned.fill(
                      child: _WinLayer(
                        data: _win!,
                        mode: _mode,
                        title: _title,
                        accent: accent,
                        lastLevel: _mode == GameMode.campaign &&
                            _level >= totalCampaignLevels,
                        onStar: () {
                          _sound(SoundCue.star);
                          GameHaptics.medium();
                        },
                        onNext: _goNext,
                        onDouble: _doubleCoinsWithAd,
                        onReplay: () => _restart(),
                        onHome: () => Navigator.pop(context),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =================================================================== HUD
class _Hud extends StatelessWidget {
  final GameSession session;
  final LevelSetup setup;
  final String kicker;
  final String title;
  final int coins;
  final Color accent;
  final bool boss;
  final VoidCallback onPause;

  const _Hud({
    required this.session,
    required this.setup,
    required this.kicker,
    required this.title,
    required this.coins,
    required this.accent,
    required this.boss,
    required this.onPause,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chips = <Widget>[];
    final movesLeft = session.movesLeft;
    chips.add(_StatChip(
      icon: Icons.route_rounded,
      color: movesLeft != null && movesLeft <= 5 ? GameColors.red : GameColors.textSoft,
      label: movesLeft == null ? '${session.moves}' : '$movesLeft',
      caption: movesLeft == null ? l10n.t('moves_label') : '/ ${session.moveLimit}',
      warn: movesLeft != null && movesLeft <= 5,
    ));
    final left = session.timeLeft;
    if (left != null) {
      final secs = left.ceil();
      chips.add(_StatChip(
        icon: session.frozen ? Icons.ac_unit_rounded : Icons.timer_outlined,
        color: session.frozen
            ? GameColors.cyan
            : secs <= 10
                ? GameColors.red
                : GameColors.mint,
        label: '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
        warn: secs <= 10 && !session.frozen,
      ));
    }
    if (setup.hasHazards || session.shields > 0) {
      chips.add(_StatChip(
        icon: Icons.shield_outlined,
        color: GameColors.cyan,
        label: '${session.shields}',
      ));
    }
    if (setup.keys.isNotEmpty) {
      chips.add(_StatChip(
        icon: Icons.key_rounded,
        color: GameColors.yellow,
        label: '${session.keysCollected}/${setup.keys.length}',
      ));
    }
    if (setup.crystals.isNotEmpty) {
      chips.add(_StatChip(
        icon: Icons.hexagon_outlined,
        color: GameColors.cyan,
        label: '${session.crystalsCollected}/${setup.crystals.length}',
      ));
    }
    if (setup.gems.isNotEmpty) {
      chips.add(_StatChip(
        icon: Icons.diamond_outlined,
        color: GameColors.pink,
        label: '${session.gemsCollected}/${setup.gems.length}',
      ));
    }
    if (session.combo >= 3) {
      chips.add(_StatChip(
        icon: Icons.bolt_rounded,
        color: GameColors.orange,
        label: 'x${session.combo}',
      ));
    }

    final percent = (session.progress * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          Row(
            children: [
              GameIconButton(
                icon: Icons.pause_rounded,
                onPressed: onPause,
                size: 44,
                tooltip: l10n.t('paused'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (boss) ...[
                          const _Tag(text: 'BOSS', color: GameColors.red),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            kicker,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GameText.caps(10.5, color: accent),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameText.title(19),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              CoinPill(coins: coins),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 30,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < chips.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    chips[i],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GameProgressBar(value: session.progress, color: accent, height: 6),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 40,
                child: Text(
                  '$percent%',
                  textAlign: TextAlign.right,
                  style: GameText.number(12.5, color: GameColors.textSoft),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String? caption;
  final bool warn;

  const _StatChip({
    required this.icon,
    required this.color,
    required this.label,
    this.caption,
    this.warn = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(double glow) => Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: warn
                ? GameColors.red.withValues(alpha: 0.14)
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: warn
                  ? GameColors.red.withValues(alpha: 0.7)
                  : Colors.white.withValues(alpha: 0.09),
            ),
            boxShadow: [
              if (glow > 0)
                BoxShadow(
                  color: GameColors.red.withValues(alpha: 0.45 * glow),
                  blurRadius: 14,
                ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Text(label, style: GameText.number(14)),
              if (caption != null) ...[
                const SizedBox(width: 4),
                Text(caption!,
                    style: GameText.number(11,
                        color: GameColors.textMuted, weight: FontWeight.w600)),
              ],
            ],
          ),
        );
    if (!warn) return chip(0);
    return _Pulse(builder: chip);
  }
}

/// Repeats a soft 0..1..0 value for warning glows.
class _Pulse extends StatefulWidget {
  final Widget Function(double t) builder;
  const _Pulse({required this.builder});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) =>
          widget.builder(Curves.easeInOut.transform(_c.value)),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(text, style: GameText.caps(9.5, color: GameColors.lightOf(color, 0.08))),
    );
  }
}

// ============================================================== controls
class _Controls extends StatelessWidget {
  final GameSession session;
  final int hintStock;
  final int hintCost;
  final Color accent;
  final bool showPad;
  final VoidCallback onUndo;
  final VoidCallback onHint;
  final VoidCallback onFreeze;
  final VoidCallback onCleanse;
  final VoidCallback onRestart;
  final VoidCallback onTogglePad;

  const _Controls({
    required this.session,
    required this.hintStock,
    required this.hintCost,
    required this.accent,
    required this.showPad,
    required this.onUndo,
    required this.onHint,
    required this.onFreeze,
    required this.onCleanse,
    required this.onRestart,
    required this.onTogglePad,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tr = l10n.isTr;
    final setup = session.setup;
    final tools = <Widget>[
      _ToolButton(
        icon: Icons.undo_rounded,
        label: l10n.t('undo'),
        onPressed: session.path.length > 1 ? onUndo : null,
      ),
      _ToolButton(
        icon: Icons.restart_alt_rounded,
        label: l10n.t('restart'),
        onPressed: session.path.length > 1 ? onRestart : null,
      ),
      _ToolButton(
        icon: Icons.lightbulb_outline_rounded,
        label: l10n.t('hint'),
        color: GameColors.yellow,
        badge: hintStock > 0 ? (hintStock >= 99 ? '∞' : '$hintStock') : null,
        costBadge: hintStock > 0 ? null : '$hintCost',
        onPressed: onHint,
      ),
      if (setup.freezeCards > 0)
        _ToolButton(
          icon: Icons.ac_unit_rounded,
          label: l10n.t('freeze'),
          color: GameColors.cyan,
          badge: '${session.freezeCards}',
          onPressed: session.freezeCards > 0 && !session.frozen ? onFreeze : null,
        ),
      if (setup.cleanseCards > 0)
        _ToolButton(
          icon: Icons.auto_fix_high_rounded,
          label: l10n.t('cleanse'),
          color: GameColors.mint,
          badge: '${session.cleanseCards}',
          onPressed: session.cleanseCards > 0 ? onCleanse : null,
        ),
      _ToolButton(
        icon: Icons.open_with_rounded,
        label: tr ? 'Yön' : 'Pad',
        color: accent,
        active: showPad,
        onPressed: onTogglePad,
      ),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: const Color(0xB30B1122),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [for (final t in tools) Expanded(child: t)],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final String? badge;
  final String? costBadge;
  final bool active;
  final VoidCallback? onPressed;

  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
    this.badge,
    this.costBadge,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final tint = color ?? Colors.white;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            GameButton(
              onPressed: onPressed,
              color: tint,
              variant: active ? GameButtonVariant.glass : GameButtonVariant.ghost,
              width: 50,
              height: 46,
              radius: 15,
              padding: EdgeInsets.zero,
              child: Icon(
                icon,
                size: 22,
                color: !enabled
                    ? GameColors.textMuted
                    : active
                        ? GameColors.lightOf(tint, 0.08)
                        : (color ?? GameColors.text),
              ),
            ),
            if (badge != null)
              Positioned(
                right: -6,
                top: -6,
                child: IgnorePointer(
                  child: CountBadge(text: badge!, color: color ?? GameColors.accent),
                ),
              ),
            if (costBadge != null)
              Positioned(
                right: -10,
                top: -7,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(3, 2, 6, 2),
                    decoration: BoxDecoration(
                      color: GameColors.bgBottom,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: GameColors.gold.withValues(alpha: 0.7)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CoinIcon(size: 12),
                        const SizedBox(width: 3),
                        Text(costBadge!, style: GameText.number(10.5)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GameText.label(10.5,
              color: enabled ? GameColors.textSoft : GameColors.textMuted),
        ),
      ],
    );
  }
}

class _DPad extends StatelessWidget {
  final void Function(Direction d) onMove;
  const _DPad({required this.onMove});

  @override
  Widget build(BuildContext context) {
    const size = 46.0;
    Widget key(IconData icon, Direction d) => GameButton(
          onPressed: () => onMove(d),
          color: Colors.white,
          variant: GameButtonVariant.ghost,
          width: size,
          height: size,
          radius: 14,
          padding: EdgeInsets.zero,
          child: Icon(icon, size: 28),
        );
    return SizedBox(
      width: size * 3 + 8,
      height: size * 3 + 4,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: key(Icons.keyboard_arrow_up_rounded, Direction.up),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: key(Icons.keyboard_arrow_down_rounded, Direction.down),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: key(Icons.keyboard_arrow_left_rounded, Direction.left),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: key(Icons.keyboard_arrow_right_rounded, Direction.right),
          ),
          Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ======================================================== toasts & tips
class _ToastView extends StatelessWidget {
  final _Toast? toast;
  const _ToastView({required this.toast});

  @override
  Widget build(BuildContext context) {
    final t = toast;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, -0.4), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
      child: t == null
          ? const SizedBox.shrink()
          : Center(
              key: ValueKey(t.id),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                decoration: BoxDecoration(
                  color: const Color(0xEB0B1122),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: t.color.withValues(alpha: 0.6)),
                  boxShadow: [
                    BoxShadow(color: t.color.withValues(alpha: 0.3), blurRadius: 22),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: t.color,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: t.color, blurRadius: 8)],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(t.text, style: GameText.label(15)),
                  ],
                ),
              ),
            ),
    );
  }
}

class _TipBubble extends StatelessWidget {
  final String? text;
  final Color accent;
  const _TipBubble({required this.text, required this.accent});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.35), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
      child: text == null
          ? const SizedBox.shrink()
          : Container(
              key: ValueKey(text),
              padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
              decoration: BoxDecoration(
                color: const Color(0xF20B1122),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 26,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [BoxShadow(color: accent, blurRadius: 8)],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(text!, style: GameText.label(13.5, color: GameColors.text)),
                  ),
                ],
              ),
            ),
    );
  }
}

// ============================================================== overlays
/// Blurred scrim with a card that rises into place.
class _Dim extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _Dim({required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => Stack(
          fit: StackFit.expand,
          children: [
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 7 * t, sigmaY: 7 * t),
              child: ColoredBox(
                color: const Color(0xFF02040A).withValues(alpha: 0.62 * t),
              ),
            ),
            Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 18 * (1 - t)),
                child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
              ),
            ),
          ],
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverlayCard extends StatelessWidget {
  final Color accent;
  final Widget child;
  const _OverlayCard({required this.accent, required this.child});

  @override
  Widget build(BuildContext context) {
    return GamePanel(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
      radius: 28,
      glow: accent,
      borderColor: accent.withValues(alpha: 0.3),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xF5141C35), Color(0xF50A1022)],
      ),
      child: child,
    );
  }
}

Widget _buttonLabel(IconData? icon, String text, {bool trailingIcon = false}) {
  final label = Flexible(
    child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
  if (icon == null) return label;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: trailingIcon
        ? [label, const SizedBox(width: 8), Icon(icon, size: 20)]
        : [Icon(icon, size: 20), const SizedBox(width: 8), label],
  );
}

IconData _mechanicIcon(Mechanic m) => switch (m) {
      Mechanic.keys => Icons.key_rounded,
      Mechanic.bombs => Icons.flare_rounded,
      Mechanic.timer => Icons.timer_outlined,
      Mechanic.traps => Icons.change_history_rounded,
      Mechanic.ghost => Icons.visibility_outlined,
      Mechanic.crystals => Icons.hexagon_outlined,
      Mechanic.moveLimit => Icons.route_rounded,
      Mechanic.oneWay => Icons.double_arrow_rounded,
      Mechanic.portal => Icons.cyclone_rounded,
    };

Color _mechanicColor(Mechanic m) => switch (m) {
      Mechanic.keys => GameColors.yellow,
      Mechanic.bombs => GameColors.orange,
      Mechanic.timer => GameColors.mint,
      Mechanic.traps => GameColors.red,
      Mechanic.ghost => GameColors.red,
      Mechanic.crystals => GameColors.cyan,
      Mechanic.moveLimit => GameColors.sky,
      Mechanic.oneWay => GameColors.sky,
      Mechanic.portal => GameColors.purple,
    };

class _IntroLayer extends StatelessWidget {
  final String kicker;
  final String title;
  final String goal;
  final LevelSetup setup;
  final Color accent;
  final VoidCallback onStart;

  const _IntroLayer({
    required this.kicker,
    required this.title,
    required this.goal,
    required this.setup,
    required this.accent,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fresh = setup.newMechanic;
    final explain = fresh != null || setup.isBoss;
    final key = setup.isBoss && fresh == null ? 'boss' : fresh?.name;
    final explainColor = fresh != null ? _mechanicColor(fresh) : GameColors.red;
    return _Dim(
      onTap: explain ? null : onStart,
      child: _OverlayCard(
        accent: accent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (setup.isBoss) ...[
                  const _Tag(text: 'BOSS', color: GameColors.red),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(kicker,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameText.caps(11, color: accent)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(title, style: GameText.display(34)),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.flag_outlined, color: accent, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(goal,
                      textAlign: TextAlign.center,
                      style: GameText.body(14.5, color: GameColors.text)),
                ),
              ],
            ),
            if (setup.mechanics.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in setup.mechanics)
                    Container(
                      padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GameIconTile(
                              icon: _mechanicIcon(m), color: _mechanicColor(m), size: 26),
                          const SizedBox(width: 8),
                          Text(l10n.t('mech_${m.name}'), style: GameText.label(12.5)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            if (explain && key != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: explainColor.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: explainColor.withValues(alpha: 0.4)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _Tag(text: l10n.t('new_mechanic'), color: explainColor),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(l10n.t('mech_$key'), style: GameText.title(17)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.t('mech_${key}_text'),
                      textAlign: TextAlign.center,
                      style: GameText.body(14),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            if (explain)
              GameButton(
                onPressed: onStart,
                color: accent,
                width: double.infinity,
                height: 54,
                glow: true,
                child: Text(l10n.t('got_it')),
              )
            else
              Text(upperCase(l10n.t('tap_to_start'), l10n.isTr),
                  style: GameText.caps(10.5)),
          ],
        ),
      ),
    );
  }
}

class _PauseLayer extends StatelessWidget {
  final String title;
  final Color accent;
  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onHelp;
  final VoidCallback onHome;

  const _PauseLayer({
    required this.title,
    required this.accent,
    required this.onResume,
    required this.onRestart,
    required this.onHelp,
    required this.onHome,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget ghost(IconData icon, String text, VoidCallback onTap) => GameButton(
          onPressed: onTap,
          variant: GameButtonVariant.ghost,
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: _buttonLabel(icon, text),
        );
    return _Dim(
      child: _OverlayCard(
        accent: accent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(upperCase(l10n.t('paused'), l10n.isTr),
                style: GameText.caps(11, color: accent)),
            const SizedBox(height: 8),
            Text(title, style: GameText.display(28)),
            const SizedBox(height: 22),
            GameButton(
              onPressed: onResume,
              color: accent,
              glow: true,
              width: double.infinity,
              height: 54,
              child: _buttonLabel(Icons.play_arrow_rounded, l10n.t('resume')),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: ghost(Icons.restart_alt_rounded, l10n.t('restart'), onRestart)),
                const SizedBox(width: 10),
                Expanded(
                    child: ghost(Icons.help_outline_rounded,
                        l10n.isTr ? 'Kurallar' : 'Rules', onHelp)),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ghost(Icons.home_outlined, l10n.t('home'), onHome),
            ),
            const SizedBox(height: 18),
            const _SoundToggleRow(),
          ],
        ),
      ),
    );
  }
}

class _SoundToggleRow extends ConsumerWidget {
  const _SoundToggleRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final settings = ref.watch(settingsProvider).valueOrNull;
    final sound = settings?.soundEnabled ?? true;
    final haptics = settings?.hapticsEnabled ?? true;
    Widget toggle(bool on, IconData onIcon, IconData offIcon, String label,
            VoidCallback onTap) =>
        Expanded(
          child: GameButton(
            onPressed: onTap,
            color: GameColors.mint,
            variant: on ? GameButtonVariant.glass : GameButtonVariant.ghost,
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(on ? onIcon : offIcon, size: 19,
                    color: on ? GameColors.mint : GameColors.textMuted),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameText.label(13.5,
                          color: on ? GameColors.text : GameColors.textMuted)),
                ),
              ],
            ),
          ),
        );
    return Row(
      children: [
        toggle(sound, Icons.volume_up_rounded, Icons.volume_off_rounded,
            l10n.t('sound'),
            () => ref.read(settingsProvider.notifier).setSoundEnabled(!sound)),
        const SizedBox(width: 10),
        toggle(haptics, Icons.vibration_rounded, Icons.mobile_off_rounded,
            l10n.t('haptics'),
            () => ref.read(settingsProvider.notifier).setHapticsEnabled(!haptics)),
      ],
    );
  }
}

class _FailLayer extends StatelessWidget {
  final FailReason reason;
  final int coins;
  final int cost;
  final Color accent;
  final VoidCallback onExtra;
  final VoidCallback onRetry;
  final VoidCallback onHome;

  /// Continue for free by watching a rewarded ad.
  final VoidCallback? onWatchAd;

  const _FailLayer({
    required this.reason,
    required this.coins,
    required this.cost,
    required this.accent,
    required this.onExtra,
    required this.onRetry,
    required this.onHome,
    this.onWatchAd,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tr = l10n.isTr;
    final time = reason == FailReason.time;
    final canBuy = coins >= cost;
    return _Dim(
      child: _OverlayCard(
        accent: GameColors.red,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: GameColors.red.withValues(alpha: 0.1),
                border: Border.all(color: GameColors.red.withValues(alpha: 0.6), width: 1.5),
                boxShadow: [
                  BoxShadow(color: GameColors.red.withValues(alpha: 0.3), blurRadius: 30),
                ],
              ),
              child: Icon(
                time ? Icons.hourglass_empty_rounded : Icons.route_rounded,
                color: GameColors.lightOf(GameColors.red, 0.1),
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              time ? l10n.t('time_up') : l10n.t('out_of_moves'),
              textAlign: TextAlign.center,
              style: GameText.display(26),
            ),
            const SizedBox(height: 8),
            Text(
              tr
                  ? 'Kaldığın yerden devam edebilir ya da baştan deneyebilirsin.'
                  : 'Continue from here or start the level again.',
              textAlign: TextAlign.center,
              style: GameText.body(14),
            ),
            const SizedBox(height: 22),
            if (onWatchAd != null)
              ListenableBuilder(
                listenable: AdService.instance,
                builder: (context, _) => AdService.instance.rewardedReady
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GameButton(
                          onPressed: onWatchAd,
                          color: GameColors.mint,
                          glow: true,
                          width: double.infinity,
                          height: 54,
                          child: _buttonLabel(Icons.ondemand_video_rounded,
                              tr ? 'Reklam izle · devam et' : 'Watch ad · continue'),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            GameButton(
              onPressed: canBuy ? onExtra : null,
              color: GameColors.mint,
              glow: canBuy,
              width: double.infinity,
              height: 54,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(time ? l10n.t('extra_time') : l10n.t('extra_moves')),
                  const SizedBox(width: 12),
                  const CoinIcon(size: 18),
                  const SizedBox(width: 5),
                  Text('$cost',
                      style: GameText.number(16,
                          color: canBuy ? GameColors.ink : GameColors.textMuted)),
                ],
              ),
            ),
            if (!canBuy)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l10n.t('not_enough_coins'),
                    style: GameText.body(12.5, color: GameColors.textMuted)),
              ),
            const SizedBox(height: 10),
            GameButton(
              onPressed: onRetry,
              color: accent,
              variant: canBuy ? GameButtonVariant.ghost : GameButtonVariant.solid,
              glow: !canBuy,
              width: double.infinity,
              height: 52,
              child: _buttonLabel(Icons.restart_alt_rounded, l10n.t('retry')),
            ),
            const SizedBox(height: 10),
            GameButton(
              onPressed: onHome,
              variant: GameButtonVariant.ghost,
              width: double.infinity,
              height: 48,
              child: _buttonLabel(Icons.home_outlined, l10n.t('home')),
            ),
          ],
        ),
      ),
    );
  }
}

class _WinLayer extends StatefulWidget {
  final _WinData data;
  final GameMode mode;
  final String title;
  final Color accent;
  final bool lastLevel;
  final VoidCallback onStar;
  final VoidCallback onNext;
  final VoidCallback onReplay;
  final VoidCallback onHome;

  /// Watch a rewarded ad for the level's coins once more; true if granted.
  final Future<bool> Function()? onDouble;

  const _WinLayer({
    required this.data,
    required this.mode,
    required this.title,
    required this.accent,
    required this.lastLevel,
    required this.onStar,
    required this.onNext,
    required this.onReplay,
    required this.onHome,
    this.onDouble,
  });

  @override
  State<_WinLayer> createState() => _WinLayerState();
}

class _WinLayerState extends State<_WinLayer> {
  int _shownStars = 0;
  final List<Timer> _timers = [];
  bool _watching = false;
  bool _doubled = false;

  Future<void> _double() async {
    final onDouble = widget.onDouble;
    if (onDouble == null || _watching || _doubled) return;
    setState(() => _watching = true);
    final granted = await onDouble();
    if (!mounted) return;
    setState(() {
      _watching = false;
      _doubled = granted;
    });
  }

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < widget.data.stars; i++) {
      _timers.add(Timer(Duration(milliseconds: 520 + i * 360), () {
        if (!mounted) return;
        setState(() => _shownStars = i + 1);
        widget.onStar();
      }));
    }
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tr = l10n.isTr;
    final d = widget.data;
    final accent = widget.accent;
    final headline = widget.mode == GameMode.daily
        ? l10n.t('daily_done')
        : widget.mode == GameMode.endless
            ? l10n.t('stage_clear')
            : d.perfect
                ? l10n.t('perfect')
                : d.stars == 3
                    ? l10n.t('awesome')
                    : d.stars == 2
                        ? l10n.t('great')
                        : l10n.t('done');
    final hasNext = widget.mode == GameMode.campaign && !widget.lastLevel ||
        widget.mode == GameMode.endless;
    final secs = d.seconds;

    Widget stat(String value, String label) => Expanded(
          child: Column(
            children: [
              Text(value, style: GameText.number(20)),
              const SizedBox(height: 4),
              Text(upperCase(label, tr),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameText.caps(9)),
            ],
          ),
        );
    Widget divider() => Container(
          width: 1,
          height: 30,
          color: Colors.white.withValues(alpha: 0.08),
        );
    Widget bonus(String label, int value, Color color) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: GameText.body(13.5, color: GameColors.text))),
              Text('+$value', style: GameText.number(13.5, color: color)),
              const SizedBox(width: 5),
              const CoinIcon(size: 14),
            ],
          ),
        );

    return Stack(
      children: [
        _Dim(
          child: _OverlayCard(
            accent: accent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  upperCase('${widget.title} · ${tr ? 'tamamlandı' : 'cleared'}', tr),
                  textAlign: TextAlign.center,
                  style: GameText.caps(10.5, color: accent),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(headline, style: GameText.display(32)),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Padding(
                        padding:
                            EdgeInsets.only(bottom: i == 1 ? 12 : 0, left: 6, right: 6),
                        child: AnimatedScale(
                          scale: i < _shownStars ? 1 : 0.82,
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutBack,
                          child: GameStar(
                            filled: i < _shownStars,
                            size: i == 1 ? 62 : 50,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
                  ),
                  child: Row(
                    children: [
                      stat('${d.moves}', l10n.t('moves_label')),
                      divider(),
                      stat('${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                          l10n.t('time')),
                      divider(),
                      stat('x${d.bestCombo}', l10n.t('best_combo')),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CoinIcon(size: 26),
                    const SizedBox(width: 10),
                    CountUpText(
                      value: _doubled ? d.total * 2 : d.total,
                      prefix: '+',
                      style: GameText.display(28, color: GameColors.yellow),
                    ),
                  ],
                ),
                if (d.replay)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(l10n.t('replay_reward'),
                        style: GameText.body(12, color: GameColors.textMuted)),
                  ),
                if (d.dailyBonus > 0 || d.questCoins > 0 || d.weeklyCoins > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      children: [
                        if (d.dailyBonus > 0)
                          bonus(l10n.t('daily_bonus'), d.dailyBonus, GameColors.orange),
                        if (d.questCoins > 0)
                          bonus(l10n.t('quest_bonus'), d.questCoins, GameColors.mint),
                        if (d.weeklyCoins > 0)
                          bonus(l10n.t('weekly_bonus'), d.weeklyCoins, GameColors.purple),
                      ],
                    ),
                  ),
                if (widget.mode == GameMode.daily && d.streak > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.local_fire_department_rounded,
                            color: GameColors.orange, size: 20),
                        const SizedBox(width: 6),
                        Text(
                          tr ? '${d.streak} günlük seri' : '${d.streak}-day streak',
                          style: GameText.title(15, color: GameColors.orange),
                        ),
                      ],
                    ),
                  ),
                for (final badge in d.badges)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GameIconTile(
                            icon: badgeStyle(badge.id).$1,
                            color: badgeStyle(badge.id).$2,
                            size: 28),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text('${l10n.t('new_badge')}: ${badge.title}',
                              style: GameText.title(14, color: GameColors.yellow)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 22),
                if (widget.onDouble != null && !_doubled && d.total > 0)
                  ListenableBuilder(
                    listenable: AdService.instance,
                    builder: (context, _) {
                      if (!AdService.instance.rewardedReady && !_watching) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GameButton(
                          onPressed: _watching ? null : _double,
                          color: GameColors.gold,
                          variant: GameButtonVariant.glass,
                          width: double.infinity,
                          height: 50,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.ondemand_video_rounded, size: 20),
                              const SizedBox(width: 8),
                              Text(_watching
                                  ? (tr ? 'Reklam açılıyor…' : 'Opening ad…')
                                  : (tr ? 'Reklam izle · 2× jeton' : 'Watch ad · 2× coins')),
                              const SizedBox(width: 8),
                              const CoinIcon(size: 16),
                              const SizedBox(width: 4),
                              Text('+${d.total}'),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                if (hasNext) ...[
                  GameButton(
                    onPressed: widget.onNext,
                    color: accent,
                    width: double.infinity,
                    height: 56,
                    glow: true,
                    child: _buttonLabel(
                      Icons.arrow_forward_rounded,
                      widget.mode == GameMode.endless
                          ? l10n.t('next_stage')
                          : l10n.t('next_level'),
                      trailingIcon: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: GameButton(
                        onPressed: widget.onReplay,
                        variant: GameButtonVariant.ghost,
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: _buttonLabel(
                            Icons.replay_rounded, tr ? 'Tekrar' : 'Replay'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GameButton(
                        onPressed: widget.onHome,
                        color: accent,
                        variant: hasNext ? GameButtonVariant.ghost : GameButtonVariant.solid,
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: _buttonLabel(Icons.home_outlined, l10n.t('home')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: ConfettiBurst(
              origin: const Alignment(0, -0.42),
              colors: [accent, Colors.white, GameColors.gold, accent],
            ),
          ),
        ),
      ],
    );
  }
}
