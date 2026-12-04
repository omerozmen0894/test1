// lib/features/game/game_board.dart
//
// The interactive board: drag a finger to draw the line, swipe anywhere to
// step, tap a painted tile to rewind. Also owns short visual effects.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/maze_model.dart';
import '../../core/models/theme_model.dart';
import '../../core/ui/game_theme.dart';
import 'game_session.dart';
import 'maze_painter.dart';

/// Visual effects that live on the board for a moment.
class BoardEffects {
  final List<BoardParticle> particles = [];
  final _rng = math.Random();
  double shakeStart = -10;
  double shakeStrength = 0;
  Cell? blastCell;
  double blastStart = -10;
  Cell? headFrom;
  double headMoveStart = -10;
  Cell? flashCell;
  double flashStart = -10;

  static const headMoveDuration = 0.085;
  static const flashDuration = 0.42;

  void burst(Cell cell, Color color, double now,
      {int count = 12, double speed = 1.6, bool stars = false}) {
    for (var i = 0; i < count; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      final v = speed * (0.35 + _rng.nextDouble() * 0.75);
      particles.add(BoardParticle(
        x: cell.col + 0.5,
        y: cell.row + 0.5,
        vx: math.cos(a) * v,
        vy: math.sin(a) * v - 0.6,
        color: i.isEven ? color : Color.lerp(color, Colors.white, 0.45)!,
        size: stars ? 0.13 + _rng.nextDouble() * 0.07 : 0.11 + _rng.nextDouble() * 0.07,
        born: now,
        life: 0.5 + _rng.nextDouble() * 0.35,
        star: stars && i % 3 == 0,
      ));
    }
  }

  /// Sparks rising over the whole board when a level is solved.
  void confetti(int size, double now, {Color color = GameColors.accent}) {
    final colors = [color, Colors.white, GameColors.gold, color];
    for (var i = 0; i < 46; i++) {
      particles.add(BoardParticle(
        x: _rng.nextDouble() * size,
        y: size * (0.35 + _rng.nextDouble() * 0.7),
        vx: (_rng.nextDouble() - 0.5) * 0.5,
        vy: -1.4 - _rng.nextDouble() * 1.8,
        color: colors[i % colors.length],
        size: 0.1 + _rng.nextDouble() * 0.08,
        born: now + 0.35 + _rng.nextDouble() * 0.5,
        life: 0.9 + _rng.nextDouble() * 0.7,
        star: i % 4 == 0,
      ));
    }
  }

  void shake(double now, {double strength = 7}) {
    shakeStart = now;
    shakeStrength = strength * 0.6;
  }

  void blast(Cell cell, double now) {
    blastCell = cell;
    blastStart = now;
  }

  void moved(Cell from, double now) {
    headFrom = from;
    headMoveStart = now;
  }

  /// Red flash on a tile that refused a move.
  void flash(Cell cell, double now) {
    flashCell = cell;
    flashStart = now;
  }

  void prune(double now) {
    particles.removeWhere((p) => now - p.born > p.life);
  }

  Offset shakeOffset(double now) {
    final t = now - shakeStart;
    if (t < 0 || t > 0.3) return Offset.zero;
    final decay = 1 - t / 0.3;
    return Offset(math.sin(t * 80) * shakeStrength * decay * decay, 0);
  }

  void clear() {
    particles.clear();
    blastCell = null;
    headFrom = null;
    flashCell = null;
  }
}

/// Open tiles that can no longer be reached from the head. Moves are
/// treated generously (one-way arrows, gates and rubble count as open,
/// portals link both ways, the goal is a dead end) so a warning is never wrong.
Set<Cell> findStrandedCells(GameSession s) {
  final maze = s.maze;
  if (!s.isPlaying || s.painted >= s.total) return const {};
  final portals = s.setup.portals;
  final seen = <Cell>{s.head};
  final queue = <Cell>[s.head];
  while (queue.isNotEmpty) {
    final c = queue.removeLast();
    if (c == maze.end && c != s.head) continue;
    final next = <Cell>[
      for (final d in Direction.values) c.step(d),
      if (portals[c] != null) portals[c]!,
    ];
    for (final nb in next) {
      if (!maze.isValid(nb) || s.isPainted(nb) || seen.contains(nb)) continue;
      seen.add(nb);
      queue.add(nb);
    }
  }
  final out = <Cell>{};
  for (var r = 0; r < maze.size; r++) {
    for (var c = 0; c < maze.size; c++) {
      final cell = Cell(r, c);
      if (maze.isValid(cell) && !s.isPainted(cell) && !seen.contains(cell)) {
        out.add(cell);
      }
    }
  }
  return out;
}

class GameBoard extends StatefulWidget {
  final GameSession session;
  final MazeTheme theme;
  final ValueListenable<double> clock;
  final BoardEffects effects;
  final bool enabled;
  final bool celebrate;
  final void Function(List<GameEvent> events) onEvents;

  const GameBoard({
    super.key,
    required this.session,
    required this.theme,
    required this.clock,
    required this.effects,
    required this.onEvents,
    this.enabled = true,
    this.celebrate = false,
  });

  @override
  State<GameBoard> createState() => _GameBoardState();
}

enum _DragMode { none, draw, swipe }

class _GameBoardState extends State<GameBoard> {
  int? _pointer;
  _DragMode _mode = _DragMode.none;
  Cell? _lastCell;
  Offset _swipeAccum = Offset.zero;
  bool _swipeMoved = false;
  double _side = 1;

  // Presentation state that follows the session.
  final Map<Cell, double> _litAt = {};
  final List<Cell> _known = [];
  Object? _boardId;
  double? _introStart;
  double? _celebrateStart;
  Set<Cell> _stranded = const {};
  int _strandedKey = -1;

  GameSession get _session => widget.session;

  static const _introDuration = 0.75;

  /// Keeps [_litAt] in step with the line: new tiles get the current time,
  /// tiles that left the line are forgotten.
  void _syncLine(List<Cell> path, double now) {
    var same = 0;
    final limit = math.min(path.length, _known.length);
    while (same < limit && path[same] == _known[same]) {
      same++;
    }
    for (var i = same; i < _known.length; i++) {
      _litAt.remove(_known[i]);
    }
    _known.removeRange(same, _known.length);
    for (var i = same; i < path.length; i++) {
      _known.add(path[i]);
      // Tiles present when the board opens light up without a flash.
      _litAt[path[i]] = _introStart == now ? -10 : now;
    }
  }

  Cell? _cellAt(Offset local) {
    final n = _session.maze.size;
    final s = _side / n;
    if (local.dx < 0 || local.dy < 0 || local.dx >= _side || local.dy >= _side) {
      return null;
    }
    return Cell((local.dy / s).floor().clamp(0, n - 1),
        (local.dx / s).floor().clamp(0, n - 1));
  }

  /// Only switch tiles once the finger is well inside the next one, so
  /// diagonal wobble near corners does not trigger wrong moves.
  bool _wellInside(Offset local, Cell cell) {
    final s = _side / _session.maze.size;
    final cx = (cell.col + 0.5) * s;
    final cy = (cell.row + 0.5) * s;
    return (local.dx - cx).abs() < s * 0.42 && (local.dy - cy).abs() < s * 0.42;
  }

  void _emit(List<GameEvent> events) {
    if (events.isNotEmpty) widget.onEvents(events);
  }

  void _down(PointerDownEvent e) {
    if (!widget.enabled || _pointer != null) return;
    _pointer = e.pointer;
    _swipeAccum = Offset.zero;
    _swipeMoved = false;
    final cell = _cellAt(e.localPosition);
    if (cell == null) {
      _mode = _DragMode.swipe;
      return;
    }
    final s = _session;
    if (cell == s.head) {
      _mode = _DragMode.draw;
      _lastCell = cell;
    } else if (s.isPainted(cell)) {
      _mode = _DragMode.draw;
      _lastCell = cell;
      _emit(s.touch(cell));
    } else if (s.head.isAdjacentTo(cell)) {
      _mode = _DragMode.draw;
      _lastCell = cell;
      _emit(s.touch(cell));
    } else {
      _mode = _DragMode.swipe;
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || !widget.enabled) return;
    if (_mode == _DragMode.draw) {
      final cell = _cellAt(e.localPosition);
      if (cell == null || cell == _lastCell) return;
      if (!_wellInside(e.localPosition, cell)) return;
      _lastCell = cell;
      _emit(_session.dragTo(cell));
    } else if (_mode == _DragMode.swipe) {
      _swipeAccum += e.delta;
      final threshold = math.max(22.0, _side / _session.maze.size * 0.55);
      if (_swipeAccum.distance >= threshold) {
        _emit(_session.move(_directionOf(_swipeAccum)));
        _swipeAccum = Offset.zero;
        _swipeMoved = true;
      }
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    if (_mode == _DragMode.swipe && !_swipeMoved && _swipeAccum.distance > 12) {
      _emit(_session.move(_directionOf(_swipeAccum)));
    }
    _pointer = null;
    _mode = _DragMode.none;
    _lastCell = null;
  }

  Direction _directionOf(Offset d) {
    if (d.dx.abs() > d.dy.abs()) {
      return d.dx > 0 ? Direction.right : Direction.left;
    }
    return d.dy > 0 ? Direction.down : Direction.up;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final side = math.min(constraints.maxWidth, constraints.maxHeight);
      _side = side;
      final light = widget.theme.pathColor;
      return Center(
        child: SizedBox(
          width: side,
          height: side,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: ValueListenableBuilder<double>(
              valueListenable: widget.clock,
              builder: (context, now, _) {
                final fx = widget.effects;
                final s = _session;
                if (!identical(_boardId, s.setup)) {
                  _boardId = s.setup;
                  _introStart = now;
                  _known.clear();
                  _litAt.clear();
                  _celebrateStart = null;
                  _strandedKey = -1;
                }
                _syncLine(s.path, now);
                final won = widget.celebrate || s.status == SessionStatus.won;
                if (won) {
                  _celebrateStart ??= now;
                } else {
                  _celebrateStart = null;
                }
                final key = Object.hash(s.path.length, s.head, s.status);
                if (key != _strandedKey) {
                  _strandedKey = key;
                  _stranded = findStrandedCells(s);
                }
                final intro = _introStart == null
                    ? 1.0
                    : ((now - _introStart!) / _introDuration).clamp(0.0, 1.0);
                final headT = ((now - fx.headMoveStart) /
                        BoardEffects.headMoveDuration)
                    .clamp(0.0, 1.0);
                final blastT = ((now - fx.blastStart) / 0.55).clamp(0.0, 1.0);
                final flashT = ((now - fx.flashStart) / BoardEffects.flashDuration)
                    .clamp(0.0, 1.0);
                final setup = s.setup;
                final radius = math.max(12.0, side / s.maze.size * 0.34);
                return Transform.translate(
                  offset: fx.shakeOffset(now),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius),
                      boxShadow: [
                        BoxShadow(
                          color: light.withValues(alpha: won ? 0.32 : 0.14),
                          blurRadius: won ? 48 : 36,
                          spreadRadius: -6,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.55),
                          blurRadius: 30,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size.square(side),
                        isComplex: true,
                        willChange: true,
                        painter: MazePainter(
                          gameState: GameState(
                            maze: s.maze,
                            path: s.path,
                            moveCount: s.moves,
                            isWon: s.status == SessionStatus.won,
                            history: const [],
                          ),
                          theme: widget.theme,
                          time: now,
                          bonusCells: {
                            for (final c in setup.shields)
                              if (!s.usedPickups.contains(c)) c
                          },
                          timeBonusCells: {
                            for (final c in setup.timeBonus)
                              if (!s.usedPickups.contains(c)) c
                          },
                          gemCells: setup.gems.toSet(),
                          keyCells: setup.keys.toSet(),
                          gateCells: setup.gates.toSet(),
                          gatesLocked: !s.gatesOpen,
                          crystals: setup.crystals,
                          crystalsCollected: s.crystalsCollected,
                          unstableCells: {
                            for (final b in setup.bombs)
                              if (s.isBombLive(b)) b
                          },
                          rubbleCells: {
                            for (final r in setup.rubble.keys)
                              if (s.isRubble(r)) r
                          },
                          trapCells: setup.traps.keys.toSet(),
                          trapLevels: {
                            for (final t in setup.traps.keys) t: s.trapLevel(t)
                          },
                          disabledTraps: s.disabledTraps,
                          portalPairs: setup.portals,
                          oneWayCells: setup.oneWay,
                          enemy: s.ghost,
                          ghostStunned: s.ghostStun > 0,
                          frozen: s.frozen,
                          hintCells: s.hintCells,
                          headFrom: fx.headFrom,
                          headProgress: headT,
                          blastCell: fx.blastCell,
                          blastProgress: blastT,
                          flashCell: fx.flashCell,
                          flashProgress: flashT,
                          particles: fx.particles,
                          celebrate: won,
                          litAt: _litAt,
                          introProgress: intro,
                          celebrateTime: _celebrateStart == null
                              ? -1
                              : now - _celebrateStart!,
                          strandedCells: _stranded,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
    });
  }
}

/// Keyboard arrows (desktop, web, emulators).
class BoardKeyboard extends StatelessWidget {
  final Widget child;
  final void Function(Direction d) onMove;
  final VoidCallback onUndo;

  const BoardKeyboard({
    super.key,
    required this.child,
    required this.onMove,
    required this.onUndo,
  });

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        final dir = switch (key) {
          LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.keyW => Direction.up,
          LogicalKeyboardKey.arrowDown ||
          LogicalKeyboardKey.keyS =>
            Direction.down,
          LogicalKeyboardKey.arrowLeft ||
          LogicalKeyboardKey.keyA =>
            Direction.left,
          LogicalKeyboardKey.arrowRight ||
          LogicalKeyboardKey.keyD =>
            Direction.right,
          _ => null,
        };
        if (dir != null) {
          onMove(dir);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.backspace ||
            key == LogicalKeyboardKey.keyZ) {
          onUndo();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}
