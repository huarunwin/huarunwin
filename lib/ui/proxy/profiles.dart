import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../data/proxy_profile.dart';
import '../../services/proxy_controller.dart';
import '../adaptive_dialog.dart';
import '../page_components.dart';

String byteSize(int? bytes) {
  if (bytes == null) return '—';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var figure = bytes.toDouble();
  var index = 0;
  while (figure >= 1024 && index < units.length - 1) {
    index++;
    figure /= 1024;
  }
  return '${figure.toStringAsFixed(index == 0 || figure >= 100 ? 0 : 1)} ${units[index]}';
}

String profileSummary(ProxyProfile profile) {
  final usage = profile.quota;
  final total = usage['total'];
  final used = (usage['upload'] ?? 0) + (usage['download'] ?? 0);
  final expiry = usage['expire'] ?? 0;
  return [
    '${profile.nodes} 个节点',
    if (total != null && total > 0) '${byteSize(used)} / ${byteSize(total)}',
    if (expiry > 0 && expiry <= 8640000000000)
      '${DateTime.fromMillisecondsSinceEpoch(expiry * 1000).toLocal().toString().split(' ').first} 到期',
  ].join(' · ');
}

// FlClash profile_detail.dart, adapted 2026-12-27. Show names and counts
// without disclosing subscription URLs or node credentials in the overview.
List<(String, int)> profileStats(ProxyProfile profile) => [
  ('分组', (profile.body['proxy-groups'] as List?)?.length ?? 0),
  ('节点', profile.nodes),
  ('规则', (profile.body['rules'] as List?)?.length ?? 0),
];

Future<void> showProfileDetail(
  BuildContext context,
  ProxyController controller,
) => showAdaptiveForm<void>(
  context: context,
  builder: (dialog) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final profile = controller.current;
      if (profile == null) {
        return AdaptiveDialog(
          title: '配置',
          content: const Text('尚未添加配置'),
          actions: TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('关闭'),
          ),
        );
      }
      final theme = Theme.of(context);
      return AdaptiveDialog(
        title: profile.name,
        scrollable: false,
        content: SizedBox(
          width: 460,
          height: 420,
          child: ListView(
            children: [
              if (controller.busy) const LinearProgressIndicator(),
              if (controller.error case final error?)
                Text(error, style: TextStyle(color: theme.colorScheme.error)),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(profile.url == null ? '本地配置' : '订阅信息'),
                subtitle: Text(profileSummary(profile)),
                trailing: profile.url == null
                    ? null
                    : IconButton(
                        tooltip: '更新订阅',
                        icon: const Icon(Icons.sync_rounded),
                        onPressed: controller.busy
                            ? null
                            : () => controller.update(profile),
                      ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('上次更新'),
                subtitle: Text(
                  profile.updated.toLocal().toString().split('.').first,
                ),
              ),
              for (final (title, field) in const [
                ('分组', 'proxy-groups'),
                ('节点', 'proxies'),
                ('规则', 'rules'),
              ])
                if ((profile.body[field] as List?) case final entries?
                    when entries.isNotEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('$title · ${entries.length}'),
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 224),
                        child: ListView.builder(
                          key: ValueKey((profile.updated, field)),
                          primary: false,
                          shrinkWrap: true,
                          itemCount: entries.length,
                          itemBuilder: (context, index) {
                            final item = entries[index];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                item is String
                                    ? item
                                    : [
                                        item['name'],
                                        item['type'],
                                      ].whereType<String>().join(' · '),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
            ],
          ),
        ),
        actions: Wrap(
          spacing: 10,
          children: [
            TextButton(
              onPressed: controller.busy
                  ? null
                  : () => editProfile(context, controller, previous: profile),
              child: const Text('编辑配置'),
            ),
            TextButton(
              onPressed: controller.busy
                  ? null
                  : () => showProfiles(context, controller),
              child: const Text('管理配置'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('完成'),
            ),
          ],
        ),
      );
    },
  ),
);

Future<void> showProfiles(
  BuildContext context,
  ProxyController controller,
) => showAdaptiveForm<void>(
  context: context,
  builder: (context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final profiles = controller.profiles;
      return AdaptiveDialog(
        title: '配置',
        scrollable: false,
        content: SizedBox(
          width: 460,
          height: 440,
          child: ListView(
            children: [
              if (controller.busy) const LinearProgressIndicator(),
              if (controller.error case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (profiles.items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('添加订阅或从本机导入配置，随时切换。'),
                ),
              for (final profile in profiles.items)
                ListTile(
                  key: ValueKey(profile.id),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    !controller.inactive && profile.id == profiles.selected
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    color:
                        !controller.inactive && profile.id == profiles.selected
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(
                    profile.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      profileSummary(profile),
                      '${profile.url == null ? '本地' : '订阅'} · ${profile.updated.toLocal().toString().substring(0, 16)}',
                    ].join('\n'),
                  ),
                  onTap: controller.busy
                      ? null
                      : () async {
                          if (((!controller.inactive &&
                                      profile.id == profiles.selected) ||
                                  await controller.select(profile)) &&
                              context.mounted) {
                            Navigator.pop(context);
                          }
                        },
                  trailing: PopupMenuButton<String>(
                    enabled: !controller.busy,
                    tooltip: '管理${profile.name}',
                    itemBuilder: (_) => [
                      if (profile.url != null)
                        const PopupMenuItem(
                          value: 'update',
                          child: Text('更新订阅'),
                        ),
                      const PopupMenuItem(value: 'edit', child: Text('编辑配置')),
                      const PopupMenuItem(value: 'delete', child: Text('删除配置')),
                    ],
                    onSelected: (action) async {
                      switch (action) {
                        case 'edit':
                          await editProfile(
                            context,
                            controller,
                            previous: profile,
                          );
                        case 'update':
                          await controller.update(profile);
                        case 'delete':
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                              title: const Text('删除配置？'),
                              content: Text('将从本机删除“${profile.name}”及其节点选择。'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialog),
                                  child: const Text('取消'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dialog, true),
                                  child: const Text('删除'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) await controller.remove(profile);
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
        actions: DialogActionsRow(
          onCancel: () => Navigator.pop(context),
          cancelLabel: '关闭',
          confirmLabel: '添加配置',
          onConfirm: () => editProfile(context, controller),
        ),
      );
    },
  ),
);

Future<void> editProfile(
  BuildContext context,
  ProxyController controller, {
  ProxyProfile? previous,
}) => showAdaptiveForm<void>(
  context: context,
  enableDrag: false,
  builder: (_) => _ProfileForm(controller: controller, previous: previous),
);

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({required this.controller, this.previous});
  final ProxyController controller;
  final ProxyProfile? previous;
  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  late bool subscription =
      widget.previous == null || widget.previous?.url != null;
  late final _name = TextEditingController(text: widget.previous?.name);
  late final _url = TextEditingController(
    text: widget.previous?.url?.toString(),
  );
  late final _body = TextEditingController(
    text: widget.previous == null || widget.previous?.url != null
        ? ''
        : const JsonEncoder.withIndent('  ').convert(widget.previous!.body),
  );
  bool busy = false;
  bool visible = false;
  String? error;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final ok = await widget.controller.importProfile(
      name: _name.text,
      url: subscription ? _url.text : null,
      content: subscription ? null : _body.text,
      previous: widget.previous,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        busy = false;
        error = widget.controller.error ?? '请稍后重试';
      });
    }
  }

  Future<void> _file() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final contents = await widget.controller.pickFile();
      if (mounted && contents != null) _body.text = contents;
    } catch (_) {
      if (mounted) setState(() => error = '无法读取配置，请选择不超过 4 MB 的 UTF-8 文本文件');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AdaptiveDialog(
      title: widget.previous == null ? '添加配置' : '编辑配置',
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('订阅链接')),
                ButtonSegment(value: false, label: Text('本地配置')),
              ],
              showSelectedIcon: false,
              selected: {subscription},
              onSelectionChanged: busy
                  ? null
                  : (v) => setState(() {
                      subscription = v.single;
                      error = null;
                    }),
            ),
            TextField(
              controller: _name,
              enabled: !busy,
              maxLength: 64,
              decoration: const InputDecoration(
                labelText: '配置名称',
                hintText: '选填',
                counterText: '',
              ),
            ),
            if (subscription)
              TextField(
                key: const ValueKey('proxy-url'),
                controller: _url,
                decoration: InputDecoration(
                  labelText: 'HTTPS 订阅地址',
                  hintText: 'https://',
                  suffixIcon: IconButton(
                    tooltip: visible ? '隐藏链接' : '显示链接',
                    onPressed: () => setState(() => visible = !visible),
                    icon: Icon(
                      visible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
                keyboardType: TextInputType.url,
                enabled: !busy,
                obscureText: !visible,
                autocorrect: false,
                enableSuggestions: false,
              )
            else ...[
              OutlinedButton.icon(
                onPressed: busy ? null : _file,
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('选择配置文件'),
              ),
              TextField(
                key: const ValueKey('proxy-text'),
                controller: _body,
                decoration: const InputDecoration(
                  labelText: '配置内容',
                  hintText: '粘贴 Clash YAML、JSON 或分享链接',
                ),
                minLines: 3,
                maxLines: 6,
                enabled: !busy,
                autocorrect: false,
                enableSuggestions: false,
              ),
            ],
            Text(
              subscription
                  ? '仅从提供的地址获取配置。订阅可能包含凭据，请只使用可信来源。'
                  : '只导入内联节点和规则。不会启用配置内的外部控制器或脚本。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (busy) const LinearProgressIndicator(),
            if (error case final reason?)
              Text(
                reason,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: DialogActionsRow(
        onCancel: () => Navigator.maybePop(context),
        confirmLabel: busy ? '处理中…' : '保存',
        onConfirm: _save,
      ),
    ),
  );
}
