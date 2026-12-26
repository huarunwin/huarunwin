// SPDX-License-Identifier: GPL-3.0-only
// FlClash 0.9.7, lib/views/dashboard/widgets/{status_backdrop,current_outbound_toggle}.dart.
// Adapted 2026-12-27 for the host theme and reduced motion. See assets/licenses/flclash.txt.
import 'dart:math' as math;
import 'dart:ui' show clampDouble, lerpDouble;

import 'package:material_ui/material_ui.dart' hide MaterialShapes;
import 'package:prism_ui/shapes/shapes.dart'
    show
        MaterialShapes,
        Morph,
        MorphToPathExtension,
        RoundedPolygonToPathExtension;

const _glowSpan = Duration(milliseconds: 700);
const _glowTint = Duration(milliseconds: 450);
const _glowClose = Duration(milliseconds: 420);
const _glowCurve = Cubic(0.2, 0.9, 0.3, 1);

const _restRing = 8.0;

const _degree = math.pi / 180;

final _glowMorph = Morph(MaterialShapes.circle, MaterialShapes.cookie6Sided);

/// The bloom style's light: a disc that turns into a six-lobed cookie on start.
class GlowBackdrop extends StatefulWidget {
  const GlowBackdrop({
    super.key,
    required this.running,
    required this.centerFromEnd,
    required this.buttonSize,
  });

  final bool running;
  final double buttonSize;

  /// How far the button's center stands from the card's end edge.
  final double centerFromEnd;

  @override
  State<GlowBackdrop> createState() => _GlowBackdropState();
}

class _GlowBackdropState extends State<GlowBackdrop>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    value: widget.running ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller
      ..duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : _glowSpan
      ..reverseDuration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : _glowClose;
  }

  @override
  void didUpdateWidget(GlowBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.running != widget.running) {
      widget.running ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _GlowPainter(
          time: _controller,
          color: colorScheme.primary,
          strength: colorScheme.brightness == Brightness.dark ? 1.4 : 1,
          centerFromEnd: widget.centerFromEnd,
          rest: widget.buttonSize * 0.92 + 2 * _restRing,
          textDirection: Directionality.of(context),
        ),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter({
    required this.time,
    required this.color,
    required this.strength,
    required this.centerFromEnd,
    required this.rest,
    required this.textDirection,
  }) : super(repaint: time);

  static const _openExtent = 1.4;
  static const _openShift = -0.064;
  static const _restTurn = -88 * _degree;
  static const _openTurn = -28 * _degree;
  static const _restCenter = 0.2;
  static const _restEdge = 0.1;
  static const _openCenter = 0.16;
  static const _openEdge = 0.03;

  final Animation<double> time;
  final Color color;
  final double strength;
  final double centerFromEnd;
  final double rest;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final tint = clampDouble(
      time.value * _glowSpan.inMicroseconds / _glowTint.inMicroseconds,
      0,
      1,
    );
    final open = _glowCurve.transform(time.value);
    final rtl = textDirection == TextDirection.rtl;
    final paint = Paint()
      ..shader = RadialGradient(
        radius: 0.5,
        colors: [
          color.withValues(
            alpha: strength * lerpDouble(_restCenter, _openCenter, tint)!,
          ),
          color.withValues(
            alpha: strength * lerpDouble(_restEdge, _openEdge, tint)!,
          ),
        ],
      ).createShader(const Rect.fromLTWH(0, 0, 1, 1));
    canvas
      ..save()
      ..translate(
        rtl ? centerFromEnd : size.width - centerFromEnd,
        size.height / 2,
      )
      ..scale(rtl ? -1 : 1, 1)
      ..translate(_openShift * size.height * open, 0)
      ..rotate(lerpDouble(_restTurn, _openTurn, open)!)
      ..scale(lerpDouble(rest, _openExtent * size.height, open)!)
      ..translate(-0.5, -0.5)
      ..drawPath(_glowMorph.toPath(progress: open), paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strength != strength ||
      oldDelegate.centerFromEnd != centerFromEnd ||
      oldDelegate.rest != rest ||
      oldDelegate.textDirection != textDirection;
}

final _startMorph = Morph(MaterialShapes.circle, MaterialShapes.cookie9Sided);

Path _morphPath(double progress) => _startMorph.toPath(progress: progress);

double _morphTurn(double progress) => progress * 2 * math.pi / 9;

class _MorphPainter extends CustomPainter {
  const _MorphPainter({
    required this.progress,
    required this.color,
    required this.shadow,
    required this.ring,
  });

  static const _shadowOffset = Offset(0, 6);
  static const _shadowBlur = 14.0;

  final double progress;
  final Color color;
  final Color shadow;
  final BorderSide? ring;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _morphPath(progress);
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..rotate(_morphTurn(progress))
      ..scale(size.width, size.height)
      ..translate(-0.5, -0.5);
    if (shadow.a > 0) {
      canvas
        ..save()
        ..translate(
          _shadowOffset.dx / size.width,
          _shadowOffset.dy / size.height,
        )
        ..drawPath(
          path,
          Paint()
            ..color = shadow
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              _shadowBlur / 2 / size.width,
            ),
        )
        ..restore();
    }
    canvas.drawPath(path, Paint()..color = color);
    if (ring case final ring?) {
      strokeUnitShape(canvas, path, size.width, ring);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MorphPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.shadow != shadow ||
      oldDelegate.ring != ring;
}

const _bloomSpan = Duration(milliseconds: 500);
const _discDelay = Duration(milliseconds: 40);
const _closeDuration = Duration(milliseconds: 420);
const _bloomCurve = Cubic(0.3, 1.25, 0.5, 1);

final _bloomDuration = _bloomSpan + _discDelay;

// How far through its own opening a layer that waits [delay] is at [time].
double _layerAt(double time, [Duration delay = Duration.zero]) {
  final elapsed = time * _bloomDuration.inMicroseconds - delay.inMicroseconds;
  return _bloomCurve.transform(
    clampDouble(elapsed / _bloomSpan.inMicroseconds, 0, 1),
  );
}

class _BloomPainter extends CustomPainter {
  const _BloomPainter({
    required this.cookie,
    required this.disc,
    required this.color,
    required this.discColor,
    required this.ring,
  });

  static const cookieSize = 1.1;
  static const _discSize = 0.66;

  static const _discShadow = Color(0x29000000);
  static const _discShadowOffset = Offset(0, 2);
  static const _discShadowSigma = 3.0;

  final double cookie;
  final double disc;
  final Color color;
  final Color discColor;
  final BorderSide? ring;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final path = _morphPath(cookie);
    final extent = size.width * lerpDouble(0.92, cookieSize, cookie)!;
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(_morphTurn(cookie))
      ..scale(extent)
      ..translate(-0.5, -0.5)
      ..drawPath(path, Paint()..color = color);
    if (ring != null) {
      strokeUnitShape(canvas, path, extent, ring!);
    }
    canvas.restore();
    if (disc > 0) {
      final radius = size.width * _discSize / 2 * disc;
      canvas
        ..drawCircle(
          center + _discShadowOffset * disc,
          radius,
          Paint()
            ..color = _discShadow
            ..maskFilter = const MaskFilter.blur(
              BlurStyle.normal,
              _discShadowSigma,
            ),
        )
        ..drawCircle(center, radius, Paint()..color = discColor);
    }
  }

  @override
  bool shouldRepaint(_BloomPainter oldDelegate) =>
      oldDelegate.cookie != cookie ||
      oldDelegate.disc != disc ||
      oldDelegate.color != color ||
      oldDelegate.discColor != discColor ||
      oldDelegate.ring != ring;
}

void strokeUnitShape(Canvas canvas, Path path, double extent, BorderSide ring) {
  canvas.drawPath(
    path,
    Paint()
      ..color = ring.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = ring.width / extent,
  );
}

class StatusPower extends StatelessWidget {
  const StatusPower({
    super.key,
    required this.running,
    required this.bloom,
    required this.label,
    required this.onTap,
    required this.size,
  });
  final bool running, bloom;
  final VoidCallback? onTap;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final disabled = MediaQuery.disableAnimationsOf(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        enabled: onTap != null,
        child: InkResponse(
          onTap: onTap,
          radius: size / 2,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: running ? 1 : 0),
            duration: disabled
                ? Duration.zero
                : bloom
                ? (running ? _bloomDuration : _closeDuration)
                : const Duration(milliseconds: 450),
            builder: (context, value, _) {
              final disc = _layerAt(value, _discDelay);
              final progress = running
                  ? Curves.easeOutBack.transform(value)
                  : Curves.easeOutCubic.transform(value);
              return CustomPaint(
                painter: bloom
                    ? _BloomPainter(
                        cookie: _layerAt(value),
                        disc: disc,
                        color: colors.primary,
                        discColor: colors.surfaceContainerLow,
                        ring: null,
                      )
                    : _MorphPainter(
                        progress: progress,
                        color: colors.primary,
                        shadow: colors.primary.withValues(alpha: .3),
                        ring: null,
                      ),
                child: SizedBox.square(
                  dimension: size,
                  child: Icon(
                    bloom
                        ? Icons.power_settings_new_rounded
                        : (running
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded),
                    size: size * (bloom ? .26 : .34),
                    color: bloom
                        ? Color.lerp(
                            colors.onPrimary,
                            colors.primary,
                            clampDouble(disc / .6, 0, 1),
                          )
                        : colors.onPrimary,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class ClassicBackdrop extends StatelessWidget {
  const ClassicBackdrop({
    super.key,
    required this.running,
    required this.center,
  });
  final bool running;
  final double center;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: running ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 450),
      curve: Curves.easeOutBack,
      builder: (_, progress, _) => CustomPaint(
        painter: _ClassicPainter(
          center,
          progress,
          Color.lerp(
            colors.surfaceContainer,
            Color.alphaBlend(
              colors.primary.withValues(alpha: .1),
              colors.surfaceContainerLow,
            ),
            progress.clamp(0, 1),
          )!,
        ),
      ),
    );
  }
}

class _ClassicPainter extends CustomPainter {
  const _ClassicPainter(this.center, this.progress, this.color);
  final double center, progress;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width - center, size.height / 2)
      ..rotate(progress * math.pi / 6)
      ..scale(240 * (1 + .12 * progress))
      ..translate(-.5, -.5)
      ..drawPath(MaterialShapes.cookie12Sided.toPath(), Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(_ClassicPainter oldDelegate) =>
      oldDelegate.center != center ||
      oldDelegate.progress != progress ||
      oldDelegate.color != color;
}
