import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/data/models.dart';
import 'package:huarunwin/services/download_locations.dart';
import 'package:huarunwin/services/downloads.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

class _PackageAdapter implements HttpClientAdapter {
  int status = 500;
  int requests = 0;
  Completer<void>? pending;
  final concurrent = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (++requests == 2) concurrent.complete();
    await pending?.future;
    return ResponseBody.fromBytes([1, 2, 3], status);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory sandbox;
  late Directory legacy;
  late Directory defaults;
  late SharedPreferences preferences;
  final locations = <DownloadLocations>[];
  final managers = <DownloadManager>[];
  const app = CatalogApp(
    id: 'fixture',
    name: 'Fixture',
    url: 'https://example.com/fixture',
  );
  const link = DownloadLink(
    label: 'APK',
    url: 'https://example.com/app.apk',
    platform: 'Android',
    kind: 'apk',
  );

  Future<DownloadLocations> load({
    List<DownloadDirectoryOption>? options,
  }) async {
    final result = await DownloadLocations.load(
      preferences: preferences,
      legacyDirectory: legacy,
      defaultDirectory: defaults,
      directoryOptions: options,
    );
    locations.add(result);
    return result;
  }

  DownloadManager manager(DownloadLocations location) {
    final result = DownloadManager(legacy, locations: location);
    managers.add(result);
    return result;
  }

  Future<void> finish(DownloadManager downloads, DownloadTask task) async {
    while (task.busy) {
      final done = Completer<void>();
      void listener() {
        if (!task.busy && !done.isCompleted) done.complete();
      }

      downloads.addListener(listener);
      try {
        if (task.busy) await done.future.timeout(const Duration(seconds: 5));
      } finally {
        downloads.removeListener(listener);
      }
    }
    await downloads.flushHistory();
  }

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('huarun-locations-');
    legacy = Directory(p.join(sandbox.path, 'support', 'downloads'));
    defaults = Directory(
      p.join(sandbox.path, 'Downloads', 'HuaRunWin Downloads'),
    );
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  tearDown(() async {
    for (final downloads in managers) {
      await downloads.flushHistory();
      downloads.dispose();
      downloads.client.close(force: true);
      downloads.macResolver.client.close(force: true);
    }
    managers.clear();
    for (final location in locations) {
      location.dispose();
    }
    locations.clear();
    await sandbox.delete(recursive: true);
  });

  test(
    'fresh installations use system Downloads without eagerly creating it',
    () async {
      final location = await load();
      expect(location.directory.path, defaults.path);
      expect(await defaults.exists(), isFalse);
      expect(
        (await location.prepareDirectory()).path,
        await defaults.resolveSymbolicLinks(),
      );
      expect(await legacy.exists(), isFalse);
    },
  );

  test('existing installations retain the legacy download directory', () async {
    await legacy.create(recursive: true);
    final location = await load();
    expect(location.directory.path, legacy.path);
    expect(await defaults.exists(), isFalse);
  });

  final held = throwsA(
    isA<FormatException>().having(
      (e) => e.message,
      'reason',
      clientRiskMessage,
    ),
  );

  test('held sources are rejected before registering a transfer', () async {
    final downloads = manager(await load());
    await downloads.restore();
    final adapter = _PackageAdapter()..status = 200;
    downloads.client.httpClientAdapter = adapter;
    for (final id in ['clash-plus', 'clash-meta']) {
      final cached = CatalogApp.fromJson({...app.toJson(), 'id': id});
      await expectLater(downloads.download(cached, link), held);
    }
    for (final source in [
      const DownloadLink(
        label: 'APK',
        url: 'https://cdn.clashplus.io/fixture.apk',
        platform: 'Android',
        kind: 'apk',
      ),
      DownloadLink(
        label: 'APK',
        url: link.url,
        platform: 'Android',
        kind: 'apk',
        sha256: ' SHA256:${heldApkDigest.toUpperCase()} ',
      ),
    ]) {
      await expectLater(downloads.download(app, source), held);
    }
    expect(downloads.tasks, isEmpty);
    expect(adapter.requests, 0);
    expect(await defaults.exists(), isFalse);
  });

  test(
    'a new risk notice takes precedence over an in-flight request',
    () async {
      final downloads = manager(await load());
      await downloads.restore();
      final adapter = _PackageAdapter()..status = 200;
      downloads.client.httpClientAdapter = adapter;
      final flagged = CatalogApp.fromJson({
        ...app.toJson(),
        'securityHold': true,
      });
      final earlier = downloads.download(app, link);
      final later = downloads.download(flagged, link);
      try {
        await expectLater(later, held);
      } finally {
        await finish(downloads, await earlier);
      }
      expect(downloads.tasks, hasLength(1));
      expect(adapter.requests, 1);
    },
  );

  test('startup never reuses a held package restored from history', () async {
    final pending = Completer<DownloadLocations>();
    final downloads = DownloadManager(
      legacy,
      loadLocations: () => pending.future,
    );
    managers.add(downloads);
    final adapter = _PackageAdapter()..status = 200;
    downloads.client.httpClientAdapter = adapter;
    final original = DownloadTask(
      id: 'held',
      appName: app.name,
      appKey: app.key,
      url: link.url,
      filePath: p.join(legacy.path, 'held', 'app.apk'),
      platform: 'Android',
      kind: 'apk',
      createdAt: DateTime.now(),
      state: DownloadState.downloaded,
      verifiedSha256: heldApkDigest,
    );
    final file = await File(original.filePath).create(recursive: true);
    await File(p.join(legacy.path, 'tasks.json'))
        .writeAsString(jsonEncode([original.toJson()]));
    final restore = downloads.restore();
    final requests = Future.wait([
      expectLater(downloads.download(app, link), held),
      expectLater(downloads.download(app, link), held),
    ]);
    pending.complete(await load());
    await Future.wait([restore, requests]);
    final task = downloads.tasks.single;
    expect(task.securityHold, isTrue);
    expect(task.canInstallOn('Android'), isFalse);
    expect(
      task.canInstallPackageOn('Android', DownloadPackage.original),
      isFalse,
    );
    expect(task.canHandOff, isFalse);
    await expectLater(downloads.retry(task), held);
    await expectLater(downloads.saveDownloadCopy(task), held);
    await expectLater(downloads.shareApk(task, DownloadPackage.original), held);
    await expectLater(
      downloads.downloadVersion(
        task,
        const DownloadLink(
          label: 'APK',
          url: 'https://example.com/another.apk',
          platform: 'Android',
          kind: 'apk',
        ),
      ),
      held,
    );
    expect(adapter.requests, 0);
    expect(await file.exists(), isTrue);
    await downloads.remove(task);
    expect(downloads.tasks, isEmpty);
    expect(await file.exists(), isFalse);
  });

  test(
    'startup restores before a concurrent download can duplicate history',
    () async {
      final pending = Completer<DownloadLocations>();
      final downloads = DownloadManager(
        legacy,
        loadLocations: () => pending.future,
      );
      managers.add(downloads);
      final original = DownloadTask(
        id: 'initial',
        appName: app.name,
        appKey: app.key,
        url: link.url,
        filePath: p.join(legacy.path, 'initial', 'app.apk'),
        platform: 'Android',
        kind: 'apk',
        createdAt: DateTime.now(),
        state: DownloadState.downloaded,
      );
      await File(original.filePath).create(recursive: true);
      final index = File(p.join(legacy.path, 'tasks.json'));
      await index.writeAsString(jsonEncode([original.toJson()]));
      final restore = downloads.restore();
      final download = downloads.download(app, link);
      final refresh = downloads.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(downloads.tasks, isEmpty);
      pending.complete(await load());
      await Future.wait([restore, refresh]);
      expect((await download).id, original.id);
      expect(downloads.tasks.single.originalModifiedAt, isNotNull);
      await downloads.flushHistory();
      expect(
        (jsonDecode(await index.readAsString()) as List).single['id'],
        original.id,
      );
    },
  );

  test(
    'matching requests during startup share one new task and transfer',
    () async {
      final pending = Completer<DownloadLocations>();
      final downloads = DownloadManager(
        legacy,
        loadLocations: () => pending.future,
      );
      managers.add(downloads);
      final adapter = _PackageAdapter()..status = 200;
      downloads.client.httpClientAdapter = adapter;
      final restore = downloads.restore();
      final first = downloads.download(app, link);
      final second = downloads.download(app, link);
      pending.complete(await load());
      await restore;
      final results = await Future.wait([first, second]);
      await Future.wait(results.map((task) => finish(downloads, task)));
      expect(results.last, same(results.first));
      expect(results.first.state, DownloadState.downloaded);
      expect(adapter.requests, 1);
      expect(downloads.tasks, hasLength(1));
      final index = File(p.join(legacy.path, 'tasks.json'));
      expect(jsonDecode(await index.readAsString()), hasLength(1));
    },
  );

  test('different packages still transfer concurrently', () async {
    final downloads = manager(await load());
    await downloads.restore();
    final adapter = _PackageAdapter()
      ..status = 200
      ..pending = Completer<void>();
    downloads.client.httpClientAdapter = adapter;
    const other = DownloadLink(
      label: 'APK',
      url: 'https://example.com/other.apk',
      platform: 'Android',
      kind: 'apk',
    );
    final results = await Future.wait([
      downloads.download(app, link),
      downloads.download(app, other),
    ]);
    try {
      expect(downloads.tasks, hasLength(2));
      expect(results[0].id, isNot(results[1].id));
      await adapter.concurrent.future.timeout(const Duration(seconds: 5));
      expect(results.every((task) => task.busy), isTrue);
    } finally {
      adapter.pending!.complete();
      await Future.wait(results.map((task) => finish(downloads, task)));
    }
    expect(
      results.every((task) => task.state == DownloadState.downloaded),
      isTrue,
    );
  });

  test('simultaneous imports keep both files with the same name', () async {
    final downloads = manager(await load());
    await downloads.restore();
    Future<File> input(String name) async {
      final folder = await Directory(p.join(sandbox.path, name)).create();
      return File(p.join(folder.path, 'fixture.apk')).writeAsString(name);
    }

    final files = await Future.wait([input('first'), input('second')]);
    await Future.wait([
      for (final file in files) downloads.importFile(file, platform: 'Android'),
    ]);
    await downloads.flushHistory();
    final restored = manager(await load());
    await restored.restore();
    expect(restored.historyWarning, isNull);
    expect(restored.tasks.map((task) => task.id).toSet(), hasLength(2));
    final contents = await Future.wait([
      for (final task in restored.tasks) File(task.filePath).readAsString(),
    ]);
    expect(contents, unorderedEquals(['first', 'second']));
  });

  test('a failed registration does not block the next request', () async {
    final downloads = manager(await load());
    await downloads.restore();
    final adapter = _PackageAdapter()..status = 200;
    downloads.client.httpClientAdapter = adapter;
    await defaults.parent.create(recursive: true);
    final collision = await File(defaults.path).writeAsString('fixture');
    await expectLater(
      downloads.download(app, link),
      throwsA(isA<FileSystemException>()),
    );
    expect(downloads.tasks, isEmpty);
    expect(adapter.requests, 0);
    await collision.delete();
    final retry = await downloads.download(app, link);
    await finish(downloads, retry);
    expect(retry.state, DownloadState.downloaded);
    expect(adapter.requests, 1);
  });

  test(
    'unavailable directory can be retried without rewriting the history',
    () async {
      var blocked = true;
      final downloads = DownloadManager(
        legacy,
        loadLocations: () async {
          if (blocked) throw const FileSystemException('unavailable');
          return load();
        },
      );
      managers.add(downloads);
      await legacy.create(recursive: true);
      final index = File(p.join(legacy.path, 'tasks.json'));
      await index.writeAsString('[]');
      await downloads.restore();
      expect(downloads.historyWarning, contains('目录暂时不可用'));
      final source = await File(p.join(sandbox.path, 'incoming.apk'))
          .writeAsBytes([1]);
      await expectLater(
        downloads.importFile(source, platform: 'Android'),
        throwsA(isA<FileSystemException>()),
      );
      expect(await index.readAsString(), '[]');
      blocked = false;
      await downloads.refresh();
      expect(downloads.historyWarning, isNull);
      await downloads.importFile(source, platform: 'Android');
      expect(downloads.tasks.single.appName, 'incoming');
    },
  );

  test('an early flush waits for repairs queued by restoration', () async {
    final pending = Completer<DownloadLocations>();
    final writing = Completer<String>();
    final saved = Completer<void>();
    final downloads = DownloadManager(
      legacy,
      loadLocations: () => pending.future,
      writeHistory: (snapshot) {
        writing.complete(snapshot);
        return saved.future;
      },
    );
    managers.add(downloads);
    await legacy.create(recursive: true);
    final interrupted = DownloadTask(
      id: 'interrupted',
      appName: 'Interrupted',
      url: 'https://example.com/app.apk',
      filePath: p.join(legacy.path, 'interrupted', 'app.apk'),
      kind: 'apk',
      platform: 'Android',
      createdAt: DateTime.utc(2026),
      state: DownloadState.downloading,
    );
    await File(p.join(legacy.path, 'tasks.json'))
        .writeAsString(jsonEncode([interrupted.toJson()]));
    final restoring = downloads.restore();
    var flushed = false;
    final flush = downloads.flushHistory().then((_) => flushed = true);
    try {
      pending.complete(await load());
      await restoring;
      final snapshot = await writing.future.timeout(const Duration(seconds: 5));
      expect((jsonDecode(snapshot) as List).single['state'], 'cancelled');
      expect(flushed, isFalse);
    } finally {
      saved.complete();
    }
    await flush;
    expect(flushed, isTrue);
  });

  test(
    'unknown directory settings leave roots and history untouched',
    () async {
      await preferences.setString('downloadDirectories', 'unknown');
      final downloads = DownloadManager(legacy, loadLocations: load);
      managers.add(downloads);
      await legacy.create(recursive: true);
      final index = File(p.join(legacy.path, 'tasks.json'));
      await index.writeAsString('[]');
      await downloads.restore();
      expect(downloads.historyUnavailable, isTrue);
      expect(preferences.get('downloadDirectories'), 'unknown');
      expect(await index.readAsString(), '[]');
      await preferences.setStringList('downloadDirectories', [defaults.path]);
      await downloads.refresh();
      expect(downloads.historyUnavailable, isFalse);
      expect(downloads.downloadDirectory.path, defaults.path);
    },
  );

  test('closing during startup discards a late directory result', () async {
    final pending = Completer<DownloadLocations>();
    final downloads = DownloadManager(
      legacy,
      loadLocations: () => pending.future,
    );
    final restore = downloads.restore();
    downloads.dispose();
    downloads.client.close(force: true);
    downloads.macResolver.client.close(force: true);
    pending.complete(await load());
    await restore;
    expect(downloads.locations, isNull);
    expect(await legacy.exists(), isFalse);
  });

  test('large history publishes one complete snapshot in file order', () async {
    final downloads = DownloadManager(legacy, loadLocations: load);
    managers.add(downloads);
    await legacy.create(recursive: true);
    final records = [
      for (var i = 0; i < 256; i++)
        DownloadTask(
          id: 'job-$i',
          appName: 'Fixture $i',
          url: 'https://example.com/app.apk',
          filePath: p.join(legacy.path, 'job-$i', 'app.apk'),
          platform: 'Android',
          kind: 'apk',
          createdAt: DateTime.utc(2026),
          state: DownloadState.cancelled,
        ).toJson(),
    ];
    final index = File(p.join(legacy.path, 'tasks.json'));
    await index.writeAsString(jsonEncode(records));
    expect(await index.length(), greaterThan(64 * 1024));
    final sizes = <int>[];
    downloads.addListener(() => sizes.add(downloads.tasks.length));
    await downloads.restore();
    expect(sizes, [records.length]);
    expect(
      downloads.tasks.map((task) => task.id),
      records.map((item) => item['id']),
    );
    expect(downloads.historyWarning, isNull);
  });

  test('Android uses the first writable external directory', () async {
    final preferred = Directory(p.join(sandbox.path, 'external', 'Download'));
    final fallback = Directory(p.join(sandbox.path, 'external', 'downloads'));
    expect(
      (await DownloadLocations.firstWritableDirectory([preferred, fallback]))
          ?.path,
      preferred.path,
    );
    expect(await preferred.list().isEmpty, isTrue);
    expect(await fallback.exists(), isFalse);
  });

  test('unusable external directories allow the next location', () async {
    final blocked = await File(p.join(sandbox.path, 'blocked'))
        .writeAsString('keep');
    final fallback = Directory(p.join(sandbox.path, 'external', 'downloads'));
    expect(
      (await DownloadLocations.firstWritableDirectory([
        Directory(blocked.path),
        fallback,
      ]))?.path,
      fallback.path,
    );
    expect(
      await DownloadLocations.firstWritableDirectory([Directory(blocked.path)]),
      isNull,
    );
    expect(await blocked.readAsString(), 'keep');
  });

  test(
    'selection and reset survive reload and retain historical roots',
    () async {
      final location = await load();
      final selected = p.join(sandbox.path, '自选目录 & spaces');
      await location.selectDirectory(selected);
      expect(await Directory(selected).list().isEmpty, isTrue);
      final reloaded = await load();
      expect(reloaded.directory.path, selected);
      await reloaded.resetDirectory();
      final reset = await load();
      expect(reset.directory.path, defaults.path);
      expect(
        reset.managedRoot(p.join(selected, 'task', 'file.exe'))?.path,
        selected,
      );
      expect(
        reset.managedRoot(p.join(sandbox.path, 'outside', 'file.exe')),
        isNull,
      );
    },
  );

  test(
    'failed selection leaves preferences unchanged and allows retry',
    () async {
      final location = await load();
      final previous = preferences.getStringList('downloadDirectories');
      var changes = 0;
      location.addListener(() => changes++);
      await expectLater(
        location.selectDirectory('relative'),
        throwsA(isA<FileSystemException>()),
      );
      final collision = await File(p.join(sandbox.path, 'file'))
          .writeAsString('keep');
      await expectLater(
        location.selectDirectory(collision.path),
        throwsA(isA<FileSystemException>()),
      );
      expect(location.directory.path, defaults.path);
      expect(preferences.getStringList('downloadDirectories'), previous);
      expect(changes, 0);
      expect(await collision.readAsString(), 'keep');
      await location.selectDirectory(p.join(sandbox.path, 'valid'));
      expect(changes, 1);
    },
  );

  test('desktop preferences migrate without moving existing files', () async {
    final oldRoot = p.join(sandbox.path, 'Downloads', 'huarunwin');
    await preferences.setStringList('desktopDownloadDirectories', [oldRoot]);
    final location = await load();
    expect(location.directory.path, oldRoot);
    expect(preferences.getStringList('downloadDirectories')!.first, oldRoot);
    await location.resetDirectory();
    final reloaded = await load();
    expect(reloaded.directory.path, defaults.path);
    expect(
      reloaded.managedRoot(p.join(oldRoot, 'task', 'file.apk'))?.path,
      oldRoot,
    );
  });

  test('Android selection accepts only app-owned storage locations', () async {
    final external = Directory(p.join(sandbox.path, 'external', 'downloads'));
    final options = [
      DownloadDirectoryOption('应用内部存储', defaults),
      DownloadDirectoryOption('应用专用外部存储', external),
    ];
    final location = await load(options: options);
    final outside = p.join(sandbox.path, 'shared');
    await expectLater(
      location.selectDirectory(outside),
      throwsA(isA<FileSystemException>()),
    );
    expect(await Directory(outside).exists(), isFalse);
    await location.selectDirectory(external.path);
    expect((await load(options: options)).directory.path, external.path);
    await location.resetDirectory();
    expect(location.directory.path, defaults.path);
  });

  test(
    'incoming APK follows the selected root after durable adoption',
    () async {
      await legacy.create(recursive: true);
      final location = await load();
      final external = p.join(sandbox.path, 'external', 'downloads');
      await location.selectDirectory(external);
      final downloads = manager(location);
      await downloads.restore();
      final staged = File(
        p.join(legacy.path, 'incoming-fixture', 'fixture.apk'),
      );
      await staged.parent.create();
      await staged.writeAsBytes([1, 2, 3]);
      final entry = {'id': 'incoming-fixture', 'path': staged.path};
      final task = await downloads.adoptAndroidApk(entry);
      expect(
        p.dirname(p.dirname(task.filePath)),
        await Directory(external).resolveSymbolicLinks(),
      );
      expect(await File(task.filePath).readAsBytes(), [1, 2, 3]);
      expect(await staged.exists(), isFalse);
      expect(await downloads.adoptAndroidApk(entry), same(task));
      final restored = manager(await load());
      await restored.restore();
      expect(
        await restored.adoptAndroidApk(entry),
        same(restored.tasks.single),
      );
      await restored.remove(restored.tasks.single);
      expect(await File(task.filePath).exists(), isFalse);
    },
  );

  test(
    'failed adoption retains its staging copy until history is saved',
    () async {
      await legacy.create(recursive: true);
      final location = await load();
      await location.selectDirectory(
        p.join(sandbox.path, 'external', 'downloads'),
      );
      var failing = true;
      final downloads = DownloadManager(
        legacy,
        locations: location,
        writeHistory: (_) async {
          if (failing) throw const FileSystemException('fixture disk error');
        },
      );
      managers.add(downloads);
      final staged = File(
        p.join(legacy.path, 'incoming-failure', 'fixture.apk'),
      );
      await staged.parent.create();
      await staged.writeAsBytes([1, 2, 3]);
      final entry = {'id': 'incoming-failure', 'path': staged.path};
      await expectLater(
        downloads.adoptAndroidApk(entry),
        throwsA(isA<FileSystemException>()),
      );
      expect(await staged.readAsBytes(), [1, 2, 3]);
      failing = false;
      final adopted = await downloads.adoptAndroidApk(entry);
      expect(downloads.tasks, [adopted]);
      expect(await File(adopted.filePath).readAsBytes(), [1, 2, 3]);
      expect(await staged.exists(), isFalse);
    },
  );

  test(
    'concurrent selection and task preparation preserve operation order',
    () async {
      final location = await load();
      final first = p.join(sandbox.path, 'first');
      final second = p.join(sandbox.path, 'second');
      final selectingFirst = location.selectDirectory(first);
      final preparingFirst = location.prepareDirectory();
      final selectingSecond = location.selectDirectory(second);
      final preparingSecond = location.prepareDirectory();
      await Future.wait([selectingFirst, selectingSecond]);
      expect(
        (await preparingFirst).path,
        await Directory(first).resolveSymbolicLinks(),
      );
      expect(
        (await preparingSecond).path,
        await Directory(second).resolveSymbolicLinks(),
      );
      expect(location.directory.path, second);
    },
  );

  test(
    'imports across nested roots restore and remove only their own files',
    () async {
      final location = await load();
      final downloads = manager(location);
      await downloads.restore();
      final source = await File(p.join(sandbox.path, '测试 & package.exe'))
          .writeAsString('fixture');
      await downloads.importFile(source, platform: 'Windows');
      final original = downloads.tasks.single;
      final originalRoot = p.dirname(p.dirname(original.filePath));
      // A user may choose a folder nested inside an old task's directory.
      final nested = p.join(p.dirname(original.filePath), 'nested');
      await location.selectDirectory(nested);
      await downloads.importFile(source, platform: 'Windows');
      final newer = downloads.tasks.first;
      await downloads.flushHistory();
      expect(p.dirname(p.dirname(newer.filePath)), nested);
      expect(location.managedRoot(original.filePath)?.path, originalRoot);
      expect(await File(p.join(nested, 'tasks.json')).exists(), isFalse);
      final index = jsonDecode(
        await File(p.join(legacy.path, 'tasks.json')).readAsString(),
      ) as List;
      expect(index, hasLength(2));
      final restored = manager(await load());
      await restored.restore();
      expect(restored.tasks, hasLength(2));
      await restored.remove(
        restored.tasks.singleWhere((t) => t.id == original.id),
      );
      expect(await File(original.filePath).exists(), isFalse);
      expect(await File(newer.filePath).readAsString(), 'fixture');
      await restored.remove(restored.tasks.single);
      expect(await source.readAsString(), 'fixture');
      expect(await defaults.exists(), isTrue);
    },
  );

  test(
    'retry recreates its missing original root after the selection changes',
    () async {
      final location = await load();
      final downloads = manager(location);
      await downloads.restore();
      final adapter = _PackageAdapter()..status = 404;
      downloads.client.httpClientAdapter = adapter;
      const app = CatalogApp(
        id: 'fixture',
        name: 'Fixture',
        url: 'https://huarun.win/apps/fixture',
      );
      const link = DownloadLink(
        url: 'https://example.com/fixture.exe',
        label: 'Fixture',
        kind: 'exe',
        platform: 'Windows',
      );
      final old = await downloads.download(app, link);
      await finish(downloads, old);
      expect(old.state, DownloadState.failed);
      expect(old.error, isNot(contains('下载目录')));
      final oldPath = old.filePath;
      final selected = p.join(sandbox.path, 'new downloads');
      await location.selectDirectory(selected);
      await File(oldPath).parent.delete();
      await defaults.delete();
      final restored = manager(await load());
      await restored.restore();
      final retry = restored.tasks.single;
      adapter.status = 200;
      restored.client.httpClientAdapter = adapter;
      await restored.retry(retry);
      expect(retry.state, DownloadState.downloaded);
      expect(retry.filePath, oldPath);
      expect(retry.received, 3);
      final newer = await restored.download(
        app,
        const DownloadLink(
          url: 'https://example.com/new.exe',
          label: 'New',
          kind: 'exe',
          platform: 'Windows',
        ),
      );
      await finish(restored, newer);
      expect(newer.state, DownloadState.downloaded);
      expect(
        p.dirname(p.dirname(newer.filePath)),
        await Directory(selected).resolveSymbolicLinks(),
      );
      expect(await File(old.filePath).readAsBytes(), [1, 2, 3]);
      expect(await File(newer.filePath).readAsBytes(), [1, 2, 3]);
    },
  );
}
