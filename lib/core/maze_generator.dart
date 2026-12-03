// lib/core/maze_generator.dart
import 'dart:math' as math;

import 'models/maze_model.dart';

/// Small deterministic PRNG (mulberry32). Unlike timing based searches it
/// produces the same levels on every device and every app start.
class SeededRandom {
  int _state;

  SeededRandom(int seed) : _state = seed & 0xFFFFFFFF;

  int _next() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _state;
    t = _imul(t ^ (t >> 15), t | 1);
    t ^= (t + _imul(t ^ (t >> 7), t | 61)) & 0xFFFFFFFF;
    return (t ^ (t >> 14)) & 0xFFFFFFFF;
  }

  static int _imul(int a, int b) {
    final aHi = (a >> 16) & 0xFFFF;
    final aLo = a & 0xFFFF;
    final bHi = (b >> 16) & 0xFFFF;
    final bLo = b & 0xFFFF;
    return ((aLo * bLo) + ((((aHi * bLo) + (aLo * bHi)) << 16) & 0xFFFFFFFF)) &
        0xFFFFFFFF;
  }

  int nextInt(int max) => max <= 1 ? 0 : _next() % max;
  double nextDouble() => _next() / 4294967296.0;
  bool nextBool() => (_next() & 1) == 1;
}

class MazeGenerator {
  static int sizeForLevel(int level) {
    if (level <= 3) return 4;
    if (level <= 8) return 5;
    if (level <= 15) return 6;
    if (level <= 25) return 7;
    if (level <= 40) return 8;
    if (level <= 60) return 9;
    return math.min(4 + level ~/ 12, 10);
  }

  /// Number of blocked tiles. Walls make every board look and play different.
  static int wallCountForLevel(int level, int size) {
    if (level <= 2 || size <= 4) return 0;
    final base = switch (size) {
      5 => 1,
      6 => 2,
      7 => 3,
      8 => 4,
      9 => 5,
      _ => 6,
    };
    final variety = level % 3 == 0 ? 1 : (level % 5 == 0 ? -1 : 0);
    return (base + variety).clamp(0, size * size ~/ 7);
  }

  static MazeConfig generate(int levelNumber) {
    final size = sizeForLevel(levelNumber);
    // The first two levels use a gentle snake so the rules are easy to learn.
    if (levelNumber <= 2) {
      final route = MazeSolver.snakeVariants(size)[levelNumber == 1 ? 1 : 2];
      return MazeConfig(
        size: size,
        start: route.first,
        end: route.last,
        walls: const [],
        levelNumber: levelNumber,
        solution: route,
      );
    }
    return _build(
      size: size,
      walls: wallCountForLevel(levelNumber, size),
      seed: 0x5EED + levelNumber * 7919,
      levelNumber: levelNumber,
    );
  }

  /// Endless mode uses its own seed space so it never repeats campaign boards.
  static MazeConfig generateEndless(int stage, int runSeed) {
    final size = math.min(4 + (stage + 1) ~/ 2, 9);
    final walls = stage <= 2 ? 0 : math.min(1 + stage ~/ 3, size * size ~/ 8);
    return _build(
      size: size,
      walls: walls,
      seed: runSeed * 31 + stage * 104729,
      levelNumber: stage,
    );
  }

  static MazeConfig generateDaily(DateTime date) {
    final key = date.year * 10000 + date.month * 100 + date.day;
    final size = 6 + key % 2;
    return _build(
      size: size,
      walls: 2 + key % 3,
      seed: key * 2654435761,
      levelNumber: 0,
      isDaily: true,
    );
  }

  static String dailyKey(DateTime date) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  static MazeConfig _build({
    required int size,
    required int walls,
    required int seed,
    required int levelNumber,
    bool isDaily = false,
  }) {
    final rng = SeededRandom(seed);
    final route = HamiltonianBuilder(size, rng).build(walls);
    final wallCells = <Cell>[
      for (var r = 0; r < size; r++)
        for (var c = 0; c < size; c++)
          if (!route.contains(Cell(r, c))) Cell(r, c)
    ];
    return MazeConfig(
      size: size,
      start: route.first,
      end: route.last,
      walls: wallCells,
      levelNumber: levelNumber,
      isDaily: isDaily,
      solution: route,
    );
  }
}

/// Builds a random Hamiltonian path on a square grid with the backbite
/// algorithm and removes path ends to create walls. The returned route visits
/// every open tile exactly once, so every generated level is solvable.
class HamiltonianBuilder {
  final int size;
  final SeededRandom rng;

  HamiltonianBuilder(this.size, this.rng);

  List<Cell> build(int wallCount) {
    var path = <Cell>[
      for (var r = 0; r < size; r++)
        if (r.isEven)
          for (var c = 0; c < size; c++) Cell(r, c)
        else
          for (var c = size - 1; c >= 0; c--) Cell(r, c)
    ];
    final blocked = <Cell>{};
    final mixSteps = size * size * size * 4;
    path = _mix(path, blocked, mixSteps);

    for (var i = 0; i < wallCount && path.length > 6; i++) {
      // Remove one end of the path; it becomes a wall tile. Avoid walls that
      // would leave a tile with a single open neighbour next to the new end
      // too often by mixing again between removals.
      if (rng.nextBool()) path = path.reversed.toList();
      blocked.add(path.removeLast());
      path = _mix(path, blocked, size * size * 3);
    }

    // Prefer routes whose ends are not glued together; that keeps the target
    // from being trivially next to the start.
    for (var attempt = 0;
        attempt < 6 && path.first.isAdjacentTo(path.last);
        attempt++) {
      path = _mix(path, blocked, size * size * 2);
    }
    return path;
  }

  List<Cell> _mix(List<Cell> input, Set<Cell> blocked, int steps) {
    final path = [...input];
    final index = <Cell, int>{
      for (var i = 0; i < path.length; i++) path[i]: i,
    };
    const dirs = Direction.values;

    void reverseRange(int from, int to) {
      while (from < to) {
        final a = path[from];
        final b = path[to];
        path[from] = b;
        path[to] = a;
        index[b] = from;
        index[a] = to;
        from++;
        to--;
      }
    }

    for (var s = 0; s < steps; s++) {
      final fromHead = rng.nextBool();
      if (!fromHead) {
        // operate on the tail by reversing the whole path
        reverseRange(0, path.length - 1);
      }
      final end = path.last;
      final d = dirs[rng.nextInt(4)];
      final nb = end.step(d);
      if (nb.row < 0 ||
          nb.row >= size ||
          nb.col < 0 ||
          nb.col >= size ||
          blocked.contains(nb)) {
        continue;
      }
      final j = index[nb];
      if (j == null || j == path.length - 2) continue;
      reverseRange(j + 1, path.length - 1);
    }
    return path;
  }
}

class MazeSolver {
  /// Returns a full route for [maze]. Uses the generated solution when the
  /// maze carries one and falls back to a bounded depth-first search.
  static List<Cell>? solve(MazeConfig maze,
      {Duration budget = const Duration(milliseconds: 1500)}) {
    final known = maze.solution;
    if (known != null && isValidSolution(maze, known)) return known;
    return search(maze, [maze.start], budget: budget);
  }

  static bool isValidSolution(MazeConfig maze, List<Cell> route) {
    if (route.length != maze.totalCells) return false;
    if (route.first != maze.start || route.last != maze.end) return false;
    final seen = <Cell>{};
    for (var i = 0; i < route.length; i++) {
      final cell = route[i];
      if (!maze.isValid(cell) || !seen.add(cell)) return false;
      if (i > 0 && !route[i - 1].isAdjacentTo(cell)) return false;
    }
    return true;
  }

  /// Depth-first search that completes [prefix] into a full route. Prunes
  /// branches that strand a tile, so typical boards solve in milliseconds.
  static List<Cell>? search(
    MazeConfig maze,
    List<Cell> prefix, {
    Duration budget = const Duration(milliseconds: 600),
  }) =>
      _search(maze, prefix, budget).route;

  /// Like [solve], but also tells a board with no route apart from one the
  /// search ran out of time on. Used by the level editor.
  static SolveOutcome analyze(MazeConfig maze,
      {Duration budget = const Duration(milliseconds: 2500)}) {
    if (maze.totalCells < 2 || !maze.isValid(maze.start) ||
        !maze.isValid(maze.end) || maze.start == maze.end) {
      return const SolveOutcome(null, timedOut: false);
    }
    final known = maze.solution;
    if (known != null && isValidSolution(maze, known)) {
      return SolveOutcome(known, timedOut: false);
    }
    return _search(maze, [maze.start], budget);
  }

  static SolveOutcome _search(
    MazeConfig maze,
    List<Cell> prefix,
    Duration budget,
  ) {
    const none = SolveOutcome(null, timedOut: false);
    if (prefix.isEmpty) return none;
    final n = maze.size;
    final count = n * n;
    final open = List<bool>.filled(count, false);
    for (final c in maze.openCells) {
      open[c.row * n + c.col] = true;
    }
    final neighbours = List<List<int>>.generate(count, (i) {
      if (!open[i]) return const [];
      final r = i ~/ n;
      final c = i % n;
      return [
        if (r > 0 && open[i - n]) i - n,
        if (r < n - 1 && open[i + n]) i + n,
        if (c > 0 && open[i - 1]) i - 1,
        if (c < n - 1 && open[i + 1]) i + 1,
      ];
    });
    final visited = List<bool>.filled(count, false);
    final route = <int>[];
    for (final c in prefix) {
      if (!maze.isValid(c)) return none;
      final i = c.row * n + c.col;
      if (visited[i]) return none;
      visited[i] = true;
      route.add(i);
    }
    final end = maze.end.row * n + maze.end.col;
    final total = maze.totalCells;
    if (!_parityAllows(maze, prefix.last, total - prefix.length + 1)) {
      return none;
    }
    final watch = Stopwatch()..start();
    final stack = List<int>.filled(count, 0);
    final mark = List<bool>.filled(count, false);
    var calls = 0;
    var timedOut = false;

    bool hopeless(int head) {
      var remaining = 0;
      for (var i = 0; i < count; i++) {
        mark[i] = false;
        if (open[i] && !visited[i]) remaining++;
      }
      if (remaining == 0) return false;
      var reached = 0;
      var top = 0;
      mark[head] = true;
      stack[top++] = head;
      while (top > 0) {
        final c = stack[--top];
        for (final m in neighbours[c]) {
          if (mark[m] || visited[m]) continue;
          mark[m] = true;
          reached++;
          stack[top++] = m;
        }
      }
      if (reached < remaining) return true;
      for (var i = 0; i < count; i++) {
        if (!open[i] || visited[i] || i == end) continue;
        var exits = 0;
        for (final m in neighbours[i]) {
          if (!visited[m] || m == head) exits++;
        }
        // A tile other than the exit needs a way in and a way out.
        if (exits <= 1) return true;
      }
      return false;
    }

    bool dfs() {
      if ((++calls & 127) == 0 && watch.elapsed > budget) timedOut = true;
      if (timedOut) return false;
      final head = route.last;
      if (route.length == total) return head == end;
      if (hopeless(head)) return false;
      final options = <int>[
        for (final m in neighbours[head])
          if (!visited[m] && (m != end || route.length + 1 == total)) m
      ];
      int degree(int cell) {
        var d = 0;
        for (final m in neighbours[cell]) {
          if (!visited[m]) d++;
        }
        return d;
      }

      options.sort((a, b) => degree(a).compareTo(degree(b)));
      for (final m in options) {
        visited[m] = true;
        route.add(m);
        if (dfs()) return true;
        route.removeLast();
        visited[m] = false;
        if (timedOut) return false;
      }
      return false;
    }

    if (!dfs()) return SolveOutcome(null, timedOut: timedOut);
    return SolveOutcome(
      [for (final i in route) Cell(i ~/ n, i % n)],
      timedOut: false,
    );
  }

  /// Checkerboard colouring: a route over the whole board alternates
  /// colours, so the colour counts decide whether it can exist at all.
  static bool _parityAllows(MazeConfig maze, Cell from, int length) {
    if (length != maze.totalCells) return true;
    var dark = 0;
    var light = 0;
    for (final c in maze.openCells) {
      if ((c.row + c.col).isEven) {
        dark++;
      } else {
        light++;
      }
    }
    final startDark = (from.row + from.col).isEven;
    final endDark = (maze.end.row + maze.end.col).isEven;
    if (length.isOdd) {
      if (startDark != endDark) return false;
      return startDark ? dark == light + 1 : light == dark + 1;
    }
    if (startDark == endDark) return false;
    return dark == light;
  }

  static List<List<Cell>> snakeVariants(int size) {
    final horizontal = [
      for (var row = 0; row < size; row++)
        if (row.isEven)
          for (var col = 0; col < size; col++) Cell(row, col)
        else
          for (var col = size - 1; col >= 0; col--) Cell(row, col)
    ];
    final vertical = [
      for (var col = 0; col < size; col++)
        if (col.isEven)
          for (var row = 0; row < size; row++) Cell(row, col)
        else
          for (var row = size - 1; row >= 0; row--) Cell(row, col)
    ];
    return [
      horizontal,
      horizontal.reversed.toList(),
      vertical,
      vertical.reversed.toList(),
    ];
  }
}

/// Result of [MazeSolver.analyze]: a route, or none and whether the search
/// gave up because of its time budget.
class SolveOutcome {
  final List<Cell>? route;
  final bool timedOut;

  const SolveOutcome(this.route, {required this.timedOut});

  bool get solvable => route != null;
}
