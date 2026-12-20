// Runs against a checked-out, immutable public HTML snapshot, without Flutter
// plugins, network requests or client caches. Use the production parser.
import 'dart:io';

import 'package:html/parser.dart' as html;
import 'package:huarunwin/data/catalog_filters.dart';
import 'package:huarunwin/data/html_parser.dart';
import 'package:huarunwin/data/models.dart';

void main(List<String> args) {
  final pages = args.length == 2 && args.first == '--pages';
  if (!pages && args.length != 1) {
    throw ArgumentError('Expected [--pages] directory');
  }
  final root = Directory(args.last);
  final suffix = pages ? '/index.html' : '.html';
  final index = File('${root.path}/index.html').readAsStringSync();
  final parser = SiteHtmlParser();
  final apps = parser.catalog(index);
  final cards = html
      .parse(index)
      .querySelectorAll('article.app-card, [data-catalog-card]');
  if (apps.isEmpty || apps.length != cards.length) {
    throw StateError(
      'Catalog: ${cards.length} cards but ${apps.length} parsed (unknown type, duplicate or invalid identity)',
    );
  }
  final kinds = <ApplicationType, int>{};
  var versionPages = 0, assets = 0;
  for (final (i, app) in apps.indexed) {
    final card = cards[i];
    if (card.attributes['data-application-type'] != app.type.value ||
        card.querySelector('.app-card-detail')?.attributes['href'] !=
            (pages
                ? 'https://huarunwin.github.io${Uri.parse(app.url).path}/'
                : Uri.parse(app.url).path) ||
        !RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(app.id) ||
        app.id == '.' ||
        app.id == '..' ||
        app.catalogUpdatedAt == null ||
        app.catalogUpdatedAt!.isNotEmpty &&
            catalogDate(app.catalogUpdatedAt) == null) {
      throw StateError('Catalog identity or date mismatch at card $i');
    }
    kinds.update(app.type, (value) => value + 1, ifAbsent: () => 1);
    final base = '${root.path}/${app.type.route}/${app.id}';
    final body = File('$base$suffix').readAsStringSync();
    final detail = parser.detail(body, app);
    if (detail.app.key != app.key ||
        detail.app.name != app.name ||
        (app.icon != null && detail.app.icon == null)) {
      throw StateError('Detail mismatch: ${app.key}');
    }
    final file = File('$base/releases$suffix');
    if (!app.type.hasAppPage || app.withdrawn) continue;
    final source = file.readAsStringSync();
    final versions = parser.releases(source, app);
    final doc = html.parse(source);
    final rows = doc.querySelectorAll(
      '[data-client-releases="1"] > [data-release-url]',
    );
    if (versions.length != rows.length) {
      throw StateError('Release count mismatch: ${app.key}');
    }
    for (final (j, version) in versions.indexed) {
      final raw = rows[j].querySelectorAll('a[data-release-asset="true"]');
      if (version.assets.length != raw.length ||
          version.tag != rows[j].attributes['data-release-tag']) {
        throw StateError('Release asset count mismatch: ${app.key}');
      }
      for (final (k, asset) in version.assets.indexed) {
        final fields = raw[k].attributes;
        if (asset.url != fields['href'] ||
            asset.label != fields['data-asset-name'] ||
            asset.sha256 != normalizeSha256(fields['data-sha256']) ||
            fields.containsKey('data-sha256') && asset.sha256 == null) {
          throw StateError('Release asset identity mismatch: ${app.key}');
        }
        assets++;
      }
    }
    versionPages++;
  }
  if (!kinds.keys.toSet().containsAll(ApplicationType.values) ||
      versionPages == 0 ||
      assets == 0) {
    throw StateError('Snapshot is missing entire content categories');
  }
  stdout.writeln(
    'Client: ${apps.length} cards and details, $versionPages release pages, $assets assets. $kinds',
  );
}
