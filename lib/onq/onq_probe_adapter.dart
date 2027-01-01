import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/compute.dart' show delayTestKey;
import 'package:fl_clash/core/api/dto.dart'
    show CoreEventDto, DelayEvent, EventsResynced;
import 'package:fl_clash/core/service_probe.dart';
import 'package:fl_clash/enum/enum.dart'
    show CoreStatus, DelayTestPhase, PageLabel;
import 'package:fl_clash/providers/action.dart' show proxiesActionProvider;
import 'package:fl_clash/providers/core.dart' show coreHandlerProvider;
import 'package:fl_clash/providers/route_state.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/providers/service_status.dart';
import 'package:fl_clash/models/models.dart' show Profile, Proxy;
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/providers/database.dart' show profilesProvider;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/app_updates.dart';
import 'onq_measurement_store.dart';
import 'onq_models.dart';
import 'onq_redactor.dart';

part 'onq_observations.dart';

typedef _ServiceState = RoutedProbeState<ServiceTarget, ServiceCheck>;
typedef _Conditions = ({String url, int timeout, bool unified});
typedef _Observation = ({String name, int? value, DateTime at});

/// Reads the existing FlClash delay-test state from the host side.
///
/// This adapter deliberately does not change the FlClash submodule. Delay
/// tests are the user-facing node tests and are separate from service probes.
final class OnqProbeAdapter {
  OnqProbeAdapter({
    required this._store,
    Future<String> Function()? version,
    this._events,
  }) : _version = version ?? AppUpdates.instance.currentVersion;
  final Future<String> Function() _version;
  ProviderSubscription<List<int>>? _profiles;

  final OnqMeasurementStore _store;
  ProviderContainer? _container;
  ProviderSubscription<Map<String, DelayTestPhase>>? _pendingSubscription;
  final _running =
      <String, ({String name, int? before, _Conditions conditions})>{};
  final _completed = <_Conditions, List<_Observation>>{};
  DateTime? _startedAt;
  (int?, DateTime?)? _revision;

  final Stream<List<CoreEventDto>> Function()? _events;
  ProviderSubscription<CoreStatus>? _connection;
  ProviderSubscription<(int?, DateTime?)>? _profileChanges;
  ProviderSubscription<_ServiceState>? _services;
  StreamSubscription<List<CoreEventDto>>? _feed;
  final _evidence = <String, int?>{};
  final _recent = <String, DateTime>{};
  final _probing = <ServiceTarget>{};
  final _lastChecks = <ServiceTarget, DateTime>{};
  final _buffer = <(String, DateTime), List<OnqNodeResult>>{};
  Profile? _snapshot;
  Timer? _timer;
  int _sequence = 0;
  Future<String?>? _clientVersion;

  final _liveSubscriptions = <ProviderSubscription<dynamic>>[];
  Timer? _liveTimer;

  void _scheduleLive() {
    _liveTimer ??= Timer(const Duration(milliseconds: 180), () {
      _liveTimer = null;
      final c = _container;
      if (c == null) return;
      final profile = c.read(currentProfileProvider);
      final live = _store.live;
      final nodes = _leafProxies(c);
      live.profile = profile == null
          ? null
          : (profile.id, OnqRedactor.hostname(profile.url));
      live.label = profile?.label ?? '';
      live.count = nodes.length;
      live.pending = c.read(pendingDelayTestsProvider).length;
      live.onProxies = c.read(currentPageLabelProvider) == PageLabel.proxies;
      live.readCache = () => [
        if (identical(_container, c) &&
            profile != null &&
            c.read(currentProfileProvider)?.id == profile.id)
          for (final delays in c.read(delayDataSourceProvider).values)
            for (final entry in delays.entries)
              if (nodes[entry.key] case final node?)
                if (entry.value case final value?
                    when value > 0 || value == -1 || value == -2)
                  (name: node.name, protocol: node.type, value: value),
      ];
      live.measure =
          profile == null ||
              nodes.isEmpty ||
              c.read(coreStatusProvider) != CoreStatus.connected
          ? null
          : () async {
              if (!identical(c, _container) ||
                  c.read(currentProfileProvider)?.id != profile.id ||
                  c.read(currentProfileProvider)?.lastUpdateDate !=
                      profile.lastUpdateDate ||
                  !identical(nodes, _leafProxies(c)) ||
                  c.read(coreStatusProvider) != CoreStatus.connected ||
                  c.read(pendingDelayTestsProvider).isNotEmpty) {
                throw StateError('Profile or queue changed');
              }
              await c
                  .read(proxiesActionProvider.notifier)
                  .delayTest(nodes.values.toList());
            };
      live.refresh();
    });
  }

  bool get attached => _container != null;

  void attach(ProviderContainer container) {
    if (_container != null) return;
    _container = container;
    _liveSubscriptions.addAll([
      container.listen(groupsProvider, (_, _) => _scheduleLive()),
      container.listen(delayDataSourceProvider, (_, _) => _scheduleLive()),
      container.listen(currentPageLabelProvider, (_, _) => _scheduleLive()),
    ]);
    _scheduleLive();
    _profiles = container.listen(
      profilesProvider.select((list) => [for (final p in list) p.id]),
      (previous, next) async {
        if (previous == null) return;
        final removed = previous.toSet().difference(next.toSet());
        if (removed.isEmpty) return;
        try {
          final preferences = await SharedPreferences.getInstance();
          for (final id in removed) {
            await preferences.remove('onq.selection.$id');
          }
        } on Exception {
          _store.reportMissingRound();
        }
      },
    );
    _profileChanges = container.listen(
      currentProfileProvider.select((p) => (p?.id, p?.lastUpdateDate)),
      (_, _) => _resetSession(),
    );
    _connection = container.listen(
      coreStatusProvider,
      (_, _) => _resetSession(),
      fireImmediately: true,
    );
    _store.addListener(_syncRecording);
    _pendingSubscription = container.listen<Map<String, DelayTestPhase>>(
      pendingDelayTestsProvider,
      (_, next) => _onPendingChanged(next),
      fireImmediately: true,
    );
  }

  void detach() {
    for (final subscription in _liveSubscriptions) {
      subscription.close();
    }
    _liveSubscriptions.clear();
    _liveTimer?.cancel();
    _liveTimer = null;
    scheduleMicrotask(() {
      if (_container == null) _store.live.reset();
    });
    _store.removeListener(_syncRecording);
    _connection?.close();
    _profileChanges?.close();
    _stopSession();
    _profiles?.close();
    _profiles = null;
    _pendingSubscription?.close();
    _pendingSubscription = null;
    _container = null;
  }

  void _onPendingChanged(Map<String, DelayTestPhase> next) {
    final container = _container;
    if (container == null) return;
    _scheduleLive();
    if (_startedAt == null) {
      if (next.isEmpty) return;
      final profile = container.read(currentProfileProvider);
      _revision = (profile?.id, profile?.lastUpdateDate);
      _startedAt = DateTime.now().toUtc();
    }
    // FlClash exposes live views. Capture a finished probe before the next
    // manual test or health check can overwrite the same URL/name pair.
    final delays = container.read(delayDataSourceProvider);
    for (final key
        in _running.keys.where((k) => !next.containsKey(k)).toList()) {
      final probe = _running.remove(key)!;
      final value = delays[probe.conditions.url]?[probe.name];
      final hasEvent = _evidence.containsKey(key);
      final evidence = _evidence.remove(key);
      final at = DateTime.now().toUtc();
      _expireRecent(at);
      _recent.remove(key);
      _recent[key] = at;
      if (value == null) continue;
      // The provider suppresses equal values. A cached value alone cannot
      // distinguish a repeated measurement from a cancelled request.
      (_completed[probe.conditions] ??= []).add((
        name: probe.name,
        value: (hasEvent ? evidence == value : value != probe.before)
            ? value
            : null,
        at: at,
      ));
    }
    for (final entry in next.entries) {
      if (entry.value != DelayTestPhase.running ||
          _running.containsKey(entry.key)) {
        continue;
      }
      final split = entry.key.indexOf('\u0000');
      if (split <= 0) continue;
      final url = entry.key.substring(0, split);
      final name = entry.key.substring(split + 1);
      _running[entry.key] = (
        name: name,
        before: delays[url]?[name],
        conditions: (
          url: url,
          timeout: container.read(appSettingProvider).delayTestTimeout,
          unified: container.read(patchClashConfigProvider).unifiedDelay,
        ),
      );
    }
    if (next.isNotEmpty) return;
    final startedAt = _startedAt!;
    _startedAt = null;
    final completed = Map.of(_completed);
    _completed.clear();
    if (completed.isEmpty) return;
    unawaited(
      _saveRound(container, completed, startedAt).catchError((Object _) {
        _store.reportMissingRound();
      }),
    );
  }

  Future<void> _saveRound(
    ProviderContainer container,
    Map<_Conditions, List<_Observation>> completed,
    DateTime startedAt,
  ) async {
    final profile = container.read(currentProfileProvider);
    if (profile == null || _revision != (profile.id, profile.lastUpdateDate)) {
      return;
    }
    final proxies = _leafProxies(container);
    final batches = <_Conditions, List<OnqNodeResult>>{};
    for (final batch in completed.entries) {
      final nodes = <OnqNodeResult>[];
      for (final sample in batch.value) {
        final name = sample.name;
        final proxy = proxies[name];
        if (proxy == null) continue;
        final (status, delay) = _result(sample.value);
        nodes.add(
          OnqNodeResult(
            localKey: _localKey(
              profile.id,
              profile.lastUpdateDate,
              proxy.providerName,
              name,
              proxy.type,
            ),
            originalName: name,
            protocol: proxy.type,
            status: status,
            delayMs: delay,
            observedAt: sample.at,
          ),
        );
      }
      if (nodes.isNotEmpty) batches[batch.key] = nodes;
    }
    if (batches.isEmpty) return;
    final version = await _readVersion();
    var index = 0;
    for (final batch in batches.entries) {
      await _store.add(
        OnqMeasurementRound(
          id: '${startedAt.microsecondsSinceEpoch}-${index++}',
          startedAt: startedAt,
          clientVersion: version,
          profileId: profile.id,
          profileLabel: profile.label,
          subscriptionDomain: OnqRedactor.hostname(profile.url),
          testUrl: batch.key.url,
          timeoutMs: batch.key.timeout,
          unifiedDelay: batch.key.unified,
          trigger: 'manual',
          nodes: batch.value,
        ),
      );
    }
    // Signal once, after every target in the queue has reached disk. The
    // live pending count is debounced and may still reflect the old queue.
    if (!identical(container, _container) ||
        container.read(pendingDelayTestsProvider).isNotEmpty) {
      return;
    }
    final current = container.read(currentProfileProvider);
    if (current?.id != profile.id ||
        current?.lastUpdateDate != profile.lastUpdateDate) {
      return;
    }
    _store.invitations.completedBatch.value = startedAt;
  }

  static (OnqResultStatus, int?) _result(int? value) => switch (value) {
    final value? when value > 0 => (OnqResultStatus.success, value),
    -1 => (OnqResultStatus.timeout, null),
    -2 => (OnqResultStatus.failed, null),
    _ => (OnqResultStatus.unknown, null),
  };

  static String _localKey(
    int profileId,
    DateTime? updated,
    String? provider,
    String name,
    String type,
  ) {
    if (updated == null || (provider != null && provider.isNotEmpty)) return '';
    final snapshot = jsonEncode([
      profileId,
      updated.microsecondsSinceEpoch,
      type,
      name,
    ]);
    return 'v2:${sha256.convert(utf8.encode(snapshot))}';
  }
}
