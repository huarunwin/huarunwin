import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/proxy_profile.dart';
import 'package:huarunwin/main.dart';
import 'package:huarunwin/services/proxy_controller.dart';

const profile = '''
mixed-port: 9090
external-controller: 0.0.0.0:6553
allow-lan: true
secret: unsafe
tun:
  enable: true
proxies:
  - {name: Alpha, type: socks5, server: alpha.example, port: 1080}
  - {name: Beta, type: http, server: beta.example, port: 8080}
proxy-groups:
  - {name: Select, type: select, proxies: [Alpha, Beta, REJECT]}
rules:
  - MATCH,Select
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'project licence and attribution are bundled, with the full unmodified GPL',
    () async {
      final gpl = await rootBundle.loadString('LICENSE');
      expect(gpl, File('LICENSE').readAsStringSync());
      expect(gpl, contains('GNU GENERAL PUBLIC LICENSE'));
      expect(gpl, contains('Version 3, 29 June 2007'));
      final entries = await projectLicenses(android: true).toList();
      expect(entries.first.packages.single, '华润赢客户端');
      expect(
        entries.first.paragraphs.map((e) => e.text).join(),
        contains('GPL-3.0-only'),
      );
      expect(
        entries.expand((e) => e.packages),
        containsAll(['FlClash', 'Concord', 'Prism UI', 'Gson']),
      );
      expect(
        await rootBundle.loadString('assets/licenses/flclash.txt'),
        contains('3bd22c49e67c1ae805a6278d102bd317435ad844'),
      );
    },
  );

  test('keeps routes and nodes but never turns on profile-controlled listeners or external scripts', () {
    final body = parseProxyYaml(profile)!;
    expect((body['proxies'] as List).length, 2);
    expect(body['rules'], ['MATCH,Select']);
    expect(body['proxy-groups'].single['proxies'], ['Alpha', 'Beta', 'REJECT']);
    expect(body.keys, isNot(contains('mixed-port')));
    expect(body.keys, isNot(contains('allow-lan')));
    expect(body.keys, isNot(contains('tun')));
    expect(jsonEncode(body), isNot(contains('unsafe')));
    expect(body.keys, isNot(contains('external-controller')));
    for (final extra in [
      'rule-providers: {rules: {type: file}}',
      'script: {code: dangerous}',
      'proxy-providers: {group: {type: http}}',
    ]) {
      expect(
        () => parseProxyYaml('$profile\n$extra'),
        throwsA(isA<ProfileException>()),
      );
    }
  });

  test('rejects invalid profiles, alias expansion, oversize and insecure subscriptions', () {
    for (final value in [
      'proxies: []',
      'proxies: [invalid]',
      'proxies: &rec [*rec]',
      'proxies: [{type: ssh, name: ssh}]',
      'x' * (maxProfileBytes + 1),
    ]) {
      expect(() => parseProxyYaml(value), throwsA(isA<ProfileException>()));
    }
    for (final url in [
      'file:///test',
      'http://example.org',
      'https://a:b@example.org',
      'https://example.org/#key',
    ]) {
      expect(() => subscriptionUrl(url), throwsA(isA<ProfileException>()));
    }
    expect(
      subscriptionUrl(' https://example.org/key?x=one%2Btwo ').query,
      'x=one%2Btwo',
    );
  });

  test('converts share links locally, builds a selectable group, and redacts bad source errors', () async {
    final result = await parseProxyInput('ss://example.invalid', (
      source,
    ) async {
      expect(source, 'ss://example.invalid');
      return '{"proxies":[{"name":"First","type":"http","server":"example.org","port":80}]}';
    });
    expect(result['rules'], ['MATCH,节点选择']);
    expect(result['proxy-groups'].first['proxies'], ['First']);
    expect(
      () => parseProxyYaml('proxies: [bad secret'),
      throwsA(
        isA<ProfileException>().having(
          (e) => e.message,
          'error',
          isNot(contains('secret')),
        ),
      ),
    );
  });

  group('service bridge', () {
    const channel = MethodChannel('test/huarun/proxy');
    late ProxyController c;
    String? saved;
    var phase = 'off';
    var generation = 0;
    var failSave = false, failFetch = false;
    var damaged = false, inactive = false;
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    setUp(() {
      saved = null;
      calls.clear();
      phase = 'off';
      generation = 0;
      failSave = failFetch = false;
      damaged = inactive = false;
      Object state() => {
        'phase': phase,
        'elapsed': 0,
        'generation': generation,
      };
      String? groups() {
        final current = ProxyProfiles.decode(saved).current;
        if (current == null) return null;
        return jsonEncode({
          'order': ['GLOBAL', 'Select'],
          'groups': [
            {
              'name': 'GLOBAL',
              'hidden': true,
              'now': current.picks['GLOBAL'] ?? 'Select',
              'type': 'Selector',
              'all': ['Select', 'Alpha'],
            },
            {
              'name': 'Select',
              'now': current.picks['Select'] ?? 'Alpha',
              'type': 'Selector',
              'all': ['Alpha', 'Beta', 'REJECT'],
            },
          ],
          'nodes': [
            {'name': 'Alpha', 'type': 'socks5'},
            {'name': 'Beta', 'type': 'http'},
          ],
        });
      }

      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'state':
            return state();
          case 'restore':
            return {
              'damaged': damaged,
              'inactive': inactive,
              'document': saved,
              'groups': inactive ? null : groups(),
              'traffic': <String, int>{},
            };
          case 'discardDamaged':
            damaged = false;
            saved = null;
            return null;
          case 'connections':
            return '[{"host":"example.test"}]';
          case 'exit':
            return jsonEncode({'body': 'ip=192.0.2.1\nloc=XX'});
          case 'sample':
            return {'stats': null, 'traffic': <String, int>{}};
          case 'change':
            if (failSave) {
              throw PlatformException(code: 'save', message: '保存失败');
            }
            saved = call.arguments['document'];
            return groups();
          case 'groups':
            return groups();
          case 'start':
            phase = 'permission';
            generation++;
            return state();
          case 'stop':
            phase = 'off';
            generation++;
            return state();
          case 'delay':
            return jsonEncode({'value': 42});
        }
        throw MissingPluginException();
      });
      c = ProxyController(
        channel: channel,
        fetch: (uri) async {
          if (failFetch) throw const SocketException('a private URL');
          return (text: profile, quota: {'upload': 4, 'total': 100});
        },
      );
    });
    tearDown(() {
      c.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });
    test('import, append, choose, switch modes, persist, update, and remove with rollback', () async {
      expect(await c.restore(), isTrue);
      expect(c.current, isNull);
      expect(
        await c.importProfile(name: 'One', url: 'https://example.org/key'),
        isTrue,
      );
      final one = c.current!;
      expect(one.quota['total'], 100);
      expect(await c.importProfile(name: 'Two', content: profile), isTrue);
      expect(c.current!.id, one.id);
      expect(c.profiles.items.length, 2);
      expect(c.outbound, 'Alpha');
      expect(await c.pick('Select', 'Beta'), isTrue);
      expect(c.outbound, 'Beta');
      await c.testNodes(['Alpha', 'Beta', 'Beta']);
      expect(c.delays, {'Alpha': 42, 'Beta': 42});
      expect(calls.where((e) => e == 'delay').length, 2);
      expect(await c.setMode(ProxyMode.global), isTrue);
      expect(c.groups.single.name, 'GLOBAL');
      expect(c.outbound, 'Beta');
      expect(await c.pick('GLOBAL', 'Alpha'), isTrue);
      expect(await c.update(c.current!), isTrue);
      expect(c.current!.picks['GLOBAL'], 'Alpha');
      expect(c.outbound, 'Alpha');
      expect(await c.setMode(ProxyMode.direct), isTrue);
      expect(c.outbound, 'DIRECT');
      expect(ProxyProfiles.decode(saved).current!.picks, {
        'Select': 'Beta',
        'GLOBAL': 'Alpha',
      });
      final two = c.profiles.items.last;
      final before = saved;
      failSave = true;
      expect(await c.select(two), isFalse);
      expect(c.current!.id, one.id);
      expect(saved, before);
      failSave = false;
      failFetch = true;
      expect(await c.update(one), isFalse);
      expect(c.error, isNot(contains('private URL')));
      expect(saved, before);
      expect(await c.select(two), isTrue);
      expect(c.current!.id, two.id);
      expect(await c.remove(two), isTrue);
      expect(c.current!.id, one.id);
      expect(await c.remove(one), isTrue);
      expect(c.current, isNull);
      expect(calls, isNot(contains('start')));
    });
    test('a rejected selection stays editable but cannot start', () async {
      await c.restore();
      await c.importProfile(name: 'First', content: profile);
      inactive = true;
      expect(await c.restore(), isTrue);
      expect(c.inactive, isTrue);
      expect(c.current!.name, 'First');
      expect(await c.toggle(), isFalse);
      expect(calls, isNot(contains('start')));
      expect(await c.importProfile(name: 'Fixed', content: profile), isTrue);
      expect(c.inactive, isFalse);
      expect(c.current!.name, 'Fixed');
      expect(c.profiles.items, hasLength(2));
    });

    test('a damaged store only resets by explicit request while off', () async {
      damaged = true;
      expect(await c.restore(), isFalse);
      expect(c.damaged, isTrue);
      expect(c.ready, isFalse);
      expect(calls, isNot(contains('discardDamaged')));
      phase = 'on';
      await c.refreshState();
      expect(await c.discardDamaged(), isFalse);
      expect(calls, isNot(contains('discardDamaged')));
      phase = 'off';
      await c.refreshState();
      expect(await c.discardDamaged(), isTrue);
      expect(c.damaged, isFalse);
      expect(c.ready, isTrue);
    });

    test(
      'refreshes the current exit on change and retries an unconfirmed stop',
      () async {
        await c.restore();
        await c.importProfile(name: 'First', content: profile);
        phase = 'on';
        generation++;
        await c.refreshState();
        expect(c.needsExitProbe, isTrue);
        await c.probe(exit: true);
        expect(c.exitIp, '192.0.2.1');
        expect(c.needsExitProbe, isFalse);
        await c.pick('Select', 'Beta');
        expect(c.exitIp, isNull);
        expect(c.needsExitProbe, isTrue);
        await c.sample();
        expect(calls, isNot(contains('connections')));
        final rows = c.connectionFeed.first;
        await c.sample();
        expect((await rows).single['host'], 'example.test');
        phase = 'uncertain';
        generation++;
        await c.refreshState();
        expect(c.uncertain, isTrue);
        expect(await c.toggle(), isTrue);
        expect(calls.last, 'stop');
        expect(c.phase, ProxyPhase.off);
      },
    );

    test('never announces connection on consent request, cancellation or stale state', () async {
      await c.restore();
      expect(await c.toggle(), isFalse);
      expect(calls, isNot(contains('start')));
      await c.importProfile(name: 'One', content: profile);
      expect(await c.toggle(), isTrue);
      expect(c.phase, ProxyPhase.permission);
      expect(c.connected.value, isFalse);
      await c.toggle();
      expect(c.phase, ProxyPhase.off);
      phase = 'on';
      generation--;
      await c.refreshState();
      expect(c.connected.value, isFalse);
      generation += 2;
      await c.refreshState();
      expect(c.connected.value, isTrue);
      expect(await c.setVpn(false), isFalse);
      expect(await c.remove(c.current!), isFalse);
      phase = 'off';
      await c.refreshState();
      expect(c.connected.value, isFalse);
    });
  });
}
