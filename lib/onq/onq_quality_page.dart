import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:url_launcher/url_launcher.dart';

import '../ui/page_components.dart';
import 'onq_activity.dart';
import 'onq_dialog.dart';
import 'onq_disclosure.dart';
import 'onq_github_client.dart';
import 'onq_history.dart';
import 'onq_measurement_store.dart';
import 'onq_models.dart';
import 'onq_panels.dart';
import 'onq_share_page.dart';

enum _View { latency, services, history }

enum _Source { manual, independent, cache }

String _date(DateTime at) => at.toLocal().toString().substring(5, 16);
String _ms(num? value) =>
    value == null ? '—' : '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)} ms';

OnqTone _serviceTone(OnqServiceStatus status) => switch (status) {
  OnqServiceStatus.available => OnqTone.good,
  OnqServiceStatus.originalsOnly ||
  OnqServiceStatus.restricted ||
  OnqServiceStatus.comingSoon => OnqTone.warn,
  _ => OnqTone.bad,
};

OnqTone _rateTone(OnqDelayStats stats) {
  if (stats.valid == 0) return OnqTone.neutral;
  final ratio = stats.success / stats.valid;
  if (ratio >= .9) return OnqTone.good;
  if (ratio >= .6) return OnqTone.warn;
  return OnqTone.bad;
}

class OnqQualityPage extends StatefulWidget {
  const OnqQualityPage({
    super.key,
    required this.store,
    this.embedded = false,
    this.openProxy,
  });
  final OnqMeasurementStore store;
  final bool embedded;
  final VoidCallback? openProxy;
  @override
  State<OnqQualityPage> createState() => _OnqQualityPageState();
}

class _OnqQualityPageState extends State<OnqQualityPage> {
  OnqMeasurementStore get store => widget.store;
  _View _view = _View.latency;
  _Source? _source;
  OnqProfile? _profile;
  OnqRange _range = OnqRange.latest;
  DateTimeRange? _custom;
  bool _starting = false;
  final _search = TextEditingController();
  String get _query => _search.text.trim().toLowerCase();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _chooseRange(
    OnqRange value,
    List<OnqMeasurementRound> rows,
  ) async {
    if (value == OnqRange.custom) {
      final now = DateTime.now();
      final dates = await showDateRangePicker(
        context: context,
        firstDate: rows.lastOrNull?.startedAt.toLocal() ?? now,
        lastDate: rows.isNotEmpty && rows.first.startedAt.isAfter(now)
            ? rows.first.startedAt.toLocal()
            : now,
      );
      if (dates == null || !mounted) return;
      _custom = dates;
    }
    setState(() => _range = value);
  }

  Future<void> _measure() async {
    final live = store.live;
    final measure = live.measure;
    if (measure == null || _starting || live.pending != 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('开始节点测速？'),
        content: Text(
          '使用当前配置的测速目标，批量检测 ${live.count} 个节点。会产生网络请求和少量流量，结果仅保存在本机。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('开始测速'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    setState(() {
      _starting = true;
      _profile = live.profile;
      _source = _Source.manual;
      _range = OnqRange.latest;
      _view = _View.latency;
      _search.clear();
    });
    try {
      await measure();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('测速未完成，请检查代理配置和当前测速任务。')));
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _share(Iterable<OnqMeasurementRound> rows) {
    showOnqPanel(
      context,
      OnqSharePage(store: store, ids: {for (final r in rows) r.id}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = ListenableBuilder(
      listenable: Listenable.merge([store, store.live]),
      builder: _body,
    );
    return OnqPromptListener(
      store: store,
      host: context,
      child: widget.embedded
          ? child
          : Scaffold(body: PageSafeArea(child: child)),
    );
  }

  Widget _body(BuildContext context, Widget? child) {
    final live = store.live;
    final history = store.rounds;
    final profiles = <OnqProfile, String>{};
    if (live.profile case final p?) profiles[p] = live.label;
    for (final r in history) {
      profiles.putIfAbsent(r.profile, () => r.profileLabel);
    }
    final active = profiles.containsKey(_profile)
        ? _profile
        : profiles.keys.firstOrNull;
    final current = active == live.profile;
    final showCache = current && _view == _View.latency;
    final all = history.where((r) => r.profile == active).toList();
    final cache = showCache
        ? live.readCache?.call() ?? <OnqCacheEntry>[]
        : <OnqCacheEntry>[];
    final hasManual = all.any(
      (r) => OnqHistoryKind.of(r) == OnqHistoryKind.manual,
    );
    final hasIndependent = all.any(
      (r) => OnqHistoryKind.of(r) == OnqHistoryKind.delays,
    );
    final source =
        (!current && _source == _Source.cache ? null : _source) ??
        (hasManual
            ? _Source.manual
            : hasIndependent
            ? _Source.independent
            : cache.isNotEmpty
            ? _Source.cache
            : _Source.manual);
    final cached = _view == _View.latency && source == _Source.cache;
    final kind = _view == _View.services
        ? OnqHistoryKind.services
        : source == _Source.independent
        ? OnqHistoryKind.delays
        : OnqHistoryKind.manual;
    final matching = cached || _view == _View.history
        ? <OnqMeasurementRound>[]
        : all.where((r) => OnqHistoryKind.of(r) == kind).toList();
    final end = _custom?.end;
    final ids = _range.select(
      matching,
      DateTime.now(),
      kind: kind,
      start: _custom?.start,
      end: _range == OnqRange.custom && end != null
          ? DateTime(end.year, end.month, end.day + 1)
          : null,
    );
    final rows = [
      for (final r in matching)
        if (ids.contains(r.id)) r,
    ];
    final results = rows.expand((r) => r.nodes).toList();
    final available = results.where(store.available).length;
    final stats = OnqDelayStats(results);
    final items = <Widget>[];
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = live.pending > 0 || _starting;
    final recorded = _view != _View.history && !cached && rows.isNotEmpty;
    final label = profiles[active];
    final name = label == null
        ? '尚未选择配置'
        : label.isEmpty
        ? '未命名配置'
        : label;
    final canTest = live.measure != null && current;
    final header = PageHeader(
      title: '网络质量',
      showBackButton: !widget.embedded,
      actions: [
        if (canTest && _view == _View.latency)
          IconButton(
            tooltip: '立即测速',
            onPressed: busy ? null : _measure,
            icon: const Icon(Icons.speed_rounded),
          ),
        IconButton(
          tooltip: '网络质量设置',
          onPressed: () => showOnqPanel(context, OnqSettings(store: store)),
          icon: const Icon(Icons.tune_rounded),
        ),
      ],
    );
    items.add(
      SurfacePanel(
        radius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: [
            IconWell(Icons.description_outlined, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: profiles.length < 2
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )
                  : DropdownButtonHideUnderline(
                      child: DropdownButton<OnqProfile>(
                        isExpanded: true,
                        value: active,
                        items: [
                          for (final (index, e) in profiles.entries.indexed)
                            DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                '${index + 1} · ${e.value.isEmpty ? '未命名配置' : e.value}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _profile = v;
                          _source = null;
                          _search.clear();
                        }),
                      ),
                    ),
            ),
            if (active != null) ...[
              const SizedBox(width: 8),
              OnqBadge(
                current ? '当前配置' : '历史配置',
                tone: current ? OnqTone.primary : OnqTone.neutral,
              ),
            ],
          ],
        ),
      ),
    );
    items.add(const SizedBox(height: 14));
    items.add(
      prism.Theme(
        data: prism.Theme.of(context).copyWith(
          colorScheme: prism.Theme.of(context).colorScheme.copyWith(
            primary: colors.primary,
            onSurfaceVariant: colors.onSurfaceVariant,
            surfaceBright: colors.surfaceContainerHigh,
            surfaceContainer: colors.surfaceContainer,
          ),
        ),
        child: prism.SegmentedControl<_View>(
          segments: const [
            (_View.latency, '节点延迟'),
            (_View.services, '服务检测'),
            (_View.history, '分享历史'),
          ],
          value: _view,
          onChanged: (v) => setState(() {
            _view = v;
            _search.clear();
          }),
        ),
      ),
    );
    items.add(const SizedBox(height: 12));
    if (store.missingRound) {
      items.add(
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: OnqNoticeBanner(
            icon: Icons.error_outline_rounded,
            text: '部分本机记录读取或保存异常，请核对历史记录。',
            tone: OnqTone.bad,
          ),
        ),
      );
    }
    if (busy && current) {
      items.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SurfacePanel(
            radius: 16,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.speed_rounded, size: 17, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        live.pending == 0
                            ? '正在批量测速…'
                            : '正在测速 · 剩余 ${live.pending} 个节点',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: const LinearProgressIndicator(minHeight: 4),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_view == _View.history) {
      items.addAll(_receipts(OnqShareHistory(all, store.issue)));
    } else {
      if (_view == _View.latency) {
        items.add(
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final (value, title) in const [
                (_Source.manual, '手动测速'),
                (_Source.independent, '独立延迟'),
                (_Source.cache, '当前缓存'),
              ])
                if (value != _Source.cache || current)
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(title),
                    selected: value == source,
                    onSelected: (_) => setState(() {
                      _source = value;
                      _search.clear();
                    }),
                  ),
            ],
          ),
        );
      }
      if (!cached && matching.isNotEmpty) {
        items.add(const SizedBox(height: 8));
        items.add(
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in OnqRange.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      selected: option == _range,
                      label: Text(
                        option == OnqRange.latest &&
                                kind != OnqHistoryKind.manual
                            ? '最近一组'
                            : option.label,
                      ),
                      onSelected: (_) => _chooseRange(option, matching),
                    ),
                  ),
              ],
            ),
          ),
        );
        if (_custom case final dates? when _range == OnqRange.custom) {
          items.add(
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '已选区间：${_date(dates.start).substring(0, 5)} 至 ${_date(dates.end).substring(0, 5)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          );
        }
      }
      items.add(const SizedBox(height: 12));
      if (cached) {
        items.add(
          const OnqNoticeBanner(
            icon: Icons.memory_rounded,
            text: '当前缓存来自代理内存，测量时间未知；仅在本机查看，不计入历史统计与 ONQ 分享。',
          ),
        );
      } else if (recorded && _view == _View.latency) {
        items.add(_Summary(stats: stats, rounds: rows));
      } else if (recorded) {
        items.add(
          const OnqNoticeBanner(
            icon: Icons.info_outline_rounded,
            text: '服务地区与检测耗时仅对应各自检测能力；YouTube 仅检测 Premium 地区。',
          ),
        );
      }
      if (!recorded && (!cached || cache.isEmpty)) {
        final noPeriod = !cached && matching.isNotEmpty;
        final extra = kind != OnqHistoryKind.manual && !cached;
        items.add(
          _Empty(
            title: noPeriod
                ? '所选时段暂无记录'
                : extra
                ? '暂无${kind.label}记录'
                : cached
                ? '暂无延迟缓存'
                : '还没有手动测速记录',
            message: noPeriod
                ? '试试切换其他时间范围，查看此前保存的结果。'
                : extra
                ? store.recordObservations
                      ? kind == OnqHistoryKind.services
                            ? '开启后会自动记录代理仪表盘中可确认节点归属的服务检测结果。'
                            : '开启后会自动记录内核产生的独立延迟结果，不会发起额外测速。'
                      : '在设置中开启本机记录后，会自动收集代理日常产生的新结果，不额外测速。'
                : !current
                ? '切换到当前配置即可发起新的批量测速。'
                : canTest
                ? '将使用当前配置测速 ${live.count} 个节点，结果仅存于本机，方便回看趋势与成功率。'
                : '请先在代理模块选择有效配置，待节点加载完成后即可测速。',
            action: noPeriod
                ? null
                : extra
                ? () => showOnqPanel(context, OnqSettings(store: store))
                : (current && !busy
                      ? canTest
                            ? _measure
                            : widget.openProxy
                      : null),
            button: extra
                ? '前往记录设置'
                : canTest
                ? '立即测速'
                : '前往代理',
          ),
        );
        if (!cached && cache.isNotEmpty && _view == _View.latency) {
          items.add(
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                child: TextButton.icon(
                  onPressed: () => setState(() => _source = _Source.cache),
                  icon: const Icon(Icons.memory_rounded, size: 17),
                  label: Text('查看 ${cache.length} 条当前缓存（时间未知）'),
                ),
              ),
            ),
          );
        }
      } else {
        items.add(const SizedBox(height: 14));
        items.add(
          TextField(
            key: ValueKey((active, _view, source)),
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: '搜索节点名称、协议或服务',
              filled: true,
              border: OutlineInputBorder(
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.all(Radius.circular(18)),
              ),
            ),
          ),
        );
        items.add(const SizedBox(height: 10));
      }
    }
    final groupList = <Widget>[];
    bool matches(String s) => s.toLowerCase().contains(_query);
    if (cached) {
      for (final n in cache) {
        if (matches('${n.name} ${n.protocol}')) {
          groupList.add(
            _MetricRow(
              name: n.name,
              caption: n.protocol,
              badge: n.value > 0
                  ? _ms(n.value)
                  : n.value == -1
                  ? '超时'
                  : '失败',
              tone: n.value > 0 ? onqLatencyTone(n.value) : OnqTone.bad,
              tabular: n.value > 0,
            ),
          );
        }
      }
    } else if (recorded && _view == _View.services) {
      for (final n in results) {
        for (final check in n.serviceChecks) {
          if (matches('${check.summary} ${n.originalName} ${n.protocol}')) {
            final extraMeta = [
              ?check.region,
              if (check.delayMs != null) _ms(check.delayMs),
            ].join(' · ');
            groupList.add(
              _MetricRow(
                name: check.service.label,
                caption: '${n.originalName} · ${_date(check.checkedAt)}',
                badge: check.status.label,
                tone: _serviceTone(check.status),
                secondary: extraMeta.isEmpty ? null : extraMeta,
              ),
            );
          }
        }
      }
    } else if (recorded) {
      for (final values in stats.nodes.values) {
        final n = values.first;
        if (!matches('${n.originalName} ${n.protocol}')) continue;
        final summary = OnqDelayStats(values);
        final value = summary.median;
        final String labelText;
        final OnqTone tone;
        if (value != null) {
          labelText = _ms(value);
          tone = onqLatencyTone(value);
        } else if (values.length == 1) {
          switch (n.status) {
            case OnqResultStatus.timeout:
              labelText = '超时';
              tone = OnqTone.bad;
            case OnqResultStatus.failed:
              labelText = '失败';
              tone = OnqTone.bad;
            default:
              labelText = '未判定';
              tone = OnqTone.neutral;
          }
        } else {
          labelText = '无成功';
          tone = summary.valid > 0 ? OnqTone.bad : OnqTone.neutral;
        }
        groupList.add(
          _MetricRow(
            name: n.originalName,
            caption: [
              n.protocol,
              if (summary.valid > 0) '${summary.success}/${summary.valid} 成功',
              if (summary.unknown > 0 && values.length > 1)
                '${summary.unknown} 未判定',
            ].join(' · '),
            badge: labelText,
            tone: tone,
            tabular: value != null,
          ),
        );
      }
    }
    if (_query.isNotEmpty && groupList.isEmpty) {
      items.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Center(
            child: Text(
              '未找到匹配的记录',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }
    final bottom = PageBottomInset.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: LayoutBuilder(
          builder: (context, box) {
            final side = box.maxWidth < 600 ? 16.0 : 32.0;
            return Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    controller: _scroll,
                    padding: EdgeInsets.fromLTRB(
                      side,
                      (side == 16 ? 16 : 28) + PageSafeArea.topInsetOf(context),
                      side,
                      24 + (recorded ? 0 : bottom),
                    ),
                    itemCount: items.length + 1 + groupList.length,
                    itemBuilder: (_, i) => i == 0
                        ? header
                        : i <= items.length
                        ? items[i - 1]
                        : groupList[i - items.length - 1],
                  ),
                ),
                if (recorded)
                  OnqBottomBar(
                    padding: EdgeInsets.fromLTRB(side, 10, side, 12 + bottom),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        Text(
                          _query.isEmpty
                              ? '共 ${results.length} 条记录 · $available 条未分享'
                              : '搜索仅筛选列表，分享时可逐项勾选节点',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton(
                              onPressed: () => showOnqDisclosure(context),
                              child: const Text('了解 ONQ'),
                            ),
                            FilledButton.icon(
                              icon: const Icon(
                                Icons.ios_share_rounded,
                                size: 17,
                              ),
                              onPressed: () => _share(rows),
                              label: const Text('分享到 ONQ'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _receipts(OnqShareHistory history) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget statTile(String label, int value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$value',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    return [
      SurfacePanel(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '我的 ONQ 贡献',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => showOnqDisclosure(context),
                  icon: const Icon(Icons.info_outline_rounded, size: 16),
                  label: const Text('了解 ONQ'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                statTile('已分享记录', history.records),
                statTile('覆盖节点', history.nodes),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '仅统计此配置在本机保留且已确认回执的记录。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (history.groups.isEmpty)
        const _Empty(
          title: '暂无分享记录',
          message: onqDraftNotice,
          icon: Icons.history_rounded,
        )
      else
        PageSection(
          title: '投稿回执（${history.groups.length}）',
          children: [
            for (final entry in history.groups.entries)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: DecoratedBox(
                  decoration: BoxDecoration(
                    color: onqToneColors(
                      context,
                      entry.key == 0 ? OnqTone.warn : OnqTone.good,
                    ).bg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      entry.key == 0
                          ? Icons.pending_actions_rounded
                          : Icons.task_alt_rounded,
                      size: 18,
                      color: onqToneColors(
                        context,
                        entry.key == 0 ? OnqTone.warn : OnqTone.good,
                      ).fg,
                    ),
                  ),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.key == 0 ? '待核对投稿' : 'GitHub Issue #${entry.key}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (entry.key == 0)
                      const OnqBadge('需核对', tone: OnqTone.warn),
                  ],
                ),
                subtitle: Text(
                  '${history.counts[entry.key]} 条记录 · ${entry.value.length} 组 · 测量于 ${_date(entry.value.first.startedAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                trailing: Icon(
                  entry.key == 0
                      ? Icons.chevron_right_rounded
                      : Icons.open_in_new_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                onTap: () => entry.key == 0
                    ? _share(entry.value)
                    : launchUrl(
                        Uri.parse(
                          'https://github.com/${OnqGithubClient.repository}/issues/${entry.key}',
                        ),
                        mode: LaunchMode.externalApplication,
                      ),
              ),
          ],
        ),
    ];
  }
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.title,
    required this.message,
    this.action,
    this.button = '',
    this.icon = Icons.monitor_heart_outlined,
  });
  final String title, message, button;
  final VoidCallback? action;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryTone = onqToneColors(context, OnqTone.primary);
    return SurfacePanel(
      radius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      child: Column(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: primaryTone.bg,
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Icon(icon, size: 30, color: primaryTone.fg),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(onPressed: action, child: Text(button)),
          ],
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.name,
    required this.caption,
    required this.badge,
    required this.tone,
    this.secondary,
    this.tabular = false,
  });
  final String name, caption, badge;
  final String? secondary;
  final OnqTone tone;
  final bool tabular;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfacePanel(
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 4,
              children: [
                OnqBadge(badge, tone: tone, tabular: tabular),
                if (secondary != null)
                  Text(
                    secondary!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.stats, required this.rounds});
  final OnqDelayStats stats;
  final List<OnqMeasurementRound> rounds;

  Widget _dot(BuildContext context, OnqTone tone, String label) {
    final palette = onqToneColors(context, tone);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: palette.fg, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final points = [
      for (final r in rounds.reversed) OnqDelayStats(r.nodes).median,
    ];
    final latencyColor = stats.median == null
        ? colors.onSurface
        : onqToneColors(context, onqLatencyTone(stats.median)).fg;
    final rateColor = stats.valid == 0
        ? colors.onSurface
        : onqToneColors(context, _rateTone(stats)).fg;
    return SurfacePanel(
      radius: 20,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (title, value, accent) in [
                ('节点数', '${stats.nodes.length}', colors.onSurface),
                ('延迟中位数', _ms(stats.median), latencyColor),
                (stats.unknown > 0 ? '已判定成功率' : '成功率', stats.rate, rateColor),
              ])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          value,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: accent,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _dot(context, OnqTone.good, '${stats.success} 成功'),
              _dot(
                context,
                OnqTone.bad,
                '${stats.valid - stats.success} 失败/超时',
              ),
              if (stats.unknown > 0)
                _dot(context, OnqTone.neutral, '${stats.unknown} 未判定'),
              Text(
                '共 ${rounds.length} 组 · ${_date(rounds.first.startedAt)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (stats.unknown > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '未判定记录不计入成功率，延迟中位数仅统计成功测量。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          if (points.length > 1 && stats.success > 0) ...[
            const Divider(height: 26),
            Row(
              children: [
                Text(
                  '各组延迟中位数趋势',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  '峰值 ${_ms(points.whereType<num>().reduce(math.max))}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Semantics(
              label:
                  '延迟中位数趋势，最高 ${_ms(points.whereType<num>().reduce(math.max))}',
              child: CustomPaint(
                size: const Size(double.infinity, 78),
                painter: _Trend(points, colors.primary, colors.surface),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _date(rounds.last.startedAt),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  _date(rounds.first.startedAt),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Trend extends CustomPainter {
  const _Trend(this.points, this.color, this.surface);
  final List<num?> points;
  final Color color;
  final Color surface;
  @override
  void paint(Canvas canvas, Size size) {
    final max = points.whereType<num>().reduce(math.max);
    final grid = Paint()
      ..color = color.withValues(alpha: .14)
      ..strokeWidth = 1;
    for (final fraction in [0.0, .5, 1.0]) {
      final y = 8 + (size.height - 14) * fraction;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final line = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final fillShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [color.withValues(alpha: .22), color.withValues(alpha: 0)],
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    final fill = Paint()
      ..shader = fillShader
      ..style = PaintingStyle.fill;
    final dotFill = Paint()..color = color;
    final dotRing = Paint()
      ..color = surface
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    final coords = <Offset?>[
      for (final (i, value) in points.indexed)
        value == null
            ? null
            : Offset(
                4 + (size.width - 8) * i / (points.length - 1),
                size.height - 6 - (size.height - 14) * value / max,
              ),
    ];

    final segment = <Offset>[];
    void flush() {
      if (segment.length >= 2) {
        final path = Path()..moveTo(segment.first.dx, segment.first.dy);
        for (final p in segment.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        final area = Path.from(path)
          ..lineTo(segment.last.dx, size.height - 6)
          ..lineTo(segment.first.dx, size.height - 6)
          ..close();
        canvas.drawPath(area, fill);
        canvas.drawPath(path, line);
      }
      segment.clear();
    }

    for (final p in coords) {
      if (p == null) {
        flush();
      } else {
        segment.add(p);
      }
    }
    flush();

    for (final p in coords.whereType<Offset>()) {
      canvas.drawCircle(p, 3.2, dotFill);
      canvas.drawCircle(p, 3.2, dotRing);
    }
  }

  @override
  bool shouldRepaint(_Trend old) =>
      old.color != color || old.surface != surface || old.points != points;
}
