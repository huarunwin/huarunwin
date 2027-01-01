import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/site_models.dart';
import '../data/site_parser.dart';
import '../services/app_controller.dart';
import '../services/downloads.dart';
import 'catalog_controls.dart';
import 'page_components.dart';
import 'site_page.dart';

class LocalSearchPage extends StatefulWidget {
  const LocalSearchPage({
    super.key,
    required this.controller,
    required this.downloads,
  });

  final AppController controller;
  final DownloadManager downloads;

  @override
  State<LocalSearchPage> createState() => _LocalSearchPageState();
}

class _LocalSearchPageState extends State<LocalSearchPage> {
  final search = TextEditingController();
  final pages = <String, SiteItem>{};
  StreamSubscription<List<SiteItem>>? subscription;
  bool scanning = true;
  late (int, String) source;

  (int, String) get currentSource => (
    widget.controller.sources.revision,
    widget.controller.sources.active.name,
  );

  @override
  void initState() {
    super.initState();
    widget.controller.sources.addListener(_sourceChanged);
    _scan();
  }

  void _sourceChanged() {
    if (currentSource != source) setState(_scan);
  }

  void _scan() {
    source = currentSource;
    subscription?.cancel();
    pages.clear();
    scanning = true;
    subscription = widget.controller.repository.localPages().listen(
      (items) {
        if (!mounted) return;
        setState(() {
          for (final item in items) {
            final previous = pages[item.url];
            if (previous == null ||
                previous.subtitle.isEmpty && item.subtitle.isNotEmpty) {
              pages[item.url] = item;
            }
          }
        });
      },
      onDone: () {
        if (mounted) setState(() => scanning = false);
      },
    );
  }

  @override
  void dispose() {
    widget.controller.sources.removeListener(_sourceChanged);
    subscription?.cancel();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.controller,
      widget.controller.favorites,
    ]),
    builder: (context, _) {
      final controller = widget.controller;
      final apps = <String, CatalogApp>{
        for (final f in controller.favorites.items)
          if (f.app != null) f.url: f.app!,
        for (final app in controller.snapshot?.apps ?? const <CatalogApp>[])
          app.url: app,
      };
      final query = search.text.trim().toLowerCase();
      final words = query.split(RegExp(r'\s+'));
      final groups = <String, List<SiteItem>>{};
      final seen = <String>{};
      void add(SiteItem item, {String? category}) {
        final uri = Uri.tryParse(item.url);
        if (uri == null || !SiteRoutes.isNative(uri) || !seen.add(item.url)) {
          return;
        }
        final group =
            category ?? SiteRoutes.sections['/${uri.pathSegments.firstOrNull}'];
        if (group == null) return;
        final haystack = '${item.searchable} ${uri.path} $group'.toLowerCase();
        if (words.every(haystack.contains)) {
          groups.putIfAbsent(group, () => []).add(item);
        }
      }

      if (query.isNotEmpty) {
        for (final app in apps.values) {
          add(
            SiteItem(
              title: app.name,
              url: app.url,
              summary: app.description,
              subtitle: app.type.label,
              badges: [
                app.alias,
                app.core,
                ...app.platforms,
                ...app.environments,
                ...app.badges,
              ],
            ),
            category: '应用',
          );
        }
        for (final item in pages.values) {
          add(item);
        }
        for (final f in controller.favorites.items) {
          add(
            SiteItem(title: f.title, url: f.url, summary: f.summary),
            category: f.kind.label,
          );
        }
      }
      final rows = <Object>[
        for (final e in groups.entries) ...[
          '${e.key} · ${e.value.length}',
          ...e.value,
        ],
      ];
      final compact = MediaQuery.sizeOf(context).width < 600;
      return Scaffold(
        body: PageSafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 32,
              PageSafeArea.topInsetOf(context) + 16,
              compact ? 16 : 32,
              0,
            ),
            child: CustomScrollView(
              slivers: [
                SliverList.list(
                  children: [
                    const PageHeader(title: '跨栏目搜索', showBackButton: true),
                    CatalogSearchField(
                      controller: search,
                      compact: compact,
                      autofocus: true,
                      hintText: '搜索本机内容和收藏',
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    if (scanning)
                      const LinearProgressIndicator(semanticsLabel: '正在读取本机缓存'),
                    if (query.isNotEmpty && rows.isEmpty && !scanning)
                      const Padding(
                        padding: EdgeInsets.only(top: 32),
                        child: Center(child: Text('本机没有匹配的内容')),
                      ),
                  ],
                ),
                SliverList.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    if (row is String) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 18, bottom: 6),
                        child: Text(
                          row,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      );
                    }
                    final item = row as SiteItem;
                    final app = apps[item.url];
                    final summary = [
                      item.subtitle,
                      item.summary,
                    ].where((s) => s.isNotEmpty).join(' · ');
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        app == null
                            ? siteIcon(Uri.parse(item.url).path)
                            : Icons.apps_rounded,
                      ),
                      title: Text(item.title),
                      subtitle: summary.isEmpty
                          ? null
                          : Text(
                              summary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onTap: () => openPublicPage(
                        context,
                        item.url,
                        controller,
                        widget.downloads,
                        fallback: app,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
