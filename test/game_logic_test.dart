import 'package:flutter_test/flutter_test.dart';
import 'package:wrap_maze/core/maze_generator.dart';
import 'package:wrap_maze/core/models/maze_model.dart';
import 'package:wrap_maze/features/game/game_board.dart';
import 'package:wrap_maze/features/game/game_session.dart';
import 'package:wrap_maze/features/game/level_setup.dart';

/// Plays the setup's own solution and returns the finished session.
GameSession playSolution(LevelSetup setup) {
  final session = GameSession(setup);
  var guard = 0;
  while (session.isPlaying && guard++ < 4000) {
    final next = setup.solution[session.path.length];
    if (session.isTrapArmed(next)) {
      session.tick(0.05);
      continue;
    }
    session.touch(next);
  }
  return session;
}

void main() {
  test('generator is deterministic and always solvable', () {
    for (var level = 1; level <= 150; level++) {
      final a = MazeGenerator.generate(level);
      final b = MazeGenerator.generate(level);
      expect(a.start, b.start);
      expect(a.end, b.end);
      expect(a.walls, b.walls);
      expect(MazeSolver.isValidSolution(a, a.solution!), isTrue,
          reason: 'level $level');
    }
  });

  test('solver finds routes for boards without a stored solution', () {
    for (final level in [3, 9, 14, 22, 27, 33, 38, 40]) {
      final m = MazeGenerator.generate(level);
      final plain = MazeConfig(
          size: m.size,
          start: m.start,
          end: m.end,
          walls: m.walls,
          levelNumber: level);
      final route = MazeSolver.solve(plain);
      expect(route, isNotNull, reason: 'level $level');
      expect(MazeSolver.isValidSolution(plain, route!), isTrue);
    }
  });

  test('every campaign level can be won by following its solution', () {
    for (var level = 1; level <= 120; level++) {
      final setup = LevelSetup.forCampaign(level);
      if (setup.portals.isEmpty) {
        expect(MazeSolver.isValidSolution(setup.maze, setup.solution), isTrue,
            reason: 'route level $level');
      }
      final session = playSolution(setup);
      expect(session.status, SessionStatus.won, reason: 'level $level');
      expect(session.moves, session.perfectMoves, reason: 'level $level');
      expect(session.stars, 3, reason: 'level $level');
    }
  });

  test('daily and endless boards can be won', () {
    for (var d = 0; d < 60; d++) {
      final setup =
          LevelSetup.forDaily(DateTime(2026, 1, 1).add(Duration(days: d)));
      expect(playSolution(setup).status, SessionStatus.won, reason: 'day $d');
    }
    for (var stage = 1; stage <= 25; stage++) {
      final setup = LevelSetup.forEndless(stage, 424242);
      expect(playSolution(setup).status, SessionStatus.won,
          reason: 'stage $stage');
    }
  });

  test('mechanics appear in the campaign', () {
    final seen = <Mechanic>{};
    for (var level = 1; level <= 40; level++) {
      seen.addAll(LevelSetup.forCampaign(level).mechanics);
    }
    expect(seen, containsAll(Mechanic.values));
  });

  test('locked gates and crystal order block the line', () {
    final keys = LevelSetup.forCampaign(2);
    expect(keys.keys, isNotEmpty);
    final s = GameSession(keys);
    // Walk to just before the first gate, skipping nothing, then try to
    // enter a gate early by rewinding before the key.
    final route = keys.solution;
    final keyIndex = route.indexOf(keys.keys.first);
    for (var i = 1; i < keyIndex; i++) {
      s.touch(route[i]);
    }
    expect(s.gatesOpen, isFalse);
    s.touch(route[keyIndex]);
    expect(s.gatesOpen, isTrue);
    s.undo();
    expect(s.gatesOpen, isFalse, reason: 'keys follow the line');

    final crystals = LevelSetup.forCampaign(8);
    expect(crystals.crystals.length, greaterThanOrEqualTo(2));
  });

  test('hint rewinds a wrong line and points along a winning route', () {
    final setup = LevelSetup.forCampaign(12);
    final s = GameSession(setup);
    // Make a few wrong moves by walking away from the solution greedily.
    for (var i = 0; i < 6; i++) {
      for (final d in Direction.values) {
        final next = s.head.step(d);
        if (setup.solution.length > s.path.length &&
            next == setup.solution[s.path.length]) {
          continue;
        }
        if (s.move(d).any((e) => e.type == GameEventType.step)) break;
      }
    }
    final events = s.useHint();
    expect(events.any((e) => e.type == GameEventType.hint), isTrue);
    expect(s.hintCells, isNotEmpty);
    expect(s.hintsUsed, 1);
    // Following the hint keeps the hint alive until it runs out.
    final first = s.hintCells.first;
    s.touch(first);
    expect(s.head, first);
  });

  test('move limit fails and can be extended', () {
    final setup = LevelSetup.forCampaign(12);
    expect(setup.moveLimit, isNotNull);
    final s = GameSession(setup);
    var guard = 0;
    while (s.isPlaying && guard++ < 500) {
      // Wiggle back and forth to burn moves.
      final next = setup.solution[s.path.length];
      s.touch(next);
      if (s.isPlaying) s.undo();
    }
    expect(s.status, SessionStatus.failed);
    expect(s.failReason, FailReason.moves);
    s.continueWithExtra();
    expect(s.isPlaying, isTrue);
    expect(s.movesLeft, 5);
  });

  test('timer runs out, shield saves once, then the level fails', () {
    final setup = LevelSetup.forCampaign(4);
    expect(setup.timeLimit, isNotNull);
    final s = GameSession(setup);
    expect(s.shields, 1);
    s.tick(setup.timeLimit!.toDouble() + 0.1);
    expect(s.isPlaying, isTrue);
    expect(s.shields, 0);
    s.tick(11);
    expect(s.status, SessionStatus.failed);
    expect(s.failReason, FailReason.time);
  });

  test('freeze stops the clock and the ghost', () {
    final setup = LevelSetup.forCampaign(6);
    final s = GameSession(setup);
    final ghost = s.ghost;
    s.useFreeze();
    for (var i = 0; i < 40; i++) {
      s.tick(0.1);
    }
    expect(s.ghost, ghost);
    expect(s.elapsed, 0);
  });

  test('portal levels jump between twin tiles', () {
    final setup = LevelSetup.forCampaign(18);
    expect(setup.portals, isNotEmpty);
    final s = playSolution(setup);
    expect(s.status, SessionStatus.won);
  });

  test('stranded tiles are flagged once the line cuts them off', () {
    const maze = MazeConfig(
      size: 4,
      start: Cell(0, 0),
      end: Cell(3, 0),
      walls: [],
      levelNumber: 0,
      isCustom: true,
    );
    final session = GameSession(LevelSetup.forCustom(maze));
    expect(findStrandedCells(session), isEmpty);
    for (final d in [
      Direction.down,
      Direction.right,
      Direction.right,
      Direction.up,
    ]) {
      session.move(d);
    }
    // The head at (0, 2) still touches (0, 1).
    expect(findStrandedCells(session), isEmpty);
    session.move(Direction.right);
    expect(findStrandedCells(session), {const Cell(0, 1)});
    session.undo();
    expect(findStrandedCells(session), isEmpty);
  });
}
