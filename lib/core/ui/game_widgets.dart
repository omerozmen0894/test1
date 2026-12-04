import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game_theme.dart';

/// Icon and colour for a streak badge id.
(IconData, Color) badgeStyle(String id) => switch (id) {
      'streak_3' => (Icons.local_fire_department_rounded, GameColors.orange),
      'streak_7' => (Icons.bolt_rounded, GameColors.yellow),
      'streak_14' => (Icons.diamond_outlined, GameColors.cyan),
      'streak_30' => (Icons.workspace_premium_rounded, GameColors.gold),
      'best_week' => (Icons.military_tech_rounded, GameColors.purple),
      'best_month' => (Icons.emoji_events_rounded, GameColors.gold),
      _ => (Icons.military_tech_rounded, GameColors.accent),
    };

/// Haptic helper that respects the player's "Titreşim" setting.
class GameHaptics {
  GameHaptics._();

  static bool enabled = true;
  static DateTime? _lastSelection;

  static void selection() {
    if (!enabled) return;
    final now = DateTime.now();
    final last = _lastSelection;
    if (last != null && now.difference(last) < const Duration(milliseconds: 45)) {
      return;
    }
    _lastSelection = now;
    HapticFeedback.selectionClick();
  }

  static void light() {
    if (enabled) HapticFeedback.lightImpact();
  }

  static void medium() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  static void heavy() {
    if (enabled) HapticFeedback.heavyImpact();
  }
}

enum GameButtonVariant {
  /// Filled with [GameButton.color]; for the one main action on a screen.
  solid,

  /// Dark glass tinted with [GameButton.color].
  glass,

  /// Neutral glass; for secondary actions.
  ghost,
}

/// Game button. Scales down a touch while pressed.
class GameButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final Color color;

  /// Optional second colour for the solid gradient.
  final Color? edgeColor;

  /// Kept for older call sites; no longer draws a 3D edge.
  final double depth;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double? width;
  final double? height;
  final bool glow;
  final GameButtonVariant variant;

  const GameButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.color = GameColors.accent,
    this.edgeColor,
    this.depth = 5,
    this.radius = 16,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    this.width,
    this.height,
    this.glow = false,
    this.variant = GameButtonVariant.solid,
  });

  @override
  State<GameButton> createState() => _GameButtonState();
}

class _GameButtonState extends State<GameButton> {
  var _pressed = false;

  bool get _enabled => widget.onPressed != null;

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  static bool _isLight(Color color) => color.computeLuminance() > 0.42;

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final r = BorderRadius.circular(widget.radius);
    late final BoxDecoration decoration;
    BoxDecoration? sheen;
    late final Color fg;
    late final Color iconColor;

    if (!_enabled) {
      decoration = BoxDecoration(
        borderRadius: r,
        color: Colors.white.withValues(alpha: 0.05),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      );
      fg = GameColors.textMuted;
      iconColor = GameColors.textMuted;
    } else {
      switch (widget.variant) {
        case GameButtonVariant.solid:
          final end = widget.edgeColor ?? GameColors.edgeOf(color, 0.09);
          decoration = BoxDecoration(
            borderRadius: r,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [GameColors.lightOf(color, 0.04), end],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            boxShadow: [
              if (widget.glow)
                BoxShadow(
                  color: color.withValues(alpha: _pressed ? 0.3 : 0.45),
                  blurRadius: 26,
                  spreadRadius: -4,
                  offset: const Offset(0, 8),
                ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.32),
                blurRadius: _pressed ? 6 : 14,
                offset: Offset(0, _pressed ? 2 : 6),
              ),
            ],
          );
          sheen = BoxDecoration(
            borderRadius: r,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: _pressed ? 0.06 : 0.16),
                Colors.white.withValues(alpha: 0),
              ],
              stops: const [0, 0.6],
            ),
          );
          fg = _isLight(color) ? GameColors.ink : Colors.white;
          iconColor = fg;
        case GameButtonVariant.glass:
          decoration = BoxDecoration(
            borderRadius: r,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(color.withValues(alpha: _pressed ? 0.24 : 0.17),
                    const Color(0xE6121A30)),
                Color.alphaBlend(
                    color.withValues(alpha: 0.05), const Color(0xE60A1020)),
              ],
            ),
            border: Border.all(color: color.withValues(alpha: 0.38)),
            boxShadow: [
              if (widget.glow)
                BoxShadow(
                  color: color.withValues(alpha: 0.26),
                  blurRadius: 24,
                  spreadRadius: -4,
                ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          );
          fg = GameColors.text;
          iconColor = GameColors.lightOf(color, 0.06);
        case GameButtonVariant.ghost:
          decoration = BoxDecoration(
            borderRadius: r,
            color: Colors.white.withValues(alpha: _pressed ? 0.1 : 0.055),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          );
          fg = GameColors.text;
          iconColor = GameColors.text;
      }
    }

    return Semantics(
      button: true,
      enabled: _enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => _setPressed(true) : null,
        onTapCancel: () => _setPressed(false),
        onTapUp: _enabled
            ? (_) {
                _setPressed(false);
                GameHaptics.selection();
                widget.onPressed?.call();
              }
            : null,
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: AnimatedScale(
            scale: _pressed ? 0.965 : 1,
            duration: const Duration(milliseconds: 90),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              decoration: decoration,
              foregroundDecoration: sheen,
              child: Padding(
                padding: widget.padding,
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: DefaultTextStyle.merge(
                    style: GameText.label(16, color: fg),
                    child: IconTheme.merge(
                      data: IconThemeData(color: iconColor, size: 22),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Square glass icon button with an optional count badge.
class GameIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final Color color;
  final double size;
  final String? badge;
  final String? tooltip;
  final Color? iconColor;

  const GameIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.color = GameColors.panelLight,
    this.size = 48,
    this.badge,
    this.tooltip,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final neutral = color == GameColors.panelLight;
    final button = GameButton(
      onPressed: onPressed,
      color: neutral ? Colors.white : color,
      variant: neutral ? GameButtonVariant.ghost : GameButtonVariant.glass,
      radius: size * 0.32,
      padding: EdgeInsets.zero,
      width: size,
      height: size,
      child: Icon(icon, size: size * 0.46, color: iconColor),
    );
    final withBadge = badge == null
        ? button
        : Stack(
            clipBehavior: Clip.none,
            children: [
              button,
              Positioned(
                right: -5,
                top: -5,
                child: IgnorePointer(child: CountBadge(text: badge!)),
              ),
            ],
          );
    if (tooltip == null) return withBadge;
    return Tooltip(message: tooltip!, child: withBadge);
  }
}

class CountBadge extends StatelessWidget {
  final String text;
  final Color color;

  const CountBadge({super.key, required this.text, this.color = GameColors.accent});

  @override
  Widget build(BuildContext context) {
    final light = color.computeLuminance() > 0.42;
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GameColors.bgBottom, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: GameText.number(11,
            weight: FontWeight.w800,
            color: light ? GameColors.ink : Colors.white),
      ),
    );
  }
}

/// Glass card used on top of [GameBackground].
class GamePanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final double radius;
  final Color? borderColor;

  /// Soft coloured halo around the card.
  final Color? glow;

  const GamePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.gradient,
    this.radius = 20,
    this.borderColor,
    this.glow,
  });

  static const defaultGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xD9141C33), Color(0xCC0A1022)],
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient ?? (color == null ? defaultGradient : null),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? Colors.white.withValues(alpha: 0.08),
        ),
        boxShadow: [
          if (glow != null)
            BoxShadow(
              color: glow!.withValues(alpha: 0.22),
              blurRadius: 32,
              spreadRadius: -6,
            ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Rounded square with a tinted icon, for list rows and tiles.
class GameIconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const GameIconTile({
    super.key,
    required this.icon,
    this.color = GameColors.accent,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.07),
          ],
        ),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.52, color: GameColors.lightOf(color, 0.06)),
    );
  }
}

/// Small upper-case section caption with an optional trailing widget.
class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const SectionHeader(
    this.title, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(4, 0, 4, 10),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(child: Text(title, style: GameText.caps(11.5))),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Full-screen backdrop: deep gradient, drifting nebula light, a faint dot
/// grid and slow particles. [accent] tints the light.
class GameBackground extends StatefulWidget {
  final Widget child;
  final List<Color>? colors;
  final Color? accent;
  final bool animate;

  const GameBackground({
    super.key,
    required this.child,
    this.colors,
    this.accent,
    this.animate = true,
  });

  @override
  State<GameBackground> createState() => _GameBackgroundState();
}

class _GameBackgroundState extends State<GameBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 56),
  );

  void _sync() {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final run = widget.animate && !reduce;
    if (run && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!run && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant GameBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors ??
        const [GameColors.bgTop, GameColors.bgMid, GameColors.bgBottom];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _AmbientPainter(
                    animation: _controller,
                    accent: widget.accent ?? GameColors.accent,
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  final Animation<double> animation;
  final Color accent;

  _AmbientPainter({required this.animation, required this.accent})
      : super(repaint: animation);

  static ui.Picture? _grid;
  static Size? _gridSize;

  static double _hash(double n) {
    final x = math.sin(n) * 43758.5453;
    return x - x.floorToDouble();
  }

  static Color _shiftHue(Color c, double degrees) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withHue((hsl.hue + degrees) % 360).toColor();
  }

  void _blob(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  ui.Picture _buildGrid(Size size) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const spacing = 26.0;
    final center = Offset(size.width / 2, size.height * 0.32);
    final maxDist = size.longestSide * 0.75;
    final bands = List.generate(4, (_) => <Offset>[]);
    for (var y = spacing / 2; y < size.height; y += spacing) {
      for (var x = spacing / 2; x < size.width; x += spacing) {
        final d = (Offset(x, y) - center).distance / maxDist;
        final band = (d * 4).floor();
        if (band < 4) bands[band].add(Offset(x, y));
      }
    }
    for (var i = 0; i < 4; i++) {
      canvas.drawPoints(
        ui.PointMode.points,
        bands[i],
        Paint()
          ..color = Colors.white.withValues(alpha: 0.055 * (1 - i / 4))
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }
    return recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = animation.value * math.pi * 2;
    final w = size.width;
    final h = size.height;
    final second = _shiftHue(accent, 38);

    _blob(canvas, Offset(w * (0.84 + 0.07 * math.sin(t)), h * (0.1 + 0.04 * math.cos(t))),
        w * 0.95, accent.withValues(alpha: 0.2));
    _blob(canvas, Offset(w * (0.1 + 0.06 * math.cos(t + 1.3)), h * (0.58 + 0.05 * math.sin(t + 1.3))),
        w * 0.85, second.withValues(alpha: 0.13));
    _blob(canvas, Offset(w * (0.5 + 0.1 * math.sin(t * 2 + 0.4)), h * 1.04),
        w * 0.95, const Color(0xFF3B2C8F).withValues(alpha: 0.2));

    if (_grid == null || _gridSize != size) {
      _grid?.dispose();
      _grid = _buildGrid(size);
      _gridSize = size;
    }
    canvas.drawPicture(_grid!);

    // Slow particles drifting upwards.
    final dot = Paint();
    for (var i = 0; i < 26; i++) {
      final speed = 0.6 + _hash(i * 3.1) * 1.2;
      final x = _hash(i * 12.9898) * w + math.sin(t * speed + i) * 14;
      final travel = (_hash(i * 7.7) + animation.value * speed) % 1.0;
      final y = h * (1.05 - travel * 1.1);
      final twinkle = 0.5 + 0.5 * math.sin(t * (3 + i % 4) + i * 1.7);
      final r = 0.7 + _hash(i * 5.3) * 1.5;
      final c = i % 3 == 0 ? accent : Colors.white;
      final alpha = (0.12 + 0.4 * twinkle) * (1 - (travel - 0.85).clamp(0, 1) * 6);
      if (alpha <= 0) continue;
      dot.color = c.withValues(alpha: alpha * 0.25);
      canvas.drawCircle(Offset(x, y), r * 3.2, dot);
      dot.color = c.withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y), r, dot);
    }

    // Vignette
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.25),
          radius: 1.15,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.5)],
          stops: const [0.55, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _AmbientPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

/// Coin counter pill.
class CoinPill extends StatelessWidget {
  final int coins;
  final VoidCallback? onTap;

  const CoinPill({super.key, required this.coins, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ResourcePill(
      icon: const CoinIcon(size: 20),
      label: '$coins',
      onTap: onTap,
    );
  }
}

class ResourcePill extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  const ResourcePill({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.only(left: 7, right: 12),
        decoration: BoxDecoration(
          color: color ?? Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 7),
            Text(label, style: GameText.number(14.5)),
          ],
        ),
      ),
    );
  }
}

class CoinIcon extends StatelessWidget {
  final double size;

  const CoinIcon({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _CoinPainter()),
    );
  }
}

class _CoinPainter extends CustomPainter {
  const _CoinPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFE9A8), Color(0xFFFFB524), Color(0xFFC9781A)],
          stops: [0, 0.55, 1],
        ).createShader(rect),
    );
    canvas.drawCircle(
      c,
      r * 0.76,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF2A51F), Color(0xFFFFCF5C)],
        ).createShader(rect),
    );
    canvas.drawCircle(
      c,
      r * 0.76,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.08
        ..color = const Color(0xFFFFF1C9).withValues(alpha: 0.55),
    );
    final emblem = Path()
      ..moveTo(c.dx, c.dy - r * 0.36)
      ..lineTo(c.dx + r * 0.27, c.dy)
      ..lineTo(c.dx, c.dy + r * 0.36)
      ..lineTo(c.dx - r * 0.27, c.dy)
      ..close();
    canvas.drawPath(
        emblem, Paint()..color = const Color(0xFFFFF6DC).withValues(alpha: 0.92));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Path _starPath(Offset c, double outer, double inner) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final angle = -math.pi / 2 + i * math.pi / 5;
    final r = i.isEven ? outer : inner;
    final p = c + Offset(math.cos(angle), math.sin(angle)) * r;
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  return path..close();
}

/// Star icon (filled or empty).
class GameStar extends StatelessWidget {
  final bool filled;
  final double size;

  const GameStar({super.key, required this.filled, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _StarPainter(filled)),
    );
  }
}

class _StarPainter extends CustomPainter {
  final bool filled;

  _StarPainter(this.filled);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 + size.height * 0.03);
    final outer = size.width * 0.48;
    final path = _starPath(c, outer, outer * 0.48);
    if (!filled) {
      canvas.drawPath(path, Paint()..color = Colors.white.withValues(alpha: 0.05));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, size.width * 0.045)
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white.withValues(alpha: 0.22),
      );
      return;
    }
    if (size.width >= 18) {
      canvas.drawPath(
        path,
        Paint()
          ..color = GameColors.gold.withValues(alpha: 0.5)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.12),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF3C4), Color(0xFFFFC94D), Color(0xFFFF9E1B)],
          stops: [0, 0.5, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, size.width * 0.03)
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant _StarPainter oldDelegate) =>
      oldDelegate.filled != filled;
}

class StarRow extends StatelessWidget {
  final int stars;
  final double size;
  final double spacing;

  const StarRow({super.key, required this.stars, this.size = 16, this.spacing = 1});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: spacing),
            child: GameStar(filled: i < stars, size: size),
          ),
      ],
    );
  }
}

/// Slim progress bar with a glowing fill.
class GameProgressBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  final Color? trackColor;

  const GameProgressBar({
    super.key,
    required this.value,
    this.color = GameColors.accent,
    this.height = 8,
    this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0).toDouble();
    final h = math.min(height, 10.0);
    return SizedBox(
      height: h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: trackColor ?? Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(h),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth * v;
            return Align(
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                width: v <= 0 ? 0 : math.max(width, h),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(h),
                  gradient: LinearGradient(
                    colors: [GameColors.edgeOf(color, 0.06), GameColors.lightOf(color, 0.08)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.45),
                      blurRadius: 10,
                      spreadRadius: -1,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Large display title with a soft vertical gradient.
class OutlinedTitle extends StatelessWidget {
  final String text;
  final double size;
  final List<Color> colors;

  /// Kept for older call sites; titles no longer have an outline.
  final Color strokeColor;
  final TextAlign textAlign;

  const OutlinedTitle(
    this.text, {
    super.key,
    this.size = 44,
    this.colors = const [Color(0xFFFFFFFF), Color(0xFFC4D0EE)],
    this.strokeColor = Colors.transparent,
    this.textAlign = TextAlign.center,
  });

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(bounds),
      child: Text(text, textAlign: textAlign, style: GameText.display(size)),
    );
  }
}

/// Simple back button for game screens.
class GameBackButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const GameBackButton({super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GameIconButton(
      icon: Icons.arrow_back_ios_new_rounded,
      size: 42,
      onPressed: onPressed ?? () => Navigator.maybePop(context),
    );
  }
}

/// Scaffold with the ambient background and a quiet header.
class GameScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final List<Widget> actions;
  final Color? accent;
  final bool showBack;

  const GameScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.accent,
    this.showBack = true,
  });

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: gameOverlayStyle,
      child: Scaffold(
        backgroundColor: GameColors.bgBottom,
        body: GameBackground(
          accent: accent,
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Row(
                    children: [
                      if (showBack) const GameBackButton() else const SizedBox(width: 42),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GameText.caps(15, color: GameColors.text)
                              .copyWith(letterSpacing: 3),
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (actions.isEmpty)
                        const SizedBox(width: 42)
                      else
                        Row(mainAxisSize: MainAxisSize.min, children: actions),
                    ],
                  ),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Burst of glowing sparks. Plays once when inserted into the tree.
class ConfettiBurst extends StatefulWidget {
  final int count;
  final Duration duration;
  final Alignment origin;
  final List<Color>? colors;

  const ConfettiBurst({
    super.key,
    this.count = 70,
    this.duration = const Duration(milliseconds: 1900),
    this.origin = const Alignment(0, -0.2),
    this.colors,
  });

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _sparks = <_Spark>[];
  final _time = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    final palette = widget.colors ??
        const [GameColors.accent, Colors.white, GameColors.gold, GameColors.purple];
    for (var i = 0; i < widget.count; i++) {
      final angle = -math.pi / 2 + (rng.nextDouble() - 0.5) * math.pi * 2;
      final speed = 260 + rng.nextDouble() * 720;
      _sparks.add(_Spark(
        velocity: Offset(math.cos(angle), math.sin(angle)) * speed,
        color: palette[rng.nextInt(palette.length)],
        width: 1.6 + rng.nextDouble() * 2.2,
        dot: rng.nextDouble() < 0.22,
        delay: rng.nextDouble() * 0.12,
      ));
    }
    _ticker = createTicker((elapsed) {
      _time.value = elapsed.inMicroseconds / 1e6;
      if (elapsed > widget.duration) _ticker.stop();
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _SparkPainter(
          sparks: _sparks,
          time: _time,
          origin: widget.origin,
          total: widget.duration.inMicroseconds / 1e6,
        ),
      ),
    );
  }
}

class _Spark {
  final Offset velocity;
  final Color color;
  final double width;
  final bool dot;
  final double delay;

  _Spark({
    required this.velocity,
    required this.color,
    required this.width,
    required this.dot,
    required this.delay,
  });
}

class _SparkPainter extends CustomPainter {
  final List<_Spark> sparks;
  final ValueNotifier<double> time;
  final Alignment origin;
  final double total;

  _SparkPainter({
    required this.sparks,
    required this.time,
    required this.origin,
    required this.total,
  }) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final start = origin.alongSize(size);
    const drag = 2.4;
    const gravity = 420.0;
    final glow = Paint()..strokeCap = StrokeCap.round;
    final core = Paint()..strokeCap = StrokeCap.round;
    for (final s in sparks) {
      final t = time.value - s.delay;
      if (t <= 0) continue;
      final life = (t / (total - s.delay)).clamp(0.0, 1.0);
      if (life >= 1) continue;
      final decay = math.exp(-drag * t);
      final dist = (1 - decay) / drag;
      final pos = start + s.velocity * dist + Offset(0, 0.5 * gravity * t * t * 0.6);
      final vel = s.velocity * decay + Offset(0, gravity * t * 0.6);
      final speed = vel.distance;
      final alpha = (1 - life) * (1 - life);
      if (s.dot) {
        glow.color = s.color.withValues(alpha: alpha * 0.3);
        canvas.drawCircle(pos, s.width * 3, glow);
        core.color = Colors.white.withValues(alpha: alpha);
        canvas.drawCircle(pos, s.width * 0.9, core);
        continue;
      }
      final tail = speed < 1 ? pos : pos - vel / speed * math.min(26, speed * 0.04);
      glow
        ..color = s.color.withValues(alpha: alpha * 0.35)
        ..strokeWidth = s.width * 3;
      canvas.drawLine(tail, pos, glow);
      core
        ..color = Color.lerp(s.color, Colors.white, 0.45)!.withValues(alpha: alpha)
        ..strokeWidth = s.width;
      canvas.drawLine(tail, pos, core);
    }
  }

  @override
  bool shouldRepaint(covariant _SparkPainter oldDelegate) => false;
}

/// Small animated number that counts up when its value changes.
class CountUpText extends StatelessWidget {
  final int value;
  final TextStyle style;
  final String prefix;
  final Duration duration;

  const CountUpText({
    super.key,
    required this.value,
    required this.style,
    this.prefix = '',
    this.duration = const Duration(milliseconds: 900),
  });

  @override
  Widget build(BuildContext context) {
    final tabular = style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('$prefix${v.round()}', style: tabular),
    );
  }
}

/// The game's mark: a glowing line wrapping through a 3x3 grid.
class LogoMark extends StatelessWidget {
  final double size;
  final Color accent;
  final Color accent2;

  const LogoMark({
    super.key,
    this.size = 64,
    this.accent = GameColors.accent,
    this.accent2 = GameColors.purple,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _LogoPainter(accent, accent2)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  final Color accent;
  final Color accent2;

  _LogoPainter(this.accent, this.accent2);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect.deflate(s * 0.02), Radius.circular(s * 0.27));
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF17213D), Color(0xFF090E1C)],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, s * 0.018)
        ..color = Colors.white.withValues(alpha: 0.14),
    );
    Offset node(int r, int c) => Offset(s * (0.27 + c * 0.23), s * (0.27 + r * 0.23));
    final dots = Paint()..color = Colors.white.withValues(alpha: 0.18);
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 3; c++) {
        canvas.drawCircle(node(r, c), s * 0.022, dots);
      }
    }
    const route = [(0, 0), (0, 1), (0, 2), (1, 2), (1, 1), (1, 0), (2, 0), (2, 1), (2, 2)];
    final path = Path();
    for (var i = 0; i < route.length; i++) {
      final p = node(route[i].$1, route[i].$2);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    final shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [accent, accent2],
    ).createShader(rect);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.12
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = shader
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.06),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.075
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = shader,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.022
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.75),
    );
    final end = node(2, 2);
    canvas.drawCircle(end, s * 0.075, Paint()..color = Colors.white);
    canvas.drawCircle(
      end,
      s * 0.12,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.02
        ..color = accent2.withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.accent2 != accent2;
}

/// Full-screen loading state.
class GameLoadingScreen extends StatelessWidget {
  const GameLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: gameOverlayStyle,
      child: Scaffold(
        backgroundColor: GameColors.bgBottom,
        body: GameBackground(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LogoMark(size: 84),
                const SizedBox(height: 22),
                Text(
                  'WRAP MAZE',
                  style: GameText.display(24).copyWith(letterSpacing: 7),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 120,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: const LinearProgressIndicator(minHeight: 3),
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
