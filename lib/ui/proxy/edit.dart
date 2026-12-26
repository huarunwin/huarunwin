// SPDX-License-Identifier: GPL-3.0-only
// FlClash 0.9.7 lib/views/dashboard/edit.dart, adapted 2026-12-27.
// Copyright the FlClash contributors. See assets/licenses/flclash.txt.
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/proxy_layout.dart';
import '../page_components.dart';
import '../theme.dart';

const _swayLoop = Duration(milliseconds: 5120);
const _turnsPerLoop = 20;
const _shiftsPerLoop = (x: 19, y: 18);
const _swayPhaseStep = 1.7;
const _swayTurn = 0.0075;
const _swayShift = 0.1;
const _liftGrowth = 0.1;
const _liftReach = 16.0;
const _badgeSpring = SpringDescription(
  mass: 1,
  stiffness: 619.6,
  damping: 44.8,
);
const _badgeSettle = Duration(milliseconds: 360);

class DashboardEditSway extends AnimatedWidget {
  const DashboardEditSway({
    super.key,
    required Animation<double> sway,
    required this.seed,
    this.strength = 1,
    required this.child,
  }) : super(listenable: sway);

  static const loop = _swayLoop;

  final int seed;
  final double strength;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final loop = (listenable as Animation<double>).value * 2 * math.pi;
    final phase = seed * _swayPhaseStep;
    double swing(int perLoop, int turn) =>
        math.sin(loop * perLoop + phase * turn);
    return Transform.translate(
      offset:
          Offset(swing(_shiftsPerLoop.x, 2), swing(_shiftsPerLoop.y, 3)) *
          (_swayShift * strength),
      child: Transform.rotate(
        angle: swing(_turnsPerLoop, 1) * _swayTurn * strength,
        child: child,
      ),
    );
  }
}

/// A block that is no single card passes no [shape] and casts no shadow.
class DashboardEditLift extends StatelessWidget {
  const DashboardEditLift({
    super.key,
    required this.lift,
    required this.shape,
    required this.child,
  });

  final double lift;
  final ShapeBorder? shape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = this.shape;
    return LayoutBuilder(
      builder: (context, constraints) => Transform.scale(
        scale:
            1 +
            math.min(_liftGrowth, 2 * _liftReach / constraints.maxWidth) * lift,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            PositionedDirectional(
              start: 0,
              top: DashboardEditBadge.overhang,
              end: DashboardEditBadge.overhang,
              bottom: 0,
              child: DecoratedBox(
                decoration: shape == null || lift == 0
                    ? const BoxDecoration()
                    : ShapeDecoration(
                        shape: shape,
                        shadows: [
                          for (final shadow in DashboardShadows.e2(context))
                            shadow.copyWith(
                              color: shadow.color.withValues(
                                alpha: shadow.color.a * lift,
                              ),
                            ),
                        ],
                      ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

abstract final class DashboardShadows {
  static List<BoxShadow> e1(BuildContext context) =>
      Theme.of(context).colorScheme.brightness == Brightness.dark
      ? _e1Dark
      : _e1Light;

  static List<BoxShadow> e2(BuildContext context) =>
      Theme.of(context).colorScheme.brightness == Brightness.dark
      ? _e2Dark
      : _e2Light;

  static BoxShadow _shadow(
    int alpha,
    double y,
    double cssBlur, [
    double spread = 0,
  ]) => BoxShadow(
    color: Color.fromARGB(alpha, 0, 0, 0),
    offset: Offset(0, y),
    blurRadius: _blur(cssBlur),
    spreadRadius: spread,
  );

  static double _blur(double cssBlur) =>
      cssBlur <= 1 ? 0 : (cssBlur / 2 - 0.5) / 0.57735;

  static final _e1Light = [
    _shadow(0x0D, 0.5, 1),
    _shadow(0x0A, 2, 6),
    _shadow(0x17, 12, 32, -6),
  ];

  static final _e1Dark = [_shadow(0x80, 1, 2), _shadow(0x8C, 10, 28, -6)];

  static final _e2Light = [
    _shadow(0x0F, 1, 3),
    _shadow(0x14, 10, 24),
    _shadow(0x38, 32, 64, -12),
  ];

  static final _e2Dark = [_shadow(0x80, 2, 6), _shadow(0xB3, 32, 64, -12)];
}

class DashboardEditRow extends StatelessWidget {
  const DashboardEditRow({super.key, required this.item, required this.onAdd});
  static const gap = 8.0;
  final ProxyCard item;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (icon, description) = switch (item) {
      ProxyCard.status => (Icons.shield_outlined, '当前出站和连接开关'),
      ProxyCard.speed => (Icons.speed_rounded, '上传与下载速度'),
      ProxyCard.mode => (Icons.alt_route_rounded, '规则、全局和直连'),
      ProxyCard.vpn => (Icons.vpn_key_outlined, '接管设备流量'),
      ProxyCard.takeover => (Icons.shuffle_rounded, '系统代理和 TUN'),
      ProxyCard.services => (Icons.dns_outlined, '检查服务可用性'),
      ProxyCard.profiles => (Icons.description_outlined, '查看和切换配置'),
      ProxyCard.groups => (Icons.hub_outlined, '选择节点和测速'),
      ProxyCard.connections => (Icons.lan_outlined, '查看活动连接'),
      ProxyCard.address => (Icons.devices_rounded, '本机网络地址'),
      ProxyCard.memory => (Icons.memory_rounded, '占用与变化趋势'),
      ProxyCard.traffic => (Icons.stacked_line_chart_rounded, '今日上传与下载'),
    };
    return Semantics(
      button: true,
      label: '添加${item.label}',
      onTap: onAdd,
      excludeSemantics: true,
      child: SurfacePanel(
        radius: 22,
        child: InkWell(
          onTap: onAdd,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              spacing: 12,
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: colors.surfaceContainer,
                    shape: surfaceShape(14),
                  ),
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.label,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(
                        description,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                CircleAvatar(
                  radius: 16,
                  backgroundColor: colors.surfaceContainer,
                  child: Icon(
                    Icons.add_rounded,
                    size: 18,
                    color: colors.primary,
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

class DashboardEditBadge extends StatelessWidget {
  const DashboardEditBadge({
    super.key,
    required this.glyph,
    required this.tooltip,
    this.color,
    required this.onPressed,
  });

  static const size = 44.0;
  static const overhang = 6.0;
  static const _disc = 26.0;

  static const room = EdgeInsetsDirectional.only(top: overhang, end: overhang);

  final IconData glyph;
  final String tooltip;
  final Color? color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fill = colorScheme.surfaceContainerHighest;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        onTap: onPressed,
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: size,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPressed,
            child: Container(
              alignment: AlignmentDirectional.topEnd,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.01, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : _badgeSettle,
                curve: const _BadgeCurve(),
                builder: (_, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: fill,
                    shape: const CircleBorder(),
                    shadows: DashboardShadows.e1(context),
                  ),
                  child: SizedBox.square(
                    dimension: _disc,
                    child: Icon(
                      glyph,
                      size: 16,
                      color: color ?? colorScheme.onSurface,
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

class _BadgeCurve extends Curve {
  const _BadgeCurve();

  static final _spring = SpringSimulation(_badgeSpring, 0, 1, 0);

  @override
  double transformInternal(double t) => _spring.x(
    t * _badgeSettle.inMicroseconds / Duration.microsecondsPerSecond,
  );
}
