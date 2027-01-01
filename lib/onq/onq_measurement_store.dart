import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onq_activity.dart';
import 'onq_github_client.dart';
import 'onq_models.dart';
import 'onq_submission.dart';

final class OnqMeasurementStore extends ChangeNotifier {
  OnqMeasurementStore._(this._file, SharedPreferences? prefs)
    : invitations = OnqInvitations(prefs);
  final OnqLive live = OnqLive();
  final OnqInvitations invitations;

  void _shared() {
    // A preference failure must not alter the outcome of a published Issue.
    unawaited(invitations.submitted(DateTime.now()).catchError((Object _) {}));
  }

  final File _file;
  File get _optIn => File('${_file.parent.path}/record-observations');
  bool _recordObservations = false;
  bool get recordObservations => _recordObservations;

  Future<void> setRecordObservations(bool enabled) async {
    if (enabled) {
      await _optIn.create();
    } else if (await _optIn.exists()) {
      await _optIn.delete();
    }
    _recordObservations = enabled;
    notifyListeners();
  }

  static const observationLimit = 100;
  final List<OnqMeasurementRound> _rounds = [];
  // Each result belongs to one immutable historical snapshot. The same name or
  // local selection key in another round does not identify the same result.
  final _receipts = <OnqNodeResult, int>{};
  final _sending = <OnqNodeResult>{};
  bool _missingRound = false;
  bool get missingRound => _missingRound;
  bool _unreadable = false;
  void reportMissingRound() {
    _missingRound = true;
    notifyListeners();
  }

  static Future<OnqMeasurementStore> open(
    Directory root, {
    SharedPreferences? preferences,
  }) async {
    final file = File('${root.path}/measurements.json');
    final store = OnqMeasurementStore._(file, preferences);
    try {
      await root.create(recursive: true);
      store._recordObservations = await store._optIn.exists();
      if (!await file.exists()) return store;
      final decoded = jsonDecode(await file.readAsString()) as List;
      final ids = <String>{};
      for (final entry in decoded) {
        try {
          final row = Map<String, Object?>.from(entry as Map);
          final round = OnqMeasurementRound.fromJson(row);
          final raw = row['nodes'] as List;
          if (round.id.isEmpty ||
              raw.length != round.nodes.length ||
              !ids.add(round.id)) {
            throw const FormatException();
          }
          for (var i = 0; i < raw.length; i++) {
            final receipt = raw[i]['onq_issue'];
            if (receipt != null) {
              store._receipts[round.nodes[i]] = receipt is int && receipt > 0
                  ? receipt
                  : 0;
            }
          }
          store._rounds.add(round);
        } on Object {
          store._missingRound = true;
        }
      }
      store._rounds.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    } on Object {
      store._missingRound = true;
      store._unreadable = true;
    }
    return store;
  }

  List<OnqMeasurementRound> get rounds => List.unmodifiable(_rounds);
  int? issue(OnqNodeResult node) => _receipts[node];
  bool available(OnqNodeResult node) => !_receipts.containsKey(node);
  bool unresolved(OnqNodeResult node) =>
      issue(node) == 0 && !_sending.contains(node);
  int get shareableRoundCount =>
      _rounds.where((r) => r.nodes.any(available)).length;

  Future<void> add(OnqMeasurementRound round) => _change(() {
    if (_rounds.any((r) => r.id == round.id)) {
      throw StateError('Duplicate measurement');
    }
    _rounds.insert(0, round);
    _rounds.sort((a, b) => b.startedAt.compareTo(a.startedAt));
  });

  // A burst of core events should cause one file write. Never evict a
  // manual round or an observation awaiting a GitHub receipt.
  Future<void> addObservations(List<OnqMeasurementRound> observations) =>
      _change(() {
        if (!_recordObservations) return;
        final ids = _rounds.map((r) => r.id).toSet();
        for (final round in observations) {
          if (round.origin != OnqOrigin.nativeObservation ||
              !ids.add(round.id)) {
            throw StateError('Invalid observation');
          }
        }
        _rounds.addAll(observations);
        _rounds.sort((a, b) => b.startedAt.compareTo(a.startedAt));
        var kept = 0;
        _rounds.removeWhere((round) {
          if (round.origin != OnqOrigin.nativeObservation ||
              round.nodes.any((node) => issue(node) == 0) ||
              ++kept <= observationLimit) {
            return false;
          }
          round.nodes.forEach(_receipts.remove);
          return true;
        });
      });

  Future<void> correctNetwork(
    OnqMeasurementRound round,
    Map<String, Object?> fields,
  ) => _change(() {
    final index = _rounds.indexOf(round);
    if (index < 0 || round.nodes.any(_sending.contains)) {
      throw StateError('Record changed');
    }
    final replacement = OnqMeasurementRound.fromJson({
      ...round.toJson(),
      'network_confirmed': true,
      for (final key in [
        'country',
        'province',
        'city',
        'isp',
        'access',
        'connection',
        'asn',
      ])
        key: fields[key],
    });
    for (var i = 0; i < round.nodes.length; i++) {
      final receipt = _receipts.remove(round.nodes[i]);
      if (receipt != null) _receipts[replacement.nodes[i]] = receipt;
    }
    _rounds[index] = replacement;
  });

  Future<void> remove(String id) => _change(() {
    final removed = _rounds
        .where((r) => r.id == id)
        .expand((r) => r.nodes)
        .toList();
    if (removed.any(_sending.contains)) {
      throw StateError('Submission in progress');
    }
    _receipts.removeWhere((node, _) => removed.contains(node));
    _rounds.removeWhere((round) => round.id == id);
  });

  Future<void> clear() => _change(() {
    if (_sending.isNotEmpty) throw StateError('Submission in progress');
    _rounds.clear();
    _receipts.clear();
  });

  Future<void> resolve(Set<OnqNodeResult> nodes, int? number) async {
    await _change(() {
      if (!nodes.every(unresolved) || (number != null && number <= 0)) {
        throw StateError('Invalid receipt');
      }
      for (final node in nodes) {
        if (number == null) {
          _receipts.remove(node);
        } else {
          _receipts[node] = number;
        }
      }
    });
    if (number != null) _shared();
  }

  Future<OnqGithubIssue> publish(
    OnqBatch batch,
    OnqGithubClient client,
    String token, {
    bool allowRepeat = false,
  }) async {
    final nodes = batch.results;
    final original = <OnqNodeResult, int>{};
    await _change(() {
      final stored = _rounds.expand((round) => round.nodes).toSet();
      if (nodes.isEmpty ||
          !stored.containsAll(nodes) ||
          nodes.any(
            (node) => issue(node) == 0 || (!allowRepeat && !available(node)),
          )) {
        throw const OnqGithubError('记录状态已变化，请返回重新选择。');
      }
      for (final node in nodes) {
        if (issue(node) case final number?) original[node] = number;
        _receipts[node] = 0;
      }
      _sending.addAll(nodes);
    });
    try {
      final issue = await client.createIssue(
        title: batch.submission.issueTitle,
        body: batch.submission.issueBody,
        token: token,
      );
      await _change(() {
        for (final node in nodes) {
          _receipts[node] = issue.number;
        }
      });
      _shared();
      return issue;
    } on OnqGithubError {
      await _change(() {
        _receipts.removeWhere((key, _) => nodes.contains(key));
        _receipts.addAll(original);
      });
      rethrow;
    } on Object {
      throw const OnqGithubSubmissionUnknown();
    } finally {
      _sending.removeAll(nodes);
      notifyListeners();
    }
  }

  Future<void> _pending = Future.value();
  Future<void> _change(void Function() change) {
    final operation = _pending.then((_) async {
      if (_unreadable) throw const FileSystemException('Cannot read history');
      final previous = [..._rounds];
      final receipts = {..._receipts};
      final sending = {..._sending};
      try {
        change();
        final temp = File('${_file.path}.tmp');
        final rows = _rounds.map((round) {
          final row = round.toJson();
          final nodes = row['nodes'] as List;
          for (var i = 0; i < nodes.length; i++) {
            final number = issue(round.nodes[i]);
            if (number != null) nodes[i]['onq_issue'] = number;
          }
          return row;
        }).toList();
        await temp.writeAsString(jsonEncode(rows), flush: true);
        await temp.rename(_file.path);
      } catch (_) {
        _rounds
          ..clear()
          ..addAll(previous);
        _receipts
          ..clear()
          ..addAll(receipts);
        _sending
          ..clear()
          ..addAll(sending);
        rethrow;
      }
      notifyListeners();
    });
    _pending = operation.catchError((Object _) {});
    return operation;
  }
}
