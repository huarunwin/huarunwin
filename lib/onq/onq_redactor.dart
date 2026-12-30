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
    if (value.isEmpty || _containsSensitive(value)) {
      return const OnqRedactedNode(name: redactedName, redacted: true);
    }
    if (!_safeName.hasMatch(value) || value.length > 80) {
      return const OnqRedactedNode(name: redactedName, redacted: true);
    }
    return OnqRedactedNode(name: value, redacted: false);
  }

  static String? hostname(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final uri = Uri.tryParse(raw.trim());
    final host = uri?.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    if (host == null || host.isEmpty || _isIp(host) || !host.contains('.')) {
      return null;
    }
    if (!RegExp(r'^[a-z0-9.-]+$').hasMatch(host)) return null;
    return host;
  }

  static Map<String, Object?> publicNode(OnqNodeResult node) {
    final redacted = nodeName(node.originalName);
    return {
      'node_name': redacted.name,
      'protocol': node.protocol,
      'delay_ms': node.status == OnqResultStatus.success ? node.delayMs : null,
      'status': node.status.name,
    };
  }

  static bool _containsSensitive(String value) => RegExp(
    r'''(?:https?://|\b(?:\d{1,3}\.){3}\d{1,3}\b|\b\d{1,5}:\d{1,5}\b|uuid|token|密码|密钥|订阅|到期|流量|剩余)''',
    caseSensitive: false,
  ).hasMatch(value);

  static bool _isIp(String value) =>
      RegExp(r'^(?:\d{1,3}\.){3}\d{1,3}$').hasMatch(value);

  static final _safeName = RegExp(
    r'''^[\p{L}\p{N}\p{Zs}._|+()\[\]（）【】·-]+$''',
    unicode: true,
  );
}
