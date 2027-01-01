import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/compute.dart' show delayTestKey;
import 'package:fl_clash/enum/enum.dart' show GroupType;
import 'package:fl_clash/models/models.dart' show Delay, Group, Profile, Proxy;
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/database.dart' show profilesProvider;
import 'package:fl_clash/providers/state.dart' show currentProfileProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/onq/onq_github_client.dart';
import 'package:huarunwin/onq/onq_history.dart';
import 'package:huarunwin/onq/onq_measurement_store.dart';
import 'package:huarunwin/onq/onq_models.dart';
import 'package:huarunwin/onq/onq_probe_adapter.dart';
import 'package:huarunwin/onq/onq_submission.dart';
import 'package:shared_preferences/shared_preferences.dart';

const url = 'https://www.gstatic.com/generate_204';
final now = DateTime.utc(2026, 12, 31, 10);
OnqMeasurementRound sample(
  int minutes, {
  String version = '0.11.0',
  int profile = 1,
}) => OnqMeasurementRound(
  id: 'round-$minutes',
  startedAt: now.subtract(Duration(minutes: minutes)),
  profileId: profile,
  profileLabel: 'local',
  subscriptionDomain: 'sub.example.com',
  clientVersion: version,
  testUrl: url,
  timeoutMs: 5000,
  unifiedDelay: true,
  trigger: 'manual',
  nodes: [
    OnqNodeResult(
      localKey: 'private',
      originalName: '私人节点甲',
      protocol: 'trojan',
      status: OnqResultStatus.timeout,
    ),
    OnqNodeResult(
      localKey: 'other',
      originalName: '香港 01 | IPLC | 1x',
      protocol: 'vless',
      status: OnqResultStatus.success,
      delayMs: 39,
    ),
  ],
);

List<OnqBatch> batches(
  List<OnqMeasurementRound> rounds, {
  int limit = 60000,
  Set<OnqNodeResult>? selected,
}) => OnqSubmissionBuilder.batches(
  rounds,
  platform: 'macos',
  uploaderVersion: '1.2.0',
  selected: selected ?? rounds.expand((r) => r.nodes).toSet(),
  includeDomain: false,
  maxBytes: limit,
);
OnqGithubClient mockClient(
  void Function(RequestOptions, RequestInterceptorHandler) handler,
) {
  final dio = Dio();
  dio.interceptors.add(InterceptorsWrapper(onRequest: handler));
  return OnqGithubClient(dio: dio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late OnqMeasurementStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('onq-local-');
    store = await OnqMeasurementStore.open(root);
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('real FlClash providers capture only started probes, split targets and detach', () async {
    final profile = Profile(
      id: 1,
      url: 'https://sub.example.com/path?token=private',
      autoUpdateDuration: Duration.zero,
      lastUpdateDate: now,
    );
    final c = ProviderContainer(
      overrides: [
        profilesProvider.overrideWithBuild((_, _) => [profile]),
        currentProfileProvider.overrideWithValue(profile),
        groupsProvider.overrideWithBuild(
          (_, _) => [
            const Group(
              name: 'test',
              type: GroupType.Selector,
              all: [
                Proxy(name: '香港 01', type: 'VLESS'),
                Proxy(name: '私人节点甲', type: 'Trojan'),
                Proxy(name: '未启动', type: 'SS'),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(c.dispose);
    final adapter = OnqProbeAdapter(store: store, version: () async => '0.12.0')
      ..attach(c);
    addTearDown(adapter.detach);
    final queue = c.read(pendingDelayTestsProvider.notifier);
    final delays = c.read(delayDataSourceProvider.notifier);
    const other = 'http://example.com/probe';
    final a = delayTestKey(url, '香港 01');
    final b = delayTestKey(other, '私人节点甲');
    final skipped = delayTestKey(url, '未启动');
    delays.setDelay(const Delay(name: '未启动', url: url, value: 999));
    queue.queue([a, skipped]);
    queue.start(a);
    queue.queue([b]);
    queue.start(b);
    delays.setDelay(const Delay(name: '香港 01', url: url, value: 39));
    queue.finish(a);
    delays.setDelay(const Delay(name: '私人节点甲', url: other, value: -1));
    queue.finish(b);
    final done = Completer<void>();
    store.addListener(() {
      if (store.missingRound && !done.isCompleted) {
        done.completeError(StateError('round missing'));
      }
      if (store.rounds.length == 2 && !done.isCompleted) done.complete();
    });
    queue.finish(skipped);
    await done.future.timeout(const Duration(seconds: 4));
    expect(
      store.rounds.map((r) => r.nodes.single.status),
      unorderedEquals([OnqResultStatus.success, OnqResultStatus.timeout]),
    );
    final result = batches(store.rounds).single.submission;
    expect(result.prettyJson, contains('"method": "http"'));
    expect(result.prettyJson, isNot(contains('未启动')));
    expect(result.prettyJson, isNot(contains('private')));
    expect(result.prettyJson, contains('0.12.0'));
    expect(store.rounds.first.subscriptionDomain, 'sub.example.com');

    // Repeated values do not notify Riverpod. Never turn a stale cache
    // entry into another successful observation.
    final repeated = Completer<void>();
    store.addListener(() {
      if (store.rounds.length == 3 && !repeated.isCompleted) {
        repeated.complete();
      }
    });
    queue.queue([a]);
    queue.start(a);
    delays.setDelay(const Delay(name: '香港 01', url: url, value: 39));
    queue.finish(a);
    await repeated.future.timeout(const Duration(seconds: 4));
    final uncertain = store.rounds.first.nodes.single;
    expect(uncertain.status, OnqResultStatus.unknown);
    expect(uncertain.delayMs, isNull);
    adapter.detach();
    expect(adapter.attached, isFalse);
  });
  test('time presets are start inclusive, end exclusive, scoped to the subscription', () {
    final history = [
      sample(1),
      sample(5, profile: 2),
      sample(60),
      sample(61),
      sample(1440),
      sample(1441),
    ];
    expect(OnqRange.latest.select(history, now), {'round-1'});
    expect(OnqRange.hour.select(history, now), {'round-1', 'round-60'});
    expect(OnqRange.day.select(history, now), hasLength(4));
    expect(OnqRange.week.select(history, now), hasLength(5));
    expect(
      OnqRange.custom.select(
        history,
        now,
        start: history[3].startedAt,
        end: history[2].startedAt,
      ),
      {'round-61'},
    );
  });

  test('splits at round and version boundaries without truncating results', () {
    final rows = [sample(1), sample(2), sample(3, version: '0.12.0')];
    final singleBytes = utf8
        .encode(batches([rows.first]).single.submission.issueBody)
        .length;
    expect(batches(rows), hasLength(2));
    final split = batches(rows, limit: singleBytes);
    expect(split, hasLength(3));
    expect(split.expand((b) => b.results), hasLength(6));
    expect(() => batches(rows, limit: singleBytes - 1), throwsFormatException);
  });

  test('posts the exact preview once and persists only the selected receipts', () async {
    final r = sample(1);
    await store.add(r);
    final batch = batches([r], selected: {r.nodes.first}).single;
    var calls = 0;
    final client = mockClient((options, handler) {
      calls++;
      expect(options.data, {
        'title': batch.submission.issueTitle,
        'body': batch.submission.issueBody,
      });
      expect(batch.submission.issueBody, isNot(contains('香港')));
      handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 201,
          data: {
            'number': 123,
            'html_url':
                'https://github.com/huarunwin/open-network-quality/issues/123',
          },
        ),
      );
    });
    final receipt = await store.publish(batch, client, 'example');
    expect(receipt.number, 123);
    await expectLater(
      store.publish(batch, client, 'example'),
      throwsA(isA<OnqGithubError>()),
    );
    expect(calls, 1);
    final restored = await OnqMeasurementStore.open(root);
    final nodes = restored.rounds.single.nodes;
    expect(restored.issue(nodes.first), 123);
    expect(restored.available(nodes.last), isTrue);
    expect(
      await File('${root.path}/measurements.json').readAsString(),
      isNot(contains('Bearer')),
    );
  });
  test('a second confirmation cannot race a pending request', () async {
    final round = sample(1);
    await store.add(round);
    final batch = batches([round]).single;
    final started = Completer<void>();
    final finish = Completer<void>();
    var requests = 0;
    final client = mockClient((options, handler) {
      requests++;
      started.complete();
      finish.future.then((_) {
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 201,
            data: {
              'number': 456,
              'html_url': 'https://github.com/huarunwin/open-network-quality/issues/456',
            },
          ),
        );
      });
    });
    final first = store.publish(batch, client, 'example');
    await started.future.timeout(const Duration(seconds: 4));
    try {
      expect(store.shareableRoundCount, 0);
      final disk = await OnqMeasurementStore.open(root);
      expect(disk.rounds.single.nodes.every(disk.unresolved), isTrue);
      await expectLater(
        store.publish(batch, client, 'example', allowRepeat: true),
        throwsA(isA<OnqGithubError>()),
      );
      await expectLater(store.remove(round.id), throwsStateError);
      expect(requests, 1);
    } finally {
      finish.complete();
    }
    expect((await first).number, 456);
    expect(round.nodes.map(store.issue), [456, 456]);
  });

  test('failed local save prevents any outgoing Issue request', () async {
    final round = sample(1);
    await store.add(round);
    await Directory('${root.path}/measurements.json.tmp').create();
    await expectLater(
      store.publish(
        batches([round]).single,
        mockClient((_, _) => fail('unexpected request')),
        'example',
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(store.shareableRoundCount, 1);
    expect((await OnqMeasurementStore.open(root)).shareableRoundCount, 1);
  });

  test('unknown writes stay blocked on restart, including explicit repeats, until verified', () async {
    final r = sample(1);
    await store.add(r);
    final batch = batches([r]).single;
    var calls = 0;
    final client = mockClient((options, handler) {
      calls++;
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      );
    });
    await expectLater(
      store.publish(batch, client, 'example'),
      throwsA(isA<OnqGithubSubmissionUnknown>()),
    );
    final restored = await OnqMeasurementStore.open(root);
    final next = batches(restored.rounds).single;
    await expectLater(
      restored.publish(next, client, 'example', allowRepeat: true),
      throwsA(isA<OnqGithubError>()),
    );
    expect(calls, 1);
    expect(restored.shareableRoundCount, 0);
    await restored.resolve(next.results, null);
    expect(restored.shareableRoundCount, 1);
  });
  test(
    'definite refusal releases only the failed records and never retries',
    () async {
      final r = sample(1);
      await store.add(r);
      final batch = batches([r]).single;
      final client = mockClient((options, handler) {
        handler.reject(
          DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: 422),
          ),
        );
      });
      await expectLater(
        store.publish(batch, client, 'example'),
        throwsA(isA<OnqGithubError>()),
      );
      expect((await OnqMeasurementStore.open(root)).shareableRoundCount, 1);
    },
  );
  test(
    'network correction is scoped to one round and invalidates an old preview',
    () async {
      final r = sample(1);
      await store.add(r);
      await store.add(sample(2));
      final original = batches([r]).single;
      await store.correctNetwork(r, {
        'country': 'CN',
        'isp': '联通',
        'city': '北京',
        'access': 'fixed',
      });
      final restored = await OnqMeasurementStore.open(root);
      expect(restored.rounds.map((r) => r.isp), ['联通', 'unknown']);
      await expectLater(
        store.publish(
          original,
          mockClient((_, _) => fail('stale preview')),
          'example',
        ),
        throwsA(isA<OnqGithubError>()),
      );
    },
  );
}
