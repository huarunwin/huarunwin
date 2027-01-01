part of 'downloads.dart';

enum DownloadState {
  queued,
  downloading,
  verifying,
  resigning,
  downloaded,
  cancelled,
  failed,
  installing,
  installed,
  handedOff,
}

enum DownloadPackage { original, resigned }

typedef DownloadEntry = ({DownloadTask task, DownloadPackage? package});

class DownloadTask {
  DownloadTask({
    required this.id,
    required this.appName,
    required this.url,
    required this.filePath,
    required this.kind,
    required this.createdAt,
    this.appKey,
    this.selfUpdateChannel,
    this.selfUpdateJob,
    this.platform,
    this.architecture,
    this.state = DownloadState.queued,
    this.received = 0,
    this.total = 0,
    this.error,
    this.copyUri,
    this.copyDirectory,
    this.copyError,
    this.installedPath,
    this.installedPackage,
    this.packageAvailable = true,
    this.sha256,
    this.checksumSource,
    this.version,
    this.releaseUrl,
    this.verifiedSha256,
    this.signingInfo = const {},
    this.androidInstallErrorDetails = const {},
    this.resignKey,
    this.resignPackageName,
    this.originalPackageName,
    this.sourceTaskId,
    this.rootPackageName,
    this.resignedSha256,
    this.originalAvailable = true,
    this.androidOperationPackage,
    this.installedApkPackage,
    this.removedPackages = const {},
    this.originalModifiedAt,
    this.resignedModifiedAt,
    Map<DownloadPackage, AndroidApkIdentity>? apkIdentities,
  }) : apkIdentities = Map.of(apkIdentities ?? const {});
  final String id, appName, url, filePath, kind;
  final String? appKey;
  final String? platform, architecture;
  final String? sha256, checksumSource;
  final String? version, releaseUrl;
  AndroidSigningKey? resignKey;
  String? resignPackageName, originalPackageName;
  // Derived tasks keep a private input snapshot for retry, without listing it
  // again as an original APK. The visible source task is never overwritten.
  final String? sourceTaskId, rootPackageName;
  bool get isDerivedApk => sourceTaskId != null;
  String? get resignedPackageName => resignPackageName ?? originalPackageName;
  bool isRenamedPackage(DownloadPackage package) {
    if (package == DownloadPackage.original) return false;
    final outputName = resignedPackageName;
    final rootName = rootPackageName ?? originalPackageName;
    return outputName != null && rootName != null
        ? outputName != rootName
        : resignPackageName != null;
  }

  String packageLabel(DownloadPackage package) =>
      package == DownloadPackage.original
      ? '原始包'
      : isRenamedPackage(package)
      ? '改包重签'
      : '重签包';
  String? resignedSha256;
  bool originalAvailable;
  DownloadPackage? androidOperationPackage;
  DownloadPackage? installedApkPackage, androidCheckingPackage;
  Set<DownloadPackage> removedPackages;
  DateTime? originalModifiedAt, resignedModifiedAt;
  final Map<DownloadPackage, AndroidApkIdentity> apkIdentities;
  final _apkDetails =
      <
        DownloadPackage,
        ({
          AndroidApkDetails details,
          String path,
          String? sha256,
          DateTime modifiedAt,
        })
      >{};
  String? packageName(DownloadPackage package) =>
      apkIdentities[package]?.packageName ??
      (package == DownloadPackage.original
          ? originalPackageName
          : resignedPackageName);
  String? packageVersion(DownloadPackage package) =>
      apkIdentities[package]?.version ?? version;
  String? get libraryPackageName =>
      rootPackageName ?? packageName(DownloadPackage.original);
  DateTime packageSortTime(DownloadPackage package) =>
      (package == DownloadPackage.original
          ? originalModifiedAt
          : resignedModifiedAt) ??
      createdAt;
  DownloadPackage get defaultPackage =>
      wantsResign ? DownloadPackage.resigned : DownloadPackage.original;
  DownloadPackage get operationPackage =>
      androidOperationPackage ??
      (wantsResign &&
              !originalAvailable &&
              [
                DownloadState.queued,
                DownloadState.downloading,
                DownloadState.verifying,
                DownloadState.failed,
                DownloadState.cancelled,
              ].contains(state)
          ? DownloadPackage.original
          : defaultPackage);
  String packagePath(DownloadPackage package) =>
      package == DownloadPackage.original ? filePath : resignedFilePath;
  bool hasPackage(DownloadPackage package) =>
      !removedPackages.contains(package) &&
      (package == DownloadPackage.original
          ? originalAvailable && (wantsResign || packageAvailable)
          : wantsResign && resignedSha256 != null && packageAvailable);
  Iterable<DownloadPackage> get androidPackages => [
    if (!isDerivedApk && !removedPackages.contains(DownloadPackage.original))
      DownloadPackage.original,
    if (wantsResign && !removedPackages.contains(DownloadPackage.resigned))
      DownloadPackage.resigned,
  ];
  bool get securityHold =>
      heldClientKeys.contains(appKey) ||
      heldDistributionUrl(Uri.tryParse(url) ?? Uri()) ||
      libraryPackageName == 'com.fluxflux.fluxflux' ||
      _androidInspectionSha256 == heldApkDigest ||
      sha256?.toLowerCase() == heldApkDigest ||
      verifiedSha256?.toLowerCase() == heldApkDigest;
  bool canInstallPackageOn(String? running, DownloadPackage package) =>
      !securityHold &&
      running == 'Android' &&
      platform == running &&
      kind == 'apk' &&
      !busy &&
      !deleting &&
      hasPackage(package);
  bool get wantsResign => resignKey != null;
  bool _legacyResignedPath = false;
  String get resignedFilePath => _legacyResignedPath
      ? p.join(p.dirname(filePath), 'resigned', p.basename(filePath))
      : p.join(
          p.dirname(filePath),
          '${p.basenameWithoutExtension(filePath)}-huarun-sign.apk',
        );
  String _resignedDirectory(String originalParent) =>
      _legacyResignedPath ? p.join(originalParent, 'resigned') : originalParent;
  String get installationFilePath => wantsResign ? resignedFilePath : filePath;
  bool get resignReady => !wantsResign || resignedSha256 != null;
  String? verifiedSha256, installPhase;
  Map<String, String> signingInfo;
  Map<String, String> androidInstallErrorDetails;
  final DateTime createdAt;
  DownloadState state;
  int received, total;
  String? error, installedPath, installedPackage;
  String? copyUri, copyDirectory, copyError;
  bool savingCopy = false;
  CancelToken? cancelToken;
  bool deleting = false;
  bool checking = false;
  String? _androidInspectionSha256;
  DownloadPackage? _androidInspectionPackage;
  bool packageAvailable;
  int _operation = 0;
  double? get progress => total > 0 ? (received / total).clamp(0, 1) : null;
  final String? selfUpdateChannel;
  String? selfUpdateJob;
  bool get isSelfUpdate => selfUpdateChannel != null;
  bool get busy =>
      checking ||
      [
        DownloadState.queued,
        DownloadState.downloading,
        DownloadState.verifying,
        DownloadState.resigning,
        DownloadState.installing,
      ].contains(state);
  bool get canInstall => canInstallOn(
    Platform.isMacOS
        ? 'macOS'
        : Platform.isAndroid
        ? 'Android'
        : Platform.isLinux
        ? 'Linux'
        : null,
  );
  bool canInstallOn(String? running) => isSelfUpdate
      ? platform == running &&
            packageAvailable &&
            !busy &&
            [DownloadState.downloaded, DownloadState.handedOff].contains(state)
      : !securityHold &&
            packageAvailable &&
            resignReady &&
            !checking &&
            platform == running &&
            (running == 'macOS' &&
                    [
                      DownloadState.downloaded,
                      DownloadState.handedOff,
                    ].contains(state) &&
                    ['dmg', 'zip'].contains(kind) ||
                running == 'Android' &&
                    [
                      DownloadState.downloaded,
                      DownloadState.handedOff,
                    ].contains(state) &&
                    kind == 'apk' ||
                running == 'Linux' &&
                    [
                      DownloadState.downloaded,
                      DownloadState.handedOff,
                    ].contains(state) &&
                    kind == 'appimage');
  bool get canHandOff =>
      !securityHold &&
      packageAvailable &&
      resignReady &&
      !checking &&
      (platform == 'macOS' && ['dmg', 'zip', 'pkg'].contains(kind) ||
          platform == 'Android' && kind == 'apk' ||
          platform == 'Windows' &&
              ['exe', 'msi', 'msix', 'zip'].contains(kind) ||
          platform == 'Linux' &&
              ['deb', 'rpm', 'pkg.tar.zst', 'zip'].contains(kind)) &&
      [DownloadState.downloaded, DownloadState.handedOff].contains(state);
  bool get checksumVerified => sha256 != null && sha256 == verifiedSha256;
  Map<String, dynamic> toJson() => {
    'id': id,
    'appName': appName,
    'appKey': appKey,
    'selfUpdateChannel': selfUpdateChannel,
    'selfUpdateJob': selfUpdateJob,
    'url': url,
    'filePath': filePath,
    'kind': kind,
    'platform': platform,
    if (architecture != null) 'architecture': architecture,
    'createdAt': createdAt.toIso8601String(),
    'state': state.name,
    'received': received,
    'total': total,
    'installedPath': installedPath,
    'installedPackage': installedPackage,
    'error': error,
    'copyUri': copyUri,
    'copyDirectory': copyDirectory,
    'copyError': copyError,
    'copyPending': savingCopy,
    'packageAvailable': packageAvailable,
    'sha256': sha256,
    'checksumSource': checksumSource,
    'version': version,
    'releaseUrl': releaseUrl,
    'verifiedSha256': verifiedSha256,
    'signingInfo': signingInfo,
    'androidInstallErrorDetails': androidInstallErrorDetails,
    'resignKey': resignKey?.toJson(),
    'resignPackageName': resignPackageName,
    'originalPackageName': originalPackageName,
    'sourceTaskId': sourceTaskId,
    'rootPackageName': rootPackageName,
    'apkIdentities': {
      for (final entry in apkIdentities.entries)
        entry.key.name: entry.value.toJson(),
    },
    'resignedSha256': resignedSha256,
    'resignedFileLayout': _legacyResignedPath ? 'subdirectory' : 'sibling',
    'originalAvailable': originalAvailable,
    'androidOperationPackage': androidOperationPackage?.name,
    'installedApkPackage': installedApkPackage?.name,
    'removedPackages': removedPackages.map((package) => package.name).toList(),
    'originalModifiedAt': originalModifiedAt?.toUtc().toIso8601String(),
    'resignedModifiedAt': resignedModifiedAt?.toUtc().toIso8601String(),
  };
  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    final task = DownloadTask(
      id: json['id'] as String,
      appName: json['appName'] as String,
      appKey: json['appKey'] as String?,
      selfUpdateChannel: json['selfUpdateChannel'] as String?,
      selfUpdateJob: json['selfUpdateJob'] as String?,
      url: json['url'] as String,
      filePath: json['filePath'] as String,
      kind: json['kind'] as String,
      platform: json['platform'] as String?,
      architecture: json['architecture'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      state: DownloadState.values.byName(json['state'] as String),
      received: json['received'] as int? ?? 0,
      total: json['total'] as int? ?? 0,
      installedPath: json['installedPath'] as String?,
      installedPackage: json['installedPackage'] as String?,
      error: json['error'] as String?,
      copyUri: json['copyUri'] as String?,
      copyDirectory: json['copyDirectory'] as String?,
      copyError: json['copyPending'] == true
          ? '上次保存副本已中断，原始 APK 已保留，可重试保存。'
          : json['copyError'] as String?,
      packageAvailable:
          json['packageAvailable'] as bool? ?? json['error'] != '下载文件已被移动或删除。',
      sha256: normalizeSha256(json['sha256'] as String?),
      checksumSource: json['checksumSource'] as String?,
      version: json['version'] as String?,
      releaseUrl: json['releaseUrl'] as String?,
      verifiedSha256: normalizeSha256(json['verifiedSha256'] as String?),
      signingInfo: Map<String, String>.from(
        json['signingInfo'] as Map? ?? const {},
      ),
      androidInstallErrorDetails: Map<String, String>.from(
        json['androidInstallErrorDetails'] as Map? ?? const {},
      ),
      resignKey:
          json['resignKey'] is Map &&
              json['platform'] == 'Android' &&
              json['kind'] == 'apk'
          ? AndroidSigningKey.fromMap(json['resignKey'] as Map)
          : null,
      resignedSha256: normalizeSha256(json['resignedSha256'] as String?),
      resignPackageName: json['resignPackageName'] as String?,
      originalPackageName: json['originalPackageName'] as String?,
      sourceTaskId: json['sourceTaskId'] as String?,
      rootPackageName: json['rootPackageName'] as String?,
      apkIdentities: {
        for (final package in DownloadPackage.values)
          if ((json['apkIdentities'] as Map?)?[package.name]
              case final Map value)
            package: AndroidApkIdentity.fromMap(value),
      },
      originalAvailable: json['originalAvailable'] as bool? ?? true,
      originalModifiedAt: DateTime.tryParse(
        json['originalModifiedAt'] as String? ?? '',
      ),
      resignedModifiedAt: DateTime.tryParse(
        json['resignedModifiedAt'] as String? ?? '',
      ),
      androidOperationPackage: DownloadPackage.values
          .where((package) => package.name == json['androidOperationPackage'])
          .firstOrNull,
      installedApkPackage: DownloadPackage.values
          .where((package) => package.name == json['installedApkPackage'])
          .firstOrNull,
      removedPackages: {
        for (final package in DownloadPackage.values)
          if ((json['removedPackages'] as List?)?.contains(package.name) ==
              true)
            package,
      },
    );
    task._legacyResignedPath =
        task.wantsResign && json['resignedFileLayout'] != 'sibling';
    if (json['removedPackages'] == null && task.wantsResign) {
      // Older histories only recorded availability after selective deletion.
      if (!task.originalAvailable &&
          task.packageAvailable &&
          task.resignReady) {
        task.removedPackages.add(DownloadPackage.original);
      } else if (task.originalAvailable &&
          !task.packageAvailable &&
          task.resignedSha256 != null) {
        task.removedPackages.add(DownloadPackage.resigned);
      }
    }
    return task;
  }
}
