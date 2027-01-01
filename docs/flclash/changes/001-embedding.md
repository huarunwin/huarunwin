# 001 嵌入、启动与重开

[适配档案](../README.md) · [嵌入边界](../../flclash-adaptation.md#嵌入边界) · [验收索引](../verification.md)

2026-12-27 接入，12-28 修正退出边界。适用于 Android 与桌面。

独立应用自己启动和退出。嵌入版由宿主启动，Fork 创建独立容器和数据库。Android 按入口或已有配置初始化，桌面启动会话与启用代理分开。模块清理或恢复失败时允许只退出模块并重新打开，不能结束宿主。

## 实现位置

- 主仓涉及 [`lib/integrations/flclash/proxy_tab.dart`](../../../lib/integrations/flclash/proxy_tab.dart)、[`lib/main.dart`](../../../lib/main.dart)。
- Fork 涉及 [`lib/embedded.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/embedded.dart)、[`lib/common/embedding.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/embedding.dart)、[`lib/application.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/application.dart)、[`lib/pages/error.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/pages/error.dart)、[`lib/core/service.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/core/service.dart)。
- [相关提交](../upstream.md#适配历史)包括 `cbb1d4b7`、`df70b885`、`5c53ed57`、`c137af46`。

## 升级复核

检查启动失败、退出后重开和重复挂载。桌面内核、托盘、数据库句柄可释放再创建。不得在单例构造期固化嵌入状态。保留独立版原有退出行为。
