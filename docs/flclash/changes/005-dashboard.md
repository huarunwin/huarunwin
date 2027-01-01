# 005 仪表盘与工具

[适配档案](../README.md) · [仪表盘与工具](../../proxy-dashboard.md#工具与配置) · [验收索引](../verification.md)

2026-12-27 确认。适用于 Android 与桌面嵌入版。

嵌入时直达仪表盘，省略独立声明和复述，保留系统授权与信任确认。新布局从当前出站及启停开始，依次为出站模式、配置、代理组、网络速度。已有布局不重排。独立关于页的项目链接由宿主软件许可承接。

## 实现位置

- 主仓涉及 [`lib/ui/licenses_page.dart`](../../../lib/ui/licenses_page.dart)、[`lib/ui/settings.dart`](../../../lib/ui/settings.dart)、[`lib/ui/home.dart`](../../../lib/ui/home.dart)。
- Fork 涉及 [`lib/models/config.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/models/config.dart)、[`lib/views/dashboard/dashboard.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/dashboard/dashboard.dart)、[`lib/views/tools.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/tools.dart)、[`lib/widgets/developer_mode_detector.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/widgets/developer_mode_detector.dart)、[`lib/views/developer.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/developer.dart)。
- [相关提交](../upstream.md#适配历史)包括 `183bb972`、`22fa7783`、`0e55bcd2`、`c137af46`。

## 升级复核

窄屏常规模式保留管理配置、工具、编辑三个操作。翻墙优先及宽屏只保留原版编辑。常规页版本号连点五次可启用开发者模式。不要恢复独立版更新或测试下载入口，保留订阅和资源更新。
