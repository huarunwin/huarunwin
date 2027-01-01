import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/site_models.dart';
import '../data/site_parser.dart';
import '../data/site_search.dart';
import '../services/app_controller.dart';
import '../services/downloads.dart';
import 'site_page.dart';

class SiteSearchResults extends StatefulWidget {
  const SiteSearchResults({
    super.key,
    required this.controller,
    required this.downloads,
    required this.query,
    required this.active,
  });

  final AppController controller;
  final DownloadManager downloads;
  final String query;
  final bool active;

  bool get searching => active && query.isNotEmpty;

  @override
  State<SiteSearchResults> createState() => SiteSearchResultsState();
}

class SiteSearchResultsState extends State<SiteSearchResults> {
  late SiteSearchIndex index;
  late (int, String) source;
  (int, String) get currentSource => (
    widget.controller.sources.revision,
    widget.controller.sources.active.name,
  );

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    source = currentSource;
    index = SiteSearchIndex(widget.controller.repository);
    if (widget.searching) unawaited(index.load());
  }

  @override
  void didUpdateWidget(SiteSearchResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller || source != currentSource) {
      index.dispose();
      _start();
    } else if (oldWidget.searching != widget.searching) {
      if (widget.searching) {
        unawaited(index.load());
      } else {
        index.pause();
      }
    }
  }

  Future<void> refresh() async {
    setState(() {
      index.dispose();
      index = SiteSearchIndex(widget.controller.repository);
    });
    if (widget.searching) await index.load(refresh: true);
  }

  @override
  void dispose() {
    index.dispose();
    super.dispose();
  }

  String _sections(Iterable<String> paths) {
    const feeds = {
      '/feed': '作者发言',
      '/feed/history': '历史回顾',
      '/feed/releases': '版本发布',
    };
    final allFeeds = feeds.keys.every(paths.contains);
    return paths
        .map((path) {
          if (allFeeds && feeds.containsKey(path)) return '生态动态';
          return feeds[path] ?? SiteRoutes.sections[path]!;
        })
        .toSet()
        .join('、');
  }

  Widget _status(BuildContext context, int count) {
    final controller = widget.controller;
    final appFailure =
        controller.error != null || controller.snapshot?.warning != null;
    final busy = index.loading || index.scanning || controller.loading;
    final failed = [
      if (appFailure) '应用',
      if (index.failed.isNotEmpty) _sections(index.failed),
    ];
    final messages = [
      if (index.loading)
        '正在读取公开目录，已载入 ${index.pageCount} 页'
      else if (index.scanning)
        '正在读取本机缓存'
      else if (controller.loading)
        '正在载入应用目录'
      else if (count == 0)
        '已载入的内容中没有匹配结果'
      else
        '已找到 $count 条结果',
      if (!index.loading && index.remaining.isNotEmpty)
        '${_sections(index.remaining)}尚未搜完',
      if (index.partial.isNotEmpty) '${_sections(index.partial)}仅覆盖部分条目',
      if (failed.isNotEmpty) "${failed.join('、')}未能完整载入",
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (busy)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(),
          ),
        Text(messages.join('。'), style: Theme.of(context).textTheme.bodySmall),
        Wrap(
          spacing: 8,
          children: [
            if (index.loading)
              TextButton(
                onPressed: () => setState(index.pause),
                child: const Text('停止加载'),
              )
            else ...[
              if (index.remaining.isNotEmpty)
                TextButton(
                  onPressed: () => index.load(more: true),
                  child: const Text('搜索其余分页'),
                ),
              if (failed.isNotEmpty)
                TextButton(
                  onPressed: () {
                    if (appFailure) unawaited(controller.load(refresh: true));
                    if (index.failed.isNotEmpty) {
                      unawaited(index.load(retry: true));
                    }
                  },
                  child: const Text('重试'),
                ),
            ],
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.query.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: Text('输入关键词，搜索各栏目和收藏')),
        ),
      );
    }
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([index, controller.favorites]),
      builder: (context, _) {
        final apps = <String, CatalogApp>{
          for (final f in controller.favorites.items)
            if (f.app != null) f.url: f.app!,
          for (final app in controller.snapshot?.apps ?? const <CatalogApp>[])
            app.url: app,
        };
        final term = widget.query.toLowerCase();
        final words = term.split(RegExp(r'\s+'));
        final groups = <String, List<SiteItem>>{};
        final seen = <String>{};
        final exact = <String>{};
        void add(SiteItem item, String group) {
          if (!seen.add(item.url)) return;
          final items = groups.putIfAbsent(group, () => []);
          if (item.title.toLowerCase() == term) {
            exact.add(group);
            items.insert(0, item);
          } else {
            items.add(item);
          }
        }

        void match(SiteItem item, {String? category}) {
          final uri = Uri.tryParse(item.url);
          if (uri == null || !SiteRoutes.isNative(uri)) return;
          final group = category ?? SiteSearchIndex.section(uri);
          if (group == null) return;
          final text = '${item.searchable} ${uri.path} $group'.toLowerCase();
          if (words.every(text.contains)) add(item, group);
        }

        for (final app in apps.values) {
          match(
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
        for (final result in index.matches(words)) {
          add(result.item, result.group);
        }
        for (final f in controller.favorites.items) {
          match(
            SiteItem(title: f.title, url: f.url, summary: f.summary),
            category: f.app != null ? '应用' : null,
          );
        }
        // Put exact title matches before incidental mentions in descriptions.
        final order = ['应用', ...SiteRoutes.sections.values];
        final rows = <Object>[
          for (final group in [
            ...order.where(exact.contains),
            ...order.where((g) => !exact.contains(g)),
          ])
            if (groups[group] case final items?) ...[
              '$group · ${items.length}',
              ...items,
            ],
        ];
        return SliverList.builder(
          itemCount: rows.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) return _status(context, seen.length);
            final row = rows[i - 1];
            if (row is String) {
              return Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 6),
                child: Text(row, style: Theme.of(context).textTheme.titleSmall),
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
                  : Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => openPublicPage(
                context,
                item.url,
                controller,
                widget.downloads,
                fallback: app,
              ),
            );
          },
        );
      },
    );
  }
}
