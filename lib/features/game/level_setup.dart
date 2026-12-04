// lib/features/game/level_setup.dart
//
// Decides which mechanics a level uses and where every item sits. All items
// are placed along the level's known solution route, in an order that this
// route respects, so every level stays solvable with every mechanic enabled.
import 'dart:math' as math;

import '../../core/maze_generator.dart';
import '../../core/models/maze_model.dart';

enum GameMode { campaign, daily, endless, custom }

enum LevelGoal { fill, keys, crystals, cleanRun, boss }

enum Mechanic {
  keys,
  bombs,
  timer,
  traps,
  ghost,
  crystals,
  moveLimit,
  oneWay,
  portal,
}

class LevelSetup {
  final MazeConfig maze;
  final List<Cell> solution;
  final GameMode mode;
  final int level;
  final LevelGoal goal;
  final Set<Mechanic> mechanics;

  /// Mechanic shown for the first time in this level (gets an intro card).
  final Mechanic? newMechanic;
  final bool isBoss;

  final List<Cell> keys;
  final List<Cell> gates;
  final List<Cell> crystals;
  final List<Cell> bombs;

  /// rubble tile -> bomb that clears it
  final Map<Cell, Cell> rubble;

  /// trap tile -> phase offset (0..1)
  final Map<Cell, double> traps;
  final List<Cell> gems;
  final List<Cell> shields;
  final List<Cell> timeBonus;

  /// Two-way teleport pairs (both directions are stored).
  final Map<Cell, Cell> portals;
  final Map<Cell, Direction> oneWay;

  final int? timeLimit;
  final int? moveLimit;
  final double ghostStep;
  final double trapPeriod;
  final int startShields;
  final int freeHints;
  final int freezeCards;
  final int cleanseCards;

  const LevelSetup({
    required this.maze,
    required this.solution,
    required this.mode,
    required this.level,
    required this.goal,
    required this.mechanics,
    required this.newMechanic,
    required this.isBoss,
    required this.keys,
    required this.gates,
    required this.crystals,
    required this.bombs,
    required this.rubble,
    required this.traps,
    required this.gems,
    required this.shields,
    required this.timeBonus,
    required this.portals,
    required this.oneWay,
    required this.timeLimit,
    required this.moveLimit,
    required this.ghostStep,
    required this.trapPeriod,
    required this.startShields,
    required this.freeHints,
    required this.freezeCards,
    required this.cleanseCards,
  });

  bool has(Mechanic m) => mechanics.contains(m);
  bool get hasHazards =>
      has(Mechanic.traps) || has(Mechanic.ghost) || has(Mechanic.timer);
  int get zone => level <= 0 ? 0 : (level - 1) ~/ 10;

  /// First campaign level that introduces each mechanic.
  static const introLevels = <Mechanic, int>{
    Mechanic.keys: 2,
    Mechanic.bombs: 3,
    Mechanic.timer: 4,
    Mechanic.traps: 5,
    Mechanic.ghost: 6,
    Mechanic.crystals: 8,
    Mechanic.moveLimit: 12,
    Mechanic.oneWay: 14,
    Mechanic.portal: 18,
  };

  static Set<Mechanic> campaignMechanics(int level) {
    switch (level) {
      case <= 1:
        return {};
      case 2:
        return {Mechanic.keys};
      case 3:
        return {Mechanic.bombs};
      case 4:
        return {Mechanic.timer};
      case 5:
        return {Mechanic.traps};
      case 6:
        return {Mechanic.ghost};
      case 7:
        return {Mechanic.keys, Mechanic.timer};
      case 8:
        return {Mechanic.crystals};
      case 9:
        return {Mechanic.bombs, Mechanic.traps};
    }
    final zone = (level - 1) ~/ 10;
    final slot = level % 10;
    final m = <Mechanic>{};
    switch (slot) {
      case 0: // boss
        m.addAll([Mechanic.ghost, Mechanic.timer]);
        if (level >= 20) m.add(Mechanic.traps);
        if (level >= 30) m.add(Mechanic.moveLimit);
      case 1:
        m.add(Mechanic.bombs);
        if (zone >= 2) m.add(Mechanic.timer);
        if (zone >= 4) m.add(Mechanic.oneWay);
      case 2:
        m.add(Mechanic.keys);
        if (level >= 12) m.add(Mechanic.moveLimit);
      case 3:
        m.add(Mechanic.ghost);
        if (zone >= 3) m.add(Mechanic.traps);
      case 4:
        m.add(Mechanic.traps);
        if (level >= 14) m.add(Mechanic.oneWay);
      case 5:
        m.add(Mechanic.crystals);
        if (zone >= 2) m.add(Mechanic.timer);
        if (zone >= 5) m.add(Mechanic.ghost);
      case 6:
        m.addAll([Mechanic.bombs, Mechanic.timer]);
        if (zone >= 4) m.add(Mechanic.traps);
      case 7:
        m.addAll([Mechanic.keys, Mechanic.ghost]);
        if (zone >= 5) m.add(Mechanic.moveLimit);
      case 8:
        m.add(level >= 18 ? Mechanic.portal : Mechanic.traps);
        if (zone >= 3) m.add(Mechanic.crystals);
      case 9:
        m.add(level >= 19 ? Mechanic.oneWay : Mechanic.crystals);
        if (zone >= 2) m.add(Mechanic.bombs);
        if (zone >= 6) m.add(Mechanic.timer);
    }
    return m;
  }

  static Set<Mechanic> dailyMechanics(DateTime date) {
    final key = date.year * 10000 + date.month * 100 + date.day;
    const options = [
      <Mechanic>{},
      {Mechanic.keys},
      {Mechanic.crystals},
      {Mechanic.bombs},
      {Mechanic.oneWay},
      {Mechanic.portal},
      {Mechanic.keys, Mechanic.bombs},
    ];
    return {...options[key % options.length]};
  }

  static Set<Mechanic> endlessMechanics(int stage, int runSeed) {
    if (stage <= 2) return {};
    final rng = SeededRandom(runSeed ^ (stage * 7349));
    const pool = [
      Mechanic.bombs,
      Mechanic.keys,
      Mechanic.crystals,
      Mechanic.traps,
      Mechanic.ghost,
      Mechanic.timer,
      Mechanic.oneWay,
      Mechanic.portal,
    ];
    final count = stage < 6 ? 1 : (stage < 12 ? 2 : 3);
    final result = <Mechanic>{};
    var guard = 0;
    while (result.length < count && guard++ < 40) {
      result.add(pool[rng.nextInt(pool.length)]);
    }
    return result;
  }

  factory LevelSetup.forCampaign(int level, {MazeConfig? maze}) {
    return LevelSetup.build(
      maze: maze ?? MazeGenerator.generate(level),
      mode: GameMode.campaign,
      level: level,
      mechanics: campaignMechanics(level),
    );
  }

  factory LevelSetup.forDaily(DateTime date) {
    return LevelSetup.build(
      maze: MazeGenerator.generateDaily(date),
      mode: GameMode.daily,
      level: 0,
      mechanics: dailyMechanics(date),
    );
  }

  factory LevelSetup.forEndless(int stage, int runSeed) {
    return LevelSetup.build(
      maze: MazeGenerator.generateEndless(stage, runSeed),
      mode: GameMode.endless,
      level: stage,
      mechanics: endlessMechanics(stage, runSeed),
    );
  }

  factory LevelSetup.forCustom(MazeConfig maze) {
    return LevelSetup.build(
      maze: maze,
      mode: GameMode.custom,
      level: maze.levelNumber,
      mechanics: const {},
    );
  }

  factory LevelSetup.build({
    required MazeConfig maze,
    required GameMode mode,
    required int level,
    required Set<Mechanic> mechanics,
  }) {
    final known = MazeSolver.solve(maze);
    final mech = {...mechanics};
    if (known == null || known.length < 12) {
      // Tiny or unsolved boards stay plain.
      mech.clear();
    }
    var route = known ?? const <Cell>[];
    var board = maze;
    final isBoss = mode == GameMode.campaign && level > 0 && level % 10 == 0;
    final zone = level <= 0 ? 1 : (level - 1) ~/ 10;

    // Portals change the route (and therefore the exit), so they come first.
    final portals = <Cell, Cell>{};
    if (mech.contains(Mechanic.portal)) {
      final plan = _planPortal(route);
      if (plan == null) {
        mech.remove(Mechanic.portal);
      } else {
        route = plan.route;
        portals[plan.a] = plan.b;
        portals[plan.b] = plan.a;
        board = MazeConfig(
          size: maze.size,
          start: maze.start,
          end: route.last,
          walls: maze.walls,
          levelNumber: maze.levelNumber,
          isDaily: maze.isDaily,
          isCustom: maze.isCustom,
          customId: maze.customId,
          solution: route,
        );
      }
    }

    final placer = _Placer(route);
    for (final cell in portals.keys) {
      final i = route.indexOf(cell);
      placer.reserve(i);
      placer.reserve(i - 1);
      placer.reserve(i + 1);
    }

    final keys = <Cell>[];
    final gates = <Cell>[];
    if (mech.contains(Mechanic.keys)) {
      final twoKeys = level >= 15 || isBoss || route.length >= 50;
      for (final f in twoKeys ? const [0.16, 0.34] : const [0.22]) {
        final i = placer.take(f);
        if (i != null) keys.add(route[i]);
      }
      for (final f in twoKeys ? const [0.55, 0.74] : const [0.6]) {
        final i = placer.take(f);
        if (i != null) gates.add(route[i]);
      }
      final lastKey = keys.map(route.indexOf).fold<int>(-1, math.max);
      gates.removeWhere((g) => route.indexOf(g) <= lastKey);
      if (keys.isEmpty) mech.remove(Mechanic.keys);
    }

    final crystals = <Cell>[];
    if (mech.contains(Mechanic.crystals)) {
      final fractions = route.length >= 45
          ? const [0.18, 0.4, 0.62, 0.82]
          : const [0.22, 0.5, 0.78];
      for (final f in fractions) {
        final i = placer.take(f);
        if (i != null) crystals.add(route[i]);
      }
      crystals.sort((a, b) => route.indexOf(a).compareTo(route.indexOf(b)));
      if (crystals.length < 2) {
        crystals.clear();
        mech.remove(Mechanic.crystals);
      }
    }

    final bombs = <Cell>[];
    final rubble = <Cell, Cell>{};
    if (mech.contains(Mechanic.bombs)) {
      final fractions =
          level >= 13 || route.length >= 40 ? const [0.28, 0.62] : const [0.4];
      for (final f in fractions) {
        final i = placer.take(f, maxIndex: route.length - 4);
        if (i == null) continue;
        final bomb = route[i];
        final blocked = <Cell>[];
        for (final offset in level >= 21 ? const [1, 2] : const [1]) {
          if (placer.reserveExact(i + offset)) blocked.add(route[i + offset]);
        }
        if (blocked.isEmpty) continue;
        bombs.add(bomb);
        for (final r in blocked) {
          rubble[r] = bomb;
        }
      }
      if (bombs.isEmpty) mech.remove(Mechanic.bombs);
    }

    final oneWay = <Cell, Direction>{};
    if (mech.contains(Mechanic.oneWay)) {
      final fractions = route.length >= 50
          ? const [0.25, 0.5, 0.75]
          : const [0.33, 0.66];
      for (final f in fractions) {
        final i = placer.take(f, maxIndex: route.length - 3);
        if (i == null) continue;
        oneWay[route[i]] = DirectionExt.between(route[i], route[i + 1]);
      }
      if (oneWay.isEmpty) mech.remove(Mechanic.oneWay);
    }

    final traps = <Cell, double>{};
    if (mech.contains(Mechanic.traps)) {
      final count = math.min(1 + level ~/ 20 + (isBoss ? 1 : 0), 4);
      for (var t = 0; t < math.max(count, 1); t++) {
        final f = 0.3 + t * (0.55 / math.max(count, 1));
        final i = placer.take(f);
        if (i != null) traps[route[i]] = (t * 0.37) % 1.0;
      }
      if (traps.isEmpty) mech.remove(Mechanic.traps);
    }

    final timeBonus = <Cell>[];
    if (mech.contains(Mechanic.timer)) {
      for (final f in route.length >= 40 ? const [0.45, 0.8] : const [0.6]) {
        final i = placer.take(f);
        if (i != null) timeBonus.add(route[i]);
      }
    }

    final hazards = mech.contains(Mechanic.traps) ||
        mech.contains(Mechanic.ghost) ||
        mech.contains(Mechanic.timer);
    final shields = <Cell>[];
    if (hazards) {
      for (final f in isBoss || zone >= 3 ? const [0.38, 0.7] : const [0.52]) {
        final i = placer.take(f);
        if (i != null) shields.add(route[i]);
      }
    }

    final gems = <Cell>[];
    if (route.length >= 8) {
      final count = (route.length ~/ 10).clamp(2, 6);
      for (var g = 0; g < count; g++) {
        final i = placer.take((g + 0.6) / (count + 0.4));
        if (i != null) gems.add(route[i]);
      }
    }

    int? timeLimit;
    if (mech.contains(Mechanic.timer)) {
      final perCell = switch (zone) {
        <= 1 => 2.4,
        <= 3 => 2.1,
        <= 6 => 1.9,
        _ => 1.75,
      };
      final raw = board.totalCells * perCell * (isBoss ? 0.9 : 1.0);
      timeLimit = math.max(25, raw.round());
    }

    int? moveLimit;
    if (mech.contains(Mechanic.moveLimit)) {
      final slack = math.max(4, board.totalCells ~/ 8) + (isBoss ? 2 : 0);
      moveLimit = board.totalCells - 1 + slack;
    }

    final ghostStep = switch (zone) {
          <= 1 => 1.7,
          <= 4 => 1.45,
          _ => 1.25,
        } *
        (isBoss ? 0.8 : 1.0);
    final trapPeriod = switch (zone) {
      <= 1 => 2.6,
      <= 4 => 2.2,
      _ => 1.9,
    };

    final goal = isBoss
        ? LevelGoal.boss
        : mech.contains(Mechanic.keys)
            ? LevelGoal.keys
            : mech.contains(Mechanic.crystals)
                ? LevelGoal.crystals
                : (mech.contains(Mechanic.traps) && level % 10 == 4)
                    ? LevelGoal.cleanRun
                    : LevelGoal.fill;

    Mechanic? newMechanic;
    if (mode == GameMode.campaign) {
      for (final entry in introLevels.entries) {
        if (entry.value == level && mech.contains(entry.key)) {
          newMechanic = entry.key;
        }
      }
    }

    return LevelSetup(
      maze: board,
      solution: route,
      mode: mode,
      level: level,
      goal: goal,
      mechanics: mech,
      newMechanic: newMechanic,
      isBoss: isBoss,
      keys: keys,
      gates: gates,
      crystals: crystals,
      bombs: bombs,
      rubble: rubble,
      traps: traps,
      gems: gems,
      shields: shields,
      timeBonus: timeBonus,
      portals: portals,
      oneWay: oneWay,
      timeLimit: timeLimit,
      moveLimit: moveLimit,
      ghostStep: ghostStep,
      trapPeriod: trapPeriod,
      startShields: hazards ? 1 : 0,
      freeHints: 3,
      freezeCards: mech.contains(Mechanic.timer) || mech.contains(Mechanic.ghost)
          ? 1
          : 0,
      cleanseCards: mech.contains(Mechanic.traps) ? 1 : 0,
    );
  }

  static _PortalPlan? _planPortal(List<Cell> s) {
    final n = s.length;
    if (n < 16) return null;
    for (final f in const [0.5, 0.42, 0.58, 0.36, 0.64, 0.3]) {
      final k = (n * f).round();
      if (k < 3 || k + 1 > n - 4) continue;
      final a = s[k];
      final b = s[n - 1];
      if (a.distanceTo(b) < 3) continue;
      final route = [...s.sublist(0, k + 1), ...s.sublist(k + 1).reversed];
      if (route.last.isAdjacentTo(route.first)) continue;
      return _PortalPlan(route, a, b);
    }
    return null;
  }
}

class _PortalPlan {
  final List<Cell> route;
  final Cell a;
  final Cell b;
  const _PortalPlan(this.route, this.a, this.b);
}

/// Hands out free indices along the route, never the start or the exit.
class _Placer {
  final List<Cell> route;
  final Set<int> _used = {};

  _Placer(this.route);

  void reserve(int index) {
    if (index >= 0 && index < route.length) _used.add(index);
  }

  bool reserveExact(int index) {
    if (index <= 0 || index >= route.length - 1 || _used.contains(index)) {
      return false;
    }
    _used.add(index);
    return true;
  }

  int? take(double fraction, {int? maxIndex}) {
    if (route.length < 4) return null;
    final hi = math.min(maxIndex ?? route.length - 2, route.length - 2);
    final target = (fraction * (route.length - 1)).round().clamp(1, hi);
    for (var delta = 0; delta < route.length; delta++) {
      for (final i in [target + delta, target - delta]) {
        if (i < 1 || i > hi || _used.contains(i)) continue;
        _used.add(i);
        return i;
      }
    }
    return null;
  }
}
