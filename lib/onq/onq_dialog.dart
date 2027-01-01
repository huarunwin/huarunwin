import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

bool useOnqSheet(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 700;

// Use the host navigator so the invitation also covers FlClash's proxy picker.
// Both ONQ sheets keep the same breakpoint as the multi-step editor.
Future<T?> showOnqDialog<T>({
  required BuildContext context,
  required String title,
  required double initialHeight,
  required WidgetBuilder content,
  WidgetBuilder? trailing,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final scrim = prism.ColorSchemeExtension(prism.Theme.of(context).colorScheme)
      .modalScrim;
  Widget page(BuildContext ctx) =>
      _OnqSheet(title: title, content: content, trailing: trailing);
  if (useOnqSheet(context)) {
    final media = MediaQuery.of(context);
    final available = media.size.height - media.padding.top;
    final height = initialHeight + media.padding.bottom;
    final fraction = (height / available).clamp(.2, .9);

    return navigator.push(
      prism.SnapSheetRoute<T>(
        sheetBarrierColor: scrim,
        barrierLabel: '关闭',
        fitsContent: true,
        detents: [fraction, if (fraction < .9) .9],
        builder: (_, _) => Builder(builder: page),
      ),
    );
  }
  return navigator.push(
    prism.FormSheetRoute<T>(
      barrierColor: scrim,
      barrierLabel: '关闭',
      builder: page,
    ),
  );
}

class _OnqSheet extends StatelessWidget {
  const _OnqSheet({required this.title, required this.content, this.trailing});
  final String title;
  final WidgetBuilder content;
  final WidgetBuilder? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final base = prism.Theme.of(context);
    final palette = base.colorScheme.copyWith(
      primary: colors.primary,
      onPrimary: colors.onPrimary,
      onSurface: colors.onSurface,
      onSurfaceVariant: colors.onSurfaceVariant,
      surfaceBright: colors.surfaceBright,
      surfaceContainer: colors.surfaceContainer,
      surface: colors.surface,
    );
    final bottom =
        prism.SheetProvider.of(context)?.type == prism.SheetType.bottomSheet;
    return prism.Theme(
      data: base.copyWith(colorScheme: palette),
      child: Material(
        color: prism.SurfaceLevel.page.colorOf(palette),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              prism.SheetToolBar(
                dragHandle: bottom,
                appBar: prism.TonalButtonTheme(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(
                      height: prism.sheetToolbarHeight,
                      child: Row(
                        children: [
                          prism.IconButton(
                            tooltip: '关闭',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.close_rounded,
                              semanticLabel: '关闭',
                            ),
                          ),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                title,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: prism.AppTextStyle.headline
                                    .of(context)
                                    .copyWith(color: colors.onSurface),
                              ),
                            ),
                          ),
                          if (trailing case final build?)
                            Builder(builder: build)
                          else
                            const SizedBox.square(dimension: 48),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  primary: bottom,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Builder(builder: content),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OnqSheetCard extends StatelessWidget {
  const OnqSheetCard({super.key, required this.padding, required this.child});
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => prism.Surface(
    color: prism.SurfaceLevel.card.colorOf(prism.Theme.of(context).colorScheme),
    shape: prism.AppShape.xl,
    child: Padding(padding: padding, child: child),
  );
}

class OnqSheetNote extends StatelessWidget {
  const OnqSheetNote(this.icon, this.text, {super.key, this.color});
  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, color: tint, size: 17),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: prism.AppTextStyle.footnote
                .of(context)
                .copyWith(color: tint, height: 1.45),
          ),
        ),
      ],
    );
  }
}

enum OnqTone { neutral, primary, good, warn, bad }

({Color bg, Color fg}) onqToneColors(BuildContext context, OnqTone tone) {
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (tone) {
    OnqTone.neutral => (
      bg: scheme.surfaceContainerHigh,
      fg: scheme.onSurfaceVariant,
    ),
    OnqTone.primary => (
      bg: scheme.primaryContainer.withValues(alpha: dark ? .55 : .8),
      fg: dark ? scheme.primary : scheme.onPrimaryContainer,
    ),
    OnqTone.good => (
      bg: (dark ? const Color(0xFF1A3A28) : const Color(0xFFE6F6EC)),
      fg: (dark ? const Color(0xFF7BE0A0) : const Color(0xFF157347)),
    ),
    OnqTone.warn => (
      bg: (dark ? const Color(0xFF3E2D14) : const Color(0xFFFFF3DD)),
      fg: (dark ? const Color(0xFFFFC875) : const Color(0xFF9A5B00)),
    ),
    OnqTone.bad => (
      bg: scheme.errorContainer.withValues(alpha: dark ? .55 : .85),
      fg: dark ? scheme.error : scheme.onErrorContainer,
    ),
  };
}

OnqTone onqLatencyTone(num? delayMs) {
  if (delayMs == null) return OnqTone.neutral;
  if (delayMs < 150) return OnqTone.good;
  if (delayMs < 400) return OnqTone.warn;
  return OnqTone.bad;
}

class OnqBadge extends StatelessWidget {
  const OnqBadge(
    this.label, {
    super.key,
    this.tone = OnqTone.neutral,
    this.icon,
    this.tabular = false,
  });

  final String label;
  final OnqTone tone;
  final IconData? icon;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final palette = onqToneColors(context, tone);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: palette.fg),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: palette.fg,
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabular
                      ? const [FontFeature.tabularFigures()]
                      : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OnqStepHeader extends StatelessWidget {
  const OnqStepHeader({super.key, required this.step, required this.summary});

  final int step;
  final String summary;

  static const _labels = ['核对记录', '选择节点', '公开预览'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < _labels.length; i++) ...[
              if (i > 0)
                Expanded(
                  child: Container(
                    height: 2,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: i < step
                          ? colors.primary
                          : colors.outlineVariant.withValues(alpha: .6),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i + 1 <= step
                          ? colors.primary
                          : colors.surfaceContainerHighest,
                    ),
                    child: i + 1 < step
                        ? Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: colors.onPrimary,
                          )
                        : Text(
                            '${i + 1}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: i + 1 == step
                                  ? colors.onPrimary
                                  : colors.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _labels[i],
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: i + 1 == step
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                      fontWeight: i + 1 == step
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text(
          summary,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class OnqNoticeBanner extends StatelessWidget {
  const OnqNoticeBanner({
    super.key,
    required this.icon,
    required this.text,
    this.tone = OnqTone.neutral,
  });

  final IconData icon;
  final String text;
  final OnqTone tone;

  @override
  Widget build(BuildContext context) {
    final palette = onqToneColors(context, tone);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 17, color: palette.fg),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.fg,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OnqBottomBar extends StatelessWidget {
  const OnqBottomBar({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(
            color: colors.outlineVariant.withValues(alpha: .55),
            width: 1 / MediaQuery.devicePixelRatioOf(context),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
