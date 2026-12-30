import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';

class InstalledApplication {
  const InstalledApplication({
    this.path = '',
    this.bundleIdentifier = '',
    this.packageName,
    this.uninstallId,
    this.installLocation = '',
    this.publisher = '',
    required this.version,
    required this.names,
  });

  final String path, bundleIdentifier, version;
  final String? packageName, uninstallId;
  final String installLocation, publisher;
  final List<String> names;

  factory InstalledApplication.fromMap(Map<Object?, Object?> map) =>
      InstalledApplication(
        path: map['path'] as String? ?? '',
        bundleIdentifier: map['bundleIdentifier'] as String? ?? '',
        packageName: map['packageName'] as String?,
        uninstallId: map['uninstallId'] as String?,
        installLocation: map['installLocation'] as String? ?? '',
        publisher: map['publisher'] as String? ?? '',
        version: map['version'] as String? ?? '',
        names: List<String>.from(map['names'] as List),
      );
}

class InstalledApplications extends ChangeNotifier {
  InstalledApplications(this.load, {this.preferences});

  final Future<List<InstalledApplication>> Function() load;
  final SharedPreferences? preferences;
  List<InstalledApplication>? _snapshot;
  Future<List<InstalledApplication>>? _pending;
  int _generation = 0;

  void invalidate() {
    _generation++;
    _snapshot = null;
    _pending = null;
    notifyListeners();
  }

  Future<List<InstalledApplication>> read({bool refresh = false}) {
    if (_pending case final pending?) return pending;
    if (!refresh && _snapshot != null) return Future.value(_snapshot!);
    final generation = _generation;
    final request = load()
        .then((apps) {
          if (generation == _generation) _snapshot = apps;
          return apps;
        })
        .whenComplete(() {
          if (generation == _generation) _pending = null;
        });
    _pending = request;
    return request;
  }

  Future<InstalledApplication?> find(
    CatalogApp app, {
    String platform = 'macOS',
    bool refresh = false,
  }) async {
    final matches = await findAll(app, platform: platform, refresh: refresh);
    return matches.length == 1 ? matches.single : null;
  }

  Future<List<InstalledApplication>> findAll(
    CatalogApp app, {
    String platform = 'macOS',
    bool refresh = false,
  }) async {
    if (!app.supportsLibrary ||
        app.unavailable ||
        !['macOS', 'Android', 'Windows', 'Linux'].contains(platform) ||
        !app.platforms.contains(platform)) {
      return const [];
    }
    final names = {
      if (app.name.trim().isNotEmpty) app.name.trim().toLowerCase(),
      if (app.alias.trim().isNotEmpty) app.alias.trim().toLowerCase(),
    };
    final snapshot = await read(refresh: refresh);
    if (platform == 'Windows') {
      return _findWindows(app.key, names, snapshot);
    }
    return snapshot
        .where(
          (candidate) =>
              (platform == 'Android'
                  ? candidate.packageName?.isNotEmpty == true
                  : platform == 'macOS'
                  ? candidate.bundleIdentifier.isNotEmpty
                  : candidate.uninstallId?.isNotEmpty == true) &&
              candidate.names.any(
                (name) => names.contains(name.trim().toLowerCase()),
              ),
        )
        .toList();
  }

  Future<List<InstalledApplication>> _findWindows(
    String appKey,
    Set<String> names,
    List<InstalledApplication> snapshot,
  ) async {
    final key = 'windows.installations.$appKey';
    final saved = preferences?.getStringList(key) ?? const <String>[];
    final bindings = <String>[];
    final matches = <InstalledApplication>[];
    for (final candidate in snapshot) {
      final id = candidate.uninstallId;
      if (id == null || id.isEmpty) continue;
      final nameMatches = candidate.names.any(
        (name) => _matchesWindowsName(names, name, candidate.version),
      );
      if (!nameMatches && saved.isEmpty) continue;
      final location = candidate.installLocation.trim();
      // The directory corroborates a registration across display-name changes.
      // It is never a launch path. Only live registrations can match.
      final binding = p.windows.isAbsolute(location)
          ? jsonEncode([
              id.toLowerCase(),
              p.windows.normalize(location).toLowerCase(),
              candidate.publisher.trim().toLowerCase(),
            ])
          : null;
      if (nameMatches || binding != null && saved.contains(binding)) {
        matches.add(candidate);
        if (binding != null) bindings.add(binding);
      }
    }
    bindings.sort();
    if (preferences != null &&
        identical(_snapshot, snapshot) &&
        !listEquals(saved, bindings)) {
      // Registration discovery still works if the optional cache is unwritable.
      try {
        if (bindings.isEmpty) {
          await preferences!.remove(key);
        } else {
          await preferences!.setStringList(key, bindings);
        }
      } on Exception {
        // The next scan can rediscover the application from its registered name.
      }
    }
    return matches;
  }

  static bool _matchesWindowsName(
    Set<String> names,
    String name,
    String version,
  ) {
    final label = name.trim().toLowerCase();
    if (names.contains(label)) return true;
    final registered = version.trim().toLowerCase();
    if (registered.isEmpty || !label.endsWith(registered)) return false;
    if (_Version.parse(registered) == null) return false;
    final prefix = label.substring(0, label.length - registered.length);
    final marker = RegExp(r'\s+(?:版本\s*|version\s+|v)$').firstMatch(prefix);
    return marker != null && names.contains(prefix.substring(0, marker.start));
  }
}

bool hasNewerVersion(String installed, String available) {
  final current = _Version.parse(installed);
  final published = _Version.parse(available);
  return current != null &&
      published != null &&
      published.compareTo(current) > 0;
}

class _Version implements Comparable<_Version> {
  const _Version(this.numbers, this.prerelease);

  final List<int> numbers;
  final List<String> prerelease;

  static _Version? parse(String value) {
    final match = RegExp(
      r'^[vV]?(\d+(?:\.\d+)*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$',
    ).firstMatch(value.trim());
    if (match == null) return null;
    final parts = match.group(1)!.split('.').map(int.tryParse).toList();
    if (parts.any((part) => part == null)) return null;
    return _Version(parts.cast<int>(), match.group(2)?.split('.') ?? const []);
  }

  @override
  int compareTo(_Version other) {
    final length = numbers.length > other.numbers.length
        ? numbers.length
        : other.numbers.length;
    for (var index = 0; index < length; index++) {
      final comparison = (index < numbers.length ? numbers[index] : 0)
          .compareTo(index < other.numbers.length ? other.numbers[index] : 0);
      if (comparison != 0) return comparison;
    }
    if (prerelease.isEmpty || other.prerelease.isEmpty) {
      return prerelease.isEmpty == other.prerelease.isEmpty
          ? 0
          : prerelease.isEmpty
          ? 1
          : -1;
    }
    for (var index = 0; index < prerelease.length; index++) {
      if (index >= other.prerelease.length) return 1;
      final left = prerelease[index], right = other.prerelease[index];
      if (left == right) continue;
      final leftNumber = int.tryParse(left), rightNumber = int.tryParse(right);
      if (leftNumber != null && rightNumber != null) {
        return leftNumber.compareTo(rightNumber);
      }
      if (leftNumber != null || rightNumber != null) {
        return leftNumber != null ? -1 : 1;
      }
      return left.compareTo(right);
    }
    return prerelease.length.compareTo(other.prerelease.length);
  }
}
