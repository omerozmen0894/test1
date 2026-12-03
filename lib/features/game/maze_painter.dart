// lib/features/game/maze_painter.dart
//
// Draws the board: raised candy tiles, the painted line as a glossy tube,
// a little character at its head and every level item.
import 'dart:math' as math;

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

  // Newer, optional inputs used by the game screen.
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
  final bool showFace;

  MazePainter({
    required this.gameState,
    required this.theme,
    this.isDark = false,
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
    super.repaint,
  });

  MazeConfig get maze => gameState.maze;

  bool get _darkBoard => theme.background.computeLuminance() < 0.2;

  @override
  void paint(Canvas canvas, Size size) {
    final n = maze.size;
    final s = size.width / n;
    final path = gameState.path;
    final painted = path.toSet();
    final wave = math.sin(time * math.pi * 2 * 0.9) * 0.5 + 0.5;

    _paintTray(canvas, size, s);

    // Tiles
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final cell = Cell(r, c);
        final rect = Rect.fromLTWH(c * s, r * s, s, s);
        if (maze.isWall(cell)) {
          _paintWall(canvas, rect, s, cell);
        } else {
          _paintTile(canvas, rect, s, painted.contains(cell), cell);
        }
      }
    }

    // Floor decorations under the line.
    for (final cell in trapCells) {
      _paintTrap(canvas, _rectOf(cell, s), s, cell, painted.contains(cell));
    }
    for (final entry in oneWayCells.entries) {
      _paintOneWay(canvas, _rectOf(entry.key, s), s, entry.value,
          painted.contains(entry.key));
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

    // Hint dots sit under the line so the line covers them when followed.
    for (var i = 0; i < hintCells.length; i++) {
      _paintHint(canvas, _rectOf(hintCells[i], s), s, i, wave);
    }

    _paintLine(canvas, s, path);

    // Items on top of the floor.
    if (!painted.contains(maze.end)) {
      _paintTarget(canvas, _rectOf(maze.end, s), s, wave);
    }
    for (final cell in gateCells) {
      _paintGate(canvas, _rectOf(cell, s), s, painted.contains(cell));
    }
    for (final cell in rubbleCells) {
      _paintRubble(canvas, _rectOf(cell, s), s, cell);
    }
    for (final cell in gemCells) {
      if (painted.contains(cell)) continue;
      _paintGem(canvas, _rectOf(cell, s), s, cell);
    }
    for (final cell in keyCells) {
      if (painted.contains(cell)) continue;
      _paintKey(canvas, _rectOf(cell, s), s, cell);
    }
    for (var i = 0; i < crystals.length; i++) {
      final cell = crystals[i];
      if (painted.contains(cell)) continue;
      _paintCrystal(canvas, _rectOf(cell, s), s, i, i == crystalsCollected,
          wave);
    }
    for (final cell in unstableCells) {
      if (painted.contains(cell)) continue;
      _paintBomb(canvas, _rectOf(cell, s), s);
    }
    for (final cell in bonusCells) {
      if (painted.contains(cell)) continue;
      _paintShield(canvas, _rectOf(cell, s), s, cell);
    }
    for (final cell in timeBonusCells) {
      if (painted.contains(cell)) continue;
      _paintClock(canvas, _rectOf(cell, s), s, cell);
    }

    if (showFace && path.isNotEmpty) _paintHead(canvas, s, path);

    final ghost = enemy;
    if (ghost != null) _paintGhost(canvas, s, ghost, path.last);

    if (blastCell != null && blastProgress < 1) {
      _paintBlast(canvas, _rectOf(blastCell!, s), s, blastProgress);
    }
    for (final cell in blastWaveCells) {
      final rect = _rectOf(cell, s).deflate(s * 0.08);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(s * 0.2)),
        Paint()..color = GameColors.orange.withValues(alpha: 0.35),
      );
    }

    if (frozen) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(s * 0.3)),
        Paint()..color = GameColors.cyan.withValues(alpha: 0.12),
      );
    }

    _paintParticles(canvas, s);
  }

  Rect _rectOf(Cell c, double s) => Rect.fromLTWH(c.col * s, c.row * s, s, s);
  Offset _centerOf(Cell c, double s) =>
      Offset((c.col + 0.5) * s, (c.row + 0.5) * s);

  // ------------------------------------------------------------------ board
  void _paintTray(Canvas canvas, Size size, double s) {
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.3));
    final base = theme.background;
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            GameColors.lightOf(base, 0.04),
            GameColors.edgeOf(base, _darkBoard ? 0.02 : 0.08),
          ],
        ).createShader(rect),
    );
  }

  Color get _tileColor => theme.cellEmpty;

  void _paintTile(Canvas canvas, Rect rect, double s, bool painted, Cell c) {
    final inset = s * 0.055;
    final face = Rect.fromLTRB(rect.left + inset, rect.top + inset,
        rect.right - inset, rect.bottom - inset - s * 0.06);
    final radius = Radius.circular(s * 0.2);
    final edge = GameColors.edgeOf(_tileColor, _darkBoard ? 0.06 : 0.16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(face.shift(Offset(0, s * 0.06)), radius),
      Paint()..color = edge,
    );
    var top = _tileColor;
    if (painted) {
      top = Color.lerp(_tileColor, theme.pathColor, _darkBoard ? 0.42 : 0.3)!;
    } else if ((c.row + c.col).isOdd) {
      top = Color.lerp(_tileColor, _darkBoard ? Colors.white : Colors.black,
          0.035)!;
    }
    canvas.drawRRect(RRect.fromRectAndRadius(face, radius),
        Paint()..color = top);
    // gloss
    final gloss = Rect.fromLTWH(
        face.left + s * 0.08, face.top + s * 0.05, face.width - s * 0.16,
        face.height * 0.28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(gloss, Radius.circular(s * 0.12)),
      Paint()
        ..color = Colors.white.withValues(alpha: _darkBoard ? 0.06 : 0.38),
    );
  }

  void _paintWall(Canvas canvas, Rect rect, double s, Cell c) {
    final inset = s * 0.07;
    final hole = rect.deflate(inset);
    final radius = Radius.circular(s * 0.2);
    final base = GameColors.edgeOf(theme.background, _darkBoard ? 0.0 : 0.22);
    canvas.drawRRect(RRect.fromRectAndRadius(hole, radius),
        Paint()..color = base.withValues(alpha: _darkBoard ? 0.9 : 0.55));
    // inner shadow at the top for depth
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(hole, radius));
    canvas.drawRect(
      Rect.fromLTWH(hole.left, hole.top, hole.width, s * 0.14),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );
    // tiny pebbles so walls read as solid ground
    final seed = c.row * 31 + c.col * 17;
    final pebble = Paint()
      ..color = Colors.black.withValues(alpha: _darkBoard ? 0.25 : 0.1);
    for (var i = 0; i < 3; i++) {
      final dx = ((seed * (i + 3)) % 7) / 7.0;
      final dy = ((seed * (i + 5)) % 5) / 5.0;
      canvas.drawCircle(
        Offset(hole.left + hole.width * (0.2 + dx * 0.6),
            hole.top + hole.height * (0.35 + dy * 0.45)),
        s * (0.05 + i * 0.015),
        pebble,
      );
    }
    canvas.restore();
  }

  // ------------------------------------------------------------------- line
  void _paintLine(Canvas canvas, double s, List<Cell> path) {
    if (path.isEmpty) return;
    final points = <Offset>[];
    final breaks = <int>{};
    for (var i = 0; i < path.length; i++) {
      var p = _centerOf(path[i], s);
      if (i == path.length - 1 && headFrom != null && headProgress < 1) {
        final from = _centerOf(headFrom!, s);
        if (headFrom!.isAdjacentTo(path[i])) {
          p = Offset.lerp(from, p, Curves.easeOut.transform(headProgress))!;
        }
      }
      if (i > 0 && !path[i - 1].isAdjacentTo(path[i])) breaks.add(i);
      points.add(p);
    }
    final line = Path();
    for (var i = 0; i < points.length; i++) {
      if (i == 0 || breaks.contains(i)) {
        line.moveTo(points[i].dx, points[i].dy);
      } else {
        line.lineTo(points[i].dx, points[i].dy);
      }
    }
    final color = theme.pathColor;
    if (points.length > 1) {
      canvas.drawPath(
        line.shift(Offset(0, s * 0.07)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.44
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = GameColors.edgeOf(color, 0.18),
      );
      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.44
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      );
      canvas.drawPath(
        line.shift(Offset(-s * 0.02, -s * 0.07)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.12
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white.withValues(alpha: 0.35),
      );
    }
    // Dotted hop between portal twins.
    for (final i in breaks) {
      final a = points[i - 1];
      final b = points[i];
      final dots = (a - b).distance / (s * 0.3);
      for (var d = 1; d < dots; d++) {
        final t = d / dots;
        final arc = math.sin(t * math.pi) * s * 0.6;
        final p = Offset.lerp(a, b, t)! - Offset(0, arc);
        canvas.drawCircle(p, s * 0.05,
            Paint()..color = GameColors.pink.withValues(alpha: 0.8));
      }
    }
  }

  void _paintStartPad(Canvas canvas, Rect rect, double s) {
    final c = rect.center;
    canvas.drawCircle(
      c,
      s * 0.34,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.06
        ..color = GameColors.edgeOf(theme.pathColor, 0.1).withValues(alpha: 0.5),
    );
  }

  void _paintHead(Canvas canvas, double s, List<Cell> path) {
    final headCell = path.last;
    var center = _centerOf(headCell, s);
    if (headFrom != null && headProgress < 1 && headFrom!.isAdjacentTo(headCell)) {
      center = Offset.lerp(_centerOf(headFrom!, s), center,
          Curves.easeOut.transform(headProgress))!;
    }
    // look in the direction of travel
    var look = Offset.zero;
    if (path.length >= 2 && path[path.length - 2].isAdjacentTo(headCell)) {
      final prev = path[path.length - 2];
      look = Offset((headCell.col - prev.col).toDouble(),
          (headCell.row - prev.row).toDouble());
    }
    final bounce = headProgress < 1 ? math.sin(headProgress * math.pi) : 0.0;
    final breathe = math.sin(time * math.pi * 2 * 0.8) * 0.025;
    final rx = s * (0.34 + bounce * 0.03 + breathe);
    final ry = s * (0.34 - bounce * 0.03 - breathe);
    final body = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);
    final bodyColor = GameColors.lightOf(theme.primary, 0.06);

    canvas.drawOval(
      body.shift(Offset(0, s * 0.06)),
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );
    canvas.drawOval(
      body,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 0.95,
          colors: [GameColors.lightOf(bodyColor, 0.2), bodyColor,
            GameColors.edgeOf(bodyColor, 0.12)],
          stops: const [0, 0.55, 1],
        ).createShader(body),
    );
    canvas.drawOval(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.045
        ..color = Colors.white.withValues(alpha: 0.9),
    );
    if (!showFace) return;
    // eyes
    final eyeOffset = look * s * 0.05;
    final blink = (time % 3.4) < 0.12;
    for (final side in const [-1.0, 1.0]) {
      final eye = center + Offset(side * s * 0.12, -s * 0.04) + eyeOffset;
      if (celebrate) {
        final arc = Path()
          ..moveTo(eye.dx - s * 0.06, eye.dy + s * 0.02)
          ..quadraticBezierTo(eye.dx, eye.dy - s * 0.07, eye.dx + s * 0.06,
              eye.dy + s * 0.02);
        canvas.drawPath(
          arc,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.04
            ..strokeCap = StrokeCap.round
            ..color = GameColors.ink,
        );
        continue;
      }
      if (blink) {
        canvas.drawLine(
          eye - Offset(s * 0.055, 0),
          eye + Offset(s * 0.055, 0),
          Paint()
            ..strokeWidth = s * 0.035
            ..strokeCap = StrokeCap.round
            ..color = GameColors.ink,
        );
        continue;
      }
      canvas.drawOval(
        Rect.fromCenter(center: eye, width: s * 0.14, height: s * 0.17),
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(eye + look * s * 0.025 + Offset(0, s * 0.01),
          s * 0.045, Paint()..color = GameColors.ink);
      canvas.drawCircle(eye + Offset(-s * 0.015, -s * 0.025), s * 0.015,
          Paint()..color = Colors.white);
    }
    // cheeks + smile
    final cheek = Paint()..color = GameColors.pink.withValues(alpha: 0.45);
    canvas.drawCircle(center + Offset(-s * 0.2, s * 0.08) + eyeOffset,
        s * 0.045, cheek);
    canvas.drawCircle(center + Offset(s * 0.2, s * 0.08) + eyeOffset,
        s * 0.045, cheek);
    final mouth = Path()
      ..moveTo(center.dx - s * 0.06 + eyeOffset.dx, center.dy + s * 0.09)
      ..quadraticBezierTo(
          center.dx + eyeOffset.dx,
          center.dy + s * (celebrate ? 0.2 : 0.15),
          center.dx + s * 0.06 + eyeOffset.dx,
          center.dy + s * 0.09);
    canvas.drawPath(
      mouth,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.035
        ..strokeCap = StrokeCap.round
        ..color = GameColors.ink,
    );
  }

  // ------------------------------------------------------------------ items
  void _paintTarget(Canvas canvas, Rect rect, double s, double wave) {
    final c = rect.center;
    final locked = gatesLocked && keyCells.isNotEmpty;
    final glow = s * (0.42 + wave * 0.06);
    canvas.drawCircle(
      c,
      glow,
      Paint()
        ..color = GameColors.yellow.withValues(alpha: 0.25 + wave * 0.15)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.08),
    );
    canvas.drawCircle(c, s * 0.33, Paint()..color = GameColors.orange);
    canvas.drawCircle(c, s * 0.25, Paint()..color = GameColors.yellow);
    _drawStar(canvas, c + Offset(0, -s * 0.01), s * 0.17, s * 0.075,
        Paint()..color = Colors.white, rotation: time * 0.6);
    if (locked) _paintLockBadge(canvas, c + Offset(s * 0.2, s * 0.2), s * 0.15);
  }

  void _paintLockBadge(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(c, r * 1.25, Paint()..color = GameColors.ink);
    final body = Rect.fromCenter(
        center: c + Offset(0, r * 0.25), width: r * 1.3, height: r * 1.0);
    canvas.drawRRect(RRect.fromRectAndRadius(body, Radius.circular(r * 0.2)),
        Paint()..color = GameColors.yellow);
    canvas.drawArc(
      Rect.fromCenter(
          center: c + Offset(0, -r * 0.2), width: r * 0.9, height: r * 1.0),
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.25
        ..color = GameColors.yellow,
    );
  }

  void _paintGate(Canvas canvas, Rect rect, double s, bool painted) {
    if (painted) return;
    final face = rect.deflate(s * 0.1);
    final open = !gatesLocked;
    final color = open ? GameColors.mint : const Color(0xFF8B5A2B);
    final paint = Paint()
      ..color = color.withValues(alpha: open ? 0.35 : 1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.07
      ..strokeCap = StrokeCap.round;
    if (!open) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(face, Radius.circular(s * 0.16)),
        Paint()..color = const Color(0xFFC08A4F),
      );
    }
    for (var i = 0; i < 3; i++) {
      final x = face.left + face.width * (0.25 + i * 0.25);
      canvas.drawLine(Offset(x, face.top + s * 0.06),
          Offset(x, face.bottom - s * 0.06), paint);
    }
    if (!open) _paintLockBadge(canvas, face.center, s * 0.16);
  }

  double _bob(Cell c, [double amount = 0.035]) =>
      math.sin(time * 3 + c.row * 0.9 + c.col * 1.3) * amount;

  void _paintGem(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center + Offset(0, _bob(cell) * s);
    final r = s * 0.17;
    final gem = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 0.85, c.dy - r * 0.15)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r * 0.85, c.dy - r * 0.15)
      ..close();
    canvas.drawPath(gem.shift(Offset(0, s * 0.04)),
        Paint()..color = Colors.black.withValues(alpha: 0.18));
    canvas.drawPath(gem, Paint()..color = GameColors.pink);
    final shine = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 0.85, c.dy - r * 0.15)
      ..lineTo(c.dx, c.dy - r * 0.05)
      ..close();
    canvas.drawPath(shine, Paint()..color = Colors.white.withValues(alpha: 0.45));
    final tw = (math.sin(time * 4 + cell.col) * 0.5 + 0.5);
    _drawStar(canvas, c + Offset(r * 0.9, -r * 0.9), s * 0.05 * tw + 0.5,
        s * 0.015, Paint()..color = Colors.white);
  }

  void _paintKey(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center + Offset(0, _bob(cell, 0.04) * s);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.6 + math.sin(time * 2.2) * 0.12);
    final gold = Paint()..color = GameColors.yellow;
    final edge = Paint()..color = GameColors.gold;
    canvas.drawCircle(Offset(-s * 0.12, 0), s * 0.14, edge);
    canvas.drawCircle(Offset(-s * 0.12, 0), s * 0.11, gold);
    canvas.drawCircle(Offset(-s * 0.12, 0), s * 0.045,
        Paint()..color = GameColors.gold);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(-s * 0.02, -s * 0.035, s * 0.3, s * 0.07),
          Radius.circular(s * 0.03)),
      gold,
    );
    canvas.drawRect(Rect.fromLTWH(s * 0.18, 0, s * 0.05, s * 0.1), gold);
    canvas.drawRect(Rect.fromLTWH(s * 0.09, 0, s * 0.05, s * 0.08), gold);
    canvas.restore();
    _drawStar(canvas, c + Offset(s * 0.22, -s * 0.2),
        s * 0.05 * (math.sin(time * 5) * 0.5 + 0.6), s * 0.016,
        Paint()..color = Colors.white);
  }

  void _paintCrystal(Canvas canvas, Rect rect, double s, int index, bool next,
      double wave) {
    final c = rect.center + Offset(0, next ? -wave * s * 0.04 : 0);
    final r = s * (next ? 0.27 : 0.22);
    if (next) {
      canvas.drawCircle(
        c,
        r * 1.2,
        Paint()
          ..color = GameColors.cyan.withValues(alpha: 0.25 + wave * 0.2)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.07),
      );
    }
    final shape = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 0.7, c.dy - r * 0.3)
      ..lineTo(c.dx + r * 0.45, c.dy + r * 0.8)
      ..lineTo(c.dx - r * 0.45, c.dy + r * 0.8)
      ..lineTo(c.dx - r * 0.7, c.dy - r * 0.3)
      ..close();
    final color = next ? GameColors.cyan : GameColors.sky.withValues(alpha: 0.7);
    canvas.drawPath(shape, Paint()..color = color);
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.03
        ..color = Colors.white.withValues(alpha: 0.8),
    );
    _drawText(canvas, '${index + 1}', c + Offset(0, r * 0.12), s * 0.26,
        GameColors.ink);
  }

  void _paintBomb(Canvas canvas, Rect rect, double s) {
    final c = rect.center + Offset(0, s * 0.04);
    final r = s * 0.22;
    canvas.drawCircle(c + Offset(0, s * 0.04), r,
        Paint()..color = Colors.black.withValues(alpha: 0.2));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.4, -0.4),
          colors: [Color(0xFF5B5B7A), GameColors.ink],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    final fuse = Path()
      ..moveTo(c.dx + r * 0.4, c.dy - r * 0.8)
      ..quadraticBezierTo(
          c.dx + r * 0.9, c.dy - r * 1.4, c.dx + r * 1.1, c.dy - r * 1.2);
    canvas.drawPath(
      fuse,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.04
        ..color = const Color(0xFFB08050),
    );
    final spark = c + Offset(r * 1.1, -r * 1.2);
    final flicker = math.sin(time * 22) * 0.5 + 0.5;
    canvas.drawCircle(spark, s * (0.05 + flicker * 0.03),
        Paint()..color = GameColors.orange);
    canvas.drawCircle(spark, s * 0.03, Paint()..color = GameColors.yellow);
  }

  void _paintRubble(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center;
    final rock = Paint()..color = const Color(0xFF8A7F99);
    final dark = Paint()..color = const Color(0xFF5E5470);
    const rocks = [
      (Offset(-0.14, 0.06), 0.17),
      (Offset(0.13, 0.08), 0.15),
      (Offset(0.0, -0.1), 0.16),
    ];
    for (final (o, r) in rocks) {
      final p = c + Offset(o.dx * s, o.dy * s);
      canvas.drawCircle(p + Offset(0, s * 0.03), r * s, dark);
      canvas.drawCircle(p, r * s, rock);
      canvas.drawCircle(p + Offset(-r * s * 0.3, -r * s * 0.3), r * s * 0.3,
          Paint()..color = Colors.white.withValues(alpha: 0.25));
    }
  }

  void _paintTrap(Canvas canvas, Rect rect, double s, Cell cell, bool painted) {
    final disabled = disabledTraps.contains(cell);
    final level = disabled ? 0.0 : (trapLevels[cell] ?? 0.0);
    final plate = rect.deflate(s * 0.14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(plate, Radius.circular(s * 0.12)),
      Paint()
        ..color = (disabled
                ? GameColors.mint
                : level > 0.5
                    ? GameColors.red
                    : const Color(0xFF6B6385))
            .withValues(alpha: painted ? 0.35 : 0.75),
    );
    // holes / spikes
    for (var i = 0; i < 2; i++) {
      for (var j = 0; j < 2; j++) {
        final base = Offset(plate.left + plate.width * (0.28 + i * 0.44),
            plate.top + plate.height * (0.3 + j * 0.44));
        if (level <= 0.02) {
          canvas.drawCircle(base, s * 0.035,
              Paint()..color = Colors.black.withValues(alpha: 0.35));
          continue;
        }
        final h = s * 0.2 * level;
        final spike = Path()
          ..moveTo(base.dx - s * 0.06, base.dy + s * 0.04)
          ..lineTo(base.dx, base.dy + s * 0.04 - h)
          ..lineTo(base.dx + s * 0.06, base.dy + s * 0.04)
          ..close();
        canvas.drawPath(spike, Paint()..color = const Color(0xFFE8E6F0));
        canvas.drawPath(
            spike,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = s * 0.015
              ..color = GameColors.ink.withValues(alpha: 0.5));
      }
    }
  }

  void _paintShield(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center + Offset(0, _bob(cell) * s);
    final w = s * 0.4;
    final shield = Path()
      ..moveTo(c.dx, c.dy - w * 0.55)
      ..quadraticBezierTo(c.dx + w * 0.3, c.dy - w * 0.42, c.dx + w * 0.5,
          c.dy - w * 0.45)
      ..quadraticBezierTo(c.dx + w * 0.5, c.dy + w * 0.25, c.dx, c.dy + w * 0.6)
      ..quadraticBezierTo(c.dx - w * 0.5, c.dy + w * 0.25, c.dx - w * 0.5,
          c.dy - w * 0.45)
      ..quadraticBezierTo(c.dx - w * 0.3, c.dy - w * 0.42, c.dx, c.dy - w * 0.55)
      ..close();
    canvas.drawPath(shield, Paint()..color = GameColors.cyan);
    canvas.drawPath(
      shield,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.035
        ..color = Colors.white,
    );
    _drawStar(canvas, c, s * 0.08, s * 0.035, Paint()..color = Colors.white);
  }

  void _paintClock(Canvas canvas, Rect rect, double s, Cell cell) {
    final c = rect.center + Offset(0, _bob(cell) * s);
    final r = s * 0.2;
    canvas.drawCircle(c, r, Paint()..color = GameColors.mint);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.035
          ..color = Colors.white);
    final hand = Paint()
      ..strokeWidth = s * 0.035
      ..strokeCap = StrokeCap.round
      ..color = GameColors.ink;
    final a = time * 2;
    canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * r * 0.7, hand);
    canvas.drawLine(c, c + Offset(0, -r * 0.5), hand);
  }

  void _paintPortal(Canvas canvas, Rect rect, double s, int twin) {
    final c = rect.center;
    for (var i = 0; i < 3; i++) {
      final r = s * (0.36 - i * 0.09);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        time * (2.5 + i) * (twin == 0 ? 1 : -1) + i,
        math.pi * 1.3,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.06
          ..strokeCap = StrokeCap.round
          ..color = Color.lerp(GameColors.pink, GameColors.purple, i / 2)!,
      );
    }
    canvas.drawCircle(c, s * 0.08, Paint()..color = Colors.white);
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
    final slide = (time * 1.6) % 1.0;
    for (var i = 0; i < 2; i++) {
      final x = -s * 0.16 + i * s * 0.2 + slide * s * 0.08;
      final chevron = Path()
        ..moveTo(x - s * 0.08, -s * 0.14)
        ..lineTo(x + s * 0.06, 0)
        ..lineTo(x - s * 0.08, s * 0.14);
      canvas.drawPath(
        chevron,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.07
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = (painted ? Colors.white : GameColors.blue)
              .withValues(alpha: painted ? 0.7 : 0.9),
      );
    }
    canvas.restore();
  }

  void _paintHint(Canvas canvas, Rect rect, double s, int index, double wave) {
    final c = rect.center;
    final r = s * (0.2 + wave * 0.04);
    canvas.drawCircle(
      c,
      r * 1.5,
      Paint()
        ..color = GameColors.yellow.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.08),
    );
    canvas.drawCircle(c, r, Paint()..color = GameColors.yellow);
    _drawText(canvas, '${index + 1}', c + Offset(0, s * 0.01), s * 0.24,
        GameColors.ink);
  }

  void _paintGhost(Canvas canvas, double s, Cell cell, Cell head) {
    final c = _centerOf(cell, s) +
        Offset(0, math.sin(time * 4) * s * 0.04 - s * 0.03);
    final w = s * 0.62;
    final h = s * 0.66;
    final top = c.dy - h / 2;
    final bottom = c.dy + h / 2;
    final body = Path()
      ..moveTo(c.dx - w / 2, bottom)
      ..lineTo(c.dx - w / 2, top + w / 2)
      ..arcToPoint(Offset(c.dx + w / 2, top + w / 2),
          radius: Radius.circular(w / 2))
      ..lineTo(c.dx + w / 2, bottom);
    const waves = 3;
    for (var i = 0; i < waves; i++) {
      final x0 = c.dx + w / 2 - (w / waves) * i;
      final x1 = x0 - w / waves;
      final wiggle = math.sin(time * 8 + i) * s * 0.03;
      body.quadraticBezierTo(
          (x0 + x1) / 2, bottom - s * 0.1 + wiggle, x1, bottom);
    }
    body.close();
    final alpha = ghostStunned ? 0.45 : 0.95;
    final tint = frozen ? GameColors.cyan : const Color(0xFFF1E8FF);
    canvas.drawPath(
      body.shift(Offset(0, s * 0.06)),
      Paint()..color = Colors.black.withValues(alpha: 0.18 * alpha),
    );
    canvas.drawPath(body, Paint()..color = tint.withValues(alpha: alpha));
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.03
        ..color = GameColors.purple.withValues(alpha: alpha),
    );
    final dir = Offset((head.col - cell.col).toDouble(),
        (head.row - cell.row).toDouble());
    final look = dir.distance == 0 ? Offset.zero : dir / dir.distance;
    for (final side in const [-1.0, 1.0]) {
      final eye = c + Offset(side * s * 0.11, -s * 0.06);
      if (ghostStunned) {
        final p = Paint()
          ..strokeWidth = s * 0.03
          ..strokeCap = StrokeCap.round
          ..color = GameColors.ink;
        canvas.drawLine(eye + Offset(-s * 0.04, -s * 0.04),
            eye + Offset(s * 0.04, s * 0.04), p);
        canvas.drawLine(eye + Offset(-s * 0.04, s * 0.04),
            eye + Offset(s * 0.04, -s * 0.04), p);
        continue;
      }
      canvas.drawOval(
          Rect.fromCenter(center: eye, width: s * 0.12, height: s * 0.15),
          Paint()..color = GameColors.ink);
      canvas.drawCircle(eye + look * s * 0.02 + Offset(-s * 0.01, -s * 0.02),
          s * 0.022, Paint()..color = Colors.white);
    }
  }

  void _paintBlast(Canvas canvas, Rect rect, double s, double t) {
    final c = rect.center;
    final r = s * (0.3 + t * 1.4);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.2 * (1 - t)
        ..color = GameColors.orange.withValues(alpha: (1 - t) * 0.9),
    );
    canvas.drawCircle(
      c,
      s * 0.5 * (1 - t),
      Paint()..color = GameColors.yellow.withValues(alpha: (1 - t) * 0.8),
    );
  }

  void _paintParticles(Canvas canvas, double s) {
    for (final p in particles) {
      final age = time - p.born;
      if (age < 0 || age > p.life) continue;
      final t = age / p.life;
      final pos = Offset((p.x + p.vx * age) * s,
          (p.y + p.vy * age + 1.2 * age * age) * s);
      final paint = Paint()..color = p.color.withValues(alpha: 1 - t);
      final size = p.size * s * (1 - t * 0.5);
      if (p.star) {
        _drawStar(canvas, pos, size, size * 0.45, paint, rotation: age * 4);
      } else {
        canvas.drawCircle(pos, size * 0.5, paint);
      }
    }
  }

  // ---------------------------------------------------------------- helpers
  static void _drawStar(Canvas canvas, Offset c, double outer, double inner,
      Paint paint,
      {double rotation = 0}) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + rotation + i * math.pi / 5;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  static void _drawText(
      Canvas canvas, String text, Offset center, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: GameFonts.display,
          fontSize: size,
          fontWeight: FontWeight.w800,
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
