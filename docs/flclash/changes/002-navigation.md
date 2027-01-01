# 002 导航与弹层

[适配档案](../README.md) · [导航与弹层规则](../../flclash-adaptation.md#android-导航与弹层规则) · [验收索引](../verification.md)

2026-12-27 确认。适用于 Android 与桌面。iOS 不变。

将原生可用页签接入宿主，避免出现两套主导航。窄屏常规模式为发现、VPS、机场、翻墙、设置。翻墙优先按原生条件展示代理页签，在设置前放发现。900 dp 起均展示资源和翻墙两组，按模式交换顺序。

## 实现位置

- 主仓涉及 [`lib/ui/home.dart`](../../../lib/ui/home.dart)、[`lib/ui/navigation_mode.dart`](../../../lib/ui/navigation_mode.dart)、[`lib/ui/settings.dart`](../../../lib/ui/settings.dart)。
- Fork 涉及 [`lib/pages/home.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/pages/home.dart)、[`lib/pages/scan.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/pages/scan.dart)、[`lib/common/dialog.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/dialog.dart)、[`lib/views/tools.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/tools.dart)。
- [相关提交](../upstream.md#适配历史)包括 `03456a99`、`0e55bcd2`、`5c53ed57`。

2027-01-01 按用户确认的全平台布局，宿主 [`lib/ui/settings.dart`](../../../lib/ui/settings.dart) 在外观下方、代理工具之前加入[我的收藏](../../features.md#我的收藏)。两种模式都通过宿主导航器打开，升级时保留该顺序和返回路径。无需修改 Fork 或增加一级页签。实际范围见[验证记录](../../verification.md#2027-01-01-本地收藏)。

2027-01-01 用户进一步确认将[百科](../../features.md#目录与百科)从发现页移到我的收藏下方。升级时保留两张独立卡片及宿主返回路径，代理工具仍位于两张卡片之后。仅调整宿主 `lib/ui/home.dart` 和 `lib/ui/settings.dart`，未改 Fork。实际范围见[验证记录](../../verification.md#2027-01-01-百科入口)。

## 升级复核

导航只在首层。扫码、子页面和弹层覆盖导航。切换模式留在设置，分别记忆手动选择。检查横竖屏、跨 900 dp、隐藏扫码、通知回跳和连接保活。
