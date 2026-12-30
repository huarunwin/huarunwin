import 'dart:convert';

import 'onq_models.dart';
import 'onq_redactor.dart';

/// Builds the exact JSON object that is shown to the user and sent to ONQ.
///
/// Keeping this separate from the page makes it possible to test the public
/// projection without constructing Flutter widgets.
final class OnqSubmission {
  const OnqSubmission(this.payload);

  final Map<String, Object?> payload;

  String get prettyJson => const JsonEncoder.withIndent('  ').convert(payload);

  String get issueBody => '```json\n$prettyJson\n```';

  String get issueTitle {
    final measurements = payload['measurements'];
    final first = measurements is List && measurements.isNotEmpty
        ? measurements.first
        : null;
    final time = first is Map ? first['time'] : null;
    final date = time is String && time.length >= 10
        ? time.substring(0, 10)
        : 'unknown-date';
    return '[Measurement] airport | $date';
  }
}

final class OnqSubmissionBuilder {
  const OnqSubmissionBuilder._();

  static OnqSubmission fromRounds(
    List<OnqMeasurementRound> rounds, {
    String clientVersion = '0.11.0',
    String platform = 'unknown',
    Set<OnqNodeResult>? selected,
    bool includeDomain = true,
  }) {
    if (rounds.isEmpty) {
      throw ArgumentError.value(rounds, 'rounds', 'must not be empty');
    }
    final sorted = [
      for (final round in rounds)
        if (round.nodes.any((node) => selected?.contains(node) ?? true)) round,
    ]..sort((left, right) => left.startedAt.compareTo(right.startedAt));
    if (sorted.isEmpty) throw ArgumentError('No selected node results');
    final first = sorted.first;
    if (sorted.any(
      (r) =>
          r.profileId != first.profileId ||
          r.subscriptionDomain != first.subscriptionDomain,
    )) {
      throw ArgumentError('Cannot mix subscriptions');
    }
    final domain = includeDomain
        ? OnqRedactor.safeDomain(first.subscriptionDomain)
        : null;
    final subscription = <String, Object?>{
      'source': domain == null ? 'unknown' : 'remote',
      'domain': domain,
    };
    return OnqSubmission({
      'version': '1.0',
      'type': 'airport',
      'client': {
        'name': 'huarunwin',
        'version': clientVersion,
        'platform': platform,
        'core': 'concord',
      },
      'subscription': subscription,
      'measurements': [
        for (final round in sorted) _measurement(round, selected),
      ],
    });
  }

  static Map<String, Object?> _measurement(
    OnqMeasurementRound round,
    Set<OnqNodeResult>? selected,
  ) {
    final network = <String, Object?>{
      'country': round.country,
      'isp': round.isp,
      'access': round.access,
      if (round.province case final province? when province.isNotEmpty)
        'province': province,
      if (round.city case final city? when city.isNotEmpty) 'city': city,
    };
    return {
      'time': _secondPrecisionUtc(round.startedAt),
      'network': network,
      'method': Uri.tryParse(round.testUrl)?.scheme == 'http'
          ? 'http'
          : 'https',
      'target': _targetOf(round.testUrl),
      'timeout_ms': round.timeoutMs,
      'unified_delay': round.unifiedDelay,
      'trigger': round.trigger,
      'nodes': [
        for (final node in round.nodes)
          if (selected?.contains(node) ?? true) OnqRedactor.publicNode(node),
      ],
    };
  }

  static String _secondPrecisionUtc(DateTime value) {
    final utc = value.toUtc();
    final second = DateTime.utc(
      utc.year,
      utc.month,
      utc.day,
      utc.hour,
      utc.minute,
      utc.second,
    );
    return second.toIso8601String().replaceFirst('.000Z', 'Z');
  }

  static String _targetOf(String url) {
    return switch (url) {
      'https://cp.cloudflare.com/generate_204' => 'cloudflare-204',
      'https://www.gstatic.com/generate_204' => 'google-204',
      _ => 'custom',
    };
  }
}
