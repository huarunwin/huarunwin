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
    final first = (payload['measurements'] as List).first as Map;
    final date = OnqSubmissionBuilder.groupTime(first);
    return '[Measurement] airport | ${date.substring(0, 10)}';
  }
}

final class OnqBatch {
  const OnqBatch._(this.submission, this.results);
  final OnqSubmission submission;
  final Set<OnqNodeResult> results;
}

final class OnqSubmissionBuilder {
  const OnqSubmissionBuilder._();

  static List<OnqBatch> batches(
    List<OnqMeasurementRound> rounds, {
    required String platform,
    required String uploaderVersion,
    required Set<OnqNodeResult> selected,
    required bool includeDomain,
    int maxBytes = 60000,
  }) {
    final sorted = [...rounds]
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final output = <OnqBatch>[];
    final chunk = <OnqMeasurementRound>[];
    var size = 0;
    OnqSubmission build(List<OnqMeasurementRound> input) => fromRounds(
      input,
      selected: selected,
      platform: platform,
      includeDomain: includeDomain,
      uploaderVersion: uploaderVersion,
    );
    void flush() {
      if (chunk.isEmpty) return;
      final submission = build(chunk);
      if (utf8.encode(submission.issueBody).length > maxBytes) {
        throw const FormatException('单轮正文过长，请减少选择的节点。');
      }
      output.add(
        OnqBatch._(
          submission,
          Set.unmodifiable(
            chunk.expand((r) => r.nodes).where(selected.contains),
          ),
        ),
      );
      size = 0;
      chunk.clear();
    }

    for (final round in sorted) {
      if (!round.nodes.any(selected.contains)) continue;
      final one = build([round]);
      final bytes = utf8.encode(one.issueBody).length;
      if (bytes > maxBytes) throw const FormatException('单轮正文过长，请减少选择的节点。');
      if (chunk.isNotEmpty &&
          (size + bytes > maxBytes ||
              chunk.first.origin != round.origin ||
              chunk.first.clientVersion != round.clientVersion ||
              chunk.first.subscriptionDomain != round.subscriptionDomain ||
              chunk.first.profileId != round.profileId)) {
        flush();
      }
      size += bytes;
      chunk.add(round);
    }
    flush();
    if (output.isEmpty) throw const FormatException('没有可提交的记录。');
    return output;
  }

  static OnqSubmission fromRounds(
    List<OnqMeasurementRound> rounds, {
    required String uploaderVersion,
    String platform = 'unknown',
    Set<OnqNodeResult>? selected,
    bool includeDomain = false,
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
          r.origin != first.origin ||
          r.clientVersion != first.clientVersion ||
          r.profileId != first.profileId ||
          r.subscriptionDomain != first.subscriptionDomain,
    )) {
      throw const FormatException('不同来源、版本或订阅必须分开提交。');
    }
    final domain = includeDomain
        ? OnqRedactor.safeDomain(first.subscriptionDomain)
        : null;
    final subscription = <String, Object?>{
      'source': domain == null ? 'unknown' : 'remote',
      'domain': domain,
    };
    if (!_version.hasMatch(uploaderVersion) ||
        uploaderVersion.length > 32 ||
        !{
          'android',
          'ios',
          'macos',
          'windows',
          'linux',
          'unknown',
        }.contains(platform)) {
      throw const FormatException('无法确认上传工具版本或平台。');
    }
    final groups = [for (final round in sorted) _measurement(round, selected)]
      ..sort((a, b) => groupTime(a).compareTo(groupTime(b)));
    final origin = first.origin;
    return OnqSubmission({
      'version': '1.1',
      'type': 'airport',
      if (origin != OnqOrigin.mihomoHistory)
        'client': {
          'name': 'huarunwin',
          if (first.clientVersion case final version?
              when version.length <= 32 && _version.hasMatch(version))
            'version': version,
          'platform': platform,
        },
      'core': {'name': origin.core},
      'uploader': {'name': 'huarunwin', 'version': uploaderVersion},
      'source': {'format': origin.format, 'collection': origin.collection},
      'subscription': subscription,
      'measurements': groups,
    });
  }

  static final _version = RegExp(r'^[0-9]+([.][0-9]+){1,3}(-[a-zA-Z0-9.]+)?$');

  static String groupTime(Map group) =>
      (group['time'] ?? ((group['nodes'] as List).first as Map)['observed_at'])
          as String;

  static Map<String, Object?> _measurement(
    OnqMeasurementRound round,
    Set<OnqNodeResult>? selected,
  ) {
    final nodes = round.nodes
        .where((n) => selected?.contains(n) ?? true)
        .toList();
    if ((round.timeoutMs ?? 1) <= 0 ||
        !{'manual', 'health_check', 'unknown'}.contains(round.trigger) ||
        nodes.any(
          (n) =>
              (n.status == OnqResultStatus.success && (n.delayMs ?? 0) <= 0) ||
              (round.independent && n.observedAt == null) ||
              (!round.independent &&
                  n.observedAt?.isBefore(round.startedAt) == true),
        )) {
      throw const FormatException('请核对测速时间、参数和节点结果。');
    }
    if (round.independent) {
      nodes.sort((a, b) => a.observedAt!.compareTo(b.observedAt!));
    }
    final uri = Uri.tryParse(round.testUrl);
    // Passive observations keep only the scheme for nonstandard targets.
    final custom =
        round.origin == OnqOrigin.nativeObservation &&
        const {'http:', 'https:'}.contains(round.testUrl);
    final known =
        uri != null &&
        {'http', 'https'}.contains(uri.scheme) &&
        (custom || uri.host.isNotEmpty);
    return {
      'grouping': round.independent ? 'independent' : 'round',
      if (!round.independent) 'time': onqUtc(round.startedAt),
      if (round.hasNetwork) 'network': _network(round),
      'method': known ? uri.scheme : 'unknown',
      'target': known ? _targetOf(round.testUrl) : 'unknown',
      if (round.timeoutMs != null) 'timeout_ms': round.timeoutMs,
      if (round.unifiedDelay != null) 'unified_delay': round.unifiedDelay,
      'trigger': round.trigger,
      'nodes': [for (final node in nodes) OnqRedactor.publicNode(node)],
    };
  }

  static Map<String, Object?> _network(OnqMeasurementRound round) {
    if ((round.country.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}$').hasMatch(round.country)) ||
        !{
          'fixed',
          'cellular',
          'datacenter',
          'unknown',
        }.contains(round.access) ||
        !{
          'wifi',
          'ethernet',
          'cellular',
          'other',
          'unknown',
        }.contains(round.connection) ||
        (round.asn != null && (round.asn! < 1 || round.asn! > 4294967295)) ||
        !{'电信', '移动', '联通', '广电', '教育网', 'unknown'}.contains(round.isp) ||
        [
          round.province,
          round.city,
        ].any((s) => s != null && !RegExp(r'^[一-龥]{2,12}$').hasMatch(s))) {
      throw const FormatException('请返回核对该轮网络条件。');
    }
    return {
      'source': 'user_confirmed',
      if (round.country.isNotEmpty) 'country': round.country,
      'isp': round.isp,
      'access': round.access,
      if (round.asn != null) 'asn': round.asn,
      if (round.connection != 'unknown') 'connection': round.connection,
      if (round.province != null) 'province': round.province,
      if (round.city != null) 'city': round.city,
    };
  }

  static String _targetOf(String url) {
    return switch (url) {
      'https://cp.cloudflare.com/generate_204' => 'cloudflare-204',
      'https://www.gstatic.com/generate_204' => 'google-204',
      _ => 'custom',
    };
  }
}
