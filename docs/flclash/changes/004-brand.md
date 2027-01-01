# 004 品牌与共存

[适配档案](../README.md) · [系统资源与共存](../../proxy-brand.md#数据与系统资源) · [验收索引](../verification.md)

2026-12-29 确认。适用于 Android、macOS、Windows、Linux。

用户看到华润赢的系统入口和权限提示。模块版本、署名、订阅 User-Agent、导入协议和独立版身份保留。Windows 与 Linux 助手、网卡和套接字按平台隔离，系统代理清理前核对归属。

## 实现位置

- 主仓涉及 [`assets/brand/tray`](../../../assets/brand/tray)、[`tool/proxy_icons.py`](../../../tool/proxy_icons.py)。
- Fork 涉及 [`lib/common/constant.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/constant.dart)、[`lib/common/tray.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/tray.dart)、[`lib/common/mitm_trust.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/mitm_trust.dart)、[`services/helper/embedded-names.txt`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/services/helper/embedded-names.txt)、[`plugins/native/rust/src/proxy`](https://github.com/huarunwin/FlClash/tree/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/native/rust/src/proxy)。
- [相关提交](../upstream.md#适配历史)包括 `5670df59`、`03489ab4`。

## 升级复核

使用 `activeHelper` 系列标识。保留旧证书和自定义网卡名，不删除其他应用的配置。分别核对通知、托盘、文档导出、证书信任提示和独立版共存。
