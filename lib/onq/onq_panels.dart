import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:url_launcher/url_launcher.dart';

import '../ui/page_components.dart';
import 'onq_activity.dart';
import 'onq_dialog.dart';
import 'onq_disclosure.dart';
import 'onq_github_client.dart';
import 'onq_measurement_store.dart';
import 'onq_share_page.dart';

Future<void> showOnqPanel(BuildContext context, Widget child) {
  final navigator = GlobalKey<NavigatorState>();
  final sheet = useOnqSheet(context);
  Widget page(BuildContext outer) => NavigatorPopHandler<void>(
    onPopWithResult: (_) => navigator.currentState?.maybePop(),
    child: Navigator(
      key: navigator,
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (context) {
          final colors = Theme.of(context).colorScheme;
          return ScaffoldMessenger(
            child: Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(16, sheet ? 6 : 8, 8, 0),
                      child: SizedBox(
                        height: 36,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (sheet)
                              Container(
                                width: 36,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: colors.outlineVariant,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: IconButton(
                                tooltip: '关闭',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => Navigator.of(outer).pop(),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(child: child),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
  if (sheet) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      builder: (outer) =>
          FractionallySizedBox(heightFactor: .94, child: page(outer)),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (outer) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(width: 680, height: 800, child: page(outer)),
    ),
  );
}

Future<void> saveOnqSetting(
  BuildContext context,
  Future<void> Function() save,
) async {
  try {
    await save();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('未能保存设置，请稍后重试。')));
    }
  }
}

class OnqSettings extends StatelessWidget {
  const OnqSettings({super.key, required this.store});
  final OnqMeasurementStore store;

  @override
  Widget build(BuildContext context) {
    final invites = store.invitations;
    return ListenableBuilder(
      listenable: Listenable.merge([store, invites]),
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const PageHeader(title: '网络质量设置'),
          PageSection(
            title: '本机记录与提醒',
            dividerIndent: 16,
            children: [
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                title: const Text('在本机记录独立延迟和服务检测'),
                subtitle: const Text(
                  '仅保存代理模块日常产生的新结果，不额外测速；滚动保留最近 100 组，关闭后不清空历史。',
                ),
                value: store.recordObservations,
                onChanged: (v) => saveOnqSetting(
                  context,
                  () => store.setRecordObservations(v),
                ),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                title: const Text('显示分享邀请'),
                subtitle: const Text('批量测速达标时弹出 ONQ 邀请，关闭后同步隐藏代理页卡片。'),
                value: invites.enabled,
                onChanged: (v) =>
                    saveOnqSetting(context, () => invites.enable(v)),
              ),
              if (invites.enabled &&
                  invites.resumeAt?.isAfter(DateTime.now()) == true)
                PageRow(
                  icon: Icons.snooze_rounded,
                  title: '分享邀请已暂停',
                  subtitle:
                      '将于 ${invites.resumeAt.toString().substring(0, 16)} 自动恢复',
                  trailing: TextButton(
                    onPressed: () =>
                        saveOnqSetting(context, () => invites.enable(true)),
                    child: const Text('立即恢复'),
                  ),
                ),
            ],
          ),
          PageSection(
            title: '透明与授权',
            children: [
              PageRow(
                icon: Icons.lock_outline_rounded,
                title: '了解 ONQ 与分享安全',
                subtitle: '查看脱敏边界、零中转架构与公开范围',
                trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                onTap: () => showOnqDisclosure(context),
              ),
              PageRow(
                icon: Icons.open_in_new_rounded,
                title: '管理 GitHub 授权',
                subtitle: '前往 GitHub 账户设置查看或撤销应用权限',
                trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                onTap: () => launchUrl(
                  Uri.https('github.com', '/settings/apps/authorizations'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              PageRow(
                icon: Icons.logout_rounded,
                title: '清除本机 GitHub 授权',
                subtitle: '下次分享时重新登录授权；已发布的 Issue 不受影响',
                onTap: () async {
                  final cleared = await OnqGithubTokenStore().forget();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(cleared ? '已清除本机授权。' : '无法访问系统安全存储。'),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const _inviteTitle = '你的测速结果，可以帮助更多人';

enum _InviteAction { pause, disable, review }

/// The dashboard picker is a nested FlClash sheet, not the proxies tab.
/// Listen for saved batches and present above that sheet on the host route.
class OnqPromptListener extends StatefulWidget {
  const OnqPromptListener({
    super.key,
    required this.store,
    required this.host,
    required this.child,
    this.enabled = true,
  });

  final OnqMeasurementStore store;
  final BuildContext host;
  final Widget child;
  final bool enabled;

  @override
  State<OnqPromptListener> createState() => _OnqPromptListenerState();
}

class _OnqPromptListenerState extends State<OnqPromptListener> {
  @override
  void initState() {
    super.initState();
    widget.store.invitations.completedBatch.addListener(_prompt);
  }

  @override
  void didUpdateWidget(OnqPromptListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store == widget.store) return;
    oldWidget.store.invitations.completedBatch.removeListener(_prompt);
    widget.store.invitations.completedBatch.addListener(_prompt);
  }

  @override
  void dispose() {
    widget.store.invitations.completedBatch.removeListener(_prompt);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  Future<void> _prompt() async {
    final host = widget.host;
    if (!widget.enabled ||
        !host.mounted ||
        ModalRoute.of(host)?.isCurrent != true) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.detached) {
      return;
    }
    final store = widget.store;
    final invites = store.invitations;
    final offer = invites.takePrompt(
      store.rounds,
      store.live.profile,
      store.available,
      DateTime.now(),
    );
    if (offer == null) return;
    final choice = await _showInvite(host, offer);
    if (!host.mounted) return;
    switch (choice) {
      case _InviteAction.pause:
        await saveOnqSetting(host, () => invites.postpone(DateTime.now()));
      case _InviteAction.disable:
        await saveOnqSetting(host, () => invites.enable(false));
      case _InviteAction.review:
        await showOnqPanel(host, OnqSharePage(store: store, ids: offer.ids));
      case null:
        return;
    }
  }
}

Future<_InviteAction?> _showInvite(BuildContext context, OnqOffer offer) =>
    showOnqDialog<_InviteAction>(
      context: context,
      title: '分享到 ONQ',
      initialHeight: 452,
      trailing: (ctx) => prism.IconButton(
        tooltip: '了解 ONQ',
        onPressed: () => showOnqDisclosure(ctx),
        icon: const Icon(Icons.info_outline_rounded, semanticLabel: '了解 ONQ'),
      ),
      content: (_) => _InviteContent(offer),
    );

class _InviteContent extends StatelessWidget {
  const _InviteContent(this.offer);
  final OnqOffer offer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final primaryTone = onqToneColors(context, OnqTone.primary);
    final caption = prism.AppTextStyle.footnote
        .of(context)
        .copyWith(color: colors.onSurfaceVariant);
    Widget metric(int value, String label) => Expanded(
      child: Column(
        children: [
          Text(
            '$value',
            style: prism.AppTextStyle.title1
                .of(context, emphasized: true)
                .copyWith(
                  color: colors.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: caption),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OnqSheetCard(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: primaryTone.bg,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                        Icons.monitor_heart_outlined,
                        color: primaryTone.fg,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          _inviteTitle,
                          style: prism.AppTextStyle.headline
                              .of(context)
                              .copyWith(color: colors.onSurface),
                        ),
                        Text(
                          '分享脱敏后的测速结果，帮大家对比不同地区与运营商的真实表现。',
                          style: prism.AppTextStyle.subheadline
                              .of(context)
                              .copyWith(
                                color: colors.onSurfaceVariant,
                                height: 1.4,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainer.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      metric(offer.nodes, '可分享节点'),
                      SizedBox(
                        height: 34,
                        child: VerticalDivider(
                          width: 1,
                          color: colors.outlineVariant,
                        ),
                      ),
                      metric(offer.batches, '未分享轮次'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: OnqSheetNote(
            Icons.shield_outlined,
            '本机脱敏、不经中转，需你预览确认后才直投 GitHub 公开。',
          ),
        ),
        const SizedBox(height: 10),
        const OnqNoticeBanner(
          icon: Icons.science_outlined,
          text: onqDraftNotice,
          tone: OnqTone.warn,
        ),
        const SizedBox(height: 16),
        prism.AlertActions(
          actions: [
            prism.TextButton(
              onPressed: () => Navigator.pop(context, _InviteAction.pause),
              child: const Text('暂不分享（7 天）'),
            ),
            prism.TextButton(
              onPressed: () => Navigator.pop(context, _InviteAction.review),
              child: const Text('查看并分享'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Center(
          child: prism.TextButton(
            onPressed: () => Navigator.pop(context, _InviteAction.disable),
            child: Text('不再提醒', style: caption),
          ),
        ),
      ],
    );
  }
}

class OnqInvite extends StatelessWidget {
  const OnqInvite({
    super.key,
    required this.store,
    required this.host,
    required this.openQuality,
    required this.proxies,
    required this.compact,
  });
  final OnqMeasurementStore store;
  final BuildContext host;
  final VoidCallback openQuality;
  final bool proxies;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final invites = store.invitations;
    final live = store.live;
    return ListenableBuilder(
      listenable: Listenable.merge([store, invites, live]),
      builder: (context, _) {
        if (!proxies && !(compact && live.onProxies)) {
          return const SizedBox.shrink();
        }
        final offer = live.pending > 0
            ? null
            : invites.invitation(
                store.rounds,
                live.profile,
                store.available,
                DateTime.now(),
              );
        if (offer == null && !compact) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final primaryTone = onqToneColors(context, OnqTone.primary);
        Future<void> pause() =>
            saveOnqSetting(host, () => invites.postpone(DateTime.now()));
        return Material(
          color: colors.surface,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
              child: offer == null
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: openQuality,
                        icon: const Icon(
                          Icons.monitor_heart_outlined,
                          size: 18,
                        ),
                        label: const Text('网络质量'),
                      ),
                    )
                  : SurfacePanel(
                      radius: 20,
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Row(
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: primaryTone.bg,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Icon(
                                    Icons.monitor_heart_outlined,
                                    size: 16,
                                    color: primaryTone.fg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      _inviteTitle,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    OnqBadge(
                                      '${offer.nodes} 个节点 · ${offer.batches} 轮未分享',
                                      tone: OnqTone.primary,
                                      tabular: true,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: '了解 ONQ',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => showOnqDisclosure(host),
                                icon: Icon(
                                  Icons.info_outline_rounded,
                                  size: 18,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '本机脱敏 · 直投 GitHub 公开 · $onqDraftNotice',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 2,
                                  children: [
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        foregroundColor:
                                            colors.onSurfaceVariant,
                                      ),
                                      onPressed: pause,
                                      child: const Text('暂不分享（7 天）'),
                                    ),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        foregroundColor:
                                            colors.onSurfaceVariant,
                                      ),
                                      onPressed: () => saveOnqSetting(
                                        host,
                                        () => invites.enable(false),
                                      ),
                                      child: const Text('不再提醒'),
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton(
                                onPressed: () {
                                  showOnqPanel(
                                    host,
                                    OnqSharePage(store: store, ids: offer.ids),
                                  );
                                },
                                child: const Text('查看并分享'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}
