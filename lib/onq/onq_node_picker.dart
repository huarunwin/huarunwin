import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/page_components.dart';
import 'onq_dialog.dart';
import 'onq_models.dart';
import 'onq_redactor.dart';

class OnqNodePicker extends StatefulWidget {
  const OnqNodePicker({
    super.key,
    required this.rounds,
    required this.preview,
    required this.eligible,
  });
  final List<OnqMeasurementRound> rounds;
  final Set<OnqNodeResult> eligible;
  final Widget Function(Set<OnqNodeResult> selected, bool includeDomain)
  preview;

  @override
  State<OnqNodePicker> createState() => _OnqNodePickerState();
}

class _OnqNodePickerState extends State<OnqNodePicker> {
  final _groups = <String, List<OnqNodeResult>>{};
  final _selected = <String>{};
  final _saved = <String>{};
  bool _remember = false;
  bool _includeDomain = false;
  bool _ready = false;
  bool _busy = false;
  String _query = '';
  String? _tag;
  SharedPreferences? _preferences;

  String get _key => 'onq.selection.${widget.rounds.first.profileId}';
  bool _stable(String key) => key.startsWith('v2:');

  @override
  void initState() {
    super.initState();
    var distinct = 0;
    for (final round in widget.rounds) {
      for (final node in round.nodes) {
        if (!widget.eligible.contains(node)) continue;
        final key = _stable(node.localKey) && round.profileId != null
            ? node.localKey
            : 'single-${distinct++}';
        (_groups[key] ??= []).add(node);
      }
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getStringList(_key);
      _preferences = preferences;
      if (saved != null) {
        _remember = true;
        _saved.addAll(saved);
        _selected.addAll(_saved.where(_groups.containsKey));
      }
    } on Exception {
      _preferences = null;
    } finally {
      if (mounted) setState(() => _ready = true);
    }
  }

  Future<void> _preview() async {
    setState(() => _busy = true);
    try {
      if (_remember && _preferences != null) {
        final keys = {..._saved}
          ..removeAll(_groups.keys)
          ..addAll(_selected.where(_stable));
        if (!await _preferences!.setStringList(_key, keys.toList())) {
          throw Exception();
        }
      }
      if (!mounted) return;
      final selected = {for (final key in _selected) ..._groups[key]!};
      final page = widget.preview(selected, _includeDomain);
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => page),
      );
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法保存选择，请关闭记忆后重试。')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleMemory(bool value) async {
    if (!value) {
      try {
        if (!await _preferences!.remove(_key)) throw Exception();
        _saved.clear();
      } on Exception {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('无法清除选择记录，请重试。')));
        }
        return;
      }
    }
    if (mounted) setState(() => _remember = value);
  }

  String _summary(List<OnqNodeResult> results) {
    final checks = results.expand((r) => r.serviceChecks).toList();
    if (checks.isNotEmpty) {
      return [
        for (final check in checks.take(4)) check.summary,
        if (checks.length > 4) '共 ${checks.length} 条服务检测，完整结果见预览',
      ].join('\n');
    }
    final values = [
      for (final result in results)
        if (result.status == OnqResultStatus.success && result.delayMs != null)
          result.delayMs!,
    ]..sort();
    final count = values.length;
    final median = count == 0
        ? '—'
        : '${(values[(count - 1) ~/ 2] + values[count ~/ 2]) / 2} ms';
    final valid = results.where((result) => result.hasOutcome).length;
    final rate = valid == 0
        ? '成功率 —'
        : '$count/$valid 成功（${(100 * count / valid).round()}%）';
    final excluded = results.length - valid;
    return '$rate · 中位数 $median${excluded == 0 ? '' : ' · $excluded 条未判定'}';
  }

  @override
  Widget build(BuildContext context) {
    final tags = <String, Set<String>>{};
    for (final entry in _groups.entries) {
      for (final tag in OnqRedactor.groups(entry.value.first)) {
        (tags[tag] ??= {}).add(entry.key);
      }
    }
    final domain = OnqRedactor.safeDomain(
      widget.rounds.first.subscriptionDomain,
    );
    final visible = _groups.entries.where((e) {
      final n = e.value.first;
      return (_tag == null || (tags[_tag]?.contains(e.key) ?? false)) &&
          '${n.originalName} ${n.protocol}'.toLowerCase().contains(_query);
    }).toList();
    final visibleKeys = visible.map((e) => e.key).toSet();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selectedRedacted = _selected
        .where(
          (key) =>
              OnqRedactor.nodeName(_groups[key]!.first.originalName).redacted,
        )
        .length;
    return Scaffold(
      bottomNavigationBar: OnqBottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (_selected.isNotEmpty)
              Text(
                '将保留原名 ${_selected.length - selectedRedacted} 个 · 脱敏显示 $selectedRedacted 个',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            FilledButton.icon(
              onPressed: _selected.isEmpty || _busy ? null : _preview,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: Text('预览公开内容（${_selected.length} 个节点）'),
            ),
          ],
        ),
      ),
      body: PageSafeArea(
        bottom: false,
        child: !_ready
            ? const Center(child: CircularProgressIndicator())
            : ContentPage(
                title: '选择分享节点',
                showBackButton: true,
                children: [
                  const OnqStepHeader(
                    step: 2,
                    summary: '勾选要公开的节点。符合规则的节点保留安全名称，其余自动替换为「脱敏节点」。',
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    onChanged: (s) =>
                        setState(() => _query = s.toLowerCase().trim()),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: '搜索节点名称或协议',
                      filled: true,
                      border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.all(Radius.circular(18)),
                      ),
                    ),
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SurfacePanel(
                      radius: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _tag ?? '',
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('全部地区、协议和倍率'),
                            ),
                            for (final e in tags.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text('${e.key}（${e.value.length}）'),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _tag = v == '' ? null : v),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('全选'),
                        onPressed: () =>
                            setState(() => _selected.addAll(visibleKeys)),
                      ),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('取消全选'),
                        onPressed: () =>
                            setState(() => _selected.removeAll(visibleKeys)),
                      ),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('反选'),
                        onPressed: () => setState(() {
                          for (final key in visibleKeys) {
                            if (!_selected.remove(key)) _selected.add(key);
                          }
                        }),
                      ),
                      if (_remember)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('恢复上次选择'),
                          onPressed: () => setState(() {
                            _selected
                              ..clear()
                              ..addAll(_saved.where(_groups.containsKey));
                          }),
                        ),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('排除脱敏节点'),
                        onPressed: () => setState(
                          () => _selected.removeWhere(
                            (key) =>
                                visibleKeys.contains(key) &&
                                OnqRedactor.nodeName(
                                  _groups[key]!.first.originalName,
                                ).redacted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (domain != null ||
                      (_preferences != null && _groups.keys.any(_stable))) ...[
                    const SizedBox(height: 12),
                    PageSection(
                      title: '隐私与偏好',
                      dividerIndent: 16,
                      bottomSpacing: 14,
                      children: [
                        if (domain != null)
                          SwitchListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            value: _includeDomain,
                            onChanged: (value) =>
                                setState(() => _includeDomain = value),
                            title: const Text('公开订阅域名'),
                            subtitle: Text('$domain · 可能透露所选服务，默认隐藏。'),
                          ),
                        if (_preferences != null && _groups.keys.any(_stable))
                          SwitchListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            value: _remember,
                            onChanged: _busy ? null : _toggleMemory,
                            title: const Text('记住此订阅的节点选择'),
                            subtitle: const Text('仅存于本机。订阅更新或节点身份变化后需重新确认。'),
                          ),
                      ],
                    ),
                  ] else
                    const SizedBox(height: 14),
                  if (visibleKeys.length != _groups.length)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: OnqNoticeBanner(
                        icon: Icons.filter_list_rounded,
                        text:
                            '批量按钮仅作用于当前筛选出的 ${visible.length} 个节点；筛选外另已选 ${_selected.difference(visibleKeys).length} 个。',
                      ),
                    ),
                  PageSection(
                    title: '已选 ${_selected.length} / ${_groups.length} 个节点',
                    dividerIndent: 16,
                    children: [
                      if (visible.isEmpty)
                        const ListTile(title: Text('没有匹配的节点')),
                      for (final entry in visible)
                        Builder(
                          builder: (context) {
                            final first = entry.value.first;
                            final redacted = OnqRedactor.nodeName(
                              first.originalName,
                            );
                            return CheckboxListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              value: _selected.contains(entry.key),
                              onChanged: (value) => setState(() {
                                if (value == true) {
                                  _selected.add(entry.key);
                                } else {
                                  _selected.remove(entry.key);
                                }
                              }),
                              title: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    first.originalName,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  OnqBadge(
                                    redacted.redacted ? '公开为脱敏节点' : '保留原名',
                                    tone: redacted.redacted
                                        ? OnqTone.good
                                        : OnqTone.neutral,
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${first.protocol} · ${_summary(entry.value)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                              controlAffinity: ListTileControlAffinity.leading,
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
}
