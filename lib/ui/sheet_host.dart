import 'package:fl_clash/common/app_localizations.dart' show AppUiLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'theme.dart';

/// Prism reads the layout at the call site and the theme above the navigator.
class SheetHost extends StatelessWidget {
  const SheetHost({super.key, required this.child});

  static const localizations = [
    ...GlobalMaterialLocalizations.delegates,
    AppUiLocalizations.delegate,
  ];

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return prism.ViewScope(
      size: size,
      isMobile: size.width < compactLayoutBreakpoint,
      child: prism.Theme(
        data: prism.ThemeData(brightness: Theme.of(context).brightness),
        child: IconTheme(data: IconTheme.of(context), child: child),
      ),
    );
  }
}
