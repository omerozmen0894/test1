// lib/features/game/maze_painter.dart
//
// Draws the board: dark glass tiles that light up as the line passes, the
// line itself as a glowing beam with energy pulses, a light orb at its head,
// the goal beacon and every level item.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/models/maze_model.dart';
import '../../core/models/theme_model.dart';
import '../../core/ui/game_theme.dart';

/// One short-lived particle; positions are in tile units.
class BoardParticle {
  double x;
  double y;
  double vx;
  double vy;
  final Color color;
  final double size;
  final double born;
  final double life;
  final bool star;

  BoardParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.color,
    required this.size,
    required this.born,
    required this.life,
    this.star = false,
  });
}

class MazePainter extends CustomPainter {
  final GameState gameState;
  final MazeTheme theme;
  final bool isDark;
  final double pulse;
  final Set<Cell> bonusCells;
  final Cell? enemy;
  final Set<Cell> unstableCells;
  final Set<Cell> rubbleCells;
  final Set<Cell> trapCells;
  final Set<Cell> timeBonusCells;
  final Cell? blastCell;
  final Set<Cell> blastWaveCells;
  final Set<Cell> keyCells;
  final Set<Cell> gateCells;
  final bool gatesLocked;
  final Map<Cell, Cell> portalPairs;
  final Map<Cell, Direction> oneWayCells;

  final double time;
  final Set<Cell> gemCells;
  final List<Cell> crystals;
  final int crystalsCollected;
  final Map<Cell, double> trapLevels;
  final Set<Cell> disabledTraps;
  final List<Cell> hintCells;
  final bool ghostStunned;
  final bool frozen;
  final Cell? headFrom;
  final double headProgress;
  final double blastProgress;
  final List<BoardParticle> particles;
  final bool celebrate;

  /// Draw the light orb at the head of the line.
  final bool showFace;

  /// When each tile of the line was lit (same clock as [time]).
  final Map<Cell, double> litAt;

  /// 0..1 while the board assembles at the start of a level.
  final double introProgress;

  /// Seconds since the level was won, or a negative value.
  final double celebrateTime;

  /// Tiles that can no longer be reached from the head.
  final Set<Cell> strandedCells;

  /// A tile that just refused a move, and how far its flash has faded (0..1).
  final Cell? flashCell;
  final double flashProgress;

  MazePainter({
    required this.gameState,
    required this.theme,
    this.isDark = true,
    this.pulse = 0,
    this.bonusCells = const {},
    this.enemy,
    this.unstableCells = const {},
    this.rubbleCells = const {},
    this.trapCells = const {},
    this.timeBonusCells = const {},
    this.blastCell,
    this.blastWaveCells = const {},
    this.keyCells = const {},
    this.gateCells = const {},
    this.gatesLocked = false,
    this.portalPairs = const {},
    this.oneWayCells = const {},
    this.time = 0,
    this.gemCells = const {},
    this.crystals = const [],
    this.crystalsCollected = 0,
    this.trapLevels = const {},
    this.disabledTraps = const {},
    this.hintCells = const [],
    this.ghostStunned = false,
    this.frozen = false,
    this.headFrom,
    this.headProgress = 1,
    this.blastProgress = 1,
    this.particles = const [],
    this.celebrate = false,
    this.showFace = true,
    this.litAt = const {},
    this.introProgress = 1,
    this.celebrateTime = -1,
    this.strandedCells = const {},
    this.flashCell,
    this.flashProgress = 1,
    super.repaint,
  });

  MazeConfig get maze => gameState.maze;
  Color get _light => theme.pathColor;
  Color get _light2 => theme.primary;
  Color get _goal => theme.cellEnd;

  static const _ease = Curves.easeOutCubic;

  @override
  void paint(Canvas canvas, Size size) {
    final n = maze.size;
    final s = size.width / n;
    final path = gameState.path;
    final indexOf = <Cell, int>{
      for (var i = 0; i < path.length; i++) path[i]: i,
    };
    final wave = math.sin(time * math.pi * 2 * 0.8) * 0.5 + 0.5;
    final intro = introProgress.clamp(0.0, 1.0);
    final content = ((intro - 0.55) / 0.45).clamp(0.0, 1.0);

    _paintPlate(canvas, size, s);

    // Tiles, rippling in from the start tile while the level opens.
    final maxDist = (2 * (n - 1)).clamp(1, 99);
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final cell = Cell(r, c);
        var appear = 1.0;
        if (intro < 1) {
          final d = ((cell.row - maze.start.row).abs() +
                  (cell.col - maze.start.col).abs()) /
              maxDist;
          appear = ((intro - d * 0.5) / 0.5).clamp(0.0, 1.0);
          if (appear <= 0) continue;
        }
        final rect = _rectOf(cell, s);
        if (maze.isWall(cell)) {
          _paintVoid(canvas, rect, s, appear);
        } else {
          _paintTile(canvas, rect, s, cell, indexOf[cell], path.length, appear);
        }
      }
    }

    if (content <= 0) return;
    final layered = content < 1;
    if (layered) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Colors.white.withValues(alpha: content),
      );
    }

    for (final cell in strandedCells) {
      _paintStranded(canvas, _rectOf(cell, s), s, wave);
    }
    for (final cell in trapCells) {
      _paintTrap(canvas, _rectOf(cell, s), s, cell, indexOf.containsKey(cell));
    }
    for (final entry in oneWayCells.entries) {
      _paintOneWay(canvas, _rectOf(entry.key, s), s, entry.value,
          indexOf.containsKey(entry.key));
    }
    final portalDrawn = <Cell>{};
    for (final entry in portalPairs.entries) {
      if (portalDrawn.contains(entry.key)) continue;
      portalDrawn
        ..add(entry.key)
        ..add(entry.value);
      _paintPortal(canvas, _rectOf(entry.key, s), s, 0);
      _paintPortal(canvas, _rectOf(entry.value, s), s, 1);
    }
    _paintStartPad(canvas, _rectOf(maze.start, s), s);

    for (var i = 0; i < hintCells.length; i++) {
      _paintHint(canvas, _rectOf(hintCells[i], s), s, i, wave);
    }

    final beam = _paintLine(canvas, s, path);

    if (!indexOf.containsKey(maze.end)) {
      _paintGoal(canvas, _rectOf(maze.end, s), s, wave);
    }
    for (final cell in gateCells) {
      _paintGate(canvas, _rectOf(cell, s), s, indexOf.containsKey(cell));
    }
    for (final cell in rubbleCells) {
      _paintRubble(canvas, _rectOf(cell, s), s, cell);
    }
    for (final cell in gemCells) {
      if (indexOf.containsKey(cell)) continue;
      _paintGem(canvas, _rectOf(cell, s), s, cell);
    }
    for (final cell in keyCells) {
      if (indexOf.containsKey(cell)) continue;
      _paintKey(canvas, _rectOf(cell, s), s, cell);
    }
    for (var i = 0; i < crystals.length; i++) {
      final cell = crystals[i];
      if (indexOf.containsKey(cell)) continue;
      _paintCrystal(canvas, _rectOf(cell, s), s, i, i == crystalsCollected, wave);
    }
    for (final cell in unstableCells) {
      if (indexOf.containsKey(cell)) continue;
      _paintBomb(canvas, _rectOf(cell, s), s);
    }
    for (final cell in bonusCells) {
      if (indexOf.containsKey(cell)) continue;
      _paintShield(canvas, _rectOf(cell, s), s, cell);
    }
    for (final cell in timeBonusCells) {
      if (indexOf.containsKey(cell)) continue;
      _paintClock(canvas, _rectOf(cell, s), s, cell);
    }

    if (beam != null && celebrateTime >= 0) _paintSweep(canvas, s, beam);
    if (showFace && path.isNotEmpty) _paintHead(canvas, s, path);

    final ghost = enemy;
    if (ghost != null) _paintSentinel(canvas, s, ghost, path.last);

    if (flashCell != null && flashProgress < 1) {
      _paintFlash(canvas, _rectOf(flashCell!, s), s, flashProgress);
    }
    if (blastCell != null && blastProgress < 1) {
      _paintBlast(canvas, _rectOf(blastCell!, s), s, blastProgress);
    }
    for (final cell in blastWaveCells) {
      final rect = _rectOf(cell, s).deflate(s * 0.08);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(s * 0.2)),
        Paint()..color = GameColors.orange.withValues(alpha: 0.3),
      );
    }

    if (frozen) _paintFrost(canvas, size, s);
    _paintParticles(canvas, s);

    if (layered) canvas.restore();
  }

  Rect _rectOf(Cell c, double s) => Rect.fromLTWH(c.col * s, c.row * s, s, s);
  Offset _centerOf(Cell c, double s) =>
      Offset((c.col + 0.5) * s, (c.row + 0.5) * s);

  RRect _tileShape(Rect rect, double s, [double scale = 1]) {
    final inset = s * 0.055;
    var face = rect.deflate(inset);
    if (scale != 1) {
      face = Rect.fromCenter(
        center: face.center,
        width: face.width * scale,
        height: face.height * scale,
      );
    }
    return RRect.fromRectAndRadius(face, Radius.circular(s * 0.2 * scale));
  }

  // ------------------------------------------------------------------ board
  void _paintPlate(Canvas canvas, Size size, double s) {
    final rect = Offset.zero & size;
    final radius = Radius.circular(math.max(12, s * 0.34));
    final rr = RRect.fromRectAndRadius(rect, radius);
    final base = theme.background;
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [GameColors.lightOf(base, 0.03), base],
        ).createShader(rect),
    );
    // A faint wash of the line colour from the top.
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -1.1),
          radius: 1.3,
          colors: [_light.withValues(alpha: 0.08), _light.withValues(alpha: 0)],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.08),
    );
  }

  void _paintVoid(Canvas canvas, Rect rect, double s, double appear) {
    final hole = _tileShape(rect, s);
    canvas.drawRRect(
      hole,
      Paint()..color = theme.cellWall.withValues(alpha: 0.75 * appear),
    );
    canvas.save();
    canvas.clipRRect(hole);
    final hatch = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, s * 0.022)
      ..color = Colors.white.withValues(alpha: 0.035 * appear);
    final step = s * 0.2;
    for (var d = -rect.height; d < rect.width; d += step) {
      canvas.drawLine(Offset(rect.left + d, rect.bottom),
          Offset(rect.left + d + rect.height, rect.top), hatch);
    }
    canvas.restore();
  }

  void _paintTile(Canvas canvas, Rect rect, double s, Cell cell, int? index,
      int pathLength, double appear) {
    final lit = index != null;
    var flash = 0.0;
    if (lit) {
      final at = litAt[cell];
      if (at != null) flash = (1 - (time - at) / 0.5).clamp(0.0, 1.0);
      if (celebrateTime >= 0) {
        final reach = pathLength <= 1 ? 0.0 : index / (pathLength - 1);
        final age = celebrateTime - reach * 0.75;
        if (age >= 0) flash = math.max(flash, (1 - age / 0.55).clamp(0.0, 1.0));
      }
    }
    final scale = appear < 1
        ? 0.72 + 0.28 * Curves.easeOutBack.transform(appear)
        : 1 + flash * 0.035;
    final shape = _tileShape(rect, s, scale);
    final face = shape.outerRect;
    final tile = theme.cellEmpty;

    if (!lit) {
      final checker = (cell.row + cell.col).isOdd ? 0.012 : 0.0;
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              GameColors.lightOf(tile, 0.03 + checker).withValues(alpha: appear),
              GameColors.lightOf(tile, checker).withValues(alpha: appear),
            ],
          ).createShader(face),
      );
      canvas.drawRRect(
        shape.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: 0.07 * appear),
      );
      return;
    }

    // A tile carrying the line: tinted glass lit from inside.
    final base = Color.alphaBlend(_light.withValues(alpha: 0.16 + flash * 0.12), tile);
    canvas.drawRRect(shape, Paint()..color = base.withValues(alpha: appear));
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
      face,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _light.withValues(alpha: (0.26 + flash * 0.4) * appear),
            _light.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: face.center, radius: s * 0.62)),
    );
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Color.lerp(_light, Colors.white, flash * 0.6)!
            .withValues(alpha: (0.32 + flash * 0.5) * appear),
    );
  }

  void _paintStranded(Canvas canvas, Rect rect, double s, double wave) {
    final shape = _tileShape(rect, s);
    canvas.drawRRect(
      shape,
      Paint()..color = GameColors.red.withValues(alpha: 0.06 + 0.06 * wave),
    );
    canvas.drawRRect(
      shape.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, s * 0.03)
        ..color = GameColors.red.withValues(alpha: 0.35 + 0.35 * wave),
    );
  }

  // ------------------------------------------------------------------- line
  Path _smooth(List<Offset> pts, Set<int> breaks, double radius) {
    final p = Path();
    for (var i = 0; i < pts.length; i++) {
      final cur = pts[i];
      if (i == 0 || breaks.contains(i)) {
        p.moveTo(cur.dx, cur.dy);
        continue;
      }
      if (i == pts.length - 1 || breaks.contains(i + 1)) {
        p.lineTo(cur.dx, cur.dy);
        continue;
      }
      final d1 = cur - pts[i - 1];
      final d2 = pts[i + 1] - cur;
      final l1 = d1.distance;
      final l2 = d2.distance;
      if (l1 < 0.01 || l2 < 0.01) {
        p.lineTo(cur.dx, cur.dy);
        continue;
      }
      final u1 = d1 / l1;
      final u2 = d2 / l2;
      if ((u1.dx * u2.dy - u1.dy * u2.dx).abs() < 0.01) {
        p.lineTo(cur.dx, cur.dy);
        continue;
      }
      final r = math.min(radius, math.min(l1, l2) * 0.5);
      final a = cur - u1 * r;
      final b = cur + u2 * r;
      p.lineTo(a.dx, a.dy);
      p.quadraticBezierTo(cur.dx, cur.dy, b.dx, b.dy);
    }
    return p;
  }

  Offset _headPoint(List<Cell> path, double s) {
    final head = path.last;
    var p = _centerOf(head, s);
    final from = headFrom;
    if (from != null && headProgress < 1 && from.isAdjacentTo(head)) {
      p = Offset.lerp(_centerOf(from, s), p, _ease.transform(headProgress))!;
    }
    return p;
  }

  /// Returns the beam path so later effects can travel along it.
  Path? _paintLine(Canvas canvas, double s, List<Cell> path) {
    if (path.length < 2) return null;
    final points = <Offset>[];
    final breaks = <int>{};
    for (var i = 0; i < path.length; i++) {
      points.add(i == path.length - 1 ? _headPoint(path, s) : _centerOf(path[i], s));
      if (i > 0 && !path[i - 1].isAdjacentTo(path[i])) breaks.add(i);
    }
    final beam = _smooth(points, breaks, s * 0.34);
    final start = points.first;
    final end = points.last;
    final shader = ui.Gradient.linear(
      start,
      start == end ? end + const Offset(1, 1) : end,
      [_light, _light2],
    );

    canvas.drawPath(
      beam,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.62
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _light.withValues(alpha: 0.22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.2),
    );
    canvas.drawPath(
      beam,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = shader,
    );
    canvas.drawPath(
      beam,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.1
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.7),
    );

    // Energy pulses flowing from the start towards the head.
    final spacing = s * 2.6;
    final travel = (time * s * 3.4) % spacing;
    final glow = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.26
      ..color = _light2.withValues(alpha: 0.5);
    final core = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.08;
    for (final metric in beam.computeMetrics()) {
      final len = metric.length;
      for (var d = travel; d < len; d += spacing) {
        final tan = metric.getTangentForOffset(d);
        if (tan == null) continue;
        final fade = (math.min(d, len - d) / s).clamp(0.0, 1.0);
        if (fade <= 0.05) continue;
        final dir = tan.vector;
        final a = tan.position - dir * s * 0.22;
        final b = tan.position + dir * s * 0.22;
        glow.color = Colors.white.withValues(alpha: 0.18 * fade);
        canvas.drawLine(a, b, glow);
        core.color = Colors.white.withValues(alpha: 0.85 * fade);
        canvas.drawLine(a, b, core);
      }
    }

    // Arc of light between portal twins.
    for (final i in breaks) {
      final a = points[i - 1];
      final b = points[i];
      final dots = ((a - b).distance / (s * 0.28)).floor();
      for (var d = 1; d < dots; d++) {
        final t = d / dots;
        final arc = math.sin(t * math.pi) * s * 0.6;
        final p = Offset.lerp(a, b, t)! - Offset(0, arc);
        final shimmer = 0.5 + 0.5 * math.sin(time * 8 - d * 0.8);
        canvas.drawCircle(p, s * (0.04 + 0.02 * shimmer),
            Paint()..color = Color.lerp(_light, Colors.white, shimmer)!);
      }
    }
    return beam;
  }

  void _paintSweep(Canvas canvas, double s, Path beam) {
    final metrics = beam.computeMetrics().toList();
    final total = metrics.fold<double>(0, (sum, m) => sum + m.length);
    if (total <= 0) return;
    final t = celebrateTime / 0.75;
    if (t > 1.25) return;
    var remaining = t.clamp(0.0, 1.0) * total;
    for (final m in metrics) {
      if (remaining > m.length) {
        remaining -= m.length;
        continue;
      }
      final tan = m.getTangentForOffset(remaining);
      if (tan == null) return;
      final fade = t <= 1 ? 1.0 : (1 - (t - 1) / 0.25).clamp(0.0, 1.0);
      final c = tan.position;
      canvas.drawCircle(
        c,
        s * 0.9,
        Paint()
          ..shader = RadialGradient(colors: [
            Colors.white.withValues(alpha: 0.7 * fade),
            _light.withValues(alpha: 0.35 * fade),
            _light.withValues(alpha: 0),
          ], stops: const [0, 0.35, 1])
              .createShader(Rect.fromCircle(center: c, radius: s * 0.9)),
      );
      return;
    }
  }

  void _paintStartPad(Canvas canvas, Rect rect, double s) {
    final c = rect.center;
    canvas.drawCircle(
      c,
      s * 0.27,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.03)
        ..color = _light.withValues(alpha: 0.55),
    );
    canvas.drawCircle(c, s * 0.08, Paint()..color = _light.withValues(alpha: 0.8));
  }

  void _paintHead(Canvas canvas, double s, List<Cell> path) {
    final center = _headPoint(path, s);
    final breathe = 1 + math.sin(time * math.pi * 2 * 0.9) * 0.04;
    final move = headProgress < 1 ? math.sin(headProgress * math.pi) * 0.08 : 0.0;
    final won = celebrateTime >= 0;
    final burst = won ? (celebrateTime / 0.9).clamp(0.0, 1.0) : 0.0;

    final halo = s * (0.62 + move) * breathe * (1 + burst * 0.8);
    canvas.drawCircle(
      center,
      halo,
      Paint()
        ..shader = RadialGradient(colors: [
          _light.withValues(alpha: 0.5 * (1 - burst * 0.6)),
          _light.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: center, radius: halo)),
    );
    final r = s * 0.2 * breathe;
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white, GameColors.lightOf(_light, 0.18), _light],
          stops: const [0, 0.5, 1],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
    // Orbiting ring segments.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, s * 0.03)
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.7 * (1 - burst));
    final rr = s * (0.31 + burst * 0.3);
    final spin = time * 2.4;
    for (var i = 0; i < 2; i++) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: rr),
          spin + i * math.pi, math.pi * 0.55, false, ring);
    }
  }

  // ------------------------------------------------------------------ items
  void _halo(Canvas canvas, Offset c, double radius, Color color, double alpha) {
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: radius)),
    );
  }

  void _paintGoal(Canvas canvas, Rect rect, double s, double wave) {
    final c = rect.center;
    final locked = gatesLocked && keyCells.isNotEmpty;
    final color = locked ? GameColors.textMuted : _goal;
    _halo(canvas, c, s * (0.58 + wave * 0.06), color, locked ? 0.18 : 0.42);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.2, s * 0.045)
      ..color = color;
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: s * 0.3),
          time * 1.1 + i * math.pi * 2 / 3, math.pi * 0.42, false, ring);
    }
    ring
      ..strokeWidth = math.max(0.8, s * 0.02)
      ..color = color.withValues(alpha: 0.55);
    canvas.drawCircle(c, s * 0.2, ring);
    if (locked) {
      _paintLock(canvas, c, s * 0.15, GameColors.textSoft);
      return;
    }
    _sparkle(canvas, c, s * (0.15 + wave * 0.02), Colors.white, time * 0.7);
  }

  void _sparkle(Canvas canvas, Offset c, double r, Color color, double rotation) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = rotation + i * math.pi / 4;
      final len = i.isEven ? r : r * 0.32;
      final p = c + Offset(math.cos(a), math.sin(a)) * len;
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _paintLock(Canvas canvas, Offset c, double r, Color color) {
    final body = Rect.fromCenter(
        center: c + Offset(0, r * 0.35), width: r * 1.5, height: r * 1.15);
    canvas.drawArc(
      Rect.fromCenter(center: c + Offset(0, -r * 0.2), width: r * 0.95, height: r * 1.1),
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.22
        ..color = color,
    );
    canvas.drawRRect(
        RRect.fromRectAndRadius(body, Radius.circular(r * 0.25)), Paint()..color = color);
    canvas.drawCircle(body.center, r * 0.14, Paint()..color = theme.cellEmpty);
  }

  void _paintGate(Canvas canvas, Rect rect, double s, bool painted) {
    if (painted) return;
    final shape = _tileShape(rect, s).deflate(s * 0.04);
    final open = !gatesLocked;
    final color = open ? GameColors.mint : GameColors.yellow;
    if (open) {
      canvas.drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, s * 0.025)
          ..color = color.withValues(alpha: 0.4),
      );
      return;
    }
    canvas.drawRRect(shape, Paint()..color = color.withValues(alpha: 0.08));
    final bar = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.05
      ..color = color.withValues(alpha: 0.85);
    final glow = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.14
      ..color = color.withValues(alpha: 0.18);
    final face = shape.outerRect;
    for (var i = 0; i < 3; i++) {
      final x = face.left + face.width * (0.25 + i * 0.25);
      final a = Offset(x, face.top + s * 0.1);
      final b = Offset(x, face.bottom - s * 0.1);
      canvas.drawLine(a, b, glow);
      canvas.drawLine(a, b, bar);
    }
    canvas.drawCircle(face.center, s * 0.17, Paint()..color = theme.background);
    _paintLock(canvas, face.center, s * 0.11, color);
  }

  double _bob(Cell c, [double amount = 0.03]) =>
      math.sin(time * 2.6 + c.row * 0.9 + c.col * 1.3) * amount;

  void _paintGem(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center + Offset(0, _bob(cell) * s);
    final r = s * 0.2;
    _halo(canvas, c, s * 0.5, GameColors.pink, 0.32);
    final top = c.dy - r * 0.72;
    final girdle = c.dy - r * 0.18;
    final gem = Path()
      ..moveTo(c.dx - r * 0.55, top)
      ..lineTo(c.dx + r * 0.55, top)
      ..lineTo(c.dx + r, girdle)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, girdle)
      ..close();
    canvas.drawPath(
      gem,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF9AD5), Color(0xFFFF4D9D), Color(0xFF8E5BFF)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    final facet = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, s * 0.016)
      ..color = Colors.white.withValues(alpha: 0.55);
    canvas.drawLine(Offset(c.dx - r, girdle), Offset(c.dx + r, girdle), facet);
    canvas.drawLine(Offset(c.dx - r * 0.25, girdle), Offset(c.dx, c.dy + r), facet);
    canvas.drawLine(Offset(c.dx + r * 0.25, girdle), Offset(c.dx, c.dy + r), facet);
    final glint = (math.sin(time * 2.2 + cell.col * 1.7) * 0.5 + 0.5);
    if (glint > 0.75) {
      _sparkle(canvas, c + Offset(-r * 0.45, top - c.dy + r * 0.1),
          s * 0.08 * ((glint - 0.75) * 4), Colors.white, 0);
    }
  }

  void _paintKey(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center + Offset(0, _bob(cell, 0.035) * s);
    _halo(canvas, c, s * 0.5, GameColors.yellow, 0.3);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.7 + math.sin(time * 1.8) * 0.08);
    final gold = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFFE7A3), Color(0xFFFFB524)],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: s * 0.3));
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.06
      ..shader = gold.shader;
    canvas.drawCircle(Offset(-s * 0.13, 0), s * 0.1, ringPaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(-s * 0.04, -s * 0.03, s * 0.32, s * 0.06),
          Radius.circular(s * 0.03)),
      gold,
    );
    canvas.drawRect(Rect.fromLTWH(s * 0.17, 0, s * 0.05, s * 0.09), gold);
    canvas.drawRect(Rect.fromLTWH(s * 0.08, 0, s * 0.05, s * 0.065), gold);
    canvas.restore();
  }

  void _paintCrystal(Canvas canvas, Rect rect, double s, int index, bool next,
      double wave) {
    final c = rect.center + Offset(0, next ? -wave * s * 0.03 : 0);
    final r = s * (next ? 0.25 : 0.21);
    if (next) _halo(canvas, c, s * 0.6, GameColors.cyan, 0.3 + wave * 0.2);
    final shape = Path();
    for (var i = 0; i < 6; i++) {
      final a = -math.pi / 2 + i * math.pi / 3;
      final p = c + Offset(math.cos(a) * r * 0.86, math.sin(a) * r);
      if (i == 0) {
        shape.moveTo(p.dx, p.dy);
      } else {
        shape.lineTo(p.dx, p.dy);
      }
    }
    shape.close();
    final color = next ? GameColors.cyan : GameColors.sky;
    canvas.drawPath(
      shape,
      Paint()..color = color.withValues(alpha: next ? 0.32 : 0.14),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.03)
        ..strokeJoin = StrokeJoin.round
        ..color = color.withValues(alpha: next ? 1 : 0.5),
    );
    _drawText(canvas, '${index + 1}', c, s * 0.24,
        next ? Colors.white : GameColors.textSoft);
  }

  void _paintBomb(Canvas canvas, Rect rect, double s) {
    final c = rect.center;
    final r = s * 0.2;
    final blink = (math.sin(time * 7) * 0.5 + 0.5);
    _halo(canvas, c, s * 0.55, GameColors.red, 0.12 + blink * 0.18);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.4),
          colors: [Color(0xFF3B4562), Color(0xFF10141F)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    final spike = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.045
      ..color = const Color(0xFF2A3147);
    for (var i = 0; i < 4; i++) {
      final a = math.pi / 4 + i * math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * r * 0.9, c + dir * r * 1.32, spike);
    }
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, s * 0.015)
        ..color = Colors.white.withValues(alpha: 0.2),
    );
    final led = c + Offset(0, -r * 0.15);
    _halo(canvas, led, s * 0.14, GameColors.red, 0.4 + blink * 0.5);
    canvas.drawCircle(led, s * 0.045,
        Paint()..color = Color.lerp(GameColors.red, Colors.white, blink * 0.5)!);
  }

  void _paintRubble(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center;
    const rocks = [
      (Offset(-0.15, 0.07), 0.17, 0.3),
      (Offset(0.14, 0.09), 0.15, 1.4),
      (Offset(0.0, -0.11), 0.16, 2.2),
    ];
    for (final (o, r, rot) in rocks) {
      final p = c + Offset(o.dx * s, o.dy * s);
      final shape = Path();
      for (var i = 0; i < 5; i++) {
        final a = rot + i * math.pi * 2 / 5;
        final rr = r * s * (0.8 + ((i * 37 + cell.col * 11) % 5) * 0.06);
        final q = p + Offset(math.cos(a) * rr, math.sin(a) * rr);
        if (i == 0) {
          shape.moveTo(q.dx, q.dy);
        } else {
          shape.lineTo(q.dx, q.dy);
        }
      }
      shape.close();
      canvas.drawPath(
        shape,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF4A5674), Color(0xFF232A3D)],
          ).createShader(Rect.fromCircle(center: p, radius: r * s)),
      );
      canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.7, s * 0.014)
          ..color = Colors.white.withValues(alpha: 0.16),
      );
    }
  }

  void _paintTrap(Canvas canvas, Rect rect, double s, Cell cell, bool painted) {
    final disabled = disabledTraps.contains(cell);
    final level = disabled ? 0.0 : (trapLevels[cell] ?? 0.0);
    final plate = _tileShape(rect, s).deflate(s * 0.08);
    final armed = level > 0.5;
    final color = disabled ? GameColors.mint : (armed ? GameColors.red : GameColors.textMuted);
    if (armed && !painted) {
      _halo(canvas, plate.center, s * 0.55, GameColors.red, 0.25 * level);
    }
    canvas.drawRRect(
      plate,
      Paint()..color = color.withValues(alpha: painted ? 0.1 : 0.14),
    );
    canvas.drawRRect(
      plate,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.02)
        ..color = color.withValues(alpha: painted ? 0.3 : 0.6),
    );
    final face = plate.outerRect;
    for (var i = 0; i < 2; i++) {
      for (var j = 0; j < 2; j++) {
        final base = Offset(face.left + face.width * (0.3 + i * 0.4),
            face.top + face.height * (0.32 + j * 0.4));
        if (level <= 0.02) {
          canvas.drawCircle(base, s * 0.03, Paint()..color = Colors.black.withValues(alpha: 0.5));
          continue;
        }
        final h = s * 0.18 * level;
        final spike = Path()
          ..moveTo(base.dx - s * 0.055, base.dy + s * 0.04)
          ..lineTo(base.dx, base.dy + s * 0.04 - h)
          ..lineTo(base.dx + s * 0.055, base.dy + s * 0.04)
          ..close();
        canvas.drawPath(
          spike,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, color],
            ).createShader(spike.getBounds()),
        );
      }
    }
  }

  void _paintShield(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center + Offset(0, _bob(cell) * s);
    final w = s * 0.4;
    _halo(canvas, c, s * 0.5, GameColors.cyan, 0.28);
    final shield = Path()
      ..moveTo(c.dx, c.dy - w * 0.55)
      ..lineTo(c.dx + w * 0.48, c.dy - w * 0.36)
      ..quadraticBezierTo(c.dx + w * 0.46, c.dy + w * 0.3, c.dx, c.dy + w * 0.6)
      ..quadraticBezierTo(c.dx - w * 0.46, c.dy + w * 0.3, c.dx - w * 0.48, c.dy - w * 0.36)
      ..close();
    canvas.drawPath(shield, Paint()..color = GameColors.cyan.withValues(alpha: 0.22));
    canvas.drawPath(
      shield,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.035)
        ..strokeJoin = StrokeJoin.round
        ..color = GameColors.cyan,
    );
    canvas.drawLine(
      Offset(c.dx, c.dy - w * 0.3),
      Offset(c.dx, c.dy + w * 0.35),
      Paint()
        ..strokeWidth = math.max(1, s * 0.025)
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.8),
    );
  }

  void _paintClock(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center + Offset(0, _bob(cell) * s);
    final r = s * 0.19;
    _halo(canvas, c, s * 0.5, GameColors.mint, 0.28);
    canvas.drawCircle(c, r, Paint()..color = GameColors.mint.withValues(alpha: 0.16));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.035)
        ..color = GameColors.mint,
    );
    final hand = Paint()
      ..strokeWidth = math.max(1, s * 0.03)
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    final a = time * 2.4;
    canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * r * 0.7, hand);
    canvas.drawLine(c, c + Offset(0, -r * 0.5), hand);
  }

  void _paintPortal(Canvas canvas, Rect rect, double s, int twin) {
    final c = rect.center;
    final color = twin == 0 ? GameColors.purple : GameColors.pink;
    _halo(canvas, c, s * 0.55, color, 0.3);
    canvas.drawCircle(c, s * 0.26, Paint()..color = const Color(0xFF07040F));
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final r = s * (0.33 - i * 0.08);
      arc
        ..strokeWidth = math.max(1, s * (0.05 - i * 0.01))
        ..color = Color.lerp(color, Colors.white, i * 0.25)!.withValues(alpha: 0.9 - i * 0.2);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        time * (2.2 + i * 0.8) * (twin == 0 ? 1 : -1) + i * 1.3,
        math.pi * 1.25,
        false,
        arc,
      );
    }
    canvas.drawCircle(c, s * 0.05, Paint()..color = Colors.white);
  }

  void _paintOneWay(
      Canvas canvas, Rect rect, double s, Direction dir, bool painted) {
    final c = rect.center;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(switch (dir) {
      Direction.right => 0,
      Direction.down => math.pi / 2,
      Direction.left => math.pi,
      Direction.up => -math.pi / 2,
    });
    final slide = (time * 1.4) % 1.0;
    for (var i = 0; i < 2; i++) {
      final x = -s * 0.15 + i * s * 0.18 + slide * s * 0.08;
      final fade = i == 0 ? 1 - slide * 0.6 : 0.4 + slide * 0.6;
      final chevron = Path()
        ..moveTo(x - s * 0.07, -s * 0.13)
        ..lineTo(x + s * 0.06, 0)
        ..lineTo(x - s * 0.07, s * 0.13);
      canvas.drawPath(
        chevron,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, s * 0.055)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = (painted ? Colors.white : GameColors.sky)
              .withValues(alpha: (painted ? 0.45 : 0.95) * fade),
      );
    }
    canvas.restore();
  }

  void _paintHint(Canvas canvas, Rect rect, double s, int index, double wave) {
    final c = rect.center;
    final r = s * (0.17 + wave * 0.02);
    _halo(canvas, c, s * 0.45, GameColors.yellow, 0.35);
    canvas.drawCircle(c, r, Paint()..color = GameColors.yellow.withValues(alpha: 0.18));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.03)
        ..color = GameColors.yellow,
    );
    _drawText(canvas, '${index + 1}', c, s * 0.22, Colors.white);
  }

  void _paintSentinel(Canvas canvas, double s, Cell cell, Cell head) {
    final c = _centerOf(cell, s) + Offset(0, math.sin(time * 3) * s * 0.035);
    final r = s * 0.24;
    final active = !ghostStunned;
    final tint = frozen ? GameColors.cyan : GameColors.red;
    if (active) _halo(canvas, c, s * 0.7, tint, 0.28);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFF2B3350), Color(0xFF0C0F1A)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r * 1.35,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.02)
        ..color = tint.withValues(alpha: active ? 0.5 : 0.2),
    );
    final dir = Offset((head.col - cell.col).toDouble(), (head.row - cell.row).toDouble());
    final look = dir.distance == 0 ? Offset.zero : dir / dir.distance;
    final eye = c + look * r * 0.25;
    if (!active) {
      final p = Paint()
        ..strokeWidth = math.max(1, s * 0.03)
        ..strokeCap = StrokeCap.round
        ..color = GameColors.textMuted;
      canvas.drawLine(eye + Offset(-r * 0.3, 0), eye + Offset(r * 0.3, 0), p);
      return;
    }
    final slit = RRect.fromRectAndRadius(
      Rect.fromCenter(center: eye, width: r * 0.95, height: r * 0.3),
      Radius.circular(r * 0.15),
    );
    _halo(canvas, eye, r * 0.9, tint, 0.6);
    canvas.drawRRect(slit, Paint()..color = Color.lerp(tint, Colors.white, 0.35)!);
  }

  void _paintFlash(Canvas canvas, Rect rect, double s, double t) {
    final shape = _tileShape(rect, s);
    canvas.drawRRect(
      shape,
      Paint()..color = GameColors.red.withValues(alpha: 0.32 * (1 - t)),
    );
    canvas.drawRRect(
      shape.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, s * 0.035)
        ..color = GameColors.red.withValues(alpha: 0.9 * (1 - t)),
    );
  }

  void _paintBlast(Canvas canvas, Rect rect, double s, double t) {
    final c = rect.center;
    final r = s * (0.3 + t * 1.5);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.16 * (1 - t)
        ..color = GameColors.orange.withValues(alpha: (1 - t) * 0.85),
    );
    _halo(canvas, c, s * 0.9 * (1 - t * 0.5), GameColors.yellow, (1 - t) * 0.7);
  }

  void _paintFrost(Canvas canvas, Size size, double s) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(math.max(12, s * 0.34)));
    canvas.drawRRect(rr, Paint()..color = GameColors.cyan.withValues(alpha: 0.07));
    canvas.drawRRect(
      rr.deflate(1.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = GameColors.cyan.withValues(alpha: 0.45),
    );
  }

  void _paintParticles(Canvas canvas, double s) {
    final glow = Paint();
    final core = Paint();
    for (final p in particles) {
      final age = time - p.born;
      if (age < 0 || age > p.life) continue;
      final t = age / p.life;
      final pos = Offset((p.x + p.vx * age) * s, (p.y + p.vy * age + 0.9 * age * age) * s);
      final size = p.size * s * (1 - t * 0.6);
      final alpha = (1 - t) * (1 - t);
      if (p.star) {
        _sparkle(canvas, pos, size * 1.1, p.color.withValues(alpha: alpha), age * 3);
        continue;
      }
      glow.color = p.color.withValues(alpha: alpha * 0.3);
      canvas.drawCircle(pos, size * 1.4, glow);
      core.color = Color.lerp(p.color, Colors.white, 0.5)!.withValues(alpha: alpha);
      canvas.drawCircle(pos, size * 0.45, core);
    }
  }

  // ---------------------------------------------------------------- helpers
  static void _drawText(
      Canvas canvas, String text, Offset center, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: GameFonts.display,
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: color,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant MazePainter old) => true;
}
