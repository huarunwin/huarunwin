import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/onq/onq_github_client.dart';
import 'package:huarunwin/onq/onq_measurement_store.dart';
import 'package:huarunwin/onq/onq_models.dart';
import 'package:huarunwin/onq/onq_share_page.dart';

OnqGithubClient github(Response<dynamic> Function(RequestOptions) respond) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        handler.resolve(respond(options));
      },
    ),
  );
  return OnqGithubClient(dio: dio);
}

class _UnavailableStorage implements FlutterSecureStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw PlatformException(code: 'unavailable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'missing keychain keeps credentials out of persistent storage',
    () async {
      final store = OnqGithubTokenStore(_UnavailableStorage());
      expect(await store.read(), isNull);
      await store.write('example-only');
      expect(await store.read(), isNull);
      await store.clear();
    },
  );

  test(
    'device flow opens GitHub with only the standard verification URI',
    () async {
      final requests = <String>[];
      final client = github((options) {
        requests.add(options.uri.path);
        expect(options.uri.host, 'github.com');
        if (requests.length == 1) {
          return Response<Map<String, dynamic>>(
            requestOptions: options,
            data: {
              'device_code': 'example-device',
              'user_code': 'EXAMPLE',
              'verification_uri': 'https://github.com/login/device',
              'interval': 0,
            },
          );
        }
        expect(options.data['repository_id'], '1518335985');
        expect(options.data['device_code'], 'example-device');
        return Response<Map<String, dynamic>>(
          requestOptions: options,
          data: {'access_token': 'example-only'},
        );
      });
      final result = await client.ensureToken(
        onAuthorizationRequired: (auth) async {
          expect(
            auth.verificationUri.toString(),
            'https://github.com/login/device',
          );
        },
      );
      expect(result, 'example-only');
      expect(requests, ['/login/device/code', '/login/oauth/access_token']);
      expect(await OnqGithubTokenStore().read(), result);
    },
  );

  test('cancelled authorization never polls or publishes', () async {
    var calls = 0;
    final client = github((options) {
      calls++;
      return Response<Map<String, dynamic>>(
        requestOptions: options,
        data: {
          'device_code': 'example-device',
          'user_code': 'EXAMPLE',
          'verification_uri': 'https://github.com/login/device',
        },
      );
    });
    await expectLater(
      client.ensureToken(
        onAuthorizationRequired: (_) async {
          throw const OnqGithubError('取消');
        },
      ),
      throwsA(isA<OnqGithubError>()),
    );
    expect(calls, 1);
    expect(await OnqGithubTokenStore().read(), isNull);
  });

  test('accepts only a 201 receipt from ONQ, never retries uncertain writes', () async {
    for (final code in [201, 200, 202]) {
      var calls = 0;
      final client = github((options) {
        calls++;
        expect(
          options.uri.toString(),
          'https://api.github.com/repos/huarunwin/open-network-quality/issues',
        );
        expect(options.data, {'title': 'test', 'body': 'example'});
        return Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: code == 202 ? 201 : code,
          data: {
            'number': 42,
            'html_url': code == 202
                ? 'https://example.org'
                : 'https://github.com/huarunwin/open-network-quality/issues/42',
          },
        );
      });
      final request = client.createIssue(
        title: 'test',
        body: 'example',
        token: 'example-only',
      );
      if (code == 201) {
        expect((await request).number, 42);
      } else {
        await expectLater(request, throwsA(isA<OnqGithubSubmissionUnknown>()));
      }
      expect(calls, 1);
    }
  });

  testWidgets(
    'share route previews the redacted payload and allows cancelling',
    (tester) async {
      final store = await tester.runAsync(() async {
        final root = await Directory.systemTemp.createTemp('onq-ui-');
        addTearDown(() => root.delete(recursive: true));
        final store = await OnqMeasurementStore.open(root);
        await store.add(
          OnqMeasurementRound(
            id: 'r1',
            startedAt: DateTime.utc(2026, 12, 30),
            profileId: 1,
            profileLabel: '示例',
            subscriptionDomain: 'sub.example.org',
            testUrl: 'https://www.gstatic.com/generate_204',
            timeoutMs: 5000,
            unifiedDelay: true,
            trigger: 'manual',
            nodes: const [
              OnqNodeResult(
                localKey: 'v2:private-key',
                originalName: '私人节点甲',
                protocol: 'trojan',
                status: OnqResultStatus.timeout,
              ),
            ],
          ),
        );
        return store;
      });
      SharedPreferences.setMockInitialValues({});
      await OnqGithubTokenStore().write('example-only');
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var accountChecks = 0;
      final client = github((options) {
        expect(options.method, 'GET');
        expect(options.uri.toString(), 'https://api.github.com/user');
        accountChecks++;
        return Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {'login': 'example'},
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: OnqSharePage(
            store: store!,
            github: client,
            version: () async => '1.2.0',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Checkbox>(find.byType(Checkbox).first).value,
        isTrue,
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        if (find.text(label).evaluate().isEmpty) {
          await tester.dragUntilVisible(
            find.text(label),
            find.byType(ListView).first,
            const Offset(0, -300),
            maxIteration: 10,
          );
        }
        await tester.ensureVisible(find.text(label));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tap('选择分享节点');
      await tester.pumpAndSettle();
      await tap('全选');
      await tap('记住此订阅的节点选择');
      await tap('预览公开内容（1 个节点）');
      await tap('最终 JSON');
      final json = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(json, contains('脱敏节点'));
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getStringList('onq.selection.1'), ['v2:private-key']);
      expect(json, contains('google-204'));
      expect(json, isNot(contains('sub.example.org')));
      expect(json, isNot(contains('私人节点甲')));
      expect(json, isNot(contains('private-key')));
      await tap('确认并提交到 GitHub Issue');
      expect(find.text('确认公开分享？'), findsOneWidget);
      expect(find.textContaining('@example'), findsOneWidget);
      expect(accountChecks, 1);
      await tap('返回检查');
      expect(find.text('确认公开分享？'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
