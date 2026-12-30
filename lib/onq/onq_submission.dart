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
  }) {
    if (rounds.isEmpty) {
      throw ArgumentError.value(rounds, 'rounds', 'must not be empty');
    }
    final sorted = [...rounds]
      ..sort((left, right) => left.startedAt.compareTo(right.startedAt));
    final first = sorted.first;
    final subscription = <String, Object?>{
      'source': first.subscriptionDomain == null ? 'unknown' : 'remote',
      'domain': first.subscriptionDomain,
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
      'measurements': [for (final round in sorted) _measurement(round)],
    });
  }

  static Map<String, Object?> _measurement(OnqMeasurementRound round) {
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
      'method': 'https',
      'target': _targetOf(round.testUrl),
      'timeout_ms': round.timeoutMs,
      'unified_delay': round.unifiedDelay,
      'trigger': round.trigger,
      'nodes': [for (final node in round.nodes) OnqRedactor.publicNode(node)],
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
    final value = url.toLowerCase();
    if (value.contains('cloudflare')) return 'cloudflare-204';
    if (value.contains('google')) return 'google-204';
    return 'custom';
  }
}
