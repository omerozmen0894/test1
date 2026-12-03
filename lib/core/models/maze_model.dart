// lib/core/models/maze_model.dart

enum CellType { empty, wall, start, end }

enum Direction { up, down, left, right }

extension DirectionExt on Direction {
  int get dr =>
      switch (this) { Direction.up => -1, Direction.down => 1, _ => 0 };
  int get dc =>
      switch (this) { Direction.left => -1, Direction.right => 1, _ => 0 };

  Direction get opposite => switch (this) {
        Direction.up => Direction.down,
        Direction.down => Direction.up,
        Direction.left => Direction.right,
        Direction.right => Direction.left,
      };

  static Direction between(Cell from, Cell to) {
    if (to.row < from.row) return Direction.up;
    if (to.row > from.row) return Direction.down;
    if (to.col < from.col) return Direction.left;
    return Direction.right;
  }
}

class Cell {
  final int row;
  final int col;
  const Cell(this.row, this.col);

  @override
  bool operator ==(Object other) =>
      other is Cell && other.row == row && other.col == col;
  @override
  int get hashCode => row * 1000 + col;
  Cell offset(int dr, int dc) => Cell(row + dr, col + dc);
  Cell step(Direction d) => Cell(row + d.dr, col + d.dc);

  bool isAdjacentTo(Cell other) =>
      (row - other.row).abs() + (col - other.col).abs() == 1;

  int distanceTo(Cell other) =>
      (row - other.row).abs() + (col - other.col).abs();

  Map<String, int> toMap() => {'r': row, 'c': col};
  factory Cell.fromMap(Map m) =>
      Cell((m['r'] as num).toInt(), (m['c'] as num).toInt());

  @override
  String toString() => '($row,$col)';
}

class MazeConfig {
  final int size;
  final Cell start;
  final Cell end;
  final List<Cell> walls;
  final int levelNumber;
  final bool isDaily;
  final bool isCustom;
  final String? customId;

  /// A known full route from [start] to [end] (not serialized). Generated
  /// levels always carry one so hints and item placement never need a search.
  final List<Cell>? solution;

  const MazeConfig({
    required this.size,
    required this.start,
    required this.end,
    required this.walls,
    required this.levelNumber,
    this.isDaily = false,
    this.isCustom = false,
    this.customId,
    this.solution,
  });

  int get totalCells => size * size - walls.length;
  bool isWall(Cell c) => walls.contains(c);
  bool inBounds(Cell c) =>
      c.row >= 0 && c.row < size && c.col >= 0 && c.col < size;
  bool isValid(Cell c) => inBounds(c) && !isWall(c);

  Iterable<Cell> get openCells sync* {
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        final cell = Cell(r, c);
        if (!isWall(cell)) yield cell;
      }
    }
  }

  Map<String, dynamic> toMap() => {
        'size': size,
        'start': start.toMap(),
        'end': end.toMap(),
        'walls': walls.map((w) => w.toMap()).toList(),
        'levelNumber': levelNumber,
        'isCustom': isCustom,
        'customId': customId,
      };

  factory MazeConfig.fromMap(Map<String, dynamic> m) => MazeConfig(
        size: (m['size'] as num).toInt(),
        start: Cell.fromMap(m['start'] as Map),
        end: Cell.fromMap(m['end'] as Map),
        walls: ((m['walls'] as List?) ?? const [])
            .map((w) => Cell.fromMap(w as Map))
            .toList(),
        levelNumber: (m['levelNumber'] as num?)?.toInt() ?? 0,
        isCustom: m['isCustom'] == true,
        customId: m['customId'] as String?,
      );
}

class GameState {
  final MazeConfig maze;
  final List<Cell> path;
  final int moveCount;
  final bool isWon;
  final List<List<Cell>> history;
  final List<Cell>? hintPath;

  const GameState({
    required this.maze,
    required this.path,
    required this.moveCount,
    required this.isWon,
    required this.history,
    this.hintPath,
  });

  factory GameState.initial(MazeConfig maze) => GameState(
        maze: maze,
        path: [maze.start],
        moveCount: 0,
        isWon: false,
        history: const [],
      );

  Cell get head => path.last;
  double get progressPercent => path.length / maze.totalCells;
  bool inPath(Cell c) => path.contains(c);

  Cell? get nextHint {
    if (hintPath == null || hintPath!.length <= path.length) return null;
    for (int i = 0; i < path.length; i++) {
      if (i >= hintPath!.length || hintPath![i] != path[i]) return null;
    }
    return hintPath![path.length];
  }

  GameState? tryMove(Cell target) {
    if (!maze.isValid(target)) return null;
    if (path.length >= 2 && path[path.length - 2] == target) {
      return copyWith(
        path: [...path]..removeLast(),
        moveCount: moveCount + 1,
        history: [
          ...history,
          [...path]
        ],
      );
    }
    if (!head.isAdjacentTo(target)) return null;
    if (inPath(target)) return null;
    // The target cell has to be the very last cell of the route.
    if (target == maze.end && path.length + 1 != maze.totalCells) return null;
    final newPath = [...path, target];
    final won = target == maze.end && newPath.length == maze.totalCells;
    return copyWith(
        path: newPath,
        moveCount: moveCount + 1,
        isWon: won,
        history: [
          ...history,
          [...path]
        ]);
  }

  GameState? undo() {
    if (history.isEmpty) return null;
    return copyWith(
        path: history.last, history: history.sublist(0, history.length - 1));
  }

  GameState copyWith({
    MazeConfig? maze,
    List<Cell>? path,
    int? moveCount,
    bool? isWon,
    List<List<Cell>>? history,
    List<Cell>? hintPath,
  }) =>
      GameState(
        maze: maze ?? this.maze,
        path: path ?? this.path,
        moveCount: moveCount ?? this.moveCount,
        isWon: isWon ?? this.isWon,
        history: history ?? this.history,
        hintPath: hintPath ?? this.hintPath,
      );
}
