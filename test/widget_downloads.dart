import 'package:huarunwin/services/downloads.dart';
import 'package:huarunwin/services/installed_apps.dart';

/// Layout and navigation tests must not query the host package database.
/// Linux reads it directly, outside the mocked platform method channel.
class WidgetDownloads extends DownloadManager {
  WidgetDownloads(super.directory) : super(installer: _EmptyInventory());
}

class _EmptyInventory extends NativeInstaller {
  @override
  Future<List<InstalledApplication>> installedApplications() async => const [];
}
