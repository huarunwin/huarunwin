// Reviewed distribution holds, 2026-12-30. See https://fakeclash.com/report/
const heldClientKeys = {'client:clash-plus', 'client:clash-meta'};
const clientRiskMessage = '该应用可能向第三方发送完整订阅链接。请停止使用并卸载，联系服务商重置导入过的订阅链接和节点凭据。';
const heldApkDigest =
    '81538a75755df62dfe14799ae51471c924729c1e82f97849e3483ec4348d37b1';

bool heldDistributionUrl(Uri uri) {
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.+$'), '');
  if (RegExp(r'(^|\.)(clashplus\.io|novexura\.com|vextralis\.com)$')
      .hasMatch(host)) {
    return true;
  }
  if (host != 'apps.apple.com' && host != 'itunes.apple.com') return false;
  return uri.pathSegments.any(
        (part) =>
            const {'id6774378761', 'id6809623222'}.contains(part.toLowerCase()),
      ) ||
      (uri.queryParametersAll['id'] ?? const <String>[]).any(
        const {'6774378761', '6809623222'}.contains,
      );
}

enum ApplicationType {
  client('client', '客户端', 'apps', '支持平台'),
  server('server', '服务端', 'servers', '运行环境'),
  subscriptionTool('subscription-tool', '订阅工具', 'subscription-tools', '运行方式'),
  ruleConfig('rule-config', '规则与配置', 'rules', '适配内核或软件'),
  other('other', '其他应用', 'apps', '支持平台');

  const ApplicationType(
    this.value,
    this.label,
    this.route,
    this.environmentLabel,
  );
  final String value, label, route, environmentLabel;

  static ApplicationType? fromValue(String? value) =>
      values.where((type) => type.value == value).firstOrNull;

  bool get hasAppPage => this == client || this == other;

  // Only the published type distinguishes helpers from proxy clients.
  // Untyped /apps links keep their legacy client interpretation.
  static ApplicationType? fromUrl(Uri uri, {String? declaredType}) {
    if (uri.scheme != 'https' ||
        uri.host != 'huarun.win' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.pathSegments.length != 2 ||
        uri.pathSegments.last.isEmpty ||
        uri.pathSegments.any((part) => part == '..' || part.contains('/'))) {
      return null;
    }
    return values
        .where(
          (type) =>
              type.route == uri.pathSegments.first &&
              (declaredType == null || type.value == declaredType),
        )
        .firstOrNull;
  }
}

enum CatalogDevice {
  steamDeck('Steam Deck', '/devices/steam-deck', 'steam-deck'),
  routers('路由器', '/routers', 'routers');

  const CatalogDevice(this.label, this.path, this.cacheKey);
  final String label, path, cacheKey;

  static CatalogDevice? fromLabel(String label) =>
      values.where((device) => device.label == label).firstOrNull;
}

class CatalogApp {
  const CatalogApp({
    required this.id,
    required this.name,
    required this.url,
    this.type = ApplicationType.client,
    this.alias = '',
    this.environments = const [],
    this.badges = const [],
    this.versionSummary = '',
    this.catalogUpdatedAt,
    this.projectStart,
    this.archived = false,
    this.description = '',
    this.icon,
    this.platforms = const [],
    this.core = '',
    this.source = '',
    this.price = '',
    this.sourceCategory,
    this.priceCategory,
    this.starCount,
    this.starsToday,
    this.stars7Days,
    this.stars30Days,
    this.ratingCount,
    this.ratingChange7Days,
    this.starNote,
    this.ratingNote,
    this.withdrawn = false,
    this.securityHold = false,
  });

  final String id, name, url, description, core, source, price;
  final ApplicationType type;
  final String alias, versionSummary;
  // Empty means explicitly undated. Missing (older HTML) still needs detail.
  final String? catalogUpdatedAt, projectStart;
  final bool archived;
  final List<String> environments, badges;
  bool get isClient => type == ApplicationType.client;
  bool get isSelf => type.hasAppPage && id == 'huarunwin';
  // Device caches and previously published HTML can predate the hold.
  final bool securityHold;
  bool get highRisk =>
      isClient && (securityHold || heldClientKeys.contains(key));
  bool get unavailable => highRisk || withdrawn;
  String get unavailableLabel => highRisk ? '高危 · 暂停下载' : '已下架';
  bool get supportsLibrary => type.hasAppPage && !isSelf && !highRisk;
  String get key => '${type.value}:$id';
  final String? icon;
  final String? sourceCategory, priceCategory, starNote, ratingNote;
  final int? starCount, starsToday, stars7Days, stars30Days, ratingCount;
  // Signed net change of the public store rating count over the last 7 days.
  final int? ratingChange7Days;
  final List<String> platforms;
  final bool withdrawn;

  /// Groups an exact published count the same way the website does.
  static String groupDigits(int value) {
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  String? get starCountLabel {
    final total = starCount;
    return total == null ? null : groupDigits(total);
  }

  String? get ratingCountLabel {
    final count = ratingCount;
    return count == null ? null : groupDigits(count);
  }

  String? get ratingChangeLabel {
    final change = ratingChange7Days;
    if (change == null) return null;
    final sign = change > 0
        ? '+'
        : change < 0
        ? '-'
        : '';
    return '$sign${groupDigits(change)}';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.value,
    'alias': alias,
    'environments': environments,
    'badges': badges,
    'versionSummary': versionSummary,
    if (projectStart != null) 'projectStart': projectStart,
    if (archived) 'archived': true,
    if (catalogUpdatedAt != null) 'catalogUpdatedAt': catalogUpdatedAt,
    'name': name,
    'url': url,
    'description': description,
    'icon': icon,
    'platforms': platforms,
    'core': core,
    'source': source,
    'price': price,
    'sourceCategory': sourceCategory,
    'priceCategory': priceCategory,
    'starCount': starCount,
    'starsToday': starsToday,
    'stars7Days': stars7Days,
    'stars30Days': stars30Days,
    'ratingCount': ratingCount,
    'ratingChange7Days': ratingChange7Days,
    'starNote': starNote,
    'ratingNote': ratingNote,
    'withdrawn': withdrawn,
    if (securityHold) 'securityHold': true,
  };
  factory CatalogApp.fromJson(Map<String, dynamic> json) => CatalogApp(
    id: json['id'] as String,
    type:
        ApplicationType.fromValue(json['type'] as String?) ??
        ApplicationType.fromUrl(Uri.parse(json['url'] as String)) ??
        ApplicationType.client,
    alias: json['alias'] as String? ?? '',
    environments: List<String>.from(json['environments'] as List? ?? []),
    badges: List<String>.from(json['badges'] as List? ?? []),
    versionSummary: json['versionSummary'] as String? ?? '',
    projectStart: json['projectStart'] as String?,
    archived: json['archived'] == true,
    catalogUpdatedAt: json['catalogUpdatedAt'] as String?,
    name: json['name'] as String,
    url: json['url'] as String,
    description: json['description'] as String? ?? '',
    icon: json['icon'] as String?,
    platforms: List<String>.from(json['platforms'] as List? ?? []),
    core: json['core'] as String? ?? '',
    source: json['source'] as String? ?? '',
    price: json['price'] as String? ?? '',
    sourceCategory: json['sourceCategory'] as String?,
    priceCategory: json['priceCategory'] as String?,
    starCount: json['starCount'] as int?,
    starsToday: json['starsToday'] as int?,
    stars7Days: json['stars7Days'] as int?,
    stars30Days: json['stars30Days'] as int?,
    ratingCount: json['ratingCount'] as int?,
    ratingChange7Days: json['ratingChange7Days'] as int?,
    starNote: json['starNote'] as String?,
    ratingNote: json['ratingNote'] as String?,
    withdrawn: json['withdrawn'] == true,
    securityHold: json['securityHold'] == true,
  );
}

class DownloadLink {
  const DownloadLink({
    required this.url,
    required this.label,
    this.platform,
    this.architecture,
    this.kind,
    this.sha256,
    this.checksumSource,
    this.version,
    this.releaseUrl,
    this.sizeLabel,
  });
  final String url, label;
  final String? platform, architecture, kind;
  final String? sha256, checksumSource;
  final String? version, releaseUrl;
  // Public HTML may publish only a rounded size, not an exact byte count.
  final String? sizeLabel;
  bool get isPackage => const [
    'dmg',
    'zip',
    'pkg',
    'apk',
    'exe',
    'msi',
    'msix',
    'deb',
    'rpm',
    'pkg.tar.zst',
    'appimage',
  ].contains(kind);
  bool get isDownloadable => isPackage || kind == 'resource';
}

String? normalizeSha256(String? value) {
  final digest = value?.trim().toLowerCase().replaceFirst(
    RegExp(r'^sha256:'),
    '',
  );
  return digest != null && RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)
      ? digest
      : null;
}

/// Public release and asset metadata parsed from the site's version HTML.
class CatalogRelease {
  const CatalogRelease({
    required this.page,
    required this.tag,
    required this.name,
    required this.publishedAt,
    required this.collectedAt,
    required this.assets,
    this.prerelease = false,
    this.recommended = false,
  });
  final Uri page;
  final String tag, name;
  final DateTime publishedAt, collectedAt;
  final bool prerelease, recommended;
  final List<DownloadLink> assets;
}

enum AppCommunityType {
  group('TG 群组'),
  channel('TG 频道'),
  website('官网'),
  github('GitHub');

  const AppCommunityType(this.label);
  final String label;
}

class AppCommunityLink {
  const AppCommunityLink({
    required this.type,
    required this.label,
    required this.url,
  });
  final AppCommunityType type;
  final String label, url;
}

typedef RelatedEntry = ({
  String name,
  String url,
  String? image,
  String subtitle,
});

class AppDetails {
  const AppDetails({
    required this.app,
    this.version,
    this.versionLabel = '版本',
    this.officialActions = const [],
    this.communityLinks = const [],
    this.updatedAt,
    this.description = '',
    this.changelog = '',
    this.screenshots = const [],
    this.downloads = const [],
    this.facts = const {},
    this.notices = const [],
    this.projectStart,
    this.startEvidence,
    this.people = const [],
    this.relatedApps = const [],
    this.officialUrl,
    this.releaseUrl,
    this.platformVersions = const {},
  });
  final CatalogApp app;
  final String versionLabel;
  // Resource actions retain their published labels and always open officially.
  final List<DownloadLink> officialActions;
  final List<AppCommunityLink> communityLinks;
  final String? version, updatedAt, officialUrl, releaseUrl;
  final String description, changelog;
  final List<String> screenshots, notices;
  final String? projectStart;
  final ({String label, String url, String note})? startEvidence;
  final List<RelatedEntry> people, relatedApps;
  final List<DownloadLink> downloads;
  final Map<String, String> facts;
  final Map<String, String> platformVersions;

  String? versionForPlatform(String platform) =>
      platformVersions.isEmpty ? version : platformVersions[platform];
}

class CatalogSnapshot {
  const CatalogSnapshot(
    this.apps,
    this.fetchedAt, {
    this.cached = false,
    this.warning,
  });
  final List<CatalogApp> apps;
  final DateTime fetchedAt;
  final bool cached;
  final String? warning;
}

class DetailSnapshot {
  const DetailSnapshot(
    this.details,
    this.fetchedAt, {
    this.cached = false,
    this.refreshFailed = false,
  });
  final AppDetails details;
  final DateTime fetchedAt;
  final bool cached;
  final bool refreshFailed;
}
