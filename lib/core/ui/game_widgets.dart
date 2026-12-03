import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game_theme.dart';

/// Haptic helper that respects the player's "Titreşim" setting.
class GameHaptics {
  GameHaptics._();

  static bool enabled = true;
  static DateTime? _lastSelection;

  static void selection() {
    if (!enabled) return;
    final now = DateTime.now();
    final last = _lastSelection;
    if (last != null && now.difference(last) < const Duration(milliseconds: 70)) {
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

/// Chunky "3D" button with a darker bottom edge that sinks when pressed.
class GameButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final Color color;
  final Color? edgeColor;
  final double depth;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double? width;
  final double? height;
  final bool glow;

  const GameButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.color = GameColors.yellow,
    this.edgeColor,
    this.depth = 5,
    this.radius = 20,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    this.width,
    this.height,
    this.glow = false,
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

  @override
  Widget build(BuildContext context) {
    final color = _enabled ? widget.color : const Color(0xFF5B4C9A);
    final edge = widget.edgeColor ?? GameColors.edgeOf(color);
    final radius = BorderRadius.circular(widget.radius);
    final depth = widget.depth;
    final sink = _pressed ? depth : 0.0;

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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 70),
            curve: Curves.easeOut,
            margin: EdgeInsets.only(top: sink),
            padding: EdgeInsets.only(bottom: depth - sink),
            decoration: BoxDecoration(
              color: edge,
              borderRadius: radius,
              boxShadow: [
                if (widget.glow && _enabled)
                  BoxShadow(
                    color: color.withValues(alpha: 0.55),
                    blurRadius: 22,
                    spreadRadius: 1,
                  ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: _pressed ? 0.12 : 0.28),
                  blurRadius: _pressed ? 4 : 10,
                  offset: Offset(0, _pressed ? 2 : 6),
                ),
              ],
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [GameColors.lightOf(color, 0.08), color],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: _enabled ? 0.35 : 0.12),
                  width: 1.4,
                ),
              ),
              child: Stack(
                // Keep the label centred when the button is larger than it
                // (fixed sizes, Expanded rows, grid tiles).
                alignment: Alignment.center,
                children: [
                  // glossy highlight on the upper half
                  Positioned(
                    left: 6,
                    right: 6,
                    top: 3,
                    child: IgnorePointer(
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.white
                              .withValues(alpha: _enabled ? 0.22 : 0.06),
                          borderRadius: BorderRadius.circular(widget.radius),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: widget.padding,
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: DefaultTextStyle.merge(
                        style: GameText.label(
                          17,
                          color: _isLight(color) ? GameColors.ink : Colors.white,
                        ),
                        child: IconTheme.merge(
                          data: IconThemeData(
                            color:
                                _isLight(color) ? GameColors.ink : Colors.white,
                          ),
                          child: widget.child,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static bool _isLight(Color color) => color.computeLuminance() > 0.45;
}

/// Round 3D icon button with an optional count badge.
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
    final button = SizedBox(
      width: size,
      height: size + 4,
      child: GameButton(
        onPressed: onPressed,
        color: color,
        depth: 4,
        radius: size / 2.4,
        padding: EdgeInsets.zero,
        child: Icon(icon, size: size * 0.52, color: iconColor),
      ),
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

  const CountBadge({super.key, required this.text, this.color = GameColors.red});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(text, style: GameText.label(11.5)),
    );
  }
}

/// Rounded translucent panel used for cards on top of [GameBackground].
class GamePanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final double radius;
  final Color? borderColor;

  const GamePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.gradient,
    this.radius = 24,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? const Color(0x24FFFFFF)) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? Colors.white.withValues(alpha: 0.16),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Full-screen gradient with slowly floating shapes.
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
    duration: const Duration(seconds: 40),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant GameBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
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
                  painter: _FloatingShapesPainter(
                    animation: _controller,
                    accent: widget.accent ?? GameColors.purple,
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

class _FloatingShapesPainter extends CustomPainter {
  final Animation<double> animation;
  final Color accent;

  _FloatingShapesPainter({required this.animation, required this.accent})
      : super(repaint: animation);

  static const _count = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    final paint = Paint()..isAntiAlias = true;

    // soft glows
    paint.shader = RadialGradient(
      colors: [accent.withValues(alpha: 0.28), accent.withValues(alpha: 0)],
    ).createShader(Rect.fromCircle(
      center: Offset(size.width * 0.85, size.height * 0.12),
      radius: size.width * 0.7,
    ));
    canvas.drawCircle(
      Offset(size.width * 0.85, size.height * 0.12),
      size.width * 0.7,
      paint,
    );
    paint.shader = RadialGradient(
      colors: [
        GameColors.pink.withValues(alpha: 0.16),
        GameColors.pink.withValues(alpha: 0),
      ],
    ).createShader(Rect.fromCircle(
      center: Offset(size.width * 0.05, size.height * 0.78),
      radius: size.width * 0.65,
    ));
    canvas.drawCircle(
      Offset(size.width * 0.05, size.height * 0.78),
      size.width * 0.65,
      paint,
    );
    paint.shader = null;

    for (var i = 0; i < _count; i++) {
      final seed = i * 97.31;
      final x = (math.sin(seed) * 0.5 + 0.5) * size.width;
      final speed = 0.6 + (i % 5) * 0.18;
      final travel = ((t * speed + i / _count) % 1.0);
      final y = size.height * (1.1 - travel * 1.25);
      final drift = math.sin((t * 2 * math.pi * speed) + i) * 18;
      final radius = 5.0 + (i % 4) * 4.0;
      final alpha = 0.05 + (i % 3) * 0.035;
      final center = Offset(x + drift, y);
      paint
        ..style = PaintingStyle.fill
        ..color = Colors.white.withValues(alpha: alpha);
      switch (i % 4) {
        case 0:
          canvas.drawCircle(center, radius, paint);
        case 1:
          canvas.save();
          canvas.translate(center.dx, center.dy);
          canvas.rotate(t * 2 * math.pi * (i.isEven ? 1 : -1));
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                  center: Offset.zero, width: radius * 2, height: radius * 2),
              Radius.circular(radius * 0.45),
            ),
            paint,
          );
          canvas.restore();
        case 2:
          _drawSparkle(canvas, center, radius * 1.2, paint);
        default:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5;
          canvas.drawCircle(center, radius, paint);
      }
    }
  }

  void _drawSparkle(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _FloatingShapesPainter oldDelegate) =>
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
      icon: const CoinIcon(size: 22),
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
        height: 36,
        padding: const EdgeInsets.only(left: 4, right: 12),
        decoration: BoxDecoration(
          color: color ?? Colors.black.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 6),
            Text(label, style: GameText.title(16)),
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
      child: CustomPaint(painter: _CoinPainter()),
    );
  }
}

class _CoinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFFE08A00));
    canvas.drawCircle(
      c.translate(0, -r * 0.08),
      r * 0.92,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF0A0), Color(0xFFFFC21A)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c.translate(0, -r * 0.08),
      r * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.14
        ..color = const Color(0xFFE5A100),
    );
    final star = _starPath(c.translate(0, -r * 0.08), r * 0.34, r * 0.15);
    canvas.drawPath(star, Paint()..color = const Color(0xFFE59400));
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

/// Glossy star icon (filled or empty).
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
    final c = Offset(size.width / 2, size.height / 2 + size.height * 0.04);
    final outer = size.width * 0.5;
    final path = _starPath(c, outer, outer * 0.5);
    if (!filled) {
      canvas.drawPath(
        path,
        Paint()..color = Colors.black.withValues(alpha: 0.28),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.06
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white.withValues(alpha: 0.25),
      );
      return;
    }
    canvas.drawPath(
      path.shift(Offset(0, size.height * 0.05)),
      Paint()..color = const Color(0xFFD97A00),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF3A6), Color(0xFFFFC400)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.05
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.7),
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

/// Thick rounded progress bar with a glossy fill.
class GameProgressBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  final Color? trackColor;

  const GameProgressBar({
    super.key,
    required this.value,
    this.color = GameColors.mint,
    this.height = 14,
    this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0).toDouble();
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: trackColor ?? Colors.black.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(height),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      padding: const EdgeInsets.all(2),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth * v;
          return Align(
            alignment: Alignment.centerLeft,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: v <= 0 ? 0 : math.max(width, height - 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(height),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [GameColors.lightOf(color, 0.12), color],
                ),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: Container(
                  margin: EdgeInsets.symmetric(
                      horizontal: height * 0.3, vertical: height * 0.12),
                  height: height * 0.22,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(height),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Big title text with a dark outline and a drop shadow.
class OutlinedTitle extends StatelessWidget {
  final String text;
  final double size;
  final List<Color> colors;
  final Color strokeColor;
  final TextAlign textAlign;

  const OutlinedTitle(
    this.text, {
    super.key,
    this.size = 44,
    this.colors = const [Color(0xFFFFF4B0), GameColors.yellow],
    this.strokeColor = const Color(0xFF3B1785),
    this.textAlign = TextAlign.center,
  });

  @override
  Widget build(BuildContext context) {
    final style = GameText.display(size);
    return Stack(
      children: [
        Transform.translate(
          offset: Offset(0, size * 0.08),
          child: Text(
            text,
            textAlign: textAlign,
            style: style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = size * 0.2
                ..strokeJoin = StrokeJoin.round
                ..color = Colors.black.withValues(alpha: 0.35),
            ),
          ),
        ),
        Text(
          text,
          textAlign: textAlign,
          style: style.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = size * 0.18
              ..strokeJoin = StrokeJoin.round
              ..color = strokeColor,
          ),
        ),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ).createShader(bounds),
          child: Text(text, textAlign: textAlign, style: style),
        ),
      ],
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
      icon: Icons.arrow_back_rounded,
      size: 44,
      color: GameColors.panelLight,
      onPressed: onPressed ?? () => Navigator.maybePop(context),
    );
  }
}

/// Scaffold with the game background and a playful header.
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
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                  child: Row(
                    children: [
                      if (showBack) const GameBackButton() else const SizedBox(width: 44),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: OutlinedTitle(title, size: 30),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (actions.isEmpty)
                        const SizedBox(width: 44)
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

/// Lightweight confetti burst. Plays once when inserted into the tree.
class ConfettiBurst extends StatefulWidget {
  final int count;
  final Duration duration;
  final Alignment origin;

  const ConfettiBurst({
    super.key,
    this.count = 90,
    this.duration = const Duration(milliseconds: 2600),
    this.origin = const Alignment(0, -0.2),
  });

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _particles = <_Confetto>[];
  Duration _elapsed = Duration.zero;
  final _notifier = ValueNotifier<double>(0);

  static const _palette = [
    GameColors.yellow,
    GameColors.pink,
    GameColors.cyan,
    GameColors.mint,
    GameColors.orange,
    GameColors.purple,
    Colors.white,
  ];

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    for (var i = 0; i < widget.count; i++) {
      final angle = -math.pi / 2 + (rng.nextDouble() - 0.5) * math.pi * 1.25;
      final speed = 520 + rng.nextDouble() * 680;
      _particles.add(_Confetto(
        velocity: Offset(math.cos(angle), math.sin(angle)) * speed,
        color: _palette[rng.nextInt(_palette.length)],
        size: 6 + rng.nextDouble() * 7,
        spin: (rng.nextDouble() - 0.5) * 14,
        shape: rng.nextInt(3),
        wobble: rng.nextDouble() * math.pi * 2,
      ));
    }
    _ticker = createTicker((elapsed) {
      _elapsed = elapsed;
      _notifier.value = elapsed.inMicroseconds / 1e6;
      if (elapsed > widget.duration) _ticker.stop();
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _notifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ConfettiPainter(
          particles: _particles,
          time: _notifier,
          origin: widget.origin,
          total: widget.duration.inMicroseconds / 1e6,
          elapsed: () => _elapsed.inMicroseconds / 1e6,
        ),
      ),
    );
  }
}

class _Confetto {
  final Offset velocity;
  final Color color;
  final double size;
  final double spin;
  final int shape;
  final double wobble;

  _Confetto({
    required this.velocity,
    required this.color,
    required this.size,
    required this.spin,
    required this.shape,
    required this.wobble,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_Confetto> particles;
  final ValueNotifier<double> time;
  final Alignment origin;
  final double total;
  final double Function() elapsed;

  _ConfettiPainter({
    required this.particles,
    required this.time,
    required this.origin,
    required this.total,
    required this.elapsed,
  }) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = elapsed();
    if (t <= 0) return;
    final start = origin.alongSize(size);
    const gravity = 900.0;
    final fade = (1 - ((t - total * 0.65) / (total * 0.35))).clamp(0.0, 1.0);
    final paint = Paint();
    for (final p in particles) {
      // simple drag so the pieces float down
      final drag = math.exp(-1.6 * t);
      final dist = (1 - drag) / 1.6;
      final pos = start +
          Offset(
            p.velocity.dx * dist + math.sin(t * 6 + p.wobble) * 14,
            p.velocity.dy * dist + 0.5 * gravity * t * t * 0.55,
          );
      if (pos.dy > size.height + 40) continue;
      paint.color = p.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * t);
      switch (p.shape) {
        case 0:
          canvas.drawRect(
            Rect.fromCenter(
                center: Offset.zero, width: p.size, height: p.size * 0.55),
            paint,
          );
        case 1:
          canvas.drawCircle(Offset.zero, p.size * 0.38, paint);
        default:
          canvas.drawPath(_starPath(Offset.zero, p.size * 0.6, p.size * 0.28),
              paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => false;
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
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('$prefix${v.round()}', style: style),
    );
  }
}

/// Full-screen loading state in the game style.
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
                const OutlinedTitle('WRAP MAZE', size: 46),
                const SizedBox(height: 18),
                SizedBox(
                  width: 160,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: const LinearProgressIndicator(
                      minHeight: 10,
                      color: GameColors.yellow,
                      backgroundColor: Color(0x33FFFFFF),
                    ),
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
