import 'dart:async';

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
      _keys = next.keys.toSet();
      _startedAt = DateTime.now().toUtc();
      return;
    }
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
    final config = container.read(patchClashConfigProvider);
    final settings = container.read(appSettingProvider);
    final delays = container.read(delayDataSourceProvider);
    final groups = container.read(groupsProvider);
    final nodes = <OnqNodeResult>[];
    for (final key in keys) {
      final separator = key.indexOf('\u0000');
      if (separator <= 0) continue;
      final testUrl = key.substring(0, separator);
      final name = key.substring(separator + 1);
      final value = delays[testUrl]?[name];
      final proxy = _findProxy(groups, name);
      final (status, delay) = _result(value);
      nodes.add(
        OnqNodeResult(
          localKey: _localKey(
            profile?.id,
            proxy?.providerName,
            name,
            proxy?.type,
          ),
          originalName: name,
          protocol: proxy?.type ?? 'unknown',
          status: status,
          delayMs: delay,
        ),
      );
    }
    if (nodes.isEmpty) return;
    final testUrl = keys.first.split('\u0000').first;
    await _store.add(
      OnqMeasurementRound(
        id: '${startedAt.microsecondsSinceEpoch}',
        startedAt: startedAt,
        profileId: profile?.id,
        profileLabel: profile?.label ?? '',
        subscriptionDomain: OnqRedactor.hostname(profile?.url),
        testUrl: testUrl,
        timeoutMs: settings.delayTestTimeout,
        unifiedDelay: config.unifiedDelay,
        trigger: 'manual',
        nodes: nodes,
      ),
    );
  }

  static (OnqResultStatus, int?) _result(int? value) => switch (value) {
    final value? when value > 0 => (OnqResultStatus.success, value),
    -1 => (OnqResultStatus.timeout, null),
    -2 => (OnqResultStatus.failed, null),
    _ => (OnqResultStatus.error, null),
  };

  static String _localKey(
    int? profileId,
    String? provider,
    String name,
    String? type,
  ) => '${profileId ?? 0}|${provider ?? ''}|${type ?? ''}|$name';

  static Proxy? _findProxy(List<Group> groups, String name) {
    for (final group in groups) {
      for (final proxy in group.all) {
        if (proxy.name == name) return proxy;
      }
    }
    return null;
  }
}
