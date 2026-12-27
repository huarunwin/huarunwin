import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/repository.dart';
import 'package:huarunwin/services/content_sources.dart';
import 'package:huarunwin/services/github_acceleration.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PagesFallbackAdapter implements HttpClientAdapter {
  PagesFallbackAdapter({
    this.successHost = 'huarunwin.github.io',
    this.failure,
  });

  final String successHost;
  final TlsException? failure;
  final hosts = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    hosts.add(options.uri.host);
    final ok = options.uri.host == successHost;
    if (!ok && failure != null) throw failure!;
    return ResponseBody.fromString(
      ok ? File('test/fixtures/catalog.html').readAsStringSync() : '',
      ok ? 200 : 503,
      headers: {
        'content-type': ['text/html; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;
  late ContentSources sources;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    sources = ContentSources()..restore(preferences);
  });

  tearDown(() => sources.dispose());

  Map<String, dynamic> savedState() =>
      jsonDecode(preferences.getString('contentSourceState')!)
          as Map<String, dynamic>;

  Future<void> restoreHold(DateTime startedAt) async {
    await preferences.setString(
      'contentSourceState',
      jsonEncode({
        'origin': 'pages',
        'fallbackStartedAt': startedAt.toUtc().toIso8601String(),
      }),
    );
    sources.restore(preferences);
  }

  test('automatic requests try the website and GitHub Pages in order', () {
    expect(sources.beginRequest().candidates, [
      ContentOrigin.website,
      ContentOrigin.pages,
    ]);
    final page = Uri.parse('https://huarun.win/apps/flclash?view=all#download');
    expect(sources.pageUri(page, ContentOrigin.website), page);
    expect(
      sources.pageUri(page, ContentOrigin.pages).toString(),
      'https://huarunwin.github.io/apps/flclash/?view=all',
    );
  });

  test('fixed Pages uses directory HTML and direct images', () async {
    await sources.select(ContentSourceMode.pages);
    expect(sources.beginRequest().candidates, [ContentOrigin.pages]);
    for (final path in ['/', '/vps/', '/apps/example/']) {
      expect(
        sources
            .pageUri(Uri.parse('https://huarun.win$path'), sources.active)
            .toString(),
        'https://huarunwin.github.io$path',
      );
    }
    expect(sources.imageUrls('https://huarun.win/brand/icon.svg?v=2'), [
      'https://huarunwin.github.io/brand/icon.svg?v=2',
    ]);
  });

  test('image fallback tries website then GitHub Pages', () async {
    const original = 'https://huarun.win/app-icons/example.webp?v=2';
    final pages = sources.imageUrl(original, origin: ContentOrigin.pages);
    expect(sources.imageUrls(original), [original, pages]);

    await sources.select(ContentSourceMode.website);
    expect(sources.imageUrls(original), [original]);

    await sources.select(ContentSourceMode.pages);
    expect(sources.imageUrls(original), [pages]);

    await sources.select(ContentSourceMode.automatic);
    expect(sources.imageUrls(original), [original, pages]);
  });

  test('external and non-image URLs are never rewritten', () async {
    await sources.select(ContentSourceMode.pages);
    for (final original in [
      'https://images.example.test/icon.webp',
      'https://raw.githubusercontent.com/example/app/main/icon.webp',
      'https://huarun.win/apps/example',
      'https://user:secret@huarun.win/icon.webp',
      'http://huarun.win/icon.webp',
    ]) {
      expect(sources.imageUrls(original), [original]);
    }
  });

  test('a fallback persists its two-hour hold without extending it', () async {
    await sources.succeeded(
      ContentOrigin.pages,
      request: sources.beginRequest(),
    );
    expect(savedState()['origin'], 'pages');
    expect(savedState()['fallbackStartedAt'], isNotNull);

    final startedAt = DateTime.now().subtract(const Duration(hours: 1));
    await restoreHold(startedAt);
    expect(sources.beginRequest().candidates, [
      ContentOrigin.pages,
      ContentOrigin.website,
    ]);
    await sources.succeeded(
      ContentOrigin.pages,
      request: sources.beginRequest(),
    );
    expect(
      savedState()['fallbackStartedAt'],
      startedAt.toUtc().toIso8601String(),
    );

    final restarted = ContentSources()..restore(preferences);
    addTearDown(restarted.dispose);
    expect(restarted.beginRequest().candidates.first, ContentOrigin.pages);
  });

  for (final age in [const Duration(hours: 3), const Duration(hours: -1)]) {
    test('an expired or future hold retries the website: $age', () async {
      await restoreHold(DateTime.now().subtract(age));
      expect(sources.beginRequest().candidates, ContentOrigin.values);
      // Cached content and images retain their origin until HTML succeeds.
      expect(sources.active, ContentOrigin.pages);
      await sources.reload();
      expect(savedState()['fallbackStartedAt'], isNull);
    });
  }

  test('manual refresh rejects an older request and retries primary', () async {
    await restoreHold(DateTime.now().subtract(const Duration(minutes: 20)));
    final older = sources.beginRequest();
    sources.retryPrimary();
    await sources.succeeded(ContentOrigin.pages, request: older);
    expect(sources.beginRequest().candidates, ContentOrigin.values);
    await sources.succeeded(
      ContentOrigin.website,
      request: sources.beginRequest(),
    );
    await sources.reload();
    expect(sources.active, ContentOrigin.website);
    expect(savedState(), {'origin': 'website', 'fallbackStartedAt': null});
  });

  test('switching to a fixed source invalidates older results', () async {
    await restoreHold(DateTime.now().subtract(const Duration(minutes: 20)));
    final older = sources.beginRequest();
    await sources.select(ContentSourceMode.pages);
    await sources.succeeded(ContentOrigin.website, request: older);
    sources.retryPrimary();
    expect(sources.beginRequest().candidates, [ContentOrigin.pages]);
    await sources.reload();
    expect(sources.mode, ContentSourceMode.pages);
    expect(savedState()['fallbackStartedAt'], isNull);
  });

  test(
    'refresh waits for queued state writes and preserves the last result',
    () async {
      final fallback = sources.succeeded(
        ContentOrigin.pages,
        request: sources.beginRequest(),
      );
      sources.retryPrimary();
      final primary = sources.succeeded(
        ContentOrigin.website,
        request: sources.beginRequest(),
      );
      await sources.reload();
      await Future.wait([fallback, primary]);
      expect(sources.active, ContentOrigin.website);
      expect(savedState(), {'origin': 'website', 'fallbackStartedAt': null});
    },
  );

  test(
    'retired static mirror preferences migrate cleanly to automatic/website',
    () async {
      for (final legacy in ['github', 'ghproxy', 'jsdelivr']) {
        await preferences.setString('contentSourceMode', legacy);
        await preferences.setString(
          'contentSourceState',
          jsonEncode({
            'origin': legacy == 'jsdelivr' ? 'jsdelivr' : 'github',
            'fallbackStartedAt': DateTime.now().toUtc().toIso8601String(),
          }),
        );
        sources.restore(preferences);
        expect(sources.mode, ContentSourceMode.automatic);
        expect(sources.active, ContentOrigin.website);
        expect(sources.hasSuccessfulSource, isFalse);
        expect(sources.beginRequest().candidates, ContentOrigin.values);
      }

      await preferences.remove('contentSourceMode');
      await preferences.setString('contentSource', 'website');
      await preferences.setString('lastContentOrigin', 'github');
      await preferences.setString(
        'githubAcceleration',
        jsonEncode({'mode': 'proxy'}),
      );
      sources.restore(preferences);
      expect(sources.mode, ContentSourceMode.website);
      expect(sources.active, ContentOrigin.website);
    },
  );

  test(
    'GitHub downloads stay in automatic fallback across all content sources',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'huarun-source-qa',
      );
      addTearDown(() => directory.delete(recursive: true));
      final github = GitHubAcceleration()..restore(preferences);
      addTearDown(github.dispose);
      final client = Dio();
      final repository = CatalogRepository(
        directory,
        sources: sources,
        github: github,
        client: client,
      );
      addTearDown(repository.dispose);
      final asset = Uri.parse(
        'https://github.com/example/app/releases/download/v1.0/app.apk',
      );

      for (final mode in ContentSourceMode.values) {
        await sources.select(mode);
        expect(github.begin(GitHubTraffic.download, asset).routes, [
          GitHubRoute.direct,
          GitHubRoute.proxy,
        ]);
      }
    },
  );

  const mismatch = HandshakeException(
    'Handshake error in client',
    OSError('CERTIFICATE_VERIFY_FAILED: Hostname mismatch'),
  );

  CatalogRepository withTlsFailure(TlsException failure) {
    final directory = Directory.systemTemp.createTempSync('huarun-tls');
    addTearDown(() => directory.delete(recursive: true));
    final repository = CatalogRepository(
      directory,
      sources: sources,
      client: Dio()..httpClientAdapter = PagesFallbackAdapter(failure: failure),
    );
    addTearDown(repository.dispose);
    return repository;
  }

  test('website hostname mismatch falls back to verified Pages', () async {
    final repository = withTlsFailure(mismatch);
    final catalog = await repository.catalog();
    expect(catalog.apps, isNotEmpty);
    expect(sources.active, ContentOrigin.pages);
    expect(savedState()['fallbackStartedAt'], isNotNull);
  });

  test('fixed website keeps certificate errors', () async {
    await sources.select(ContentSourceMode.website);
    final repository = withTlsFailure(mismatch);
    await expectLater(repository.catalog(), throwsA(isA<DioException>()));
    expect(sources.active, ContentOrigin.website);
  });

  test('unrelated TLS errors do not switch sources', () async {
    final repository = withTlsFailure(const HandshakeException('bad protocol'));
    await expectLater(repository.catalog(), throwsA(isA<DioException>()));
    expect(sources.active, ContentOrigin.website);
  });

  test(
    'repository falls back to GitHub Pages and keeps original content URLs',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'huarun-pages-qa',
      );
      addTearDown(() => directory.delete(recursive: true));
      final adapter = PagesFallbackAdapter();
      final repository = CatalogRepository(
        directory,
        sources: sources,
        client: Dio()..httpClientAdapter = adapter,
      );
      addTearDown(() => repository.client.close(force: true));
      final catalog = await repository.catalog(refresh: true);
      expect(catalog.apps, isNotEmpty);
      expect(
        catalog.apps.every((app) => Uri.parse(app.url).host == 'huarun.win'),
        isTrue,
      );
      expect(adapter.hosts, ['huarun.win', 'huarunwin.github.io']);
      adapter.hosts.clear();
      await repository.catalog(refresh: true);
      expect(adapter.hosts, ['huarunwin.github.io']);
      adapter.hosts.clear();
      sources.retryPrimary();
      await repository.catalog(refresh: true);
      expect(adapter.hosts, ['huarun.win', 'huarunwin.github.io']);
    },
  );
}
