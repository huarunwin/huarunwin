# 007 Android 原生接入

[适配档案](../README.md) · [Android 对齐计划](../../proxy-dashboard.md#android-功能对齐计划) · [验收索引](../verification.md)

2026-12-27 接入，12-29 调整系统入口。适用于 Android。

宿主继承 Fork 的原生入口，共用 VPN 服务和状态管理。通知和快捷操作回到宿主，代理插件只接管支持的 `install-config` 链接。嵌入版文件选择器额外隐藏 Tailscale 目录及流量数据库。

## 实现位置

- 主仓涉及 [`android/app/src/main/AndroidManifest.xml`](../../../android/app/src/main/AndroidManifest.xml)、[`lib/integrations/flclash/proxy_tab.dart`](../../../lib/integrations/flclash/proxy_tab.dart)。
- Fork 涉及 [`android/app/src/main/kotlin/com/follow/clash/ServiceStateHost.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/app/src/main/kotlin/com/follow/clash/ServiceStateHost.kt)、[`android/common/src/main/java/com/follow/clash/common/Components.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/common/src/main/java/com/follow/clash/common/Components.kt)、[`android/service/src/main/java/com/follow/clash/service/FilesProvider.kt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/android/service/src/main/java/com/follow/clash/service/FilesProvider.kt)。
- [相关提交](../upstream.md#适配历史)包括 `cbb1d4b7`、`fc9d7c2a`、`5670df59`、`03489ab4`。

## 升级复核

检查 VPN 授权与撤销、开机恢复、通知冷启动、订阅导入和 APK 接收互不干扰。保留前后台同一套模块状态和系统确认流程。
