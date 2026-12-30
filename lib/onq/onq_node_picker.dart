import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/page_components.dart';
import 'onq_models.dart';
import 'onq_redactor.dart';

class OnqNodePicker extends StatefulWidget {
  const OnqNodePicker({super.key, required this.rounds, required this.preview});
  final List<OnqMeasurementRound> rounds;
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
  SharedPreferences? _preferences;

  String get _key => 'onq.selection.${widget.rounds.first.profileId}';
  bool _stable(String key) => key.startsWith('v2:');

  @override
  void initState() {
    super.initState();
    var distinct = 0;
    for (final round in widget.rounds) {
      for (final node in round.nodes) {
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
    final values = [
      for (final result in results)
        if (result.status == OnqResultStatus.success && result.delayMs != null)
          result.delayMs!,
    ]..sort();
    final count = values.length;
    final median = count == 0
        ? '—'
        : '${(values[(count - 1) ~/ 2] + values[count ~/ 2]) / 2} ms';
    return '$count/${results.length} 成功 · 中位数 $median';
  }

  @override
  Widget build(BuildContext context) {
    final domain = OnqRedactor.safeDomain(
      widget.rounds.first.subscriptionDomain,
    );
    return Scaffold(
      body: PageSafeArea(
        child: !_ready
            ? const Center(child: CircularProgressIndicator())
            : ContentPage(
                title: '选择分享节点',
                showBackButton: true,
                children: [
                  const Text('原名仅供本机辨认。每个节点保留所选轮次中的成功和失败记录。'),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: () =>
                            setState(() => _selected.addAll(_groups.keys)),
                        child: const Text('全选'),
                      ),
                      TextButton(
                        onPressed: () => setState(_selected.clear),
                        child: const Text('取消全选'),
                      ),
                      TextButton(
                        onPressed: () => setState(
                          () => _selected.removeWhere(
                            (key) => OnqRedactor.nodeName(
                              _groups[key]!.first.originalName,
                            ).redacted,
                          ),
                        ),
                        child: const Text('排除脱敏节点'),
                      ),
                    ],
                  ),
                  PageSection(
                    title: '已选 ${_selected.length} / ${_groups.length} 个节点',
                    children: [
                      for (final entry in _groups.entries)
                        CheckboxListTile(
                          value: _selected.contains(entry.key),
                          onChanged: (value) => setState(() {
                            if (value == true) {
                              _selected.add(entry.key);
                            } else {
                              _selected.remove(entry.key);
                            }
                          }),
                          title: Text(entry.value.first.originalName),
                          subtitle: Text(
                            '公开为「${OnqRedactor.nodeName(entry.value.first.originalName).name}」 · ${entry.value.first.protocol}\n${_summary(entry.value)}',
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                    ],
                  ),
                  if (domain != null)
                    SwitchListTile(
                      value: _includeDomain,
                      onChanged: (value) =>
                          setState(() => _includeDomain = value),
                      title: const Text('公开订阅域名'),
                      subtitle: Text(domain),
                    ),
                  if (_preferences != null && _groups.keys.any(_stable))
                    SwitchListTile(
                      value: _remember,
                      onChanged: _busy ? null : _toggleMemory,
                      title: const Text('记住此订阅的节点选择'),
                      subtitle: const Text('预览时保存在本机。订阅更新或节点身份不明时需重新选择。'),
                    ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _selected.isEmpty || _busy ? null : _preview,
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('检查脱敏并预览 JSON'),
                  ),
                ],
              ),
      ),
    );
  }
}
