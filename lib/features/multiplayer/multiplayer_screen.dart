// lib/features/multiplayer/multiplayer_screen.dart
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/maze_generator.dart';
import '../../core/models/maze_model.dart';
import '../../core/models/multiplayer_model.dart';
import '../../core/providers/firebase_status_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/multiplayer_service.dart';
import '../../core/services/sound_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import '../game/game_board.dart';
import '../game/game_session.dart';
import '../game/level_setup.dart';

String _tr(BuildContext context, String tr, String en) =>
    context.l10n.isTr ? tr : en;

void _snack(BuildContext context, String text, {bool good = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: good ? GameColors.panelLight : GameColors.red,
      content: Text(text, style: GameText.label(14)),
    ));
}

String? _myUid() {
  try {
    return FirebaseAuth.instance.currentUser?.uid;
  } catch (_) {
    return null;
  }
}

String _initial(String name) {
  final t = name.trim();
  return t.isEmpty ? '?' : t.characters.first.toUpperCase();
}

const _playerColors = [
  GameColors.pink,
  GameColors.cyan,
  GameColors.orange,
  GameColors.mint,
];

// ─── Lobby ───────────────────────────────────────────────────────────────────

class MultiplayerLobbyScreen extends ConsumerStatefulWidget {
  const MultiplayerLobbyScreen({super.key});

  @override
  ConsumerState<MultiplayerLobbyScreen> createState() => _LobbyState();
}

class _LobbyState extends ConsumerState<MultiplayerLobbyScreen> {
  final _codeCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  bool get _canPlayOnline =>
      ref.read(firebaseReadyProvider) &&
      !ref.read(offlineModeProvider) &&
      _myUid() != null;

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(firebaseReadyProvider) &&
        !ref.watch(offlineModeProvider) &&
        _myUid() != null;
    return GameScaffold(
      title: context.l10n.t('home_multiplayer').toUpperCase(),
      accent: GameColors.red,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
                16, 6, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              GamePanel(
                padding: const EdgeInsets.all(18),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFF6A5E), Color(0xFFB83DFF)],
                ),
                child: Column(
                  children: [
                    const Text('⚔️', style: TextStyle(fontSize: 54)),
                    const SizedBox(height: 4),
                    OutlinedTitle(
                        _tr(context, 'Arkadaşınla yarış!', 'Race a friend!'),
                        size: 30),
                    const SizedBox(height: 4),
                    Text(
                      _tr(context, 'Aynı labirent, 2–4 oyuncu. İlk bitiren kazanır!',
                          'Same maze, 2–4 players. First to finish wins!'),
                      textAlign: TextAlign.center,
                      style: GameText.label(14),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (!online)
                GamePanel(
                  child: Column(
                    children: [
                      const Text('📡', style: TextStyle(fontSize: 44)),
                      const SizedBox(height: 8),
                      Text(
                        _tr(
                            context,
                            'Düello için internet bağlantısı ve hesapla giriş gerekli. Çevrimdışı modda oynuyorsan Ayarlar > Giriş yap.',
                            'Duels need a connection and a signed-in account. If you play offline, go to Settings > Sign in.'),
                        textAlign: TextAlign.center,
                        style: GameText.body(14.5),
                      ),
                    ],
                  ),
                )
              else ...[
                GameButton(
                  onPressed: _loading ? null : _createRoom,
                  color: GameColors.red,
                  height: 68,
                  glow: true,
                  child: _loading
                      ? const SizedBox.square(
                          dimension: 26,
                          child: CircularProgressIndicator(
                              strokeWidth: 3, color: Colors.white),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.add_circle_rounded,
                                color: Colors.white, size: 30),
                            const SizedBox(width: 8),
                            Text(_tr(context, 'ODA AÇ', 'CREATE ROOM'),
                                style: GameText.display(24)),
                          ],
                        ),
                ),
                const SizedBox(height: 16),
                GamePanel(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_tr(context, 'ODAYA KATIL', 'JOIN A ROOM'),
                          style: GameText.title(15, color: GameColors.textSoft)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _codeCtrl,
                              textCapitalization: TextCapitalization.characters,
                              maxLength: 6,
                              textAlign: TextAlign.center,
                              style: GameText.display(24)
                                  .copyWith(letterSpacing: 6),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                    RegExp('[a-zA-Z0-9]')),
                                TextInputFormatter.withFunction(
                                  (oldValue, newValue) => newValue.copyWith(
                                      text: newValue.text.toUpperCase()),
                                ),
                              ],
                              decoration: InputDecoration(
                                hintText: 'AB3X7Z',
                                counterText: '',
                                hintStyle: GameText.display(24,
                                        color: GameColors.textMuted)
                                    .copyWith(letterSpacing: 6),
                              ),
                              onSubmitted: (_) => _joinRoom(),
                            ),
                          ),
                          const SizedBox(width: 10),
                          GameButton(
                            onPressed: _loading ? null : _joinRoom,
                            color: GameColors.mint,
                            height: 58,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 18),
                            child: Text(_tr(context, 'Katıl', 'Join'),
                                style: GameText.display(20,
                                    color: GameColors.ink)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              GamePanel(
                padding: const EdgeInsets.all(14),
                color: Colors.black.withValues(alpha: 0.22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_tr(context, 'NASIL OYNANIR?', 'HOW IT WORKS'),
                        style: GameText.title(15, color: GameColors.textSoft)),
                    const SizedBox(height: 10),
                    for (final step in [
                      ('1', _tr(context, 'Oda aç ve kodu arkadaşına gönder.',
                          'Create a room and send the code to a friend.')),
                      ('2', _tr(context, 'Herkes aynı labirenti görür.',
                          'Everyone gets the same maze.')),
                      ('3', _tr(context, 'Rakiplerinin ilerlemesini canlı izle.',
                          'Watch your rivals\' progress live.')),
                      ('4', _tr(context, 'Tüm kareleri boyayıp ilk bitiren kazanır!',
                          'Paint every tile — first to finish wins!')),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: GameColors.yellow,
                              child: Text(step.$1,
                                  style: GameText.title(13,
                                      color: GameColors.ink)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(step.$2,
                                    style: GameText.body(14))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _errorText(Object error) {
    final text = error.toString();
    if (text.contains('permission') || text.contains('PERMISSION')) {
      return _tr(context, 'Sunucu izni yok. Lütfen giriş yapıp tekrar dene.',
          'Permission denied. Please sign in and try again.');
    }
    if (text.contains('giriş') || text.contains('StateError')) {
      return _tr(context, 'Düello için giriş yapmalısın.',
          'You need to sign in for duels.');
    }
    return _tr(context, 'Bağlantı kurulamadı. İnternetini kontrol et.',
        'Could not connect. Check your internet.');
  }

  Future<void> _createRoom() async {
    if (!_canPlayOnline) return;
    unawaited(ref.read(soundServiceProvider).play(SoundCue.tap));
    setState(() => _loading = true);
    try {
      final code = await ref
          .read(multiplayerServiceProvider)
          .createRoom()
          .timeout(const Duration(seconds: 15));
      if (mounted) _goToRoom(code, isHost: true);
    } catch (error) {
      if (mounted) _snack(context, _errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinRoom() async {
    if (!_canPlayOnline) return;
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.length != 6) {
      _snack(context,
          _tr(context, '6 haneli oda kodunu gir.', 'Enter the 6-character room code.'));
      return;
    }
    unawaited(ref.read(soundServiceProvider).play(SoundCue.tap));
    setState(() => _loading = true);
    try {
      final ok = await ref
          .read(multiplayerServiceProvider)
          .joinRoom(code)
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (ok) {
        _goToRoom(code, isHost: false);
      } else {
        _snack(
            context,
            _tr(context, 'Oda bulunamadı, dolu ya da oyun başlamış.',
                'Room not found, full, or already started.'));
      }
    } catch (error) {
      if (mounted) _snack(context, _errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goToRoom(String code, {required bool isHost}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MultiplayerRoomScreen(roomCode: code, isHost: isHost),
      ),
    );
  }
}

// ─── Room (waiting + game) ───────────────────────────────────────────────────

class MultiplayerRoomScreen extends ConsumerStatefulWidget {
  final String roomCode;
  final bool isHost;
  const MultiplayerRoomScreen({
    super.key,
    required this.roomCode,
    required this.isHost,
  });

  @override
  ConsumerState<MultiplayerRoomScreen> createState() => _RoomState();
}

class _RoomState extends ConsumerState<MultiplayerRoomScreen> {
  late final MultiplayerService _service = ref.read(multiplayerServiceProvider);

  @override
  void dispose() {
    // Leaving the screen leaves the room, however the player got out.
    unawaited(_service.leaveRoom(widget.roomCode).catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roomAsync = ref.watch(activeRoomProvider(widget.roomCode));
    return roomAsync.when(
      loading: () => const GameLoadingScreen(),
      error: (e, _) => _RoomMessage(
        emoji: '🛰️',
        text: _tr(context, 'Odaya bağlanılamadı.', 'Could not connect to the room.'),
      ),
      data: (room) {
        if (room == null) {
          return _RoomMessage(
            emoji: '🚪',
            text: _tr(context, 'Oda kapandı ya da bulunamadı.',
                'The room was closed or not found.'),
          );
        }
        if (room.status == RoomStatus.playing ||
            room.status == RoomStatus.finished) {
          return MultiplayerGameScreen(room: room, isHost: widget.isHost);
        }
        return _WaitingRoom(
            room: room, isHost: widget.isHost, roomCode: widget.roomCode);
      },
    );
  }
}

class _RoomMessage extends StatelessWidget {
  final String emoji;
  final String text;
  const _RoomMessage({required this.emoji, required this.text});

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: context.l10n.t('home_multiplayer').toUpperCase(),
      accent: GameColors.red,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: GamePanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(emoji, style: const TextStyle(fontSize: 52)),
                const SizedBox(height: 10),
                Text(text,
                    textAlign: TextAlign.center, style: GameText.title(17)),
                const SizedBox(height: 16),
                GameButton(
                  onPressed: () => Navigator.pop(context),
                  height: 52,
                  child: Text(_tr(context, 'Geri dön', 'Go back'),
                      style: GameText.title(17, color: GameColors.ink)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WaitingRoom extends ConsumerWidget {
  final MultiplayerRoom room;
  final bool isHost;
  final String roomCode;
  const _WaitingRoom({
    required this.room,
    required this.isHost,
    required this.roomCode,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countdown = room.countdownValue;
    final players = room.players.values.toList();
    return GameScaffold(
      title: _tr(context, 'BEKLEME ODASI', 'LOBBY'),
      accent: GameColors.red,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                16, 6, 16, 16 + MediaQuery.paddingOf(context).bottom),
            child: Column(
              children: [
                GamePanel(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(_tr(context, 'ODA KODU', 'ROOM CODE'),
                          style: GameText.title(14, color: GameColors.textSoft)),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(roomCode,
                            style: GameText.display(46,
                                    color: GameColors.yellow)
                                .copyWith(letterSpacing: 8)),
                      ),
                      const SizedBox(height: 8),
                      GameButton(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: roomCode));
                          GameHaptics.light();
                          _snack(context,
                              _tr(context, 'Kod kopyalandı!', 'Code copied!'),
                              good: true);
                        },
                        color: GameColors.sky,
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.copy_rounded,
                                color: Colors.white, size: 20),
                            const SizedBox(width: 6),
                            Text(_tr(context, 'Kopyala', 'Copy'),
                                style: GameText.title(15)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                        '${_tr(context, 'OYUNCULAR', 'PLAYERS')} (${players.length}/4)',
                        style: GameText.title(15, color: GameColors.textSoft)),
                  ],
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < players.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GamePanel(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      radius: 18,
                      color: Colors.black.withValues(alpha: 0.22),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor:
                                _playerColors[i % _playerColors.length],
                            child: Text(_initial(players[i].displayName),
                                style: GameText.title(16)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(players[i].displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GameText.label(16)),
                          ),
                          if (players[i].uid == room.hostId)
                            const Text('👑', style: TextStyle(fontSize: 20)),
                          if (players[i].status == PlayerStatus.disconnected)
                            const Icon(Icons.wifi_off_rounded,
                                color: GameColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                const Spacer(),
                if (countdown != null)
                  TweenAnimationBuilder<double>(
                    key: ValueKey(countdown),
                    tween: Tween(begin: 1.6, end: 1),
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutBack,
                    builder: (context, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: OutlinedTitle('$countdown', size: 96),
                  )
                else if (isHost)
                  room.canStart
                      ? GameButton(
                          onPressed: () async {
                            try {
                              await ref
                                  .read(multiplayerServiceProvider)
                                  .startGame(roomCode);
                            } catch (_) {
                              if (context.mounted) {
                                _snack(
                                    context,
                                    _tr(context, 'Oyun başlatılamadı.',
                                        'Could not start the game.'));
                              }
                            }
                          },
                          color: GameColors.green,
                          height: 66,
                          glow: true,
                          child: Text(_tr(context, '🚀 BAŞLAT', '🚀 START'),
                              style: GameText.display(26)),
                        )
                      : _WaitingHint(
                          text: _tr(context, 'Arkadaşının katılmasını bekle…',
                              'Waiting for a friend to join…'))
                else
                  _WaitingHint(
                      text: _tr(context, 'Oda sahibinin başlatması bekleniyor…',
                          'Waiting for the host to start…')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WaitingHint extends StatelessWidget {
  final String text;
  const _WaitingHint({required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(
              strokeWidth: 3, color: GameColors.yellow),
        ),
        const SizedBox(width: 10),
        Flexible(child: Text(text, style: GameText.label(15))),
      ],
    );
  }
}

// ─── Duel game ───────────────────────────────────────────────────────────────

class MultiplayerGameScreen extends ConsumerStatefulWidget {
  final MultiplayerRoom room;
  final bool isHost;
  const MultiplayerGameScreen({
    super.key,
    required this.room,
    required this.isHost,
  });

  @override
  ConsumerState<MultiplayerGameScreen> createState() => _MultiGameState();
}

class _MultiGameState extends ConsumerState<MultiplayerGameScreen>
    with SingleTickerProviderStateMixin {
  late MazeConfig _maze;
  late GameSession _session;
  late final Ticker _ticker;
  final _clock = ValueNotifier<double>(0);
  final _fx = BoardEffects();
  Duration _last = Duration.zero;
  double _now = 0;
  Timer? _syncTimer;
  bool _finishedSent = false;
  final String? _me = _myUid();

  @override
  void initState() {
    super.initState();
    _maze = _resolveMaze(widget.room);
    _session = GameSession(LevelSetup.forCustom(_maze));
    _ticker = createTicker(_onTick)..start();
  }

  /// The room stores the maze itself. When this app version generates the
  /// same board from the seed, use that copy because it carries a solution.
  static MazeConfig _resolveMaze(MultiplayerRoom room) {
    final data = room.mazeData;
    if (data == null) {
      return MazeGenerator.generate(12);
    }
    final stored = MazeConfig.fromMap(data);
    try {
      final level = stored.levelNumber;
      if (level > 0) {
        final generated = MazeGenerator.generate(level);
        if (generated.size == stored.size &&
            generated.start == stored.start &&
            generated.end == stored.end &&
            generated.walls.toSet().containsAll(stored.walls) &&
            generated.walls.length == stored.walls.length) {
          return generated;
        }
      }
    } catch (_) {}
    return stored;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    _syncTimer?.cancel();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _now += dt.clamp(0, 0.1);
    _fx.prune(_now);
    _clock.value = _now;
  }

  MultiplayerService get _service => ref.read(multiplayerServiceProvider);

  void _scheduleSync({bool now = false}) {
    if (now) {
      _syncTimer?.cancel();
      _syncTimer = null;
      _flush();
      return;
    }
    _syncTimer ??= Timer(const Duration(milliseconds: 160), () {
      _syncTimer = null;
      _flush();
    });
  }

  void _flush() {
    unawaited(_service
        .updatePath(widget.room.roomCode, _session.path, _session.moves)
        .catchError((_) {}));
  }

  void _handleEvents(List<GameEvent> events) {
    if (!mounted || events.isEmpty) return;
    var changed = false;
    for (final e in events) {
      switch (e.type) {
        case GameEventType.step:
          final cell = e.cell;
          if (cell != null) {
            final path = _session.path;
            final i = path.lastIndexOf(cell);
            if (i > 0) _fx.moved(path[i - 1], _now);
          }
          changed = true;
          _sound(SoundCue.move);
          GameHaptics.selection();
        case GameEventType.backtrack:
          if (e.cell != null) _fx.moved(e.cell!, _now);
          changed = true;
          _sound(SoundCue.move);
          GameHaptics.selection();
        case GameEventType.rewind:
          changed = true;
          _sound(SoundCue.tap);
          GameHaptics.light();
        case GameEventType.blocked:
        case GameEventType.blockedPainted:
        case GameEventType.blockedTargetLast:
          _sound(SoundCue.blocked);
          GameHaptics.light();
          if (e.type == GameEventType.blockedTargetLast) {
            _fx.shake(_now, strength: 4);
          }
        case GameEventType.win:
          changed = true;
          _onWin();
        default:
          break;
      }
    }
    if (changed && !_finishedSent) _scheduleSync();
    setState(() {});
  }

  void _onWin() {
    if (_finishedSent) return;
    _finishedSent = true;
    _fx.confetti(_maze.size, _now);
    _sound(SoundCue.win);
    GameHaptics.heavy();
    _scheduleSync(now: true);
    unawaited(_service.markFinished(widget.room.roomCode).catchError((_) {}));
  }

  void _sound(SoundCue cue) =>
      unawaited(ref.read(soundServiceProvider).play(cue));

  void _move(Direction d) {
    if (!_session.isPlaying) return;
    _handleEvents(_session.move(d));
  }

  void _undo() {
    if (!_session.isPlaying) return;
    _handleEvents(_session.undo());
  }

  void _restart() {
    if (!_session.isPlaying) return;
    GameHaptics.medium();
    setState(() => _session = GameSession(LevelSetup.forCustom(_maze)));
    _fx.clear();
    _scheduleSync(now: true);
  }

  Future<void> _leave() async {
    await _service.leaveRoom(widget.room.roomCode).catchError((_) {});
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(activeThemeProvider);
    final room =
        ref.watch(activeRoomProvider(widget.room.roomCode)).valueOrNull ??
            widget.room;
    final total = _maze.totalCells;
    final players = room.players.values.toList();
    final colorOf = {
      for (var i = 0; i < players.length; i++)
        players[i].uid: _playerColors[i % _playerColors.length],
    };
    final ranking = [...players]..sort((a, b) {
        if (a.finished != b.finished) return a.finished ? -1 : 1;
        if (a.finished && b.finished) {
          return (a.finishTime ?? 0).compareTo(b.finishTime ?? 0);
        }
        return b.path.length.compareTo(a.path.length);
      });
    final iWon = _session.status == SessionStatus.won;
    final showResults = iWon || room.status == RoomStatus.finished;

    final board = LayoutBuilder(builder: (context, c) {
      final side = c.biggest.shortestSide;
      return Center(
        child: SizedBox.square(
          dimension: side,
          child: GameBoard(
            session: _session,
            theme: theme,
            clock: _clock,
            effects: _fx,
            enabled: _session.isPlaying && !showResults,
            celebrate: iWon,
            onEvents: _handleEvents,
          ),
        ),
      );
    });

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: GameColors.bgBottom,
        body: GameBackground(
          accent: GameColors.red,
          child: BoardKeyboard(
            onMove: _move,
            onUndo: _undo,
            child: Stack(
              children: [
                SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                GameIconButton(
                                  icon: Icons.close_rounded,
                                  size: 44,
                                  tooltip: _tr(context, 'Ayrıl', 'Leave'),
                                  onPressed: _leave,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: OutlinedTitle(
                                        _tr(context, 'DÜELLO', 'DUEL'),
                                        size: 30),
                                  ),
                                ),
                                const SizedBox(width: 54),
                              ],
                            ),
                            const SizedBox(height: 8),
                            for (final p in ranking)
                              _RaceLane(
                                name: p.uid == _me
                                    ? _tr(context, 'Sen', 'You')
                                    : p.displayName,
                                color: colorOf[p.uid] ?? GameColors.pink,
                                progress: p.uid == _me
                                    ? _session.progress
                                    : p.progressPercent(total),
                                finished: p.uid == _me ? iWon : p.finished,
                                left: p.status == PlayerStatus.disconnected,
                                isMe: p.uid == _me,
                              ),
                            const SizedBox(height: 8),
                            Expanded(child: board),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: GameButton(
                                    onPressed: _session.isPlaying &&
                                            _session.path.length > 1
                                        ? _undo
                                        : null,
                                    color: GameColors.sky,
                                    height: 56,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.undo_rounded,
                                            color: Colors.white),
                                        const SizedBox(width: 6),
                                        Text(_tr(context, 'Geri al', 'Undo'),
                                            style: GameText.title(16)),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: GameButton(
                                    onPressed:
                                        _session.isPlaying ? _restart : null,
                                    color: GameColors.purple,
                                    height: 56,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.refresh_rounded,
                                            color: Colors.white),
                                        const SizedBox(width: 6),
                                        Text(
                                            _tr(context, 'Baştan', 'Restart'),
                                            style: GameText.title(16)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (showResults)
                  Positioned.fill(
                    child: _ResultsLayer(
                      ranking: ranking,
                      me: _me,
                      colorOf: colorOf,
                      total: total,
                      waiting: room.status != RoomStatus.finished,
                      onDone: _leave,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RaceLane extends StatelessWidget {
  final String name;
  final Color color;
  final double progress;
  final bool finished;
  final bool left;
  final bool isMe;

  const _RaceLane({
    required this.name,
    required this.color,
    required this.progress,
    required this.finished,
    required this.left,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Opacity(
        opacity: left ? 0.45 : 1,
        child: Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: color,
              child: Text(_initial(name), style: GameText.title(12)),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 74,
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GameText.label(13,
                      color: isMe ? GameColors.yellow : Colors.white)),
            ),
            Expanded(
              child: GameProgressBar(
                value: progress.clamp(0.0, 1.0),
                height: 14,
                color: color,
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 42,
              child: finished
                  ? const Text('🏁',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 18))
                  : Text('${(progress * 100).round()}%',
                      textAlign: TextAlign.right,
                      style: GameText.label(12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultsLayer extends StatelessWidget {
  final List<PlayerData> ranking;
  final String? me;
  final Map<String, Color> colorOf;
  final int total;
  final bool waiting;
  final VoidCallback onDone;

  const _ResultsLayer({
    required this.ranking,
    required this.me,
    required this.colorOf,
    required this.total,
    required this.waiting,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final myPlace = ranking.indexWhere((p) => p.uid == me) + 1;
    final first = myPlace == 1 && ranking.first.finished;
    return Container(
      color: Colors.black.withValues(alpha: 0.55),
      child: Stack(
        children: [
          if (first) const Positioned.fill(child: ConfettiBurst()),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: GamePanel(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(first ? '🏆' : '🏁',
                          style: const TextStyle(fontSize: 60)),
                      OutlinedTitle(
                        first
                            ? _tr(context, 'KAZANDIN!', 'YOU WIN!')
                            : myPlace > 0
                                ? _tr(context, '$myPlace. SIRADASIN',
                                    'YOU PLACED #$myPlace')
                                : _tr(context, 'BİTTİ', 'FINISHED'),
                        size: 38,
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < ranking.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 30,
                                child: Text(
                                  i == 0 && ranking[i].finished
                                      ? '🥇'
                                      : i == 1 && ranking[i].finished
                                          ? '🥈'
                                          : '${i + 1}.',
                                  style: GameText.title(16),
                                ),
                              ),
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: colorOf[ranking[i].uid] ??
                                    GameColors.pink,
                                child: Text(_initial(ranking[i].displayName),
                                    style: GameText.title(11)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  ranking[i].uid == me
                                      ? _tr(context, 'Sen', 'You')
                                      : ranking[i].displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GameText.label(15,
                                      color: ranking[i].uid == me
                                          ? GameColors.yellow
                                          : Colors.white),
                                ),
                              ),
                              Text(
                                ranking[i].finished
                                    ? '✓'
                                    : '${(ranking[i].progressPercent(total) * 100).round()}%',
                                style: GameText.title(15,
                                    color: ranking[i].finished
                                        ? GameColors.mint
                                        : GameColors.textSoft),
                              ),
                            ],
                          ),
                        ),
                      if (waiting) ...[
                        const SizedBox(height: 6),
                        _WaitingHint(
                            text: _tr(context, 'Diğerleri hâlâ oynuyor…',
                                'Others are still playing…')),
                      ],
                      const SizedBox(height: 14),
                      GameButton(
                        onPressed: onDone,
                        height: 56,
                        child: Text(_tr(context, 'Lobiye dön', 'Back to lobby'),
                            style: GameText.display(20, color: GameColors.ink)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
