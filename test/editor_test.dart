import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wrap_maze/core/maze_generator.dart';
import 'package:wrap_maze/core/models/maze_model.dart';
import 'package:wrap_maze/core/services/custom_maze_service.dart';
import 'package:wrap_maze/features/editor/editor_screen.dart';

MazeConfig _board(int size, Cell start, Cell end, [List<Cell> walls = const []]) =>
    MazeConfig(
      size: size,
      start: start,
      end: end,
      walls: walls,
      levelNumber: 0,
      isCustom: true,
    );

void main() {
  test('quick check explains broken boards', () {
    // Even board, both ends on the same colour: no full route can exist.
    expect(
      EditorNotifier.quickCheck(_board(4, const Cell(0, 0), const Cell(3, 3))),
      EditorCheck.parity,
    );
    // A wall line cuts the board in two.
    expect(
      EditorNotifier.quickCheck(_board(4, const Cell(0, 0), const Cell(3, 0), [
        const Cell(1, 0),
        const Cell(1, 1),
        const Cell(1, 2),
        const Cell(1, 3),
      ])),
      EditorCheck.unreachable,
    );
    // The corner tile (0,3) has a single neighbour but is not an end.
    expect(
      EditorNotifier.quickCheck(_board(4, const Cell(0, 0), const Cell(3, 0), [
        const Cell(0, 2),
        const Cell(1, 2),
      ])),
      EditorCheck.deadEnd,
    );
    expect(
      EditorNotifier.quickCheck(_board(4, const Cell(0, 0), const Cell(3, 0))),
      isNull,
    );
  });

  test('solver analysis finds routes and reports impossible boards', () {
    final ok = MazeSolver.analyze(_board(5, const Cell(0, 0), const Cell(4, 4)));
    expect(ok.solvable, isTrue);
    expect(ok.route!.length, 25);

    // A 2x4 strip with both ends in the same inner column passes the quick
    // checks but has no route: the left pair can never be visited.
    final strip = _board(4, const Cell(0, 1), const Cell(1, 1), [
      for (var r = 2; r < 4; r++)
        for (var c = 0; c < 4; c++) Cell(r, c),
    ]);
    expect(EditorNotifier.quickCheck(strip), isNull);
    final none = MazeSolver.analyze(strip, budget: const Duration(seconds: 2));
    expect(none.solvable, isFalse);
    expect(none.timedOut, isFalse);
  });

  test('a drag stroke adds walls without toggling back and forth', () {
    final editor = EditorNotifier();
    addTearDown(editor.dispose);
    editor.setSize(5);
    editor.setTool(EditorTool.wall);
    expect(editor.beginStroke(const Cell(2, 2)), isTrue);
    expect(editor.continueStroke(const Cell(2, 3)), isTrue);
    // Moving back over a painted wall in the same stroke keeps it.
    expect(editor.continueStroke(const Cell(2, 2)), isFalse);
    editor.endStroke();
    expect(editor.walls, {const Cell(2, 2), const Cell(2, 3)});

    // A stroke that starts on a wall removes walls.
    editor.beginStroke(const Cell(2, 3));
    editor.continueStroke(const Cell(2, 2));
    editor.endStroke();
    expect(editor.walls, isEmpty);

    // Dragging the start never wipes walls on the way.
    editor.beginStroke(const Cell(1, 1));
    editor.endStroke();
    editor.setTool(EditorTool.start);
    editor.beginStroke(const Cell(1, 0));
    editor.continueStroke(const Cell(1, 1));
    editor.endStroke();
    expect(editor.walls, {const Cell(1, 1)});
    expect(editor.start, const Cell(1, 0));
  });

  test('saved mazes round-trip through storage', () async {
    SharedPreferences.setMockInitialValues({});
    final service = CustomMazeService(null);
    final maze = SavedMaze(
      id: 'abc',
      title: 'Test',
      size: 4,
      start: const Cell(0, 0),
      end: const Cell(3, 0),
      walls: const [Cell(1, 1)],
      createdAt: DateTime(2026, 1, 2),
      solution: const [Cell(0, 0), Cell(0, 1)],
    );
    await service.save('u1', maze);
    await service.save('u1', maze.copyWith(published: true));
    final loaded = await service.load('u1');
    expect(loaded, hasLength(1));
    expect(loaded.single.published, isTrue);
    expect(loaded.single.walls, [const Cell(1, 1)]);
    expect(loaded.single.solution, [const Cell(0, 0), const Cell(0, 1)]);
    await service.delete('u1', 'abc');
    expect(await service.load('u1'), isEmpty);
  });
}
