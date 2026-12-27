import 'dart:io';

import 'package:fl_clash/common/embedding.dart';
import 'package:fl_clash/common/preferences.dart';
import 'package:fl_clash/embedded.dart';
import 'package:fl_clash/providers/http.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
