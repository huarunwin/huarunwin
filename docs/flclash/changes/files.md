# Fork 逐文件差异

[适配档案](../README.md) · [适配历史](../upstream.md) · [完整代码对比](../../flclash-adaptation.md#适配差异清单)

2027-01-01 核对上游 `3bd22c49` 至 Fork `03489ab4`。按 Git 重命名识别结果共 131 项，新增 6 个文件、修改 121 个文件、原样移动 4 个文件。共增加 4,158 行，删除 459 行。包含资源、生成文件和测试，不含主仓接入代码，也不包含已在中间提交撤销的修改。

文件链接固定到当时的 Fork 提交。在主仓使用以下命令复核快照。按版本升级时替换两端提交，重新核对路径与统计。查看单个文件的具体改动时，在第二条命令末尾加 `-- <Fork 内相对路径>`，移动文件需同时提供新旧路径。

```sh
git -C third_party/FlClash diff --find-renames --shortstat 3bd22c49 03489ab4
git -C third_party/FlClash diff --find-renames 3bd22c49 03489ab4
git -C third_party/FlClash diff --find-renames --name-status 3bd22c49 03489ab4
```

## 仓库约定与子模块

| 变更 | Fork 内路径 |
| --- | --- |
| 修改 | [`.gitmodules`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/.gitmodules) |
| 修改 | [`AGENTS.md`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/AGENTS.md) |

## Android 原生接入与资源

| 变更 | Fork 内路径 |
| --- | --- |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/Ext.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/Ext.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/FlClashApplication.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/FlClashApplication.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/MainActivity.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/MainActivity.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/ServiceStateHost.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/ServiceStateHost.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/SystemCaStore.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/SystemCaStore.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/UsageCollector.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/UsageCollector.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/models/State.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/models/State.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/plugins/AppSystemActions.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/plugins/AppSystemActions.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/plugins/LinkPlugin.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/plugins/LinkPlugin.kt) |
| 修改 | [`android/app/src/main/kotlin/com/follow/clash/plugins/WifiSsidPlugin.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/plugins/WifiSsidPlugin.kt) |
| 修改 | [`android/common/src/main/java/com/follow/clash/common/Components.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/common/src/main/java/com/follow/clash/common/Components.kt) |
| 修改 | [`android/common/src/main/java/com/follow/clash/common/Ext.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/common/src/main/java/com/follow/clash/common/Ext.kt) |
| 修改 | [`android/common/src/main/java/com/follow/clash/common/GlobalState.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/common/src/main/java/com/follow/clash/common/GlobalState.kt) |
| 移动 | `android/app/src/main/res/drawable/ic_shortcut_start.xml` → [`android/common/src/main/res/drawable/ic_shortcut_start.xml`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/common/src/main/res/drawable/ic_shortcut_start.xml) |
| 移动 | `android/app/src/main/res/drawable/ic_shortcut_stop.xml` → [`android/common/src/main/res/drawable/ic_shortcut_stop.xml`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/common/src/main/res/drawable/ic_shortcut_stop.xml) |
| 移动 | `android/app/src/main/res/drawable/ic_shortcut_toggle.xml` → [`android/common/src/main/res/drawable/ic_shortcut_toggle.xml`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/common/src/main/res/drawable/ic_shortcut_toggle.xml) |
| 移动 | `android/app/src/main/res/values/colors.xml` → [`android/common/src/main/res/values/colors.xml`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/common/src/main/res/values/colors.xml) |
| 修改 | [`android/core/build.gradle.kts`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/core/build.gradle.kts) |
| 修改 | [`android/service/src/main/java/com/follow/clash/service/FilesProvider.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/service/src/main/java/com/follow/clash/service/FilesProvider.kt) |
| 修改 | [`android/service/src/main/java/com/follow/clash/service/models/NotificationParams.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/service/src/main/java/com/follow/clash/service/models/NotificationParams.kt) |
| 修改 | [`android/service/src/main/java/com/follow/clash/service/modules/NotificationModule.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/service/src/main/java/com/follow/clash/service/modules/NotificationModule.kt) |
| 修改 | [`android/tests/service/FilesProviderTest.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/tests/service/FilesProviderTest.kt) |

## 翻译源文件

| 变更 | Fork 内路径 |
| --- | --- |
| 修改 | [`arb/intl_en.arb`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/arb/intl_en.arb) |
| 修改 | [`arb/intl_es.arb`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/arb/intl_es.arb) |
| 修改 | [`arb/intl_fr.arb`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/arb/intl_fr.arb) |
| 修改 | [`arb/intl_ja.arb`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/arb/intl_ja.arb) |
| 修改 | [`arb/intl_ko.arb`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/arb/intl_ko.arb) |
| 修改 | [`arb/intl_ru.arb`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/arb/intl_ru.arb) |
| 修改 | [`arb/intl_zh.arb`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/arb/intl_zh.arb) |

## Dart 实现与生成文件

| 变更 | Fork 内路径 |
| --- | --- |
| 修改 | [`lib/application.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/application.dart) |
| 修改 | [`lib/bootstrap.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/bootstrap.dart) |
| 修改 | [`lib/common/app_localizations.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/app_localizations.dart) |
| 修改 | [`lib/common/app_ports.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/app_ports.dart) |
| 修改 | [`lib/common/common.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/common.dart) |
| 修改 | [`lib/common/constant.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/constant.dart) |
| 修改 | [`lib/common/dav_client.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/dav_client.dart) |
| 修改 | [`lib/common/dialog.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/dialog.dart) |
| 新增 | [`lib/common/embedding.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/embedding.dart) |
| 修改 | [`lib/common/launch.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/launch.dart) |
| 修改 | [`lib/common/lock.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/lock.dart) |
| 修改 | [`lib/common/mitm_export.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/mitm_export.dart) |
| 修改 | [`lib/common/mitm_trust.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/mitm_trust.dart) |
| 修改 | [`lib/common/package.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/package.dart) |
| 修改 | [`lib/common/path.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/path.dart) |
| 修改 | [`lib/common/preferences.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/preferences.dart) |
| 修改 | [`lib/common/proxy.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/proxy.dart) |
| 修改 | [`lib/common/request.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/request.dart) |
| 修改 | [`lib/common/system.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/system.dart) |
| 修改 | [`lib/common/tray.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/tray.dart) |
| 修改 | [`lib/common/window.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/window.dart) |
| 修改 | [`lib/core/api/mapping.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/api/mapping.dart) |
| 修改 | [`lib/core/controller.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/controller.dart) |
| 修改 | [`lib/core/desktop/helper_client.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/desktop/helper_client.dart) |
| 修改 | [`lib/core/desktop/lifecycle.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/desktop/lifecycle.dart) |
| 修改 | [`lib/core/desktop/privilege.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/desktop/privilege.dart) |
| 修改 | [`lib/core/error_message.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/error_message.dart) |
| 修改 | [`lib/core/lib.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/lib.dart) |
| 修改 | [`lib/core/service.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/service.dart) |
| 修改 | [`lib/database/database.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/database/database.dart) |
| 修改 | [`lib/database/usage.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/database/usage.dart) |
| 新增 | [`lib/embedded.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/embedded.dart) |
| 修改 | [`lib/features/connection/mitm_exchange_menu.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/features/connection/mitm_exchange_menu.dart) |
| 修改 | [`lib/features/connection/tracker_mitm_host.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/features/connection/tracker_mitm_host.dart) |
| 修改 | [`lib/features/mitm/module_editor.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/features/mitm/module_editor.dart) |
| 修改 | [`lib/l10n/l10n.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/l10n/l10n.dart) |
| 修改 | [`lib/l10n/l10n_en.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/l10n/l10n_en.dart) |
| 修改 | [`lib/l10n/l10n_es.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/l10n/l10n_es.dart) |
| 修改 | [`lib/l10n/l10n_fr.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/l10n/l10n_fr.dart) |
| 修改 | [`lib/l10n/l10n_ja.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/l10n/l10n_ja.dart) |
| 修改 | [`lib/l10n/l10n_ko.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/l10n/l10n_ko.dart) |
| 修改 | [`lib/l10n/l10n_ru.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/l10n/l10n_ru.dart) |
| 修改 | [`lib/l10n/l10n_zh.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/l10n/l10n_zh.dart) |
| 修改 | [`lib/manager/window_manager.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/manager/window_manager.dart) |
| 修改 | [`lib/models/config.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/models/config.dart) |
| 修改 | [`lib/pages/error.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/pages/error.dart) |
| 修改 | [`lib/pages/home.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/pages/home.dart) |
| 修改 | [`lib/pages/scan.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/pages/scan.dart) |
| 修改 | [`lib/providers/actions/setup_tun.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/actions/setup_tun.dart) |
| 修改 | [`lib/providers/actions/store.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/actions/store.dart) |
| 修改 | [`lib/providers/actions/system.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/actions/system.dart) |
| 修改 | [`lib/providers/generated/action.g.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/generated/action.g.dart) |
| 修改 | [`lib/providers/generated/state.g.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/generated/state.g.dart) |
| 修改 | [`lib/providers/http.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/http.dart) |
| 修改 | [`lib/providers/state/theme.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/state/theme.dart) |
| 修改 | [`lib/ui/fonts.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/ui/fonts.dart) |
| 修改 | [`lib/ui/list_item.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/ui/list_item.dart) |
| 修改 | [`lib/views/about.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/about.dart) |
| 修改 | [`lib/views/backup_and_restore.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/backup_and_restore.dart) |
| 修改 | [`lib/views/config/general.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/config/general.dart) |
| 修改 | [`lib/views/config/mitm.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/config/mitm.dart) |
| 修改 | [`lib/views/config/mitm_certificate.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/config/mitm_certificate.dart) |
| 修改 | [`lib/views/config/mitm_module_detail.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/config/mitm_module_detail.dart) |
| 修改 | [`lib/views/config/on_demand.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/config/on_demand.dart) |
| 修改 | [`lib/views/config/tailscale_status.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/config/tailscale_status.dart) |
| 修改 | [`lib/views/dashboard/dashboard.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/dashboard/dashboard.dart) |
| 修改 | [`lib/views/dashboard/widgets/exit_flag_globe.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/dashboard/widgets/exit_flag_globe.dart) |
| 修改 | [`lib/views/dashboard/widgets/live_status_builtin.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/dashboard/widgets/live_status_builtin.dart) |
| 修改 | [`lib/views/dashboard/widgets/service_status_badge.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/dashboard/widgets/service_status_badge.dart) |
| 修改 | [`lib/views/developer.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/developer.dart) |
| 修改 | [`lib/views/profiles/add.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/profiles/add.dart) |
| 修改 | [`lib/views/profiles/profiles.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/profiles/profiles.dart) |
| 修改 | [`lib/views/theme.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/theme.dart) |
| 修改 | [`lib/views/theme_preview.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/theme_preview.dart) |
| 修改 | [`lib/views/theme_summary.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/theme_summary.dart) |
| 修改 | [`lib/views/tools.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/tools.dart) |
| 新增 | [`lib/widgets/developer_mode_detector.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/widgets/developer_mode_detector.dart) |

## 平台插件与构建钩子

| 变更 | Fork 内路径 |
| --- | --- |
| 修改 | [`plugins/native/hook/build.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/native/hook/build.dart) |
| 修改 | [`plugins/native/rust/src/proxy/macos.rs`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/native/rust/src/proxy/macos.rs) |
| 修改 | [`plugins/native/rust/src/proxy/mod.rs`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/native/rust/src/proxy/mod.rs) |
| 修改 | [`plugins/native/rust/src/proxy/windows.rs`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/native/rust/src/proxy/windows.rs) |
| 修改 | [`plugins/setup/hook/build.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/setup/hook/build.dart) |
| 修改 | [`plugins/setup/setup_hooks/lib/src/build.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/setup/setup_hooks/lib/src/build.dart) |
| 修改 | [`plugins/setup/setup_hooks/lib/src/core_builder.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/setup/setup_hooks/lib/src/core_builder.dart) |
| 新增 | [`plugins/setup/setup_hooks/lib/src/embedded.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/setup/setup_hooks/lib/src/embedded.dart) |
| 修改 | [`plugins/setup/setup_hooks/lib/src/rust_builder.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/setup/setup_hooks/lib/src/rust_builder.dart) |

## 桌面助手

| 变更 | Fork 内路径 |
| --- | --- |
| 修改 | [`services/helper/build.rs`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/services/helper/build.rs) |
| 新增 | [`services/helper/embedded-names.txt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/services/helper/embedded-names.txt) |
| 修改 | [`services/helper/src/service/linux.rs`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/services/helper/src/service/linux.rs) |

## 测试与静态约束

| 变更 | Fork 内路径 |
| --- | --- |
| 修改 | [`test/common/mitm_trust_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/common/mitm_trust_test.dart) |
| 修改 | [`test/common/tray_lifecycle_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/common/tray_lifecycle_test.dart) |
| 修改 | [`test/core/lib_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/core/lib_test.dart) |
| 修改 | [`test/core/service_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/core/service_test.dart) |
| 新增 | [`test/embedded_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/embedded_test.dart) |
| 修改 | [`test/lint/length_ratchets.txt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/lint/length_ratchets.txt) |
| 修改 | [`test/lint/visible_for_testing.txt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/lint/visible_for_testing.txt) |
| 修改 | [`test/models/config_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/models/config_test.dart) |
| 修改 | [`test/pages/scan_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/pages/scan_test.dart) |
| 修改 | [`test/views/general_config_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/views/general_config_test.dart) |
| 修改 | [`test/views/tools_test.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/test/views/tools_test.dart) |
