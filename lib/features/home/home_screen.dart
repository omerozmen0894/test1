// lib/features/home/home_screen.dart
import 'dart:async';
import 'dart:math' as math;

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

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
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

    Future<void> open(Widget page) async {
      unawaited(ref.read(soundServiceProvider).play(SoundCue.tap));
      await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      if (!context.mounted) return;
      ref.invalidate(coinBalanceProvider);
      ref.invalidate(levelStarsProvider);
      ref.invalidate(dailyStatusProvider);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: gameOverlayStyle,
      child: Scaffold(
        backgroundColor: GameColors.bgBottom,
        body: GameBackground(
          child: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
                      sliver: SliverList.list(
                        children: [
                          _TopBar(
                            coins: coins,
                            streak: streak?.currentStreak ?? 0,
                            onStreak: () => open(const StreakScreen()),
                            onSettings: () => open(const SettingsScreen()),
                          ),
                          const SizedBox(height: 14),
                          const _Logo(),
                          const SizedBox(height: 16),
                          _PlayButton(
                            level: nextLevel,
                            allDone: allDone,
                            onTap: () => open(GameScreen(level: nextLevel)),
                          ),
                          const SizedBox(height: 14),
                          _DailyCard(
                            done: daily?.doneToday ?? false,
                            streak: streak?.currentStreak ?? 0,
                            onTap: () => open(const DailyScreen()),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _ModeTile(
                                  icon: Icons.all_inclusive_rounded,
                                  label: l10n.t('home_endless'),
                                  color: GameColors.cyan,
                                  onTap: () => open(const GameScreen(
                                      level: 1, endless: true)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _ModeTile(
                                  icon: Icons.sports_esports_rounded,
                                  label: l10n.t('home_multiplayer'),
                                  color: GameColors.red,
                                  onTap: () =>
                                      open(const MultiplayerLobbyScreen()),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _ModeTile(
                                  icon: Icons.edit_rounded,
                                  label: l10n.t('home_editor'),
                                  color: GameColors.mint,
                                  onTap: () => open(const EditorScreen()),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _ModeTile(
                                  icon: Icons.emoji_events_rounded,
                                  label: l10n.t('home_leaderboard'),
                                  color: GameColors.purple,
                                  onTap: () => open(const LeaderboardScreen()),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _ModeTile(
                                  icon: Icons.phone_android_rounded,
                                  label: l10n.t('home_local'),
                                  color: GameColors.sky,
                                  onTap: () =>
                                      open(const OfflineLeaderboardScreen()),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _ModeTile(
                                  icon: Icons.help_rounded,
                                  label: l10n.t('how_to_play').replaceAll('?', ''),
                                  color: GameColors.pink,
                                  onTap: () => showHowToPlay(context),
                                ),
                              ),
                            ],
                          ),
                          if (quests != null) ...[
                            const SizedBox(height: 16),
                            _QuestCard(snapshot: quests),
                          ],
                          if (weekly != null) ...[
                            const SizedBox(height: 12),
                            _WeeklyCard(snapshot: weekly),
                          ],
                          const SizedBox(height: 22),
                          Row(
                            children: [
                              OutlinedTitle(l10n.t('levels').toUpperCase(),
                                  size: 28),
                              const Spacer(),
                              ResourcePill(
                                icon: const GameStar(filled: true, size: 22),
                                label: '$totalStars/${totalCampaignLevels * 3}',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      sliver: SliverList.builder(
                        itemCount: totalCampaignLevels ~/ 10,
                        itemBuilder: (context, zone) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _ZoneCard(
                            zone: zone,
                            completedSet: completedSet,
                            stars: stars,
                            current: nextLevel,
                            onPlay: (level) => open(GameScreen(level: level)),
                          ),
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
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
        PopupMenuButton<String>(
          tooltip: l10n.t('menu'),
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
                const Icon(Icons.person_rounded),
                const SizedBox(width: 10),
                Text(l10n.isTr ? 'Profil' : 'Profile'),
              ]),
            ),
            PopupMenuItem(
              value: 'settings',
              child: Row(children: [
                const Icon(Icons.settings_rounded),
                const SizedBox(width: 10),
                Text(l10n.t('settings')),
              ]),
            ),
            PopupMenuItem(
              value: 'logout',
              child: Row(children: [
                const Icon(Icons.logout_rounded),
                const SizedBox(width: 10),
                Text(l10n.t('logout')),
              ]),
            ),
          ],
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: GameColors.pink,
                  child: Text(
                    name.isEmpty ? 'O' : name.characters.first.toUpperCase(),
                    style: GameText.title(15),
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameText.label(13)),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        ResourcePill(
          icon: const Icon(Icons.local_fire_department_rounded,
              color: GameColors.orange, size: 26),
          label: '$streak',
          onTap: onStreak,
        ),
        const SizedBox(width: 8),
        CoinPill(coins: coins),
        const SizedBox(width: 8),
        GameIconButton(
          icon: Icons.settings_rounded,
          onPressed: onSettings,
          size: 40,
          tooltip: l10n.t('settings'),
        ),
      ],
    );
  }
}

// --------------------------------------------------------------------- logo
class _Logo extends StatefulWidget {
  const _Logo();

  @override
  State<_Logo> createState() => _LogoState();
}

class _LogoState extends State<_Logo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value * math.pi * 2;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: Offset(0, math.sin(t) * 5),
              child: CustomPaint(
                size: const Size(70, 70),
                painter: _MascotPainter(blink: (_c.value % 0.5) < 0.03),
              ),
            ),
            const SizedBox(width: 10),
            Transform.rotate(
              angle: math.sin(t) * 0.02,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const OutlinedTitle('WRAP', size: 50),
                  Transform.translate(
                    offset: const Offset(0, -16),
                    child: const OutlinedTitle(
                      'MAZE',
                      size: 50,
                      colors: [Color(0xFFFFD6EC), GameColors.pink],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MascotPainter extends CustomPainter {
  final bool blink;
  _MascotPainter({required this.blink});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.42;
    canvas.drawCircle(c + const Offset(0, 5), r,
        Paint()..color = Colors.black.withValues(alpha: 0.25));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.45),
          colors: [Color(0xFFC4A5FF), GameColors.purple, Color(0xFF6A3FD6)],
          stops: [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.white);
    for (final side in const [-1.0, 1.0]) {
      final eye = c + Offset(side * r * 0.36, -r * 0.12);
      if (blink) {
        canvas.drawLine(
            eye - Offset(r * 0.16, 0),
            eye + Offset(r * 0.16, 0),
            Paint()
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round
              ..color = GameColors.ink);
        continue;
      }
      canvas.drawOval(
          Rect.fromCenter(center: eye, width: r * 0.42, height: r * 0.5),
          Paint()..color = Colors.white);
      canvas.drawCircle(eye + Offset(r * 0.04, r * 0.05), r * 0.13,
          Paint()..color = GameColors.ink);
      canvas.drawCircle(eye + Offset(-r * 0.02, -r * 0.06), r * 0.05,
          Paint()..color = Colors.white);
    }
    final cheek = Paint()..color = GameColors.pink.withValues(alpha: 0.5);
    canvas.drawCircle(c + Offset(-r * 0.6, r * 0.22), r * 0.13, cheek);
    canvas.drawCircle(c + Offset(r * 0.6, r * 0.22), r * 0.13, cheek);
    final mouth = Path()
      ..moveTo(c.dx - r * 0.2, c.dy + r * 0.28)
      ..quadraticBezierTo(c.dx, c.dy + r * 0.52, c.dx + r * 0.2, c.dy + r * 0.28);
    canvas.drawPath(
        mouth,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = GameColors.ink);
  }

  @override
  bool shouldRepaint(covariant _MascotPainter old) => old.blink != blink;
}

// ------------------------------------------------------------- play button
class _PlayButton extends StatelessWidget {
  final int level;
  final bool allDone;
  final VoidCallback onTap;

  const _PlayButton({
    required this.level,
    required this.allDone,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GameButton(
      onPressed: onTap,
      height: 88,
      depth: 7,
      radius: 28,
      glow: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: GameColors.ink,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.play_arrow_rounded,
                color: GameColors.yellow, size: 40),
          ),
          const SizedBox(width: 14),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.t('play'),
                  style: GameText.display(34, color: GameColors.ink)),
              Transform.translate(
                offset: const Offset(0, -6),
                child: Text(
                  allDone ? l10n.t('replay_final_level') : l10n.level(level),
                  style: GameText.title(15,
                      color: GameColors.ink.withValues(alpha: 0.75)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
    return GestureDetector(
      onTap: onTap,
      child: GamePanel(
        padding: const EdgeInsets.all(14),
        gradient: const LinearGradient(
          colors: [Color(0xFFFF8A3D), Color(0xFFFF4FA3)],
        ),
        borderColor: Colors.white.withValues(alpha: 0.35),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      offset: const Offset(0, 4)),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _monthShort(context, DateTime.now().month),
                    style: GameText.label(11, color: GameColors.red),
                  ),
                  Text('${DateTime.now().day}',
                      style: GameText.display(24, color: GameColors.ink)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('daily_title').toUpperCase(),
                      style: GameText.display(21)),
                  Text(
                    done
                        ? (l10n.isTr
                            ? 'Bugün çözüldü! Yarın yeni bulmaca.'
                            : 'Solved today! New puzzle tomorrow.')
                        : (l10n.isTr
                            ? 'Her gün yeni bulmaca · +40 bonus'
                            : 'A new puzzle every day · +40 bonus'),
                    style: GameText.label(13, color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              children: [
                Icon(
                  done ? Icons.check_circle_rounded : Icons.play_circle_fill_rounded,
                  color: Colors.white,
                  size: 36,
                ),
                if (streak > 0)
                  Text('🔥$streak', style: GameText.title(13)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _monthShort(BuildContext context, int month) {
    const tr = ['OCA', 'ŞUB', 'MAR', 'NİS', 'MAY', 'HAZ', 'TEM', 'AĞU', 'EYL', 'EKİ', 'KAS', 'ARA'];
    const en = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    return (context.l10n.isTr ? tr : en)[month - 1];
  }
}

// --------------------------------------------------------------- mode tile
class _ModeTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ModeTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = color.computeLuminance() > 0.55;
    return GameButton(
      onPressed: onTap,
      color: color,
      height: 92,
      radius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 34, color: dark ? GameColors.ink : Colors.white),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: GameText.title(14,
                  color: dark ? GameColors.ink : Colors.white),
            ),
          ),
        ],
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
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt_rounded, color: GameColors.yellow, size: 26),
              const SizedBox(width: 6),
              Expanded(
                child: Text(l10n.t('daily_quests').toUpperCase(),
                    style: GameText.display(19)),
              ),
              Text('${snapshot.completedCount}/${snapshot.totalCount}',
                  style: GameText.title(15, color: GameColors.textSoft)),
            ],
          ),
          const SizedBox(height: 8),
          for (final quest in snapshot.quests)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(
                    quest.claimed
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: quest.claimed ? GameColors.mint : GameColors.textMuted,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.isTr ? quest.titleTr : quest.titleEn,
                            style: GameText.label(13.5)),
                        const SizedBox(height: 4),
                        GameProgressBar(
                          value: quest.ratio,
                          height: 10,
                          color: quest.claimed ? GameColors.mint : GameColors.yellow,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const CoinIcon(size: 18),
                  const SizedBox(width: 3),
                  Text('${quest.reward}', style: GameText.title(14)),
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
      gradient: LinearGradient(colors: [
        GameColors.purple.withValues(alpha: 0.85),
        GameColors.blue.withValues(alpha: 0.85),
      ]),
      child: Row(
        children: [
          const GameStar(filled: true, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.isTr ? snapshot.titleTr : snapshot.titleEn,
                    style: GameText.title(16)),
                const SizedBox(height: 6),
                GameProgressBar(value: snapshot.ratio, color: GameColors.yellow),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            children: [
              Text('${snapshot.progress.clamp(0, snapshot.target)}/${snapshot.target}',
                  style: GameText.title(15)),
              Row(
                children: [
                  if (snapshot.claimed)
                    const Icon(Icons.check_rounded, color: GameColors.mint, size: 18)
                  else ...[
                    const CoinIcon(size: 16),
                    const SizedBox(width: 2),
                    Text('${snapshot.reward}', style: GameText.label(13)),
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
class _ZoneCard extends StatelessWidget {
  final int zone;
  final Set<int> completedSet;
  final Map<int, int> stars;
  final int current;
  final void Function(int level) onPlay;

  const _ZoneCard({
    required this.zone,
    required this.completedSet,
    required this.stars,
    required this.current,
    required this.onPlay,
  });

  static const _namesTr = [
    'Başlangıç Vadisi',
    'Kristal Geçidi',
    'Kum Fırtınası',
    'Buz Rotası',
    'Portal Şehri',
    'Tuzak Ormanı',
    'Neon Kule',
    'Gölge Labirenti',
    'Lav Arenası',
    'Final Haritası',
  ];
  static const _namesEn = [
    'Starter Valley',
    'Crystal Pass',
    'Sandstorm',
    'Ice Route',
    'Portal City',
    'Trap Forest',
    'Neon Tower',
    'Shadow Maze',
    'Lava Arena',
    'Final Map',
  ];

  bool _locked(int level) => level > 1 && !completedSet.contains(level - 1);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final first = zone * 10 + 1;
    final color = GameColors.zoneColors[zone % GameColors.zoneColors.length];
    final zoneStars = [
      for (var l = first; l < first + 10; l++) stars[l] ?? 0
    ].fold<int>(0, (a, b) => a + b);
    final zoneLocked = _locked(first);
    final names = l10n.isTr ? _namesTr : _namesEn;
    return Opacity(
      opacity: zoneLocked ? 0.6 : 1,
      child: GamePanel(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(GameColors.panel, color, 0.28)!,
            Color.lerp(GameColors.panelDark, color, 0.12)!,
          ],
        ),
        borderColor: color.withValues(alpha: 0.55),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('${l10n.t('world')} ${zone + 1}',
                      style: GameText.title(13, color: GameColors.ink)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(names[zone % names.length],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GameText.title(16)),
                ),
                if (zoneLocked)
                  const Icon(Icons.lock_rounded, color: GameColors.textMuted)
                else ...[
                  const GameStar(filled: true, size: 18),
                  const SizedBox(width: 3),
                  Text('$zoneStars/30', style: GameText.label(13)),
                ],
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, constraints) {
              final w = constraints.maxWidth;
              const rowHeight = 84.0;
              final step = w / 5;
              Offset centerOf(int i) {
                final row = i ~/ 5;
                final col = row.isEven ? i % 5 : 4 - i % 5;
                return Offset(step * (col + 0.5), rowHeight * row + 34);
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
                            for (var i = 0; i < 10; i++)
                              completedSet.contains(first + i)
                          ],
                          color: color,
                        ),
                      ),
                    ),
                    for (var i = 0; i < 10; i++)
                      Positioned(
                        left: centerOf(i).dx - 30,
                        top: centerOf(i).dy - 30,
                        width: 60,
                        height: 80,
                        child: _LevelNode(
                          level: first + i,
                          stars: stars[first + i] ?? 0,
                          completed: completedSet.contains(first + i),
                          locked: _locked(first + i),
                          current: first + i == current,
                          color: color,
                          onTap: () => onPlay(first + i),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _TrailPainter extends CustomPainter {
  final List<Offset> points;
  final List<bool> done;
  final Color color;

  _TrailPainter({required this.points, required this.done, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final paint = Paint()
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke
        ..color = done[i] ? color.withValues(alpha: 0.9) : Colors.black.withValues(alpha: 0.25);
      final path = Path()..moveTo(a.dx, a.dy);
      if ((a.dy - b.dy).abs() > 1) {
        final side = a.dx > size.width / 2 ? 1 : -1;
        path.cubicTo(a.dx + side * 46, a.dy, b.dx + side * 46, b.dy, b.dx, b.dy);
      } else {
        path.lineTo(b.dx, b.dy);
      }
      canvas.drawPath(path, paint);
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
    final face = locked
        ? const Color(0xFF5B4E8C)
        : boss
            ? GameColors.red
            : completed
                ? color
                : current
                    ? GameColors.yellow
                    : GameColors.panelLight;
    final textColor = face.computeLuminance() > 0.5 ? GameColors.ink : Colors.white;
    final node = SizedBox(
      width: 56,
      height: 60,
      child: GameButton(
        onPressed: locked ? null : onTap,
        color: face,
        depth: 5,
        radius: 28,
        padding: EdgeInsets.zero,
        child: locked
            ? const Icon(Icons.lock_rounded, color: Colors.white54, size: 22)
            : boss
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.blur_on_rounded, color: Colors.white, size: 18),
                      Text('$level', style: GameText.title(14)),
                    ],
                  )
                : Text('$level', style: GameText.display(22, color: textColor)),
      ),
    );
    return Column(
      children: [
        current && !locked ? _Bounce(child: node) : node,
        const SizedBox(height: 1),
        if (completed) StarRow(stars: stars, size: 14),
      ],
    );
  }
}

class _Bounce extends StatefulWidget {
  final Widget child;
  const _Bounce({required this.child});

  @override
  State<_Bounce> createState() => _BounceState();
}

class _BounceState extends State<_Bounce> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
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
      builder: (context, child) => Transform.scale(
        scale: 1 + Curves.easeInOut.transform(_c.value) * 0.08,
        child: child,
      ),
      child: widget.child,
    );
  }
}
