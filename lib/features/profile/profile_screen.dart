import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/game_constants.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/daily_quest_service.dart';
import '../../core/services/progress_service.dart';
import '../../core/services/streak_service.dart';
import '../../core/services/wallet_service.dart';
import '../../core/services/weekly_event_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import '../game/game_provider.dart';
import '../settings/settings_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authStateProvider).valueOrNull;
    final offline = ref.watch(offlineModeProvider);
    final settings = ref.watch(settingsProvider).valueOrNull;
    final completed =
        ref.watch(completedLevelsProvider).valueOrNull ?? const [];
    final stars = ref.watch(levelStarsProvider).valueOrNull ?? const {};
    final streak = ref.watch(streakDataProvider).valueOrNull;
    final coins = ref.watch(coinBalanceProvider).valueOrNull ?? 0;
    final dailyStatus = ref.watch(dailyStatusProvider).valueOrNull;
    final daily = ref.watch(dailyQuestSnapshotProvider).valueOrNull;
    final weekly = ref.watch(weeklyEventSnapshotProvider).valueOrNull;
    final name = user?.displayName?.trim().isNotEmpty == true
        ? user!.displayName!
        : settings?.displayName ?? l10n.t('local_player');
    final totalStars = stars.values.fold<int>(0, (a, b) => a + b);
    final done = completed.map((p) => p.levelNumber).toSet().length;
    final rate = (done / totalCampaignLevels).clamp(0.0, 1.0);
    String tr(String t, String e) => l10n.isTr ? t : e;

    return GameScaffold(
      title: tr('PROFİL', 'PROFILE'),
      accent: GameColors.purple,
      actions: [
        GameIconButton(
          icon: Icons.settings_rounded,
          size: 44,
          tooltip: l10n.t('settings'),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const SettingsScreen())),
        ),
      ],
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                16, 6, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              GamePanel(
                padding: const EdgeInsets.all(18),
                radius: 24,
                glow: GameColors.purple,
                borderColor: GameColors.purple.withValues(alpha: 0.3),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          padding: const EdgeInsets.all(2),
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
                            child: Text(
                              name.isEmpty
                                  ? '?'
                                  : name.characters.first.toUpperCase(),
                              style: GameText.title(26),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GameText.display(22)),
                              Text(
                                offline || user == null
                                    ? l10n.t('offline_note')
                                    : user.isAnonymous
                                        ? l10n.t('guest_account')
                                        : (user.email ?? l10n.t('no_email')),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GameText.body(12.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Text(upperCase(tr('Kampanya', 'Campaign'), l10n.isTr),
                            style: GameText.caps(10.5)),
                        const Spacer(),
                        Text('$done / $totalCampaignLevels',
                            style: GameText.number(13, color: GameColors.textSoft)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    GameProgressBar(value: rate, color: GameColors.purple, height: 5),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.95,
                children: [
                  _ProfileStat(
                    icon: const GameStar(filled: true, size: 30),
                    label: tr('Yıldız', 'Stars'),
                    value: '$totalStars',
                    color: GameColors.gold,
                  ),
                  _ProfileStat(
                    icon: const CoinIcon(size: 30),
                    label: tr('Jeton', 'Coins'),
                    value: '$coins',
                    color: GameColors.orange,
                  ),
                  _ProfileStat(
                    icon: const Icon(Icons.local_fire_department_rounded,
                        color: GameColors.orange, size: 26),
                    label: tr('Seri', 'Streak'),
                    value: '${streak?.currentStreak ?? 0}',
                    color: GameColors.red,
                  ),
                  _ProfileStat(
                    icon: const Icon(Icons.emoji_events_outlined,
                        color: GameColors.purple, size: 26),
                    label: tr('En iyi seri', 'Best streak'),
                    value: '${streak?.bestStreak ?? 0}',
                    color: GameColors.purple,
                  ),
                  _ProfileStat(
                    icon: const Icon(Icons.calendar_today_rounded,
                        color: GameColors.sky, size: 22),
                    label: tr('Günlük', 'Daily'),
                    value: '${dailyStatus?.totalDays ?? 0}',
                    color: GameColors.sky,
                  ),
                  _ProfileStat(
                    icon: const Icon(Icons.military_tech_rounded,
                        color: GameColors.mint, size: 26),
                    label: tr('Rozet', 'Badges'),
                    value: '${streak?.unlockedBadges.length ?? 0}',
                    color: GameColors.mint,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (daily != null)
                _ProgressCard(
                  icon: Icons.bolt_rounded,
                  color: GameColors.yellow,
                  title: l10n.t('daily_quests'),
                  subtitle: tr(
                      '${daily.completedCount}/${daily.totalCount} tamamlandı',
                      '${daily.completedCount}/${daily.totalCount} complete'),
                  ratio: daily.totalCount == 0
                      ? 0
                      : daily.completedCount / daily.totalCount,
                  reward:
                      daily.quests.fold<int>(0, (sum, q) => sum + q.reward),
                ),
              if (weekly != null) ...[
                const SizedBox(height: 10),
                _ProgressCard(
                  icon: Icons.star_outline_rounded,
                  color: GameColors.gold,
                  title: l10n.isTr ? weekly.titleTr : weekly.titleEn,
                  subtitle:
                      '${weekly.progress.clamp(0, weekly.target).toInt()} / ${weekly.target}',
                  ratio: weekly.ratio,
                  reward: weekly.reward,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  final Widget icon;
  final String label;
  final String value;
  final Color color;

  const _ProfileStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(height: 32, child: Center(child: icon)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: GameText.number(22)),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label,
                style: GameText.body(11.5, color: GameColors.textMuted)),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final double ratio;
  final int reward;

  const _ProgressCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.ratio,
    required this.reward,
  });

  @override
  Widget build(BuildContext context) {
    return GamePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: [
              GameIconTile(icon: icon, color: color, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: GameText.title(15)),
                    Text(subtitle, style: GameText.body(12.5, color: GameColors.textMuted)),
                  ],
                ),
              ),
              const CoinIcon(size: 16),
              const SizedBox(width: 5),
              Text('+$reward', style: GameText.number(14, color: GameColors.yellow)),
            ],
          ),
          const SizedBox(height: 10),
          GameProgressBar(
            value: ratio.clamp(0.0, 1.0).toDouble(),
            height: 4,
            color: color,
          ),
        ],
      ),
    );
  }
}
