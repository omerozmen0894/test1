import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/providers/firebase_status_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/leaderboard_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import 'offline_leaderboard_screen.dart';

String _tr(BuildContext context, String tr, String en) =>
    context.l10n.isTr ? tr : en;

class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(firebaseReadyProvider);
    final tabs = [
      _tr(context, 'Genel', 'All time'),
      _tr(context, 'Günlük', 'Daily'),
      _tr(context, 'Haftalık', 'Weekly'),
      _tr(context, 'Aylık', 'Monthly'),
      _tr(context, 'Sonsuz', 'Endless'),
    ];
    return GameScaffold(
      title: context.l10n.t('home_leaderboard').toUpperCase(),
      accent: GameColors.purple,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            children: [
              // All five tabs stay visible on narrow phones instead of
              // scrolling out of view.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      for (var i = 0; i < tabs.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: _TabChip(
                            label: tabs[i],
                            selected: i == _tab,
                            onTap: () {
                              GameHaptics.selection();
                              setState(() => _tab = i);
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: !ready
                    ? const _OfflineNotice()
                    : switch (_tab) {
                        0 => const _LevelLeaderboard(),
                        1 => const _LevelLeaderboard(
                            period: LeaderboardPeriod.daily),
                        2 => const _LevelLeaderboard(
                            period: LeaderboardPeriod.weekly),
                        3 => const _LevelLeaderboard(
                            period: LeaderboardPeriod.monthly),
                        _ => const _EndlessLeaderboard(),
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? GameColors.purple.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? GameColors.purple.withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label,
              maxLines: 1,
              style: GameText.label(14,
                  color: selected ? GameColors.text : GameColors.textSoft)),
        ),
      ),
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    return _Message(
      icon: Icons.wifi_off_rounded,
      text: _tr(
          context,
          'Çevrimiçi sıralama için internet bağlantısı ve hesap gerekli. Bu cihazdaki skorları yerel sıralamada görebilirsin.',
          'The online ranking needs a connection and an account. See this device\'s scores in the local ranking.'),
      action: GameButton(
        onPressed: () => Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const OfflineLeaderboardScreen()),
        ),
        color: GameColors.sky,
        variant: GameButtonVariant.glass,
        height: 52,
        child: Text(context.l10n.t('home_local'),
            style: GameText.title(17)),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const _Message({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GamePanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                ),
                child: Icon(icon, color: GameColors.textSoft, size: 28),
              ),
              const SizedBox(height: 14),
              Text(text,
                  textAlign: TextAlign.center, style: GameText.body(15)),
              if (action != null) ...[
                const SizedBox(height: 16),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Widget _loading() => const Center(
    child: CircularProgressIndicator());

Widget _error(BuildContext context) => _Message(
      icon: Icons.cloud_off_rounded,
      text: _tr(context, 'Sıralama yüklenemedi. İnternet bağlantını kontrol et.',
          'Could not load the ranking. Check your connection.'),
    );

class _LevelLeaderboard extends ConsumerWidget {
  final LeaderboardPeriod? period;

  const _LevelLeaderboard({this.period});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scores = period == null
        ? ref.watch(globalLeaderboardProvider)
        : ref.watch(periodLeaderboardProvider(period!));
    final me = ref.watch(currentUidProvider);
    return scores.when(
      loading: _loading,
      error: (_, __) => _error(context),
      data: (items) {
        if (items.isEmpty) {
          return _Message(
            icon: Icons.flag_outlined,
            text: period == null
                ? _tr(context, 'Henüz skor yok. İlk sen ol!',
                    'No scores yet. Be the first!')
                : _tr(context, 'Bu dönem için henüz skor yok. İlk sen ol!',
                    'No scores this period yet. Be the first!'),
          );
        }
        return _LeaderboardList(
          items: [
            for (final item in items)
              _RankItem(
                displayName: item.displayName,
                primary: context.l10n.level(item.bestLevel),
                secondary: _tr(context, '${item.totalCompleted} bölüm',
                    '${item.totalCompleted} levels'),
                trailing: context.l10n.moves(item.lastMoves),
                isMe: item.uid == me,
              ),
          ],
        );
      },
    );
  }
}

class _EndlessLeaderboard extends ConsumerWidget {
  const _EndlessLeaderboard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scores = ref.watch(endlessLeaderboardProvider);
    final me = ref.watch(currentUidProvider);
    return scores.when(
      loading: _loading,
      error: (_, __) => _error(context),
      data: (items) {
        if (items.isEmpty) {
          return _Message(
            icon: Icons.all_inclusive_rounded,
            text: _tr(context, 'Sonsuz modda henüz skor yok.',
                'No endless scores yet.'),
          );
        }
        return _LeaderboardList(
          items: [
            for (final item in items)
              _RankItem(
                displayName: item.displayName,
                primary: _tr(context, 'Aşama ${item.bestStage}',
                    'Stage ${item.bestStage}'),
                secondary: _tr(context, '${item.bestSeconds} sn',
                    '${item.bestSeconds} s'),
                trailing: context.l10n.moves(item.bestMoves),
                isMe: item.uid == me,
              ),
          ],
        );
      },
    );
  }
}

class _LeaderboardList extends StatelessWidget {
  final List<_RankItem> items;

  const _LeaderboardList({required this.items});

  @override
  Widget build(BuildContext context) {
    final top = items.take(3).toList();
    final rest = items.skip(3).toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(
          16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (top.isNotEmpty) _Podium(items: top),
        const SizedBox(height: 14),
        for (var i = 0; i < rest.length; i++) ...[
          _RankTile(rank: i + 4, item: rest[i]),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _Podium extends StatelessWidget {
  final List<_RankItem> items;

  const _Podium({required this.items});

  @override
  Widget build(BuildContext context) {
    final ordered = <int>[1, 0, 2]
        .where((index) => index < items.length)
        .map((index) => (rank: index + 1, item: items[index]))
        .toList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final entry in ordered)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _PodiumCard(rank: entry.rank, item: entry.item),
            ),
          ),
      ],
    );
  }
}

class _PodiumCard extends StatelessWidget {
  final int rank;
  final _RankItem item;

  const _PodiumCard({required this.rank, required this.item});

  @override
  Widget build(BuildContext context) {
    final color = switch (rank) {
      1 => GameColors.gold,
      2 => const Color(0xFFB8C4D6),
      _ => const Color(0xFFE08A4B),
    };
    final tall = rank == 1;
    return Column(
      children: [
        Icon(
          rank == 1 ? Icons.workspace_premium_rounded : Icons.military_tech_rounded,
          color: color,
          size: tall ? 30 : 24,
        ),
        const SizedBox(height: 6),
        Container(
          width: tall ? 60 : 48,
          height: tall ? 60 : 48,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 16)],
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: item.isMe ? const Color(0xFF1B2547) : const Color(0xFF111A31),
            ),
            alignment: Alignment.center,
            child: Text(item.initial, style: GameText.title(tall ? 22 : 18)),
          ),
        ),
        const SizedBox(height: 4),
        Text(item.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: GameText.label(13)),
        const SizedBox(height: 6),
        Container(
          height: tall ? 96 : 72,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [GameColors.lightOf(color, 0.12), color],
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            border: item.isMe
                ? Border.all(color: Colors.white, width: 2.5)
                : null,
            boxShadow: [
              BoxShadow(color: GameColors.edgeOf(color), offset: const Offset(0, 5)),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$rank', style: GameText.display(tall ? 34 : 26, color: GameColors.ink)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(item.primary,
                      style: GameText.label(12, color: GameColors.ink)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RankTile extends StatelessWidget {
  final int rank;
  final _RankItem item;

  const _RankTile({required this.rank, required this.item});

  @override
  Widget build(BuildContext context) {
    return GamePanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      radius: 18,
      color: item.isMe
          ? GameColors.pink.withValues(alpha: 0.35)
          : Colors.black.withValues(alpha: 0.22),
      borderColor: item.isMe ? GameColors.pink : null,
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text('$rank',
                textAlign: TextAlign.center,
                style: GameText.display(20, color: GameColors.textSoft)),
          ),
          const SizedBox(width: 8),
          CircleAvatar(
            radius: 18,
            backgroundColor: GameColors.panelLight,
            child: Text(item.initial, style: GameText.title(15)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GameText.label(15)),
                Text('${item.primary} · ${item.secondary}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GameText.body(12)),
              ],
            ),
          ),
          Text(item.trailing, style: GameText.title(13)),
        ],
      ),
    );
  }
}

class _RankItem {
  final String displayName;
  final String primary;
  final String secondary;
  final String trailing;
  final bool isMe;

  const _RankItem({
    required this.displayName,
    required this.primary,
    required this.secondary,
    required this.trailing,
    this.isMe = false,
  });

  String get initial {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }
}
