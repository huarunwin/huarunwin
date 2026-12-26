import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/models.dart';
import 'package:huarunwin/data/repository.dart';
import 'package:huarunwin/services/app_controller.dart';
import 'package:huarunwin/services/downloads.dart';
import 'package:huarunwin/services/installed_apps.dart';
import 'package:huarunwin/ui/app_library_page.dart';
import 'package:huarunwin/ui/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const app = CatalogApp(
  id: 'example',
  name: 'Example',
  url: 'https://huarun.win/apps/example',
  platforms: ['Windows'],
);
const other = CatalogApp(
  id: 'other',
  name: 'Other',
  url: 'https://huarun.win/apps/other',
  platforms: ['Windows'],
);

class _Repository extends CatalogRepository {
  _Repository() : super(Directory.systemTemp);
  final requests = <String>[];
  bool fail = false;

  @override
  Future<CatalogSnapshot> catalog({bool refresh = false, String? core}) async =>
      CatalogSnapshot([app, other], DateTime(2026));

  @override
  Future<DetailSnapshot> detail(CatalogApp app, {bool refresh = false}) async {
    requests.add(app.key);
    if (fail) throw const FormatException('offline');
    return DetailSnapshot(
      AppDetails(app: app, platformVersions: {'Windows': '0.9.5'}),
      DateTime(2026),
    );
  }
}

class _Installer extends NativeInstaller {
  final registrations = <InstalledApplication>[];
  bool fail = false;
  @override
  Future<List<InstalledApplication>> installedApplications() async {
    if (fail) throw StateError('system lookup failed');
    return registrations;
  }
}

class _Downloads extends DownloadManager {
  _Downloads(_Installer installer)
    : super(Directory.systemTemp, installer: installer);
  @override
  Future<void> refresh() async {}
}

class _Zip extends Fake implements File {
  @override
  Future<bool> exists() async => true;
}

final class _Files extends IOOverrides {
  @override
  File createFile(String path) =>
      path == '/fixture/portable.zip' ? _Zip() : super.createFile(path);
}

void main() {
  testWidgets(
    'check the selected public version, then recognize a registered install independently of ZIP handoff',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = _Repository();
      final installer = _Installer();
      final controller = AppController(
        repo,
        await SharedPreferences.getInstance(),
      )..snapshot = await repo.catalog();
      final manager = _Downloads(installer);
      final task = DownloadTask(
        id: 'zip',
        appName: app.name,
        appKey: app.key,
        url: '',
        filePath: '/fixture/portable.zip',
        platform: 'Windows',
        kind: 'zip',
        state: DownloadState.handedOff,
        version: '0.9.5',
        createdAt: DateTime(2026),
      );
      manager.tasks.add(task);
      addTearDown(() {
        controller.dispose();
        repo.client.close(force: true);
        manager.client.close(force: true);
        manager.macResolver.client.close(force: true);
        manager.dispose();
      });
      tester.view.physicalSize = const Size(1240, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await IOOverrides.runWithIOOverrides(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(Brightness.light),
            home: Scaffold(
              body: AppLibraryPage(controller: controller, manager: manager),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Example'));
        await tester.pumpAndSettle();
        expect(repo.requests, isEmpty);
        expect(find.text('未识别到本机安装的应用'), findsOneWidget);
        expect(find.text('尚未检查公开版本'), findsOneWidget);
        Future<void> check() async {
          await tester.tap(find.text('检查更新'));
          await tester.pumpAndSettle();
        }

        repo.fail = true;
        await check();
        expect(find.text('更新检查失败，请重试。'), findsOneWidget);
        repo.fail = false;
        await check();
        expect(find.text('公开版本：0.9.5'), findsOneWidget);
        expect(find.text('缺少本机版本，无法比较更新。'), findsOneWidget);
        expect(find.text('可更新至 0.9.5'), findsNothing);
        repo.fail = true;
        await check();
        expect(find.text('上次读取的公开版本：0.9.5'), findsOneWidget);
        repo.fail = false;
        installer.fail = true;
        await check();
        expect(find.text('应用状态未能检查，已保留上次结果，请重试。'), findsOneWidget);
        expect(find.text('公开版本：0.9.5'), findsOneWidget);
        installer.fail = false;
        installer.registrations.add(
          const InstalledApplication(
            names: ['Example 版本 0.9.1+123'],
            version: '0.9.1+123',
            uninstallId: 'HKCU/64/fixture',
          ),
        );
        await check();
        expect(repo.requests, List.filled(5, app.key));
        expect(find.text('本机版本：0.9.1+123'), findsOneWidget);
        expect(find.text('可更新至 0.9.5'), findsOneWidget);
        expect(task.state, DownloadState.handedOff);
        await tester.pumpWidget(const SizedBox());
      }, _Files());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
