import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'models.dart';
import 'catalog_filters.dart';

class PageFormatException implements Exception {
  const PageFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SiteHtmlParser {
  static String? _projectDate(String? value) =>
      value?.length == 10 && catalogDate(value) != null ? value : null;

  static final origin = Uri.parse('https://huarun.win');

  static String text(Element? element) =>
      element?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';

  static String? webUrl(String? value, Uri base) {
    if (value == null || value.trim().isEmpty) return null;
    try {
      final uri = base.resolve(value.trim());
      if (heldDistributionUrl(uri) ||
          !['https', 'http'].contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        return null;
      }
      // A project on this host may be unrelated to the reading site.
      if (uri.scheme == 'https' &&
          uri.host == 'huarunwin.github.io' &&
          !uri.hasPort &&
          !uri.pathSegments.any(
            (s) =>
                s.contains('/') ||
                s.contains('\\') ||
                const {
                  'buy',
                  'account',
                  'api',
                  'login',
                  'master',
                  'corrections',
                }.contains(s),
          )) {
        final path = uri.path;
        final page =
            path == '/' ||
            RegExp(
              r'^/(apps|articles|core|cores|devices|feed|history|jichang|people|platform|protocols|rules|servers|subscription-tools|vps|wiki|routers|free|open-source|closed-source|incomplete-source)(/|$)',
            ).hasMatch(path);
        final image = RegExp(
          r'^/(?:(?:app-icons|app-screenshots|brand|jichang-icons|people-avatars|server-icons|subscription-tool-icons|subscription-tool-screenshots)/.+|favicon|apple-touch-icon)\.(png|jpe?g|webp|avif|gif|svg|ico)$',
        ).hasMatch(path);
        if (page || image) {
          return uri
              .replace(
                host: origin.host,
                path: path.length > 1 && path.endsWith('/')
                    ? path.substring(0, path.length - 1)
                    : path,
              )
              .toString();
        }
      }
      return uri.toString();
    } on FormatException {
      return null;
    }
  }

  List<CatalogApp> catalog(String source, {Uri? pageUrl}) {
    final base = pageUrl ?? origin;
    final doc = html.parse(source);
    final cards = doc.querySelectorAll(
      'article.app-card, [data-app-id][data-catalog-card]',
    );
    final apps = <String, CatalogApp>{};
    for (final card in cards) {
      final link = card.querySelector(
        '.app-card-detail, a[href^="/apps/"], a[href^="/servers/"], '
        'a[href^="/subscription-tools/"], a[href^="/rules/"]',
      );
      final href = webUrl(link?.attributes['href'], base);
      final name = text(card.querySelector('h2, [data-field="name"]'));
      if (href == null || name.isEmpty) continue;
      final uri = Uri.parse(href);
      final type = ApplicationType.fromUrl(
        uri,
        declaredType: card.attributes['data-application-type'],
      );
      if (type == null) continue;
      final isSoftware = type.hasAppPage;
      final id = uri.pathSegments.last;
      final platformNode = card.querySelector('.platform-pills');
      final platformText =
          (isSoftware ? card.attributes['data-platforms'] : null) ??
          platformNode?.attributes['aria-label']?.replaceFirst(
            '${isSoftware ? '支持系统' : type.environmentLabel}：',
            '',
          ) ??
          '';
      final platforms = platformText
          .split(RegExp(r'[、,;]'))
          .map((v) => v.trim())
          .where((v) => v.isNotEmpty)
          .toList();
      if (platforms.isEmpty) {
        platforms.addAll(
          card
              .querySelectorAll('.platform-mini-pill')
              .map(
                (e) => isSoftware
                    ? (e.attributes['title'] ?? '').replaceFirst('支持 ', '')
                    : text(e),
              )
              .where((s) => s.isNotEmpty),
        );
      }
      final sourceNode = isSoftware ? card.querySelector('.source') : null;
      final priceNode = isSoftware ? card.querySelector('.price') : null;
      final price = text(priceNode);
      final priceNote = text(card.querySelector('.card-action-subtext'));
      final stars = card.querySelector('dl[aria-label="GitHub Star 统计"]');
      // Desktop and mobile cards repeat the same store statistics. Use the
      // first exact value from either block; never add duplicates together.
      final storeMetrics = card.querySelectorAll(
        '.card-app-store-metrics, .card-mobile-store-metrics',
      );
      int? storeMetric(List<String> labels, {bool signed = false}) {
        for (final node in storeMetrics) {
          final value = _metricCount(node, labels, allowSigned: signed);
          if (value != null) return value;
        }
        return null;
      }

      String? storeNote;
      for (final node in storeMetrics) {
        final title = node.attributes['title'];
        if (title != null && title.isNotEmpty) {
          storeNote = title;
          break;
        }
      }
      apps['${type.value}:$id'] = CatalogApp(
        id: id,
        type: type,
        alias: text(card.querySelector('.alias')),
        environments: isSoftware ? const [] : platforms,
        badges: isSoftware
            ? const []
            : card
                  .querySelectorAll('.badges .core, .badges .source')
                  .map(text)
                  .where((value) => value.isNotEmpty)
                  .toList(),
        versionSummary: text(card.querySelector('.card-decision-info')),
        projectStart: _projectDate(card.attributes['data-project-start-v1']),
        archived: card.classes.contains('app-card-archived'),
        catalogUpdatedAt: card.attributes['data-updated-v1'],
        name: name,
        url: href,
        description: text(
          card.querySelector('.description, [data-field="description"]'),
        ),
        icon: webUrl(card.querySelector('img')?.attributes['src'], base),
        platforms: isSoftware ? platforms : const [],
        core: type == ApplicationType.client
            ? text(card.querySelector('.core'))
            : '',
        source: text(sourceNode),
        sourceCategory: sourceNode?.classes.contains('open') == true
            ? '开源'
            : sourceNode?.classes.contains('incomplete') == true
            ? '源码不完整'
            : sourceNode?.classes.contains('unpublished') == true
            ? '未公开'
            : null,
        price: price,
        priceCategory:
            priceNode?.classes.contains('free') == true || price == '免费'
            ? '免费'
            : priceNote == '待核实' ||
                  price.contains('费用待核实') ||
                  price == '免费下载' ||
                  price.startsWith('下载 ')
            ? '待核实'
            : RegExp(r'^(?:US)?\$\d').hasMatch(price)
            ? '付费'
            : null,
        starCount: _metricCount(stars, const ['总 Star', 'Star']),
        starsToday: _starPeriodCount(stars, 'today', const ['今日新增']),
        stars7Days: _starPeriodCount(stars, '7d', const [
          '7日',
          '7 日新增',
          '7日新增',
        ]),
        stars30Days: _starPeriodCount(stars, '30d', const [
          '30日',
          '30 日新增',
          '30日新增',
        ]),
        ratingCount: storeMetric(const ['评分数']),
        ratingChange7Days: storeMetric(const ['7日评分变化', '7日变化'], signed: true),
        starNote: stars?.attributes['title'],
        ratingNote: storeNote,
        securityHold: card.attributes['data-client-security'] == 'high-risk',
        withdrawn:
            card.attributes['data-client-security'] != 'high-risk' &&
            (card.classes.contains('app-card-withdrawn') ||
                card.attributes['data-withdrawn'] == 'true'),
      );
    }
    if (apps.isEmpty) {
      throw const PageFormatException('网页未包含可识别的应用目录，请稍后刷新或打开网站。');
    }
    return apps.values.toList();
  }

  static int? _metricCount(
    Element? metrics,
    List<String> labels, {
    bool allowSigned = false,
  }) {
    if (metrics == null) return null;
    for (final label in metrics.querySelectorAll('dt')) {
      if (!labels.contains(text(label))) continue;
      final value = label.parent?.querySelector('dd');
      if (value == null || value.attributes['data-missing'] == 'true') continue;
      final raw = text(value);
      // Read exact counts only: percentages, abbreviated values and missing
      // markers must never silently become a count or a zero. A 7-day net
      // change is the one signed value; the website publishes +N, 0 or -N.
      final pattern = allowSigned
          ? r'^[+-]?(?:\d+|\d{1,3}(?:,\d{3})+)$'
          : r'^\+?(?:\d+|\d{1,3}(?:,\d{3})+)$';
      if (!RegExp(pattern).hasMatch(raw)) continue;
      return int.tryParse(raw.replaceAll(',', ''));
    }
    return null;
  }

  static int? _starPeriodCount(
    Element? metrics,
    String period,
    List<String> labels,
  ) {
    final raw = metrics?.attributes['data-stars-$period'];
    if (raw != null && RegExp(r'^\d+$').hasMatch(raw)) {
      final count = int.tryParse(raw);
      if (count != null) return count;
    }
    return _metricCount(metrics, labels);
  }

  AppDetails detail(String source, CatalogApp summary) {
    final base = Uri.parse(summary.url);
    final doc = html.parse(source);
    final title = text(doc.querySelector('#detail-title'));
    if (title.isEmpty || doc.querySelector('.detail-page') == null) {
      throw const PageFormatException('网页详情结构暂时无法识别，请打开原网页查看。');
    }
    final jsonLd = _softwareMetadata(doc);
    final withdrawn =
        summary.withdrawn ||
        doc.querySelector('.detail-withdrawn-actions') != null;
    final facts = <String, String>{};
    for (final row in doc.querySelectorAll('.detail-specs-row')) {
      final labelNode = row.querySelector('.detail-specs-label');
      final label = text(
        labelNode?.querySelector('.detail-specs-label-desktop') ?? labelNode,
      );
      final platforms = row
          .querySelectorAll(
            '.detail-platform-links a, .detail-store-link-list a',
          )
          .map(text)
          .where((value) => value.isNotEmpty);
      final detailValue =
          row.querySelector('.detail-specs-summary') ??
          row.querySelector('.detail-specs-value');
      final parts = const {'主导开发', '代码仓库'}.contains(label)
          ? detailValue
                ?.querySelectorAll('a, .detail-fact-sub')
                .map(text)
                .where((v) => v.isNotEmpty)
          : null;
      final value = platforms.isNotEmpty
          ? platforms.join(' · ')
          : parts != null && parts.isNotEmpty
          ? parts.join(' · ')
          : text(detailValue);
      if (label.isNotEmpty && value.isNotEmpty) facts[label] = value;
    }
    final platformVersions = <String, String>{};
    const platformVersionLabels = {
      'Mac 版本': 'macOS',
      'macOS 版本': 'macOS',
      'Windows 版本': 'Windows',
      'Android 版本': 'Android',
      'iOS 版本': 'iOS',
      'tvOS 版本': 'tvOS',
      'Linux 版本': 'Linux',
    };
    for (final term in doc.querySelectorAll('.detail-release-list dt')) {
      final platform = platformVersionLabels[text(term)];
      final value = term.nextElementSibling;
      if (platform == null || value?.localName != 'dd') continue;
      final version = text(value);
      if (version.isNotEmpty) platformVersions[platform] = version;
    }
    String? resourceVersion, resourceDate;
    var versionLabel = '版本';
    final officialActions = <String, DownloadLink>{};
    if (!summary.type.hasAppPage) {
      // Dates of verification/statistics are not application updates.
      const versionLabels = {'稳定版', '脚本稳定版', '源码快照', '核验版本', 'Mac 版本', '配置快照'};
      const dateLabels = {'发布日期', 'Mac 发布日期', 'iOS 发布日期', '内容更新', '提交日期'};
      for (final term in doc.querySelectorAll('.detail-release-list dt')) {
        final label = text(term);
        final value = term.nextElementSibling;
        if (value?.localName != 'dd') continue;
        final content = text(value);
        if (content.isNotEmpty) facts[label] = content;
        if (versionLabels.contains(label) &&
            resourceVersion == null &&
            content.isNotEmpty) {
          resourceVersion = content;
          versionLabel = label;
        }
        if (dateLabels.contains(label)) {
          final date = value!
              .querySelector('time[datetime]')
              ?.attributes['datetime'];
          if (date != null &&
              DateTime.tryParse(date) != null &&
              (resourceDate == null ||
                  DateTime.parse(date).isAfter(DateTime.parse(resourceDate)))) {
            resourceDate = date;
          }
        }
      }
      if (!withdrawn) {
        for (final anchor in doc.querySelectorAll(
          '.detail-primary-action[href], .server-detail-actions a[href], '
          '.detail-release-list a[href], .detail-specs-value a[href], '
          'section[aria-labelledby="distribution-title"] a[href]',
        )) {
          final url = webUrl(anchor.attributes['href'], base);
          if (url == null || Uri.parse(url).host == origin.host) continue;
          officialActions.putIfAbsent(
            url,
            () => DownloadLink(
              url: url,
              label: text(anchor.querySelector('strong') ?? anchor).isEmpty
                  ? '官方入口'
                  : text(anchor.querySelector('strong') ?? anchor),
            ),
          );
        }
      }
    }
    final platformLinks = doc.querySelectorAll('.detail-platform-links a');
    final platforms = (summary.type.hasAppPage ? platformLinks : <Element>[])
        .map(text)
        .where((s) => s.isNotEmpty)
        .toList();
    if (platforms.isEmpty) platforms.addAll(summary.platforms);
    final start = doc
        .querySelectorAll(
          '[aria-labelledby="about-title"] > p, .detail-intro > p',
        )
        .where((p) => text(p).startsWith('项目起始时间'))
        .firstOrNull;
    final date =
        _projectDate(start?.querySelector('time')?.attributes['datetime']) ??
        summary.projectStart;
    final app = CatalogApp(
      id: summary.id,
      projectStart: date,
      archived: summary.archived,
      type: summary.type,
      alias: text(doc.querySelector('.detail-alias')).isEmpty
          ? summary.alias
          : text(doc.querySelector('.detail-alias')),
      environments: summary.environments.isNotEmpty
          ? summary.environments
          : (facts[summary.type.environmentLabel] ?? facts['适配客户端'] ?? '')
                .split(RegExp(r'\s*[/、]\s*'))
                .where((value) => value.isNotEmpty)
                .toList(),
      badges: summary.badges,
      versionSummary: summary.versionSummary,
      name: title,
      url: summary.url,
      description: text(doc.querySelector('.detail-summary')),
      icon:
          webUrl(
            doc.querySelector('.detail-hero img')?.attributes['src'],
            base,
          ) ??
          summary.icon,
      platforms: platforms,
      core: summary.core,
      source: summary.source,
      price: summary.price,
      sourceCategory: summary.sourceCategory,
      priceCategory: summary.priceCategory,
      starCount: summary.starCount,
      starsToday: summary.starsToday,
      stars7Days: summary.stars7Days,
      stars30Days: summary.stars30Days,
      ratingCount: summary.ratingCount,
      ratingChange7Days: summary.ratingChange7Days,
      starNote: summary.starNote,
      ratingNote: summary.ratingNote,
      withdrawn: withdrawn,
      securityHold:
          summary.securityHold ||
          doc.querySelector('[data-client-security="high-risk"]') != null,
    );
    if (app.highRisk) {
      return AppDetails(app: app, description: clientRiskMessage);
    }
    final selectedPlatform = text(doc.querySelector('.detail-platform-picker'));
    final currentPlatform = selectedPlatform.isNotEmpty
        ? selectedPlatform
        : platforms.length == 1
        ? platforms.single
        : null;
    final links = <String, DownloadLink>{};
    if (!withdrawn && summary.type.hasAppPage) {
      for (final anchor in doc.querySelectorAll(
        '.detail-primary-action[href], .detail-download-option[href], a[data-platform][href]',
      )) {
        final uri = webUrl(anchor.attributes['href'], base);
        if (uri == null) continue;
        final label = text(anchor.querySelector('span') ?? anchor);
        final kind = _kind(uri, anchor.attributes['data-kind']);
        final declaredPlatform = anchor.attributes['data-platform'];
        final platform = declaredPlatform != null
            ? _platform(declaredPlatform)
            : currentPlatform;
        final architecture = _architecture(
          anchor.attributes['data-arch'],
          label,
          uri,
        );
        final candidate = DownloadLink(
          url: uri,
          label: label.isEmpty ? '官方下载' : label,
          kind: kind,
          platform: platform,
          architecture: architecture,
          sha256: normalizeSha256(anchor.attributes['data-sha256']),
          checksumSource: anchor.attributes['data-sha256'] == null
              ? null
              : base.toString(),
        );
        if (!links.containsKey(uri) || label != '下载') links[uri] = candidate;
      }
    }
    final screenshots = doc
        .querySelectorAll('.detail-screenshots img')
        .map((e) => webUrl(e.attributes['src'], base))
        .whereType<String>()
        .toSet()
        .toList();
    final description =
        doc.querySelector('.detail-intro') ??
        doc.querySelector('section[aria-labelledby="intro-title"]') ??
        doc.querySelector('section[aria-labelledby="about-title"]');
    final evidence = start?.querySelector('a[href]');
    final evidenceUrl = Uri.tryParse(
      webUrl(evidence?.attributes['href'], base) ?? '',
    );
    List<RelatedEntry> related(
      String selector,
      String labels, {
      bool person = false,
    }) {
      final entries = <String, RelatedEntry>{};
      for (final anchor in doc.querySelectorAll(selector)) {
        final name = text(anchor.querySelector('strong'));
        final url = webUrl(anchor.attributes['href'], base);
        if (url == null || name.isEmpty) continue;
        final uri = Uri.parse(url);
        if (person
            ? uri.origin != origin.origin ||
                  uri.userInfo.isNotEmpty ||
                  uri.pathSegments.length != 2 ||
                  uri.pathSegments.first != 'people'
            : ApplicationType.fromUrl(uri) == null) {
          continue;
        }
        entries[url] = (
          name: name,
          url: url,
          image: webUrl(anchor.querySelector('img')?.attributes['src'], base),
          subtitle: anchor
              .querySelectorAll(labels)
              .map(text)
              .where((s) => s.isNotEmpty)
              .join(' · '),
        );
      }
      return entries.values.toList();
    }

    final paragraphs =
        (description?.querySelector('.detail-description') ?? description)
            ?.querySelectorAll('p')
            .where((p) => p != start)
            .map(text)
            .where((v) => v.isNotEmpty)
            .join('\n\n');
    String? metadataText(String key) {
      final value = jsonLd[key];
      return value is String && value.trim().isNotEmpty ? value : null;
    }

    final metadataDescription = metadataText('description');
    final fallbackRelease = links.values
        .where((l) => !l.isPackage)
        .firstOrNull
        ?.url;
    return AppDetails(
      app: app,
      version: summary.type.hasAppPage
          ? metadataText('softwareVersion')
          : resourceVersion,
      versionLabel: versionLabel,
      platformVersions: platformVersions,
      updatedAt: summary.type.hasAppPage
          ? metadataText('dateModified')
          : resourceDate,
      officialActions: officialActions.values.toList(),
      communityLinks: _appCommunityLinks(doc, base),
      description: paragraphs?.isNotEmpty == true
          ? paragraphs!
          : metadataDescription ?? app.description,
      changelog:
          doc.querySelector('.detail-release-changelog-text')?.text.trim() ??
          '',
      screenshots: screenshots,
      downloads: links.values.toList(),
      facts: facts,
      projectStart: date,
      startEvidence:
          !withdrawn &&
              date != null &&
              evidenceUrl != null &&
              evidenceUrl.scheme == 'https' &&
              evidenceUrl.host.isNotEmpty &&
              evidenceUrl.userInfo.isEmpty &&
              !heldDistributionUrl(evidenceUrl)
          ? (
              label: text(evidence).replaceAll('↗', '').trim(),
              url: evidenceUrl.toString(),
              note: evidence?.attributes['title'] ?? '',
            )
          : null,
      people: related(
        '.detail-people-card',
        '.detail-people-relation, .detail-people-role',
        person: true,
      ),
      relatedApps: related('.related-app-grid a', 'small'),
      notices: doc
          .querySelectorAll(
            '.detail-notice, [data-client-security="impersonated"]',
          )
          .map((node) {
            final heading = text(node.querySelector('h2, h3'));
            final paragraphs = node
                .querySelectorAll('p')
                .map(text)
                .where((v) => v.isNotEmpty);
            if (paragraphs.isEmpty ||
                !paragraphs.first.startsWith(heading) ||
                heading.isEmpty) {
              return text(node);
            }
            final copy = node.clone(true);
            copy.querySelector('h2, h3')?.remove();
            return text(copy);
          })
          .where((v) => v.isNotEmpty && v != app.description)
          .toSet()
          .toList(),
      officialUrl: webUrl(
        doc.querySelector('.detail-official-link')?.attributes['href'],
        base,
      ),
      releaseUrl:
          webUrl(
            doc
                .querySelector('.detail-release-source-link')
                ?.attributes['href'],
            base,
          ) ??
          fallbackRelease,
    );
  }

  List<AppCommunityLink> _appCommunityLinks(Document document, Uri base) {
    final links = <String, AppCommunityLink>{};
    final root = document.querySelector('.detail-page');
    if (root == null) return const [];
    for (final anchor in root.querySelectorAll(
      '.detail-official-link[href], '
      '.detail-github-link:not(.detail-fact-evidence)[href]',
    )) {
      final url = webUrl(anchor.attributes['href'], base);
      if (url == null) continue;
      final uri = Uri.parse(url);
      final label = text(anchor);
      final semanticLabel = anchor.attributes['aria-label'] ?? label;
      final type =
          const {
                'github.com',
                'www.github.com',
              }.contains(uri.host.toLowerCase()) &&
              uri.pathSegments.where((part) => part.isNotEmpty).length == 2
          ? AppCommunityType.github
          : anchor.classes.contains('detail-official-link') &&
                (label == '官方网站' || semanticLabel.contains('官方网站'))
          ? AppCommunityType.website
          : null;
      if (type == null) continue;
      links.putIfAbsent(
        url,
        () => AppCommunityLink(
          type: type,
          label: label.isEmpty ? type.label : label,
          url: url,
        ),
      );
    }
    for (final anchor in root.querySelectorAll(
      '.detail-hero-community a[href], .app-dock-community a[href], '
      'nav[aria-label="Telegram 社区"] a[href]',
    )) {
      final url = webUrl(anchor.attributes['href'], base);
      if (url == null ||
          !const {
            't.me',
            'www.t.me',
            'telegram.me',
            'www.telegram.me',
          }.contains(Uri.parse(url).host.toLowerCase())) {
        continue;
      }
      final label = text(anchor);
      final semanticLabel = anchor.attributes['aria-label']?.trim() ?? label;
      final type = semanticLabel.startsWith('Telegram 群组') || label == '群组'
          ? AppCommunityType.group
          : semanticLabel.startsWith('Telegram 频道') || label == '频道'
          ? AppCommunityType.channel
          : null;
      if (type == null) continue;
      links.putIfAbsent(
        url,
        () => AppCommunityLink(
          type: type,
          label: label.isEmpty ? type.label : label,
          url: url,
        ),
      );
    }
    const order = [
      AppCommunityType.website,
      AppCommunityType.github,
      AppCommunityType.group,
      AppCommunityType.channel,
    ];
    return [
      for (final type in order)
        ...links.values.where((link) => link.type == type),
    ];
  }

  Map<String, dynamic> _softwareMetadata(Document document) {
    for (final script in document.querySelectorAll(
      'script[type="application/ld+json"]',
    )) {
      try {
        final decoded = jsonDecode(script.text);
        final items = decoded is List ? decoded : [decoded];
        for (final value in items) {
          if (value is Map<String, dynamic>) {
            if (value['@type'] == 'SoftwareApplication') return value;
            final graph = value['@graph'];
            for (final node in graph is List ? graph : const []) {
              if (node is Map<String, dynamic> &&
                  node['@type'] == 'SoftwareApplication') {
                return node;
              }
            }
          }
        }
      } on FormatException {
        /* Optional metadata; DOM remains authoritative. */
      }
    }
    return {};
  }

  List<CatalogRelease> releases(String source, CatalogApp app) {
    if (app.unavailable || !app.type.hasAppPage) return const [];
    final document = html.parse(source);
    final root = document.querySelector('[data-client-releases="1"]');
    if (root == null || root.attributes['data-app-slug'] != app.id) {
      throw const PageFormatException('版本信息页面无效，请稍后重试。');
    }
    final base = Uri.parse('${app.url}/releases');
    final releases = <Uri, CatalogRelease>{};
    for (final row in root.children.where(
      (element) => element.attributes.containsKey('data-release-url'),
    )) {
      final page = Uri.tryParse(row.attributes['data-release-url'] ?? '');
      final tag = row.attributes['data-release-tag'];
      final published = DateTime.tryParse(
        row.attributes['data-published-at'] ?? '',
      );
      final collected = DateTime.tryParse(
        row.attributes['data-collected-at'] ?? '',
      );
      if (page == null ||
          page.scheme != 'https' ||
          page.host != 'github.com' ||
          page.userInfo.isNotEmpty ||
          page.hasQuery ||
          page.hasFragment ||
          page.pathSegments.length != 5 ||
          page.pathSegments[2] != 'releases' ||
          page.pathSegments[3] != 'tag' ||
          tag == null ||
          tag.isEmpty ||
          page.pathSegments[4] != tag ||
          published == null ||
          collected == null ||
          !['true', 'false'].contains(row.attributes['data-prerelease']) ||
          !['true', 'false'].contains(row.attributes['data-recommended'])) {
        continue;
      }
      final assets = <String, DownloadLink>{};
      for (final anchor
          in row
              .querySelectorAll('a[data-release-asset="true"][href]')
              .take(1000)) {
        final url = Uri.tryParse(anchor.attributes['href'] ?? '');
        final name = anchor.attributes['data-asset-name'];
        final size = int.tryParse(anchor.attributes['data-asset-size'] ?? '');
        if (url == null ||
            url.scheme != 'https' ||
            url.host != page.host ||
            url.userInfo.isNotEmpty ||
            url.hasQuery ||
            url.hasFragment ||
            url.pathSegments.length != 6 ||
            url.pathSegments.take(2).join('/').toLowerCase() !=
                page.pathSegments.take(2).join('/').toLowerCase() ||
            url.pathSegments[2] != 'releases' ||
            url.pathSegments[3] != 'download' ||
            url.pathSegments[4] != tag ||
            name == null ||
            name.isEmpty ||
            url.pathSegments[5] != name ||
            size == null ||
            size < 0) {
          continue;
        }
        final digest = normalizeSha256(anchor.attributes['data-sha256']);
        assets[url.toString()] = DownloadLink(
          url: url.toString(),
          label: name,
          kind: 'resource',
          version: tag,
          releaseUrl: page.toString(),
          sha256: digest,
          checksumSource: digest == null ? null : base.toString(),
          sizeLabel: size < 1024
              ? '$size B'
              : size < 1024 * 1024
              ? '${(size / 1024).toStringAsFixed(1)} KB'
              : '${(size / (1024 * 1024)).toStringAsFixed(1)} MB',
        );
      }
      releases[page] = CatalogRelease(
        page: page,
        tag: tag,
        name: row.attributes['data-release-name']?.trim().isNotEmpty == true
            ? row.attributes['data-release-name']!.trim()
            : tag,
        publishedAt: published,
        collectedAt: collected,
        prerelease: row.attributes['data-prerelease'] == 'true',
        recommended: row.attributes['data-recommended'] == 'true',
        assets: assets.values.toList(),
      );
    }
    return releases.values.toList();
  }

  String? _kind(String url, String? declared) {
    final path = Uri.parse(url).path.toLowerCase();
    const kinds = [
      'dmg',
      'zip',
      'pkg',
      'apk',
      'exe',
      'msi',
      'msix',
      'deb',
      'rpm',
      'appimage',
      'pkg.tar.zst',
    ];
    for (final kind in kinds) {
      if (path.endsWith('.$kind') &&
          (declared == null || declared.toLowerCase() == kind)) {
        return kind;
      }
    }
    return null;
  }

  String? _platform(String raw) => switch (raw.toLowerCase()) {
    'mac' || 'macos' => 'macOS',
    'windows' => 'Windows',
    'android' => 'Android',
    'ios' => 'iOS',
    'linux' => 'Linux',
    _ => null,
  };

  String? _architecture(String? explicit, String label, String url) {
    final value =
        '${explicit ?? ''} $label ${Uri.parse(url).pathSegments.lastOrNull ?? ''}'
            .toLowerCase();
    if (RegExp(r'universal|通用').hasMatch(value)) return 'universal';
    if (RegExp(r'arm64|aarch64|arm64-v8a|apple silicon').hasMatch(value)) {
      return 'arm64';
    }
    if (RegExp(r'x86_64|amd64|\bx64\b|intel').hasMatch(value)) return 'x64';
    if (RegExp(r'armv7|armeabi').hasMatch(value)) return 'armv7';
    if (RegExp(r'\bx86\b|i686').hasMatch(value)) return 'x86';
    return null;
  }
}
