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
      selected: {later.nodes.first},
      includeDomain: false,
    );
    expect(filtered.payload['measurements'], hasLength(1));
    expect(filtered.issueBody, isNot(contains('日本 02')));
    expect(filtered.issueBody, isNot(contains('sub.example.com')));
    expect(filtered.issueBody, contains('cloudflare-204'));
    expect(
      () => OnqSubmissionBuilder.fromRounds([later], selected: {}),
      throwsArgumentError,
    );
    final payload = OnqSubmissionBuilder.fromRounds([later, earlier]).payload;
    final measurements = payload['measurements'] as List<Object?>;
    expect((measurements.first as Map)['time'], '2027-01-01T00:00:00Z');
    expect((measurements.first as Map)['network'], {
      'country': 'CN',
      'isp': 'unknown',
      'access': 'unknown',
    });
  });
}
