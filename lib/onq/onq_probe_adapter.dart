import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/enum/enum.dart' show DelayTestPhase;
import 'package:fl_clash/models/models.dart' show Group, Proxy;
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart' show globalState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'onq_measurement_store.dart';
import 'onq_models.dart';
import 'onq_redactor.dart';

/// Reads the existing FlClash delay-test state from the host side.
///
/// This adapter deliberately does not change the FlClash submodule. Delay
/// tests are the user-facing node tests and are separate from service probes.
final class OnqProbeAdapter {
  OnqProbeAdapter({required this._store});

  final OnqMeasurementStore _store;
  ProviderContainer? _container;
  ProviderSubscription<Map<String, DelayTestPhase>>? _pendingSubscription;
  Set<String>? _keys;
  DateTime? _startedAt;
  (int?, DateTime?)? _revision;

  bool get attached => _container != null;

  void attach() {
    if (_container != null || !globalState.isAttach) return;
    final container = globalState.container;
    _container = container;
    _pendingSubscription = container.listen<Map<String, DelayTestPhase>>(
      pendingDelayTestsProvider,
      (_, next) => _onPendingChanged(next),
      fireImmediately: true,
    );
  }

  void detach() {
    _pendingSubscription?.close();
    _pendingSubscription = null;
    _container = null;
    _keys = null;
    _startedAt = null;
  }

  void _onPendingChanged(Map<String, DelayTestPhase> next) {
    if (_container == null) return;
    if (next.isNotEmpty && _keys == null) {
      final profile = _container!.read(currentProfileProvider);
      _revision = (profile?.id, profile?.lastUpdateDate);
      _keys = next.keys.toSet();
      _startedAt = DateTime.now().toUtc();
      return;
    }
    if (next.isNotEmpty) _keys?.addAll(next.keys);
    final keys = _keys;
    if (next.isEmpty && keys != null) {
      final container = _container;
      _keys = null;
      final startedAt = _startedAt ?? DateTime.now().toUtc();
      _startedAt = null;
      if (container != null) unawaited(_saveRound(container, keys, startedAt));
    }
  }

  Future<void> _saveRound(
    ProviderContainer container,
    Set<String> keys,
    DateTime startedAt,
  ) async {
    if (keys.isEmpty) return;
    final profile = container.read(currentProfileProvider);
    if (profile == null || _revision != (profile.id, profile.lastUpdateDate)) {
      return;
    }
    final config = container.read(patchClashConfigProvider);
    final settings = container.read(appSettingProvider);
    final delays = container.read(delayDataSourceProvider);
    final groups = container.read(groupsProvider);
    final batches = <String, List<OnqNodeResult>>{};
    for (final key in keys) {
      final separator = key.indexOf('\u0000');
      if (separator <= 0) continue;
      final testUrl = key.substring(0, separator);
      final name = key.substring(separator + 1);
      final value = delays[testUrl]?[name];
      final proxy = _findProxy(groups, name);
      if (value == null ||
          proxy == null ||
          const {
            'direct',
            'reject',
            'rejectdrop',
            'dns',
            'pass',
            'compatible',
          }.contains(proxy.type.toLowerCase()) ||
          RegExp(r'剩余流量|流量剩余|到期时间|套餐到期|^公告').hasMatch(name)) {
        continue;
      }
      final (status, delay) = _result(value);
      final nodes = batches.putIfAbsent(testUrl, () => []);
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
        ),
      );
    }
    var index = 0;
    for (final batch in batches.entries) {
      await _store.add(
        OnqMeasurementRound(
          id: '${startedAt.microsecondsSinceEpoch}-${index++}',
          startedAt: startedAt,
          profileId: profile.id,
          profileLabel: profile.label,
          subscriptionDomain: OnqRedactor.hostname(profile.url),
          testUrl: batch.key,
          timeoutMs: settings.delayTestTimeout,
          unifiedDelay: config.unifiedDelay,
          trigger: 'manual',
          nodes: batch.value,
        ),
      );
    }
  }

  static (OnqResultStatus, int?) _result(int? value) => switch (value) {
    final value? when value > 0 => (OnqResultStatus.success, value),
    -1 => (OnqResultStatus.timeout, null),
    -2 => (OnqResultStatus.failed, null),
    _ => (OnqResultStatus.error, null),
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

  static Proxy? _findProxy(List<Group> groups, String name) {
    for (final group in groups) {
      for (final proxy in group.all) {
        if (proxy.name == name) return proxy;
      }
    }
    return null;
  }
}
