// On-demand smoke check using public HTML only. Never fetch package links.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:html/parser.dart' as html;
import 'package:huarunwin/data/html_parser.dart';
import 'package:huarunwin/data/models.dart';
import 'package:huarunwin/data/site_parser.dart';

Future<String> _read(Uri uri) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..userAgent = 'HuarunWin HTML check (+https://huarun.win)';
  Future<String> fetch() async {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'text/html');
    final response = await request.close();
    if (response.statusCode != 200 ||
        response.headers.contentType?.mimeType != 'text/html') {
      throw HttpException(
        'HTTP ${response.statusCode}, expected HTML',
        uri: uri,
      );
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 8 * 1024 * 1024) {
        throw const FormatException('HTML exceeds 8 MiB');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  }

  try {
    return await fetch().timeout(const Duration(seconds: 5));
  } finally {
    client.close(force: true);
  }
}

Future<void> _check(String host) async {
  Uri url(String path) => Uri.https(
    host,
    host == 'huarunwin.github.io' && path != '/' ? '$path/' : path,
  );
  final parser = SiteHtmlParser();
  final body = await _read(url('/'));
  final apps = parser.catalog(body);
  final cards = html
      .parse(body)
      .querySelectorAll('article.app-card, [data-catalog-card]');
  if (apps.isEmpty ||
      apps.length != cards.length ||
      !apps
          .map((app) => app.type)
          .toSet()
          .containsAll(ApplicationType.values)) {
    throw StateError('目录卡片或应用类型缺失，解析 ${apps.length}/${cards.length}');
  }
  final app = apps.singleWhere((app) => app.isClient && app.id == 'flclash');
  final path = Uri.parse(app.url).path;
  final detail = parser.detail(await _read(url(path)), app);
  final versions = parser.releases(await _read(url('$path/releases')), app);
  if (detail.version?.isNotEmpty != true || detail.downloads.isEmpty) {
    throw StateError('FlClash 详情缺少版本或下载入口');
  }
  // Catalog HTML contains raw assets. The download dialog assigns platforms
  // later, after checking the selected release and supported platforms.
  if (!app.platforms.contains('Android') ||
      !versions
          .expand((release) => release.assets)
          .any((asset) => asset.label.toLowerCase().endsWith('.apk'))) {
    throw StateError('FlClash 缺少 Android 平台或 APK 附件');
  }
  stdout.writeln('$host 应用 ${apps.length} 项，FlClash 版本 ${versions.length} 条');
  for (final section in ['/vps', '/jichang']) {
    final directory = PublicSiteParser().parse(
      await _read(url(section)),
      'https://huarun.win$section',
    );
    if (!directory.directory || directory.items.isEmpty) {
      throw StateError('$section 目录为空');
    }
    stdout.writeln('$host $section ${directory.items.length} 项');
  }
}

Future<void> main() async {
  for (final host in ['huarun.win', 'huarunwin.github.io']) {
    try {
      await _check(host);
    } catch (error) {
      stderr.writeln('$host 检查失败，$error');
      exitCode = 1;
    }
  }
}
