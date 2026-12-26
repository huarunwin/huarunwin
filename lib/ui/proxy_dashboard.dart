// SPDX-License-Identifier: GPL-3.0-only
// FlClash 0.9.7 dashboard/layout adapted 2026-12-27. See assets/licenses/flclash.txt.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/proxy_layout.dart';
import 'adaptive_dialog.dart';
import 'page_components.dart';
import 'proxy/edit.dart';
import 'proxy/flow.dart';
import 'proxy/flow_layout.dart';
import 'theme.dart';

class ProxyDashboardView extends StatefulWidget {
  const ProxyDashboardView({
    super.key,
    required this.preferences,
    required this.cardBuilder,
    this.actions = const [],
    this.banner,
    this.tables,
    this.onSettings,
  });

  final SharedPreferences preferences;
  final List<Widget> actions;
  final Widget? banner;
  final Widget? tables;
  final VoidCallback? onSettings;
  final Widget Function(BuildContext, ProxyCard) cardBuilder;

  @override
  State<ProxyDashboardView> createState() => _ProxyDashboardViewState();
}

class _ProxyDashboardViewState extends State<ProxyDashboardView> {
  // A resize can switch between two separate saved layouts mid-edit.
  final _drafts = <bool, List<ProxyCard>>{};
  bool _editing = false;
  bool _saving = false;

  void _cancel() {
    if (_saving) return;
    setState(() {
      _editing = false;
      _drafts.clear();
    });
  }

  Future<void> _finish(bool android) async {
    if (_saving) return;
    setState(() => _saving = true);
    var saved = true;
    try {
      for (final entry in _drafts.entries.toList()) {
        final layout = ProxyLayout(android: android, grid: entry.key);
        if (!await layout.save(widget.preferences, entry.value)) saved = false;
      }
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (saved) {
        _editing = false;
        _drafts.clear();
      }
    });
    if (!saved) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('卡片布局未能保存到本机，请重试')));
    }
  }

  Future<void> _replace(
    ProxyLayout layout,
    List<ProxyCard> cards,
    ProxyCard card,
  ) async {
    final selection = await showAdaptiveForm<ProxyCard>(
      context: context,
      builder: (dialog) => AdaptiveDialog(
        title: '替换${card.label}',
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              for (final option in layout.options.where(
                (c) => !cards.contains(c),
              ))
                Semantics(
                  button: true,
                  label: '替换为${option.label}',
                  child: InkWell(
                    key: ValueKey('replace-${option.name}'),
                    customBorder: surfaceShape(20),
                    onTap: () => Navigator.pop(dialog, option),
                    child: ExcludeSemantics(
                      child: AbsorbPointer(
                        child: widget.cardBuilder(dialog, option),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('取消'),
        ),
      ),
    );
    if (!mounted || !_editing || selection == null) return;
    setState(() {
      _drafts[true] = [...cards]..[cards.indexOf(card)] = selection;
    });
  }

  Widget _fixedCard(ProxyCard card) {
    final child = widget.cardBuilder(context, card);
    if (!_editing) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        ExcludeSemantics(child: AbsorbPointer(child: child)),
        if (card == ProxyCard.status && widget.onSettings != null)
          PositionedDirectional(
            top: 6,
            end: 6,
            child: DashboardEditBadge(
              glyph: Icons.tune_rounded,
              tooltip: '状态卡片样式',
              onPressed: widget.onSettings,
            ),
          ),
      ],
    );
  }

  Widget _row(
    List<ProxyCard> cards,
    DashboardRowHeights heights, {
    double? remaining,
  }) {
    final height = cards.map(heights.of).reduce(math.max);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: math.max(height, remaining ?? 0)),
      child: IntrinsicHeight(
        child: Row(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final card in cards)
              Expanded(child: RepaintBoundary(child: _fixedCard(card))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = math.max(
        1.0,
        MediaQuery.textScalerOf(context).scale(16) / 16,
      );
      final width = constraints.maxWidth / scale;
      final layout = ProxyLayout(
        android: defaultTargetPlatform == TargetPlatform.android,
        grid: width >= 860,
      );
      final cards = _drafts[layout.grid] ?? layout.read(widget.preferences);
      final single = width < 640;
      final side = math.max(
        single ? 16.0 : 24.0,
        (constraints.maxWidth - (single ? 560 : 1784) * scale) / 2,
      );
      final heights = DashboardRowHeights(
        compact:
            constraints.maxHeight / scale < 824 ||
            (layout.grid && width < 1040),
        scale: scale,
      );
      final bottom = PageBottomInset.of(context) + 16;
      final top = PageSafeArea.topInsetOf(context) + (single ? 16 : 32);
      final active = TickerMode.valuesOf(context).enabled;
      final header = Padding(
        padding: EdgeInsets.fromLTRB(side, top, side, 0),
        child: _editing
            ? Row(
                children: [
                  TextButton(
                    onPressed: _saving ? null : _cancel,
                    child: const Text('取消'),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '恢复默认布局',
                    icon: const Icon(Icons.restart_alt_rounded),
                    onPressed: _saving
                        ? null
                        : () => setState(
                            () => _drafts[layout.grid] = layout.defaults,
                          ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : () => _finish(layout.android),
                    child: const Text('完成'),
                  ),
                ],
              )
            : PageHeader(
                title: '代理',
                actions: [
                  ...widget.actions,
                  IconButton(
                    tooltip: '编辑仪表盘',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: () => setState(() => _editing = true),
                  ),
                ],
              ),
      );
      final fixed = EdgeInsets.symmetric(horizontal: side);
      return PopScope(
        canPop: !_editing || !active,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && active && _editing) _cancel();
        },
        child: CustomScrollView(
          key: const PageStorageKey('proxy-dashboard'),
          slivers: [
            if (_editing)
              PinnedHeaderSliver(
                child: ColoredBox(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: header,
                  ),
                ),
              )
            else
              SliverToBoxAdapter(child: header),
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.banner case final banner?)
                    Padding(padding: fixed, child: banner),
                  if (layout.grid) ...[
                    Padding(
                      padding: fixed,
                      child: _row([ProxyCard.status, ProxyCard.speed], heights),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: fixed,
                      child: _row([
                        ProxyCard.mode,
                        layout.android ? ProxyCard.vpn : ProxyCard.takeover,
                      ], heights),
                    ),
                    const SizedBox(height: 8 - DashboardEditBadge.overhang),
                  ],
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      side,
                      0,
                      side - DashboardEditBadge.overhang,
                      layout.grid ? 8 : bottom,
                    ),
                    child: IgnorePointer(
                      ignoring: _saving,
                      child: DashboardFlow(
                        layout: layout,
                        widgets: cards,
                        heights: heights,
                        gap: 8,
                        twoColumns: !single && !layout.grid,
                        editing: _editing,
                        revealPadding: EdgeInsets.only(
                          top: top + 64,
                          bottom: bottom,
                        ),
                        onSettings: widget.onSettings,
                        onReplace: (card) => _replace(layout, cards, card),
                        onChanged: (items) =>
                            setState(() => _drafts[layout.grid] = items),
                        cardBuilder: widget.cardBuilder,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (layout.grid)
              SliverLayoutBuilder(
                builder: (context, box) {
                  // The title and any error banner count towards the space used.
                  // Do not nest independently scrolling tables in a short page.
                  final room =
                      box.viewportMainAxisExtent -
                      box.precedingScrollExtent -
                      bottom;
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(side, 0, side, bottom),
                      child:
                          widget.tables != null && room >= heights.tableMinimum
                          ? SizedBox(
                              height: room,
                              child: IgnorePointer(
                                ignoring: _editing,
                                child: widget.tables,
                              ),
                            )
                          : _row(
                              [ProxyCard.connections, ProxyCard.groups],
                              heights,
                              remaining: room,
                            ),
                    ),
                  );
                },
              ),
          ],
        ),
      );
    },
  );
}

// Only used by the opt-in debug preview. No traffic or connection is simulated.
Widget previewProxyCard(BuildContext context, ProxyCard card) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final (icon, detail) = switch (card) {
    ProxyCard.status => (Icons.shield_outlined, '布局预览，尚未接入代理服务'),
    ProxyCard.speed => (Icons.speed_rounded, null),
    ProxyCard.mode => (Icons.alt_route_rounded, '暂无可用配置'),
    ProxyCard.vpn => (Icons.vpn_key_outlined, '未启用'),
    ProxyCard.takeover => (Icons.shuffle_rounded, '系统代理和 TUN 均未启用'),
    ProxyCard.services => (Icons.dns_outlined, '未启动'),
    ProxyCard.profiles => (Icons.description_outlined, '尚未导入配置'),
    ProxyCard.groups => (Icons.hub_outlined, '暂无可用策略组'),
    ProxyCard.connections => (Icons.lan_outlined, '—'),
    ProxyCard.address => (Icons.devices_rounded, '—'),
    ProxyCard.memory => (Icons.memory_rounded, '—'),
    ProxyCard.traffic => (Icons.stacked_line_chart_rounded, '今日  —'),
  };
  final status = card == ProxyCard.status;
  return SurfacePanel(
    key: ValueKey(card),
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: status
            ? RadialGradient(
                center: const Alignment(.72, 0),
                radius: 1.15,
                colors: [
                  colors.primary.withValues(alpha: .16),
                  colors.primary.withValues(alpha: 0),
                ],
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 12,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Icon(icon, size: 20, color: colors.onSurfaceVariant),
                      Expanded(
                        child: Text(
                          card.label,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  else
                    _previewSpeeds(theme),
                ],
              ),
            ),
            if (status)
              CircleAvatar(
                radius: 44,
                backgroundColor: colors.surfaceContainerLow,
                child: Icon(
                  Icons.power_settings_new_rounded,
                  color: colors.outline,
                  size: 36,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

Widget _previewSpeeds(ThemeData theme) => Row(
  spacing: 10,
  children: [
    for (final upload in [true, false])
      Expanded(
        child: SurfacePanel(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    upload
                        ? Icons.arrow_upward_rounded
                        : Icons.arrow_downward_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  Text(upload ? '上传' : '下载', style: theme.textTheme.labelLarge),
                ],
              ),
              Text('— KB/s', style: theme.textTheme.titleLarge),
            ],
          ),
        ),
      ),
  ],
);
