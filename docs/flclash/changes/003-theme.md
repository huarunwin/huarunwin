# 003 外观与窗口

[适配档案](../README.md) · [桌面与宽屏](../../flclash-adaptation.md#桌面与宽屏) · [验收索引](../verification.md)

2026-12-27 确认，12-28 补齐隔离。适用于 Android 与桌面，按平台适用。

代理初始跟随宿主主题和明暗，保留用户切回自定义的能力。嵌入版隐藏独立导航栏样式、Tab 切换动画和退出时最小化。Android 最近任务设置须说明影响整个应用。

## 实现位置

- 主仓涉及 [`lib/ui/theme.dart`](../../../lib/ui/theme.dart)、[`lib/ui/home.dart`](../../../lib/ui/home.dart)、[`lib/ui/mac_window.dart`](../../../lib/ui/mac_window.dart)。
- Fork 涉及 [`lib/providers/state/theme.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/state/theme.dart)、[`lib/views/theme.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/theme.dart)、[`lib/views/config/general.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/config/general.dart)、[`lib/common/window.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/window.dart)、[`lib/manager/window_manager.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/manager/window_manager.dart)。
- [相关提交](../upstream.md#适配历史)包括 `df70b885`、`c137af46`。

## 升级复核

宿主控制窗口显隐与材质。代理不得因静默启动隐藏窗口或改写模糊效果。检查合并设置和导航的宿主字号、扫码深色界面、切换主题后首层和连接状态。
