import 'dart:convert';

enum OnqResultStatus { success, timeout, failed, error }

OnqResultStatus onqResultStatusFromValue(Object? value) => switch (value) {
  'success' => OnqResultStatus.success,
  'timeout' => OnqResultStatus.timeout,
  'failed' => OnqResultStatus.failed,
  _ => OnqResultStatus.error,
};

final class OnqNodeResult {
  const OnqNodeResult({
    required this.localKey,
    required this.originalName,
    required this.protocol,
    required this.status,
    this.delayMs,
  });

  final String localKey;
  final String originalName;
  final String protocol;
  final OnqResultStatus status;
  final int? delayMs;

  OnqNodeResult copyWith({
    String? localKey,
    String? originalName,
    String? protocol,
    OnqResultStatus? status,
    int? delayMs,
  }) => OnqNodeResult(
    localKey: localKey ?? this.localKey,
    originalName: originalName ?? this.originalName,
    protocol: protocol ?? this.protocol,
    status: status ?? this.status,
    delayMs: delayMs ?? this.delayMs,
  );

  Map<String, Object?> toJson() => {
    'local_key': localKey,
    'original_name': originalName,
    'protocol': protocol,
    'status': status.name,
    'delay_ms': delayMs,
  };

  factory OnqNodeResult.fromJson(Map<String, Object?> json) => OnqNodeResult(
    localKey: json['local_key'] as String? ?? '',
    originalName: json['original_name'] as String? ?? '',
    protocol: json['protocol'] as String? ?? 'unknown',
    status: onqResultStatusFromValue(json['status']),
    delayMs: (json['delay_ms'] as num?)?.toInt(),
  );
}

final class OnqMeasurementRound {
  const OnqMeasurementRound({
    required this.id,
    required this.startedAt,
    required this.profileId,
    required this.profileLabel,
    required this.subscriptionDomain,
    required this.testUrl,
    required this.timeoutMs,
    required this.unifiedDelay,
    required this.trigger,
    required this.nodes,
    this.country = 'CN',
    this.province,
    this.city,
    this.isp = 'unknown',
    this.access = 'unknown',
  });

  final String id;
  final DateTime startedAt;
  final int? profileId;
  final String profileLabel;
  final String? subscriptionDomain;
  final String testUrl;
  final int timeoutMs;
  final bool unifiedDelay;
  final String trigger;
  final List<OnqNodeResult> nodes;
  final String country;
  final String? province;
  final String? city;
  final String isp;
  final String access;

  int get successfulCount =>
      nodes.where((node) => node.status == OnqResultStatus.success).length;

  Map<String, Object?> toJson() => {
    'id': id,
    'started_at': startedAt.toUtc().toIso8601String(),
    'profile_id': profileId,
    'profile_label': profileLabel,
    'subscription_domain': subscriptionDomain,
    'test_url': testUrl,
    'timeout_ms': timeoutMs,
    'unified_delay': unifiedDelay,
    'trigger': trigger,
    'country': country,
    'province': province,
    'city': city,
    'isp': isp,
    'access': access,
    'nodes': [for (final node in nodes) node.toJson()],
  };

  factory OnqMeasurementRound.fromJson(Map<String, Object?> json) {
    final rawNodes = json['nodes'];
    return OnqMeasurementRound(
      id: json['id'] as String? ?? '',
      startedAt: DateTime.parse(json['started_at'] as String).toUtc(),
      profileId: (json['profile_id'] as num?)?.toInt(),
      profileLabel: json['profile_label'] as String? ?? '',
      subscriptionDomain: json['subscription_domain'] as String?,
      testUrl: json['test_url'] as String? ?? '',
      timeoutMs: (json['timeout_ms'] as num?)?.toInt() ?? 5000,
      unifiedDelay: json['unified_delay'] as bool? ?? true,
      trigger: json['trigger'] as String? ?? 'manual',
      country: json['country'] as String? ?? 'CN',
      province: json['province'] as String?,
      city: json['city'] as String?,
      isp: json['isp'] as String? ?? 'unknown',
      access: json['access'] as String? ?? 'unknown',
      nodes: [
        for (final item in rawNodes is List ? rawNodes : const [])
          if (item is Map)
            OnqNodeResult.fromJson(Map<String, Object?>.from(item)),
      ],
    );
  }

  String encode() => jsonEncode(toJson());
}
