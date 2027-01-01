import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../data/site_models.dart';
import '../data/site_parser.dart';

enum FavoriteKind {
  app('应用'),
  airport('机场'),
  vps('VPS'),
  person('人物'),
  wiki('百科'),
  article('文章'),
  core('内核'),
  protocol('协议');

  const FavoriteKind(this.label);
  final String label;
}

class Favorite {
  Favorite._(
    this.kind,
    this.title,
    this.url,
    this.summary, {
    DateTime? savedAt,
    this.app,
  }) : savedAt = savedAt ?? DateTime.now();

  factory Favorite.application(CatalogApp app) => Favorite._(
    FavoriteKind.app,
    app.name,
    app.url,
    app.description,
    app: app,
  );

  static Favorite? site(SiteDocument doc) {
    final uri = Uri.parse(doc.url);
    if (!SiteRoutes.isNative(uri)) return null;
    if (doc.directory) {
      if (uri.pathSegments.firstOrNull != 'vps') return null;
      for (final link in doc.providers) {
        final provider = Uri.parse(link.url);
        if (SiteRoutes.isNative(provider) &&
            provider.pathSegments.length == 2 &&
            SiteRoutes.vpsDirectory(provider) &&
            (uri.path == provider.path ||
                uri.path.startsWith('${provider.path}/page/'))) {
          return Favorite._(FavoriteKind.vps, link.label, link.url, '厂商');
        }
      }
      return null;
    }
    final kind = switch (uri.pathSegments) {
      ['jichang', _] => FavoriteKind.airport,
      ['vps', _, _] => FavoriteKind.vps,
      ['people', _] => FavoriteKind.person,
      ['wiki', _] || ['wiki', 'history', _] => FavoriteKind.wiki,
      ['articles', _] => FavoriteKind.article,
      ['cores', _] => FavoriteKind.core,
      ['protocols', _] => FavoriteKind.protocol,
      _ => null,
    };
    if (kind == null) return null;
    return Favorite._(
      kind,
      doc.service?.title ?? doc.reading?.title ?? doc.title,
      uri.removeFragment().toString(),
      doc.description,
    );
  }

  final FavoriteKind kind;
  final String title, url, summary;
  final DateTime savedAt;
  final CatalogApp? app;
  String get key => app?.key ?? Uri.parse(url).path;

  Favorite savedNow() => Favorite._(kind, title, url, summary, app: app);

  String encode() => jsonEncode({
    'savedAt': savedAt.millisecondsSinceEpoch,
    if (app != null)
      'app': app!.toJson()
    else ...{
      'kind': kind.name,
      'title': title,
      'url': url,
      'summary': summary,
    },
  });

  factory Favorite.decode(String value) {
    final data = jsonDecode(value) as Map<String, dynamic>;
    final savedAt = DateTime.fromMillisecondsSinceEpoch(data['savedAt'] as int);
    final app = data['app'] == null
        ? null
        : CatalogApp.fromJson(data['app'] as Map<String, dynamic>);
    final uri = Uri.parse(app?.url ?? data['url'] as String);
    final title = app?.name ?? data['title'] as String;
    if (!SiteRoutes.isNative(uri) ||
        title.trim().isEmpty ||
        (app != null &&
            ApplicationType.fromUrl(uri, declaredType: app.type.value) ==
                null)) {
      throw const FormatException('无效收藏');
    }
    return Favorite._(
      app == null
          ? FavoriteKind.values.byName(data['kind'] as String)
          : FavoriteKind.app,
      title,
      uri.toString(),
      app?.description ?? data['summary'] as String,
      savedAt: savedAt,
      app: app,
    );
  }
}

class Favorites extends ChangeNotifier {
  Favorites(this._preferences) {
    final stored = _preferences.get(_key);
    if (stored is! List) return;
    for (final value in stored.whereType<String>()) {
      try {
        final item = Favorite.decode(value);
        _items[item.key] = item;
      } catch (_) {
        // A damaged record must not prevent startup or hide the other entries.
      }
    }
  }

  static const _key = 'contentFavorites.v1';
  final SharedPreferences _preferences;
  final _items = <String, Favorite>{};
  bool _saving = false;
  bool _disposed = false;

  Iterable<Favorite> get items => _items.values;
  bool contains(Favorite item) => _items.containsKey(item.key);
  bool get saving => _saving;

  Future<bool> toggle(Favorite item) => contains(item)
      ? remove({item.key})
      : _save({..._items, item.key: item.savedNow()});

  Future<bool> remove(Set<String> keys) =>
      _save({..._items}..removeWhere((key, _) => keys.contains(key)));

  Future<bool> _save(Map<String, Favorite> next) async {
    if (_saving || _disposed) return false;
    _saving = true;
    notifyListeners();
    try {
      if (!await _preferences.setStringList(_key, [
        for (final item in next.values) item.encode(),
      ])) {
        return false;
      }
      _items
        ..clear()
        ..addAll(next);
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
