// lib/features/game/game_screen.dart
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/game_constants.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/maze_model.dart';
import '../../core/models/streak_model.dart';
import '../../core/providers/firebase_status_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/daily_quest_service.dart';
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
  Timer? _introTimer;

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

  void _goNext() {
    if (_mode == GameMode.campaign && _level >= totalCampaignLevels) {
      Navigator.pop(context);
      return;
    }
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
    if (_layer == _Layer.none && _session.isPlaying) {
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
          _sound(SoundCue.move);
          GameHaptics.selection();
          if (_tip != null && _mode == GameMode.campaign && _level == 1 &&
              _session.moves >= 3) {
            _tip = null;
          }
        case GameEventType.backtrack:
          if (cell != null) _fx.moved(cell, _now);
          _sound(SoundCue.move);
          GameHaptics.selection();
        case GameEventType.rewind:
          _sound(SoundCue.tap);
          GameHaptics.light();
        case GameEventType.blocked:
          _sound(SoundCue.blocked);
          GameHaptics.light();
        case GameEventType.blockedPainted:
          _sound(SoundCue.blocked);
          GameHaptics.light();
          _showTip(l10n.t('tip_painted'));
        case GameEventType.blockedTargetLast:
          _blockedTip(l10n.t('tip_target_last'));
        case GameEventType.blockedLocked:
          _blockedTip(l10n.t('tip_locked'));
        case GameEventType.blockedRubble:
          _blockedTip(l10n.t('tip_rubble'));
        case GameEventType.blockedCrystalOrder:
          _blockedTip(l10n.t('tip_crystal_order'));
        case GameEventType.blockedOneWay:
          _blockedTip(l10n.t('tip_one_way'));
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
          _showToast('${l10n.t('toast_combo')} x${e.value}!', GameColors.orange);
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

  void _blockedTip(String text) {
    _sound(SoundCue.blocked);
    GameHaptics.light();
    _fx.shake(_now, strength: 3);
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
    if (settings?.premiumUnlocked == true) return 99;
    return _session.freeHintsLeft + (settings?.totalHints ?? 0);
  }

  Future<void> _useHint() async {
    if (!_inputEnabled) return;
    final settings = ref.read(settingsProvider).valueOrNull;
    final premium = settings?.premiumUnlocked == true;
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
    // Out of hints: buy one with coins.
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
    _fx.confetti(_setup.maze.size, _now);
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
  String get _title => switch (_mode) {
        GameMode.campaign => _l10n.level(_level).toUpperCase(),
        GameMode.endless => _l10n.endlessLevel(_level).toUpperCase(),
        GameMode.daily => _l10n.t('daily_title').toUpperCase(),
        GameMode.custom => _l10n.t('custom_title').toUpperCase(),
      };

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
      GameMode.campaign => GameColors.zoneColor(_level),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(activeThemeProvider);
    ref.watch(settingsProvider);
    final media = MediaQuery.of(context);
    final wide = media.size.width > media.size.height * 1.15;

    final board = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(4),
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
          top: 6,
          child: IgnorePointer(child: _ToastView(toast: _toast)),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 6,
          child: IgnorePointer(child: _TipBubble(text: _tip)),
        ),
      ],
    );

    final hud = _Hud(
      session: _session,
      setup: _setup,
      title: _title,
      goal: _goalText,
      coins: _coins,
      accent: _accent,
      onPause: () {
        if (_layer == _Layer.none) setState(() => _layer = _Layer.pause);
      },
    );

    final controls = _Controls(
      session: _session,
      hintStock: _hintStock,
      hintCost: _hintCost,
      onUndo: _undo,
      onHint: _useHint,
      onFreeze: _useFreeze,
      onCleanse: _useCleanse,
      onRestart: () => _restart(),
      onMove: _move,
    );

    Widget content;
    if (wide) {
      content = Row(
        children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
              child: board,
            ),
          ),
          SizedBox(
            width: math.min(380, media.size.width * 0.42),
            child: Column(
              children: [
                hud,
                const Spacer(),
                controls,
                const SizedBox(height: 12),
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
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: board,
            ),
          ),
          controls,
          SizedBox(height: math.max(10, media.padding.bottom)),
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
            accent: _accent,
            child: BoardKeyboard(
              onMove: _move,
              onUndo: _undo,
              child: Stack(
                children: [
                  SafeArea(bottom: false, child: content),
                  if (_layer == _Layer.intro)
                    Positioned.fill(
                      child: _IntroLayer(
                        title: _title,
                        goal: _goalText,
                        setup: _setup,
                        accent: _accent,
                        onStart: _beginPlay,
                      ),
                    ),
                  if (_layer == _Layer.pause)
                    Positioned.fill(
                      child: _PauseLayer(
                        title: _title,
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
                        onExtra: _buyExtra,
                        onRetry: () => _restart(),
                        onHome: () => Navigator.pop(context),
                      ),
                    ),
                  if (_layer == _Layer.win && _win != null)
                    Positioned.fill(
                      child: _WinLayer(
                        data: _win!,
                        mode: _mode,
                        lastLevel: _mode == GameMode.campaign &&
                            _level >= totalCampaignLevels,
                        onStar: () {
                          _sound(SoundCue.star);
                          GameHaptics.medium();
                        },
                        onNext: _goNext,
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
  final String title;
  final String goal;
  final int coins;
  final Color accent;
  final VoidCallback onPause;

  const _Hud({
    required this.session,
    required this.setup,
    required this.title,
    required this.goal,
    required this.coins,
    required this.accent,
    required this.onPause,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chips = <Widget>[];
    final movesLeft = session.movesLeft;
    chips.add(_StatChip(
      icon: Icons.directions_walk_rounded,
      color: movesLeft != null && movesLeft <= 5 ? GameColors.red : GameColors.sky,
      label: movesLeft == null ? '${session.moves}' : '$movesLeft',
      caption: movesLeft == null ? l10n.t('moves_label') : '/${session.moveLimit}',
      warn: movesLeft != null && movesLeft <= 5,
    ));
    final left = session.timeLeft;
    if (left != null) {
      final secs = left.ceil();
      chips.add(_StatChip(
        icon: session.frozen ? Icons.ac_unit_rounded : Icons.timer_rounded,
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
        icon: Icons.shield_rounded,
        color: GameColors.cyan,
        label: 'x${session.shields}',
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
        icon: Icons.diamond_rounded,
        color: GameColors.cyan,
        label: '${session.crystalsCollected}/${setup.crystals.length}',
      ));
    }
    if (setup.gems.isNotEmpty) {
      chips.add(_StatChip(
        icon: Icons.auto_awesome_rounded,
        color: GameColors.pink,
        label: '${session.gemsCollected}/${setup.gems.length}',
      ));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: Column(
        children: [
          Row(
            children: [
              GameIconButton(
                icon: Icons.pause_rounded,
                onPressed: onPause,
                size: 46,
                tooltip: context.l10n.t('paused'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: OutlinedTitle(title, size: 28),
                    ),
                    Text(
                      goal,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameText.label(12.5, color: GameColors.textSoft),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              CoinPill(coins: coins),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < chips.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    chips[i],
                  ],
                  if (session.combo >= 3) ...[
                    const SizedBox(width: 6),
                    _StatChip(
                      icon: Icons.local_fire_department_rounded,
                      color: GameColors.orange,
                      label: 'x${session.combo}',
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: GameProgressBar(
                  value: session.progress,
                  color: accent,
                  height: 14,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${session.painted}/${session.total}',
                style: GameText.label(13),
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
    final chip = Container(
      height: 32,
      padding: const EdgeInsets.only(left: 4, right: 10),
      decoration: BoxDecoration(
        color: warn
            ? GameColors.red.withValues(alpha: 0.35)
            : Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, size: 15, color: GameColors.ink),
          ),
          const SizedBox(width: 5),
          Text(label, style: GameText.title(15)),
          if (caption != null) ...[
            const SizedBox(width: 3),
            Text(caption!, style: GameText.label(11, color: GameColors.textMuted)),
          ],
        ],
      ),
    );
    if (!warn) return chip;
    return _Pulse(child: chip);
  }
}

class _Pulse extends StatefulWidget {
  final Widget child;
  const _Pulse({required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(begin: 1.0, end: 1.1)
          .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}

// ============================================================== controls
class _Controls extends StatelessWidget {
  final GameSession session;
  final int hintStock;
  final int hintCost;
  final VoidCallback onUndo;
  final VoidCallback onHint;
  final VoidCallback onFreeze;
  final VoidCallback onCleanse;
  final VoidCallback onRestart;
  final void Function(Direction d) onMove;

  const _Controls({
    required this.session,
    required this.hintStock,
    required this.hintCost,
    required this.onUndo,
    required this.onHint,
    required this.onFreeze,
    required this.onCleanse,
    required this.onRestart,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final setup = session.setup;
    final rightTop = setup.freezeCards > 0
        ? _ToolButton(
            icon: Icons.ac_unit_rounded,
            label: l10n.t('freeze'),
            color: GameColors.cyan,
            badge: '${session.freezeCards}',
            onPressed: session.freezeCards > 0 && !session.frozen ? onFreeze : null,
          )
        : setup.cleanseCards > 0
            ? _ToolButton(
                icon: Icons.cleaning_services_rounded,
                label: l10n.t('cleanse'),
                color: GameColors.mint,
                badge: '${session.cleanseCards}',
                onPressed: session.cleanseCards > 0 ? onCleanse : null,
              )
            : _ToolButton(
                icon: Icons.help_outline_rounded,
                label: l10n.t('how_to_play').replaceAll('?', ''),
                color: GameColors.purple,
                onPressed: () => showHowToPlay(context),
              );
    final extraCleanse = setup.freezeCards > 0 && setup.cleanseCards > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ToolButton(
                  icon: Icons.undo_rounded,
                  label: l10n.t('undo'),
                  color: GameColors.blue,
                  onPressed: session.path.length > 1 ? onUndo : null,
                ),
                const SizedBox(height: 10),
                _ToolButton(
                  icon: Icons.lightbulb_rounded,
                  label: l10n.t('hint'),
                  color: GameColors.yellow,
                  badge: hintStock > 0 ? (hintStock >= 99 ? '∞' : '$hintStock') : null,
                  costBadge: hintStock > 0 ? null : '$hintCost',
                  onPressed: onHint,
                ),
              ],
            ),
          ),
          _DPad(onMove: onMove),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                rightTop,
                const SizedBox(height: 10),
                if (extraCleanse)
                  _ToolButton(
                    icon: Icons.cleaning_services_rounded,
                    label: l10n.t('cleanse'),
                    color: GameColors.mint,
                    badge: '${session.cleanseCards}',
                    onPressed: session.cleanseCards > 0 ? onCleanse : null,
                  )
                else
                  _ToolButton(
                    icon: Icons.replay_rounded,
                    label: l10n.t('restart'),
                    color: GameColors.pink,
                    onPressed: onRestart,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final String? badge;
  final String? costBadge;
  final VoidCallback? onPressed;

  const _ToolButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
    this.badge,
    this.costBadge,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              GameIconButton(
                icon: icon,
                onPressed: onPressed,
                color: color,
                size: 52,
                iconColor: color.computeLuminance() > 0.5
                    ? GameColors.ink
                    : Colors.white,
                badge: badge,
                tooltip: label,
              ),
              if (costBadge != null)
                Positioned(
                  right: -8,
                  top: -6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: GameColors.ink,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: GameColors.yellow, width: 1.5),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CoinIcon(size: 12),
                        const SizedBox(width: 2),
                        Text(costBadge!, style: GameText.label(11)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GameText.label(11, color: GameColors.textSoft),
          ),
        ],
      ),
    );
  }
}

class _DPad extends StatelessWidget {
  final void Function(Direction d) onMove;
  const _DPad({required this.onMove});

  @override
  Widget build(BuildContext context) {
    const size = 50.0;
    Widget key(IconData icon, Direction d) => SizedBox(
          width: size,
          height: size + 4,
          child: GameButton(
            onPressed: () => onMove(d),
            color: GameColors.panelLight,
            depth: 4,
            radius: 16,
            padding: EdgeInsets.zero,
            child: Icon(icon, size: 34, color: Colors.white),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: SizedBox(
        width: size * 3 + 4,
        height: size * 3 + 8,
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
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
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
      transitionBuilder: (child, anim) => ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: t == null
          ? const SizedBox.shrink()
          : Center(
              key: ValueKey(t.id),
              child: OutlinedTitle(
                t.text,
                size: 34,
                colors: [Colors.white, t.color],
              ),
            ),
    );
  }
}

class _TipBubble extends StatelessWidget {
  final String? text;
  const _TipBubble({required this.text});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween(begin: const Offset(0, 0.4), end: Offset.zero)
            .animate(anim),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: text == null
          ? const SizedBox.shrink()
          : Container(
              key: ValueKey(text),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: GameColors.ink.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: GameColors.yellow, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.tips_and_updates_rounded,
                      color: GameColors.yellow, size: 22),
                  const SizedBox(width: 8),
                  Expanded(child: Text(text!, style: GameText.label(14))),
                ],
              ),
            ),
    );
  }
}

// ============================================================== overlays
/// Solid panel fill for overlays, so the board behind does not show through.
const _overlayGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF4A35B4), GameColors.panel],
);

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
        duration: const Duration(milliseconds: 260),
        builder: (context, t, child) => ColoredBox(
          color: Colors.black.withValues(alpha: 0.55 * t),
          child: child,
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

class _PopIn extends StatelessWidget {
  final Widget child;
  final int delayMs;
  const _PopIn({required this.child}) : delayMs = 0;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + delayMs),
      curve: Interval(delayMs / (420 + delayMs), 1, curve: Curves.easeOutBack),
      builder: (context, t, child) => Transform.scale(
        scale: 0.6 + 0.4 * t,
        child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
      ),
      child: child,
    );
  }
}

IconData _mechanicIcon(Mechanic m) => switch (m) {
      Mechanic.keys => Icons.key_rounded,
      Mechanic.bombs => Icons.local_fire_department_rounded,
      Mechanic.timer => Icons.timer_rounded,
      Mechanic.traps => Icons.change_history_rounded,
      Mechanic.ghost => Icons.blur_on_rounded,
      Mechanic.crystals => Icons.diamond_rounded,
      Mechanic.moveLimit => Icons.directions_walk_rounded,
      Mechanic.oneWay => Icons.double_arrow_rounded,
      Mechanic.portal => Icons.cyclone_rounded,
    };

Color _mechanicColor(Mechanic m) => switch (m) {
      Mechanic.keys => GameColors.yellow,
      Mechanic.bombs => GameColors.orange,
      Mechanic.timer => GameColors.mint,
      Mechanic.traps => GameColors.red,
      Mechanic.ghost => GameColors.purple,
      Mechanic.crystals => GameColors.cyan,
      Mechanic.moveLimit => GameColors.sky,
      Mechanic.oneWay => GameColors.blue,
      Mechanic.portal => GameColors.pink,
    };

class _IntroLayer extends StatelessWidget {
  final String title;
  final String goal;
  final LevelSetup setup;
  final Color accent;
  final VoidCallback onStart;

  const _IntroLayer({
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
    return _Dim(
      onTap: explain ? null : onStart,
      child: _PopIn(
        child: GamePanel(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [GameColors.lightOf(GameColors.panelLight, 0.04), GameColors.panel],
          ),
          borderColor: accent.withValues(alpha: 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: OutlinedTitle(title, size: 40),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.flag_rounded, color: GameColors.yellow, size: 20),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(goal,
                        textAlign: TextAlign.center, style: GameText.title(16)),
                  ),
                ],
              ),
              if (setup.mechanics.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in setup.mechanics)
                      Container(
                        padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 12,
                              backgroundColor: _mechanicColor(m),
                              child: Icon(_mechanicIcon(m),
                                  size: 15, color: GameColors.ink),
                            ),
                            const SizedBox(width: 6),
                            Text(l10n.t('mech_${m.name}'),
                                style: GameText.label(12.5)),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
              if (explain && key != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: GameColors.yellow, width: 2),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: GameColors.red,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(l10n.t('new_mechanic'),
                                style: GameText.title(13)),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(l10n.t('mech_$key'),
                                style: GameText.display(22,
                                    color: GameColors.yellow)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.t('mech_${key}_text'),
                        textAlign: TextAlign.center,
                        style: GameText.body(14.5),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (explain)
                GameButton(
                  onPressed: onStart,
                  width: double.infinity,
                  height: 56,
                  glow: true,
                  child: Text(l10n.t('got_it'),
                      style: GameText.display(24, color: GameColors.ink)),
                )
              else
                Text(l10n.t('tap_to_start'),
                    style: GameText.label(14, color: GameColors.textMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PauseLayer extends StatelessWidget {
  final String title;
  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onHelp;
  final VoidCallback onHome;

  const _PauseLayer({
    required this.title,
    required this.onResume,
    required this.onRestart,
    required this.onHelp,
    required this.onHome,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget button(String text, IconData icon, Color color, VoidCallback onTap) {
      final dark = color.computeLuminance() > 0.5;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GameButton(
          onPressed: onTap,
          color: color,
          width: double.infinity,
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: dark ? GameColors.ink : Colors.white),
              const SizedBox(width: 8),
              Text(text,
                  style: GameText.display(21,
                      color: dark ? GameColors.ink : Colors.white)),
            ],
          ),
        ),
      );
    }

    return _Dim(
      child: _PopIn(
        child: GamePanel(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          gradient: _overlayGradient,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedTitle(l10n.t('paused').toUpperCase(), size: 36),
              Text(title, style: GameText.label(14, color: GameColors.textMuted)),
              const SizedBox(height: 16),
              button(l10n.t('resume'), Icons.play_arrow_rounded,
                  GameColors.yellow, onResume),
              button(l10n.t('restart'), Icons.replay_rounded, GameColors.blue,
                  onRestart),
              button(l10n.t('how_to_play'), Icons.help_outline_rounded,
                  GameColors.purple, onHelp),
              button(l10n.t('home'), Icons.home_rounded, GameColors.pink, onHome),
              const _SoundToggleRow(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoundToggleRow extends ConsumerWidget {
  const _SoundToggleRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final sound = settings?.soundEnabled ?? true;
    final haptics = settings?.hapticsEnabled ?? true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GameIconButton(
            icon: sound ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            color: sound ? GameColors.mint : GameColors.panelDark,
            iconColor: sound ? GameColors.ink : Colors.white,
            tooltip: context.l10n.t('sound'),
            onPressed: () =>
                ref.read(settingsProvider.notifier).setSoundEnabled(!sound),
          ),
          const SizedBox(width: 14),
          GameIconButton(
            icon: haptics ? Icons.vibration_rounded : Icons.phone_android_rounded,
            color: haptics ? GameColors.mint : GameColors.panelDark,
            iconColor: haptics ? GameColors.ink : Colors.white,
            tooltip: context.l10n.t('haptics'),
            onPressed: () =>
                ref.read(settingsProvider.notifier).setHapticsEnabled(!haptics),
          ),
        ],
      ),
    );
  }
}

class _FailLayer extends StatelessWidget {
  final FailReason reason;
  final int coins;
  final int cost;
  final VoidCallback onExtra;
  final VoidCallback onRetry;
  final VoidCallback onHome;

  const _FailLayer({
    required this.reason,
    required this.coins,
    required this.cost,
    required this.onExtra,
    required this.onRetry,
    required this.onHome,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final time = reason == FailReason.time;
    final canBuy = coins >= cost;
    return _Dim(
      child: _PopIn(
        child: GamePanel(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          gradient: _overlayGradient,
          borderColor: GameColors.red.withValues(alpha: 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: GameColors.red,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: GameColors.edgeOf(GameColors.red),
                        offset: const Offset(0, 5)),
                  ],
                ),
                child: Icon(
                  time ? Icons.hourglass_bottom_rounded : Icons.directions_walk_rounded,
                  color: Colors.white,
                  size: 48,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedTitle(
                (time ? l10n.t('time_up') : l10n.t('out_of_moves')).toUpperCase(),
                size: 34,
                colors: const [Colors.white, Color(0xFFFFB3BC)],
              ),
              const SizedBox(height: 16),
              GameButton(
                onPressed: canBuy ? onExtra : null,
                color: GameColors.mint,
                width: double.infinity,
                height: 60,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(time ? l10n.t('extra_time') : l10n.t('extra_moves'),
                        style: GameText.display(21, color: GameColors.ink)),
                    const SizedBox(width: 10),
                    const CoinIcon(size: 22),
                    const SizedBox(width: 4),
                    Text('$cost', style: GameText.display(21, color: GameColors.ink)),
                  ],
                ),
              ),
              if (!canBuy)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(l10n.t('not_enough_coins'),
                      style: GameText.label(12.5, color: GameColors.textMuted)),
                ),
              const SizedBox(height: 12),
              GameButton(
                onPressed: onRetry,
                width: double.infinity,
                height: 56,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.replay_rounded, color: GameColors.ink),
                    const SizedBox(width: 8),
                    Text(l10n.t('retry'),
                        style: GameText.display(21, color: GameColors.ink)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GameButton(
                onPressed: onHome,
                color: GameColors.panelLight,
                width: double.infinity,
                height: 50,
                child: Text(l10n.t('home'), style: GameText.display(19)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WinLayer extends StatefulWidget {
  final _WinData data;
  final GameMode mode;
  final bool lastLevel;
  final VoidCallback onStar;
  final VoidCallback onNext;
  final VoidCallback onReplay;
  final VoidCallback onHome;

  const _WinLayer({
    required this.data,
    required this.mode,
    required this.lastLevel,
    required this.onStar,
    required this.onNext,
    required this.onReplay,
    required this.onHome,
  });

  @override
  State<_WinLayer> createState() => _WinLayerState();
}

class _WinLayerState extends State<_WinLayer> {
  int _shownStars = 0;
  final List<Timer> _timers = [];

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < widget.data.stars; i++) {
      _timers.add(Timer(Duration(milliseconds: 450 + i * 380), () {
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
    final d = widget.data;
    final title = widget.mode == GameMode.daily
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

    Widget stat(IconData icon, String value, String label, Color color) =>
        Expanded(
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              Text(value, style: GameText.title(18)),
              Text(label,
                  style: GameText.label(11, color: GameColors.textMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        );

    Widget bonus(String label, int value, Color color) => Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Expanded(child: Text(label, style: GameText.label(13.5))),
              Text('+$value', style: GameText.title(15, color: color)),
              const SizedBox(width: 4),
              const CoinIcon(size: 16),
            ],
          ),
        );

    return Stack(
      children: [
        _Dim(
          child: _PopIn(
            child: GamePanel(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              gradient: _overlayGradient,
              borderColor: GameColors.yellow.withValues(alpha: 0.8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: OutlinedTitle(title.toUpperCase(), size: 38),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: EdgeInsets.only(
                              bottom: i == 1 ? 14 : 0, left: 4, right: 4),
                          child: AnimatedScale(
                            scale: i < _shownStars ? 1 : 0.75,
                            duration: const Duration(milliseconds: 380),
                            curve: Curves.elasticOut,
                            child: GameStar(
                              filled: i < _shownStars,
                              size: i == 1 ? 74 : 60,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      stat(Icons.directions_walk_rounded, '${d.moves}',
                          l10n.t('moves_label'), GameColors.sky),
                      stat(Icons.timer_rounded,
                          '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                          l10n.t('time'), GameColors.mint),
                      stat(Icons.local_fire_department_rounded,
                          'x${d.bestCombo}', l10n.t('best_combo'),
                          GameColors.orange),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CoinIcon(size: 34),
                        const SizedBox(width: 8),
                        CountUpText(
                          value: d.total,
                          prefix: '+',
                          style: GameText.display(32, color: GameColors.yellow),
                        ),
                      ],
                    ),
                  ),
                  if (d.replay)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(l10n.t('replay_reward'),
                          style: GameText.label(12, color: GameColors.textMuted)),
                    ),
                  if (d.dailyBonus > 0)
                    bonus(l10n.t('daily_bonus'), d.dailyBonus, GameColors.orange),
                  if (d.questCoins > 0)
                    bonus(l10n.t('quest_bonus'), d.questCoins, GameColors.mint),
                  if (d.weeklyCoins > 0)
                    bonus(l10n.t('weekly_bonus'), d.weeklyCoins, GameColors.purple),
                  if (widget.mode == GameMode.daily && d.streak > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.local_fire_department_rounded,
                              color: GameColors.orange),
                          const SizedBox(width: 4),
                          Text(
                            l10n.isTr
                                ? '${d.streak} günlük seri!'
                                : '${d.streak}-day streak!',
                            style: GameText.title(16, color: GameColors.orange),
                          ),
                        ],
                      ),
                    ),
                  for (final badge in d.badges)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${badge.emoji}  ${l10n.t('new_badge')}: ${badge.title}',
                        style: GameText.title(14, color: GameColors.yellow),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (hasNext)
                    GameButton(
                      onPressed: widget.onNext,
                      width: double.infinity,
                      height: 60,
                      glow: true,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.mode == GameMode.endless
                                ? l10n.t('next_stage')
                                : l10n.t('next_level'),
                            style: GameText.display(23, color: GameColors.ink),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.play_arrow_rounded,
                              color: GameColors.ink, size: 30),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: GameButton(
                          onPressed: widget.onReplay,
                          color: GameColors.blue,
                          height: 52,
                          child: const Icon(Icons.replay_rounded,
                              color: Colors.white, size: 28),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GameButton(
                          onPressed: widget.onHome,
                          color: hasNext ? GameColors.pink : GameColors.yellow,
                          height: 52,
                          child: Icon(Icons.home_rounded,
                              color: hasNext ? Colors.white : GameColors.ink,
                              size: 28),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const Positioned.fill(child: IgnorePointer(child: ConfettiBurst())),
      ],
    );
  }
}
