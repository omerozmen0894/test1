// lib/features/leaderboard/offline_leaderboard_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/progress_model.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/offline_leaderboard_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';

final _offlineScoresProvider = FutureProvider<List<OfflineScore>>((ref) async {
  return ref.watch(offlineLeaderboardProvider).getTopScores();
});

String _tr(BuildContext context, String tr, String en) =>
    context.l10n.isTr ? tr : en;

String _when(BuildContext context, DateTime d) {
  const tr = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final local = d.toLocal();
  final month = (context.l10n.isTr ? tr : en)[local.month - 1];
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.day} $month, ${two(local.hour)}:${two(local.minute)}';
}

class OfflineLeaderboardScreen extends ConsumerWidget {
  const OfflineLeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scoresAsync = ref.watch(_offlineScoresProvider);
    final myName = ref.watch(settingsProvider).valueOrNull?.displayName;

    return GameScaffold(
      title: _tr(context, 'YEREL SIRALAMA', 'LOCAL RANKING'),
      accent: GameColors.sky,
      actions: [
        GameIconButton(
          icon: Icons.delete_sweep_rounded,
          tooltip: _tr(context, 'Temizle', 'Clear'),
          color: GameColors.red,
          size: 44,
          onPressed: () => _confirmClear(context, ref),
        ),
      ],
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: GamePanel(
                  padding: const EdgeInsets.all(12),
                  radius: 16,
                  color: Colors.black.withValues(alpha: 0.22),
                  child: Row(
                    children: [
                      const Icon(Icons.wifi_off_rounded,
                          color: GameColors.sky, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _tr(
                              context,
                              'İnternet olmadan da çalışır. Bu cihazda oynayan herkes burada.',
                              'Works offline. Everyone who plays on this device shows up here.'),
                          style: GameText.body(13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: scoresAsync.when(
                  loading: () => const Center(
                      child:
                          CircularProgressIndicator(color: GameColors.yellow)),
                  error: (e, _) => Center(
                      child: Text('$e', style: GameText.body(14))),
                  data: (scores) {
                    if (scores.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: GamePanel(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const GameIconTile(
                                    icon: Icons.emoji_events_outlined,
                                    color: GameColors.gold,
                                    size: 56),
                                const SizedBox(height: 8),
                                Text(
                                    _tr(context, 'Henüz kayıt yok',
                                        'No scores yet'),
                                    style: GameText.title(18)),
                                const SizedBox(height: 4),
                                Text(
                                  _tr(context,
                                      'Bölümleri tamamla ve ilk sıraya gir!',
                                      'Clear levels and take first place!'),
                                  textAlign: TextAlign.center,
                                  style: GameText.body(14),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: EdgeInsets.fromLTRB(16, 0, 16,
                          24 + MediaQuery.paddingOf(context).bottom),
                      itemCount: scores.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) => _ScoreTile(
                        rank: i + 1,
                        score: scores[i],
                        isMe: myName != null &&
                            scores[i].displayName == myName,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr(context, 'Sıralamayı temizle', 'Clear ranking')),
        content: Text(_tr(context, 'Tüm yerel kayıtlar silinecek. Emin misin?',
            'All local scores will be deleted. Are you sure?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: GameColors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(_tr(context, 'Temizle', 'Clear')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(offlineLeaderboardProvider).clearAll();
    ref.invalidate(_offlineScoresProvider);
  }
}

class _ScoreTile extends StatelessWidget {
  final int rank;
  final OfflineScore score;
  final bool isMe;

  const _ScoreTile({
    required this.rank,
    required this.score,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final medal = switch (rank) {
      1 => GameColors.gold,
      2 => const Color(0xFFB8C4D6),
      3 => const Color(0xFFE08A4B),
      _ => null,
    };
    final name = score.displayName.trim();
    return GamePanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      radius: 18,
      color: isMe
          ? GameColors.accent.withValues(alpha: 0.08)
          : Colors.white.withValues(alpha: 0.03),
      borderColor: isMe
          ? GameColors.accent.withValues(alpha: 0.5)
          : medal?.withValues(alpha: 0.35),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: medal != null
                ? Icon(Icons.military_tech_rounded, color: medal, size: 26)
                : Text('$rank',
                    textAlign: TextAlign.center,
                    style: GameText.display(20, color: GameColors.textSoft)),
          ),
          const SizedBox(width: 8),
          CircleAvatar(
            radius: 19,
            backgroundColor: isMe ? GameColors.pink : GameColors.panelLight,
            child: Text(
              name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: GameText.title(16),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.isEmpty ? '?' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GameText.label(15)),
                Text(_when(context, score.recordedAt),
                    style: GameText.body(11.5, color: GameColors.textMuted)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${score.totalCompleted}', style: GameText.number(18)),
                  const SizedBox(width: 3),
                  Text(_tr(context, 'bölüm', 'levels'),
                      style: GameText.label(11, color: GameColors.textMuted)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.local_fire_department_rounded,
                      color: GameColors.orange, size: 13),
                  const SizedBox(width: 3),
                  Text('${score.bestStreak}',
                      style: GameText.number(12, color: GameColors.textSoft)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
