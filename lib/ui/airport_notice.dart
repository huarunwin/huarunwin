import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../data/site_models.dart';
import 'page_components.dart';
import 'site_reader.dart';

Future<String?> showAirportNotice(
  BuildContext context,
  SiteBlock notice, {
  SiteBlock? target,
}) => prism.showNestedSheet<String>(
  context,
  builder: (_) => _AirportNotice(notice: notice, target: target),
);

class _AirportNotice extends StatefulWidget {
  const _AirportNotice({required this.notice, this.target});

  final SiteBlock notice;
  final SiteBlock? target;

  @override
  State<_AirportNotice> createState() => _AirportNoticeState();
}

class _AirportNoticeState extends State<_AirportNotice> {
  final _anchors = <SiteBlock, GlobalKey>{};
  final _expanded = <SiteBlock>{};

  @override
  void initState() {
    super.initState();
    final target = widget.target;
    bool contains(SiteBlock block) =>
        block == target || block.children.any(contains);
    void initialize(SiteBlock block) {
      if (block.kind == BlockKind.disclosure &&
          (block.open || target != null && contains(block))) {
        _expanded.add(block);
      }
      block.children.forEach(initialize);
    }

    widget.notice.children.forEach(initialize);
    if (target != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final anchor = _anchors[target]?.currentContext;
        if (anchor != null) Scrollable.ensureVisible(anchor);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final heading = notice.children
        .where((child) => child.kind == BlockKind.heading)
        .firstOrNull;
    final navigator = prism.sheetNavigatorOf(context);
    final compact = prism.SheetProvider.of(context)!.type.isCompact;
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: notice.text,
              actions: [
                IconButton(
                  tooltip: '关闭',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => navigator.pop(),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                primary: true,
                child: SelectionArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final child in notice.children)
                        if (child != heading)
                          SiteBlockView(
                            block: child,
                            depth: 1,
                            flat: true,
                            anchors: _anchors,
                            expanded: _expanded,
                            onExpansion: (block, value) => setState(() {
                              value
                                  ? _expanded.add(block)
                                  : _expanded.remove(block);
                            }),
                            onLink: (url) => navigator.pop(url),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
