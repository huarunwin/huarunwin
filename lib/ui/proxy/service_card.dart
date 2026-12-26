// SPDX-License-Identifier: GPL-3.0-only
// FlClash 0.9.7 service_status.dart and service_status_sheet.dart,
// adapted 2026-12-27. See assets/licenses/flclash.txt.
part of 'dashboard.dart';

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.c,
    required this.compact,
    required this.preferences,
    required this.onChanged,
  });

  final ProxyController c;
  final bool compact;
  final SharedPreferences preferences;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shown = ProxyServiceLayout.read(preferences).enabled.take(4).toList();
    final byName = {for (final entry in c.services) entry['name']: entry};
    void open() => showAdaptiveForm<void>(
      context: context,
      builder: (_) => _ServiceSheet(
        controller: c,
        preferences: preferences,
        onChanged: onChanged,
      ),
    );
    Widget badge(String id) {
      final status = byName[id]?['status'] as String?;
      final loading = c.checkingServices.contains(id);
      final label = loading
          ? '检测中'
          : status == null
          ? '尚未检测'
          : serviceStatus(status);
      return Semantics(
        label: '${serviceNames[id]}，$label',
        excludeSemantics: true,
        child: Tooltip(
          message: label,
          child: Row(
            spacing: 6,
            children: [
              if (loading)
                const SizedBox.square(
                  dimension: 10,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                )
              else
                Icon(
                  switch (status) {
                    null => Icons.circle_outlined,
                    'available' => Icons.check_circle_rounded,
                    _ => Icons.error_outline_rounded,
                  },
                  size: 13,
                  color: switch (status) {
                    null => colors.outline,
                    'available' => colors.primary,
                    _ => colors.error,
                  },
                ),
              Flexible(
                child: Text(
                  serviceNames[id]!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return _Card(
      title: '服务状态',
      icon: Icons.radar_rounded,
      padding: compact ? 16 : 20,
      onTap: open,
      action: const Icon(Icons.chevron_right_rounded, size: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: compact ? 6 : 8,
        children: [
          for (var i = 0; i < shown.length; i += 2)
            Row(
              spacing: 6,
              children: [
                Expanded(child: badge(shown[i])),
                if (i + 1 < shown.length) Expanded(child: badge(shown[i + 1])),
              ],
            ),
        ],
      ),
    );
  }
}

class _ServiceSheet extends StatefulWidget {
  const _ServiceSheet({
    required this.controller,
    required this.preferences,
    required this.onChanged,
  });
  final ProxyController controller;
  final SharedPreferences preferences;
  final VoidCallback onChanged;

  @override
  State<_ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends State<_ServiceSheet> {
  late var layout = ProxyServiceLayout.read(widget.preferences);

  Future<void> manage() async {
    final draft = ProxyServiceLayout.read(widget.preferences);
    final accepted = await showAdaptiveForm<bool>(
      context: context,
      enableDrag: false,
      builder: (dialog) => StatefulBuilder(
        builder: (context, change) => AdaptiveDialog(
          title: '管理服务',
          scrollable: false,
          showDragHandle: false,
          content: SizedBox(
            width: 420,
            height: 480,
            child: ReorderableListView.builder(
              header: const Text('拖动右侧手柄调整顺序。前四个已启用的服务会显示在仪表盘上。'),
              buildDefaultDragHandles: false,
              itemCount: draft.order.length,
              onReorderItem: (from, to) => change(() {
                final id = draft.order.removeAt(from);
                draft.order.insert(to, id);
              }),
              itemBuilder: (context, index) {
                final id = draft.order[index];
                final enabled = !draft.disabled.contains(id);
                return CheckboxListTile(
                  key: ValueKey('service-$id'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(serviceNames[id]!),
                  value: enabled,
                  controlAffinity: ListTileControlAffinity.leading,
                  secondary: ReorderableDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.drag_handle_rounded),
                    ),
                  ),
                  onChanged: enabled && draft.enabled.length == 1
                      ? null
                      : (value) => change(() {
                          if (value == true) {
                            draft.disabled.remove(id);
                          } else {
                            draft.disabled.add(id);
                          }
                        }),
                );
              },
            ),
          ),
          actions: Wrap(
            spacing: 12,
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || accepted != true) return;
    final saved = await draft.save(widget.preferences).catchError((_) => false);
    if (!mounted) return;
    if (!saved) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('服务设置保存失败，请重试')));
      return;
    }
    setState(() => layout = draft);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final items = {for (final item in c.services) item['name']: item};
        final canProbe = c.running && !c.probing && !c.busy;
        return AdaptiveDialog(
          title: '服务状态',
          scrollable: false,
          content: SizedBox(
            width: 420,
            height: 480,
            child: ListView(
              children: [
                Text(c.running ? '点右侧闪电检测单项，检测会通过当前出站访问对应服务。' : '连接后可检测以下服务。'),
                if (c.serviceError case final error?)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                for (final id in layout.enabled)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(serviceNames[id]!),
                    subtitle: Text(
                      [
                        if (c.checkingServices.contains(id))
                          '检测中'
                        else if (items[id] case final item?) ...[
                          serviceStatus(item['status']),
                          ?item['region'] as String?,
                          if (item['delay'] case final int delay when delay > 0)
                            '$delay ms',
                        ] else
                          '尚未检测',
                      ].join(' · '),
                    ),
                    trailing: IconButton(
                      tooltip: '检测 ${serviceNames[id]}',
                      icon: c.checkingServices.contains(id)
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.bolt_rounded),
                      onPressed: canProbe ? () => c.probe(targets: [id]) : null,
                    ),
                  ),
              ],
            ),
          ),
          actions: Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              IconButton(
                tooltip: '管理服务',
                onPressed: c.probing ? null : manage,
                icon: const Icon(Icons.tune_rounded),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭'),
              ),
              FilledButton(
                onPressed: canProbe
                    ? () => c.probe(targets: layout.enabled)
                    : null,
                child: const Text('检测全部'),
              ),
            ],
          ),
        );
      },
    );
  }
}
