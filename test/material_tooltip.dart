import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The SDK finder only recognizes legacy Tooltip when RawTooltip omits the
// semantic message because the surrounding button already announces it.
Finder materialTooltip(String message) => find.byWidgetPredicate(
  (widget) => widget is Tooltip && widget.message == message,
  description: 'Material tooltip "$message"',
);
