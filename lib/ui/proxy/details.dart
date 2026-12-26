import 'package:material_ui/material_ui.dart';

import '../../data/proxy_profile.dart';
import '../../services/proxy_controller.dart';
import '../adaptive_dialog.dart';
import '../page_components.dart';
import '../theme.dart';
import 'profiles.dart';

String delayLabel(int? delay) => switch (delay) {
  null => '测速',
  -1 => '超时',
  <= 0 => '失败',
  _ => '$delay ms',
};

Future<void> showGroups(
  BuildContext context,
  ProxyController controller, [
  String? group,
]) => showAdaptiveForm<void>(
  context: context,
  builder: (_) => _GroupPicker(controller: controller, initial: group),
);

class _GroupPicker extends StatefulWidget {
  const _GroupPicker({required this.controller, this.initial});
  final ProxyController controller;
  final String? initial;

  @override
  State<_GroupPicker> createState() => _GroupPickerState();
}

class _GroupPickerState extends State<_GroupPicker> {
  late String? selected = widget.initial;
  String search = '';
  bool fastest = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final groups = c.groups;
        final group =
            groups.where((g) => g.name == selected).firstOrNull ??
            groups.firstOrNull;
        final nodes =
            group?.nodes
                .where((name) => name.toLowerCase().contains(search))
                .toList() ??
            [];
        if (fastest) {
          int rank(String node) =>
              (c.delays[node] ?? 0) > 0 ? c.delays[node]! : 1 << 30;
          nodes.sort((a, b) => rank(a).compareTo(rank(b)));
        }
        return AdaptiveDialog(
          title: '策略组',
          scrollable: false,
          content: SizedBox(
            width: 540,
            height: 540,
            child: Column(
              spacing: 10,
              children: [
                if (groups.isNotEmpty)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 8,
                      children: [
                        for (final entry in groups)
                          ChoiceChip(
                            label: Text(entry.name),
                            selected: group == entry,
                            showCheckmark: false,
                            onSelected: (_) =>
                                setState(() => selected = entry.name),
                          ),
                      ],
                    ),
                  ),
                TextField(
                  decoration: InputDecoration(
                    hintText: '搜索节点',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      tooltip: fastest ? '原始顺序' : '按延迟排序',
                      icon: Icon(
                        fastest
                            ? Icons.sort_by_alpha_rounded
                            : Icons.speed_rounded,
                      ),
                      onPressed: () => setState(() => fastest = !fastest),
                    ),
                  ),
                  onChanged: (value) =>
                      setState(() => search = value.trim().toLowerCase()),
                ),
                if (c.error case final error?)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                Expanded(
                  child: nodes.isEmpty
                      ? const Center(child: Text('没有匹配的节点'))
                      : ListView.builder(
                          key: ValueKey(group?.name),
                          itemCount: nodes.length,
                          itemBuilder: (context, index) {
                            final name = nodes[index];
                            final current = name == group?.now;
                            return ListTile(
                              selected: current,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                current
                                    ? Icons.check_circle_rounded
                                    : Icons.circle_outlined,
                              ),
                              title: Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                c.types[name] ?? '策略组',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: TextButton(
                                onPressed: c.testing.contains(name)
                                    ? null
                                    : () => c.testNodes([name]),
                                child: Text(
                                  c.testing.contains(name)
                                      ? '测速中'
                                      : delayLabel(c.delays[name]),
                                ),
                              ),
                              onTap:
                                  group == null || !group.selectable || c.busy
                                  ? null
                                  : () async {
                                      if (await c.pick(group.name, name) &&
                                          context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭'),
              ),
              FilledButton.icon(
                onPressed: nodes.isEmpty || c.testing.isNotEmpty
                    ? null
                    : () => c.testNodes(nodes),
                icon: const Icon(Icons.speed_rounded),
                label: const Text('批量测速'),
              ),
            ],
          ),
        );
      },
    );
  }
}

Future<void> showConnections(BuildContext context, ProxyController c) =>
    showAdaptiveForm<void>(
      context: context,
      builder: (_) => _Connections(controller: c),
    );

class _Connections extends StatefulWidget {
  const _Connections({required this.controller});
  final ProxyController controller;

  @override
  State<_Connections> createState() => _ConnectionsState();
}

class _ConnectionsState extends State<_Connections> {
  late Future<List<ProxyJson>> entries = widget.controller.connections();
  String query = '';
  bool working = false;

  void refresh() => setState(() => entries = widget.controller.connections());

  Future<void> close(String? id) async {
    if (id == null &&
        await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('断开全部连接？'),
                content: const Text('正在使用的网络连接会中断，代理服务会继续运行。'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('断开全部'),
                  ),
                ],
              ),
            ) !=
            true) {
      return;
    }
    if (!mounted) return;
    setState(() => working = true);
    try {
      await widget.controller.closeConnection(id);
      if (mounted) refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('未能断开连接，请重试')));
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) => AdaptiveDialog(
    title: '连接详情',
    scrollable: false,
    content: SizedBox(
      width: 520,
      height: 480,
      child: Column(
        children: [
          TextField(
            decoration: const InputDecoration(
              hintText: '搜索地址或节点',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: (value) =>
                setState(() => query = value.toLowerCase().trim()),
          ),
          Expanded(
            child: FutureBuilder(
              future: entries,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(child: Text('无法读取连接，请刷新'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final matches = snapshot.data!
                    .where(
                      (item) => [
                        item['host'],
                        item['destinationIp'],
                        item['chains'],
                      ].join(' ').toLowerCase().contains(query),
                    )
                    .toList();
                if (matches.isEmpty) return const Center(child: Text('暂无连接'));
                return ListView.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, index) {
                    final item = matches[index];
                    final host = item['host'] ?? item['destinationIp'] ?? '—';
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('$host:${item['destinationPort']}'),
                      subtitle: Text(
                        [
                          [
                                item['network'],
                                item['rule'],
                                (item['chains'] as List).join(' › '),
                              ]
                              .whereType<String>()
                              .where((value) => value.isNotEmpty)
                              .join(' · '),
                          '↑ ${byteSize(item['upload'])}    ↓ ${byteSize(item['download'])}',
                        ].join('\n'),
                      ),
                      trailing: IconButton(
                        tooltip: '断开连接',
                        onPressed: working
                            ? null
                            : () => close(item['id'].toString()),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: Wrap(
      alignment: WrapAlignment.end,
      children: [
        TextButton(
          onPressed: working ? null : () => close(null),
          child: const Text('断开全部'),
        ),
        IconButton(
          tooltip: '刷新',
          onPressed: working ? null : refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('完成'),
        ),
      ],
    ),
  );
}

String serviceStatus(String status) => switch (status) {
  'available' => '可用',
  'timeout' => '超时',
  'blocked' => '已阻止',
  'restricted' || 'unsupported-region' || 'disallowed-isp' => '受限',
  'originals-only' => '仅限自制内容',
  'coming-soon' => '尚未开放',
  'failed' => '检测失败',
  _ => '不可用',
};

// FlClash widgets/proxy_groups.dart, adapted 2026-12-27. Local initials avoid
// requesting arbitrary remote icon URLs embedded in third-party subscriptions.
class GroupMonogram extends StatelessWidget {
  const GroupMonogram({
    super.key,
    required this.text,
    required this.size,
    this.ring = false,
  });
  final String text;
  final double size;
  final bool ring;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * .16),
      decoration: ShapeDecoration(
        color: colors.surfaceContainerHigh,
        shape: surfaceShape(size * .36).copyWith(
          side: ring
              ? BorderSide(
                  color: colors.surfaceContainerLow,
                  width: 3,
                  strokeAlign: BorderSide.strokeAlignOutside,
                )
              : BorderSide.none,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// A wide, tall window can show the live connection and group lists inline.
/// Only this widget subscribes to the full feed. Small screens sample counts.
class DashboardTables extends StatelessWidget {
  const DashboardTables({
    super.key,
    required this.controller,
    required this.compact,
  });

  final ProxyController controller;
  final bool compact;

  Widget _panel(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    required Widget child,
  }) => SurfacePanel(
    radius: 32,
    padding: EdgeInsets.fromLTRB(20, compact ? 12 : 14, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(child: child),
      ],
    ),
  );

  Widget _connectionList(
    BuildContext context,
    AsyncSnapshot<List<ProxyJson>> snapshot,
    VoidCallback showList,
  ) {
    if (snapshot.hasError) {
      return const Center(child: Text('无法读取连接'));
    }
    final entries = snapshot.data ?? [];
    if (entries.isEmpty || !controller.running) {
      return const Center(child: Text('暂无连接'));
    }
    final rows = entries.take(100).toList();
    Widget line(
      String host,
      String chain,
      String up,
      String down, {
      bool header = false,
    }) {
      final theme = Theme.of(context);
      final style = header
          ? theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            )
          : theme.textTheme.bodySmall;
      return Container(
        constraints: BoxConstraints(minHeight: compact ? 32 : 34),
        alignment: Alignment.center,
        child: Row(
          spacing: 8,
          children: [
            for (final (index, label) in [host, chain, up, down].indexed)
              Expanded(
                flex: const [5, 3, 2, 2][index],
                child: Text(
                  label,
                  style: style,
                  textAlign: index > 1 ? TextAlign.end : null,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      children: [
        line('目标', '节点', '上传', '下载', header: true),
        Expanded(
          child: ListView.builder(
            primary: false,
            padding: EdgeInsets.zero,
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final entry = rows[index];
              final target = entry['host'] ?? entry['destinationIp'] ?? '—';
              return InkWell(
                onTap: showList,
                child: line(
                  '$target:${entry['destinationPort']}',
                  (entry['chains'] as List).firstOrNull?.toString() ?? '—',
                  byteSize(entry['upload']),
                  byteSize(entry['download']),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = controller.groups;
    void showList() => showConnections(context, controller);
    return Row(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 3,
          child: StreamBuilder<List<ProxyJson>>(
            stream: controller.connectionFeed,
            builder: (context, snapshot) {
              // Count the complete snapshot, even when the preview only shows 100 rows.
              final count = controller.running ? snapshot.data?.length : 0;
              return _panel(
                context,
                icon: Icons.lan_outlined,
                title: '连接统计  ${count ?? '—'}',
                onTap: showList,
                child: _connectionList(context, snapshot, showList),
              );
            },
          ),
        ),
        Expanded(
          flex: 2,
          child: _panel(
            context,
            icon: Icons.hub_outlined,
            title: '策略组  ${groups.length}',
            onTap: () => showGroups(context, controller),
            child: groups.isEmpty
                ? const Center(child: Text('暂无可用策略组'))
                : LayoutBuilder(
                    builder: (context, box) {
                      final scale =
                          MediaQuery.textScalerOf(context).scale(16) / 16;
                      final gap = compact ? 6.0 : 8.0;
                      final height =
                          (compact ? 52 : 60) * scale.clamp(1.0, 3.0);
                      return GridView.builder(
                        primary: false,
                        padding: EdgeInsets.zero,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: box.maxWidth >= 344 * scale + gap
                              ? 2
                              : 1,
                          mainAxisSpacing: gap,
                          crossAxisSpacing: gap,
                          mainAxisExtent: height,
                        ),
                        itemCount: groups.length,
                        itemBuilder: (context, i) {
                          final group = groups[i];
                          final theme = Theme.of(context);
                          return SurfacePanel(
                            radius: 20,
                            child: InkWell(
                              onTap: () =>
                                  showGroups(context, controller, group.name),
                              child: Padding(
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  10,
                                  0,
                                  14,
                                  0,
                                ),
                                child: Row(
                                  spacing: 12,
                                  children: [
                                    GroupMonogram(
                                      text:
                                          group.name.characters.firstOrNull
                                              ?.toUpperCase() ??
                                          '·',
                                      size: (height - 20).clamp(24, 44),
                                    ),
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            group.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall,
                                          ),
                                          Text(
                                            group.now ?? group.type,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
