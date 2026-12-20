// Parse the actual directory HTML served by both Pages deployments.
import 'dart:io';

import 'package:huarunwin/data/site_parser.dart';

void main(List<String> args) {
  final root = Directory(args.single);
  final parser = PublicSiteParser();
  for (final name in ['vps', 'jichang']) {
    final base = 'https://huarun.win/$name';
    final directory = parser.parse(
      File('${root.path}/$name/index.html').readAsStringSync(),
      base,
    );
    if (!directory.directory ||
        directory.items.isEmpty ||
        directory.nextUrl != '$base/page/2' ||
        directory.items.any(
          (item) => !item.url.startsWith('$base/') || item.url.endsWith('/'),
        )) {
      throw StateError('Wrong $name directory or pagination');
    }
    final href = directory.items.first.url;
    final detail = parser.parse(
      File('${root.path}${Uri.parse(href).path}/index.html').readAsStringSync(),
      href,
    );
    if (detail.service == null || detail.title.isEmpty) {
      throw StateError('Invalid service details for $href');
    }
    stdout.writeln(
      '$name: ${directory.items.length} cards, pagination and $href',
    );
  }
}
