import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_updates.dart';
import '../ui/page_components.dart';
import 'onq_activity.dart';
import 'onq_dialog.dart';
import 'onq_disclosure.dart';
import 'onq_github_client.dart';
import 'onq_history.dart';
import 'onq_measurement_store.dart';
import 'onq_models.dart';
import 'onq_node_picker.dart';
import 'onq_redactor.dart';
import 'onq_submission.dart';

String _formatIsoLocal(String iso) {
  final parsed = DateTime.tryParse(iso)?.toLocal();
  if (parsed == null) return iso;
  return parsed.toString().substring(0, 16);
}

({String label, OnqTone tone}) _statusDisplay(String? status) =>
    switch (status) {
      'success' => (label: '成功', tone: OnqTone.good),
      'timeout' => (label: '超时', tone: OnqTone.bad),
      'failed' => (label: '失败', tone: OnqTone.bad),
      'error' => (label: '异常', tone: OnqTone.bad),
      _ => (label: '未判定', tone: OnqTone.neutral),
    };

String _serviceDisplay(Map<Object?, Object?> check) {
  final serviceCode = check['service'];
  final capability = check['capability'];
  final statusCode = check['status'];
  final service = OnqService.values
      .where((s) => s.code == serviceCode && s.capability == capability)
      .firstOrNull;
  final status = OnqServiceStatus.values
      .where((s) => s.code == statusCode)
      .firstOrNull;
  return [
    service?.label ?? serviceCode,
    status?.label ?? statusCode,
    check['region'],
    if (check['delay_ms'] != null) "${check['delay_ms']} ms",
  ].whereType<String>().join(' · ');
}

class OnqSharePage extends StatefulWidget {
  const OnqSharePage({
    super.key,
    required this.store,
    this.github,
    this.version,
    this.ids,
  });
  final Future<String> Function()? version;
  final Set<String>? ids;
  final OnqGithubClient? github;

  final OnqMeasurementStore store;

  @override
  State<OnqSharePage> createState() => _OnqSharePageState();
}

class _OnqSharePageState extends State<OnqSharePage> {
  late final _ids =
      widget.ids ?? OnqRange.latest.select(widget.store.rounds, DateTime.now());
  late final _selected = {..._ids};
  bool _onlyNew = true;
  bool _eligible(OnqNodeResult node) =>
      widget.store.available(node) ||
      (!_onlyNew && (widget.store.issue(node) ?? 0) > 0);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final rounds = widget.store.rounds
          .where((r) => _ids.contains(r.id))
          .toList();
      final hasSent = rounds.any(
        (r) => r.nodes.any((n) => (widget.store.issue(n) ?? 0) > 0),
      );
      return Scaffold(
        bottomNavigationBar: _actions(context, rounds),
        body: PageSafeArea(
          bottom: false,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
            itemCount: rounds.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PageHeader(title: '核对测量记录', showBackButton: true),
                    if (rounds.isEmpty)
                      const OnqNoticeBanner(
                        icon: Icons.info_outline_rounded,
                        text: '所选记录已移除，请返回网络质量页重新选择。',
                      )
                    else ...[
                      const OnqStepHeader(
                        step: 1,
                        summary: '先确认要分享的测量组与可选接入网络，下一步再逐个挑选节点。',
                      ),
                      const SizedBox(height: 12),
                      const OnqIntroduction(),
                      if (hasSent) ...[
                        const SizedBox(height: 12),
                        SurfacePanel(
                          radius: 18,
                          child: SwitchListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            title: const Text('仅分享尚未提交的测量记录'),
                            subtitle: Text(
                              _onlyNew ? '待核对的记录不会重复发送。' : '已允许再次公开曾分享过的记录。',
                            ),
                            value: _onlyNew,
                            onChanged: (v) => setState(() => _onlyNew = v),
                          ),
                        ),
                      ],
                      if (rounds.length > 1) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(
                              '待选测量组（${rounds.length}）',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            const Spacer(),
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () =>
                                  setState(() => _selected.addAll(_ids)),
                              child: const Text('全选记录'),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => setState(_selected.clear),
                              child: const Text('取消全选'),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                    ],
                  ],
                );
              }
              final r = rounds[index - 1];
              return _roundTile(context, r, _selected.contains(r.id));
            },
          ),
        ),
      );
    },
  );

  Widget _roundTile(
    BuildContext context,
    OnqMeasurementRound round,
    bool selected,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final checks = round.nodes.expand((n) => n.serviceChecks).toList();
    final pending = round.nodes.where(widget.store.unresolved).toSet();
    final receipts = round.nodes
        .map(widget.store.issue)
        .whereType<int>()
        .where((n) => n > 0)
        .toSet();
    final network =
        [
              round.country,
              round.province,
              round.city,
              round.isp,
              round.access,
              round.connection,
              if (round.asn != null) 'AS${round.asn}',
            ]
            .whereType<String>()
            .where((s) => s.isNotEmpty && s != 'unknown')
            .join(' · ');
    final count = round.nodes.where(_eligible).length;
    final stats = OnqDelayStats(round.nodes);
    final target = switch (round.testUrl) {
      'https://cp.cloudflare.com/generate_204' => 'Cloudflare 204',
      'https://www.gstatic.com/generate_204' => 'Google 204',
      '' => '目标未知',
      _ => '自定义目标',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SurfacePanel(
        radius: 18,
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckboxListTile(
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              value: count > 0 && selected,
              title: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    round.startedAt.toLocal().toString().substring(0, 19),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (round.profileLabel.isNotEmpty)
                    OnqBadge(round.profileLabel, tone: OnqTone.neutral),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      checks.isNotEmpty
                          ? checks.map((c) => c.summary).join(' · ')
                          : '${OnqHistoryKind.of(round).label} · $target · $count 条可选',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (checks.isEmpty)
                      Text(
                        '${stats.success} 成功 · ${stats.valid - stats.success} 失败/超时${stats.unknown > 0 ? ' · ${stats.unknown} 未判定' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              onChanged: count == 0
                  ? null
                  : (v) => setState(() {
                      if (v == true) {
                        _selected.add(round.id);
                      } else {
                        _selected.remove(round.id);
                      }
                    }),
              secondary: IconButton(
                tooltip: '删除本组记录',
                onPressed: () => _removeRound(round),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      round.hasNetwork
                          ? Icons.wifi_rounded
                          : Icons.add_location_alt_outlined,
                      size: 16,
                    ),
                    label: Text(
                      round.hasNetwork ? '网络：$network' : '补充本轮网络（可选）',
                    ),
                    onPressed: () => _network(round),
                  ),
                  for (final number in receipts)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        Icons.task_alt_rounded,
                        size: 16,
                        color: onqToneColors(context, OnqTone.good).fg,
                      ),
                      label: Text('Issue #$number'),
                      onPressed: () => launchUrl(
                        Uri.parse(
                          'https://github.com/${OnqGithubClient.repository}/issues/$number',
                        ),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                  if (pending.isNotEmpty)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        Icons.pending_actions_rounded,
                        size: 16,
                        color: onqToneColors(context, OnqTone.warn).fg,
                      ),
                      label: Text('${pending.length} 条待核对'),
                      onPressed: () => _resolve(pending),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resolve(Set<OnqNodeResult> pending) async {
    String input = '';
    final decision = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('核对 GitHub 投稿'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('请核对本轮待确认记录，找到对应投稿后填写 Issue 编号。只有确认未发布时才可解除限制。'),
                TextButton(
                  onPressed: () => launchUrl(
                    Uri.parse(
                      'https://github.com/${OnqGithubClient.repository}/issues?q=is%3Aissue+author%3A%40me',
                    ),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Text('查看我的 Issue'),
                ),
                TextField(
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Issue 编号'),
                  onChanged: (v) => update(() => input = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: input.isEmpty ? () => Navigator.pop(context, 0) : null,
              child: const Text('已核对，确认未发布'),
            ),
            FilledButton(
              onPressed: (int.tryParse(input) ?? 0) > 0
                  ? () => Navigator.pop(context, int.parse(input))
                  : null,
              child: const Text('标记已分享'),
            ),
          ],
        ),
      ),
    );
    if (decision != null) {
      await _save(
        () => widget.store.resolve(pending, decision == 0 ? null : decision),
      );
    }
  }

  Future<void> _save(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('未能更新本机记录，请稍后重试。')));
      }
    }
  }

  Future<void> _network(OnqMeasurementRound round) async {
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _NetworkDialog(round: round),
    );
    if (values != null) {
      await _save(() => widget.store.correctNetwork(round, values));
    }
  }

  Future<void> _removeRound(OnqMeasurementRound round) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除本地记录？'),
        content: const Text('这只会删除本机上的测速记录，不会影响已经提交到 GitHub 的 Issue。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      _selected.remove(round.id);
      await _save(() => widget.store.remove(round.id));
    }
  }

  Widget _actions(BuildContext context, List<OnqMeasurementRound> rounds) {
    final selected = [
      for (final round in rounds)
        if (_selected.contains(round.id) && round.nodes.any(_eligible)) round,
    ];
    final eligibleNodes = selected
        .expand((round) => round.nodes)
        .where(_eligible)
        .length;
    return OnqBottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            selected.isEmpty
                ? '暂无可分享的已选记录'
                : '已选 ${selected.length} 组 · 共 $eligibleNodes 条候选记录',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          FilledButton.icon(
            onPressed: selected.isEmpty
                ? null
                : () => _openPreview(context, selected),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('选择分享节点'),
          ),
        ],
      ),
    );
  }

  Future<void> _openPreview(
    BuildContext context,
    List<OnqMeasurementRound> selected,
  ) async {
    final first = selected.first;
    final mixed = selected.any(
      (round) =>
          round.profileId != first.profileId ||
          round.subscriptionDomain != first.subscriptionDomain,
    );
    if (mixed) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('一次分享只能选择同一份订阅的测速记录。')));
      return;
    }
    final String version;
    try {
      version = await (widget.version ?? AppUpdates.instance.currentVersion)();
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('未能读取上传工具版本，请稍后重试。')));
      }
      return;
    }
    if (!context.mounted) return;
    final eligible = selected.expand((r) => r.nodes).where(_eligible).toSet();
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OnqNodePicker(
          rounds: selected,
          eligible: eligible,
          preview: (nodes, includeDomain) => _OnqPreviewPage(
            profile: first.profile,
            store: widget.store,
            github: widget.github,
            allowRepeat: !_onlyNew,
            batches: OnqSubmissionBuilder.batches(
              selected,
              platform: Platform.operatingSystem,
              uploaderVersion: version,
              selected: nodes,
              includeDomain: includeDomain,
            ),
          ),
        ),
      ),
    );
  }
}

class _OnqPreviewPage extends StatefulWidget {
  const _OnqPreviewPage({
    required this.profile,
    required this.batches,
    required this.store,
    required this.allowRepeat,
    this.github,
  });
  final OnqProfile profile;
  final List<OnqBatch> batches;
  final OnqMeasurementStore store;
  final OnqGithubClient? github;
  final bool allowRepeat;

  @override
  State<_OnqPreviewPage> createState() => _OnqPreviewPageState();
}

class _OnqPreviewPageState extends State<_OnqPreviewPage> {
  late final _github = widget.github ?? OnqGithubClient();
  int _index = 0;
  final _sent = <int>{};
  bool get _submitted => _sent.contains(_index);
  OnqBatch get _batch => widget.batches[_index];
  bool _busy = false;

  OnqSubmission get _submission => _batch.submission;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rounds = (_submission.payload['measurements'] as List).cast<Map>();
    final times = [
      for (final group in rounds)
        if (group['grouping'] == 'independent')
          for (final node in group['nodes'] as List)
            node['observed_at'] as String
        else
          group['time'] as String,
    ]..sort();
    final nodes = <Object, OnqNodeResult>{
      for (final node in _batch.results)
        (node.localKey.startsWith('v2:') ? node.localKey : node): node,
    };
    final hidden = nodes.values
        .where((node) => OnqRedactor.nodeName(node.originalName).redacted)
        .length;
    final kept = nodes.length - hidden;
    final rawDomain = (_submission.payload['subscription'] as Map)['domain'];
    final domain = rawDomain is String && rawDomain.isNotEmpty
        ? rawDomain
        : null;
    final timeSpan = times.first == times.last
        ? _formatIsoLocal(times.first)
        : '${_formatIsoLocal(times.first)} 至 ${_formatIsoLocal(times.last)}';

    Widget infoRow(String label, Widget value) => Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: value),
      ],
    );

    return Scaffold(
      bottomNavigationBar: OnqBottomBar(
        child: FilledButton.icon(
          onPressed: _busy || _submitted ? null : _submit,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.upload_rounded, size: 18),
          label: Text(
            _submitted
                ? '请前往 GitHub 核对 Issue'
                : _github.configured
                ? '确认并提交到 GitHub Issue'
                : 'GitHub 投稿未配置',
          ),
        ),
      ),
      body: PageSafeArea(
        bottom: false,
        child: ContentPage(
          title: '公开预览',
          showBackButton: true,
          children: [
            const OnqStepHeader(
              step: 3,
              summary: '确认最终脱敏内容。点击下方按钮后，客户端将直接提交到 GitHub，无中转服务器。',
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SurfacePanel(
                radius: 20,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    if (widget.batches.length > 1) ...[
                      Text(
                        '内容较长，已拆分为 ${widget.batches.length} 份 Issue（每份单独确认）',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (var i = 0; i < widget.batches.length; i++)
                            ChoiceChip(
                              showCheckmark: false,
                              label: Text('第 ${i + 1} 份'),
                              selected: i == _index,
                              onSelected: _busy
                                  ? null
                                  : (_) => setState(() => _index = i),
                            ),
                        ],
                      ),
                      const Divider(height: 8),
                    ],
                    infoRow(
                      '目标仓库',
                      Text(
                        OnqGithubClient.repository,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    infoRow(
                      '订阅域名',
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OnqBadge(
                          domain ?? '已隐藏',
                          tone: domain == null ? OnqTone.good : OnqTone.primary,
                        ),
                      ),
                    ),
                    infoRow(
                      '样本规模',
                      Text(
                        '${rounds.first['grouping'] == 'independent' ? '独立历史' : '${rounds.length} 轮'} · ${nodes.length} 个节点 · ${_batch.results.length} 条记录',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    infoRow(
                      '名称脱敏',
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          OnqBadge(
                            '保留原名 $kept 个',
                            tone: OnqTone.neutral,
                            tabular: true,
                          ),
                          OnqBadge(
                            '脱敏名称 $hidden 个',
                            tone: hidden > 0 ? OnqTone.good : OnqTone.neutral,
                            tabular: true,
                          ),
                        ],
                      ),
                    ),
                    infoRow(
                      '测量时间',
                      Text(
                        timeSpan,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (_batch.results.any((n) => n.serviceChecks.isNotEmpty))
                      Text(
                        '包含服务检测结果：将公开服务名称、检测能力、状态、时间及可用的服务地区和耗时。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    if (widget.allowRepeat)
                      const OnqNoticeBanner(
                        icon: Icons.repeat_rounded,
                        text: '当前已允许重复分享，请核对是否包含此前已发布的记录。',
                        tone: OnqTone.warn,
                      ),
                    const OnqNoticeBanner(
                      icon: Icons.science_outlined,
                      text: onqDraftNotice,
                      tone: OnqTone.warn,
                    ),
                    const OnqNoticeBanner(
                      icon: Icons.visibility_outlined,
                      text: 'GitHub 账号、发帖时间和下方 JSON 将公开给所有人。即使经过脱敏，组合信息仍可能识别出个人，删除本机记录无法撤回已发布 Issue。',
                      tone: OnqTone.bad,
                    ),
                  ],
                ),
              ),
            ),
            SurfacePanel(
              radius: 18,
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: const IconWell(Icons.data_object_rounded),
                title: const Text('最终 JSON'),
                subtitle: const Text('展开核对将写入 GitHub Issue 的完整正文'),
                children: [
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: SelectableText(
                      _submission.prettyJson,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            PageSection(
              title: '即将公开的节点与结果（${_batch.results.length}）',
              dividerIndent: 16,
              children: [
                for (final group in rounds)
                  for (final node in group['nodes'] as List)
                    Builder(
                      builder: (context) {
                        final nodeMap = node as Map;
                        final name = nodeMap['node_name'] as String;
                        final redacted =
                            nodeMap['name_redacted'] == true ||
                            name == OnqRedactor.redactedName;
                        final delay = nodeMap['delay_ms'] as num?;
                        final checks = nodeMap['service_checks'] as List?;
                        final status = _statusDisplay(
                          nodeMap['status'] as String?,
                        );
                        final subtitleParts = <String>[
                          if (nodeMap['protocol'] is String)
                            nodeMap['protocol'] as String,
                          _formatIsoLocal(
                            (nodeMap['observed_at'] ?? group['time']) as String,
                          ),
                          if (group['network'] case final Map network)
                            network.values
                                .where(
                                  (v) =>
                                      v != 'user_confirmed' && v != 'unknown',
                                )
                                .join(' · '),
                          if (checks != null)
                            for (final check in checks)
                              _serviceDisplay(check as Map<Object?, Object?>),
                        ];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          title: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (redacted)
                                const OnqBadge('已脱敏', tone: OnqTone.good),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              subtitleParts.join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                          ),
                          trailing: checks != null && checks.isNotEmpty
                              ? null
                              : OnqBadge(
                                  delay != null ? '$delay ms' : status.label,
                                  tone: delay != null
                                      ? onqLatencyTone(delay)
                                      : status.tone,
                                  tabular: delay != null,
                                ),
                        );
                      },
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_github.configured) {
      _showError(
        const OnqGithubError(
          '客户端尚未配置 GitHub App。构建时请同时提供 ONQ_GITHUB_CLIENT_ID 和 ONQ_GITHUB_REPOSITORY_ID。',
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final token = await _github.ensureToken(
        onAuthorizationRequired: _authorize,
      );
      if (!mounted) return;
      final login = await _github.account(token);
      if (!mounted) return;
      final confirmed = await _confirmSubmit(login);
      if (!mounted || !confirmed) return;
      final issue = await widget.store.publish(
        _batch,
        _github,
        token,
        allowRepeat: widget.allowRepeat,
      );
      if (!mounted) return;
      _sent.add(_index);
      final history = OnqShareHistory(
        widget.store.rounds.where((round) => round.profile == widget.profile),
        widget.store.issue,
      );
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('已提交到 GitHub'),
          content: SelectableText(
            '谢谢你的分享！本次提交了 ${_batch.results.length} 条记录。\n'
            '按本机保留的历史，此配置${history.summary}。\n\n'
            'Issue #${issue.number}\n${issue.htmlUrl}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
            TextButton(
              onPressed: () async {
                await launchUrl(
                  issue.htmlUrl,
                  mode: LaunchMode.externalApplication,
                );
              },
              child: const Text('打开 Issue'),
            ),
          ],
        ),
      );
    } on Object catch (error) {
      if (error is OnqGithubSubmissionUnknown) _sent.add(_index);
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _authorize(OnqGithubDeviceAuthorization authorization) async {
    if (!mounted) throw const OnqGithubError('授权页面已离开。');
    final uri = authorization.verificationUri;
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      // The dialog also supports opening the verified address manually.
    }
    if (!mounted) throw const OnqGithubError('授权页面已离开。');
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('完成 GitHub 授权'),
        content: SelectableText(
          '${opened ? "已在浏览器打开 GitHub。" : "请在浏览器中打开 $uri。"}\n\n授权码：${authorization.userCode}\n\n完成授权后返回此窗口，客户端会等待授权结果。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('我已完成授权'),
          ),
        ],
      ),
    );
    if (confirmed != true) throw const OnqGithubError('已取消 GitHub 授权。');
  }

  Future<bool> _confirmSubmit(String login) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('确认公开分享？'),
          content: Text(
            '将以 @$login 发布第 ${_index + 1} 份，共 ${widget.batches.length} 份。\n\n客户端会直接向 GitHub 提交这份 JSON。任何人都能查看和保存你的账号、发帖时间和正文。删除本机记录无法撤回 Issue。\n\n$onqDraftNotice',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('返回检查'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认提交'),
            ),
          ],
        ),
      ) ??
      false;

  void _showError(Object error) {
    final message =
        error is OnqGithubError || error is OnqGithubSubmissionUnknown
        ? error.toString()
        : 'GitHub 投稿失败，请稍后重试。';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _NetworkDialog extends StatefulWidget {
  const _NetworkDialog({required this.round});
  final OnqMeasurementRound round;
  @override
  State<_NetworkDialog> createState() => _NetworkDialogState();
}

class _NetworkDialogState extends State<_NetworkDialog> {
  final _form = GlobalKey<FormState>();
  late String _country =
      !widget.round.networkConfirmed && widget.round.country == 'CN'
      ? ''
      : widget.round.country;
  late int? _asn = widget.round.asn;
  late String _connection = widget.round.connection;
  static const _connections = {
    'unknown': '未知',
    'wifi': 'Wi-Fi',
    'ethernet': '有线网络',
    'cellular': '蜂窝网络',
    'other': '其他',
  };
  late String _isp = widget.round.isp;
  late String _access = widget.round.access;
  late String? _province = widget.round.province;
  late String? _city = widget.round.city;
  static const _accessLabels = {
    'unknown': '未知',
    'fixed': '固定宽带',
    'cellular': '蜂窝网络',
    'datacenter': '数据中心',
  };
  static const _isps = ['电信', '联通', '移动', '广电', '教育网', 'unknown'];

  Widget _area(String label, String? initial, ValueChanged<String?> update) =>
      TextFormField(
        initialValue: initial,
        decoration: InputDecoration(labelText: label),
        maxLength: 12,
        validator: (s) =>
            s == null ||
                s.trim().isEmpty ||
                RegExp(r'^[一-龥]{2,12}$').hasMatch(s.trim())
            ? null
            : '请填写中文地区名称或留空',
        onSaved: (value) =>
            update(value == null || value.trim().isEmpty ? null : value.trim()),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('核对本轮网络'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('填写测速时的本地网络。省市可留空，请勿填写账号、详细地址或代理出口。'),
            TextFormField(
              initialValue: _country,
              maxLength: 2,
              decoration: const InputDecoration(labelText: '国家或地区代码（可选）'),
              validator: (s) =>
                  (s ?? '').isEmpty || RegExp(r'^[A-Za-z]{2}$').hasMatch(s!)
                  ? null
                  : '请输入两位字母',
              onSaved: (v) => _country = v!.toUpperCase(),
            ),
            _area('省级地区（可选）', _province, (v) => _province = v),
            _area('城市（可选）', _city, (v) => _city = v),
            DropdownButtonFormField<String>(
              initialValue: _isps.contains(_isp) ? _isp : 'unknown',
              decoration: const InputDecoration(labelText: '运营商'),
              items: [
                for (final name in _isps)
                  DropdownMenuItem(
                    value: name,
                    child: Text(name == 'unknown' ? '未知' : name),
                  ),
              ],
              onChanged: (v) => _isp = v!,
              onSaved: (v) => _isp = v!,
            ),
            DropdownButtonFormField<String>(
              initialValue: _accessLabels.containsKey(_access)
                  ? _access
                  : 'unknown',
              decoration: const InputDecoration(labelText: '接入方式'),
              items: [
                for (final item in _accessLabels.entries)
                  DropdownMenuItem(value: item.key, child: Text(item.value)),
              ],
              onChanged: (v) => _access = v!,
              onSaved: (v) => _access = v!,
            ),
            DropdownButtonFormField<String>(
              initialValue: _connections.containsKey(_connection)
                  ? _connection
                  : 'unknown',
              decoration: const InputDecoration(labelText: '连接方式'),
              items: [
                for (final item in _connections.entries)
                  DropdownMenuItem(value: item.key, child: Text(item.value)),
              ],
              onChanged: (v) => _connection = v!,
              onSaved: (v) => _connection = v!,
            ),
            TextFormField(
              initialValue: _asn?.toString(),
              keyboardType: TextInputType.number,
              maxLength: 10,
              decoration: const InputDecoration(labelText: '接入网络 ASN（可选）'),
              validator: (s) {
                if (s == null || s.isEmpty) return null;
                final n = int.tryParse(s, radix: 10);
                return n != null && n > 0 && n <= 4294967295
                    ? null
                    : '请输入有效的 ASN 数字';
              },
              onSaved: (v) => _asn = int.tryParse(v ?? '', radix: 10),
            ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.round.hasNetwork)
        TextButton(
          onPressed: () => Navigator.pop(context, <String, Object?>{}),
          child: const Text('清除网络信息'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          _form.currentState!.save();
          Navigator.pop(context, <String, Object?>{
            'country': _country,
            'asn': _asn,
            'connection': _connection,
            'isp': _isp,
            'access': _access,
            'province': _province,
            'city': _city,
          });
        },
        child: const Text('保存本轮'),
      ),
    ],
  );
}
