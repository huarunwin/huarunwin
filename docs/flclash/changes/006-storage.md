# 006 存储与备份

[适配档案](../README.md) · [独立初始化与数据范围](../../proxy-dashboard.md#独立初始化与数据范围) · [验收索引](../verification.md)

2026-12-27 确立独立存储，12-29 隔离备份路径。适用于 Android 与桌面。

模块使用 `flclash_module/` 目录与 `flclash_module.` 偏好前缀。旧宿主数据原地保留，无自动迁移、补迁或删除。继续由 FlClash 处理自身数据升级、导入和恢复。WebDAV 新备份写入 HuarunWin/Proxy/，旧 `FlClash/` 仅供主动导入。

## 实现位置

- 主仓涉及 [`lib/integrations/flclash/proxy_tab.dart`](../../../lib/integrations/flclash/proxy_tab.dart)。
- Fork 涉及 [`lib/common/path.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/path.dart)、[`lib/common/preferences.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/preferences.dart)、[`lib/common/dav_client.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/dav_client.dart)、[`lib/database/database.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/database/database.dart)、[`lib/views/backup_and_restore.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/views/backup_and_restore.dart)。
- [相关提交](../upstream.md#适配历史)包括 `8822c7ce`、`fc9d7c2a`、`5670df59`。

## 升级复核

早期 `ade176e4` 的迁移试验已取消。核对空数据、有旧宿主数据和已配置模块的启动。确认本地与 WebDAV 恢复失败可回退，模块重置不会清除宿主数据。
