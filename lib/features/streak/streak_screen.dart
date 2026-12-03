// lib/features/streak/streak_screen.dart
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Badge;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/streak_model.dart';
import '../../core/services/streak_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import '../daily/daily_screen.dart';

String _tr(BuildContext context, String tr, String en) =>
    context.l10n.isTr ? tr : en;

String _badgeTitle(BuildContext context, BadgeInfo badge) {
  if (context.l10n.isTr) return badge.title;
  return switch (badge.id) {
    'streak_3' => '3-Day Streak',
    'streak_7' => 'Week Streak',
    'streak_14' => '2-Week Streak',
    'streak_30' => 'Month Streak',
    'best_week' => 'Week Record',
    'best_month' => 'Month Record',
    _ => badge.title,
  };
}

String _dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _shortDate(BuildContext context, DateTime d) {
  const tr = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${(context.l10n.isTr ? tr : en)[d.month - 1]}';
}

class StreakScreen extends ConsumerWidget {
  const StreakScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streakAsync = ref.watch(streakDataProvider);
    return GameScaffold(
      title: _tr(context, 'SERİ', 'STREAK'),
      accent: GameColors.orange,
      body: streakAsync.when(
        loading: () => const Center(
            child: CircularProgressIndicator(color: GameColors.yellow)),
        error: (e, _) =>
            Center(child: Text('$e', style: GameText.body(14))),
        data: (streak) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                  16, 6, 16, 24 + MediaQuery.paddingOf(context).bottom),
              children: [
                _StreakHero(streak: streak),
                const SizedBox(height: 18),
                _CalendarView(streak: streak),
                const SizedBox(height: 18),
                Text(_tr(context, 'ROZETLER', 'BADGES'),
                    style: GameText.title(16, color: GameColors.textSoft)),
                const SizedBox(height: 10),
                _BadgeGrid(streak: streak),
                const SizedBox(height: 18),
                Text(_tr(context, 'HEDEFLER', 'GOALS'),
                    style: GameText.title(16, color: GameColors.textSoft)),
                const SizedBox(height: 10),
                ..._buildGoals(context, streak),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildGoals(BuildContext context, StreakData streak) {
    final goals = [
      (3, Badge.streak3),
      (7, Badge.streak7),
      (14, Badge.streak14),
      (30, Badge.streak30),
    ];
    return [
      for (final g in goals)
        Builder(builder: (context) {
          final unlocked = streak.unlockedBadges.any((b) => b.id == g.$2.id);
          final progress = (streak.currentStreak / g.$1).clamp(0.0, 1.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GamePanel(
              padding: const EdgeInsets.all(12),
              radius: 18,
              borderColor: unlocked ? GameColors.mint : null,
              child: Row(
                children: [
                  Text(g.$2.emoji, style: const TextStyle(fontSize: 30)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(_badgeTitle(context, g.$2),
                                  style: GameText.label(15)),
                            ),
                            Text(
                              unlocked
                                  ? _tr(context, 'Tamam!', 'Done!')
                                  : '${math.min(streak.currentStreak, g.$1)} / ${g.$1}',
                              style: GameText.title(13,
                                  color: unlocked
                                      ? GameColors.mint
                                      : GameColors.textSoft),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        GameProgressBar(
                          value: unlocked ? 1 : progress,
                          height: 12,
                          color: unlocked ? GameColors.mint : GameColors.orange,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
    ];
  }
}

// ─── Streak Hero ─────────────────────────────────────────────────────────────

class _StreakHero extends StatefulWidget {
  final StreakData streak;
  const _StreakHero({required this.streak});

  @override
  State<_StreakHero> createState() => _StreakHeroState();
}

class _StreakHeroState extends State<_StreakHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flame = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _flame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final streak = widget.streak;
    final hot = streak.currentStreak > 0;
    return GamePanel(
      padding: const EdgeInsets.all(18),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: hot
            ? const [Color(0xFFFFB020), Color(0xFFFF4D5E)]
            : [GameColors.panelLight, GameColors.panel],
      ),
      child: Column(
        children: [
          Row(
            children: [
              AnimatedBuilder(
                animation: _flame,
                builder: (context, child) => Transform.scale(
                  scale: hot ? 1 + _flame.value * 0.12 : 1,
                  child: child,
                ),
                child: Text(hot ? '🔥' : '🧊',
                    style: const TextStyle(fontSize: 64)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedTitle(
                      '${streak.currentStreak}',
                      size: 60,
                      textAlign: TextAlign.left,
                    ),
                    Transform.translate(
                      offset: const Offset(0, -8),
                      child: Text(
                        _tr(context, 'günlük seri', 'day streak'),
                        style: GameText.title(18),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_tr(context, 'En iyi', 'Best'),
                      style: GameText.label(13,
                          color: Colors.white.withValues(alpha: 0.8))),
                  Text('${streak.bestStreak}', style: GameText.display(30)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (streak.hasCompletedToday)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                _tr(context, '✅ Bugünün bulmacası tamam! Yarın görüşürüz.',
                    '✅ Today\'s puzzle is done! See you tomorrow.'),
                textAlign: TextAlign.center,
                style: GameText.label(14),
              ),
            )
          else
            GameButton(
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const DailyScreen()),
              ),
              height: 54,
              child: Text(
                _tr(context, 'Seriyi sürdür: Günlük Bulmaca',
                    'Keep it going: Daily Puzzle'),
                style: GameText.title(17, color: GameColors.ink),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Calendar ────────────────────────────────────────────────────────────────

class _CalendarView extends StatelessWidget {
  final StreakData streak;
  const _CalendarView({required this.streak});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Four full weeks, Monday first, ending with the current week.
    final firstMonday = today.subtract(Duration(days: today.weekday - 1 + 21));
    final days = [
      for (var i = 0; i < 28; i++)
        DateTime(firstMonday.year, firstMonday.month, firstMonday.day + i),
    ];
    final done = streak.completedDays.toSet();
    final labels = context.l10n.isTr
        ? const ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz']
        : const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

    return GamePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr(context, 'SON 4 HAFTA', 'LAST 4 WEEKS'),
              style: GameText.title(15, color: GameColors.textSoft)),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final d in labels)
                Expanded(
                  child: Text(d,
                      textAlign: TextAlign.center,
                      style: GameText.label(12, color: GameColors.textMuted)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemCount: days.length,
            itemBuilder: (ctx, i) {
              final day = days[i];
              final completed = done.contains(_dayKey(day));
              final isToday = day == today;
              final future = day.isAfter(today);
              return Container(
                decoration: BoxDecoration(
                  color: completed
                      ? GameColors.orange
                      : future
                          ? Colors.transparent
                          : Colors.black.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(10),
                  border: isToday
                      ? Border.all(color: GameColors.yellow, width: 2.5)
                      : future
                          ? Border.all(color: Colors.white10)
                          : null,
                  boxShadow: completed
                      ? [
                          BoxShadow(
                              color: GameColors.edgeOf(GameColors.orange),
                              offset: const Offset(0, 3)),
                        ]
                      : null,
                ),
                child: Center(
                  child: completed
                      ? const Text('🔥', style: TextStyle(fontSize: 16))
                      : Text(
                          '${day.day}',
                          style: GameText.label(12,
                              color: future
                                  ? Colors.white24
                                  : GameColors.textSoft),
                        ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─── Badges ──────────────────────────────────────────────────────────────────

class _BadgeGrid extends StatelessWidget {
  final StreakData streak;
  const _BadgeGrid({required this.streak});

  @override
  Widget build(BuildContext context) {
    final allBadges = [
      Badge.streak3,
      Badge.streak7,
      Badge.streak14,
      Badge.streak30,
      Badge.bestWeek,
      Badge.bestMonth,
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.92,
      ),
      itemCount: allBadges.length,
      itemBuilder: (ctx, i) {
        final template = allBadges[i];
        BadgeInfo? info;
        for (final b in streak.unlockedBadges) {
          if (b.id == template.id) info = b;
        }
        final unlocked = info != null;
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            gradient: unlocked
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFE27A), GameColors.gold],
                  )
                : null,
            color: unlocked ? null : Colors.black.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: unlocked ? Colors.white : Colors.white12,
              width: unlocked ? 2 : 1,
            ),
            boxShadow: unlocked
                ? [
                    BoxShadow(
                        color: GameColors.edgeOf(GameColors.gold),
                        offset: const Offset(0, 4)),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Opacity(
                opacity: unlocked ? 1 : 0.25,
                child: Text(template.emoji,
                    style: const TextStyle(fontSize: 30)),
              ),
              const SizedBox(height: 4),
              Text(
                _badgeTitle(context, template),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: GameText.label(12,
                    color: unlocked ? GameColors.ink : GameColors.textMuted),
              ),
              const SizedBox(height: 2),
              if (unlocked)
                Text(_shortDate(context, info.unlockedAt),
                    style: GameText.label(10.5,
                        color: GameColors.ink.withValues(alpha: 0.7)))
              else
                const Icon(Icons.lock_rounded,
                    size: 14, color: GameColors.textMuted),
            ],
          ),
        );
      },
    );
  }
}
