import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'onq_models.dart';

final class OnqMeasurementStore extends ChangeNotifier {
  OnqMeasurementStore._(this._file, this._rounds);

  final File _file;
  final List<OnqMeasurementRound> _rounds;

  static Future<OnqMeasurementStore> open(Directory root) async {
    await root.create(recursive: true);
    final file = File('${root.path}/measurements.json');
    if (!await file.exists()) return OnqMeasurementStore._(file, []);
    try {
      final decoded = jsonDecode(await file.readAsString());
      final rounds = <OnqMeasurementRound>[];
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            try {
              rounds.add(
                OnqMeasurementRound.fromJson(Map<String, Object?>.from(item)),
              );
            } catch (_) {
              // Ignore one damaged local record and keep the remaining history.
            }
          }
        }
      }
      rounds.sort((a, b) => b.startedAt.compareTo(a.startedAt));
      return OnqMeasurementStore._(file, rounds);
    } catch (_) {
      return OnqMeasurementStore._(file, []);
    }
  }

  List<OnqMeasurementRound> get rounds => List.unmodifiable(_rounds);

  int get shareableRoundCount =>
      _rounds.where((round) => round.nodes.isNotEmpty).length;

  Future<void> add(OnqMeasurementRound round) async {
    _rounds.removeWhere((item) => item.id == round.id);
    _rounds.insert(0, round);
    await _write();
    notifyListeners();
  }

  Future<void> remove(String id) async {
    _rounds.removeWhere((item) => item.id == id);
    await _write();
    notifyListeners();
  }

  Future<void> clear() async {
    _rounds.clear();
    await _write();
    notifyListeners();
  }

  Future<void> _pending = Future.value();

  Future<void> _write() {
    final write = _pending.then((_) => _replaceFile());
    _pending = write.catchError((Object _) {});
    return write;
  }

  Future<void> _replaceFile() async {
    final temp = File('${_file.path}.tmp');
    await temp.writeAsString(
      jsonEncode([for (final round in _rounds) round.toJson()]),
    );
    await temp.rename(_file.path);
  }
}
