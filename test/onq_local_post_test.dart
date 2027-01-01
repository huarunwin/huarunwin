import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/onq/onq_github_client.dart';
import 'package:huarunwin/onq/onq_measurement_store.dart';
import 'package:huarunwin/onq/onq_models.dart';
import 'package:huarunwin/onq/onq_share_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'confirm a mock Issue from the desktop UI and read back its receipt',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await OnqGithubTokenStore().write('example-only');
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('onq-ui-'),
      ))!;
      addTearDown(() => root.delete(recursive: true));
      final store = (await tester.runAsync(() async {
        final store = await OnqMeasurementStore.open(root);
        await store.add(
          OnqMeasurementRound(
            id: 'mock',
            startedAt: DateTime.utc(2026, 12, 30),
            profileId: 1,
            profileLabel: '本机名称',
            subscriptionDomain: 'sub.example.com',
            testUrl: 'https://www.gstatic.com/generate_204',
            timeoutMs: 5000,
            unifiedDelay: true,
            trigger: 'manual',
            clientVersion: '1.0.1',
            nodes: const [
              OnqNodeResult(
                localKey: 'v2:local-a',
                originalName: '私人节点甲',
                protocol: 'trojan',
                status: OnqResultStatus.timeout,
              ),
              OnqNodeResult(
                localKey: 'v2:local-b',
                originalName: '香港 01 | IPLC | 1x',
                protocol: 'ss',
                status: OnqResultStatus.success,
                delayMs: 39,
              ),
            ],
          ),
        );
        return store;
      }))!;
      final requests = <RequestOptions>[];
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            final account = options.method == 'GET';
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: account ? 200 : 201,
                data: account
                    ? {'login': 'example'}
                    : {
                        'number': 123,
                        'html_url': 'https://github.com/huarunwin/open-network-quality/issues/123',
                      },
              ),
            );
          },
        ),
      );
      await tester.binding.setSurfaceSize(const Size(1180, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: OnqSharePage(
            store: store,
            github: OnqGithubClient(dio: dio),
            version: () async => '1.2.0',
          ),
        ),
      );
      Future<void> tap(String label) async {
        final target = find.text(label);
        if (target.evaluate().isEmpty) {
          await tester.dragUntilVisible(
            target,
            find.byType(ListView).first,
            const Offset(0, -300),
            maxIteration: 12,
          );
        }
        await tester.ensureVisible(target);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tester.pumpAndSettle();
      await tap('选择分享节点');
      await tester.pumpAndSettle();
      await tap('全选');
      await tap('预览公开内容（2 个节点）');
      await tap('最终 JSON');
      await tester.pumpAndSettle();
      final preview = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(preview, isNot(contains('私人节点甲')));
      expect(preview, isNot(contains('sub.example.com')));
      expect(preview, isNot(contains('local-')));
      final payload = jsonDecode(preview) as Map;
      expect(payload['measurements'].single.containsKey('network'), isFalse);
      expect(requests, isEmpty);
      await tap('确认并提交到 GitHub Issue');
      expect(find.textContaining('@example'), findsOneWidget);
      expect(requests.single.uri.path, '/user');
      await tap('确认提交');
      for (
        var attempt = 0;
        attempt < 60 && find.text('已提交到 GitHub').evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('已提交到 GitHub'), findsOneWidget);
      expect(requests, hasLength(2));
      final issued = requests.last;
      expect(issued.method, 'POST');
      expect(
        issued.uri.toString(),
        'https://api.github.com/repos/huarunwin/open-network-quality/issues',
      );
      expect(issued.data, {
        'title': '[Measurement] airport | 2026-12-30',
        'body': '```json\n$preview\n```',
      });
      final restored = (await tester.runAsync(
        () => OnqMeasurementStore.open(root),
      ))!;
      expect(restored.shareableRoundCount, 0);
      expect(restored.rounds.single.nodes.map(restored.issue), [123, 123]);
      await tap('关闭');
      expect(tester.takeException(), isNull);
    },
  );
}
