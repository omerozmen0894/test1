// lib/core/services/progress_service.dart
//
// Level stars, best moves and daily puzzle results. Stars and daily results
// live in SharedPreferences so they work on every platform; completed levels
// are also written to Isar (when available) for the existing screens.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/game/game_provider.dart';
import '../database/progress_model.dart';
import '../providers/isar_provider.dart';
import 'auth_service.dart';

final progressServiceProvider = Provider<ProgressService>(
  (ref) => ProgressService(ref.watch(isarProvider)),
);

final levelStarsProvider = FutureProvider<Map<int, int>>((ref) async {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(progressServiceProvider).loadStars(uid);
});

final dailyStatusProvider = FutureProvider<DailyStatus>((ref) async {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(progressServiceProvider).dailyStatus(uid, DateTime.now());
});

class DailyStatus {
  final bool doneToday;
  final int totalDays;
  final int? bestMovesToday;

  const DailyStatus({
    required this.doneToday,
    required this.totalDays,
    this.bestMovesToday,
  });
}

class LevelWinResult {
  final int previousStars;
  final bool firstClear;

  const LevelWinResult({required this.previousStars, required this.firstClear});
}

class ProgressService {
  final Isar? _isar;

  ProgressService(this._isar);

  static const _starsPrefix = 'wrapMaze.stars.v1';
  static const _dailyPrefix = 'wrapMaze.daily.v1';

  String _starsKey(String uid) => '$_starsPrefix.$uid';
  String get _deviceStarsKey => '$_starsPrefix.device';
  String _dailyKey(String uid) => '$_dailyPrefix.$uid';

  static String dateKey(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  Map<int, int> _decodeStars(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in map.entries)
          if (int.tryParse(e.key) != null)
            int.parse(e.key): (e.value as num).toInt().clamp(0, 3),
      };
    } catch (_) {
      return {};
    }
  }

  Future<Map<int, int>> loadStars(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final user = _decodeStars(prefs.getString(_starsKey(uid)));
    final device = _decodeStars(prefs.getString(_deviceStarsKey));
    final merged = <int, int>{...device};
    user.forEach((level, stars) {
      if (stars > (merged[level] ?? 0)) merged[level] = stars;
    });
    return merged;
  }

  Future<LevelWinResult> recordLevelWin({
    required String uid,
    required int level,
    required int moves,
    required int stars,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadStars(uid);
    final completedBefore = (await loadCompletedLevelNumbers(uid)).toSet();
    final previous = all[level] ?? 0;
    final firstClear = !completedBefore.contains(level) && previous == 0;
    if (stars > previous) {
      all[level] = stars;
      final encoded =
          jsonEncode({for (final e in all.entries) '${e.key}': e.value});
      await prefs.setString(_starsKey(uid), encoded);
      await prefs.setString(_deviceStarsKey, encoded);
    }
    await saveCompletedLevelFallback(uid: uid, levelNumber: level);

    final isar = _isar;
    if (isar != null) {
      try {
        await isar.writeTxn(() async {
          final existing = await isar.levelProgress
              .filter()
              .uidEqualTo(uid)
              .levelNumberEqualTo(level)
              .findFirst();
          final record = existing ??
              LevelProgress.create(uid: uid, levelNumber: level, moves: moves);
          record
            ..completed = true
            ..bestMoves = existing == null || existing.bestMoves <= 0
                ? moves
                : (moves < existing.bestMoves ? moves : existing.bestMoves)
            ..playCount = (existing?.playCount ?? 0) + 1
            ..completedAt = DateTime.now();
          await isar.levelProgress.put(record);
        });
      } catch (_) {
        // The SharedPreferences copy above is enough to keep progress.
      }
    }
    return LevelWinResult(previousStars: previous, firstClear: firstClear);
  }

  Future<Map<String, int>> _loadDaily(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_dailyKey(uid));
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return {for (final e in map.entries) e.key: (e.value as num).toInt()};
    } catch (_) {
      return {};
    }
  }

  Future<DailyStatus> dailyStatus(String uid, DateTime day) async {
    final all = await _loadDaily(uid);
    final key = dateKey(day);
    return DailyStatus(
      doneToday: all.containsKey(key),
      totalDays: all.length,
      bestMovesToday: all[key],
    );
  }

  /// Returns true the first time the puzzle of [day] is finished.
  Future<bool> recordDailyWin({
    required String uid,
    required DateTime day,
    required int moves,
    required int seconds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await _loadDaily(uid);
    final key = dateKey(day);
    final first = !all.containsKey(key);
    if (first || moves < (all[key] ?? moves + 1)) {
      all[key] = moves;
      await prefs.setString(_dailyKey(uid), jsonEncode(all));
    }
    final isar = _isar;
    if (isar != null && first) {
      try {
        await isar.writeTxn(() async {
          await isar.dailyRecords.put(DailyRecord.create(
            uid: uid,
            dateKey: key,
            moves: moves,
            timeSeconds: seconds,
          ));
        });
      } catch (_) {}
    }
    return first;
  }

  Future<int> dailyCompletedCount(String uid) async =>
      (await _loadDaily(uid)).length;
}
