// lib/core/services/streak_service.dart
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/progress_model.dart';
import '../models/streak_model.dart';
import '../providers/isar_provider.dart';
import 'auth_service.dart';

final streakServiceProvider = Provider<StreakService>((ref) {
  return StreakService(ref.watch(isarProvider), ref.watch(currentUidProvider));
});

final streakDataProvider = FutureProvider<StreakData>((ref) async {
  return ref.watch(streakServiceProvider).load();
});

/// Daily puzzle streak. Uses Isar when available and SharedPreferences
/// otherwise (iOS builds run without Isar), so the streak works everywhere.
class StreakService {
  final Isar? _isar;
  final String _uid;
  StreakService(this._isar, this._uid);

  static const _prefsPrefix = 'wrapMaze.streak.v1';
  String get _prefsKey => '$_prefsPrefix.$_uid';

  Future<StreakData> _loadStored() async {
    final isar = _isar;
    if (isar == null) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return StreakData.empty();
      try {
        return StreakData.fromMap(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        return StreakData.empty();
      }
    }
    final record =
        await isar.streakRecords.filter().uidEqualTo(_uid).findFirst();
    if (record == null) return StreakData.empty();
    return StreakData(
      currentStreak: record.currentStreak,
      bestStreak: record.bestStreak,
      completedDays: record.completedDays,
      unlockedBadges: record.badgeData
          .map((json) => BadgeInfo.fromMap(jsonDecode(json)))
          .toList(),
    );
  }

  Future<StreakData> load() async => (await _loadStored()).live();

  /// Call when the daily puzzle is finished. Returns newly unlocked badges.
  Future<List<BadgeInfo>> markToday() async {
    final current = await _loadStored();
    final oldBadgeCount = current.unlockedBadges.length;
    final updated = current.addToday();
    final isar = _isar;
    if (isar == null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(updated.toMap()));
    } else {
      await isar.writeTxn(() async {
        final record =
            await isar.streakRecords.filter().uidEqualTo(_uid).findFirst() ??
                StreakRecord.empty(_uid);
        record
          ..currentStreak = updated.currentStreak
          ..bestStreak = updated.bestStreak
          ..completedDays = updated.completedDays
          ..badgeIds = updated.unlockedBadges.map((b) => b.id).toList()
          ..badgeData =
              updated.unlockedBadges.map((b) => jsonEncode(b.toMap())).toList();
        await isar.streakRecords.put(record);
      });
    }
    return updated.unlockedBadges.skip(oldBadgeCount).toList();
  }

  Future<void> reset() async {
    final isar = _isar;
    if (isar == null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
      return;
    }
    await isar.writeTxn(() async {
      await isar.streakRecords.filter().uidEqualTo(_uid).deleteAll();
    });
  }
}
