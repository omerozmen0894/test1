// lib/core/services/offline_leaderboard_service.dart
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/progress_model.dart';
import '../providers/isar_provider.dart';

final offlineLeaderboardProvider = Provider<OfflineLeaderboardService>((ref) {
  return OfflineLeaderboardService(ref.watch(isarProvider));
});

/// Yerel sıralama — internet olmadan çalışır.
/// Aynı cihazdaki farklı kullanıcı adlarını saklar. Isar yoksa (iOS)
/// SharedPreferences kullanılır.
class OfflineLeaderboardService {
  final Isar? _isar;
  OfflineLeaderboardService(this._isar);

  static const _prefsKey = 'wrapMaze.offlineScores.v1';

  Future<List<OfflineScore>> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return [
        for (final item in list.cast<Map<String, dynamic>>())
          OfflineScore.create(
            displayName: item['name'] as String? ?? 'Oyuncu',
            totalCompleted: (item['total'] as num?)?.toInt() ?? 0,
            bestStreak: (item['streak'] as num?)?.toInt() ?? 0,
            dailyCompleted: (item['daily'] as num?)?.toInt() ?? 0,
          )..recordedAt = DateTime.tryParse(item['at'] as String? ?? '') ??
              DateTime.now(),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _savePrefs(List<OfflineScore> scores) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode([
        for (final s in scores)
          {
            'name': s.displayName,
            'total': s.totalCompleted,
            'streak': s.bestStreak,
            'daily': s.dailyCompleted,
            'at': s.recordedAt.toIso8601String(),
          }
      ]),
    );
  }

  Future<void> submitScore({
    required String displayName,
    required int totalCompleted,
    required int bestStreak,
    required int dailyCompleted,
  }) async {
    final isar = _isar;
    if (isar == null) {
      final scores = await _loadPrefs();
      final i = scores.indexWhere((s) => s.displayName == displayName);
      if (i >= 0) {
        final existing = scores[i];
        if (totalCompleted >= existing.totalCompleted) {
          existing
            ..totalCompleted = totalCompleted
            ..bestStreak = bestStreak
            ..dailyCompleted = dailyCompleted
            ..recordedAt = DateTime.now();
        }
      } else {
        scores.add(OfflineScore.create(
          displayName: displayName,
          totalCompleted: totalCompleted,
          bestStreak: bestStreak,
          dailyCompleted: dailyCompleted,
        ));
      }
      await _savePrefs(scores);
      return;
    }
    await isar.writeTxn(() async {
      final existing = await isar.offlineScores
          .filter()
          .displayNameEqualTo(displayName)
          .findFirst();
      if (existing != null) {
        if (totalCompleted >= existing.totalCompleted) {
          existing.totalCompleted = totalCompleted;
          existing.bestStreak = bestStreak;
          existing.dailyCompleted = dailyCompleted;
          existing.recordedAt = DateTime.now();
          await isar.offlineScores.put(existing);
        }
      } else {
        await isar.offlineScores.put(OfflineScore.create(
          displayName: displayName,
          totalCompleted: totalCompleted,
          bestStreak: bestStreak,
          dailyCompleted: dailyCompleted,
        ));
      }
    });
  }

  /// Top 20 yerel sıralama — tamamlanan bölüm sayısına göre
  Future<List<OfflineScore>> getTopScores({int limit = 20}) async {
    final isar = _isar;
    if (isar == null) {
      final scores = (await _loadPrefs())
          .where((s) => s.totalCompleted > 0)
          .toList()
        ..sort((a, b) => b.totalCompleted.compareTo(a.totalCompleted));
      return scores.take(limit).toList();
    }
    return await isar.offlineScores
        .filter()
        .totalCompletedGreaterThan(0)
        .sortByTotalCompletedDesc()
        .limit(limit)
        .findAll();
  }

  /// Benim sıram (displayName'e göre)
  Future<int?> myRank(String displayName) async {
    final scores = await getTopScores(limit: 1000);
    final index = scores.indexWhere((s) => s.displayName == displayName);
    return index < 0 ? null : index + 1;
  }

  /// Tüm kayıtları temizle (reset)
  Future<void> clearAll() async {
    final isar = _isar;
    if (isar == null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
      return;
    }
    await isar.writeTxn(() => isar.offlineScores.clear());
  }
}
