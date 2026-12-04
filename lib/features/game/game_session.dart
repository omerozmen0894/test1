// lib/features/game/game_session.dart
//
// Pure game rules for one level: no Flutter imports, so it is easy to test.
// The screen feeds input (moves, taps, time) in and turns the returned
// events into sounds, haptics, particles and messages.
import 'dart:collection';
import 'dart:math' as math;

import '../../core/models/maze_model.dart';
import 'level_setup.dart';

enum SessionStatus { playing, won, failed }

enum FailReason { time, moves }

enum GameEventType {
  step,
  backtrack,
  rewind,
  blocked,
  blockedPainted,
  blockedTargetLast,
  blockedLocked,
  blockedRubble,
  blockedCrystalOrder,
  blockedOneWay,
  key,
  gatesOpen,
  crystal,
  gem,
  shield,
  timeBonus,
  bomb,
  trapHit,
  trapBlocked,
  trapDodged,
  ghostCatch,
  ghostBlocked,
  portal,
  combo,
  hint,
  hintRewind,
  noHint,
  freeze,
  freezeEnd,
  cleanse,
  timeShield,
  timeWarning,
  movesWarning,
  win,
  fail,
}

class GameEvent {
  final GameEventType type;
  final Cell? cell;
  final int value;
  final List<Cell> cells;

  const GameEvent(this.type, {this.cell, this.value = 0, this.cells = const []});

  @override
  String toString() => 'GameEvent($type, $cell, $value)';
}

class GameSession {
  final LevelSetup setup;

  final List<Cell> _path;
  final Set<Cell> _painted;

  SessionStatus status = SessionStatus.playing;
  FailReason? failReason;

  int moves = 0;
  int combo = 0;
  int bestCombo = 0;
  int shields;
  int hintsUsed = 0;
  int freeHintsLeft;
  int trapHits = 0;
  int ghostCatches = 0;
  int timeouts = 0;
  int extrasBought = 0;
  int freezeCards;
  int cleanseCards;

  double elapsed = 0;
  double trapClock = 0;
  double freezeLeft = 0;
  double? timeLimit;
  int? moveLimit;

  Cell? ghost;
  double _ghostTimer = 0;
  double ghostStun = 2.5;

  final Set<Cell> detonated = {};
  final Set<Cell> clearedRubble = {};
  final Set<Cell> usedPickups = {};
  final Set<Cell> disabledTraps = {};

  List<Cell> _hintRoute = const [];
  int _hintUntil = 0;
  bool _timeWarned = false;
  bool _movesWarned = false;

  GameSession(this.setup)
      : _path = [setup.maze.start],
        _painted = {setup.maze.start},
        shields = setup.startShields,
        freeHintsLeft = setup.freeHints,
        freezeCards = setup.freezeCards,
        cleanseCards = setup.cleanseCards,
        timeLimit = setup.timeLimit?.toDouble(),
        moveLimit = setup.moveLimit {
    if (setup.has(Mechanic.ghost)) ghost = setup.maze.end;
  }

  // ---------------------------------------------------------------- getters
  MazeConfig get maze => setup.maze;
  List<Cell> get path => UnmodifiableListView(_path);
  Cell get head => _path.last;
  Cell? get previous => _path.length >= 2 ? _path[_path.length - 2] : null;
  bool isPainted(Cell c) => _painted.contains(c);
  int get painted => _path.length;
  int get total => maze.totalCells;
  double get progress => total == 0 ? 0 : _path.length / total;
  bool get isPlaying => status == SessionStatus.playing;
  bool get frozen => freezeLeft > 0;

  int get keysCollected => setup.keys.where(_painted.contains).length;
  bool get gatesOpen => keysCollected >= setup.keys.length;
  int get crystalsCollected {
    var n = 0;
    for (final c in setup.crystals) {
      if (!_painted.contains(c)) break;
      n++;
    }
    return n;
  }

  int get gemsCollected => setup.gems.where(_painted.contains).length;
  Cell? get nextCrystal => crystalsCollected < setup.crystals.length
      ? setup.crystals[crystalsCollected]
      : null;

  double? get timeLeft =>
      timeLimit == null ? null : math.max(0, timeLimit! - elapsed);
  int? get movesLeft => moveLimit == null ? null : moveLimit! - moves;
  int get perfectMoves => total - 1;
  int get hits => trapHits + ghostCatches + timeouts;

  /// Upcoming hint tiles (at most three).
  List<Cell> get hintCells {
    if (_hintRoute.isEmpty) return const [];
    final from = _path.length;
    if (from >= _hintUntil || from >= _hintRoute.length) return const [];
    if (!_isPrefixOf(_path, _hintRoute)) return const [];
    return _hintRoute.sublist(from, math.min(_hintUntil, _hintRoute.length));
  }

  bool isTrapActive(Cell c) =>
      setup.traps.containsKey(c) && !disabledTraps.contains(c);

  /// 0..1 position of a trap in its cycle; spikes are up while < armedShare.
  static const armedShare = 0.45;
  double trapPhase(Cell c) {
    final offset = setup.traps[c] ?? 0;
    return (trapClock / setup.trapPeriod + offset) % 1.0;
  }

  bool isTrapArmed(Cell c) => isTrapActive(c) && trapPhase(c) < armedShare;

  /// Spike height for drawing: 1 = up, 0 = down, small values = warning.
  double trapLevel(Cell c) {
    if (!isTrapActive(c)) return 0;
    final p = trapPhase(c);
    if (p < armedShare) {
      final rise = math.min(1.0, p / 0.06);
      final fall = math.min(1.0, (armedShare - p) / 0.06);
      return math.min(rise, fall);
    }
    if (p > 0.82) return (p - 0.82) / 0.18 * 0.3;
    return 0;
  }

  bool isRubble(Cell c) =>
      setup.rubble.containsKey(c) && !clearedRubble.contains(c);
  bool isBombLive(Cell c) =>
      setup.bombs.contains(c) && !detonated.contains(c);

  // ------------------------------------------------------------------ input
  /// Moves the head one tile in [d]; backtracks if that tile is the previous one.
  List<GameEvent> move(Direction d) => _stepTo(head.step(d));

  /// Handles a tap or drag onto [target]. Adjacent tiles are stepped onto,
  /// painted tiles rewind the line to that tile.
  List<GameEvent> touch(Cell target, {bool dragging = false}) {
    if (!isPlaying || !maze.inBounds(target)) return const [];
    if (target == head) return const [];
    if (target == previous) return _stepTo(target);
    if (_painted.contains(target)) {
      if (dragging) return const [];
      return rewindTo(target);
    }
    if (head.isAdjacentTo(target)) return _stepTo(target);
    return const [];
  }

  /// Walks toward a tile that may be several tiles away (fast drags).
  List<GameEvent> dragTo(Cell target) {
    if (!isPlaying || !maze.inBounds(target)) return const [];
    final events = <GameEvent>[];
    var guard = 0;
    while (isPlaying && head != target && guard++ < 12) {
      if (target == previous) {
        events.addAll(_stepTo(target));
        break;
      }
      if (_painted.contains(target)) {
        // Dragging back over the recent part of the line rewinds it.
        final i = _path.indexOf(target);
        if (i >= _path.length - 6) events.addAll(rewindTo(target));
        break;
      }
      final dr = target.row - head.row;
      final dc = target.col - head.col;
      final options = <Direction>[
        if (dr.abs() >= dc.abs()) ...[
          if (dr != 0) dr > 0 ? Direction.down : Direction.up,
          if (dc != 0) dc > 0 ? Direction.right : Direction.left,
        ] else ...[
          if (dc != 0) dc > 0 ? Direction.right : Direction.left,
          if (dr != 0) dr > 0 ? Direction.down : Direction.up,
        ],
      ];
      Cell? next;
      for (final d in options) {
        final c = head.step(d);
        if (_canEnter(head, c)) {
          next = c;
          break;
        }
      }
      if (next == null) {
        // Report why the most direct tile is blocked, then stop.
        if (options.isNotEmpty) {
          final c = head.step(options.first);
          if (c != previous) events.addAll(_stepTo(c));
        }
        break;
      }
      final before = _path.length;
      events.addAll(_stepTo(next));
      if (_path.length <= before) break;
    }
    return events;
  }

  List<GameEvent> undo() {
    if (!isPlaying || _path.length <= 1) return const [];
    final removed = _path.removeLast();
    _painted.remove(removed);
    _breakCombo();
    return [GameEvent(GameEventType.backtrack, cell: removed)];
  }

  List<GameEvent> rewindTo(Cell cell) {
    if (!isPlaying) return const [];
    final index = _path.indexOf(cell);
    if (index < 0 || index == _path.length - 1) return const [];
    _truncate(index + 1);
    _breakCombo();
    return [GameEvent(GameEventType.rewind, cell: cell)];
  }

  // ------------------------------------------------------------------- time
  List<GameEvent> tick(double dt) {
    if (!isPlaying || dt <= 0) return const [];
    final events = <GameEvent>[];
    if (freezeLeft > 0) {
      freezeLeft -= dt;
      if (freezeLeft <= 0) {
        freezeLeft = 0;
        events.add(const GameEvent(GameEventType.freezeEnd));
      }
      return events;
    }
    elapsed += dt;
    trapClock += dt;

    final left = timeLeft;
    if (left != null) {
      if (!_timeWarned && left <= 10 && left > 0) {
        _timeWarned = true;
        events.add(GameEvent(GameEventType.timeWarning, value: left.ceil()));
      }
      if (left <= 0) {
        timeouts++;
        if (shields > 0) {
          shields--;
          timeLimit = elapsed + 10;
          _timeWarned = false;
          _breakCombo();
          events.add(const GameEvent(GameEventType.timeShield, value: 10));
        } else {
          status = SessionStatus.failed;
          failReason = FailReason.time;
          events.add(const GameEvent(GameEventType.fail));
          return events;
        }
      }
    }

    if (ghost != null) {
      if (ghostStun > 0) {
        ghostStun -= dt;
      } else {
        _ghostTimer += dt;
        if (_ghostTimer >= setup.ghostStep) {
          _ghostTimer = 0;
          ghost = _nextGhostStep();
          if (ghost == head) events.addAll(_ghostCaught());
        }
      }
    }
    return events;
  }

  // ---------------------------------------------------------------- powers
  bool get canUseHint => isPlaying;

  /// Shows the next tiles of a route that finishes the level. When the line
  /// cannot be finished any more, it is rewound to where it went wrong.
  List<GameEvent> useHint({bool consumeFree = true}) {
    if (!isPlaying) return const [];
    final events = _computeHint();
    if (consumeFree &&
        freeHintsLeft > 0 &&
        events.any((e) => e.type == GameEventType.hint)) {
      freeHintsLeft--;
    }
    return events;
  }

  List<GameEvent> _computeHint() {
    final solution = setup.solution;
    if (_isPrefixOf(_path, solution)) {
      return _showHint(solution);
    }
    final completion = complete(_path, budget: const Duration(milliseconds: 220));
    if (completion != null) return _showHint(completion);
    if (solution.isEmpty) return const [GameEvent(GameEventType.noHint)];
    var common = 0;
    while (common < _path.length &&
        common < solution.length &&
        _path[common] == solution[common]) {
      common++;
    }
    common = math.max(1, common);
    final cell = solution[common - 1];
    _truncate(common);
    _breakCombo();
    final events = _showHint(solution);
    return [GameEvent(GameEventType.hintRewind, cell: cell), ...events];
  }

  List<GameEvent> _showHint(List<Cell> route) {
    hintsUsed++;
    _hintRoute = route;
    _hintUntil = math.min(route.length, _path.length + 3);
    return [GameEvent(GameEventType.hint, cells: hintCells)];
  }

  List<GameEvent> useFreeze() {
    if (!isPlaying || freezeCards <= 0 || frozen) return const [];
    freezeCards--;
    freezeLeft = 5;
    return const [GameEvent(GameEventType.freeze, value: 5)];
  }

  List<GameEvent> useCleanse() {
    if (!isPlaying || cleanseCards <= 0) return const [];
    final active = setup.traps.keys
        .where((c) => !disabledTraps.contains(c) && !_painted.contains(c))
        .toList()
      ..sort((a, b) => a.distanceTo(head).compareTo(b.distanceTo(head)));
    if (active.isEmpty) return const [];
    cleanseCards--;
    final removed = active.take(2).toList();
    disabledTraps.addAll(removed);
    return [GameEvent(GameEventType.cleanse, cells: removed)];
  }

  /// Continue after a fail: more time or more moves.
  void continueWithExtra() {
    if (status != SessionStatus.failed) return;
    if (failReason == FailReason.time) {
      timeLimit = elapsed + 15;
      _timeWarned = false;
    } else if (failReason == FailReason.moves) {
      moveLimit = (moveLimit ?? moves) + 5;
      _movesWarned = false;
    }
    extrasBought++;
    failReason = null;
    status = SessionStatus.playing;
  }

  // ---------------------------------------------------------------- scoring
  int get stars {
    final extra = moves - perfectMoves;
    final slack3 = math.max(2, total ~/ 12);
    final slack2 = math.max(8, total ~/ 3);
    var result = 1;
    if (hintsUsed == 0 && extra <= slack3) {
      result = 3;
    } else if (hintsUsed <= 1 && extra <= slack2) {
      result = 2;
    }
    if (setup.goal == LevelGoal.cleanRun && trapHits > 0) {
      result = 1;
    }
    if (hits > 0) result = math.min(result, 2);
    if (hits > 2) result = 1;
    if (extrasBought > 0) result = math.min(result, 2);
    return result;
  }

  bool get isPerfect => hintsUsed == 0 && moves <= perfectMoves && hits == 0;

  // --------------------------------------------------------------- internals
  bool _canEnter(Cell from, Cell to) {
    if (!maze.isValid(to) || _painted.contains(to)) return false;
    if (to == maze.end && _path.length + 1 != total) return false;
    final arrow = setup.oneWay[from];
    if (arrow != null && from.isAdjacentTo(to) &&
        DirectionExt.between(from, to) != arrow) {
      return false;
    }
    if ((setup.gates.contains(to) || to == maze.end) && !gatesOpen) {
      return false;
    }
    if (isRubble(to)) return false;
    final ci = setup.crystals.indexOf(to);
    if (ci > 0 && !_painted.contains(setup.crystals[ci - 1])) return false;
    return true;
  }

  List<GameEvent> _stepTo(Cell next) {
    if (!isPlaying) return const [];
    if (next == previous) {
      final removed = _path.removeLast();
      _painted.remove(removed);
      _breakCombo();
      return [GameEvent(GameEventType.backtrack, cell: removed)];
    }
    GameEvent blocked(GameEventType type) {
      _breakCombo();
      return GameEvent(type, cell: next);
    }

    if (!maze.isValid(next)) return [blocked(GameEventType.blocked)];
    final arrow = setup.oneWay[head];
    if (arrow != null && DirectionExt.between(head, next) != arrow) {
      return [blocked(GameEventType.blockedOneWay)];
    }
    if (_painted.contains(next)) return [blocked(GameEventType.blockedPainted)];
    if ((setup.gates.contains(next) || next == maze.end) && !gatesOpen) {
      return [blocked(GameEventType.blockedLocked)];
    }
    if (next == maze.end && _path.length + 1 != total) {
      return [blocked(GameEventType.blockedTargetLast)];
    }
    if (isRubble(next)) return [blocked(GameEventType.blockedRubble)];
    final ci = setup.crystals.indexOf(next);
    if (ci > 0 && !_painted.contains(setup.crystals[ci - 1])) {
      return [blocked(GameEventType.blockedCrystalOrder)];
    }

    final events = <GameEvent>[];
    _append(next);
    events.add(GameEvent(GameEventType.step, cell: next));
    events.addAll(_enterEffects(next));

    // Portal: walking onto a portal tile jumps to its twin.
    final twin = setup.portals[next];
    if (isPlaying &&
        _path.last == next &&
        twin != null &&
        !_painted.contains(twin) &&
        twin != maze.end) {
      _append(twin);
      events.add(GameEvent(GameEventType.portal, cell: twin, cells: [next, twin]));
      events.addAll(_enterEffects(twin));
    }

    if (isPlaying && ghost != null && ghost == head && !_isWinState) {
      events.addAll(_ghostCaught());
    }

    if (isPlaying && _isWinState) {
      status = SessionStatus.won;
      events.add(const GameEvent(GameEventType.win));
      return events;
    }

    final limit = moveLimit;
    if (isPlaying && limit != null) {
      final left = limit - moves;
      if (left <= 0) {
        status = SessionStatus.failed;
        failReason = FailReason.moves;
        events.add(const GameEvent(GameEventType.fail));
        return events;
      }
      if (!_movesWarned && left <= 5) {
        _movesWarned = true;
        events.add(GameEvent(GameEventType.movesWarning, value: left));
      }
    }

    final milestone = combo ~/ 5;
    if (milestone > _comboMilestone) {
      _comboMilestone = milestone;
      events.add(GameEvent(GameEventType.combo, value: milestone * 5));
    }
    return events;
  }

  int _comboMilestone = 0;

  void _breakCombo() {
    combo = 0;
    _comboMilestone = 0;
  }

  bool get _isWinState => _path.length == total && head == maze.end;

  void _append(Cell cell) {
    _path.add(cell);
    _painted.add(cell);
    moves++;
    combo++;
    bestCombo = math.max(bestCombo, combo);
  }

  void _truncate(int length) {
    final keep = math.max(1, length);
    while (_path.length > keep) {
      _painted.remove(_path.removeLast());
    }
  }

  List<GameEvent> _enterEffects(Cell cell) {
    final events = <GameEvent>[];
    final keyIndex = setup.keys.indexOf(cell);
    if (keyIndex >= 0) {
      events.add(GameEvent(GameEventType.key, cell: cell, value: keysCollected));
      if (gatesOpen && setup.gates.isNotEmpty) {
        events.add(GameEvent(GameEventType.gatesOpen, cells: setup.gates));
      }
      combo += 2;
    }
    final crystalIndex = setup.crystals.indexOf(cell);
    if (crystalIndex >= 0) {
      events.add(GameEvent(GameEventType.crystal,
          cell: cell, value: crystalIndex + 1));
      if (timeLimit != null) timeLimit = timeLimit! + 4;
      combo += 2;
    }
    if (setup.gems.contains(cell)) {
      events.add(GameEvent(GameEventType.gem, cell: cell));
    }
    if (setup.shields.contains(cell) && usedPickups.add(cell)) {
      shields = math.min(3, shields + 1);
      events.add(GameEvent(GameEventType.shield, cell: cell, value: shields));
    }
    if (setup.timeBonus.contains(cell) &&
        timeLimit != null &&
        usedPickups.add(cell)) {
      timeLimit = timeLimit! + 6;
      events.add(GameEvent(GameEventType.timeBonus, cell: cell, value: 6));
    }
    if (isBombLive(cell)) {
      detonated.add(cell);
      final cleared = [
        for (final e in setup.rubble.entries)
          if (e.value == cell) e.key
      ];
      clearedRubble.addAll(cleared);
      combo += 2;
      events.add(GameEvent(GameEventType.bomb, cell: cell, cells: cleared));
    }
    if (isTrapActive(cell)) {
      if (isTrapArmed(cell)) {
        trapHits++;
        _breakCombo();
        if (shields > 0) {
          shields--;
          events.add(GameEvent(GameEventType.trapBlocked, cell: cell));
        } else {
          _truncate(_path.length - 2);
          _hintRoute = const [];
          events.add(GameEvent(GameEventType.trapHit, cell: cell));
        }
      } else {
        events.add(GameEvent(GameEventType.trapDodged, cell: cell));
      }
    }
    return events;
  }

  List<GameEvent> _ghostCaught() {
    ghostCatches++;
    _breakCombo();
    final at = head;
    ghost = maze.end;
    _ghostTimer = 0;
    if (shields > 0) {
      shields--;
      ghostStun = 3;
      return [GameEvent(GameEventType.ghostBlocked, cell: at)];
    }
    ghostStun = 2.5;
    _truncate(_path.length - 3);
    _hintRoute = const [];
    return [GameEvent(GameEventType.ghostCatch, cell: at)];
  }

  Cell? _nextGhostStep() {
    final from = ghost;
    if (from == null) return null;
    // Breadth-first search over unpainted tiles toward the head.
    final target = head;
    final prev = <Cell, Cell>{};
    final queue = Queue<Cell>()..add(from);
    final seen = {from};
    var found = false;
    while (queue.isNotEmpty) {
      final c = queue.removeFirst();
      if (c == target) {
        found = true;
        break;
      }
      for (final d in Direction.values) {
        final n = c.step(d);
        if (!maze.isValid(n) || seen.contains(n)) continue;
        if (_painted.contains(n) && n != target) continue;
        seen.add(n);
        prev[n] = c;
        queue.add(n);
      }
    }
    if (!found) return from;
    var step = target;
    while (prev[step] != null && prev[step] != from) {
      step = prev[step]!;
    }
    return step;
  }

  static bool _isPrefixOf(List<Cell> prefix, List<Cell> route) {
    if (prefix.length > route.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (prefix[i] != route[i]) return false;
    }
    return true;
  }

  /// Rule-aware search that completes [prefix] into a winning route.
  List<Cell>? complete(List<Cell> prefix,
      {Duration budget = const Duration(milliseconds: 300)}) {
    if (prefix.isEmpty) return null;
    final n = maze.size;
    final count = n * n;
    final open = List<bool>.filled(count, false);
    for (final c in maze.openCells) {
      open[c.row * n + c.col] = true;
    }
    int idx(Cell c) => c.row * n + c.col;
    Cell cellOf(int i) => Cell(i ~/ n, i % n);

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
    final twin = List<int>.filled(count, -1);
    setup.portals.forEach((a, b) => twin[idx(a)] = idx(b));

    final visited = List<bool>.filled(count, false);
    final route = <int>[];
    for (final c in prefix) {
      final i = idx(c);
      if (visited[i]) return null;
      visited[i] = true;
      route.add(i);
    }
    final end = idx(maze.end);
    final total = maze.totalCells;
    final keyIdx = setup.keys.map(idx).toList();
    final gateSet = setup.gates.map(idx).toSet();
    final crystalIdx = setup.crystals.map(idx).toList();
    final rubbleBomb = <int, int>{
      for (final e in setup.rubble.entries)
        if (!clearedRubble.contains(e.key)) idx(e.key): idx(e.value),
    };
    final arrows = <int, int>{
      for (final e in setup.oneWay.entries)
        idx(e.key): idx(e.key.step(e.value)),
    };

    bool allowed(int from, int to, int length) {
      if (!open[to] || visited[to]) return false;
      if (to == end && length + 1 != total) return false;
      final arrow = arrows[from];
      if (arrow != null && arrow != to && twin[from] != to) return false;
      if ((gateSet.contains(to) || to == end) &&
          keyIdx.any((k) => !visited[k])) {
        return false;
      }
      final bomb = rubbleBomb[to];
      if (bomb != null && !visited[bomb]) return false;
      final ci = crystalIdx.indexOf(to);
      if (ci > 0 && !visited[crystalIdx[ci - 1]]) return false;
      return true;
    }

    final watch = Stopwatch()..start();
    var calls = 0;
    var timedOut = false;
    final stack = List<int>.filled(count, 0);

    bool hopeless(int head) {
      // Every unvisited tile must still be reachable from the head and at
      // most one of them (besides the exit) may be a dead end.
      var remaining = 0;
      for (var i = 0; i < count; i++) {
        if (open[i] && !visited[i]) remaining++;
      }
      if (remaining == 0) return false;
      var reached = 0;
      var top = 0;
      final mark = List<bool>.filled(count, false);
      mark[head] = true;
      stack[top++] = head;
      while (top > 0) {
        final c = stack[--top];
        void visit(int m) {
          if (mark[m] || visited[m]) return;
          mark[m] = true;
          reached++;
          stack[top++] = m;
        }

        for (final m in neighbours[c]) {
          visit(m);
        }
        if (twin[c] >= 0) visit(twin[c]);
      }
      if (reached < remaining) return true;
      for (var i = 0; i < count; i++) {
        if (!open[i] || visited[i] || i == end) continue;
        var exits = 0;
        for (final m in neighbours[i]) {
          if (!visited[m] || m == head) exits++;
        }
        if (twin[i] >= 0 && (!visited[twin[i]] || twin[i] == head)) exits++;
        // A tile other than the exit needs a way in and a way out.
        if (exits <= 1) return true;
      }
      return false;
    }

    bool dfs(bool arrivedByWalking) {
      if ((++calls & 127) == 0 && watch.elapsed > budget) timedOut = true;
      if (timedOut) return false;
      final head = route.last;
      if (route.length == total) return head == end;
      if (hopeless(head)) return false;
      final options = <int>[];
      final jump = twin[head];
      if (arrivedByWalking && jump >= 0 && !visited[jump] && jump != end) {
        if (allowed(head, jump, route.length)) options.add(jump);
      } else {
        for (final m in neighbours[head]) {
          if (allowed(head, m, route.length)) options.add(m);
        }
        int degree(int cell) {
          var d = 0;
          for (final m in neighbours[cell]) {
            if (!visited[m]) d++;
          }
          return d;
        }

        options.sort((a, b) => degree(a).compareTo(degree(b)));
      }
      for (final m in options) {
        visited[m] = true;
        route.add(m);
        final walked = twin[head] != m || !arrivedByWalking;
        if (dfs(walked)) return true;
        route.removeLast();
        visited[m] = false;
        if (timedOut) return false;
      }
      return false;
    }

    if (!dfs(false)) return null;
    return [for (final i in route) cellOf(i)];
  }
}
