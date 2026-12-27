import 'package:fl_clash/common/embedding.dart';
import 'package:fl_clash/common/preferences.dart';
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
}
