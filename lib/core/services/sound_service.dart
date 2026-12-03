import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/settings_provider.dart';

final soundServiceProvider = Provider<SoundService>((ref) {
  final service = SoundService(ref);
  ref.onDispose(service.dispose);
  return service;
});

/// Short sound effects. Every cue keeps a few preloaded players so rapid
/// sounds (like one per move) start instantly instead of reloading a file.
class SoundService {
  final Ref _ref;
  final Map<SoundCue, Future<_Voices?>> _voices = {};
  final Map<SoundCue, DateTime> _lastPlayed = {};
  bool _disposed = false;

  SoundService(this._ref);

  bool get _enabled =>
      _ref.read(settingsProvider).valueOrNull?.soundEnabled ?? true;

  /// Loads every cue in the background so the first play is not delayed.
  Future<void> preload() async {
    for (final cue in SoundCue.values) {
      unawaited(_load(cue));
    }
  }

  Future<_Voices?> _load(SoundCue cue) {
    return _voices.putIfAbsent(cue, () async {
      try {
        final players = <AudioPlayer>[];
        for (var i = 0; i < cue.voices; i++) {
          final p = AudioPlayer(playerId: 'wrap_maze_${cue.name}_$i');
          await p.setReleaseMode(ReleaseMode.stop);
          await p.setPlayerMode(PlayerMode.lowLatency);
          await p.setSource(AssetSource('audio/${cue.fileName}'));
          await p.setVolume(cue.volume);
          players.add(p);
        }
        return _Voices(players);
      } catch (_) {
        // Sound must never block gameplay.
        return null;
      }
    });
  }

  Future<void> play(SoundCue cue) async {
    if (_disposed || !_enabled) return;
    final now = DateTime.now();
    final last = _lastPlayed[cue];
    if (last != null && now.difference(last) < cue.cooldown) return;
    _lastPlayed[cue] = now;
    try {
      final voices = await _load(cue);
      if (voices == null || _disposed) return;
      final player = voices.next();
      await player.stop();
      await player.resume();
    } catch (_) {
      // Ignore audio errors (missing device, interrupted session...).
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final future in _voices.values) {
      final voices = await future;
      if (voices == null) continue;
      for (final p in voices.players) {
        await p.dispose();
      }
    }
    _voices.clear();
  }
}

class _Voices {
  final List<AudioPlayer> players;
  int _index = 0;

  _Voices(this.players);

  AudioPlayer next() {
    final p = players[_index % players.length];
    _index++;
    return p;
  }
}

enum SoundCue {
  move('move.wav'),
  blocked('blocked.wav'),
  combo('combo.wav'),
  key('key.wav'),
  hint('hint.wav'),
  blast('blast.wav'),
  enemy('enemy.wav'),
  gate('gate.wav'),
  win('win.wav'),
  coin('coin.wav'),
  star('star.wav'),
  fail('fail.wav'),
  tap('tap.wav'),
  portal('portal.wav');

  final String fileName;
  const SoundCue(this.fileName);

  int get voices => switch (this) {
        SoundCue.move => 4,
        SoundCue.coin || SoundCue.star => 3,
        SoundCue.blocked || SoundCue.tap => 2,
        _ => 1,
      };

  Duration get cooldown => switch (this) {
        SoundCue.move => const Duration(milliseconds: 35),
        SoundCue.blocked => const Duration(milliseconds: 140),
        SoundCue.tap => const Duration(milliseconds: 60),
        SoundCue.coin => const Duration(milliseconds: 60),
        SoundCue.star => const Duration(milliseconds: 90),
        SoundCue.combo => const Duration(milliseconds: 180),
        SoundCue.key => const Duration(milliseconds: 120),
        SoundCue.hint => const Duration(milliseconds: 250),
        SoundCue.blast => const Duration(milliseconds: 300),
        SoundCue.enemy => const Duration(milliseconds: 350),
        SoundCue.gate => const Duration(milliseconds: 160),
        SoundCue.portal => const Duration(milliseconds: 200),
        SoundCue.win || SoundCue.fail => const Duration(milliseconds: 600),
      };

  double get volume => switch (this) {
        SoundCue.move => 0.28,
        SoundCue.tap => 0.35,
        SoundCue.blocked => 0.35,
        SoundCue.win => 0.6,
        SoundCue.blast => 0.52,
        SoundCue.enemy || SoundCue.fail => 0.48,
        _ => 0.45,
      };
}
