import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/proxy_profile.dart';
import '../data/proxy_services.dart';

enum ProxyPhase {
  off('未连接'),
  permission('等待授权'),
  starting('正在连接'),
  on('已连接'),
  stopping('正在断开'),
  uncertain('断开待确认');

  const ProxyPhase(this.label);
  final String label;
}

class ProxyGroup {
  ProxyGroup(ProxyJson value)
    : name = value['name'],
      type = value['type'],
      now = value['now'],
      nodes = List<String>.from(value['all'] ?? []),
      hidden = value['hidden'] == true;
  final String name, type;
  final String? now;
  final List<String> nodes;
  final bool hidden;

  bool get selectable =>
      !{'loadbalance', 'load-balance', 'relay'}.contains(type.toLowerCase());
}

class TrafficDay {
  TrafficDay(Map data)
    : date = DateTime.parse(data['date']),
      up = data['up'],
      down = data['down'];

  final DateTime date;
  final int up, down;
  int get total => up + down;
}

class ProxyController extends ChangeNotifier {
  ProxyController({
    this._channel = const MethodChannel('win.huarun/proxy'),
    this._fetch = downloadSubscription,
  }) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'state') _state(call.arguments);
      if (call.method == 'open' && !_disposed) openRequest.value = true;
    });
  }

  final MethodChannel _channel;
  final Future<Subscription> Function(Uri) _fetch;
  final connected = ValueNotifier(false);
  final openRequest = ValueNotifier(false);

  ProxyProfiles profiles = const ProxyProfiles();
  ProxyPhase phase = ProxyPhase.off;
  bool busy = false, ready = false;
  bool inactive = false, damaged = false;
  bool _disposed = false, _sampling = false;
  int _generation = -1, _revision = 0;
  int? _exitRevision;
  DateTime? _started;
  String? error;
  Map<String, int> traffic = {};
  List<TrafficDay> usage = const [];
  bool recording = true;
  int _usageSerial = 0;
  ProxyJson stats = {};
  List<ProxyGroup> _groups = [];
  Map<String, String> types = {};
  Map<String, int> delays = {};
  final testing = <String>{};
  static const historyLength = 60;
  final history = <({int up, int down})>[];
  final memoryHistory = <int>[];
  int historyRevision = 0, memoryRevision = 0;
  List<String> addresses = [];
  List<ProxyJson> services = [];
  final _connectionFeed = StreamController<List<ProxyJson>>.broadcast();
  Stream<List<ProxyJson>> get connectionFeed => _connectionFeed.stream;
  // Compact cards need a count, never a list of the user's destinations.
  final _connectionCounts = StreamController<int?>.broadcast();
  Stream<int?> get connectionCounts => _connectionCounts.stream;
  String? exitIp, region;
  Set<String> checkingServices = const {};
  bool get probing => checkingServices.isNotEmpty;
  bool checkingExit = false;
  String? serviceError;

  ProxyProfile? get current => profiles.current;
  bool get running => phase == ProxyPhase.on;
  bool get uncertain => phase == ProxyPhase.uncertain;
  bool get needsExitProbe =>
      running &&
      ready &&
      current != null &&
      _exitRevision != _revision &&
      !busy &&
      !checkingExit;
  bool get changing => phase != ProxyPhase.off && !running;
  int get uptime => _started == null
      ? 0
      : DateTime.now().difference(_started!).inSeconds.clamp(0, 1 << 32);
  List<ProxyGroup> get groups => _groups
      .where(
        // Concord marks its synthetic GLOBAL hidden for the rule list. It is
        // still the selector the engine actually uses in global mode.
        (group) => profiles.mode == ProxyMode.global
            ? group.name == 'GLOBAL'
            : !group.hidden && group.name != 'GLOBAL',
      )
      .toList();

  String? get outbound {
    if (profiles.mode == ProxyMode.direct) return 'DIRECT';
    String? value = groups.firstOrNull?.now;
    final seen = <String>{};
    while (value != null && seen.add(value)) {
      final match = _groups.where((item) => item.name == value).firstOrNull;
      if (match?.now == null) break;
      value = match!.now;
    }
    return value;
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _state(dynamic data) {
    if (_disposed || data is! Map) return;
    final generation = data['generation'] as int;
    if (generation < _generation) return;
    _generation = generation;
    if (data['open'] == true) openRequest.value = true;
    final before = phase;
    phase = ProxyPhase.values.byName(data['phase']);
    _started = running
        ? DateTime.now().subtract(Duration(seconds: data['elapsed']))
        : null;
    connected.value = running;
    if (before != phase || data['message'] != null) error = data['message'];
    if (!running) {
      if (before == ProxyPhase.on) _invalidate();
      traffic.remove('up');
      traffic.remove('down');
      history.clear();
      historyRevision = 0;
    }
    _emit();
  }

  void _invalidate() {
    _revision++;
    if (!_disposed && _connectionFeed.hasListener) _connectionFeed.add([]);
    if (!_disposed && _connectionCounts.hasListener) {
      _connectionCounts.add(null);
    }
    testing.clear();
    delays = {};
    services = [];
    exitIp = null;
    region = null;
    checkingExit = false;
    checkingServices = const {};
    serviceError = null;
  }

  Future<void> refreshState() async {
    try {
      _state(await _channel.invokeMethod('state'));
    } on PlatformException {
      error = '无法确认代理状态';
      _emit();
    } on MissingPluginException {
      error = '此安装包没有代理服务';
      _emit();
    }
  }

  Future<bool> _change(Future<void> Function() work) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    _emit();
    try {
      await work();
      return true;
    } on ProfileException catch (e) {
      error = e.message;
    } on PlatformException catch (e) {
      error = e.message ?? '代理操作失败，请重试';
    } on MissingPluginException {
      error = '此安装包没有代理服务';
    } catch (_) {
      error = '无法处理代理配置，请检查格式后重试';
    } finally {
      busy = false;
      _emit();
    }
    return false;
  }

  Future<bool> restore() => _change(_restore);

  Future<void> _restore() async {
    damaged = false;
    ready = false;
    inactive = false;
    final result = (await _channel.invokeMapMethod<String, dynamic>(
      'restore',
    ))!;
    if (result['unsupported'] == true) {
      throw const ProfileException('当前版本无法读取这份配置数据，请更新客户端');
    }
    if (result['damaged'] == true) {
      damaged = true;
      throw const ProfileException('本机代理配置数据已损坏，尚未更改原文件');
    }
    profiles = ProxyProfiles.decode(result['document']);
    _readGroups(result['groups']);
    traffic = Map<String, int>.from(result['traffic']);
    _readUsage(result);
    inactive = result['inactive'] == true;
    ready = true;
    await refreshState();
    if (inactive) {
      error = '当前配置未能生效，请重试、编辑或选择其他配置';
      return;
    }
    await sample(refreshGroups: false);
  }

  Future<bool> discardDamaged() => _change(() async {
    if (!damaged || phase != ProxyPhase.off) {
      throw const ProfileException('请先断开代理，并重试读取配置');
    }
    await _channel.invokeMethod('discardDamaged');
    await _restore();
  });

  void _readGroups(String? text) {
    if (text == null) {
      _groups = [];
      types = {};
      return;
    }
    final data = jsonDecode(text) as ProxyJson;
    final lookup = {
      for (final value in data['groups']) value['name']: ProxyGroup(value),
    };
    _groups = [for (final name in data['order']) ?lookup[name]];
    types = {for (final node in data['nodes']) node['name']: node['type']};
  }

  Future<void> _commit(
    ProxyProfiles next, {
    String operation = 'apply',
    String? group,
  }) async {
    if (!ready || changing) throw const ProfileException('请等待代理服务准备完成');
    if (inactive) {
      if (operation == 'save') throw const ProfileException('请先选择一份可用的配置');
      operation = 'apply';
    }
    if (running && next.current == null) {
      throw const ProfileException('请先断开代理再删除最后一份配置');
    }
    final body = jsonEncode(next);
    if (utf8.encode(body).length > 24 * 1024 * 1024) {
      throw const ProfileException('已保存的配置过多，请先移除不再使用的配置');
    }
    final data = await _channel.invokeMethod<String>('change', {
      'operation': operation,
      'document': body,
      'group': group,
    });
    _readGroups(data);
    profiles = next;
    inactive = false;
    if (operation != 'save') {
      final previous = delays;
      _invalidate();
      if (operation != 'apply') delays = previous;
    }
  }

  Future<String?> pickFile() async {
    final data = await _channel.invokeMethod<Uint8List>('file');
    if (data == null) return null;
    return utf8.decode(data);
  }

  Future<bool> importProfile({
    required String name,
    String? url,
    String? content,
    ProxyProfile? previous,
  }) => _change(() async {
    final uri = url == null ? null : subscriptionUrl(url);
    final source = uri == null ? null : await _fetch(uri);
    final raw = source?.text ?? content;
    if (raw == null) throw const ProfileException('请选择配置文件或输入配置内容');
    final body = await parseProxyInput(
      raw,
      (data) async => (await _channel.invokeMethod<String>('convert', data))!,
    );
    final timestamp = DateTime.now();
    final picks = <String, String>{};
    final global = previous?.picks['GLOBAL'];
    if (global != null &&
        !(body['proxy-groups'] as List).any(
          (group) => group['name'] == 'GLOBAL',
        ) &&
        (const {'DIRECT', 'REJECT'}.contains(global) ||
            [
              ...body['proxies'],
              ...body['proxy-groups'],
            ].any((entry) => entry['name'] == global))) {
      picks['GLOBAL'] = global;
    }
    for (final group in body['proxy-groups']) {
      final choice = previous?.picks[group['name']];
      if (choice != null &&
          (group['proxies'] as List?)?.contains(choice) == true) {
        picks[group['name']] = choice;
      }
    }
    final profile = ProxyProfile(
      id: previous?.id ?? timestamp.microsecondsSinceEpoch.toString(),
      name: name.trim().isEmpty ? uri?.host ?? '本地配置' : name.trim(),
      body: body,
      url: uri,
      picks: picks,
      updated: timestamp,
      quota: source?.quota ?? {},
    );
    final items = profiles.put(profile);
    final next = inactive ? items.copyWith(selected: profile.id) : items;
    await _commit(
      next,
      operation: next.selected == profile.id ? 'apply' : 'save',
    );
  });

  Future<bool> update(ProxyProfile profile) => importProfile(
    name: profile.name,
    url: profile.url.toString(),
    previous: profile,
  );

  Future<bool> select(ProxyProfile profile) =>
      _change(() => _commit(profiles.copyWith(selected: profile.id)));

  Future<bool> remove(ProxyProfile profile) => _change(
    () => _commit(
      profiles.remove(profile.id),
      operation: profile.id == profiles.selected ? 'apply' : 'save',
    ),
  );

  Future<bool> setMode(ProxyMode mode) =>
      _change(() => _commit(profiles.copyWith(mode: mode), operation: 'mode'));

  Future<bool> pick(String group, String proxy) => _change(
    () => _commit(
      profiles.put(current!.pick(group, proxy)),
      operation: 'pick',
      group: group,
    ),
  );

  Future<bool> setVpn(bool vpn) => _change(() async {
    if (phase != ProxyPhase.off) throw const ProfileException('请先断开代理再切换 VPN');
    await _commit(profiles.copyWith(vpn: vpn));
  });

  Future<bool> toggle() => _change(() async {
    if (phase == ProxyPhase.off && inactive) {
      throw const ProfileException('当前配置未生效，请重新选择配置');
    }
    if (phase == ProxyPhase.off && (!ready || current == null)) {
      throw const ProfileException('请先导入配置');
    }
    if (phase == ProxyPhase.stopping) return;
    _state(
      await _channel.invokeMethod(phase == ProxyPhase.off ? 'start' : 'stop'),
    );
  });

  void _readUsage(Map<String, dynamic> snapshot) {
    recording = snapshot['recording'] ?? true;
    usage = [for (final day in snapshot['usage'] ?? const []) TrafficDay(day)];
  }

  Future<bool> setRecording(bool value) => _updateUsage('setUsage', value);
  Future<bool> clearUsage() => _updateUsage('clearUsage');

  Future<bool> _updateUsage(String method, [bool? value]) => _change(() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      method,
      value,
    );
    if (result == null) throw const ProfileException('无法更新流量统计');
    _usageSerial++;
    _readUsage(result);
  });

  Future<void> sample({bool refreshGroups = false}) async {
    if (!ready || inactive || _sampling || _disposed) return;
    final revision = _revision;
    final usageSerial = _usageSerial;
    _sampling = true;
    try {
      final rowsRequested = running && _connectionFeed.hasListener;
      final countOnly =
          running && _connectionCounts.hasListener && !rowsRequested;
      final result = (await _channel.invokeMapMethod<String, dynamic>(
        'sample',
        countOnly,
      ))!;
      if (_disposed || revision != _revision) return;
      final metrics = result['stats'] as String?;
      stats = metrics == null ? {} : jsonDecode(metrics);
      if (countOnly) {
        _connectionCounts.add(stats['connections']?['open'] as int?);
      }
      traffic = Map<String, int>.from(result['traffic']);
      // A sample requested before a clear or toggle cannot undo it.
      if (usageSerial == _usageSerial) _readUsage(result);
      if (running && traffic['up'] != null && traffic['down'] != null) {
        history.add((up: traffic['up']!, down: traffic['down']!));
        historyRevision++;
        if (history.length > historyLength) history.removeAt(0);
      }
      if (stats['rss'] is int && stats['rss'] > 0) {
        memoryHistory.add(stats['rss']);
        memoryRevision++;
        if (memoryHistory.length > historyLength) memoryHistory.removeAt(0);
      }
      if (rowsRequested && _connectionFeed.hasListener) {
        try {
          final rows = await connections();
          if (revision != _revision || _disposed) return;
          _connectionFeed.add(rows);
          if (_connectionCounts.hasListener) _connectionCounts.add(rows.length);
        } on PlatformException {
          if (!_disposed && revision == _revision) {
            _connectionFeed.addError(const ProfileException('无法读取连接'));
            if (_connectionCounts.hasListener) _connectionCounts.add(null);
          }
        }
      }
      if (refreshGroups && current != null) {
        final previous = outbound;
        final snapshot = await _channel.invokeMethod<String>('groups');
        if (revision == _revision && !_disposed) {
          _readGroups(snapshot);
          if (outbound != previous) {
            // An automatic group can change without a user selection.
            final oldDelays = delays;
            _invalidate();
            delays = oldDelays;
          }
        }
      }
      _emit();
    } on PlatformException {
      if (_disposed || revision != _revision) return;
      stats = {};
      if (_connectionCounts.hasListener) _connectionCounts.add(null);
      if (_connectionFeed.hasListener) {
        _connectionFeed.addError(const ProfileException('无法读取连接'));
      }
      await refreshState();
    } finally {
      _sampling = false;
    }
  }

  Future<void> testNodes(Iterable<String> names) async {
    final revision = _revision;
    final queue = names.toSet().difference(testing).toList().reversed.toList();
    testing.addAll(queue);
    _emit();
    Future<void> work() async {
      while (queue.isNotEmpty && !_disposed && revision == _revision) {
        final name = queue.removeLast();
        int value;
        try {
          final text = (await _channel.invokeMethod<String>('delay', name))!;
          value = jsonDecode(text)['value'];
        } catch (_) {
          value = -2;
        }
        if (_disposed || revision != _revision) return;
        testing.remove(name);
        delays[name] = value;
        _emit();
      }
    }

    await Future.wait(List.generate(4, (_) => work()));
  }

  Future<void> loadAddresses() async {
    try {
      addresses = (await _channel.invokeListMethod<String>('addresses')) ?? [];
    } on PlatformException {
      addresses = [];
    }
    _emit();
  }

  Future<void> probe({bool exit = false, Iterable<String>? targets}) async {
    if (!running || (exit ? checkingExit : probing)) return;
    final revision = _revision;
    if (exit) {
      _exitRevision = revision;
      checkingExit = true;
    } else {
      final names = (targets ?? serviceNames.keys)
          .where(serviceNames.containsKey)
          .toSet();
      // Concord treats an empty request as "all". Never probe disabled services.
      if (names.isEmpty) return;
      checkingServices = names;
      serviceError = null;
    }
    _emit();
    try {
      final text = (await _channel.invokeMethod<String>(
        exit ? 'exit' : 'services',
        exit ? null : checkingServices.toList(),
      ))!;
      if (_disposed || revision != _revision) return;
      final result = jsonDecode(text);
      if (exit) {
        final lines = (result['body'] as String).split('\n');
        final ip = lines
            .where((e) => e.startsWith('ip='))
            .firstOrNull
            ?.substring(3);
        if (ip == null || ip.length > 45) throw const FormatException();
        exitIp = ip;
        region = lines
            .where((e) => e.startsWith('loc='))
            .firstOrNull
            ?.substring(4);
      } else {
        final checked = (result['items'] as List).cast<ProxyJson>();
        services = [
          for (final entry in services)
            if (!checkingServices.contains(entry['name'])) entry,
          for (final entry in checked)
            if (checkingServices.contains(entry['name'])) entry,
        ];
      }
    } catch (_) {
      if (!_disposed && revision == _revision) {
        if (exit) {
          error = '未能获取出口 IP';
        } else {
          serviceError = '服务检测未完成，请重试';
        }
      }
    } finally {
      if (revision == _revision) {
        if (exit) {
          checkingExit = false;
        } else {
          checkingServices = const {};
        }
        _emit();
      }
    }
  }

  Future<List<ProxyJson>> connections() async {
    final text = await _channel.invokeMethod<String>('connections');
    return (jsonDecode(text!) as List).cast<ProxyJson>();
  }

  Future<void> closeConnection(String? id) =>
      _channel.invokeMethod('close', id);
  Future<void> releaseMemory() async {
    await _channel.invokeMethod('releaseMemory');
    await sample();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_connectionFeed.close());
    unawaited(_connectionCounts.close());
    _channel.setMethodCallHandler(null);
    connected.dispose();
    openRequest.dispose();
    super.dispose();
  }
}
