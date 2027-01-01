import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/models.dart';
import 'package:huarunwin/data/repository.dart';
import 'package:huarunwin/data/site_models.dart';
import 'package:huarunwin/services/app_controller.dart';
import 'package:huarunwin/services/favorites.dart';
import 'package:huarunwin/ui/favorites_page.dart';
import 'package:huarunwin/ui/settings.dart';
import 'package:huarunwin/ui/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_downloads.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'same slug in different app types survives restore and batch removal',
    () async {
      final preferences = await SharedPreferences.getInstance();
      final favorites = Favorites(preferences);
      for (final type in ApplicationType.values) {
        final app = CatalogApp(
          id: 'demo',
          name: type.label,
          type: type,
          url: 'https://huarun.win/${type.route}/demo',
        );
        expect(await favorites.toggle(Favorite.application(app)), isTrue);
      }
      await preferences.reload();
      final restored = Favorites(preferences);
      expect(
        restored.items.map((item) => item.app!.type),
        ApplicationType.values,
      );
      expect(await restored.remove({'client:demo', 'server:demo'}), isTrue);
      await preferences.reload();
      final remaining = Favorites(preferences);
      expect(remaining.items.map((item) => item.key), [
        'subscription-tool:demo',
        'rule-config:demo',
        'other:demo',
      ]);
    },
  );

  test('VPS provider pages share a key distinct from plans and topics', () {
    Favorite? site(String path, {bool directory = true}) => Favorite.site(
      SiteDocument(
        url: 'https://huarun.win/vps$path',
        title: '套餐',
        directory: directory,
        providers: const [SiteLink('示例厂商', 'https://huarun.win/vps/example')],
      ),
    );
    expect(site(''), isNull);
    expect(site('/topics/demo'), isNull);
    expect(site('/example/page/2')!.key, site('/example')!.key);
    expect(site('/example')!.title, '示例厂商');
    final plan = site('/example/basic#price', directory: false)!;
    expect(plan.key, '/vps/example/basic');
    expect(Favorite.decode(plan.encode()).key, plan.key);
  });

  for (final width in [390.0, 1100.0]) {
    testWidgets(
      'settings opens local favorites and reflects removal at $width',
      (tester) async {
        final directory = Directory.systemTemp.createTempSync(
          'favorites-widget',
        );
        final repo = CatalogRepository(directory);
        final controller = AppController(
          repo,
          await SharedPreferences.getInstance(),
        );
        final downloads = WidgetDownloads(directory);
        addTearDown(() {
          controller.dispose();
          downloads.dispose();
          downloads.client.close(force: true);
          downloads.macResolver.client.close(force: true);
          repo.client.close(force: true);
          directory.deleteSync(recursive: true);
        });
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(Brightness.light),
            home: Scaffold(
              body: SettingsPage(
                controller: controller,
                downloads: downloads,
                proxyTools: const Text('代理工具'),
              ),
            ),
          ),
        );
        final entry = find.text('我的收藏');
        final wiki = find.text('百科');
        expect(wiki, findsOneWidget);
        expect(
          tester.getTopLeft(entry).dy,
          greaterThan(tester.getTopLeft(find.text('外观')).dy),
        );
        expect(
          tester.getTopLeft(wiki).dy,
          lessThan(tester.getTopLeft(find.text('代理工具')).dy),
        );
        expect(
          tester.getTopLeft(wiki).dy,
          greaterThan(tester.getTopLeft(entry).dy),
        );
        expect(find.text('0'), findsOneWidget);
        final person = Favorite.site(
          const SiteDocument(
            url: 'https://huarun.win/people/demo',
            title: '示例人物',
          ),
        )!;
        await controller.favorites.toggle(person);
        await tester.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(find.byType(FavoritesPage), findsOneWidget);
        expect(find.text('示例人物'), findsOneWidget);
        await tester.tap(find.byTooltip('取消收藏'));
        await tester.pumpAndSettle();
        expect(find.text('还没有收藏'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('0'), findsOneWidget);
      },
    );
  }
}
