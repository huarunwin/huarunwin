import 'onq_models.dart';

final class OnqRedactedNode {
  const OnqRedactedNode({required this.name, required this.redacted});

  final String name;
  final bool redacted;
}

final class OnqRedactor {
  const OnqRedactor._();

  static const redactedName = '脱敏节点';

  static OnqRedactedNode nodeName(String input) {
    final value = input.trim();
    if (value.isEmpty || value.length > 80 || _containsSensitive(value)) {
      return const OnqRedactedNode(name: redactedName, redacted: true);
    }
    final parts = value.split(_separator).where((part) => part.isNotEmpty);
    if (parts.isEmpty ||
        !_region.hasMatch(parts.first) ||
        !parts.skip(1).every(_label.hasMatch)) {
      return const OnqRedactedNode(name: redactedName, redacted: true);
    }
    return OnqRedactedNode(name: value, redacted: false);
  }

  static List<String> groups(OnqNodeResult node) {
    final result = nodeName(node.originalName);
    final fields = <String>['协议 · ${node.protocol}'];
    if (!result.redacted) {
      final parts = result.name.split(_separator).where((s) => s.isNotEmpty);
      fields.add(
        '地区 · ${parts.first.replaceFirst(RegExp(r'[0-9]+$'), '').toUpperCase()}',
      );
      final factor = parts
          .where(
            (part) => RegExp(r'^[0-9]+(?:\.[0-9]+)?[xX倍×]$').hasMatch(part),
          )
          .firstOrNull;
      if (factor != null) {
        fields.add('倍率 · ${factor.substring(0, factor.length - 1)}x');
      }
    }
    return fields;
  }

  static String? hostname(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return safeDomain(uri.host);
  }

  static String? safeDomain(String? domain) {
    final host = domain?.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    if (host == null || host.isEmpty || _isIp(host) || !host.contains('.')) {
      return null;
    }
    final parts = host.split('.');
    if (host.length > 253 ||
        !RegExp(r'^[a-z][a-z0-9-]*$').hasMatch(parts.last) ||
        const {
          'local',
          'lan',
          'home',
          'internal',
          'localhost',
          'arpa',
        }.contains(parts.last) ||
        parts.any(
          (label) =>
              !_domainLabel.hasMatch(label) || _privateLabel.hasMatch(label),
        )) {
      return null;
    }
    return host;
  }

  static Map<String, Object?> publicNode(OnqNodeResult node) {
    final redacted = nodeName(node.originalName);
    return {
      'node_name': redacted.name,
      'name_redacted': redacted.redacted,
      if (node.observedAt case final time?) 'observed_at': onqUtc(time),
      if (node.failureReason case final reason?
          when node.status == OnqResultStatus.failed ||
              node.status == OnqResultStatus.error)
        'failure_reason': reason.code,
      'protocol': _protocols.contains(node.protocol.toLowerCase())
          ? node.protocol.toLowerCase()
          : 'unknown',
      'delay_ms': node.status == OnqResultStatus.success ? node.delayMs : null,
      'status': node.status.name,
      if (node.serviceChecks.isNotEmpty)
        'service_checks': [
          for (final check in node.serviceChecks) check.toJson(),
        ],
    };
  }

  static bool _containsSensitive(String value) => RegExp(
    r'''(?:https?://|\b(?:\d{1,3}\.){3}\d{1,3}\b|\b\d{1,5}:\d{1,5}\b|uuid|token|密码|密钥|订阅|到期|流量|剩余)''',
    caseSensitive: false,
  ).hasMatch(value);

  static bool _isIp(String value) =>
      RegExp(r'^(?:\d{1,3}\.){3}\d{1,3}$').hasMatch(value);

  static final _separator = RegExp(r'[ |+()\[\]（）【】·_-]+');
  static final _region = RegExp(
    r'^(?:香港|澳门|台湾|日本|新加坡|韩国|美国|英国|德国|法国|加拿大|澳大利亚|香港岛|东京|大阪|首尔|洛杉矶|西雅图|伦敦|HK|MO|TW|JP|SG|KR|US|UK|GB|DE|FR|CA|AU)[0-9]{0,3}$',
    caseSensitive: false,
  );
  static final _label = RegExp(
    r'^(?:[0-9]{1,3}|[0-9]{1,2}(?:\.[0-9]{1,2})?[xX倍×]|IPLC|IEPL|BGP|CN2|GIA|专线|直连|中转|普通|高速)$',
    caseSensitive: false,
  );
  static final _domainLabel = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');
  static final _privateLabel = RegExp(
    r'token|uuid|password|^user[0-9-]|[0-9]{6}|[a-z0-9]{20}|^[a-f0-9]{8}-',
  );
  static const _protocols = {
    'ss',
    'shadowsocks',
    'ssr',
    'shadowsocksr',
    'socks5',
    'http',
    'https',
    'vmess',
    'vless',
    'snell',
    'trojan',
    'hysteria',
    'hysteria2',
    'wireguard',
    'tuic',
    'shadowquic',
    'gost-relay',
    'anytls',
    'mieru',
    'ssh',
  };
}
