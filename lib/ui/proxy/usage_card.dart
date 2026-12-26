// SPDX-License-Identifier: GPL-3.0-only
// FlClash 0.9.7 usage_today.dart, adapted 2026-12-27 for aggregate byte
// counters and local recording controls. See assets/licenses/flclash.txt.
part of 'dashboard.dart';

class _UsageCard extends StatelessWidget {
  const _UsageCard({
    required this.c,
    required this.grid,
    required this.compact,
  });
  final ProxyController c;
  final bool grid, compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = c.usage.lastOrNull;
    final size = Text(
      byteSize(today?.total),
      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
    );
    final tag = DecoratedBox(
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text('今日', style: theme.textTheme.labelSmall),
      ),
    );
    Widget contents;
    if (!c.recording) {
      contents = Row(
        children: [
          const Expanded(child: Text('统计已关闭')),
          TextButton(
            onPressed: c.busy ? null : () => c.setRecording(true),
            child: const Text('开启'),
          ),
        ],
      );
    } else if (grid) {
      contents = Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(spacing: 8, children: [size, tag]),
          ),
          _WeekBars(days: c.usage, height: compact ? 20 : 26, labels: false),
        ],
      );
    } else {
      contents = Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                FittedBox(fit: BoxFit.scaleDown, child: size),
                tag,
              ],
            ),
          ),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 126),
              child: _WeekBars(days: c.usage, height: 42),
            ),
          ),
        ],
      );
    }
    return _Card(
      title: '流量统计',
      icon: Icons.bar_chart_rounded,
      padding: compact ? 16 : 20,
      action: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: () => showAdaptiveForm<void>(
        context: context,
        builder: (_) => _UsageSheet(c),
      ),
      child: contents,
    );
  }
}

/// Keep the scale relative to the week's peak. An empty day has a neutral baseline.
class _WeekBars extends StatelessWidget {
  const _WeekBars({
    required this.days,
    required this.height,
    this.labels = true,
    this.selected,
    this.onSelect,
  });
  final List<TrafficDay> days;
  final double height;
  final bool labels;
  final DateTime? selected;
  final ValueChanged<DateTime>? onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final peak = days.fold(1, (int max, day) => math.max(max, day.total));
    Widget bar(TrafficDay day) {
      final date = day.date;
      final active = date == (selected ?? days.last.date);
      void pick() => onSelect?.call(date);
      final label = '${date.month}月${date.day}日，${byteSize(day.total)}';
      final child = Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          SizedBox(
            height: height,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                width: onSelect == null ? 12 : 24,
                height: math.max(3, height * day.total / peak),
                decoration: BoxDecoration(
                  color: day.total == 0
                      ? colors.surfaceContainerHighest
                      : active
                      ? colors.primary
                      : colors.primary.withValues(alpha: .52),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          if (labels)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '一二三四五六日'[date.weekday - 1],
                style: theme.textTheme.labelSmall?.copyWith(
                  color: active ? colors.primary : colors.onSurfaceVariant,
                  fontWeight: active ? FontWeight.bold : null,
                ),
              ),
            ),
        ],
      );
      return Expanded(
        child: Semantics(
          label: label,
          button: onSelect != null,
          selected: active,
          excludeSemantics: true,
          onTap: onSelect == null ? null : pick,
          child: onSelect == null ? child : InkWell(onTap: pick, child: child),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [for (final day in days) bar(day)],
    );
  }
}

class _UsageSheet extends StatefulWidget {
  const _UsageSheet(this.c);
  final ProxyController c;
  @override
  State<_UsageSheet> createState() => _UsageSheetState();
}

class _UsageSheetState extends State<_UsageSheet> {
  DateTime? selected;
  ProxyController get c => widget.c;

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('清除流量统计？'),
        content: const Text('将删除本机最近七天的流量统计。当前连接、配置和订阅额度不受影响。'),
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
    if (ok == true && mounted) await c.clearUsage();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final days = c.usage;
      final day =
          days.where((d) => d.date == selected).firstOrNull ?? days.lastOrNull;
      final theme = Theme.of(context);
      return AdaptiveDialog(
        title: '流量统计',
        content: SizedBox(
          width: 400,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('记录流量'),
                subtitle: Text(
                  c.recording ? '本机仅保留最近七天的每日上传和下载量。' : '已暂停记录。已保存的统计会随日期逐日移除。',
                ),
                value: c.recording,
                onChanged: c.busy ? null : c.setRecording,
              ),
              if (day != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        day == days.last
                            ? '今日'
                            : '${day.date.month}月${day.date.day}日',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          byteSize(day.total),
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    Text('上传 · ${byteSize(day.up)}'),
                    Text('下载 · ${byteSize(day.down)}'),
                  ],
                ),
                _WeekBars(
                  days: days,
                  height: 100,
                  selected: day.date,
                  onSelect: (date) => setState(() => selected = date),
                ),
                Text(
                  '近七天合计 · ${byteSize(days.fold<int>(0, (sum, d) => sum + d.total))}',
                  style: theme.textTheme.titleSmall,
                ),
              ],
              if (c.error != null)
                Text(
                  c.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
            ],
          ),
        ),
        actions: Wrap(
          alignment: WrapAlignment.end,
          spacing: 12,
          children: [
            TextButton(
              onPressed: c.busy || !days.any((d) => d.total > 0)
                  ? null
                  : _clear,
              child: const Text('清除统计'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('完成'),
            ),
          ],
        ),
      );
    },
  );
}
