// lib/features/home/home_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/game_constants.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/daily_quest_service.dart';
import '../../core/services/progress_service.dart';
import '../../core/services/sound_service.dart';
import '../../core/services/streak_service.dart';
import '../../core/services/wallet_service.dart';
import '../../core/services/weekly_event_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import '../daily/daily_screen.dart';
import '../editor/editor_screen.dart';
import '../game/game_provider.dart';
import '../game/game_screen.dart';
import '../game/how_to_play.dart';
import '../leaderboard/leaderboard_screen.dart';
import '../leaderboard/offline_leaderboard_screen.dart';
import '../multiplayer/multiplayer_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';
import '../streak/streak_screen.dart';
import '../iap/iap_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tr = l10n.isTr;
    final completed = ref.watch(completedLevelsProvider).valueOrNull ?? [];
    final completedSet = {for (final p in completed) p.levelNumber};
    final stars = ref.watch(levelStarsProvider).valueOrNull ?? const {};
    final coins = ref.watch(coinBalanceProvider).valueOrNull ?? 0;
    final streak = ref.watch(streakDataProvider).valueOrNull;
    final daily = ref.watch(dailyStatusProvider).valueOrNull;
    final quests = ref.watch(dailyQuestSnapshotProvider).valueOrNull;
    final weekly = ref.watch(weeklyEventSnapshotProvider).valueOrNull;
    final nextLevel = _nextPlayableLevel(completedSet);
    final allDone = completedSet.length >= totalCampaignLevels;
    final totalStars = stars.values.fold<int>(0, (a, b) => a + b);
    final width = MediaQuery.sizeOf(context).width;
    final pad = width >= 600 ? 28.0 : 16.0;
    final region = GameRegion.forLevel(nextLevel);

    Future<void> open(Widget page) async {
      unawaited(ref.read(soundServiceProvider).play(SoundCue.tap));
      await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      if (!context.mounted) return;
      ref.invalidate(coinBalanceProvider);
      ref.invalidate(levelStarsProvider);
      ref.invalidate(dailyStatusProvider);
    }

    final modes = [
      _Mode(Icons.all_inclusive_rounded, l10n.t('home_endless'),
          tr ? 'Bitmeyen aşamalar' : 'Stages without end', GameColors.cyan,
          () => open(const GameScreen(level: 1, endless: true))),
      _Mode(Icons.bolt_rounded, l10n.t('home_multiplayer'),
          tr ? '2–4 oyuncu, canlı yarış' : '2–4 players, live race', GameColors.red,
          () => open(const MultiplayerLobbyScreen())),
      _Mode(Icons.architecture_rounded, l10n.t('home_editor'),
          tr ? 'Kendi labirentini kur' : 'Build your own maze', GameColors.mint,
          () => open(const EditorScreen())),
      _Mode(Icons.leaderboard_rounded, l10n.t('home_leaderboard'),
          tr ? 'Küresel sıralama' : 'Global rankings', GameColors.purple,
          () => open(const LeaderboardScreen())),
      _Mode(Icons.smartphone_rounded, l10n.t('home_local'),
          tr ? 'Bu cihazdaki skorlar' : 'Scores on this device', GameColors.sky,
          () => open(const OfflineLeaderboardScreen())),
      _Mode(Icons.menu_book_rounded, l10n.t('how_to_play').replaceAll('?', ''),
          tr ? 'Kurallar ve mekanikler' : 'Rules and mechanics', GameColors.yellow,
          () => showHowToPlay(context)),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: gameOverlayStyle,
      child: Scaffold(
        backgroundColor: GameColors.bgBottom,
        body: GameBackground(
          accent: region.accent,
          child: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad, 10, pad, 0),
                      sliver: SliverList.list(
                        children: [
                          _TopBar(
                            coins: coins,
                            streak: streak?.currentStreak ?? 0,
                            onStreak: () => open(const StreakScreen()),
                            onSettings: () => open(const SettingsScreen()),
                          ),
                          const SizedBox(height: 18),
                          _HeroCard(
                            level: nextLevel,
                            allDone: allDone,
                            completedSet: completedSet,
                            stars: stars,
                            onPlay: () => open(GameScreen(level: nextLevel)),
                          ),
                          const SizedBox(height: 12),
                          _DailyCard(
                            done: daily?.doneToday ?? false,
                            streak: streak?.currentStreak ?? 0,
                            onTap: () => open(const DailyScreen()),
                          ),
                          const SizedBox(height: 26),
                          SectionHeader(upperCase(tr ? 'Modlar' : 'Modes', tr)),
                          _ModeGrid(modes: modes),
                          if (quests != null) ...[
                            const SizedBox(height: 26),
                            SectionHeader(
                              upperCase(l10n.t('daily_quests'), tr),
                              trailing: Text(
                                '${quests.completedCount}/${quests.totalCount}',
                                style: GameText.number(12.5, color: GameColors.textSoft),
                              ),
                            ),
                            _QuestCard(snapshot: quests),
                          ],
                          if (weekly != null) ...[
                            const SizedBox(height: 12),
                            _WeeklyCard(snapshot: weekly),
                          ],
                          const SizedBox(height: 26),
                          SectionHeader(
                            upperCase(tr ? 'Bölgeler' : 'Regions', tr),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const GameStar(filled: true, size: 14),
                                const SizedBox(width: 6),
                                Text('$totalStars / ${totalCampaignLevels * 3}',
                                    style: GameText.number(12.5,
                                        color: GameColors.textSoft)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      sliver: SliverList.builder(
                        itemCount: totalCampaignLevels ~/ 10,
                        itemBuilder: (context, zone) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _RegionCard(
                            region: GameRegion.all[zone % GameRegion.all.length],
                            first: zone * 10 + 1,
                            completedSet: completedSet,
                            stars: stars,
                            current: nextLevel,
                            onPlay: (level) => open(GameScreen(level: level)),
                          ),
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 36)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  int _nextPlayableLevel(Set<int> completedSet) {
    for (var level = 1; level <= totalCampaignLevels; level++) {
      if (!completedSet.contains(level)) return level;
    }
    return totalCampaignLevels;
  }
}

// ------------------------------------------------------------------ top bar
class _TopBar extends ConsumerWidget {
  final int coins;
  final int streak;
  final VoidCallback onStreak;
  final VoidCallback onSettings;

  const _TopBar({
    required this.coins,
    required this.streak,
    required this.onStreak,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authStateProvider).valueOrNull;
    final settings = ref.watch(settingsProvider).valueOrNull;
    final name = user?.displayName?.isNotEmpty == true
        ? user!.displayName!
        : (settings?.displayName ?? l10n.t('local_player'));
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<String>(
              tooltip: l10n.t('menu'),
              position: PopupMenuPosition.under,
              onSelected: (value) async {
                if (value == 'settings') onSettings();
                if (value == 'profile') {
                  await Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const ProfileScreen()));
                }
                if (value == 'logout') {
                  await ref.read(offlineModeProvider.notifier).setOfflineMode(false);
                  try {
                    await ref.read(authServiceProvider).signOut();
                  } catch (_) {
                    // No Firebase session to end (offline start-up).
                  }
                  ref.invalidate(authStateProvider);
                  ref.invalidate(completedLevelsProvider);
                  ref.invalidate(streakDataProvider);
                  ref.invalidate(settingsProvider);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  enabled: false,
                  child: Text(name, style: GameText.title(15)),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'profile',
                  child: Row(children: [
                    const Icon(Icons.person_outline_rounded, size: 20),
                    const SizedBox(width: 12),
                    Text(l10n.isTr ? 'Profil' : 'Profile'),
                  ]),
                ),
                PopupMenuItem(
                  value: 'settings',
                  child: Row(children: [
                    const Icon(Icons.tune_rounded, size: 20),
                    const SizedBox(width: 12),
                    Text(l10n.t('settings')),
                  ]),
                ),
                PopupMenuItem(
                  value: 'logout',
                  child: Row(children: [
                    const Icon(Icons.logout_rounded, size: 20),
                    const SizedBox(width: 12),
                    Text(l10n.t('logout')),
                  ]),
                ),
              ],
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Avatar(name: name, size: 38),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GameText.title(14.5),
                        ),
                        Text('WRAP MAZE',
                            style: GameText.caps(8.5).copyWith(letterSpacing: 2.2)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ResourcePill(
          icon: const Icon(Icons.local_fire_department_rounded,
              color: GameColors.orange, size: 19),
          label: '$streak',
          onTap: onStreak,
        ),
        const SizedBox(width: 8),
        CoinPill(coins: coins, onTap: () => openShop(context)),
        const SizedBox(width: 8),
        GameIconButton(
          icon: Icons.tune_rounded,
          onPressed: onSettings,
          size: 38,
          tooltip: l10n.t('settings'),
        ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final double size;
  const _Avatar({required this.name, required this.size});

  @override
  Widget build(BuildContext context) {
    final letter = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(1.5),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [GameColors.cyan, GameColors.purple],
        ),
      ),
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFF111A31),
        ),
        alignment: Alignment.center,
        child: Text(letter, style: GameText.title(size * 0.42)),
      ),
    );
  }
}

// ---------------------------------------------------------------- hero card
class _HeroCard extends StatelessWidget {
  final int level;
  final bool allDone;
  final Set<int> completedSet;
  final Map<int, int> stars;
  final VoidCallback onPlay;

  const _HeroCard({
    required this.level,
    required this.allDone,
    required this.completedSet,
    required this.stars,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tr = l10n.isTr;
    final region = GameRegion.forLevel(level);
    final regionDone = [
      for (var l = region.firstLevel; l <= region.lastLevel; l++)
        if (completedSet.contains(l)) l
    ].length;
    final regionStars = [
      for (var l = region.firstLevel; l <= region.lastLevel; l++) stars[l] ?? 0
    ].fold<int>(0, (a, b) => a + b);
    final boss = level % 10 == 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xF0141D38), Color(0xF00A1022)],
          ),
          border: Border.all(color: region.accent.withValues(alpha: 0.28)),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _HeroArtPainter(region.accent, region.accent2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: region.accent,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: region.accent, blurRadius: 8)],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          upperCase(
                              '${tr ? 'Bölge' : 'Region'} ${region.index + 1} · ${region.name(tr)}',
                              tr),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GameText.caps(10.5, color: region.accent),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    allDone ? (tr ? 'Yolculuk tamam' : 'Journey complete') : l10n.level(level),
                    style: GameText.display(36),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    allDone
                        ? l10n.t('replay_final_level')
                        : boss
                            ? (tr ? 'Bölge sonu: gözcüden kaç' : 'Region finale: escape the sentinel')
                            : region.tagline(tr),
                    style: GameText.body(14),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: GameProgressBar(
                          value: regionDone / 10,
                          color: region.accent,
                          height: 5,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('$regionDone/10',
                          style: GameText.number(12, color: GameColors.textSoft)),
                      const SizedBox(width: 12),
                      const GameStar(filled: true, size: 13),
                      const SizedBox(width: 4),
                      Text('$regionStars',
                          style: GameText.number(12, color: GameColors.textSoft)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  GameButton(
                    onPressed: onPlay,
                    color: region.accent,
                    edgeColor: region.accent2,
                    glow: true,
                    width: double.infinity,
                    height: 56,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.play_arrow_rounded, size: 26),
                        const SizedBox(width: 8),
                        Text(
                          completedSet.isEmpty
                              ? (tr ? 'Oyna' : 'Play')
                              : (tr ? 'Devam et' : 'Continue'),
                          style: GameText.label(17),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Decorative glow and a large faint line in the hero card.
class _HeroArtPainter extends CustomPainter {
  final Color accent;
  final Color accent2;
  _HeroArtPainter(this.accent, this.accent2);

  @override
  void paint(Canvas canvas, Size size) {
    final glowCenter = Offset(size.width * 0.92, size.height * 0.05);
    final r = size.width * 0.75;
    canvas.drawCircle(
      glowCenter,
      r,
      Paint()
        ..shader = RadialGradient(colors: [
          accent.withValues(alpha: 0.26),
          accent.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: glowCenter, radius: r)),
    );
    // A slice of a solved board, top right.
    final s = size.width * 0.085;
    final origin = Offset(size.width - s * 4.6, s * 0.7);
    Offset node(int c, int r) => origin + Offset(c * s, r * s);
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.08);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 4; col++) {
        canvas.drawCircle(node(col, row), s * 0.07, dot);
      }
    }
    const route = [
      (0, 0), (1, 0), (2, 0), (3, 0), (3, 1), (2, 1), (1, 1), (0, 1),
      (0, 2), (1, 2), (2, 2), (3, 2), (3, 3),
    ];
    final path = Path();
    for (var i = 0; i < route.length; i++) {
      final p = node(route[i].$1, route[i].$2);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    final bounds = Rect.fromPoints(node(0, 0), node(3, 3));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.34
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = accent.withValues(alpha: 0.1)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.2),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.12
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = LinearGradient(colors: [
          accent.withValues(alpha: 0.35),
          accent2.withValues(alpha: 0.2),
        ]).createShader(bounds),
    );
    final end = node(3, 3);
    canvas.drawCircle(end, s * 0.16, Paint()..color = Colors.white.withValues(alpha: 0.35));
  }

  @override
  bool shouldRepaint(covariant _HeroArtPainter old) =>
      old.accent != accent || old.accent2 != accent2;
}

// -------------------------------------------------------------- daily card
class _DailyCard extends StatelessWidget {
  final bool done;
  final int streak;
  final VoidCallback onTap;

  const _DailyCard({
    required this.done,
    required this.streak,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tr = l10n.isTr;
    final now = DateTime.now();
    const accent = GameColors.orange;
    return _Pressable(
      onTap: onTap,
      child: GamePanel(
        padding: const EdgeInsets.all(14),
        radius: 22,
        borderColor: accent.withValues(alpha: 0.22),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 58,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: accent.withValues(alpha: 0.1),
                border: Border.all(color: accent.withValues(alpha: 0.4)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_monthShort(tr, now.month),
                      style: GameText.caps(9, color: accent)),
                  const SizedBox(height: 2),
                  Text('${now.day}', style: GameText.number(22)),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr ? 'Günün bulmacası' : 'Puzzle of the day',
                      style: GameText.title(16)),
                  const SizedBox(height: 3),
                  Text(
                    done
                        ? (tr ? 'Bugün çözüldü · yarın yenisi' : 'Solved · new one tomorrow')
                        : (tr ? 'Herkes için aynı bulmaca · +40 jeton' : 'Same puzzle for everyone · +40 coins'),
                    maxLines: 2,
                    style: GameText.body(12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? GameColors.mint.withValues(alpha: 0.14) : accent,
                    border: done
                        ? Border.all(color: GameColors.mint.withValues(alpha: 0.6))
                        : null,
                    boxShadow: done
                        ? null
                        : [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 14)],
                  ),
                  child: Icon(
                    done ? Icons.check_rounded : Icons.play_arrow_rounded,
                    color: done ? GameColors.mint : GameColors.ink,
                    size: 22,
                  ),
                ),
                if (streak > 0) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.local_fire_department_rounded,
                          color: GameColors.orange, size: 13),
                      const SizedBox(width: 2),
                      Text('$streak', style: GameText.number(11.5)),
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _monthShort(bool tr, int month) {
    const trNames = ['OCA', 'ŞUB', 'MAR', 'NİS', 'MAY', 'HAZ', 'TEM', 'AĞU', 'EYL', 'EKİ', 'KAS', 'ARA'];
    const enNames = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    return (tr ? trNames : enNames)[month - 1];
  }
}

/// Scales its child down a little while pressed.
class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _Pressable({required this.child, this.onTap});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapCancel: () => _set(false),
      onTapUp: widget.onTap == null
          ? null
          : (_) {
              _set(false);
              GameHaptics.selection();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? 0.975 : 1,
        duration: const Duration(milliseconds: 100),
        child: widget.child,
      ),
    );
  }
}

// --------------------------------------------------------------- mode grid
class _Mode {
  final IconData icon;
  final String title;
  final String caption;
  final Color color;
  final VoidCallback onTap;
  const _Mode(this.icon, this.title, this.caption, this.color, this.onTap);
}

class _ModeGrid extends StatelessWidget {
  final List<_Mode> modes;
  const _ModeGrid({required this.modes});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < modes.length; i += 2) {
      rows.add(Row(
        children: [
          Expanded(child: _ModeTile(mode: modes[i])),
          const SizedBox(width: 10),
          Expanded(
            child: i + 1 < modes.length ? _ModeTile(mode: modes[i + 1]) : const SizedBox(),
          ),
        ],
      ));
      if (i + 2 < modes.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }
}

class _ModeTile extends StatelessWidget {
  final _Mode mode;
  const _ModeTile({required this.mode});

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: mode.onTap,
      child: GamePanel(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        radius: 18,
        child: Row(
          children: [
            GameIconTile(icon: mode.icon, color: mode.color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mode.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameText.title(14)),
                  const SizedBox(height: 2),
                  Text(mode.caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GameText.body(11, color: GameColors.textMuted)
                          .copyWith(height: 1.25)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- quest card
class _QuestCard extends StatelessWidget {
  final DailyQuestSnapshot snapshot;
  const _QuestCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GamePanel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      radius: 20,
      child: Column(
        children: [
          for (final quest in snapshot.quests)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: quest.claimed
                          ? GameColors.mint.withValues(alpha: 0.16)
                          : Colors.transparent,
                      border: Border.all(
                        color: quest.claimed
                            ? GameColors.mint
                            : Colors.white.withValues(alpha: 0.2),
                        width: 1.5,
                      ),
                    ),
                    child: quest.claimed
                        ? const Icon(Icons.check_rounded, size: 14, color: GameColors.mint)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.isTr ? quest.titleTr : quest.titleEn,
                            style: GameText.label(13.5,
                                color: quest.claimed
                                    ? GameColors.textSoft
                                    : GameColors.text)),
                        const SizedBox(height: 7),
                        GameProgressBar(
                          value: quest.ratio,
                          height: 4,
                          color: quest.claimed ? GameColors.mint : GameColors.yellow,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  const CoinIcon(size: 16),
                  const SizedBox(width: 5),
                  SizedBox(
                    width: 22,
                    child: Text('${quest.reward}', style: GameText.number(13)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WeeklyCard extends StatelessWidget {
  final WeeklyEventSnapshot snapshot;
  const _WeeklyCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GamePanel(
      padding: const EdgeInsets.all(14),
      radius: 20,
      borderColor: GameColors.gold.withValues(alpha: 0.22),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: GameColors.gold.withValues(alpha: 0.1),
              border: Border.all(color: GameColors.gold.withValues(alpha: 0.35)),
            ),
            alignment: Alignment.center,
            child: const GameStar(filled: true, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.isTr ? snapshot.titleTr : snapshot.titleEn,
                    style: GameText.title(14.5)),
                const SizedBox(height: 8),
                GameProgressBar(value: snapshot.ratio, color: GameColors.gold, height: 4),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${snapshot.progress.clamp(0, snapshot.target)}/${snapshot.target}',
                  style: GameText.number(13.5)),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (snapshot.claimed)
                    const Icon(Icons.check_rounded, color: GameColors.mint, size: 16)
                  else ...[
                    const CoinIcon(size: 13),
                    const SizedBox(width: 4),
                    Text('${snapshot.reward}',
                        style: GameText.number(12, color: GameColors.textSoft)),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- level map
class _RegionCard extends StatelessWidget {
  final GameRegion region;
  final int first;
  final Set<int> completedSet;
  final Map<int, int> stars;
  final int current;
  final void Function(int level) onPlay;

  const _RegionCard({
    required this.region,
    required this.first,
    required this.completedSet,
    required this.stars,
    required this.current,
    required this.onPlay,
  });

  bool _locked(int level) => level > 1 && !completedSet.contains(level - 1);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tr = l10n.isTr;
    final accent = region.accent;
    final regionStars = [
      for (var l = first; l < first + 10; l++) stars[l] ?? 0
    ].fold<int>(0, (a, b) => a + b);
    final locked = _locked(first);
    final done = [for (var l = first; l < first + 10; l++) if (completedSet.contains(l)) l]
        .length;

    final header = Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            gradient: locked
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [accent.withValues(alpha: 0.3), region.accent2.withValues(alpha: 0.12)],
                  ),
            color: locked ? Colors.white.withValues(alpha: 0.04) : null,
            border: Border.all(
              color: locked ? Colors.white.withValues(alpha: 0.08) : accent.withValues(alpha: 0.45),
            ),
          ),
          alignment: Alignment.center,
          child: locked
              ? const Icon(Icons.lock_outline_rounded, size: 17, color: GameColors.textMuted)
              : Text('${region.index + 1}', style: GameText.number(15, color: accent)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(region.name(tr),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameText.title(15.5,
                      color: locked ? GameColors.textSoft : GameColors.text)),
              const SizedBox(height: 2),
              Text(
                locked
                    ? (tr
                        ? 'Açmak için ${l10n.level(first - 1)} tamamla'
                        : 'Finish ${l10n.level(first - 1)} to unlock')
                    : region.tagline(tr),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GameText.body(12, color: GameColors.textMuted),
              ),
            ],
          ),
        ),
        if (!locked) ...[
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const GameStar(filled: true, size: 12),
                  const SizedBox(width: 4),
                  Text('$regionStars/30',
                      style: GameText.number(12, color: GameColors.textSoft)),
                ],
              ),
              const SizedBox(height: 3),
              Text('$done/10', style: GameText.number(11, color: GameColors.textMuted)),
            ],
          ),
        ],
      ],
    );

    if (locked) {
      return GamePanel(
        padding: const EdgeInsets.all(14),
        radius: 20,
        color: Colors.white.withValues(alpha: 0.025),
        borderColor: Colors.white.withValues(alpha: 0.06),
        child: header,
      );
    }

    return GamePanel(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      radius: 22,
      borderColor: accent.withValues(alpha: 0.18),
      child: Column(
        children: [
          header,
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, constraints) {
            final w = constraints.maxWidth;
            const rowHeight = 78.0;
            final step = w / 5;
            Offset centerOf(int i) {
              final row = i ~/ 5;
              final col = row.isEven ? i % 5 : 4 - i % 5;
              return Offset(step * (col + 0.5), rowHeight * row + 30);
            }

            return SizedBox(
              height: rowHeight * 2,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _TrailPainter(
                        points: [for (var i = 0; i < 10; i++) centerOf(i)],
                        done: [
                          for (var i = 0; i < 10; i++) completedSet.contains(first + i)
                        ],
                        color: accent,
                        color2: region.accent2,
                      ),
                    ),
                  ),
                  for (var i = 0; i < 10; i++)
                    Positioned(
                      left: centerOf(i).dx - 28,
                      top: centerOf(i).dy - 24,
                      width: 56,
                      height: 72,
                      child: _LevelNode(
                        level: first + i,
                        stars: stars[first + i] ?? 0,
                        completed: completedSet.contains(first + i),
                        locked: _locked(first + i),
                        current: first + i == current,
                        color: accent,
                        onTap: () => onPlay(first + i),
                      ),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _TrailPainter extends CustomPainter {
  final List<Offset> points;
  final List<bool> done;
  final Color color;
  final Color color2;

  _TrailPainter({
    required this.points,
    required this.done,
    required this.color,
    required this.color2,
  });

  Path _segment(Offset a, Offset b, Size size) {
    final path = Path()..moveTo(a.dx, a.dy);
    if ((a.dy - b.dy).abs() > 1) {
      final side = a.dx > size.width / 2 ? 1 : -1;
      path.cubicTo(a.dx + side * 40, a.dy, b.dx + side * 40, b.dy, b.dx, b.dy);
    } else {
      path.lineTo(b.dx, b.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final idle = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..color = Colors.white.withValues(alpha: 0.1);
    final glow = Paint()
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..color = color.withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final lit = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..shader = LinearGradient(colors: [color, color2]).createShader(Offset.zero & size);
    for (var i = 0; i < points.length - 1; i++) {
      final path = _segment(points[i], points[i + 1], size);
      if (done[i] && done[i + 1]) {
        canvas.drawPath(path, glow);
        canvas.drawPath(path, lit);
      } else {
        canvas.drawPath(path, idle);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrailPainter old) =>
      old.done.toString() != done.toString() || old.color != color;
}

class _LevelNode extends StatelessWidget {
  final int level;
  final int stars;
  final bool completed;
  final bool locked;
  final bool current;
  final Color color;
  final VoidCallback onTap;

  const _LevelNode({
    required this.level,
    required this.stars,
    required this.completed,
    required this.locked,
    required this.current,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final boss = level % 10 == 0;
    final ring = boss ? GameColors.red : color;
    Widget node(double glow) {
      final Color fill;
      final Color border;
      if (locked) {
        fill = const Color(0xFF0C1222);
        border = Colors.white.withValues(alpha: 0.08);
      } else if (completed) {
        fill = Color.alphaBlend(ring.withValues(alpha: 0.2), const Color(0xFF0E1528));
        border = ring.withValues(alpha: 0.75);
      } else {
        fill = const Color(0xFF101830);
        border = ring;
      }
      return Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: boss ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: boss ? BorderRadius.circular(14) : null,
          color: fill,
          border: Border.all(color: border, width: current ? 2 : 1.4),
          boxShadow: [
            if (current || completed)
              BoxShadow(
                color: ring.withValues(alpha: current ? 0.25 + glow * 0.35 : 0.18),
                blurRadius: current ? 14 + glow * 10 : 10,
              ),
          ],
        ),
        alignment: Alignment.center,
        child: locked
            ? const Icon(Icons.lock_outline_rounded, color: GameColors.textMuted, size: 17)
            : boss
                ? Icon(Icons.visibility_outlined,
                    size: 20, color: completed ? Colors.white : ring)
                : Text('$level',
                    style: GameText.number(15,
                        color: completed || current ? Colors.white : GameColors.textSoft)),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: locked
          ? null
          : () {
              GameHaptics.selection();
              onTap();
            },
      child: Column(
        children: [
          current && !locked ? _GlowPulse(builder: node) : node(0),
          const SizedBox(height: 5),
          if (completed)
            StarRow(stars: stars, size: 11, spacing: 0.5)
          else if (current && !locked)
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: ring, shape: BoxShape.circle),
            ),
        ],
      ),
    );
  }
}

/// Repeats a soft 0..1..0 glow value.
class _GlowPulse extends StatefulWidget {
  final Widget Function(double t) builder;
  const _GlowPulse({required this.builder});

  @override
  State<_GlowPulse> createState() => _GlowPulseState();
}

class _GlowPulseState extends State<_GlowPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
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
