// SPDX-License-Identifier: GPL-3.0-only
// Adapted 2026-12-27 from FlClash 0.9.7's lib/views/dashboard layout,
// status card and mode controls. See assets/licenses/flclash.txt.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/line_chart.dart' show LineChart;
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/proxy_layout.dart';
import '../../data/proxy_profile.dart';
import '../../data/proxy_services.dart';
import '../../services/proxy_controller.dart';
import '../adaptive_dialog.dart';
import '../page_components.dart';
import '../proxy_dashboard.dart';
import '../theme.dart';
import 'details.dart';
import 'profiles.dart';
import 'status_backdrop.dart';

part 'profile_cards.dart';
part 'service_card.dart';
part 'usage_card.dart';

class AndroidProxyDashboard extends StatefulWidget {
  const AndroidProxyDashboard({
    super.key,
    required this.preferences,
    required this.controller,
  });
  final SharedPreferences preferences;
  final ProxyController controller;

  @override
  State<AndroidProxyDashboard> createState() => _AndroidProxyDashboardState();
}

class _AndroidProxyDashboardState extends State<AndroidProxyDashboard>
    with WidgetsBindingObserver {
  ProxyController get c => widget.controller;
  Timer? _clock;
  bool _visible = false, _resumed = true;
  int _ticks = 0;
  bool get bloom => widget.preferences.getBool('proxy.bloom') ?? true;
  bool get showExit => widget.preferences.getBool('proxy.exitIp') ?? true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.connected.addListener(_connection);
    if (!c.ready) unawaited(c.restore());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  void _connection() {
    if (c.needsExitProbe && showExit && _visible && _resumed) {
      unawaited(c.probe(exit: true));
    }
    unawaited(c.sample(refreshGroups: true));
  }

  void _sync() {
    _clock?.cancel();
    if (!_resumed || !_visible) return;
    unawaited(c.refreshState());
    unawaited(c.loadAddresses());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      _ticks++;
      if (showExit && c.needsExitProbe) unawaited(c.probe(exit: true));
      if (c.running || _ticks % 5 == 0) {
        unawaited(c.sample(refreshGroups: _ticks % 5 == 0));
      }
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    c.connected.removeListener(_connection);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _settings() async {
    var flower = bloom;
    var address = showExit;
    final choice = await showAdaptiveForm<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => AdaptiveDialog(
          title: '状态卡片',
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 14,
              children: [
                SwitchListTile.adaptive(
                  title: const Text('显示出口 IP'),
                  subtitle: const Text('连接后通过当前出站向 Cloudflare 查询。关闭后显示运行时间。'),
                  value: address,
                  onChanged: (value) => change(() => address = value),
                ),
                for (final style in [true, false])
                  _StylePreview(
                    label: style ? '绽放' : '经典',
                    selected: style == flower,
                    onSelect: () => change(() => flower = style),
                    child: _Status(
                      c: c,
                      bloom: style,
                      showExit: address,
                      preview: true,
                      compact: false,
                    ),
                  ),
              ],
            ),
          ),
          actions: DialogActionsRow(
            onCancel: () => Navigator.pop(context),
            confirmLabel: '完成',
            onConfirm: () => Navigator.pop(context, true),
          ),
        ),
      ),
    );
    if (choice != true || !mounted) return;
    await widget.preferences.setBool('proxy.bloom', flower);
    await widget.preferences.setBool('proxy.exitIp', address);
    if (!mounted) return;
    setState(() {});
    if (address && c.running && c.exitIp == null) {
      unawaited(c.probe(exit: true));
    }
  }

  Future<void> _discardDamaged() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('清除损坏的代理配置？'),
        content: const Text('本机保存的全部订阅、节点和选择将被永久删除，之后需要重新导入。应用库和下载文件会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('确认清除'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await c.discardDamaged();
  }

  Future<void> _vpn(bool enabled) async {
    if (!enabled) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('只启动本机代理？'),
          content: const Text(
            '关闭 VPN 后，启动时只在 127.0.0.1:7890 提供 HTTP 和 SOCKS 代理。本机其他应用可以使用该端口，系统流量不会自动接管。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('关闭 VPN'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await c.setVpn(enabled);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = math.max(
        1.0,
        MediaQuery.textScalerOf(context).scale(16) / 16,
      );
      final width = box.maxWidth / scale;
      final grid = width >= 860;
      final desktop = width >= 640;
      final compact =
          width >= 640 &&
          (box.maxHeight / scale < 824 || (grid && width < 1040));
      return ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          return ProxyDashboardView(
            preferences: widget.preferences,
            onSettings: _settings,
            tables: grid
                ? DashboardTables(controller: c, compact: compact)
                : null,
            actions: [
              IconButton(
                tooltip: '管理配置',
                icon: const Icon(Icons.description_outlined),
                onPressed: c.ready ? () => showProfiles(context, c) : null,
              ),
              IconButton(
                tooltip: '状态卡片样式',
                icon: const Icon(Icons.palette_outlined),
                onPressed: _settings,
              ),
            ],
            banner: c.busy
                ? const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(),
                  )
                : c.error == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                        if (!c.ready || c.inactive)
                          TextButton(
                            onPressed: c.restore,
                            child: const Text('重试'),
                          ),
                        if (c.damaged && c.phase == ProxyPhase.off)
                          TextButton(
                            onPressed: _discardDamaged,
                            child: const Text('清除配置'),
                          ),
                      ],
                    ),
                  ),
            cardBuilder: (context, card) => KeyedSubtree(
              key: ValueKey(card),
              child: switch (card) {
                ProxyCard.status => _Status(
                  c: c,
                  bloom: bloom,
                  showExit: showExit,
                  compact: compact,
                ),
                ProxyCard.speed => _Speed(
                  c: c,
                  desktop: desktop,
                  compact: compact,
                ),
                ProxyCard.mode => _Mode(c: c, bar: desktop, compact: compact),
                ProxyCard.profiles => _Profiles(c: c, compact: compact),
                ProxyCard.groups => _Groups(c: c, compact: compact),
                ProxyCard.vpn => SurfacePanel(
                  child: SwitchListTile.adaptive(
                    title: const Text('VPN'),
                    secondary: const Icon(Icons.vpn_key_outlined),
                    value: c.profiles.vpn,
                    subtitle: desktop
                        ? null
                        : Text(
                            c.profiles.vpn ? '接管设备流量' : '仅本机 · 127.0.0.1:7890',
                          ),
                    onChanged: c.phase == ProxyPhase.off && c.ready && !c.busy
                        ? _vpn
                        : null,
                  ),
                ),
                ProxyCard.services => _ServiceCard(
                  c: c,
                  compact: compact,
                  preferences: widget.preferences,
                  onChanged: () {
                    if (mounted) setState(() {});
                  },
                ),
                ProxyCard.takeover => const SizedBox.shrink(),
                ProxyCard.traffic => _UsageCard(
                  c: c,
                  grid: grid,
                  compact: compact,
                ),
                ProxyCard.connections => StreamBuilder<int?>(
                  stream: c.connectionCounts,
                  builder: (context, snapshot) => _Metric(
                    c: c,
                    card: card,
                    compact: compact,
                    count: c.running ? snapshot.data : 0,
                  ),
                ),
                _ => _Metric(c: c, card: card, compact: compact),
              },
            ),
          );
        },
      );
    },
  );
}

class _StylePreview extends StatelessWidget {
  const _StylePreview({
    required this.label,
    required this.selected,
    required this.onSelect,
    required this.child,
  });
  final String label;
  final bool selected;
  final VoidCallback onSelect;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      onTap: onSelect,
      excludeSemantics: true,
      child: InkWell(
        customBorder: surfaceShape(24),
        onTap: onSelect,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 20,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                Text(label, style: Theme.of(context).textTheme.titleSmall),
              ],
            ),
            AbsorbPointer(child: RepaintBoundary(child: child)),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.title,
    required this.child,
    this.action,
    this.onTap,
    this.padding = 20,
  });
  final IconData icon;
  final String title;
  final Widget child;
  final Widget? action;
  final VoidCallback? onTap;
  final double padding;

  @override
  Widget build(BuildContext context) => SurfacePanel(
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                ?action,
              ],
            ),
            child,
          ],
        ),
      ),
    ),
  );
}

String _uptime(int seconds) => [
  seconds ~/ 3600,
  seconds ~/ 60 % 60,
  seconds % 60,
].map((v) => v.toString().padLeft(2, '0')).join(':');

class _Status extends StatelessWidget {
  const _Status({
    required this.c,
    required this.bloom,
    required this.showExit,
    required this.compact,
    this.preview = false,
  });
  final ProxyController c;
  final bool bloom, showExit, compact, preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final end = compact
        ? 20.0
        : bloom
        ? 18.0
        : 16.0;
    final size = compact
        ? 84.0
        : bloom
        ? 100.0
        : 88.0;
    final title = c.inactive
        ? '配置未生效'
        : c.running && !c.profiles.vpn
        ? '本机代理'
        : c.phase.label;
    final hero = showExit
        ? preview
              ? '203.0.113.1'
              : c.checkingExit
              ? '检测中…'
              : c.exitIp ?? '—'
        : _uptime(c.uptime);
    final start = c.phase == ProxyPhase.off;
    final canPress =
        !preview && c.ready && !c.busy && c.phase != ProxyPhase.stopping;
    return SurfacePanel(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: bloom
                ? GlowBackdrop(
                    running: c.running,
                    centerFromEnd: end + size / 2,
                    buttonSize: size,
                  )
                : ClassicBackdrop(running: c.running, center: end + size / 2),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: compact ? 160 : 168),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      18,
                      0,
                      18,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [
                        Row(
                          spacing: 7,
                          children: [
                            if (c.uncertain)
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 19,
                                color: colors.error,
                              )
                            else if (c.changing)
                              const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              Icon(
                                c.running
                                    ? Icons.shield_rounded
                                    : Icons.shield_outlined,
                                size: 19,
                                color: c.running
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                            Flexible(
                              child: Text(
                                title,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        InkWell(
                          onTap: !preview && c.running && showExit
                              ? () => c.probe(exit: true)
                              : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (showExit)
                                Text(
                                  [
                                    '出口 IP',
                                    if (!preview) ?c.region,
                                  ].join(' · '),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  hero,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: preview || c.busy || !c.ready
                              ? null
                              : () => c.current == null
                                    ? editProfile(context, c)
                                    : c.groups.isNotEmpty &&
                                          c.profiles.mode != ProxyMode.direct
                                    ? showGroups(
                                        context,
                                        c,
                                        c.groups.first.name,
                                      )
                                    : showProfiles(context, c),
                          child: Row(
                            spacing: 5,
                            children: [
                              Flexible(
                                child: Text(
                                  c.outbound ?? c.current?.name ?? '添加配置',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: colors.primary,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsetsDirectional.only(end: end),
                  child: StatusPower(
                    size: size,
                    running: c.running,
                    bloom: bloom,
                    label: start
                        ? '启动代理'
                        : c.uncertain
                        ? '重试断开'
                        : c.changing
                        ? '取消连接'
                        : '断开代理',
                    onTap: canPress
                        ? () {
                            if (start && c.inactive) {
                              showProfiles(context, c);
                            } else if (start && c.current == null) {
                              editProfile(context, c);
                            } else {
                              c.toggle();
                            }
                          }
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Speed extends StatelessWidget {
  const _Speed({required this.c, this.desktop = false, this.compact = false});
  final ProxyController c;
  final bool desktop, compact;

  @override
  Widget build(BuildContext context) {
    final pair = Row(
      spacing: desktop ? 8 : 10,
      crossAxisAlignment: desktop
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        for (final upload in [true, false])
          Expanded(
            child: _SpeedTile(
              c: c,
              upload: upload,
              desktop: desktop,
              compact: compact,
            ),
          ),
      ],
    );
    return desktop
        ? IntrinsicHeight(child: pair)
        : _Card(icon: Icons.speed_rounded, title: '网络速度', child: pair);
  }
}

class _SpeedTile extends StatelessWidget {
  const _SpeedTile({
    required this.c,
    required this.upload,
    required this.desktop,
    required this.compact,
  });
  final ProxyController c;
  final bool upload, desktop, compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final values = [
      for (final sample in c.history) upload ? sample.up : sample.down,
    ];
    final rate = c.running ? c.traffic[upload ? 'up' : 'down'] : null;
    final total = c.running
        ? c.traffic[upload ? 'totalUp' : 'totalDown']
        : null;
    final peak = values.isEmpty ? null : values.reduce(math.max);
    final parts = byteSize(rate).split(' ');
    final small = theme.textTheme.labelMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    // Reserve the plot below the totals, including at larger text scales.
    final plotHeight = desktop ? (compact ? 60.0 : 82.0) : 36.0;
    final tile = SurfacePanel(
      radius: desktop ? 32 : 22,
      child: Stack(
        children: [
          if (values.isNotEmpty)
            Positioned(
              left: -2,
              right: -2,
              bottom: -2,
              height: plotHeight,
              child: LineChart.monotone(
                key: ValueKey(upload ? 'proxy-upload' : 'proxy-download'),
                values: [for (final value in values) value.toDouble()],
                revision: c.historyRevision,
                capacity: ProxyController.historyLength,
                minScale: 8192,
                color: upload
                    ? Color.alphaBlend(
                        colors.primary.withValues(alpha: .45),
                        colors.surfaceContainerLow,
                      )
                    : colors.primary,
              ),
            ),
          Padding(
            padding: desktop
                ? EdgeInsets.fromLTRB(20, compact ? 16 : 20, 20, plotHeight + 2)
                : EdgeInsets.fromLTRB(16, 14, 16, plotHeight + 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: desktop ? 8 : 4,
                  children: [
                    Icon(
                      upload
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: desktop ? 18 : 16,
                      color: upload ? colors.onSurfaceVariant : colors.primary,
                    ),
                    Flexible(
                      flex: desktop ? 0 : 1,
                      child: Text(
                        upload ? '上传' : '下载',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: desktop
                            ? theme.textTheme.titleMedium
                            : theme.textTheme.labelLarge,
                      ),
                    ),
                    if (desktop)
                      Expanded(
                        child: Text(
                          '峰值 ${byteSize(peak)}/s',
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: desktop ? (compact ? 6 : 10) : 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: parts.first,
                          style:
                              (desktop
                                      ? (compact
                                            ? theme.textTheme.headlineMedium
                                            : theme.textTheme.displaySmall)
                                      : theme.textTheme.headlineSmall)
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                        ),
                        TextSpan(
                          text: ' ${parts.length > 1 ? parts.last : 'KB'}/s',
                          style: small,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '累计 ${byteSize(total)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: small,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (desktop) return tile;
    return LayoutBuilder(
      builder: (_, box) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxWidth / 1.45),
        child: tile,
      ),
    );
  }
}

class _Mode extends StatelessWidget {
  const _Mode({required this.c, required this.bar, required this.compact});
  final ProxyController c;
  final bool bar, compact;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final choices = c.current == null
        ? ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: bar ? (compact ? 40 : 48) : 52,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('未添加配置，所有流量将直连'),
            ),
          )
        : Row(
            spacing: 4,
            children: [
              for (final mode in ProxyMode.values)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final selected = c.profiles.mode == mode;
                      final fg = selected ? colors.onPrimary : colors.onSurface;
                      final radius = BorderRadius.horizontal(
                        left: Radius.circular(mode == ProxyMode.rule ? 26 : 12),
                        right: Radius.circular(
                          mode == ProxyMode.direct ? 26 : 12,
                        ),
                      );
                      return Semantics(
                        selected: selected,
                        button: true,
                        child: AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          decoration: BoxDecoration(
                            color: selected
                                ? colors.primary
                                : colors.surfaceContainer,
                            borderRadius: radius,
                          ),
                          child: InkWell(
                            borderRadius: radius,
                            onTap: c.busy || selected
                                ? null
                                : () => c.setMode(mode),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: bar ? (compact ? 40 : 48) : 52,
                              ),
                              child: Flex(
                                direction: bar
                                    ? Axis.horizontal
                                    : Axis.vertical,
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                spacing: bar ? 6 : 2,
                                children: [
                                  Icon(
                                    switch (mode) {
                                      ProxyMode.rule => Icons.rule_rounded,
                                      ProxyMode.global => Icons.public_rounded,
                                      ProxyMode.direct =>
                                        Icons.my_location_rounded,
                                    },
                                    size: 18,
                                    color: fg,
                                  ),
                                  Text(
                                    mode.label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(color: fg),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
    return bar
        ? SurfacePanel(
            radius: 32,
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
            child: Row(
              spacing: 12,
              children: [
                Icon(
                  Icons.alt_route_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                Text('出站模式', style: Theme.of(context).textTheme.titleMedium),
                Expanded(child: choices),
              ],
            ),
          )
        : _Card(icon: Icons.alt_route_rounded, title: '出站模式', child: choices);
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.c,
    required this.card,
    required this.compact,
    this.count,
  });
  final ProxyController c;
  final ProxyCard card;
  final bool compact;
  final int? count;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final memory = c.stats['rss'] as int?;
    final (icon, value, sub) = switch (card) {
      ProxyCard.address => (
        Icons.devices_rounded,
        c.addresses.firstOrNull ?? '—',
        '查看地址',
      ),
      ProxyCard.connections => (
        Icons.lan_outlined,
        count?.toString() ?? '—',
        '查看连接',
      ),
      ProxyCard.memory => (
        Icons.memory_rounded,
        byteSize(memory == 0 ? null : memory),
        '应用内存',
      ),
      _ => throw StateError('Unexpected metric'),
    };
    return _Card(
      icon: icon,
      title: card.label,
      padding: compact ? 16 : 20,
      action: card == ProxyCard.address
          ? IconButton(
              tooltip: '复制内网 IP',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: c.addresses.isEmpty
                  ? null
                  : () async {
                      var message = '已复制内网 IP';
                      try {
                        await Clipboard.setData(
                          ClipboardData(text: c.addresses.first),
                        );
                      } on PlatformException {
                        message = '复制失败，请打开卡片手动复制';
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(message)));
                      }
                    },
            )
          : null,
      onTap: () async {
        switch (card) {
          case ProxyCard.connections:
            await showConnections(context, c);
          default:
            if (card == ProxyCard.address) await c.loadAddresses();
            if (!context.mounted) return;
            await showAdaptiveForm<void>(
              context: context,
              builder: (dialog) => ListenableBuilder(
                listenable: c,
                builder: (context, _) => AdaptiveDialog(
                  title: card.label,
                  content: SizedBox(
                    width: 400,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        if (card == ProxyCard.address) ...[
                          if (c.addresses.isEmpty) const Text('暂无可用地址'),
                          for (final address in c.addresses)
                            SelectableText(address),
                        ],
                        if (card == ProxyCard.memory) ...[
                          Text('进程驻留内存 · ${byteSize(c.stats['rss'])}'),
                          SizedBox(
                            height: 100,
                            child: LineChart.monotone(
                              values: [
                                for (final bytes in c.memoryHistory)
                                  bytes.toDouble(),
                              ],
                              revision: c.memoryRevision,
                              capacity: ProxyController.historyLength,
                              minScale: 8192,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () async {
                              try {
                                await c.releaseMemory();
                              } on PlatformException {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('未能释放内存')),
                                  );
                                }
                              }
                            },
                            child: const Text('释放内存'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  actions: FilledButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('完成'),
                  ),
                ),
              ),
            );
        }
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            sub,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
