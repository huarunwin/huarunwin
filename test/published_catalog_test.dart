import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/catalog_filters.dart';
import 'package:huarunwin/data/html_parser.dart';
import 'package:huarunwin/data/models.dart';
import 'package:huarunwin/data/site_models.dart';
import 'package:huarunwin/data/site_parser.dart';
import 'package:huarunwin/services/favorites.dart';

void main() {
  test('a script-only feed page is not an empty directory', () {
    expect(
      () => PublicSiteParser().parse(
        '<body data-feed-shell="page"><main><div class="feed-page">'
            '<div class="feed-loading">正在加载动态…</div></div></main></body>',
        'https://huarun.win/feed/page/2',
      ),
      throwsA(isA<FeedShellException>()),
    );
  });

  test(
    'project dates are strict and unknown dates stay last in either direction',
    () {
      final apps = SiteHtmlParser().catalog('''
      <article class="app-card" data-project-start-v1="2025-02-29"><h2><a href="/apps/bad">Unknown</a></h2></article>
      <article class="app-card" data-project-start-v1="2024-02-29"><h2><a href="/apps/a">A</a></h2></article>
      <article class="app-card"><h2><a href="/apps/b">B</a></h2></article>
      <article class="app-card app-card-archived" data-project-start-v1="2012-01-01"><h2><a href="/apps/c">C</a></h2></article>
    ''');
      expect(apps.first.projectStart, isNull);
      expect(CatalogApp.fromJson(apps[1].toJson()).projectStart, '2024-02-29');
      Iterable<String> sorted(ProjectOrder order) => filterCatalog(
        apps,
        sort: CatalogSort.projectStart,
        projectOrder: order,
        knownStarts: const {'client:b': '2020-01-01'},
      ).map((app) => app.id);
      expect(sorted(ProjectOrder.earliest), ['b', 'a', 'bad', 'c']);
      expect(sorted(ProjectOrder.latest), ['a', 'b', 'bad', 'c']);
    },
  );

  test(
    'wiki reads folded links and keeps distinct anchors and a clean title',
    () {
      final page = PublicSiteParser().parse('''
      <main><article class="history-page"><h1>百科</h1><div class="wiki-directory">
      <section data-wiki-category="app"><h2>应用</h2>
      <a class="wiki-card" href="/wiki/a"><h3 class="wiki-card-title"><span>A</span></h3></a>
      <details><a class="wiki-static-link" href="/wiki/b">B</a>
      <a class="wiki-static-link" href="https://example.org/wiki/b">External</a></details></section>
      <section data-wiki-category="history"><h2>历史</h2>
      <a class="wiki-static-link" href="/wiki/history/apps#one">One</a>
      <a class="wiki-static-link" href="/wiki/history/apps#two">Two</a>
      </section></div></article></main>''', 'https://huarun.win/wiki');
      expect(page.items.map((i) => i.title), ['A', 'B', 'One', 'Two']);
      expect(page.partialDirectory, isFalse);
      final collapsed = PublicSiteParser().parse('''
      <main><article class="history-page"><h1>百科</h1><div class="wiki-directory">
      <section data-wiki-category="app"><h2>应用</h2>
      <a class="wiki-card" href="/wiki/a"><h3 class="wiki-card-title"><span>A</span></h3></a>
      <button class="wiki-section-more">查看更多</button>
      </section></div></article></main>''', 'https://huarun.win/wiki');
      expect(collapsed.partialDirectory, isTrue);
      expect(
        const SiteQuery(facets: {'分类': '应用'}).apply(page.items),
        hasLength(2),
      );
      expect(Favorite.site(page), isNull);
      final detail = PublicSiteParser().parse('''
      <main><div class="history-page"><div class="wiki-main-column"><div class="article-content">
      <article><header><h1>B<span class="subtitle">简介</span></h1></header><p>正文</p></article>
      </div></div></div></main>''', page.items[1].url);
      expect(detail.reading?.title, 'B');
      expect(
        Favorite.decode(Favorite.site(detail)!.encode()).kind,
        FavoriteKind.wiki,
      );
    },
  );

  test(
    'airport TG order uses static pagination and preserves the annual cycle',
    () {
      final page = PublicSiteParser().parse('''
      <main><div class="catalog"><h1>机场</h1>
      <article class="vps-card airport-entry"><h2><a class="vps-card-link" href="/jichang/a">
      <span class="airport-entry-name">A</span><span class="airport-entry-cycle">年付</span>
      <span class="airport-entry-telegram">1,230 人</span></a></h2>
      <p class="airport-entry-telegram-mobile">1230 人</p>
      <p class="airport-product-price"><span class="airport-product-amount">¥2</span>
      <span class="airport-product-period">/ 月起</span></p></article>
      <nav class="airport-pagination"><a href="/jichang/page/2?sort=telegram">下一页</a></nav></div></main>
    ''', 'https://huarun.win/jichang/order/telegram');
      final item = page.items.single;
      expect(item.price, isNull);
      expect(item.monthlyPrice, 2);
      expect(item.telegramMembers, 1230);
      expect(item.facets['付款周期'], ['年付']);
      expect(page.nextUrl, 'https://huarun.win/jichang/order/telegram/page/2');
    },
  );

  test(
    'VPS quota and port conversions do not populate airport monthly traffic',
    () {
      final page = PublicSiteParser().parse('''
      <main><div class="catalog"><h1>VPS</h1>
      <article class="vps-card" data-vps-ip-types="native,ipv6-only">
      <h2><a class="vps-card-link" href="/vps/a/p">A · B</a></h2>
      <span class="vps-availability">无货</span>
      <dl><div data-vps-spec="traffic"><dt>流量额度</dt><dd>1 TB</dd></div>
      <div data-vps-spec="bandwidth"><dt>端口带宽</dt><dd>1 Gbps</dd></div></dl>
      </article></div></main>''', 'https://huarun.win/vps');
      final item = page.items.single;
      expect(item.traffic, isNull);
      expect(item.facets['流量额度'], contains('≥ 1000 GB'));
      expect(item.facets['端口带宽'], contains('≥ 1000 Mbps'));
      expect(item.facets['库存'], ['无货']);
      expect(item.facets['IP 类型'], ['原生 IP', '仅 IPv6']);
    },
  );
}
