import 'package:material_ui/material_ui.dart';

import '../services/app_download_status.dart';
import '../services/app_library.dart';
import 'components.dart';
import 'page_components.dart';

/// Application information and file controls share the management page's scroll.
class AppLibraryOverview extends StatelessWidget {
  const AppLibraryOverview({
    super.key,
    required this.item,
    required this.onOpenInstallation,
    required this.checking,
    this.action,
    this.warning,
    this.onCheckUpdates,
    this.onViewDetails,
    this.onUninstallInstallation,
    this.onUninstallHelp,
    this.uninstalling = false,
    this.uninstallStatus,
  });

  final LibraryItem item;
  final ValueChanged<AppDownloadStatus> onOpenInstallation;
  final bool checking;
  final Widget? action;
  final String? warning;
  final VoidCallback? onCheckUpdates, onViewDetails, onUninstallHelp;
  final ValueChanged<AppDownloadStatus>? onUninstallInstallation;
  final bool uninstalling;
  final String? uninstallStatus;

  bool _canUninstall(AppDownloadStatus installation) =>
      installation.canUninstallOn(item.platform) &&
      onUninstallInstallation != null;

  Widget _uninstallButton(
    BuildContext context,
    AppDownloadStatus installation, {
    String label = '卸载应用',
  }) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.error,
    ),
    onPressed: uninstalling || checking || item.activeTasks.isNotEmpty
        ? null
        : () => onUninstallInstallation!(installation),
    child: Text(label),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final installed = item.installations;
    final details = item.status?.details;
    final available = item.app?.platforms.contains(item.platform) != true
        ? null
        : details?.versionForPlatform(item.platform!);
    final updateFailed = item.status?.updateCheckFailed == true;
    final localLabel = installed.length > 1
        ? '${installed.length} 个已安装身份'
        : installed.isNotEmpty
        ? '本机版本：${installed.single.version ?? '未读取到版本'}'
        : checking
        ? '正在检查本机安装状态…'
        : warning != null
        ? '尚未确认本机安装状态'
        : '未识别到本机安装的应用';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfacePanel(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (item.app case final app?)
                    AppIcon(app, size: 56)
                  else
                    const IconWell(Icons.apps_rounded, size: 56),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(item.name, style: theme.textTheme.titleLarge),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SelectableText(localLabel),
              if (installed.length == 1) ...[
                const SizedBox(height: 4),
                SelectableText(
                  installed.single.identity ?? '',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (available != null) ...[
                const SizedBox(height: 8),
                SelectableText(
                  !updateFailed && warning == null && item.updateVersion != null
                      ? '可更新至 ${item.updateVersion}'
                      : '${updateFailed ? '上次读取的公开版本' : '公开版本'}：$available',
                ),
                if (installed.length <= 1 &&
                    installed.singleOrNull?.version == null)
                  const Text('缺少本机版本，无法比较更新。'),
              ] else if (item.app != null && !updateFailed) ...[
                const SizedBox(height: 8),
                Text(
                  details == null
                      ? (checking ? '正在检查…' : '尚未检查公开版本')
                      : '暂无该平台的公开版本',
                ),
              ],
              for (final message in [
                ?warning,
                if (updateFailed)
                  details == null ? '更新检查失败，请重试。' : '更新检查失败，已保留上次结果，请重试。',
              ]) ...[
                const SizedBox(height: 8),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              if (uninstallStatus case final status?) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(status)),
                  ],
                ),
              ],
              if (action != null) ...[const SizedBox(height: 16), action!],
              if (installed.length > 1)
                for (final installation in installed) ...[
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(installation.identity ?? ''),
                      const SizedBox(height: 4),
                      Text(
                        '本机版本：${installation.version ?? '未读取到版本'}',
                        style: theme.textTheme.bodySmall,
                      ),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          if (!item.securityHold && installation.canOpenApplication)
                            TextButton(
                              onPressed: () => onOpenInstallation(installation),
                              child: const Text('打开'),
                            ),
                          if (_canUninstall(installation))
                            _uninstallButton(
                              context,
                              installation,
                              label: '卸载',
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              if (onCheckUpdates != null ||
                  onViewDetails != null ||
                  onUninstallHelp != null ||
                  installed.length == 1 && _canUninstall(installed.single)) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    if (onCheckUpdates != null)
                      TextButton(
                        onPressed: checking ? null : onCheckUpdates,
                        child: Text(checking ? '检查中…' : '检查更新'),
                      ),
                    if (onViewDetails != null)
                      TextButton(
                        onPressed: onViewDetails,
                        child: const Text('查看应用介绍'),
                      ),
                    if (installed.length == 1 &&
                        _canUninstall(installed.single))
                      _uninstallButton(context, installed.single),
                    if (onUninstallHelp != null)
                      TextButton(
                        onPressed: onUninstallHelp,
                        child: const Text('卸载指引'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('安装包与资源（${item.files.length}）', style: theme.textTheme.titleSmall),
      ],
    );
  }
}
