import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/onq/onq_measurement_store.dart';
import 'package:huarunwin/onq/onq_models.dart';
import 'package:huarunwin/onq/onq_redactor.dart';
import 'package:huarunwin/onq/onq_submission.dart';

void main() {
  test('redacts unsafe node names and keeps conservative safe names', () {
    expect(OnqRedactor.nodeName('香港 01 | IPLC | 1x').name, '香港 01 | IPLC | 1x');
    expect(OnqRedactor.nodeName('私人节点 token=abc').redacted, isTrue);
    for (final name in [
      '私人节点甲',
      '香港 02 客户专用',
      'personal.example.org',
      'HK 123456789',
      '香港 138-1234-1234',
    ]) {
      expect(OnqRedactor.nodeName(name).redacted, isTrue);
    }
    expect(OnqRedactor.nodeName('1.2.3.4:443').name, OnqRedactor.redactedName);
  });

  test('keeps only safe subscription hostnames', () {
    expect(
      OnqRedactor.hostname('https://Sub.Example.com:8443/path?token=x'),
      'sub.example.com',
    );
    expect(OnqRedactor.hostname('https://1.2.3.4/path'), isNull);
    for (final url in [
      'https://token-42.example.org',
      'https://proxy.local',
      'file://sub.example.org/test',
      'https://user458.example.org',
    ]) {
      expect(OnqRedactor.hostname(url), isNull);
    }
    expect(OnqRedactor.hostname('/local/profile.yaml'), isNull);
  });

  test('rounds survive local persistence without public node ids', () async {
    final root = await Directory.systemTemp.createTemp('onq-test-');
    addTearDown(() => root.delete(recursive: true));
    final store = await OnqMeasurementStore.open(root);
    await store.add(
      OnqMeasurementRound(
        id: 'round-1',
        startedAt: DateTime.utc(2027, 1, 1),
        profileId: 1,
        profileLabel: '测试订阅',
        subscriptionDomain: 'sub.example.com',
        testUrl: 'https://cp.cloudflare.com/generate_204',
        timeoutMs: 5000,
        unifiedDelay: true,
        trigger: 'manual',
        nodes: const [
          OnqNodeResult(
            localKey: 'local-only',
            originalName: '香港 01 | IPLC | 1x',
            protocol: 'vless',
            status: OnqResultStatus.success,
            delayMs: 42,
          ),
        ],
      ),
    );
    final restored = await OnqMeasurementStore.open(root);
    expect(restored.rounds, hasLength(1));
    expect(restored.rounds.single.nodes.single.localKey, 'local-only');
  });

  test('public submission omits null network fields and sorts rounds', () {
    final later = OnqMeasurementRound(
      id: 'later',
      startedAt: DateTime.utc(2027, 1, 1, 1),
      profileId: 1,
      profileLabel: '测试订阅',
      subscriptionDomain: 'sub.example.com',
      testUrl: 'https://cp.cloudflare.com/generate_204',
      timeoutMs: 5000,
      unifiedDelay: true,
      trigger: 'manual',
      nodes: const [
        OnqNodeResult(
          localKey: 'node',
          originalName: '香港 01 | IPLC | 1x',
          protocol: 'vless',
          status: OnqResultStatus.success,
          delayMs: 42,
        ),
      ],
    );
    final earlier = OnqMeasurementRound(
      id: 'earlier',
      startedAt: DateTime.utc(2027, 1, 1),
      profileId: 1,
      profileLabel: '测试订阅',
      subscriptionDomain: 'sub.example.com',
      testUrl: 'https://cp.cloudflare.com/generate_204',
      timeoutMs: 5000,
      unifiedDelay: true,
      trigger: 'manual',
      nodes: later.nodes,
    );
    final excluded = OnqMeasurementRound.fromJson({
      ...earlier.toJson(),
      'nodes': [earlier.nodes.first.copyWith(originalName: '日本 02').toJson()],
    });
    final filtered = OnqSubmissionBuilder.fromRounds(
      [later, excluded],
      uploaderVersion: '1.2.0',
      selected: {later.nodes.first},
      includeDomain: false,
    );
    expect(filtered.payload['measurements'], hasLength(1));
    expect(filtered.issueBody, isNot(contains('日本 02')));
    expect(filtered.issueBody, isNot(contains('sub.example.com')));
    expect(filtered.issueBody, contains('cloudflare-204'));
    expect(
      () => OnqSubmissionBuilder.fromRounds(
        [later],
        selected: {},
        uploaderVersion: '1.2.0',
      ),
      throwsArgumentError,
    );
    final payload = OnqSubmissionBuilder.fromRounds([
      later,
      earlier,
    ], uploaderVersion: '1.2.0').payload;
    final measurements = payload['measurements'] as List<Object?>;
    expect((measurements.first as Map)['time'], '2027-01-01T00:00:00Z');
    expect((measurements.first as Map).containsKey('network'), isFalse);
    expect(payload['version'], '1.1');
    expect(payload['core'], {'name': 'concord'});
    expect(payload['uploader'], {'name': 'huarunwin', 'version': '1.2.0'});
    expect((payload['client'] as Map).containsKey('version'), isFalse);
    expect(payload['source'], {'format': 'onq-native', 'collection': 'native'});
  });

  test('independent observations use the selected timestamps and no inferred settings', () {
    final raw = <String, Object?>{
      'id': 'local',
      'origin': 'mihomoHistory',
      'started_at': '2027-01-03T01:00:00Z',
      'country': 'CN',
      'nodes': [
        {
          'original_name': '私人备注',
          'status': 'unknown',
          'observed_at': '2027-01-02T00:00:00Z',
        },
        {
          'original_name': '香港 01',
          'status': 'success',
          'delay_ms': 52,
          'observed_at': '2027-01-01T23:00:00Z',
        },
      ],
    };
    final round = OnqMeasurementRound.fromJson(raw);
    final post = OnqSubmissionBuilder.fromRounds([
      round,
    ], uploaderVersion: '1.2.0');
    expect(post.issueTitle, '[Measurement] airport | 2027-01-01');
    expect(post.payload.containsKey('client'), isFalse);
    expect(post.payload['core'], {'name': 'mihomo'});
    expect(post.payload['source'], {
      'format': 'mihomo-api',
      'collection': 'history',
    });
    final group = (post.payload['measurements'] as List).single as Map;
    expect(group['grouping'], 'independent');
    for (final field in ['time', 'network', 'timeout_ms', 'unified_delay']) {
      expect(group.containsKey(field), isFalse);
    }
    final last = (group['nodes'] as List).last as Map;
    expect(last['name_redacted'], isTrue);
    expect(last['node_name'], '脱敏节点');
    expect(last['delay_ms'], isNull);
    expect(last['status'], 'unknown');
    expect(
      OnqSubmissionBuilder.fromRounds(
        [round],
        selected: {round.nodes.first},
        uploaderVersion: '1.2.0',
      ).issueTitle,
      '[Measurement] airport | 2027-01-02',
    );
    final missing = OnqMeasurementRound.fromJson({
      ...raw,
      'nodes': [
        {'status': 'failed'},
      ],
    });
    expect(
      () =>
          OnqSubmissionBuilder.fromRounds([missing], uploaderVersion: '1.2.0'),
      throwsFormatException,
    );
  });

  test('legacy defaults remain private until the network is confirmed', () {
    final row = <String, Object?>{
      'id': 'r',
      'started_at': '2027-01-01T00:00:00Z',
      'country': 'CN',
      'client_version': '1.0.0',
      'connection': 'wifi',
      'asn': 64496,
      'nodes': [
        {
          'original_name': '香港 02',
          'status': 'failed',
          'failure_reason': 'dns_error',
          'observed_at': '2027-01-01T00:00:06Z',
        },
      ],
    };
    OnqSubmission build() => OnqSubmissionBuilder.fromRounds([
      OnqMeasurementRound.fromJson(row),
    ], uploaderVersion: '1.2.0');
    expect(build().prettyJson, isNot(contains('"network"')));
    row['network_confirmed'] = true;
    final body = build().payload;
    expect((body['client'] as Map)['version'], '1.0.0');
    expect((body['uploader'] as Map)['version'], '1.2.0');
    final group = (body['measurements'] as List).single as Map;
    expect(group['network'], containsPair('source', 'user_confirmed'));
    expect(group['network'], containsPair('asn', 64496));
    expect(group['network'], containsPair('connection', 'wifi'));
    expect(
      (group['nodes'] as List).single,
      containsPair('failure_reason', 'dns_error'),
    );
    row['asn'] = 0;
    expect(build, throwsFormatException);
  });
}
