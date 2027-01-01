part of 'downloads.dart';

class NativeInstaller {
  NativeInstaller({LinuxInstaller? linuxInstaller})
    : linux = linuxInstaller ?? LinuxInstaller();
  final LinuxInstaller linux;
  final _signingUses = <String, int>{};
  static const channel = MethodChannel('win.huarun/installer');
  static final _progressListeners =
      <
        Object,
        ({String package, void Function(Map<String, String>) callback})
      >{};

  static Future<void> _progress(MethodCall call) async {
    if (call.method != 'installProgress' || call.arguments is! Map) return;
    final event = <String, String>{
      for (final entry in (call.arguments as Map).entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    };
    for (final listener in List.of(_progressListeners.values)) {
      if (listener.package == event['package']) listener.callback(event);
    }
  }

  Future<List<InstalledApplication>> installedApplications() async {
    if (Platform.isLinux) return linux.installedApplications();
    final result = await channel.invokeListMethod<Object?>(
      'installedApplications',
    );
    return [
      for (final item in result ?? const [])
        InstalledApplication.fromMap(Map<Object?, Object?>.from(item as Map)),
    ];
  }

  Future<String?> architecture() async => Platform.isLinux
      ? (await linux.systemInfo()).architecture
      : channel.invokeMethod<String>('architecture');
  Future<LinuxSystemInfo> linuxSystemInfo() => linux.systemInfo();
  Future<String> installAppImage(String path, {String? expectedSha256}) =>
      linux.installAppImage(path, expectedSha256: expectedSha256);
  Future<void> openLinuxPackage(String path) => linux.openPackage(path);
  Future<void> openAppImage(String path) => linux.openAppImage(path);
  Future<void> openLinuxApplication(String path) =>
      linux.openInstalledApplication(path);
  Future<void> revealLinux(String path) => linux.reveal(path);
  Future<String> install(
    String package, {
    required bool removeQuarantine,
    bool authorize = false,
    Map<String, String>? quitApplication,
    Map<String, String>? signerApproval,
    void Function(Map<String, String>)? onProgress,
  }) async {
    final token = Object();
    if (onProgress != null) {
      _progressListeners[token] = (package: package, callback: onProgress);
      channel.setMethodCallHandler(_progress);
    }
    try {
      final result = await channel.invokeMethod<String>('install', {
        'package': package,
        'removeQuarantine': removeQuarantine,
        'authorize': authorize,
        'quitApplication': ?quitApplication,
        'signerApproval': ?signerApproval,
      });
      if (result == null) {
        throw PlatformException(code: 'installation', message: '安装未返回结果。');
      }
      return result;
    } finally {
      _progressListeners.remove(token);
    }
  }

  Future<void> openPackage(String file, {String? expectedSha256}) async {
    final opened = await channel.invokeMethod<bool>('openPackage', {
      'path': file,
      'expectedSha256': ?expectedSha256,
    });
    if (opened != true) {
      throw PlatformException(
        code: 'open_package',
        message: '无法打开安装包，请使用“查看文件”手动打开。',
      );
    }
  }

  Future<void> reveal(String file) async =>
      channel.invokeMethod<void>('reveal', {'path': file});
  Future<void> openApp(String file) async =>
      channel.invokeMethod<void>('openApp', {'path': file});

  Future<String> installApk(
    String file, {
    String? expectedSha256,
    AndroidInstallMethod method = AndroidInstallMethod.huarun,
    void Function(Map<String, String>)? onProgress,
  }) async {
    final token = Object();
    if (onProgress != null) {
      _progressListeners[token] = (package: file, callback: onProgress);
      channel.setMethodCallHandler(_progress);
    }
    try {
      final result = await channel.invokeMethod<String>('installApk', {
        'path': file,
        'expectedSha256': ?expectedSha256,
        if (method != AndroidInstallMethod.huarun) 'method': method.name,
      });
      if (result == null || result.isEmpty) {
        throw PlatformException(code: 'installation', message: '安装未返回结果。');
      }
      return result;
    } finally {
      _progressListeners.remove(token);
    }
  }

  Future<AndroidPackageInfo> inspectApk(String file) async {
    final result = await channel.invokeMapMethod<Object?, Object?>(
      'inspectApk',
      {'path': file},
    );
    if (result == null || result['packageName'] is! String) {
      throw PlatformException(code: 'package', message: '无法读取 APK 信息。');
    }
    return AndroidPackageInfo.fromMap(result);
  }

  Future<AndroidApkIdentity> apkIdentity(String file) async {
    final result = await channel.invokeMapMethod<Object?, Object?>(
      'apkIdentity',
      {'path': file},
    );
    if (result == null) throw const FormatException('无法读取 APK 信息。');
    return AndroidApkIdentity.fromMap(result);
  }

  Future<List<AndroidSigningKey>> apkSigningKeys() async => [
    for (final value
        in await channel.invokeListMethod<Object?>('apkSigningKeys') ??
            const [])
      AndroidSigningKey.fromMap(value as Map),
  ];

  Future<AndroidSigningKey> createApkSigningKey() async =>
      AndroidSigningKey.fromMap(
        (await channel.invokeMapMethod<Object?, Object?>(
          'createApkSigningKey',
        ))!,
      );

  Future<({AndroidSigningKey key, bool created})> resolveApkSigningKey({
    AndroidSigningKey? selected,
  }) async {
    final result = await channel.invokeMapMethod<Object?, Object?>(
      'resolveApkSigningKey',
      {
        if (selected != null) ...{
          'keyId': selected.id,
          'expectedCertificateSha256': selected.certificateSha256,
        },
      },
    );
    if (result == null) {
      throw PlatformException(code: 'signing_key', message: '无法取得签名密钥，请重试。');
    }
    return (
      key: AndroidSigningKey.fromMap(result),
      created: result['created'] == true,
    );
  }

  Future<AndroidSigningKey?> exportApkSigningKey(
    AndroidSigningKey key, {
    required String password,
  }) async {
    final result = await channel.invokeMapMethod<Object?, Object?>(
      'exportApkSigningKey',
      {
        'keyId': key.id,
        'expectedCertificateSha256': key.certificateSha256,
        'password': password,
      },
    );
    return result == null ? null : AndroidSigningKey.fromMap(result);
  }

  Future<AndroidSigningKey?> importApkSigningKey({
    required String password,
  }) async {
    final result = await channel.invokeMapMethod<Object?, Object?>(
      'importApkSigningKey',
      {'password': password},
    );
    return result == null ? null : AndroidSigningKey.fromMap(result);
  }

  bool isSigningKeyInUse(AndroidSigningKey key) =>
      _signingUses.containsKey(key.id);

  Future<T> _whileUsingSigningKey<T>(
    AndroidSigningKey key,
    Future<T> Function() operation,
  ) async {
    _signingUses.update(key.id, (count) => count + 1, ifAbsent: () => 1);
    try {
      return await operation();
    } finally {
      final remaining = _signingUses[key.id]! - 1;
      if (remaining == 0) {
        _signingUses.remove(key.id);
      } else {
        _signingUses[key.id] = remaining;
      }
    }
  }

  Future<void> deleteApkSigningKey(AndroidSigningKey key) async {
    if (isSigningKeyInUse(key)) {
      throw PlatformException(
        code: 'signing_key_busy',
        message: '这把密钥正在用于重签，请在任务结束后再删除。',
      );
    }
    await channel.invokeMethod<void>('deleteApkSigningKey', {
      'keyId': key.id,
      'expectedCertificateSha256': key.certificateSha256,
      'expectedDefault': key.isDefault,
    });
  }

  Future<AndroidResignResult> resignApk(
    String file, {
    required AndroidSigningKey key,
    required String expectedSourceSha256,
    String? packageName,
  }) async => AndroidResignResult.fromMap(
    (await channel.invokeMapMethod<Object?, Object?>('resignApk', {
      'path': file,
      'keyId': key.id,
      'expectedSourceSha256': expectedSourceSha256,
      'expectedCertificateSha256': key.certificateSha256,
      'packageName': ?packageName,
    }))!,
  );

  Future<bool> isAndroidPackageInstalled(String packageName) async {
    final result = await channel.invokeMethod<bool>('isPackageInstalled', {
      'packageName': packageName,
    });
    if (result == null) {
      throw PlatformException(code: 'package_status', message: '无法检查应用安装状态。');
    }
    return result;
  }

  Future<AndroidPackageInfo> androidAppStatus({
    String? packageName,
    String? path,
  }) async {
    final result = await channel.invokeMapMethod<Object?, Object?>(
      'androidAppStatus',
      {'packageName': ?packageName, 'path': ?path},
    );
    if (result == null || result['packageName'] is! String) {
      throw PlatformException(code: 'package_status', message: '无法读取应用版本。');
    }
    return AndroidPackageInfo.fromMap(result);
  }

  Future<void> openAndroidApp(String packageName) async => channel
      .invokeMethod<void>('openAndroidApp', {'packageName': packageName});

  /// Returns when the system UI closes, without implying uninstallation.
  Future<void> uninstallAndroidApp(String packageName) async => channel
      .invokeMethod<void>('uninstallAndroidApp', {'packageName': packageName});

  Future<void> uninstallApplication(
    InstalledApplication application, {
    Map<String, String>? authorizationTarget,
  }) async {
    if (Platform.isLinux) {
      if (application.path.isNotEmpty) {
        await linux.uninstallAppImage(application.path);
      } else {
        await linux.uninstallPackage(
          application.uninstallId!,
          application.version,
        );
      }
      return;
    }
    await channel.invokeMethod<void>('uninstallApplication', {
      'path': application.path,
      'bundleIdentifier': application.bundleIdentifier,
      'uninstallId': application.uninstallId,
      'version': application.version,
      'name': application.names.firstOrNull ?? '',
      'authorizationTarget': ?authorizationTarget,
    });
  }

  Future<void> openApplicationSettings() =>
      channel.invokeMethod<void>('openApplicationSettings');
}
