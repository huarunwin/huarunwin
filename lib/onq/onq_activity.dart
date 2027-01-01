import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onq_models.dart';

typedef OnqOffer = ({int nodes, int batches, Set<String> ids});
typedef OnqProfile = (int?, String?);
typedef OnqCacheEntry = ({String name, String protocol, int value});

extension OnqProfileOfRound on OnqMeasurementRound {
  OnqProfile get profile => (profileId, subscriptionDomain);
}

/// Ephemeral values never enter the submission builder or the history file.
class OnqLive extends ChangeNotifier {
  OnqProfile? profile;
  String label = '';
  int pending = 0;
  bool onProxies = false;
  List<OnqCacheEntry> Function()? readCache;
  Future<void> Function()? measure;
  int count = 0;

  void refresh() => notifyListeners();

  void reset() {
    profile = null;
    label = '';
    pending = count = 0;
    onProxies = false;
    readCache = null;
    measure = null;
    notifyListeners();
  }
}

const _week = Duration(days: 7);

class OnqInvitations extends ChangeNotifier {
  OnqInvitations(this._prefs);
  final SharedPreferences? _prefs;
  // Only a newly saved queue can request a dialog. Rebuilding a page or
  // restoring history must never replay the previous completion.
  final completedBatch = ValueNotifier<DateTime?>(null);
  DateTime? _lastPrompt;
  DateTime? _lastDebugBatch;
  static const _disabled = 'onq.invitation.disabled';
  static const _until = 'onq.invitation.until';
  static const _shared = 'onq.invitation.shared';
  bool get enabled => !(_prefs?.getBool(_disabled) ?? false);
  int get _last => _prefs?.getInt(_shared) ?? 0;
  int get _resume => _prefs?.getInt(_until) ?? 0;
  DateTime? get resumeAt =>
      _resume == 0 ? null : DateTime.fromMillisecondsSinceEpoch(_resume);

  Future<void> enable(bool value) async {
    if (_prefs == null) return;
    if (!await _prefs.setBool(_disabled, !value)) throw Exception();
    if (value && !await _prefs.remove(_until)) throw Exception();
    if (value) _lastPrompt = null;
    notifyListeners();
  }

  Future<void> postpone(DateTime now) async {
    if (_prefs == null) return;
    if (!await _prefs.setInt(_until, now.add(_week).millisecondsSinceEpoch)) {
      throw Exception();
    }
    notifyListeners();
  }

  Future<void> submitted(DateTime now) async {
    if (_prefs == null) return;
    await _prefs.setInt(_shared, now.millisecondsSinceEpoch);
    notifyListeners();
  }

  // One manual queue may have several targets. Count distinct nodes once
  // within a queue and never combine different subscriptions.
  OnqOffer? invitation(
    List<OnqMeasurementRound> history,
    OnqProfile? profile,
    bool Function(OnqNodeResult) available,
    DateTime now, {
    DateTime? completed,
  }) {
    if (_prefs == null ||
        !enabled ||
        profile == null ||
        now.millisecondsSinceEpoch < _resume) {
      return null;
    }
    final last = _last;
    final groups = <DateTime, List<OnqMeasurementRound>>{};
    for (final r in history) {
      if (r.profile == profile &&
          !r.independent &&
          r.trigger == 'manual' &&
          r.startedAt.millisecondsSinceEpoch > last) {
        (groups[r.startedAt] ??= []).add(r);
      }
    }
    final ids = <String>{};
    final names = <(String, String)>{};
    var batches = 0;
    var large = false;
    var includesCompletion = completed == null;
    for (final rounds in groups.values) {
      final keys = {
        for (final r in rounds)
          for (final n in r.nodes)
            if (available(n)) (n.originalName, n.protocol),
      };
      if (keys.length < 2) continue;
      if (rounds.first.startedAt == completed) includesCompletion = true;
      batches++;
      if (keys.length >= 10) large = true;
      ids.addAll(rounds.where((r) => r.nodes.any(available)).map((r) => r.id));
      names.addAll(keys);
    }
    final weekly =
        last > 0 && now.millisecondsSinceEpoch - last >= _week.inMilliseconds;
    if (!includesCompletion ||
        batches == 0 ||
        !(batches >= 3 || (last == 0 && large) || weekly)) {
      return null;
    }
    return (nodes: names.length, batches: batches, ids: ids);
  }

  OnqOffer? takePrompt(
    List<OnqMeasurementRound> history,
    OnqProfile? profile,
    bool Function(OnqNodeResult) available,
    DateTime now, {
    bool debugEveryBatch = kDebugMode,
  }) {
    final completed = completedBatch.value;
    if (completed == null) return null;
    if (debugEveryBatch) {
      // Both the dashboard and the quality page can observe one completion.
      // Only offer the new queue, without changing the normal reminder state.
      if (profile == null || completed == _lastDebugBatch) return null;
      final ids = <String>{};
      final nodes = <(String, String)>{};
      for (final round in history) {
        if (round.startedAt != completed ||
            round.profile != profile ||
            round.independent ||
            round.trigger != 'manual') {
          continue;
        }
        for (final node in round.nodes.where(available)) {
          ids.add(round.id);
          nodes.add((node.originalName, node.protocol));
        }
      }
      if (ids.isEmpty) return null;
      _lastDebugBatch = completed;
      return (nodes: nodes.length, batches: 1, ids: ids);
    }
    if (_lastPrompt case final previous?) {
      if (now.difference(previous) < const Duration(days: 1)) return null;
    }
    final offer = invitation(
      history,
      profile,
      available,
      now,
      completed: completed,
    );
    if (offer != null) _lastPrompt = now;
    return offer;
  }
}
