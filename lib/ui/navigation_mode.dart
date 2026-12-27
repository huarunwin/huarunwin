import 'package:material_ui/material_ui.dart';

import 'navigation_icon.dart';
import 'theme.dart';

const resourcesNavigationLabel = '资源';
const proxyNavigationLabel = '翻墙';

enum HomeNavigationMode {
  regular('常规模式', [
    ('发现', NavigationIcon.discovery()),
    ('VPS', NavigationIcon.cloud()),
    ('机场', NavigationIcon.airplane()),
    (proxyNavigationLabel, NavigationIcon.cat()),
    ('设置', NavigationIcon.settings()),
  ]),
  proxyFirst('翻墙优先', [
    ('仪表盘', NavigationIcon.cat()),
    ('代理', Icon(Icons.hub_outlined)),
    ('配置', Icon(Icons.description_outlined)),
    ('发现', NavigationIcon.discovery()),
    ('设置', NavigationIcon.settings()),
  ]);

  const HomeNavigationMode(this.label, this.destinations);

  List<String> get sidebarGroups => this == proxyFirst
      ? const [proxyNavigationLabel, resourcesNavigationLabel]
      : const [resourcesNavigationLabel, proxyNavigationLabel];

  final String label;
  final List<(String, Widget)> destinations;
}

class NavigationPreview extends StatelessWidget {
  const NavigationPreview({super.key, required this.mode, this.wide = false});

  final HomeNavigationMode mode;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (wide) {
      return SizedBox(
        height: 64,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.surfaceBright,
              shape: surfaceShape(10),
            ),
            child: SizedBox(
              width: 156,
              child: Column(
                children: [
                  for (final (index, label) in mode.sidebarGroups.indexed) ...[
                    if (index != 0)
                      Divider(
                        height: 1,
                        indent: 12,
                        endIndent: 12,
                        color: colors.outlineVariant,
                      ),
                    SizedBox(
                      height: 31,
                      child: Row(
                        children: [
                          const SizedBox(width: 12),
                          IconTheme(
                            data: IconThemeData(
                              size: 16,
                              color: index == 0
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                            child: label == proxyNavigationLabel
                                ? const NavigationIcon.cat()
                                : const NavigationIcon.discovery(),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            label,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.surfaceBright,
            shape: surfaceShape(1000),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, (label, icon)) in mode.destinations.indexed)
                  _destination(colors, label, icon, index == 0),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _destination(
    ColorScheme colors,
    String label,
    Widget icon,
    bool active,
  ) {
    final color = active ? colors.primary : colors.onSurfaceVariant;
    return Container(
      width: 40,
      height: 44,
      decoration: active
          ? ShapeDecoration(
              color: colors.surfaceContainer,
              shape: surfaceShape(1000),
            )
          : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconTheme(
            data: IconThemeData(color: color, size: 22),
            child: icon,
          ),
          Text(
            label,
            textScaler: TextScaler.noScaling,
            style: TextStyle(color: color, fontSize: 11, height: 1.3),
          ),
        ],
      ),
    );
  }
}
