import 'package:flutter/foundation.dart';

import '../data/models.dart';

String? get runningDownloadPlatform => switch (defaultTargetPlatform) {
  TargetPlatform.macOS => 'macOS',
  TargetPlatform.windows => 'Windows',
  TargetPlatform.linux => 'Linux',
  TargetPlatform.android => 'Android',
  TargetPlatform.iOS => 'iOS',
  _ => null,
};

String? directDownloadPlatform({
  required String selected,
  required String? running,
  required Iterable<String> supported,
}) {
  if (running == null || !supported.contains(running)) return null;
  return selected == '全部' || selected == running ? running : null;
}

String downloadPlatformLabel(String platform) =>
    platform == 'macOS' ? 'Mac' : platform;

class ReleaseDownloadPreferences {
  const ReleaseDownloadPreferences({
    required this.platform,
    required this.running,
    this.architecture,
    this.linuxPackageKind,
  });

  final String platform;
  final String? running, architecture, linuxPackageKind;

  List<String> get _kinds => switch (platform) {
    'macOS' => ['dmg', 'zip', 'pkg'],
    'Windows' => ['exe', 'msi', 'msix', 'zip'],
    'Android' => ['apk'],
    'Linux' => [?linuxPackageKind, 'appimage', 'zip'],
    _ => [],
  };

  List<DownloadLink> packages(List<DownloadLink> resources) =>
      resources.where((r) => r.platform == platform && r.isPackage).toList();

  bool _suitable(DownloadLink resource) =>
      running != platform ||
      _kinds.contains(resource.kind) &&
          (architecture == null ||
              [architecture, 'universal'].contains(resource.architecture));

  bool hasSuitableResource(List<DownloadLink> resources) =>
      packages(resources).any(_suitable);

  DownloadLink? recommended(List<DownloadLink> resources) {
    if (platform == 'Windows' && running == platform) {
      return recommendedWindowsPackage(resources, architecture);
    }
    return recommendedByFormat(resources);
  }

  DownloadLink? recommendedByFormat(List<DownloadLink> resources) {
    if (running != platform || architecture == null) return null;
    final candidates = packages(resources);
    for (final arch in [architecture, 'universal']) {
      for (final kind in _kinds) {
        final matches = candidates
            .where((r) => r.architecture == arch && r.kind == kind)
            .toList();
        if (matches.length == 1) return matches.single;
        // Distinct variants at the same priority need an explicit choice.
        if (matches.length > 1) return null;
      }
    }
    return null;
  }

  DownloadLink? initialResource(List<DownloadLink> resources) {
    final best = recommended(resources);
    if (best != null) return best;
    final candidates = packages(resources).where(_suitable);
    if (platform == 'Windows') return candidates.singleOrNull;
    return candidates.firstOrNull;
  }
}

/// A recommendation must identify one real asset for the device architecture.
DownloadLink? recommendedAndroidPackage(
  List<DownloadLink> packages,
  String? architecture,
) {
  if (architecture == null) return null;
  for (final arch in [architecture, 'universal']) {
    final candidates = packages
        .where((p) => p.kind == 'apk' && p.architecture == arch)
        .toList();
    if (candidates.length == 1) return candidates.single;
    if (candidates.length > 1) return null;
  }
  return null;
}

final _windowsVariant = RegExp(
  r'(?:^|[^a-z0-9])(?:dev|development|debug|nightly|preview|alpha|beta|rc|portable)\d*(?:[^a-z0-9]|$)',
  caseSensitive: false,
);
final _windowsSetup = RegExp(
  r'(?:^|[^a-z0-9])(?:setup|installer)(?:[^a-z0-9]|$)',
  caseSensitive: false,
);

bool matchesUpdateVersion(String? version, String? target) {
  if (version == null || target == null || target.trim().isEmpty) return false;
  String normalize(String value) =>
      value.trim().replaceFirst(RegExp(r'^[vV](?=\d)'), '');
  return normalize(version) == normalize(target);
}

bool isWindowsInstaller(DownloadLink file) =>
    file.platform == 'Windows' &&
    const {'exe', 'msi', 'msix'}.contains(file.kind) &&
    !_windowsVariant.hasMatch(
      Uri.parse(file.url).pathSegments.lastOrNull ?? file.label,
    );

bool canInstallWindowsUpdate(
  DownloadLink file,
  String? targetVersion,
  String? architecture,
) =>
    matchesUpdateVersion(file.version, targetVersion) &&
    architecture != null &&
    (file.architecture == architecture || file.architecture == 'universal') &&
    isWindowsInstaller(file);

DownloadLink? recommendedWindowsPackage(
  List<DownloadLink> packages,
  String? architecture,
) {
  if (architecture == null) return null;
  final compatible = packages
      .where(
        (p) =>
            p.platform == 'Windows' &&
            const {'exe', 'msi', 'msix', 'zip'}.contains(p.kind) &&
            (p.architecture == architecture || p.architecture == 'universal'),
      )
      .toList();
  String filename(DownloadLink package) =>
      Uri.parse(package.url).pathSegments.lastOrNull ?? package.label;
  final installers = compatible.where(isWindowsInstaller).toList();
  final architectures = [architecture, 'universal'];
  for (final arch in architectures) {
    for (final kind in ['exe', 'msi', 'msix']) {
      final matches = installers.where(
        (p) => p.architecture == arch && p.kind == kind,
      );
      if (matches.isEmpty) continue;
      if (kind == 'exe') {
        final setups = matches.where(
          (p) => _windowsSetup.hasMatch(filename(p)),
        );
        if (setups.isNotEmpty) return setups.singleOrNull;
      }
      return matches.singleOrNull;
    }
  }
  // A portable-only release can still have a unique native download.
  for (final arch in architectures) {
    final matches = compatible.where((p) => p.architecture == arch);
    if (matches.isNotEmpty) return matches.singleOrNull;
  }
  return null;
}
