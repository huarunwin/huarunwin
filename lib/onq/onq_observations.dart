part of 'onq_probe_adapter.dart';

// FlClash replaces the groups list on updates. Share the index across
// event frames while the same immutable snapshot is current.
final _proxyIndexes = Expando<Map<String, Proxy>>();

Map<String, Proxy> _leafProxies(ProviderContainer container) {
  final groups = container.read(groupsProvider);
  if (_proxyIndexes[groups] case final cached?) return cached;
  final excluded = {for (final group in groups) group.name};
  final nodes = <String, Proxy>{};
  for (final group in groups) {
    for (final proxy in group.all) {
      final name = proxy.name;
      final existing = nodes[name];
      if (name.isEmpty ||
          proxy.now != null ||
          const {
            'direct',
            'reject',
            'rejectdrop',
            'dns',
            'pass',
            'compatible',
            'selector',
            'urltest',
            'fallback',
            'loadbalance',
            'smart',
            'relay',
          }.contains(proxy.type.toLowerCase().replaceAll('-', '')) ||
          RegExp(r'剩余流量|流量剩余|到期时间|套餐到期|^公告').hasMatch(name) ||
          (existing != null &&
              (existing.providerName != proxy.providerName ||
                  existing.type != proxy.type))) {
        excluded.add(name);
      } else {
        nodes[name] = proxy;
      }
    }
  }
  nodes.removeWhere((name, _) => excluded.contains(name));
  return _proxyIndexes[groups] = nodes;
}

extension _ObserveCore on OnqProbeAdapter {
  Future<String?> _readVersion() async {
    try {
      return await _version();
    } on Exception {
      return null;
    }
  }

  void _stopSession() {
    _flush();
    _services?.close();
    _services = null;
    unawaited(_feed?.cancel());
    _feed = null;
    _evidence.clear();
    _recent.clear();
    _probing.clear();
    _lastChecks.clear();
    _running.clear();
    _completed.clear();
    _startedAt = null;
  }

  void _resetSession() {
    _scheduleLive();
    _stopSession();
    final c = _container!;
    if (c.read(coreStatusProvider) != CoreStatus.connected) return;
    _syncRecording();
    try {
      final events =
          _events?.call() ??
          c.read(coreHandlerProvider).api.watchEvents(delays: true);
      _feed = events.listen(_onEvents, onError: (Object _) => _gap());
    } on Object {
      _gap();
    }
  }

  void _gap() {
    for (final key in _running.keys) {
      _evidence[key] = null;
    }
    if (_store.recordObservations) _store.reportMissingRound();
  }

  void _syncRecording() {
    final c = _container;
    if (!_store.recordObservations) {
      _services?.close();
      _services = null;
      _probing.clear();
      _flush();
    } else if (c != null &&
        c.read(coreStatusProvider) == CoreStatus.connected) {
      // Only observe the dashboard. Calling watch()/refresh() would probe.
      _services ??= c.listen(serviceStatusProvider, _onServices);
    }
  }

  void _onServices(_ServiceState? previous, _ServiceState next) {
    final c = _container;
    if (c == null || !_store.recordObservations) return;
    final profile = c.read(currentProfileProvider);
    if (profile == null) return;
    final route = c.read(routeTrackerProvider);
    for (final MapEntry(key: target, value: entry) in next.entries.entries) {
      if (previous?.entries[target] == entry) continue;
      if (entry.phase == ProbePhase.probing) {
        _probing.add(target);
        continue;
      }
      final check = entry.value;
      final stamp = entry.stamp;
      final at = check?.checkedAt?.toUtc();
      if (!_probing.remove(target) ||
          (entry.phase != ProbePhase.fresh &&
              entry.phase != ProbePhase.failed) ||
          check == null ||
          at == null ||
          stamp == null ||
          !route.live ||
          !route.proxied ||
          !route.isFresh(stamp) ||
          check.coreEpoch != stamp.coreEpoch ||
          check.routeVersion != stamp.routeVersion ||
          (_lastChecks[target]?.isBefore(at) == false)) {
        continue;
      }
      final proxy = _leafProxies(c)[check.node];
      if (proxy == null) continue;
      _lastChecks[target] = at;
      final service = OnqService.values
          .where((s) => s.code == target.id.replaceAll('-', '_'))
          .firstOrNull;
      final status = OnqServiceStatus.values
          .where((s) => s.code == check.status.id.replaceAll('-', '_'))
          .firstOrNull;
      if (service == null || status == null) continue;
      _record(
        profile,
        proxy,
        '',
        at,
        service: OnqServiceCheck(
          service: service,
          status: status,
          checkedAt: at,
          region: check.region?.toUpperCase(),
          delayMs: check.delay,
        ),
      );
    }
  }

  void _expireRecent(DateTime now) {
    while (_recent.isNotEmpty &&
        now.difference(_recent.values.first) > const Duration(seconds: 3)) {
      _recent.remove(_recent.keys.first);
    }
  }

  void _onEvents(List<CoreEventDto> events) {
    final c = _container;
    if (c == null) return;
    final now = DateTime.now().toUtc();
    final second = now.subtract(
      Duration(milliseconds: now.millisecond, microseconds: now.microsecond),
    );
    _expireRecent(now);
    Map<String, Proxy>? proxies;
    final profile = c.read(currentProfileProvider);
    for (final event in events) {
      if (event is EventsResynced) _gap();
      if (event is! DelayEvent) continue;
      final result = event.result;
      final key = delayTestKey(result.url, result.name);
      // No request ID is emitted. A second event for this key is ambiguous.
      if (_running.containsKey(key)) {
        _evidence[key] = _evidence.containsKey(key) ? null : result.value;
        continue;
      }
      if (!_store.recordObservations ||
          profile == null ||
          _recent.containsKey(key) ||
          c.read(pendingDelayTestsProvider).containsKey(key) ||
          (result.value <= 0 && result.value != -1 && result.value != -2)) {
        continue;
      }
      final proxy = (proxies ??= _leafProxies(c))[result.name];
      if (proxy != null) {
        _record(profile, proxy, result.url, second, value: result.value);
      }
    }
  }

  void _record(
    Profile profile,
    Proxy proxy,
    String url,
    DateTime at, {
    int? value,
    OnqServiceCheck? service,
  }) {
    _snapshot = profile;
    final (status, delay) = OnqProbeAdapter._result(value);
    (_buffer[(url, at)] ??= []).add(
      OnqNodeResult(
        localKey: OnqProbeAdapter._localKey(
          profile.id,
          profile.lastUpdateDate,
          proxy.providerName,
          proxy.name,
          proxy.type,
        ),
        originalName: proxy.name,
        protocol: proxy.type,
        observedAt: at,
        status: status,
        delayMs: delay,
        serviceChecks: [?service],
      ),
    );
    _timer ??= Timer(const Duration(seconds: 2), _flush);
  }

  void _flush() {
    _timer?.cancel();
    _timer = null;
    final profile = _snapshot;
    _snapshot = null;
    final pending = Map.of(_buffer);
    _buffer.clear();
    if (profile == null || !_store.recordObservations) return;
    unawaited(
      _saveObservations(profile, pending).catchError((Object _) {
        _store.reportMissingRound();
      }),
    );
  }

  Future<void> _saveObservations(
    Profile profile,
    Map<(String, DateTime), List<OnqNodeResult>> pending,
  ) async {
    final version = await (_clientVersion ??= _readVersion());
    final rounds = <OnqMeasurementRound>[];
    for (final MapEntry(key: (url, _), value: nodes) in pending.entries) {
      final uri = Uri.tryParse(url);
      final safeTarget = switch (url) {
        'https://cp.cloudflare.com/generate_204' ||
        'https://www.gstatic.com/generate_204' => url,
        _
            when uri != null &&
                uri.host.isNotEmpty &&
                {'http', 'https'}.contains(uri.scheme) =>
          '${uri.scheme}:',
        _ => '',
      };
      // Keep each service independently selectable, and cap delay groups so
      // large automatic checks can still fit into an Issue.
      final limit = url.isEmpty ? 1 : 60;
      for (var i = 0; i < nodes.length; i += limit) {
        final at = nodes[i].observedAt!;
        rounds.add(
          OnqMeasurementRound(
            id: 'observation-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}',
            origin: OnqOrigin.nativeObservation,
            startedAt: at,
            profileId: profile.id,
            profileLabel: profile.label,
            subscriptionDomain: OnqRedactor.hostname(profile.url),
            clientVersion: version,
            testUrl: safeTarget,
            timeoutMs: null,
            unifiedDelay: null,
            trigger: 'unknown',
            nodes: nodes.sublist(i, (i + limit).clamp(0, nodes.length)),
          ),
        );
      }
    }
    await _store.addObservations(rounds);
  }
}
