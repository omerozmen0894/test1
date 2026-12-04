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
        loading: () => const Center(child: CircularProgressIndicator()),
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
                const SizedBox(height: 24),
                SectionHeader(_tr(context, 'ROZETLER', 'BADGES')),
                _BadgeGrid(streak: streak),
                const SizedBox(height: 24),
                SectionHeader(_tr(context, 'HEDEFLER', 'GOALS')),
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
              borderColor: unlocked ? GameColors.mint.withValues(alpha: 0.4) : null,
              child: Row(
                children: [
                  GameIconTile(
                    icon: badgeStyle(g.$2.id).$1,
                    color: unlocked ? badgeStyle(g.$2.id).$2 : GameColors.textMuted,
                    size: 40,
                  ),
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
                                  ? _tr(context, 'Tamam', 'Done')
                                  : '${math.min(streak.currentStreak, g.$1)} / ${g.$1}',
                              style: GameText.number(13,
                                  color: unlocked
                                      ? GameColors.mint
                                      : GameColors.textSoft),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        GameProgressBar(
                          value: unlocked ? 1 : progress,
                          height: 4,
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
    final color = hot ? GameColors.orange : GameColors.sky;
    return GamePanel(
      padding: const EdgeInsets.all(18),
      radius: 24,
      glow: hot ? color : null,
      borderColor: color.withValues(alpha: 0.3),
      child: Column(
        children: [
          Row(
            children: [
              AnimatedBuilder(
                animation: _flame,
                builder: (context, child) => Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.1),
                    border: Border.all(color: color.withValues(alpha: 0.5)),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: hot ? 0.2 + _flame.value * 0.25 : 0.1),
                        blurRadius: 26,
                      ),
                    ],
                  ),
                  child: child,
                ),
                child: Icon(
                  hot ? Icons.local_fire_department_rounded : Icons.ac_unit_rounded,
                  color: color,
                  size: 36,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${streak.currentStreak}', style: GameText.display(48)),
                    Text(
                      _tr(context, 'günlük seri', 'day streak'),
                      style: GameText.body(14),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_tr(context, 'EN İYİ', 'BEST'), style: GameText.caps(10)),
                  const SizedBox(height: 4),
                  Text('${streak.bestStreak}', style: GameText.number(26)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (streak.hasCompletedToday)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              decoration: BoxDecoration(
                color: GameColors.mint.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: GameColors.mint.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.check_circle_outline_rounded,
                      color: GameColors.mint, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _tr(context, 'Bugünün bulmacası tamam. Yarın görüşürüz.',
                          'Today\'s puzzle is done. See you tomorrow.'),
                      style: GameText.label(13.5),
                    ),
                  ),
                ],
              ),
            )
          else
            GameButton(
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const DailyScreen()),
              ),
              color: GameColors.orange,
              glow: true,
              width: double.infinity,
              height: 52,
              child: Text(
                _tr(context, 'Seriyi sürdür: günün bulmacası',
                    'Keep it going: puzzle of the day'),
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
          Text(_tr(context, 'SON 4 HAFTA', 'LAST 4 WEEKS'), style: GameText.caps(11)),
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
                      ? GameColors.orange.withValues(alpha: 0.16)
                      : future
                          ? Colors.transparent
                          : Colors.white.withValues(alpha: 0.035),
                  borderRadius: BorderRadius.circular(10),
                  border: isToday
                      ? Border.all(color: GameColors.orange, width: 1.6)
                      : completed
                          ? Border.all(color: GameColors.orange.withValues(alpha: 0.5))
                          : Border.all(color: Colors.white.withValues(alpha: future ? 0.04 : 0.06)),
                ),
                child: Center(
                  child: completed
                      ? const Icon(Icons.local_fire_department_rounded,
                          color: GameColors.orange, size: 17)
                      : Text(
                          '${day.day}',
                          style: GameText.number(12,
                              color: future ? GameColors.textMuted : GameColors.textSoft,
                              weight: FontWeight.w600),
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
        final (icon, color) = badgeStyle(template.id);
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: unlocked
                ? color.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: unlocked
                  ? color.withValues(alpha: 0.55)
                  : Colors.white.withValues(alpha: 0.07),
            ),
            boxShadow: unlocked
                ? [BoxShadow(color: color.withValues(alpha: 0.2), blurRadius: 18)]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GameIconTile(
                icon: icon,
                color: unlocked ? color : GameColors.textMuted,
                size: 40,
              ),
              const SizedBox(height: 8),
              Text(
                _badgeTitle(context, template),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: GameText.label(11.5,
                    color: unlocked ? GameColors.text : GameColors.textMuted),
              ),
              const SizedBox(height: 3),
              if (unlocked)
                Text(_shortDate(context, info.unlockedAt),
                    style: GameText.body(10.5, color: GameColors.textMuted))
              else
                const Icon(Icons.lock_outline_rounded,
                    size: 13, color: GameColors.textMuted),
            ],
          ),
        );
      },
    );
  }
}
