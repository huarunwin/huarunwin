import 'dart:async';

import 'package:flutter/foundation.dart';

import 'repository.dart';
import 'site_models.dart';
import 'site_parser.dart';

/// One search session. Queries never enter the repository or the page queue.
class SiteSearchIndex extends ChangeNotifier {
  SiteSearchIndex(this.repository);

  static const directories = [
    '/jichang',
    '/vps',
    '/wiki',
    '/people',
    '/articles',
    '/cores',
    '/protocols',
    '/feed',
    '/feed/history',
    '/feed/releases',
  ];
  final CatalogRepository repository;
  final _entries = <String, ({SiteItem item, String text, String group})>{};
  final _pending = <String, String>{
    for (final path in directories) path: '${SiteRoutes.origin}$path',
  };
  final _visited = <String, Set<String>>{};
  final failed = <String>{};
  final partial = <String>{};
  bool loading = false;
  bool scanning = false;
  bool _scanned = false;
  int _run = 0;
  StreamSubscription<List<SiteItem>>? _cache;
  int get pageCount => _visited.values.fold(0, (n, pages) => n + pages.length);
  Iterable<String> get remaining =>
      _pending.keys.where((key) => !failed.contains(key));

  static String? section(Uri uri) =>
      SiteRoutes.sections[uri.path] ??
      SiteRoutes.sections['/${uri.pathSegments.firstOrNull}'];

  void _add(Iterable<SiteItem> items, {bool local = false}) {
    for (final item in items) {
      if (local && _entries.containsKey(item.url)) continue;
      final uri = Uri.tryParse(item.url);
      if (uri == null || !SiteRoutes.isNative(uri)) continue;
      final group = section(uri);
      if (group == null) continue;
      _entries[item.url] = (
        item: item,
        group: group,
        text: '${item.searchable} ${uri.path} $group'.toLowerCase(),
      );
    }
  }

  Iterable<({SiteItem item, String group})> matches(List<String> words) sync* {
    for (final entry in _entries.values) {
      if (words.every(entry.text.contains)) {
        yield (item: entry.item, group: entry.group);
      }
    }
  }

  void _scanCache() {
    if (_scanned || scanning) return;
    scanning = true;
    _cache = repository
        .localPages(
          exclude: {
            for (final path in directories) '${SiteRoutes.origin}$path',
          },
        )
        .listen(
          (items) {
            _add(items, local: true);
            notifyListeners();
          },
          onDone: () {
            scanning = false;
            _scanned = true;
            notifyListeners();
          },
        );
  }

  Future<void> load({
    bool more = false,
    bool retry = false,
    bool refresh = false,
  }) async {
    if (loading) return;
    _scanCache();
    final queue = _pending.keys
        .where((path) {
          if (retry) return failed.contains(path);
          return !failed.contains(path) &&
              (more || _visited[path]?.isNotEmpty != true);
        })
        .toList()
        .iterator;
    final run = ++_run;
    final revision = repository.sources.revision;
    final origin = repository.sources.active;
    bool current() =>
        run == _run &&
        revision == repository.sources.revision &&
        origin == repository.sources.active;
    loading = true;
    notifyListeners();

    void markPartial(String path) {
      partial.add(path);
      failed.remove(path);
      _pending.remove(path);
    }

    Future<void> worker() async {
      while (current() && queue.moveNext()) {
        final path = queue.current;
        final seen = _visited.putIfAbsent(path, () => {});
        do {
          final target = _pending[path]!;
          try {
            final page = await repository.page(
              target,
              refresh: refresh || retry,
            );
            if (!current()) return;
            final doc = page.document;
            if (!doc.directory || !_belongsTo(path, doc.url)) {
              throw const FormatException('目录地址不匹配');
            }
            _add(CatalogRepository.searchItems(doc));
            if (doc.partialDirectory) partial.add(path);
            if (page.scriptOnly) {
              // Keep any previously cached items, just as for local pages.
              markPartial(path);
              break;
            }
            if (page.warning != null) {
              failed.add(path);
              break;
            }
            failed.remove(path);
            seen.add(target);
            final next = doc.nextUrl;
            if (next == null) {
              _pending.remove(path);
            } else if (seen.length >= 100 ||
                seen.contains(next) ||
                !_belongsTo(path, next)) {
              markPartial(path);
            } else {
              _pending[path] = next;
            }
          } on FeedShellException {
            // A script-only page cannot be completed by retrying the same HTML.
            if (!current()) return;
            markPartial(path);
          } catch (_) {
            if (!current()) return;
            failed.add(path);
            break;
          } finally {
            if (current()) notifyListeners();
          }
        } while (more && current() && _pending.containsKey(path));
      }
    }

    await Future.wait([worker(), worker(), worker()]);
    if (run != _run) return;
    loading = false;
    notifyListeners();
  }

  bool _belongsTo(String path, String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        SiteRoutes.isNative(uri) &&
        uri.path.replaceFirst(RegExp(r'/page/[1-9]\d*/?$'), '') == path;
  }

  void pause() {
    _run++;
    loading = false;
    _cache?.cancel();
    scanning = false;
  }

  @override
  void dispose() {
    pause();
    super.dispose();
  }
}
