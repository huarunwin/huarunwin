import 'dart:async';
import 'dart:io';

import 'package:fl_clash/common/compute.dart' show delayTestKey;
import 'package:fl_clash/core/api/dto.dart'
    show CoreEventDto, DelayEvent, DelayResult;
import 'package:fl_clash/core/service_probe.dart';
import 'package:fl_clash/enum/enum.dart' show CoreStatus, GroupType;
import 'package:fl_clash/models/models.dart' show Delay, Group, Profile, Proxy;
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/database.dart' show profilesProvider;
import 'package:fl_clash/providers/route_state.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/providers/service_status.dart';
import 'package:fl_clash/providers/state.dart' show currentProfileProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/onq/onq_history.dart';
import 'package:huarunwin/onq/onq_measurement_store.dart';
import 'package:huarunwin/onq/onq_models.dart';
import 'package:huarunwin/onq/onq_probe_adapter.dart';
import 'package:huarunwin/onq/onq_submission.dart';

class _Checks extends ServiceStatus {
  @override
  RoutedProbeState<ServiceTarget, ServiceCheck> build() =>
      const RoutedProbeState();

  void emit(ProbeEntry<ServiceCheck> entry) {
    state = RoutedProbeState({ServiceTarget.youtube: entry});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const url = 'https://www.gstatic.com/generate_204';
  const node = '香港 01';
  final time = DateTime.utc(2026, 12, 30, 12);
  late Directory root;
  late OnqMeasurementStore store;
  late ProviderContainer c;
  late StreamController<List<CoreEventDto>> events;
  late OnqProbeAdapter adapter;
  late _Checks checks;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('onq-observations-');
    store = await OnqMeasurementStore.open(root);
    final profile = Profile(
      id: 3,
      url: 'https://sub.example.com/path',
      autoUpdateDuration: Duration.zero,
      lastUpdateDate: time,
    );
    checks = _Checks();
    c = ProviderContainer(
      overrides: [
        profilesProvider.overrideWithBuild((_, _) => [profile]),
        currentProfileProvider.overrideWithValue(profile),
        coreStatusProvider.overrideWithValue(CoreStatus.connected),
        serviceStatusProvider.overrideWith(() => checks),
        routeTrackerProvider.overrideWithValue(
          const RouteState(
            coreEpoch: 1,
            routeVersion: 2,
            hostEpoch: 3,
            proxied: true,
            live: true,
            synced: true,
          ),
        ),
        groupsProvider.overrideWithBuild(
          (_, _) => [
            const Group(
              name: 'group',
              type: GroupType.Selector,
              all: [
                Proxy(name: node, type: 'VLESS'),
                Proxy(name: 'DIRECT', type: 'Direct'),
                Proxy(name: 'same', type: 'SS', providerName: 'one'),
                Proxy(name: 'same', type: 'SS', providerName: 'two'),
              ],
            ),
          ],
        ),
      ],
    );
    events = StreamController.broadcast(sync: true);
    adapter = OnqProbeAdapter(
      store: store,
      version: () async => '0.1.0',
      events: () => events.stream,
    )..attach(c);
  });

  tearDown(() async {
    adapter.detach();
    await events.close();
    c.dispose();
    await root.delete(recursive: true);
  });

  Future<void> flush() async {
    final done = Completer<void>();
    void changed() {
      if (!done.isCompleted) done.complete();
    }

    store.addListener(changed);
    adapter.detach();
    await done.future.timeout(const Duration(seconds: 4));
    store.removeListener(changed);
    expect(store.missingRound, isFalse);
    expect(events.hasListener, isFalse);
  }

  test(
    'one in-flight event supports an equal manual delay, never two samples',
    () async {
      await store.setRecordObservations(true);
      const event = DelayEvent(DelayResult(name: node, url: url, value: 39));
      c
          .read(delayDataSourceProvider.notifier)
          .setDelay(const Delay(name: node, url: url, value: 39));
      final key = delayTestKey(url, node);
      final pending = c.read(pendingDelayTestsProvider.notifier);
      pending.queue([key]);
      pending.start(key);
      events.add([event]);
      pending.finish(key);
      events.add([event]);
      await flush();
      expect(store.rounds.single.trigger, 'manual');
      expect(store.rounds.single.nodes.single.delayMs, 39);
    },
  );

  test(
    'passive events require opt-in and unambiguous leaf, discard custom URL',
    () async {
      const event = DelayEvent(
        DelayResult(name: node, url: 'https://example.com/private', value: 81),
      );
      expect(store.recordObservations, isFalse);
      events.add([event]);
      await store.setRecordObservations(true);
      events.add([
        event,
        for (final name in ['DIRECT', 'same', 'group', 'missing'])
          DelayEvent(DelayResult(name: name, url: url, value: -1)),
      ]);
      await flush();
      final restored = await OnqMeasurementStore.open(root);
      expect(restored.recordObservations, isTrue);
      final round = restored.rounds.single;
      expect(round.nodes.single.delayMs, 81);
      expect(round.encode(), isNot(contains('/private')));
      expect(OnqRange.latest.select(restored.rounds, DateTime.now()), isEmpty);
      final submission = OnqSubmissionBuilder.fromRounds([
        round,
      ], uploaderVersion: '0.1.0');
      final group = (submission.payload['measurements'] as List).single as Map;
      expect(group['grouping'], 'independent');
      expect(group['trigger'], 'unknown');
      expect(group['method'], 'https');
      expect(group['target'], 'custom');
      expect(group.containsKey('timeout_ms'), isFalse);
      expect(group.containsKey('time'), isFalse);
      expect(submission.payload['client'], isNotNull);
      expect(submission.payload['source'], {
        'format': 'onq-native',
        'collection': 'native',
      });
    },
  );

  test(
    'fresh routed checks only, no IP, chain, or inferred node latency',
    () async {
      await store.setRecordObservations(true);
      void result(String name, int routeVersion) {
        checks.emit(
          ProbeEntry(
            phase: ProbePhase.fresh,
            stamp: RouteStamp(
              coreEpoch: 1,
              routeVersion: routeVersion,
              hostEpoch: 3,
              proxied: true,
            ),
            value: ServiceCheck(
              ServiceProbeStatus.available,
              region: 'hk',
              delay: 420,
              chains: [name, 'private-route'],
              ip: '192.0.2.1',
              checkedAt: time,
              coreEpoch: 1,
              routeVersion: routeVersion,
            ),
          ),
        );
      }

      result(node, 2);
      for (final (name, version) in [
        ('DIRECT', 2),
        ('same', 2),
        (node, 1),
        (node, 2),
        (node, 2),
      ]) {
        checks.emit(const ProbeEntry(phase: ProbePhase.probing));
        result(name, version);
      }
      await flush();
      final restored = await OnqMeasurementStore.open(root);
      final round = restored.rounds.single;
      expect(round.encode(), isNot(contains('private-route')));
      expect(round.encode(), isNot(contains('192.0.2.1')));
      expect(round.nodes.single.hasOutcome, isFalse);
      final submission = OnqSubmissionBuilder.fromRounds([
        round,
      ], uploaderVersion: '0.1.0');
      final group = (submission.payload['measurements'] as List).single as Map;
      final output = (group['nodes'] as List).single as Map;
      expect(output['delay_ms'], isNull);
      expect(output['status'], 'unknown');
      expect(output['service_checks'], [
        {
          'service': 'youtube',
          'capability': 'premium_region',
          'region': 'HK',
          'status': 'available',
          'delay_ms': 420,
          'checked_at': onqUtc(time),
        },
      ]);
      expect(
        OnqRange.latest.select([round], time, kind: OnqHistoryKind.services),
        {round.id},
      );
    },
  );
}
