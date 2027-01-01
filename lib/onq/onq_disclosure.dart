import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:url_launcher/url_launcher.dart';

import '../ui/page_components.dart';
import 'onq_dialog.dart';
import 'onq_github_client.dart';

const _purpose = '自愿分享脱敏后的测速与服务检测，帮大家看清不同地区和运营商下的真实线路表现。';
const onqDraftNotice = '协议草案阶段：请仅用模拟数据测试，暂勿提交真实记录。';

class OnqIntroduction extends StatelessWidget {
  const OnqIntroduction({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SurfacePanel(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: onqToneColors(context, OnqTone.primary).bg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    Icons.monitor_heart_outlined,
                    size: 18,
                    color: onqToneColors(context, OnqTone.primary).fg,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      'ONQ · 开放网络质量共建计划',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '本机脱敏 · 直投 GitHub · 零中转服务器',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => showOnqDisclosure(context),
                child: const Text('了解 ONQ'),
              ),
            ],
          ),
          const OnqNoticeBanner(
            icon: Icons.science_outlined,
            text: onqDraftNotice,
            tone: OnqTone.warn,
          ),
        ],
      ),
    );
  }
}

Future<void> showOnqDisclosure(BuildContext context) => showOnqDialog<void>(
  context: context,
  title: '了解 ONQ',
  initialHeight: 456,
  content: (ctx) {
    final colors = Theme.of(ctx).colorScheme;
    final primaryTone = onqToneColors(ctx, OnqTone.primary);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        OnqSheetCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: primaryTone.bg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                        Icons.public_rounded,
                        color: primaryTone.fg,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          'Open Network Quality',
                          style: prism.AppTextStyle.headline
                              .of(ctx)
                              .copyWith(color: colors.onSurface),
                        ),
                        Text(
                          '开放网络质量共建计划',
                          style: prism.AppTextStyle.footnote
                              .of(ctx)
                              .copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Text(
                _purpose,
                style: prism.AppTextStyle.subheadline
                    .of(ctx)
                    .copyWith(color: colors.onSurface, height: 1.45),
              ),
              const Divider(height: 1),
              const _DisclosurePoint(
                icon: Icons.shield_outlined,
                title: '完全自愿，本机脱敏',
                detail: '不上传订阅链接、凭据、节点地址与 IP；未通过规则的名称统一替换为「脱敏节点」。',
              ),
              const _DisclosurePoint(
                icon: Icons.code_rounded,
                title: '直投 GitHub，零中转',
                detail: '开源客户端由你确认后直接提交到公开 Issue，不经过华润赢或任何第三方服务器。',
              ),
              const _DisclosurePoint(
                icon: Icons.visibility_outlined,
                title: '公开透明，人人可复算',
                detail: '你的 GitHub 账号、发帖时间和正文都会公开留档，建议先在预览中逐项核对。',
              ),
            ],
          ),
        ),
        const OnqNoticeBanner(
          icon: Icons.science_outlined,
          text: onqDraftNotice,
          tone: OnqTone.warn,
        ),
        const Row(
          children: [
            Expanded(child: _SourceLink('协议与仓库', OnqGithubClient.repository)),
            SizedBox(width: 8),
            Expanded(child: _SourceLink('客户端源码', 'huarunwin/huarunwin')),
          ],
        ),
      ],
    );
  },
);

class _DisclosurePoint extends StatelessWidget {
  const _DisclosurePoint({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: colors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                title,
                style: prism.AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .copyWith(color: colors.onSurface),
              ),
              Text(
                detail,
                style: prism.AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: colors.onSurfaceVariant, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SourceLink extends StatelessWidget {
  const _SourceLink(this.label, this.repository);
  final String label;
  final String repository;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        backgroundColor: colors.surfaceContainerHigh,
        foregroundColor: colors.onSurface,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      icon: const Icon(Icons.open_in_new_rounded, size: 16),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      onPressed: () async {
        final url = Uri.https('github.com', '/$repository');
        try {
          if (await launchUrl(url, mode: LaunchMode.externalApplication)) {
            return;
          }
        } on Exception {
          // Keep the address available if the system has no browser.
        }
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: const Text('请在浏览器中打开'),
            content: SelectableText(url.toString()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭'),
              ),
            ],
          ),
        );
      },
    );
  }
}
