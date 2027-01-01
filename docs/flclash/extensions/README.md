# 宿主扩展与提案

[适配档案](../README.md) · [决策索引](../decisions.md)

## ONQ

**2027-01-01 起暂时隐藏。** 所有平台及构建均关闭「网络质量」、设置分组、侧栏、分享卡片与测速后弹窗，Debug 也不例外。仅在用户明确要求后按指定范围恢复。保留既有数据，暂停 ONQ 记录和邀请，FlClash 原生测速照常可用。

主仓 `lib/main.dart` 控制存储初始化。维护时一并检查 `lib/ui/home.dart`、`lib/ui/settings.dart` 和 `lib/integrations/flclash/proxy_tab.dart`，避免重新挂载监听器。保留的[实现说明](../../onq-client.md)与[隐藏后的验证范围](../../verification.md#2027-01-01-暂时隐藏-onq-入口)分开阅读。

## WebRTC

**仅讨论，未批准实施。** 曾讨论 Android 泄露检测、防护与复检。Fork 的 `lib/features/form/rule_preset.dart` 已有屏蔽常见 STUN 端口的预设。该预设不能证明所有浏览器、端口或分流路径都已受保护。尚未决定入口、默认值、检测服务或 VPN 行为，不据此调整代理规则或新增入口。
