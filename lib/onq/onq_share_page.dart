import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ui/page_components.dart';
import 'onq_github_client.dart';
import 'onq_measurement_store.dart';
import 'onq_models.dart';
import 'onq_node_picker.dart';
import 'onq_redactor.dart';
import 'onq_submission.dart';

class OnqSharePage extends StatefulWidget {
  const OnqSharePage({super.key, required this.store});

  final OnqMeasurementStore store;

  @override
  State<OnqSharePage> createState() => _OnqSharePageState();
}

class _OnqSharePageState extends State<OnqSharePage> {
  final Set<String> _selected = {};

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final rounds = widget.store.rounds;
      return Scaffold(
        body: PageSafeArea(
          child: ContentPage(
            title: '分享测速数据',
            showBackButton: true,
            children: [
              _intro(context, rounds.length),
              if (rounds.isEmpty)
                _empty(context)
              else ...[
                PageSection(
                  title: '选择记录',
                  bottomSpacing: 16,
                  children: [
                    for (final round in rounds)
                      _roundTile(context, round, _selected.contains(round.id)),
                  ],
                ),
                _actions(context, rounds),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _intro(BuildContext context, int count) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: SurfacePanel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(
            '本地处理 · 用户确认 · 直投 GitHub',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            count == 0
                ? '手动完成节点测速后，记录会保存在本机。你可以稍后选择是否分享。'
                : '选择已经完成的测速记录，检查脱敏结果后再决定是否公开。',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          Text(
            '测速记录不会自动提交。GitHub 账号、发帖时间和最终正文会公开。',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _empty(BuildContext context) => PageSection(
    title: '还没有可分享的记录',
    bottomSpacing: 16,
    children: [
      PageRow(
        title: '先在代理页面手动测试节点',
        subtitle: '完成后，测速记录会保存在本机。',
        icon: Icons.speed_outlined,
      ),
    ],
  );

  Widget _roundTile(
    BuildContext context,
    OnqMeasurementRound round,
    bool selected,
  ) {
    final localDate = round.startedAt.toLocal();
    final success = round.successfulCount;
    final total = round.nodes.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: SurfacePanel(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: selected,
              onChanged: (value) => setState(() {
                if (value == true) {
                  _selected.add(round.id);
                } else {
                  _selected.remove(round.id);
                }
              }),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    '${localDate.year}-${localDate.month.toString().padLeft(2, '0')}-${localDate.day.toString().padLeft(2, '0')} ${localDate.hour.toString().padLeft(2, '0')}:${localDate.minute.toString().padLeft(2, '0')}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    round.profileLabel.isEmpty ? '未命名配置' : round.profileLabel,
                  ),
                  Text(
                    '$success/$total 成功 · ${round.nodes.length} 个节点 · ${round.timeoutMs} ms 超时',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final node in round.nodes.take(6))
                        Chip(
                          avatar: node.status == OnqResultStatus.success
                              ? const Icon(Icons.check, size: 14)
                              : const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 14,
                                ),
                          label: Text(
                            OnqRedactor.nodeName(node.originalName).name,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '删除本轮记录',
              onPressed: () => _removeRound(round),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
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
      await widget.store.remove(round.id);
    }
  }

  Widget _actions(BuildContext context, List<OnqMeasurementRound> rounds) {
    final selected = [
      for (final round in rounds)
        if (_selected.contains(round.id)) round,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text('${selected.length} 轮已选择', textAlign: TextAlign.center),
          FilledButton.icon(
            onPressed: selected.isEmpty
                ? null
                : () => _openPreview(context, selected),
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('选择分享节点'),
          ),
        ],
      ),
    );
  }

  void _openPreview(BuildContext context, List<OnqMeasurementRound> selected) {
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
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OnqNodePicker(
          rounds: selected,
          preview: (nodes, includeDomain) => _OnqPreviewPage(
            submission: OnqSubmissionBuilder.fromRounds(
              selected,
              platform: Platform.operatingSystem,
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
  const _OnqPreviewPage({required this.submission});

  final OnqSubmission submission;

  @override
  State<_OnqPreviewPage> createState() => _OnqPreviewPageState();
}

class _OnqPreviewPageState extends State<_OnqPreviewPage> {
  final _github = OnqGithubClient();
  bool _busy = false;
  bool _submitted = false;

  OnqSubmission get _submission => widget.submission;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageSafeArea(
        child: ContentPage(
          title: '公开预览',
          showBackButton: true,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SurfacePanel(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      '以下内容将公开到 ${OnqGithubClient.repository} 的 Issue',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text('请检查订阅域名、网络条件、公开节点名称和失败记录。'),
                    Text(
                      'GitHub 账号、发帖时间和正文会与这份数据关联。',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            PageSection(
              title: '最终 JSON',
              bottomSpacing: 16,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(
                    _submission.prettyJson,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: FilledButton.icon(
                onPressed: _busy || _submitted ? null : _submit,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_outlined),
                label: Text(
                  _submitted
                      ? '请前往 GitHub 核对 Issue'
                      : _github.configured
                      ? '确认并提交到 GitHub Issue'
                      : 'GitHub 投稿未配置',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final submission = _submission;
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
      final confirmed = await _confirmSubmit(submission);
      if (!mounted || !confirmed) return;
      final issue = await _github.createIssue(
        title: submission.issueTitle,
        body: submission.issueBody,
        token: token,
      );
      if (!mounted) return;
      _submitted = true;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('已提交到 GitHub'),
          content: SelectableText('Issue #${issue.number}\n${issue.htmlUrl}'),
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
      if (error is OnqGithubSubmissionUnknown) _submitted = true;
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

  Future<bool> _confirmSubmit(OnqSubmission submission) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('确认公开分享？'),
          content: const Text(
            '这份 JSON 将以 GitHub Issue 正文公开，GitHub 账号和发帖时间也会与内容关联。请确认你已检查订阅域名、网络条件和节点名称。',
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
