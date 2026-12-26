import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/proxy_layout.dart';
import 'package:huarunwin/data/proxy_profile.dart';
import 'package:huarunwin/data/proxy_services.dart';
import 'package:huarunwin/services/proxy_controller.dart';
import 'package:huarunwin/ui/proxy/dashboard.dart';
import 'package:huarunwin/ui/proxy/status_backdrop.dart';
import 'package:huarunwin/ui/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const channel = MethodChannel('test/live-proxy');
  late ProxyController controller;
  late SharedPreferences preferences;
  late String? saved;
  late List<String> calls;
  late bool online;
  late int activeConnections;
  late List<List<String>> probes;
  const phone = ProxyLayout(android: true, grid: false);

  setUp(() async {
    saved = null;
    calls = [];
    online = false;
    activeConnections = 0;
    probes = [];
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    controller = ProxyController(channel: channel);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var recording = true;
    var cleared = false;
    Map<String, dynamic> counters() => {
      'traffic': <String, int>{
        if (online) ...{
          'up': 16384,
          'down': 81920,
          'totalUp': 1024,
          'totalDown': 4096,
        },
      },
      'recording': recording,
      'usage': [
        for (var i = 1; i <= 7; i++)
          {
            'date': '2026-03-0$i',
            'up': cleared ? 0 : i,
            'down': cleared ? 0 : i * 10,
          },
      ],
    };
    String? groups() => saved == null
        ? null
        : jsonEncode({
            'order': ['Example'],
            'groups': [
              {
                'name': 'Example',
                'now': 'Alpha',
                'type': 'Selector',
                'all': ['Alpha', 'Beta'],
              },
            ],
            'nodes': [
              {'name': 'Alpha', 'type': 'socks5'},
              {'name': 'Beta', 'type': 'http'},
            ],
          });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'restore':
          return {'document': saved, 'groups': groups(), ...counters()};
        case 'setUsage':
          recording = call.arguments;
          return counters();
        case 'clearUsage':
          cleared = true;
          return counters();
        case 'change':
          saved = call.arguments['document'];
          return groups();
        case 'addresses':
          return ['192.0.2.1'];
        case 'services':
          final targets = List<String>.from(call.arguments);
          probes.add(targets);
          return jsonEncode({
            'items': [
              for (final id in targets)
                {
                  'name': id,
                  'status': 'available',
                  'delay': 24,
                  'region': 'XX',
                },
            ],
          });
        case 'sample':
          return {
            'stats': jsonEncode({
              'rss': 12345,
              if (call.arguments == true)
                'connections': {'open': activeConnections},
            }),
            ...counters(),
          };
        case 'connections':
          return jsonEncode(
            List.generate(
              activeConnections,
              (i) => {
                'host': 'test$i.example',
                'destinationPort': 443,
                'chains': ['Alpha'],
                'upload': 20,
                'download': 40,
              },
            ),
          );
        case 'state':
          return {
            'generation': 0,
            'phase': online ? 'on' : 'off',
            'elapsed': 0,
          };
        case 'groups':
          return groups();
        case 'start':
          return {'generation': 1, 'phase': 'permission', 'elapsed': 0};
        case 'stop':
          return {'generation': 2, 'phase': 'off', 'elapsed': 0};
        case 'delay':
          return '{"value":33}';
      }
      throw MissingPluginException();
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      controller.dispose();
    });
  });

  Future<void> show(
    WidgetTester tester,
    double width, {
    double scale = 1,
    bool all = false,
    bool configured = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 880);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    if (all) await phone.save(preferences, phone.options);
    if (configured) {
      saved = jsonEncode(
        ProxyProfiles(
          selected: '1',
          items: [
            ProxyProfile(
              id: '1',
              name: '示例配置',
              body: {
                'proxies': [
                  {'name': 'Alpha'},
                  {'name': 'Beta'},
                ],
              },
              updated: DateTime(2026, 1),
            ),
          ],
        ),
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(all ? Brightness.dark : Brightness.light, width: width),
        home: Scaffold(
          body: AndroidProxyDashboard(
            controller: controller,
            preferences: preferences,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 640.0, 860.0, 1160.0]) {
    testWidgets(
      'live dashboard at $width handles layout, status style and lazy activation',
      (tester) async {
        await show(
          tester,
          width,
          all: true,
          scale: width == 320 ? 2 : 1,
          configured: true,
        );
        expect(find.byType(StatusPower), findsOneWidget);
        expect(find.text('未连接'), findsOneWidget);
        expect(find.text('布局预览，尚未接入代理服务'), findsNothing);
        expect(calls, isNot(contains('start')));
        expect(calls, isNot(contains('exit')));
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('状态卡片样式'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('经典'));
        await tester.tap(find.text('经典'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('完成'));
        await tester.pumpAndSettle();
        expect(find.byType(ClassicBackdrop), findsOneWidget);
        expect(preferences.getBool('proxy.bloom'), isFalse);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('usage supports day selection, pausing, and confirmed clearing', (
    tester,
  ) async {
    await phone.save(preferences, [ProxyCard.status, ProxyCard.traffic]);
    await show(tester, 390);
    expect(controller.usage, hasLength(7));
    expect(find.text('77 B'), findsOneWidget);
    await tester.tap(find.text('流量统计'));
    await tester.pumpAndSettle();
    expect(find.text('近七天合计 · 308 B'), findsOneWidget);
    expect(find.text('下载 · 70 B'), findsOneWidget);
    await tester.tap(find.text('二').last);
    await tester.pumpAndSettle();
    expect(find.text('3月3日'), findsOneWidget);
    expect(find.text('上传 · 3 B'), findsOneWidget);
    await tester.tap(find.text('记录流量'));
    await tester.pumpAndSettle();
    expect(controller.recording, isFalse);
    await tester.tap(find.text('清除统计'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('clearUsage')));
    await tester.tap(find.text('清除统计'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认清除'));
    await tester.pumpAndSettle();
    expect(find.text('近七天合计 · 0 B'), findsOneWidget);
    expect(controller.recording, isFalse);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开启'));
    await tester.pumpAndSettle();
    expect(controller.recording, isTrue);
    expect(calls, isNot(contains('start')));
    expect(calls, isNot(contains('exit')));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final width in [860.0, 1100.0]) {
    testWidgets('recent usage fits the grid at $width', (tester) async {
      const grid = ProxyLayout(android: true, grid: true);
      await grid.save(preferences, [
        ProxyCard.traffic,
        ...grid.defaults.skip(1),
      ]);
      await show(tester, width);
      expect(find.text('77 B'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('service choices are local until a check is requested', (
    tester,
  ) async {
    await preferences.setBool('proxy.exitIp', false);
    await phone.save(preferences, [ProxyCard.status, ProxyCard.services]);
    await show(tester, 390, configured: true);
    await tester.tap(find.text('服务状态'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('管理服务'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('service-google')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(ProxyServiceLayout.read(preferences).disabled, isEmpty);
    await tester.tap(find.byTooltip('管理服务'));
    await tester.pumpAndSettle();
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(2, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('service-google')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final savedServices = ProxyServiceLayout.read(preferences);
    expect(savedServices.enabled.first, 'youtube');
    expect(savedServices.disabled, {'google'});
    expect(find.byTooltip('检测 Google'), findsNothing);
    expect(probes, isEmpty);
    online = true;
    await controller.refreshState();
    await tester.pump();
    await controller.probe(targets: ['unknown']);
    expect(probes, isEmpty);
    await tester.tap(find.byTooltip('检测 GitHub'));
    await tester.pump();
    await tester.pump();
    expect(probes.single, ['github']);
    expect(find.text('可用 · XX · 24 ms'), findsOneWidget);
    await tester.tap(find.byTooltip('检测 YouTube'));
    await tester.pump();
    await tester.pump();
    expect(controller.services, hasLength(2));
    await tester.tap(find.text('检测全部'));
    await tester.pump();
    await tester.pump();
    expect(probes.last, savedServices.enabled);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('copying the first intranet address is explicit', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await phone.save(preferences, [ProxyCard.status, ProxyCard.address]);
    await show(tester, 390, configured: true);
    expect(copied, isNull);
    await tester.tap(find.byTooltip('复制内网 IP'));
    await tester.pump();
    expect(copied, '192.0.2.1');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final width in [320.0, 390.0, 680.0, 860.0, 1160.0]) {
    testWidgets('full speed history stays below its totals at $width', (
      tester,
    ) async {
      await preferences.setBool('proxy.exitIp', false);
      await phone.save(preferences, [ProxyCard.status, ProxyCard.speed]);
      await show(tester, width, configured: true, scale: width == 320 ? 2 : 1);
      online = true;
      await controller.refreshState();
      await tester.pump(const Duration(seconds: 2));
      for (var i = 0; i < 65; i++) {
        await controller.sample();
      }
      await tester.pump();
      expect(controller.history.length, ProxyController.historyLength);
      expect(
        controller.historyRevision,
        greaterThan(ProxyController.historyLength),
      );
      for (final (key, total) in [
        ('proxy-upload', '累计 1.0 KB'),
        ('proxy-download', '累计 4.0 KB'),
      ]) {
        final plot = tester.getRect(find.byKey(ValueKey(key)));
        expect(plot.height, greaterThan(20));
        expect(plot.top, greaterThan(tester.getRect(find.text(total)).bottom));
      }
      expect(tester.takeException(), isNull);
      online = false;
      await controller.refreshState();
      await tester.pump();
      expect(controller.historyRevision, 0);
      expect(find.byKey(const ValueKey('proxy-download')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final wide in [true, false]) {
    testWidgets('connection count follows the active snapshot (wide=$wide)', (
      tester,
    ) async {
      await preferences.setBool('proxy.exitIp', false);
      await phone.save(preferences, [ProxyCard.status, ProxyCard.connections]);
      await show(tester, wide ? 1160 : 390, configured: true);
      online = true;
      activeConnections = 107;
      await controller.refreshState();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text(wide ? '连接统计  107' : '107'), findsOneWidget);
      expect(calls.contains('connections'), wide);
      if (wide) expect(find.text('test0.example:443'), findsOneWidget);
      activeConnections = 0;
      await controller.sample();
      await tester.pump();
      expect(find.text(wide ? '连接统计  0' : '0'), findsWidgets);
      expect(find.text('test0.example:443'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'start with no subscription opens an editor without requesting VPN permission',
    (tester) async {
      await show(tester, 390);
      await tester.tap(find.byType(StatusPower));
      await tester.pumpAndSettle();
      expect(find.text('HTTPS 订阅地址'), findsOneWidget);
      await tester.tap(find.text('本地配置'));
      await tester.pumpAndSettle();
      expect(find.text('选择配置文件'), findsOneWidget);
      expect(calls, isNot(contains('start')));
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'configured mode, group, latency and stop buttons are interactive',
    (tester) async {
      await show(tester, 390, configured: true);
      await tester.tap(find.text('Alpha').first);
      await tester.pumpAndSettle();
      expect(find.text('搜索节点'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('直连'));
      await tester.pumpAndSettle();
      expect(controller.profiles.mode, ProxyMode.direct);
      await tester.tap(find.text('规则').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('策略组'));
      await tester.tap(find.text('策略组'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'bet');
      await tester.pumpAndSettle();
      await tester.tap(find.text('批量测速'));
      await tester.pumpAndSettle();
      expect(find.text('33 ms'), findsOneWidget);
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(controller.current?.picks, {'Example': 'Beta'});
      await tester.ensureVisible(find.byType(StatusPower));
      await tester.tap(find.byType(StatusPower));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('等待授权'), findsOneWidget);
      expect(controller.connected.value, isFalse);
      await tester.tap(find.byType(StatusPower));
      await tester.pumpAndSettle();
      expect(find.text('未连接'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'profile details expose nodes and an independent management route',
    (tester) async {
      await show(tester, 390, configured: true);
      await tester.ensureVisible(find.text('示例配置'));
      await tester.tap(find.text('示例配置'));
      await tester.pumpAndSettle();
      expect(find.text('上次更新'), findsOneWidget);
      await tester.tap(find.text('节点 · 2'));
      await tester.pumpAndSettle();
      expect(find.text('Beta'), findsOneWidget);
      await tester.tap(find.text('管理配置'));
      await tester.pumpAndSettle();
      expect(find.text('添加配置'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(calls, isNot(contains('start')));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
