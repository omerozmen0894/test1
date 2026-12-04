// lib/features/editor/editor_screen.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/maze_generator.dart';
import '../../core/models/maze_model.dart';
import '../../core/models/theme_model.dart';
import '../../core/providers/firebase_status_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/custom_maze_service.dart';
import '../../core/services/sound_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import '../game/game_screen.dart';
import '../game/maze_painter.dart';

enum EditorTool { wall, start, end, eraser }

enum EditorCheck {
  checking,
  solvable,
  noRoute,
  unreachable,
  parity,
  deadEnd,
  tooSmall,
  unknown,
}

final _editorProvider = ChangeNotifierProvider<EditorNotifier>((ref) {
  return EditorNotifier();
});

SolveOutcome _analyzeInBackground(MazeConfig maze) =>
    MazeSolver.analyze(maze, budget: const Duration(seconds: 3));

/// Board being edited plus its live "can this be solved?" check.
class EditorNotifier extends ChangeNotifier {
  int size = 5;
  late Cell start;
  late Cell end;
  final Set<Cell> walls = {};
  EditorTool tool = EditorTool.wall;
  String? title;
  String? savedId;
  bool isPublishing = false;
  bool showSolution = false;

  EditorCheck check = EditorCheck.checking;
  List<Cell>? solution;

  Timer? _debounce;
  int _token = 0;
  bool _disposed = false;

  // Drag painting state: one stroke either adds or removes walls.
  Cell? _lastStrokeCell;
  bool? _strokeAdds;

  EditorNotifier() {
    _resetEnds();
    _scheduleCheck(immediate: true);
  }

  /// Default ends that a wall-free board can always connect with a snake.
  void _resetEnds() {
    start = const Cell(0, 0);
    end = size.isEven ? Cell(size - 1, 0) : Cell(size - 1, size - 1);
  }

  MazeConfig get config => MazeConfig(
        size: size,
        start: start,
        end: end,
        walls: walls.toList(),
        levelNumber: 0,
        isCustom: true,
        customId: savedId,
        solution: solution,
      );

  int get openTiles => size * size - walls.length;

  bool get isSolvable => check == EditorCheck.solvable && solution != null;

  void setSize(int value) {
    if (value == size) return;
    size = value;
    walls.clear();
    savedId = null;
    _resetEnds();
    _changed();
  }

  void setTool(EditorTool value) {
    tool = value;
    notifyListeners();
  }

  void setTitle(String value) {
    title = value;
    notifyListeners();
  }

  void toggleSolution() {
    showSolution = !showSolution;
    notifyListeners();
  }

  void clear() {
    walls.clear();
    _resetEnds();
    _changed();
  }

  void load(SavedMaze maze) {
    size = maze.size;
    start = maze.start;
    end = maze.end;
    walls
      ..clear()
      ..addAll(maze.walls);
    title = maze.title;
    savedId = maze.id;
    showSolution = false;
    _changed();
  }

  // ------------------------------------------------------------ painting
  /// Returns true when the board changed.
  bool beginStroke(Cell cell) {
    _lastStrokeCell = null;
    _strokeAdds = tool == EditorTool.eraser ? false : null;
    return _strokeTo(cell, dragging: false);
  }

  bool continueStroke(Cell cell) => _strokeTo(cell, dragging: true);

  bool _strokeTo(Cell cell, {required bool dragging}) {
    if (cell == _lastStrokeCell) return false;
    if (cell.row < 0 || cell.col < 0 || cell.row >= size || cell.col >= size) {
      return false;
    }
    _lastStrokeCell = cell;
    var changed = false;
    switch (tool) {
      case EditorTool.wall:
      case EditorTool.eraser:
        if (cell == start || cell == end) break;
        // The first wall tile of a stroke decides: add walls or remove them.
        final adds = _strokeAdds ??= !walls.contains(cell);
        changed = adds ? walls.add(cell) : walls.remove(cell);
      case EditorTool.start:
        if (cell == start) break;
        // Dragging never wipes walls or swaps ends; a tap may.
        if (dragging && (cell == end || walls.contains(cell))) break;
        if (cell == end) end = start;
        walls.remove(cell);
        start = cell;
        changed = true;
      case EditorTool.end:
        if (cell == end) break;
        if (dragging && (cell == start || walls.contains(cell))) break;
        if (cell == start) start = end;
        walls.remove(cell);
        end = cell;
        changed = true;
    }
    if (changed) _changed();
    return changed;
  }

  void endStroke() {
    _lastStrokeCell = null;
    _strokeAdds = null;
  }

  // ---------------------------------------------------------- validation
  void _changed() {
    solution = null;
    check = EditorCheck.checking;
    notifyListeners();
    _scheduleCheck();
  }

  void _scheduleCheck({bool immediate = false}) {
    _debounce?.cancel();
    final token = ++_token;
    _debounce = Timer(
      immediate ? Duration.zero : const Duration(milliseconds: 260),
      () => _runCheck(token),
    );
  }

  Future<void> _runCheck(int token) async {
    final maze = config;
    final quick = quickCheck(maze);
    if (quick != null) {
      _finish(token, quick, null);
      return;
    }
    SolveOutcome outcome;
    try {
      outcome = await compute(_analyzeInBackground, maze);
    } catch (_) {
      // Platforms without isolates: solve here with a shorter budget.
      outcome = MazeSolver.analyze(maze,
          budget: const Duration(milliseconds: 900));
    }
    _finish(
      token,
      outcome.solvable
          ? EditorCheck.solvable
          : outcome.timedOut
              ? EditorCheck.unknown
              : EditorCheck.noRoute,
      outcome.route,
    );
  }

  void _finish(int token, EditorCheck result, List<Cell>? route) {
    if (_disposed || token != _token) return;
    check = result;
    solution = route;
    notifyListeners();
  }

  /// Cheap checks that explain why a board cannot work.
  static EditorCheck? quickCheck(MazeConfig maze) {
    final open = maze.openCells.toList();
    if (open.length < 4) return EditorCheck.tooSmall;
    final seen = <Cell>{maze.start};
    final queue = [maze.start];
    while (queue.isNotEmpty) {
      final cur = queue.removeLast();
      for (final d in Direction.values) {
        final next = Cell(cur.row + d.dr, cur.col + d.dc);
        if (maze.isValid(next) && seen.add(next)) queue.add(next);
      }
    }
    if (seen.length != open.length) return EditorCheck.unreachable;

    var dark = 0;
    for (final c in open) {
      if ((c.row + c.col).isEven) dark++;
    }
    final light = open.length - dark;
    final startDark = (maze.start.row + maze.start.col).isEven;
    final endDark = (maze.end.row + maze.end.col).isEven;
    final parityOk = open.length.isOdd
        ? startDark == endDark &&
            (startDark ? dark == light + 1 : light == dark + 1)
        : startDark != endDark && dark == light;
    if (!parityOk) return EditorCheck.parity;

    for (final c in open) {
      if (c == maze.start || c == maze.end) continue;
      var exits = 0;
      for (final d in Direction.values) {
        if (maze.isValid(Cell(c.row + d.dr, c.col + d.dc))) exits++;
      }
      if (exits <= 1) return EditorCheck.deadEnd;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}

// ─── Editor Screen ────────────────────────────────────────────────────────────

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();
  bool _saving = false;

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  AppLocalizations get _l10n => context.l10n;

  void _toast(String text, {bool good = true}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: good ? GameColors.mint : GameColors.red,
        content: Text(text,
            style: GameText.title(14,
                color: good ? GameColors.ink : Colors.white)),
      ));
  }

  String _titleOf(EditorNotifier editor) =>
      editor.title ?? _l10n.t('editor_default_name');

  Future<void> _testPlay(EditorNotifier editor) async {
    if (!editor.isSolvable) return;
    unawaited(ref.read(soundServiceProvider).play(SoundCue.tap));
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GameScreen(level: 0, maze: editor.config),
      ),
    );
  }

  SavedMaze _snapshot(EditorNotifier editor, {bool published = false}) {
    final id = editor.savedId ??
        DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    return SavedMaze(
      id: id,
      title: _titleOf(editor),
      size: editor.size,
      start: editor.start,
      end: editor.end,
      walls: editor.walls.toList(),
      createdAt: DateTime.now(),
      published: published,
      solution: editor.solution,
    );
  }

  Future<void> _save(EditorNotifier editor, {bool published = false}) async {
    if (!editor.isSolvable) return;
    setState(() => _saving = true);
    try {
      final maze = _snapshot(editor, published: published);
      await ref
          .read(customMazeServiceProvider)
          .save(ref.read(currentUidProvider), maze);
      editor.savedId = maze.id;
      ref.invalidate(savedMazesProvider);
      if (!published && mounted) _toast(_l10n.t('editor_saved'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _publish(EditorNotifier editor) async {
    if (!editor.isSolvable || editor.isPublishing) return;
    final user = ref.read(firebaseReadyProvider)
        ? FirebaseAuth.instance.currentUser
        : null;
    if (user == null || ref.read(offlineModeProvider)) {
      _toast(_l10n.t('editor_publish_login'), good: false);
      return;
    }
    editor.isPublishing = true;
    setState(() {});
    try {
      await FirebaseFirestore.instance.collection('custom_levels').add({
        'uid': user.uid,
        'title': _titleOf(editor),
        'size': editor.size,
        'start': editor.start.toMap(),
        'end': editor.end.toMap(),
        'walls': editor.walls.map((w) => w.toMap()).toList(),
        'createdAt': FieldValue.serverTimestamp(),
        'playCount': 0,
        'rating': 0,
        'ratingCount': 0,
      }).timeout(const Duration(seconds: 15));
      await _save(editor, published: true);
      if (mounted) _toast(_l10n.t('editor_published'));
    } catch (_) {
      if (mounted) _toast(_l10n.t('editor_publish_failed'), good: false);
    } finally {
      editor.isPublishing = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _rename(EditorNotifier editor) async {
    final controller = TextEditingController(text: _titleOf(editor));
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GameColors.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(_l10n.t('editor_rename'), style: GameText.title(20)),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 30,
          style: GameText.label(16),
          decoration: InputDecoration(hintText: _l10n.t('editor_name_hint')),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(_l10n.t('ok')),
          ),
        ],
      ),
    );
    controller.dispose();
    final name = result?.trim() ?? '';
    if (name.isNotEmpty) editor.setTitle(name);
  }

  Future<void> _openList(EditorNotifier editor) async {
    unawaited(ref.read(soundServiceProvider).play(SoundCue.tap));
    final picked = await showModalBottomSheet<_ListAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _MyMazesSheet(),
    );
    if (picked == null || !mounted) return;
    editor.load(picked.maze);
    if (picked.play) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GameScreen(
            level: 0,
            maze: picked.maze.toConfig(solution: picked.maze.solution),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(_editorProvider);
    final theme = ref.watch(activeThemeProvider);
    final l10n = context.l10n;
    final wide = MediaQuery.sizeOf(context).width >= 600;

    final board = LayoutBuilder(builder: (context, constraints) {
      final side = constraints.biggest.shortestSide.clamp(200.0, 620.0);
      return Center(
        child: SizedBox.square(
          dimension: side,
          child: _EditorBoard(
            editor: editor,
            theme: theme,
            clock: _clock,
          ),
        ),
      );
    });

    return GameScaffold(
      title: l10n.t('home_editor').toUpperCase(),
      accent: GameColors.mint,
      actions: [
        GameIconButton(
          icon: Icons.folder_open_rounded,
          tooltip: l10n.t('editor_my_mazes'),
          color: GameColors.mint,
          iconColor: GameColors.ink,
          size: 44,
          onPressed: () => _openList(editor),
        ),
      ],
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 640 : 520),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _rename(editor),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _titleOf(editor),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GameText.title(15),
                                ),
                              ),
                              const Icon(Icons.edit_rounded,
                                  size: 16, color: GameColors.textMuted),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final s in const [4, 5, 6, 7, 8])
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: _SizeChip(
                          size: s,
                          selected: s == editor.size,
                          onTap: () {
                            GameHaptics.selection();
                            editor.setSize(s);
                          },
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(child: board),
                const SizedBox(height: 10),
                _StatusBar(editor: editor),
                const SizedBox(height: 10),
                _ToolRow(editor: editor),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: GameButton(
                        onPressed:
                            editor.isSolvable ? () => _testPlay(editor) : null,
                        color: GameColors.mint,
                        glow: editor.isSolvable,
                        height: 54,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.play_arrow_rounded, size: 24),
                              const SizedBox(width: 6),
                              Text(l10n.t('editor_test'),
                                  style: GameText.label(16)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: GameButton(
                        onPressed: editor.isSolvable && !_saving
                            ? () => _save(editor)
                            : null,
                        color: GameColors.sky,
                        variant: GameButtonVariant.glass,
                        height: 54,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.save_outlined, size: 20),
                              const SizedBox(width: 6),
                              Text(l10n.t('editor_save'),
                                  style: GameText.label(15)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: GameButton(
                        onPressed: editor.isSolvable && !editor.isPublishing
                            ? () => _publish(editor)
                            : null,
                        color: GameColors.purple,
                        variant: GameButtonVariant.glass,
                        height: 54,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: editor.isPublishing
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 3, color: Colors.white),
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.public_rounded,
                                        color: Colors.white, size: 22),
                                    const SizedBox(width: 4),
                                    Text(l10n.t('editor_publish'),
                                        style: GameText.title(16)),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Board ───────────────────────────────────────────────────────────────────

class _EditorBoard extends StatelessWidget {
  final EditorNotifier editor;
  final MazeTheme theme;
  final Animation<double> clock;

  const _EditorBoard({
    required this.editor,
    required this.theme,
    required this.clock,
  });

  Cell _cellAt(Offset p, double side) {
    final s = side / editor.size;
    return Cell((p.dy / s).floor(), (p.dx / s).floor());
  }

  @override
  Widget build(BuildContext context) {
    final maze = editor.config;
    final route = editor.showSolution ? editor.solution : null;
    return LayoutBuilder(builder: (context, constraints) {
      final side = constraints.maxWidth;
      void feedback(bool changed) {
        if (changed) GameHaptics.selection();
      }

      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) =>
            feedback(editor.beginStroke(_cellAt(e.localPosition, side))),
        onPointerMove: (e) =>
            feedback(editor.continueStroke(_cellAt(e.localPosition, side))),
        onPointerUp: (_) => editor.endStroke(),
        onPointerCancel: (_) => editor.endStroke(),
        child: AnimatedBuilder(
          animation: clock,
          builder: (context, _) => CustomPaint(
            size: Size.square(side),
            painter: MazePainter(
              gameState: GameState(
                maze: maze,
                path: route ?? [maze.start],
                moveCount: 0,
                isWon: false,
                history: const [],
              ),
              theme: theme,
              time: clock.value * 6,
            ),
          ),
        ),
      );
    });
  }
}

// ─── Status / tools ──────────────────────────────────────────────────────────

class _StatusBar extends StatelessWidget {
  final EditorNotifier editor;
  const _StatusBar({required this.editor});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (IconData icon, Color color, String text) = switch (editor.check) {
      EditorCheck.checking => (
          Icons.hourglass_top_rounded,
          GameColors.textSoft,
          l10n.t('editor_checking')
        ),
      EditorCheck.solvable => (
          Icons.check_circle_rounded,
          GameColors.mint,
          l10n.t('editor_ok').replaceAll('{n}', '${editor.openTiles}')
        ),
      EditorCheck.noRoute => (
          Icons.cancel_rounded,
          GameColors.red,
          l10n.t('editor_no_route')
        ),
      EditorCheck.unreachable => (
          Icons.cancel_rounded,
          GameColors.red,
          l10n.t('editor_unreachable')
        ),
      EditorCheck.parity => (
          Icons.swap_horiz_rounded,
          GameColors.orange,
          l10n.t('editor_parity')
        ),
      EditorCheck.deadEnd => (
          Icons.block_rounded,
          GameColors.orange,
          l10n.t('editor_dead_end')
        ),
      EditorCheck.tooSmall => (
          Icons.grid_off_rounded,
          GameColors.orange,
          l10n.t('editor_too_small')
        ),
      EditorCheck.unknown => (
          Icons.help_rounded,
          GameColors.yellow,
          l10n.t('editor_unknown')
        ),
    };
    return GamePanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      radius: 16,
      color: Colors.black.withValues(alpha: 0.25),
      borderColor: color.withValues(alpha: 0.6),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Text(
                text,
                key: ValueKey(text),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GameText.label(13, color: color),
              ),
            ),
          ),
          if (editor.isSolvable) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: editor.toggleSolution,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: editor.showSolution
                      ? GameColors.mint
                      : Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      editor.showSolution
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      size: 16,
                      color: editor.showSolution
                          ? GameColors.ink
                          : Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      l10n.t('editor_solution'),
                      style: GameText.label(12,
                          color: editor.showSolution
                              ? GameColors.ink
                              : Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  final EditorNotifier editor;
  const _ToolRow({required this.editor});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tools = [
      (EditorTool.wall, Icons.grid_view_rounded, l10n.t('editor_wall')),
      (EditorTool.start, Icons.face_rounded, l10n.t('editor_start')),
      (EditorTool.end, Icons.star_rounded, l10n.t('editor_target')),
      (EditorTool.eraser, Icons.auto_fix_normal_rounded,
          l10n.t('editor_erase')),
    ];
    return Row(
      children: [
        for (final t in tools)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GameButton(
                onPressed: () {
                  GameHaptics.selection();
                  editor.setTool(t.$1);
                },
                color: GameColors.accent,
                variant: t.$1 == editor.tool
                    ? GameButtonVariant.glass
                    : GameButtonVariant.ghost,
                height: 56,
                radius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(t.$2,
                        size: 22,
                        color: t.$1 == editor.tool
                            ? GameColors.accent
                            : GameColors.textSoft),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        t.$3,
                        style: GameText.label(11.5,
                            color: t.$1 == editor.tool
                                ? GameColors.text
                                : GameColors.textSoft),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        GameIconButton(
          icon: Icons.delete_sweep_rounded,
          tooltip: l10n.t('editor_clear'),
          color: GameColors.red,
          size: 52,
          onPressed: () {
            GameHaptics.medium();
            editor.clear();
          },
        ),
      ],
    );
  }
}

class _SizeChip extends StatelessWidget {
  final int size;
  final bool selected;
  final VoidCallback onTap;

  const _SizeChip({
    required this.size,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? GameColors.mint.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? GameColors.mint.withValues(alpha: 0.75)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Text(
          '$size',
          style: GameText.number(16,
              color: selected ? GameColors.text : GameColors.textSoft),
        ),
      ),
    );
  }
}

// ─── My mazes ────────────────────────────────────────────────────────────────

class _ListAction {
  final SavedMaze maze;
  final bool play;
  const _ListAction(this.maze, {required this.play});
}

class _MyMazesSheet extends ConsumerWidget {
  const _MyMazesSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mazes = ref.watch(savedMazesProvider);
    final theme = ref.watch(activeThemeProvider);
    return FractionallySizedBox(
      heightFactor: 0.8,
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
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedTitle(l10n.t('editor_my_mazes'), size: 30),
                const SizedBox(height: 10),
                Expanded(
                  child: mazes.when(
                    loading: () => const Center(
                        child: CircularProgressIndicator(
                            color: GameColors.yellow)),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (list) => list.isEmpty
                        ? Center(
                            child: Text(
                              l10n.t('editor_empty_list'),
                              textAlign: TextAlign.center,
                              style: GameText.body(15),
                            ),
                          )
                        : ListView.separated(
                            itemCount: list.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) => _SavedMazeTile(
                              maze: list[i],
                              theme: theme,
                              onPlay: () => Navigator.pop(
                                  context, _ListAction(list[i], play: true)),
                              onEdit: () => Navigator.pop(
                                  context, _ListAction(list[i], play: false)),
                              onDelete: () async {
                                await ref
                                    .read(customMazeServiceProvider)
                                    .delete(ref.read(currentUidProvider),
                                        list[i].id);
                                ref.invalidate(savedMazesProvider);
                              },
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SavedMazeTile extends StatelessWidget {
  final SavedMaze maze;
  final MazeTheme theme;
  final VoidCallback onPlay;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _SavedMazeTile({
    required this.maze,
    required this.theme,
    required this.onPlay,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final config = maze.toConfig();
    return GamePanel(
      padding: const EdgeInsets.all(10),
      radius: 18,
      color: Colors.black.withValues(alpha: 0.2),
      child: Row(
        children: [
          CustomPaint(
            size: const Size.square(64),
            painter: MazePainter(
              gameState: GameState(
                maze: config,
                path: [config.start],
                moveCount: 0,
                isWon: false,
                history: const [],
              ),
              theme: theme,
              showFace: false,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(maze.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GameText.title(15)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text('${maze.size}×${maze.size}',
                        style: GameText.label(12,
                            color: GameColors.textMuted)),
                    if (maze.published) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: GameColors.purple,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(l10n.t('editor_published_badge'),
                            style: GameText.label(10.5)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          GameIconButton(
            icon: Icons.delete_rounded,
            tooltip: l10n.t('delete'),
            color: GameColors.red,
            size: 38,
            onPressed: onDelete,
          ),
          const SizedBox(width: 6),
          GameIconButton(
            icon: Icons.edit_rounded,
            tooltip: l10n.t('edit'),
            color: GameColors.sky,
            size: 38,
            onPressed: onEdit,
          ),
          const SizedBox(width: 6),
          GameIconButton(
            icon: Icons.play_arrow_rounded,
            tooltip: l10n.t('play'),
            color: GameColors.green,
            size: 44,
            onPressed: onPlay,
          ),
        ],
      ),
    );
  }
}
