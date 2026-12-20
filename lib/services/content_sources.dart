import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'github_acceleration.dart';

enum ContentSourceMode {
  automatic('自动'),
  website('华润赢网站'),
  pages('GitHub Pages'),
  github('GitHub 镜像'),
  ghproxy('GH-Proxy'),
  jsdelivr('jsDelivr 镜像');

  const ContentSourceMode(this.label);
  final String label;
}

enum ContentOrigin {
  website('华润赢网站'),
  pages('GitHub Pages'),
  github('GitHub 镜像'),
  jsdelivr('jsDelivr 镜像');

  const ContentOrigin(this.label);
  final String label;
}

typedef ContentSourceRequest = ({
  int revision,
  int selection,
  List<ContentOrigin> candidates,
});

/// Transport choices never replace the original URLs in parsed content.
class ContentSources extends ChangeNotifier {
  static const mirrorRepository = 'huarunwin/huarunwin-static';
  static const mirrorBranch = 'main';
  static const fallbackDuration = Duration(hours: 2);
  static const _modeKey = 'contentSourceMode';
  SharedPreferences? _preferences;
  ContentSourceMode mode = ContentSourceMode.automatic;
  ContentOrigin _lastSuccessful = ContentOrigin.website;
  DateTime? _fallbackStartedAt;
  int _selection = 0;
  Future<void>? _stateWrite;
  bool hasSuccessfulSource = false;
  int revision = 0;
  VoidCallback? onRetryPrimary;
  ValueChanged<bool>? onSelectionChanged;

  GitHubAccessMode get githubMode => switch (mode) {
    ContentSourceMode.github => GitHubAccessMode.direct,
    ContentSourceMode.ghproxy => GitHubAccessMode.proxy,
    _ => GitHubAccessMode.automatic,
  };

  ContentOrigin get active => switch (mode) {
    ContentSourceMode.automatic => _lastSuccessful,
    ContentSourceMode.website => ContentOrigin.website,
    ContentSourceMode.pages => ContentOrigin.pages,
    ContentSourceMode.github ||
    ContentSourceMode.ghproxy => ContentOrigin.github,
    ContentSourceMode.jsdelivr => ContentOrigin.jsdelivr,
  };

  // Images and cached content keep the last working source until HTML succeeds.
  List<ContentOrigin> get candidates => _candidates(active);

  List<ContentOrigin> _candidates(ContentOrigin preferred) => [
    preferred,
    if (mode == ContentSourceMode.automatic)
      for (final origin in ContentOrigin.values)
        if (origin != preferred) origin,
  ];

  ContentSourceRequest beginRequest() {
    if (mode == ContentSourceMode.automatic && _fallbackStartedAt != null) {
      final elapsed = DateTime.now().toUtc().difference(_fallbackStartedAt!);
      if (elapsed.isNegative || elapsed >= fallbackDuration) {
        _fallbackStartedAt = null;
        _selection++;
        unawaited(_persistState());
      }
    }
    return (
      revision: revision,
      selection: _selection,
      candidates: _candidates(
        mode == ContentSourceMode.automatic && _fallbackStartedAt == null
            ? ContentOrigin.website
            : active,
      ),
    );
  }

  /// Called once per user refresh, before its catalog and detail requests.
  void retryPrimary() {
    onRetryPrimary?.call();
    if (mode != ContentSourceMode.automatic) return;
    _fallbackStartedAt = null;
    _selection++;
    unawaited(_persistState());
  }

  Future<void> reload() async {
    final preferences = _preferences;
    if (preferences == null) return;
    final selection = _selection;
    await _stateWrite;
    await preferences.reload();
    // Settings may be refreshed while another request chooses a new source.
    if (selection == _selection) restore(preferences, notify: true);
  }

  @override
  void dispose() {
    _selection++;
    revision++;
    super.dispose();
  }

  void restore(SharedPreferences preferences, {bool notify = false}) {
    _preferences = preferences;
    final savedMode = preferences.getString(_modeKey);
    var nextMode =
        ContentSourceMode.values
            .where(
              (value) =>
                  value.name ==
                  (savedMode ?? preferences.getString('contentSource')),
            )
            .firstOrNull ??
        ContentSourceMode.automatic;
    // The unified choice takes precedence over both legacy preferences.
    if (savedMode == null &&
        (nextMode == ContentSourceMode.automatic ||
            nextMode == ContentSourceMode.github)) {
      try {
        final stored = preferences.get('githubAcceleration');
        final legacy = stored is String ? jsonDecode(stored) : null;
        if (legacy is Map && legacy['mode'] == 'proxy') {
          nextMode = ContentSourceMode.ghproxy;
        }
      } on FormatException {
        // Invalid legacy routing does not prevent selecting a content source.
      }
    }
    var previous = preferences.getString('lastContentOrigin');
    DateTime? fallbackStartedAt;
    final stored = preferences.get('contentSourceState');
    if (stored is String) {
      try {
        final state = jsonDecode(stored);
        if (state is Map<String, dynamic> && state['origin'] is String) {
          previous = state['origin'] as String;
          if (state['fallbackStartedAt'] case final String value) {
            fallbackStartedAt = DateTime.tryParse(value)?.toUtc();
          }
        }
      } on FormatException {
        // Older installations only have lastContentOrigin, with no hold time.
      }
    }
    final nextOrigin = ContentOrigin.values
        .where((value) => value.name == previous)
        .firstOrNull;
    if (nextOrigin == null || nextOrigin == ContentOrigin.website) {
      fallbackStartedAt = null;
    }
    final changed =
        mode != nextMode ||
        hasSuccessfulSource != (nextOrigin != null) ||
        (nextOrigin ?? ContentOrigin.website) != _lastSuccessful ||
        fallbackStartedAt != _fallbackStartedAt;
    mode = nextMode;
    _lastSuccessful = nextOrigin ?? ContentOrigin.website;
    _fallbackStartedAt = fallbackStartedAt;
    hasSuccessfulSource = nextOrigin != null;
    if (changed) _selection++;
    onSelectionChanged?.call(false);
    if (notify && changed) {
      revision++;
      notifyListeners();
    }
  }

  Future<void> select(ContentSourceMode value) async {
    if (mode == value) return;
    final preferences = _preferences;
    if (preferences != null &&
        !await preferences.setString(_modeKey, value.name)) {
      throw StateError('Unable to save the content source');
    }
    mode = value;
    _fallbackStartedAt = null;
    _selection++;
    revision++;
    onSelectionChanged?.call(true);
    unawaited(_persistState());
    notifyListeners();
  }

  Future<void> succeeded(
    ContentOrigin origin, {
    required ContentSourceRequest request,
  }) async {
    // A late result must not undo a manual retry, recovery or source change.
    if (request.revision != revision || request.selection != _selection) return;
    final fallbackStartedAt =
        mode == ContentSourceMode.automatic && origin != ContentOrigin.website
        ? (origin != request.candidates.first || _fallbackStartedAt == null
              ? DateTime.now().toUtc()
              : _fallbackStartedAt)
        : null;
    final changed =
        !hasSuccessfulSource ||
        _lastSuccessful != origin ||
        _fallbackStartedAt != fallbackStartedAt;
    _lastSuccessful = origin;
    _fallbackStartedAt = fallbackStartedAt;
    hasSuccessfulSource = true;
    if (changed) {
      _selection++;
      await _persistState();
      if (request.revision == revision) notifyListeners();
    }
  }

  Future<void> _persistState() {
    final preferences = _preferences;
    // Keep the source and hold start together, and serialize concurrent writes.
    final state = jsonEncode({
      'origin': hasSuccessfulSource ? _lastSuccessful.name : null,
      'fallbackStartedAt': _fallbackStartedAt?.toIso8601String(),
    });
    final write = (_stateWrite ?? Future<void>.value()).then((_) async {
      try {
        await preferences?.setString('contentSourceState', state);
      } catch (_) {
        // A preference write failure must not hide successfully read content.
      }
    });
    _stateWrite = write;
    return write.whenComplete(() {
      if (identical(_stateWrite, write)) _stateWrite = null;
    });
  }

  Uri pageUri(Uri original, ContentOrigin origin) {
    if (origin == ContentOrigin.website) return original;
    final segments = original.pathSegments.where((s) => s.isNotEmpty).toList();
    if (origin == ContentOrigin.pages) {
      if (segments.lastOrNull == 'index.html') {
        segments.removeLast();
      } else if (segments.lastOrNull?.endsWith('.html') == true) {
        segments.last = segments.last.substring(0, segments.last.length - 5);
      }
      return _mirrorUri(
        [if (segments.isEmpty) '', ...segments, ''],
        original,
        origin,
      );
    }
    if (segments.isEmpty) {
      segments.add('index.html');
    } else if (!segments.last.endsWith('.html')) {
      segments[segments.length - 1] = '${segments.last}.html';
    }
    return _mirrorUri(segments, original, origin);
  }

  Uri _mirrorUri(List<String> segments, Uri original, ContentOrigin origin) {
    final (host, prefix) = switch (origin) {
      ContentOrigin.pages => ('huarunwin.github.io', ''),
      ContentOrigin.github => (
        'raw.githubusercontent.com',
        '$mirrorRepository/$mirrorBranch',
      ),
      ContentOrigin.jsdelivr => (
        'cdn.jsdelivr.net',
        'gh/$mirrorRepository@$mirrorBranch',
      ),
      ContentOrigin.website => throw ArgumentError.value(origin),
    };
    return Uri(
      scheme: 'https',
      host: host,
      pathSegments: [if (prefix.isNotEmpty) ...prefix.split('/'), ...segments],
      query: original.hasQuery ? original.query : null,
    );
  }

  bool isSiteImage(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host == 'huarun.win' &&
      !uri.hasPort &&
      uri.userInfo.isEmpty &&
      uri.pathSegments.every(
        (part) =>
            part.isNotEmpty &&
            part != '.' &&
            part != '..' &&
            !part.contains('/') &&
            !part.contains('\\'),
      ) &&
      RegExp(
        r'\.(png|jpe?g|webp|avif|gif|svg|ico)$',
        caseSensitive: false,
      ).hasMatch(uri.path);

  String imageUrl(String original, {ContentOrigin? origin}) {
    final uri = Uri.tryParse(original);
    if (uri == null ||
        !isSiteImage(uri) ||
        (origin ?? active) == ContentOrigin.website) {
      return original;
    }
    return _mirrorUri(uri.pathSegments, uri, origin ?? active).toString();
  }

  List<String> imageUrls(String original, {GitHubAcceleration? github}) {
    final uri = Uri.tryParse(original);
    if (uri == null || !isSiteImage(uri)) return [original];
    return [
      for (final origin in candidates)
        if (origin == ContentOrigin.github && mode == ContentSourceMode.ghproxy)
          GitHubAcceleration.transport(
            Uri.parse(imageUrl(original, origin: origin)),
            GitHubRoute.proxy,
          ).toString()
        else if (origin == ContentOrigin.github &&
            mode == ContentSourceMode.automatic &&
            github != null)
          ...github
              .imageUris(Uri.parse(imageUrl(original, origin: origin)))
              .map((uri) => uri.toString())
        else
          imageUrl(original, origin: origin),
    ];
  }
}
