import 'dart:convert';

part 'onq_service_check.dart';

enum OnqResultStatus { success, timeout, failed, error, unknown }

enum OnqOrigin {
  native('onq-native', 'native', 'concord'),
  nativeObservation('onq-native', 'native', 'concord'),
  mihomoHistory('mihomo-api', 'history', 'mihomo');

  const OnqOrigin(this.format, this.collection, this.core);
  final String format;
  final String collection;
  final String core;
}

enum OnqFailureReason {
  dns('dns_error'),
  refused('connection_refused'),
  tls('tls_error'),
  unexpectedStatus('unexpected_status'),
  network('network_error');

  const OnqFailureReason(this.code);
  final String code;
}

String onqUtc(DateTime time) =>
    "${time.toUtc().toIso8601String().split('.').first}Z";

OnqResultStatus onqResultStatusFromValue(Object? value) => switch (value) {
  'success' => OnqResultStatus.success,
  'timeout' => OnqResultStatus.timeout,
  'failed' => OnqResultStatus.failed,
  'error' => OnqResultStatus.error,
  _ => OnqResultStatus.unknown,
};

final class OnqNodeResult {
  const OnqNodeResult({
    required this.localKey,
    required this.originalName,
    required this.protocol,
    required this.status,
    this.delayMs,
    this.observedAt,
    this.failureReason,
    this.serviceChecks = const [],
  });

  final String localKey;
  final String originalName;
  final String protocol;
  final OnqResultStatus status;
  bool get hasOutcome =>
      status != OnqResultStatus.error && status != OnqResultStatus.unknown;
  final int? delayMs;
  final DateTime? observedAt;
  final OnqFailureReason? failureReason;
  final List<OnqServiceCheck> serviceChecks;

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
    observedAt: observedAt,
    failureReason: failureReason,
    serviceChecks: serviceChecks,
  );

  Map<String, Object?> toJson() => {
    'local_key': localKey,
    'original_name': originalName,
    'protocol': protocol,
    'status': status.name,
    'delay_ms': delayMs,
    if (observedAt != null)
      'observed_at': observedAt!.toUtc().toIso8601String(),
    if (serviceChecks.isNotEmpty)
      'service_checks': [for (final check in serviceChecks) check.toJson()],
    if (failureReason != null) 'failure_reason': failureReason!.code,
  };

  factory OnqNodeResult.fromJson(Map<String, Object?> json) => OnqNodeResult(
    localKey: json['local_key'] as String? ?? '',
    originalName: json['original_name'] as String? ?? '',
    protocol: json['protocol'] as String? ?? 'unknown',
    status: onqResultStatusFromValue(json['status']),
    delayMs: json['delay_ms'] as int?,
    observedAt: json['observed_at'] == null
        ? null
        : DateTime.parse(json['observed_at'] as String).toUtc(),
    serviceChecks: [
      for (final item in json['service_checks'] as List? ?? const [])
        OnqServiceCheck.fromJson(Map<String, Object?>.from(item as Map)),
    ],
    failureReason: OnqFailureReason.values
        .where((r) => r.code == json['failure_reason'])
        .firstOrNull,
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
    this.clientVersion,
    this.origin = OnqOrigin.native,
    this.country = '',
    this.networkConfirmed = false,
    this.asn,
    this.connection = 'unknown',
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
  final int? timeoutMs;
  final bool? unifiedDelay;
  final String trigger;
  final List<OnqNodeResult> nodes;
  final String? clientVersion;
  final OnqOrigin origin;
  final String country;
  final bool networkConfirmed;
  final int? asn;
  final String connection;
  bool get independent => origin != OnqOrigin.native;
  bool get hasNetwork =>
      networkConfirmed &&
      (country.isNotEmpty ||
          province != null ||
          city != null ||
          isp != 'unknown' ||
          access != 'unknown' ||
          asn != null ||
          connection != 'unknown');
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
    if (clientVersion != null) 'client_version': clientVersion,
    'origin': origin.name,
    'country': country,
    'network_confirmed': networkConfirmed,
    'asn': asn,
    'connection': connection,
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
      timeoutMs: json['timeout_ms'] as int?,
      unifiedDelay: json['unified_delay'] as bool?,
      trigger: json['trigger'] as String? ?? 'unknown',
      clientVersion: json['client_version'] as String?,
      origin: OnqOrigin.values.byName(json['origin'] as String? ?? 'native'),
      networkConfirmed: json['network_confirmed'] == true,
      country: json['country'] as String? ?? '',
      asn: json['asn'] as int?,
      connection: json['connection'] as String? ?? 'unknown',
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
