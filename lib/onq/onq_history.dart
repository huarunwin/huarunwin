import 'onq_models.dart';

enum OnqHistoryKind {
  manual('手动测速'),
  delays('独立延迟'),
  services('服务检测');

  const OnqHistoryKind(this.label);
  final String label;

  static OnqHistoryKind of(OnqMeasurementRound round) {
    if (round.nodes.any((n) => n.serviceChecks.isNotEmpty)) return services;
    return round.independent ? delays : manual;
  }
}

enum OnqRange {
  latest('最近一轮'),
  hour('1 小时'),
  day('24 小时'),
  week('7 天'),
  custom('自定义');

  const OnqRange(this.label);
  final String label;

  Set<String> select(
    List<OnqMeasurementRound> history,
    DateTime now, {
    OnqHistoryKind kind = OnqHistoryKind.manual,
    DateTime? start,
    DateTime? end,
  }) {
    final first = history
        .where((r) => OnqHistoryKind.of(r) == kind)
        .firstOrNull;
    if (first == null) return {};
    if (this == latest) {
      // A single manual queue can be split by target and test parameters.
      if (kind != OnqHistoryKind.manual) return {first.id};
      return {
        for (final r in history)
          if (OnqHistoryKind.of(r) == kind &&
              r.startedAt == first.startedAt &&
              r.profileId == first.profileId &&
              r.subscriptionDomain == first.subscriptionDomain)
            r.id,
      };
    }
    final from = switch (this) {
      hour => now.subtract(const Duration(hours: 1)),
      day => now.subtract(const Duration(days: 1)),
      week => now.subtract(const Duration(days: 7)),
      _ => start!,
    };
    final until = end ?? now;
    return {
      for (final round in history)
        if (OnqHistoryKind.of(round) == kind &&
            round.profileId == first.profileId &&
            round.subscriptionDomain == first.subscriptionDomain &&
            !round.startedAt.isBefore(from) &&
            round.startedAt.isBefore(until))
          round.id,
    };
  }
}

class OnqDelayStats {
  OnqDelayStats(Iterable<OnqNodeResult> results) {
    final values = <int>[];
    for (final node in results) {
      if (node.serviceChecks.isNotEmpty &&
          node.status == OnqResultStatus.unknown) {
        continue;
      }
      (nodes[node.localKey.startsWith('v2:') ? node.localKey : node] ??= [])
          .add(node);
      if (!node.hasOutcome) {
        unknown++;
        continue;
      }
      valid++;
      if (node.status == OnqResultStatus.success && node.delayMs != null) {
        values.add(node.delayMs!);
      }
    }
    success = values.length;
    if (success > 0) {
      values.sort();
      median = (values[(success - 1) ~/ 2] + values[success ~/ 2]) / 2;
    }
  }
  final nodes = <Object, List<OnqNodeResult>>{};
  int success = 0, valid = 0, unknown = 0;
  num? median;
  String get rate =>
      valid == 0 ? '—' : '${(success * 100 / valid).toStringAsFixed(1)}%';
}

/// A local summary of retained measurements, not a count of GitHub posts.
/// Use the same name/protocol pair as invitations, never a redacted label.
class OnqShareHistory {
  OnqShareHistory(
    Iterable<OnqMeasurementRound> rounds,
    int? Function(OnqNodeResult) issue,
  ) {
    final names = <(String, String)>{};
    for (final round in rounds) {
      for (final node in round.nodes) {
        final number = issue(node);
        if (number == null) continue;
        (groups[number] ??= {}).add(round);
        counts[number] = (counts[number] ?? 0) + 1;
        if (number <= 0) continue;
        records++;
        names.add((node.originalName, node.protocol));
      }
    }
    nodes = names.length;
  }

  final groups = <int, Set<OnqMeasurementRound>>{};
  final counts = <int, int>{};
  int records = 0;
  late final int nodes;

  String get summary => '累计分享 $records 条记录，覆盖 $nodes 个节点';
}
