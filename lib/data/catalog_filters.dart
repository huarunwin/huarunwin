import 'models.dart';

enum CatalogSort {
  comprehensive('综合'),
  updated('最近更新'),
  projectStart('项目时间'),
  stars('开源热度'),
  ratings('评分数');

  const CatalogSort(this.label);
  final String label;
}

enum ProjectOrder {
  earliest('最早优先'),
  latest('最新优先');

  const ProjectOrder(this.label);
  final String label;
}

enum CatalogStarPeriod {
  today('今日'),
  week('7 日'),
  month('30 日');

  const CatalogStarPeriod(this.label);
  final String label;

  int? count(CatalogApp app) => switch (this) {
    today => app.starsToday,
    week => app.stars7Days,
    month => app.stars30Days,
  };
}

enum CatalogStarMetric {
  count('新增数'),
  share('新增占比');

  const CatalogStarMetric(this.label);
  final String label;
}

const catalogCorePaths = {
  'Concord': 'concord',
  'Shoes': 'shoes',
  'Mihomo': 'mihomo',
  'sing-box': 'sing-box',
  '自研': 'unknown',
  'Xray': 'xray',
  'V2Ray': 'v2ray',
  'meow-rs': 'meow-rs',
  'clash-rs': 'clash-rs',
  '其他': 'native',
};
const catalogSources = ['全部', '开源', '源码不完整', '未公开'];
const catalogPrices = ['全部', '免费', '付费', '待核实'];
const catalogPlatforms = [
  '全部',
  'macOS',
  'Windows',
  'Android',
  'iOS',
  'tvOS',
  'Linux',
  'HarmonyOS',
  'Steam Deck',
  '路由器',
  'OpenWrt',
  'Asuswrt-Merlin',
];

DateTime? catalogDate(String? value) {
  if (value == null ||
      !RegExp(r'^\d{4}-\d{2}-\d{2}(?:$|T)').hasMatch(value) ||
      DateTime.tryParse(value) == null) {
    return null;
  }
  final date = DateTime.tryParse(value.substring(0, 10));
  return date != null &&
          date.toIso8601String().startsWith(value.substring(0, 10))
      ? date
      : null;
}

List<CatalogApp> filterCatalog(
  List<CatalogApp> apps, {
  ApplicationType? type,
  String platform = '全部',
  String source = '全部',
  String price = '全部',
  String query = '',
  Set<String>? coreIds,
  Set<String>? deviceIds,
  CatalogSort sort = CatalogSort.comprehensive,
  CatalogStarPeriod starPeriod = CatalogStarPeriod.week,
  CatalogStarMetric starMetric = CatalogStarMetric.count,
  ProjectOrder projectOrder = ProjectOrder.earliest,
  Map<String, String> knownStarts = const {},
  Map<String, DateTime?> updateDates = const {},
}) {
  final words = query.trim().toLowerCase().split(RegExp(r'\s+'));
  final matches = apps.indexed.where((entry) {
    final app = entry.$2;
    final sourceType = app.sourceCategory ?? app.source;
    // Exact free labels remain useful for older in-memory summaries. Missing
    // prices and "免费下载" never imply that full functionality is free.
    final priceType = app.priceCategory ?? (app.price == '免费' ? '免费' : null);
    final text =
        '${app.name} ${app.type == ApplicationType.other ? app.id : ''} ${app.alias} ${app.type.label} ${app.description} ${app.core} ${app.platforms.join(' ')} ${app.environments.join(' ')} ${app.badges.join(' ')} ${app.versionSummary}'
            .toLowerCase();
    final clientFilter =
        platform != '全部' ||
        coreIds != null ||
        deviceIds != null ||
        source != '全部' ||
        price != '全部';
    return (type == null || app.type == type) &&
        (!clientFilter || app.isClient) &&
        (coreIds == null || coreIds.contains(app.key)) &&
        (deviceIds == null || deviceIds.contains(app.key)) &&
        (platform == '全部' || app.platforms.contains(platform)) &&
        (source == '全部' || sourceType == source) &&
        (price == '全部' || priceType == price) &&
        words.every(text.contains) &&
        (sort != CatalogSort.stars ||
            ((!app.type.hasAppPage || sourceType == '开源') &&
                starPeriod.count(app) != null &&
                starPeriod.count(app)! >= 0 &&
                (starMetric == CatalogStarMetric.count ||
                    app.starCount != null && app.starCount! > 0))) &&
        (sort != CatalogSort.ratings ||
            (app.ratingCount != null && app.ratingCount! >= 0));
  }).toList();
  final starts = {
    if (sort == CatalogSort.projectStart)
      for (final (_, app) in matches)
        app.key: catalogDate(app.projectStart ?? knownStarts[app.key]),
  };
  matches.sort((left, right) {
    final a = left.$2, b = right.$2;
    final withdrawn =
        (a.unavailable || a.archived ? 1 : 0) -
        (b.unavailable || b.archived ? 1 : 0);
    if (withdrawn != 0) return withdrawn;
    final order = switch (sort) {
      CatalogSort.comprehensive => a.type.index.compareTo(b.type.index),
      CatalogSort.projectStart => _compareDates(
        starts[a.key],
        starts[b.key],
        earliest: projectOrder == ProjectOrder.earliest,
      ),
      CatalogSort.updated => _compareDates(
        updateDates[a.key],
        updateDates[b.key],
      ),
      CatalogSort.stars =>
        starMetric == CatalogStarMetric.count
            ? starPeriod.count(b)!.compareTo(starPeriod.count(a)!)
            : (starPeriod.count(b)! / b.starCount!).compareTo(
                starPeriod.count(a)! / a.starCount!,
              ),
      CatalogSort.ratings => b.ratingCount!.compareTo(a.ratingCount!),
    };
    return order != 0 ? order : left.$1.compareTo(right.$1);
  });
  return matches.map((entry) => entry.$2).toList();
}

int _compareDates(DateTime? a, DateTime? b, {bool earliest = false}) =>
    a == null
    ? (b == null ? 0 : 1)
    : b == null
    ? -1
    : earliest
    ? a.compareTo(b)
    : b.compareTo(a);
