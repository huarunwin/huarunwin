import 'dart:io';

import 'package:fl_clash/common/embedding.dart';
import 'package:fl_clash/common/preferences.dart';
import 'package:fl_clash/embedded.dart';
import 'package:fl_clash/providers/http.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/models.dart';
import 'package:huarunwin/data/repository.dart';
import 'package:huarunwin/main.dart';
import 'package:huarunwin/services/app_controller.dart';
import 'package:huarunwin/services/downloads.dart';
import 'package:huarunwin/ui/navigation_mode.dart';
import 'package:huarunwin/ui/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'embedded preferences start independently and clear only their own keys',
    () async {
      const existing = <String, Object>{
        'version': 1,
        'proxy.version': 2,
        'flclash.version': 3,
        'flclash.config': '{"old":true}',
        'flclash_module_other': 'unrelated',
      };
      SharedPreferences.setMockInitialValues(existing);
      embeddedHost = EmbeddedHost(onExit: () {});
      addTearDown(() => embeddedHost = null);
      await preferences.rebind();
      final store = await SharedPreferences.getInstance();
      expect(await preferences.getVersion(), 0);
      expect(await preferences.getConfigMap(), isNull);

      await preferences.setVersion(4);
      expect(store.getInt('flclash_module.version'), 4);
      await preferences.rebind();
      expect(await preferences.getVersion(), 4);
      await preferences.clearPreferences();
      expect({
        for (final key in store.getKeys()) key: store.get(key),
      }, existing);
    },
  );

  test(
    'the proxy loads its own roots without replacing the host context',
    () async {
      final original = SecurityContext.defaultContext;
      final overrides = HttpOverrides.current;
      final context = await FlClashHttpOverrides.embeddedContext(
        'assets/proxy/ca-certificates.crt',
      );
      expect(context, isNot(same(original)));
      expect(SecurityContext.defaultContext, same(original));
      expect(HttpOverrides.current, same(overrides));
    },
  );

  testWidgets('corrupt settings require confirmation and preserve host data', (
    tester,
  ) async {
    const key = 'flclash_module.config';
    const broken = '{"incomplete":';
    SharedPreferences.setMockInitialValues({key: broken, 'host.value': 'keep'});
    embeddedHost = EmbeddedHost(onExit: () {});
    addTearDown(() => embeddedHost = null);
    await preferences.rebind();
    final store = await SharedPreferences.getInstance();
    await expectLater(
      preferences.getConfigMap(),
      throwsA(isA<EmbeddedPreferencesException>()),
    );
    var exits = 0;
    final module = EmbeddedFlClash(
      onExit: () => exits++,
      onConnected: (_) {},
      caBundleAsset: 'assets/proxy/ca-certificates.crt',
      versionAsset: 'third_party/FlClash/pubspec.yaml',
      clearDataTip: 'Reset all proxy data',
      clearPreferencesTip: 'Reset only proxy settings',
    );
    await tester.pumpWidget(
      module.failurePage(
        const EmbeddedPreferencesException(),
        StackTrace.current,
      ),
    );
    await tester.pump();
    expect(find.textContaining(broken), findsNothing);
    await tester.tap(find.text('Clear data'));
    await tester.pumpAndSettle();
    expect(find.text('Reset only proxy settings'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.getString(key), broken);
    expect(exits, 0);
    await tester.tap(find.text('Clear data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(store.containsKey(key), isFalse);
    expect(store.getString('host.value'), 'keep');
    expect(exits, 1);
  });

  testWidgets(
    'combined settings isolate host textScaler from FlClash scaling',
    (tester) async {
      final folder = Directory.systemTemp.createTempSync('huarun-scaler-test');
      addTearDown(() => folder.deleteSync(recursive: true));
      SharedPreferences.setMockInitialValues({
        'catalogPlatform': '全部',
        'navigationMode': HomeNavigationMode.proxyFirst.name,
        'lastProxyHomeTab': 'settings',
      });
      final prefs = await SharedPreferences.getInstance();
      final repository = CatalogRepository(folder);
      addTearDown(() => repository.client.close(force: true));
      final controller = AppController(repository, prefs)
        ..snapshot = CatalogSnapshot(const [], DateTime.now());
      addTearDown(controller.dispose);
      final downloads = DownloadManager(folder);
      addTearDown(downloads.dispose);

      double? hostSettingsScale;
      double? proxyToolsScale;
      final proxyPage = Builder(
        builder: (context) {
          final tabs = EmbeddedNavigation.maybeOf(context)?.tabs;
          if (tabs == null) return const SizedBox.shrink();
          return MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.4)),
            child: Builder(
              builder: (proxyContext) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  tabs.onItems(const [PageLabel.dashboard, PageLabel.tools]);
                });
                return EmbeddedRoot(
                  child: tabs.settingsBuilder(
                    proxyContext,
                    Builder(
                      builder: (toolsContext) {
                        proxyToolsScale = MediaQuery.textScalerOf(toolsContext)
                            .scale(10);
                        return const Text('FlClash Tools');
                      },
                    ),
                  ),
                );
              },
            ),
          );
        },
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        HuarunApp(
          controller: controller,
          downloads: downloads,
          proxyDashboard: (page: proxyPage, open: null),
        ),
      );
      await tester.pumpAndSettle();
      final settingsElement = tester.element(find.byType(SettingsPage));
      hostSettingsScale = MediaQuery.textScalerOf(settingsElement).scale(10);
      expect(hostSettingsScale, closeTo(10.0, 0.01));
      expect(proxyToolsScale, closeTo(14.0, 0.01));
    },
  );
}
