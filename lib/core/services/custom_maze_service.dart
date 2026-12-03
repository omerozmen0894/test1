// lib/core/services/custom_maze_service.dart
//
// Mazes made in the level editor. Kept in SharedPreferences so they work on
// every platform (Isar is not available on iOS builds).
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/progress_model.dart';
import '../models/maze_model.dart';
import '../providers/isar_provider.dart';
import 'auth_service.dart';

final customMazeServiceProvider = Provider<CustomMazeService>(
    (ref) => CustomMazeService(ref.watch(isarProvider)));

final savedMazesProvider = FutureProvider<List<SavedMaze>>((ref) async {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(customMazeServiceProvider).load(uid);
});

class SavedMaze {
  final String id;
  final String title;
  final int size;
  final Cell start;
  final Cell end;
  final List<Cell> walls;
  final DateTime createdAt;
  final bool published;

  /// Route found by the editor when the maze was saved (optional).
  final List<Cell>? solution;

  const SavedMaze({
    required this.id,
    required this.title,
    required this.size,
    required this.start,
    required this.end,
    required this.walls,
    required this.createdAt,
    this.published = false,
    this.solution,
  });

  MazeConfig toConfig({List<Cell>? solution}) => MazeConfig(
        size: size,
        start: start,
        end: end,
        walls: walls,
        levelNumber: 0,
        isCustom: true,
        customId: id,
        solution: solution,
      );

  SavedMaze copyWith({bool? published}) => SavedMaze(
        id: id,
        title: title,
        size: size,
        start: start,
        end: end,
        walls: walls,
        createdAt: createdAt,
        published: published ?? this.published,
        solution: solution,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'size': size,
        'start': start.toMap(),
        'end': end.toMap(),
        'walls': [for (final w in walls) w.toMap()],
        'createdAt': createdAt.millisecondsSinceEpoch,
        'published': published,
        if (solution != null) 'solution': [for (final c in solution!) c.toMap()],
      };

  static SavedMaze? fromMap(Map<String, dynamic> map) {
    try {
      return SavedMaze(
        id: map['id'] as String,
        title: map['title'] as String,
        size: (map['size'] as num).toInt(),
        start: Cell.fromMap(Map<String, dynamic>.from(map['start'] as Map)),
        end: Cell.fromMap(Map<String, dynamic>.from(map['end'] as Map)),
        walls: [
          for (final w in map['walls'] as List)
            Cell.fromMap(Map<String, dynamic>.from(w as Map)),
        ],
        createdAt: DateTime.fromMillisecondsSinceEpoch(
            (map['createdAt'] as num).toInt()),
        published: map['published'] as bool? ?? false,
        solution: map['solution'] is List
            ? [
                for (final c in map['solution'] as List)
                  Cell.fromMap(Map<String, dynamic>.from(c as Map)),
              ]
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}

class CustomMazeService {
  final Isar? _isar;

  CustomMazeService(this._isar);

  static const _prefix = 'wrapMaze.customMazes.v1';
  static const maxSaved = 60;

  String _key(String uid) => '$_prefix.$uid';

  Future<List<SavedMaze>> load(String uid) async {
    final mazes = await _loadPrefs(uid);
    final migrated = await _migrateIsar(uid, mazes);
    return migrated ?? mazes;
  }

  Future<List<SavedMaze>> _loadPrefs(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(uid));
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      final mazes = [
        for (final item in list)
          if (item is Map)
            SavedMaze.fromMap(Map<String, dynamic>.from(item)),
      ].whereType<SavedMaze>().toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return mazes;
    } catch (_) {
      return [];
    }
  }

  /// Older versions saved editor mazes only to Isar, where nothing could open
  /// them again. Move those into the list once.
  Future<List<SavedMaze>?> _migrateIsar(
      String uid, List<SavedMaze> current) async {
    final isar = _isar;
    if (isar == null) return null;
    try {
      final old = await isar.customLevels.filter().uidEqualTo(uid).findAll();
      if (old.isEmpty) return null;
      final known = {for (final m in current) m.id};
      final moved = <SavedMaze>[];
      for (final level in old) {
        final id = 'isar-${level.id}';
        if (known.contains(id)) continue;
        try {
          moved.add(SavedMaze(
            id: id,
            title: level.title,
            size: level.size,
            start: Cell.fromMap(jsonDecode(level.startJson) as Map),
            end: Cell.fromMap(jsonDecode(level.endJson) as Map),
            walls: [
              for (final w in jsonDecode(level.wallsJson) as List)
                Cell.fromMap(w as Map),
            ],
            createdAt: level.createdAt,
            published: level.isPublished,
          ));
        } catch (_) {
          // Skip a broken record.
        }
      }
      final merged = [...current, ...moved]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      await _write(uid, merged);
      await isar.writeTxn(() => isar.customLevels
          .deleteAll([for (final level in old) level.id]));
      return merged;
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(String uid, List<SavedMaze> mazes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(uid),
      jsonEncode([for (final m in mazes.take(maxSaved)) m.toMap()]),
    );
  }

  /// Inserts [maze], replacing a saved maze with the same id.
  Future<void> save(String uid, SavedMaze maze) async {
    final all = await _loadPrefs(uid);
    all.removeWhere((m) => m.id == maze.id);
    all.insert(0, maze);
    await _write(uid, all);
  }

  Future<void> delete(String uid, String id) async {
    final all = await _loadPrefs(uid);
    all.removeWhere((m) => m.id == id);
    await _write(uid, all);
  }

  Future<void> clear(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(uid));
  }
}
