import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:yaml/yaml.dart';

typedef ProxyJson = Map<String, dynamic>;

enum ProxyMode {
  rule('规则'),
  global('全局'),
  direct('直连');

  const ProxyMode(this.label);
  final String label;
}

/// This message is safe to display. Never surface YAML snippets, node secrets
/// or URLs from parser/HTTP exceptions.
class ProfileException implements Exception {
  const ProfileException(this.message);
  final String message;
}

const maxProfileBytes = 4 * 1024 * 1024;

class ProxyProfile {
  const ProxyProfile({
    required this.id,
    required this.name,
    required this.body,
    required this.updated,
    this.url,
    this.picks = const {},
    this.quota = const {},
  });

  final String id, name;
  final ProxyJson body;
  final DateTime updated;
  final Uri? url;
  final Map<String, String> picks;
  final Map<String, int> quota;

  int get nodes => (body['proxies'] as List).length;

  ProxyProfile pick(String group, String node) => ProxyProfile(
    id: id,
    name: name,
    body: body,
    updated: updated,
    url: url,
    quota: quota,
    picks: {...picks, group: node},
  );

  ProxyJson toJson() => {
    'id': id,
    'name': name,
    'body': body,
    'updated': updated.millisecondsSinceEpoch,
    'url': url?.toString(),
    'picks': picks,
    'quota': quota,
  };

  factory ProxyProfile.fromJson(ProxyJson map) => ProxyProfile(
    id: map['id'],
    name: map['name'],
    body: map['body'],
    updated: DateTime.fromMillisecondsSinceEpoch(map['updated']),
    url: map['url'] == null ? null : Uri.parse(map['url']),
    picks: Map<String, String>.from(map['picks']),
    quota: Map<String, int>.from(map['quota'] ?? {}),
  );
}

class ProxyProfiles {
  const ProxyProfiles({
    this.items = const [],
    this.selected,
    this.mode = ProxyMode.rule,
    this.vpn = true,
  });

  final List<ProxyProfile> items;
  final String? selected;
  final ProxyMode mode;
  final bool vpn;

  ProxyProfile? get current =>
      items.where((profile) => profile.id == selected).firstOrNull;

  ProxyProfiles copyWith({String? selected, ProxyMode? mode, bool? vpn}) =>
      ProxyProfiles(
        items: items,
        selected: selected ?? this.selected,
        mode: mode ?? this.mode,
        vpn: vpn ?? this.vpn,
      );

  ProxyProfiles put(ProxyProfile value) {
    final updated = [...items];
    final index = updated.indexWhere((e) => e.id == value.id);
    if (index == -1) {
      updated.add(value);
    } else {
      updated[index] = value;
    }
    return ProxyProfiles(
      items: updated,
      selected: selected ?? value.id,
      mode: mode,
      vpn: vpn,
    );
  }

  ProxyProfiles remove(String id) {
    final remaining = items.where((e) => e.id != id).toList();
    return ProxyProfiles(
      items: remaining,
      selected: selected == id ? remaining.firstOrNull?.id : selected,
      mode: mode,
      vpn: vpn,
    );
  }

  ProxyJson toJson() => {
    'itemsVersion': 1,
    'profiles': items,
    'selected': selected,
    'mode': mode.name,
    'vpn': vpn,
  };

  factory ProxyProfiles.decode(String? text) {
    if (text == null) return const ProxyProfiles();
    final data = jsonDecode(text) as ProxyJson;
    if (data['itemsVersion'] != 1) throw const FormatException();
    final items = (data['profiles'] as List)
        .cast<ProxyJson>()
        .map(ProxyProfile.fromJson)
        .toList();
    final value = ProxyProfiles(
      items: items,
      selected: data['selected'],
      mode: ProxyMode.values.byName(data['mode']),
      vpn: data['vpn'],
    );
    if (items.isNotEmpty && value.current == null) {
      throw const FormatException();
    }
    return value;
  }
}

Uri subscriptionUrl(String input) {
  final url = Uri.tryParse(input.trim());
  if (url == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      url.hasFragment) {
    throw const ProfileException('请输入有效的 HTTPS 订阅地址');
  }
  return url;
}

typedef Subscription = ({String text, Map<String, int> quota});

Future<Subscription> downloadSubscription(Uri url) async {
  final http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'Clash.Meta/1.19 (HuarunWin)';
  Future<Subscription> request() async {
    var next = subscriptionUrl(url.toString());
    for (var redirect = 0; redirect < 5; redirect++) {
      final request = await http.getUrl(next);
      request.followRedirects = false;
      final response = await request.close();
      if (response.isRedirect) {
        final target = response.headers.value(HttpHeaders.locationHeader);
        if (target == null) break;
        next = subscriptionUrl(next.resolve(target).toString());
        continue;
      }
      if (response.statusCode != 200) break;
      if (response.contentLength > maxProfileBytes) throw _tooLarge;
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > maxProfileBytes) throw _tooLarge;
        bytes.add(chunk);
      }
      final usage = response.headers.value('subscription-userinfo') ?? '';
      final quota = <String, int>{};
      for (final part in usage.split(';')) {
        final pair = part.trim().split('=');
        if (pair.length != 2 ||
            !{'upload', 'download', 'total', 'expire'}.contains(pair.first)) {
          continue;
        }
        final value = int.tryParse(pair.last);
        if (value != null && value >= 0) quota[pair.first] = value;
      }
      return (text: utf8.decode(bytes.takeBytes()), quota: quota);
    }
    throw const ProfileException('订阅下载失败，请检查地址或订阅有效期');
  }

  try {
    return await request().timeout(const Duration(seconds: 30));
  } on ProfileException {
    rethrow;
  } catch (_) {
    throw const ProfileException('无法读取订阅，请检查网络和订阅地址');
  } finally {
    http.close(force: true);
  }
}

const _tooLarge = ProfileException('单份配置不能超过 4 MB');
const _invalid = ProfileException('请使用包含节点的 Clash YAML、JSON 或分享链接');
const _external = ProfileException('暂不支持依赖外部文件、脚本或远程规则集的配置，请使用内联节点和规则');

// Bound expansion as well as input size, including aliases and nested maps.
class _Budget {
  int remaining = 180000;
  int characters = maxProfileBytes * 2;
  dynamic copy(dynamic value, [int depth = 0]) {
    if (--remaining < 0 || depth > 32) throw _tooLarge;
    if (value is String) {
      characters -= value.length;
      if (characters < 0) throw _tooLarge;
      return value;
    }
    if (value == null || value is bool || (value is num && value.isFinite)) {
      return value;
    }
    if (value is List) return [for (final v in value) copy(v, depth + 1)];
    if (value is Map) {
      final result = <String, dynamic>{};
      for (final entry in value.entries) {
        if (entry.key is! String) throw _invalid;
        final key = copy(entry.key, depth + 1) as String;
        if (const {
          'private-key-path',
          'certificate-path',
          'ca-file',
          'private-key-file',
          'client-key',
          'client-cert',
          'script',
          'exec',
          'module',
        }.contains(key.toLowerCase())) {
          throw _external;
        }
        result[key] = copy(entry.value, depth + 1);
      }
      return result;
    }
    throw _invalid;
  }
}

/// Parse just the outbound data. Android owns ports, controller, tunnel and DNS.
/// Providers are rejected instead of silently changing their routing decisions.
ProxyJson? parseProxyYaml(String input) {
  if (input.isEmpty) throw _invalid;
  if (utf8.encode(input).length > maxProfileBytes) throw _tooLarge;
  try {
    final raw = loadYaml(input);
    if (raw is String) {
      return null; // Share links/base64 go through Concord locally.
    }
    if (raw is! Map) throw _invalid;
    if (['proxy-providers', 'rule-providers', 'script', 'sub-rules'].any(
      (key) =>
          raw[key] != null &&
          (raw[key] is! Map || (raw[key] as Map).isNotEmpty),
    )) {
      throw _external;
    }
    final budget = _Budget();
    final proxies = budget.copy(raw['proxies']);
    if (proxies is! List || proxies.isEmpty) throw _invalid;
    final names = <String>{};
    for (final node in proxies) {
      if (node is! Map ||
          node['name'] is! String ||
          (node['name'] as String).trim().isEmpty ||
          !names.add(node['name']) ||
          node['type'] is! String) {
        throw _invalid;
      }
      if (!const {
        'ss',
        'ssr',
        'vmess',
        'vless',
        'trojan',
        'socks5',
        'http',
        'hysteria',
        'hysteria2',
        'tuic',
        'wireguard',
        'snell',
        'anytls',
        'mieru',
        'shadowtls',
        'sudoku',
        'direct',
        'reject',
      }.contains(node['type'])) {
        throw _external;
      }
      if (node.containsKey('private-key') && node['type'] != 'wireguard') {
        throw _external;
      }
      if (node.containsKey('certificate') || node.containsKey('ca')) {
        throw _external;
      }
    }
    var groups = budget.copy(raw['proxy-groups'] ?? []);
    if (groups is! List) throw _invalid;
    if (groups.isEmpty) {
      var name = '节点选择';
      while (names.contains(name)) {
        name += ' ·';
      }
      groups = [
        <String, dynamic>{
          'name': name,
          'type': 'select',
          'proxies': names.toList(),
        },
      ];
    }
    for (final group in groups) {
      if (group is! Map ||
          group['name'] is! String ||
          group['type'] is! String) {
        throw _invalid;
      }
      if (group.containsKey('use')) throw _external;
      group.remove('icon');
    }
    var rules = budget.copy(raw['rules'] ?? []);
    if (rules is! List || rules.any((rule) => rule is! String)) throw _invalid;
    if (rules.isEmpty) rules = ['MATCH,${groups.first['name']}'];
    return {
      'proxies': proxies,
      'proxy-groups': groups,
      'rules': rules,
      'ipv6': false,
      'geo-auto-update': false,
      'dns': {
        'enable': true,
        'ipv6': false,
        'enhanced-mode': 'fake-ip',
        'nameserver': ['system'],
        'proxy-server-nameserver': ['system'],
      },
    };
  } on ProfileException {
    rethrow;
  } catch (_) {
    throw _invalid;
  }
}

Future<ProxyJson> parseProxyInput(
  String data,
  Future<String> Function(String) convert,
) async {
  final input = data.trim();
  final config = await compute(parseProxyYaml, input);
  if (config != null) return config;
  final converted = await convert(input);
  return await compute<String, ProxyJson?>(parseProxyYaml, converted) ??
      (throw _invalid);
}
