import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/proxy_layout.dart';
import 'package:huarunwin/ui/proxy_dashboard.dart';
import 'package:huarunwin/ui/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  const phone = ProxyLayout(android: true, grid: false);
  const grid = ProxyLayout(android: true, grid: true);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  test(
    'layout restores only usable cards and keeps the power control',
    () async {
      const desktop = ProxyLayout(android: false, grid: false);
      expect(phone.options, isNot(contains(ProxyCard.takeover)));
      expect(desktop.options, isNot(contains(ProxyCard.vpn)));
      expect(desktop.defaults, contains(ProxyCard.takeover));
      await preferences.setStringList(phone.preferenceKey, ['speed']);
      expect(phone.read(preferences), phone.defaults);
      await preferences.setStringList(phone.preferenceKey, [
        'speed',
        'speed',
        'unknown',
        'status',
        'takeover',
        'vpn',
      ]);
      expect(phone.read(preferences), [
        ProxyCard.speed,
        ProxyCard.status,
        ProxyCard.vpn,
      ]);
      await preferences.setStringList(grid.preferenceKey, [
        'unknown',
        'traffic',
        'traffic',
        'status',
      ]);
      expect(grid.read(preferences), [
        ProxyCard.traffic,
        ProxyCard.address,
        ProxyCard.profiles,
        ProxyCard.services,
      ]);
    },
  );

  test('two-column layout pairs smaller cards across full rows', () {
    expect(
      proxyFlowRows([
        ProxyCard.profiles,
        ProxyCard.status,
        ProxyCard.speed,
        ProxyCard.groups,
        ProxyCard.address,
        ProxyCard.mode,
        ProxyCard.vpn,
      ]),
      [
        [ProxyCard.profiles, ProxyCard.groups],
        [ProxyCard.status],
        [ProxyCard.speed],
        [ProxyCard.address],
        [ProxyCard.mode],
        [ProxyCard.vpn],
      ],
    );
  });

  Future<void> show(
    WidgetTester tester,
    double width, {
    double scale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light, width: width),
        home: Scaffold(
          body: ProxyDashboardView(
            preferences: preferences,
            cardBuilder: previewProxyCard,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> animate(WidgetTester tester) async {
    // The editing animation intentionally repeats until the user exits.
    await tester.pump();
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> edit(WidgetTester tester) async {
    await tester.tap(find.byTooltip('编辑仪表盘'));
    await animate(tester);
  }

  Future<void> move(
    WidgetTester tester,
    ProxyCard source,
    ProxyCard destination,
  ) async {
    final from = find.byKey(ValueKey(source));
    final to = find.byKey(ValueKey(destination));
    final gesture = await tester.startGesture(tester.getCenter(from));
    await tester.pump(const Duration(milliseconds: 180));
    await gesture.moveTo(tester.getCenter(to));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await animate(tester);
  }

  testWidgets('Android card edits are staged and persist only on completion', (
    tester,
  ) async {
    await show(tester, 390);
    expect(find.text('布局预览，尚未接入代理服务'), findsOneWidget);
    expect(phone.read(preferences).map((card) => card.label), [
      '状态',
      '网络速度',
      '出站模式',
      '配置',
      '策略组',
    ]);
    expect(find.text('VPN'), findsNothing);
    await edit(tester);
    expect(find.byTooltip('移除状态'), findsNothing);
    await tester.tap(find.byTooltip('移除网络速度'));
    await animate(tester);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(preferences.containsKey(phone.preferenceKey), isFalse);
    await edit(tester);
    await tester.tap(find.byTooltip('移除网络速度'));
    await animate(tester);
    await tester.ensureVisible(find.text('VPN'));
    await animate(tester);
    await tester.tap(find.text('VPN'));
    await animate(tester);
    await move(tester, ProxyCard.vpn, ProxyCard.mode);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await preferences.reload();
    expect(phone.read(preferences).map((card) => card.label), [
      '状态',
      'VPN',
      '出站模式',
      '配置',
      '策略组',
    ]);
    expect(find.text('网络速度'), findsNothing);
    expect(find.text('VPN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('four slots and flow stay separate across content widths', (
    tester,
  ) async {
    await show(tester, 860);
    expect(find.text('内网 IP'), findsOneWidget);
    await edit(tester);
    await tester.tap(find.byTooltip('替换内网 IP'));
    await animate(tester);
    await tester.tap(find.byKey(const ValueKey('replace-traffic')));
    await animate(tester);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('内网 IP'), findsNothing);
    expect(find.text('流量统计'), findsOneWidget);
    expect(grid.read(preferences).first, ProxyCard.traffic);
    tester.view.physicalSize = const Size(859, 844);
    await tester.pumpAndSettle();
    expect(find.text('流量统计'), findsNothing);
    final status = find.byKey(const ValueKey(ProxyCard.status));
    final speed = find.byKey(const ValueKey(ProxyCard.speed));
    final profiles = find.byKey(const ValueKey(ProxyCard.profiles));
    final groups = find.byKey(const ValueKey(ProxyCard.groups));
    expect(tester.getTopLeft(status).dy, lessThan(tester.getTopLeft(speed).dy));
    expect(tester.getSize(status).height, greaterThanOrEqualTo(208));
    expect(tester.getSize(speed).width, tester.getSize(status).width);
    expect(tester.getTopLeft(profiles).dy, tester.getTopLeft(groups).dy);
    expect(
      tester.getTopRight(profiles).dx,
      lessThan(tester.getTopLeft(groups).dx),
    );
    tester.view.physicalSize = const Size(639, 844);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(speed).dy,
      greaterThan(tester.getBottomLeft(status).dy),
    );
    tester.view.physicalSize = const Size(1000, 844);
    await tester.pumpAndSettle();
    expect(find.text('流量统计'), findsOneWidget);
    expect(preferences.containsKey(phone.preferenceKey), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging slots keeps the draft per layout across a resize', (
    tester,
  ) async {
    await show(tester, 1160);
    await edit(tester);
    await move(tester, ProxyCard.services, ProxyCard.address);
    expect(grid.read(preferences), grid.defaults);
    tester.view.physicalSize = const Size(700, 844);
    await animate(tester);
    await tester.tap(find.byTooltip('移除网络速度'));
    await animate(tester);
    tester.view.physicalSize = const Size(1160, 844);
    await animate(tester);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(grid.read(preferences), [
      ProxyCard.services,
      ProxyCard.address,
      ProxyCard.profiles,
      ProxyCard.memory,
    ]);
    expect(phone.read(preferences), isNot(contains(ProxyCard.speed)));
    await edit(tester);
    await tester.tap(find.byTooltip('恢复默认布局'));
    await animate(tester);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(grid.read(preferences), grid.defaults);
    expect(phone.read(preferences), isNot(contains(ProxyCard.speed)));
    expect(tester.takeException(), isNull);
  });

  testWidgets('back discards unconfirmed changes with reduced motion', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await show(tester, 390);
    await edit(tester);
    await tester.tap(find.byTooltip('移除网络速度'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(ProxyCard.speed)), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(ProxyCard.speed)), findsOneWidget);
    expect(preferences.containsKey(phone.preferenceKey), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact preview supports enlarged text', (tester) async {
    await show(tester, 320, scale: 2);
    await edit(tester);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
