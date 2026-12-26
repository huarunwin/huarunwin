// SPDX-License-Identifier: GPL-3.0-only
// Adapted 2026-12-27 from FlClash 0.9.7 widgets/profiles.dart and
// widgets/proxy_groups.dart. See assets/licenses/flclash.txt.
part of 'dashboard.dart';

class _Profiles extends StatelessWidget {
  const _Profiles({required this.c, required this.compact});
  final ProxyController c;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final profile = c.current;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = theme.textTheme.labelMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final quota = profile?.quota;
    final total = quota?['total'] ?? 0;
    final used = (quota?['upload'] ?? 0) + (quota?['download'] ?? 0);
    final expiry = quota?['expire'] ?? 0;
    final date = expiry > 0 && expiry <= 8640000000000
        ? DateTime.fromMillisecondsSinceEpoch(expiry * 1000)
        : null;
    final days = date?.difference(DateTime.now()).inDays;
    final source = profile?.url == null ? '本地' : '订阅';
    final end = date == null
        ? Text(source, style: label)
        : Tooltip(
            message: '${date.toString().split(' ').first} 到期',
            child: Text(
              days! <= 0
                  ? (date.isBefore(DateTime.now()) ? '已到期' : '今天到期')
                  : '剩余 $days 天',
              style: days <= 7 ? label?.copyWith(color: colors.error) : label,
            ),
          );
    final enabled = c.ready && !c.busy;
    void open() => profile == null
        ? editProfile(context, c)
        : showProfileDetail(context, c);
    return _Card(
      icon: Icons.description_outlined,
      title: '配置',
      padding: compact ? 16 : 20,
      onTap: enabled ? open : null,
      action: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (profile?.url != null)
            IconButton(
              tooltip: '更新订阅',
              onPressed: enabled ? () => c.update(profile!) : null,
              icon: const Icon(Icons.sync_rounded, size: 20),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            ),
          Icon(
            profile == null
                ? Icons.add_circle_outline_rounded
                : Icons.chevron_right_rounded,
            size: 22,
            color: colors.primary,
          ),
        ],
      ),
      child: profile == null
          ? const Text('添加订阅或本地配置')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Row(
                  spacing: 6,
                  children: [
                    Expanded(
                      child: Text(
                        profile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (c.profiles.items.length > 1)
                      IconButton(
                        tooltip: '切换配置',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                        onPressed: enabled
                            ? () => showProfiles(context, c)
                            : null,
                      ),
                    if (compact)
                      Flexible(
                        child: FittedBox(fit: BoxFit.scaleDown, child: end),
                      ),
                  ],
                ),
                if (!compact)
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(
                          '更新于 ${profile.updated.toLocal().toString().substring(5, 16)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: label,
                        ),
                      ),
                      end,
                    ],
                  ),
                if (total > 0) ...[
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            '${byteSize(used)} / ${byteSize(total)}',
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ),
                      Text('${(100 * used / total).round()}%', style: label),
                    ],
                  ),
                  LinearProgressIndicator(
                    value: (used / total).clamp(0, 1),
                    minHeight: 6,
                    color: used >= total * .9 ? colors.error : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ] else
                  Row(
                    spacing: 8,
                    children: [
                      for (final (index, stat) in profileStats(profile).indexed)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: [
                              CrossAxisAlignment.start,
                              CrossAxisAlignment.center,
                              CrossAxisAlignment.end,
                            ][index],
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  stat.$2.toString(),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(stat.$1, style: label),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
    );
  }
}

class _Groups extends StatelessWidget {
  const _Groups({required this.c, required this.compact});
  final ProxyController c;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final groups = c.groups;
    final timedOut = groups.where((group) => c.delays[group.now] == -1).length;
    final theme = Theme.of(context);
    final size = compact ? 34.0 : 40.0;
    const overlap = 8.0;
    final icons = [
      for (final group in groups.take(4))
        (group.name, group.name.characters.firstOrNull?.toUpperCase() ?? '·'),
      if (groups.length > 4) ('更多策略组', '+${groups.length - 4}'),
    ];
    return _Card(
      icon: Icons.hub_outlined,
      title: '策略组',
      padding: compact ? 16 : 20,
      onTap: groups.isEmpty ? null : () => showGroups(context, c),
      action: groups.isEmpty
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (timedOut > 0)
                  Text(
                    '$timedOut 超时',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
      child: groups.isEmpty
          ? const Text('暂无可用策略组')
          : Row(
              spacing: 8,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${groups.length}',
                            style:
                                (compact
                                        ? theme.textTheme.headlineMedium
                                        : theme.textTheme.displaySmall)
                                    ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(
                            text: ' 个',
                            style: theme.textTheme.labelLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      height: size,
                      width: icons.length * (size - overlap) + overlap,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          for (final (index, icon) in icons.indexed)
                            PositionedDirectional(
                              start: index * (size - overlap),
                              child: Tooltip(
                                message: icon.$1,
                                child: GroupMonogram(
                                  text: icon.$2,
                                  size: size,
                                  ring: true,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
