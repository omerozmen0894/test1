// lib/features/game/how_to_play.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/maze_model.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import 'maze_painter.dart';

Future<void> showHowToPlay(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => const HowToPlaySheet(),
  );
}

class HowToPlaySheet extends StatelessWidget {
  const HowToPlaySheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FractionallySizedBox(
      heightFactor: 0.88,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [GameColors.panelLight, GameColors.panel],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedTitle(l10n.t('how_to_play'), size: 32),
                const SizedBox(height: 10),
                const Center(child: _TutorialDemo()),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      _Line(
                        icon: Icons.brush_rounded,
                        color: GameColors.purple,
                        title: l10n.t('tutorial_paint_title'),
                        text: l10n.t('tutorial_paint_text'),
                      ),
                      _Line(
                        icon: Icons.star_rounded,
                        color: GameColors.orange,
                        title: l10n.t('tutorial_target_title'),
                        text: l10n.t('tutorial_target_text'),
                      ),
                      _Line(
                        icon: Icons.swipe_rounded,
                        color: GameColors.cyan,
                        title: l10n.t('tutorial_controls_title'),
                        text: l10n.t('tutorial_controls_text'),
                      ),
                      _Line(
                        icon: Icons.lightbulb_rounded,
                        color: GameColors.yellow,
                        title: l10n.t('tutorial_hint_title'),
                        text: l10n.t('tutorial_hint_text'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                GameButton(
                  onPressed: () => Navigator.pop(context),
                  height: 58,
                  child: Text(l10n.t('got_it'),
                      style: GameText.display(24, color: GameColors.ink)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String text;

  const _Line({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GamePanel(
        padding: const EdgeInsets.all(12),
        color: Colors.black.withValues(alpha: 0.18),
        radius: 18,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(color: GameColors.edgeOf(color), offset: const Offset(0, 3)),
                ],
              ),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: GameText.title(16)),
                  const SizedBox(height: 2),
                  Text(text, style: GameText.body(13.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TutorialDemo extends ConsumerStatefulWidget {
  const _TutorialDemo();

  @override
  ConsumerState<_TutorialDemo> createState() => _TutorialDemoState();
}

class _TutorialDemoState extends ConsumerState<_TutorialDemo>
    with SingleTickerProviderStateMixin {
  static const _maze = MazeConfig(
    size: 4,
    start: Cell(0, 0),
    end: Cell(3, 0),
    walls: [],
    levelNumber: 0,
  );

  static const _route = [
    Cell(0, 0), Cell(0, 1), Cell(0, 2), Cell(0, 3),
    Cell(1, 3), Cell(1, 2), Cell(1, 1), Cell(1, 0),
    Cell(2, 0), Cell(2, 1), Cell(2, 2), Cell(2, 3),
    Cell(3, 3), Cell(3, 2), Cell(3, 1), Cell(3, 0),
  ];

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(activeThemeProvider);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value * (_route.length + 3);
        final step = t.floor().clamp(0, _route.length - 1);
        final frac = (t - t.floor()).clamp(0.0, 1.0);
        final path = _route.take(step + 1).toList();
        return CustomPaint(
          size: const Size.square(176),
          painter: MazePainter(
            gameState: GameState(
              maze: _maze,
              path: path,
              moveCount: step,
              isWon: step == _route.length - 1,
              history: const [],
            ),
            theme: theme,
            time: _controller.value * 6.4,
            headFrom: step > 0 ? _route[step - 1] : null,
            headProgress: (frac * 4).clamp(0.0, 1.0),
            celebrate: step == _route.length - 1,
          ),
        );
      },
    );
  }
}

/// Small timer helper so callers can delay work without leaking timers.
class DelayedCall {
  Timer? _timer;
  void run(Duration delay, VoidCallback fn) {
    _timer?.cancel();
    _timer = Timer(delay, fn);
  }

  void cancel() => _timer?.cancel();
}
