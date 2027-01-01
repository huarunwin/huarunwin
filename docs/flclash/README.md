# FlClash 适配档案

[项目文档](../README.md) · [项目约定](../../AGENTS.md#flclash-讨论与维护) · [适配规范与差异清单](../flclash-adaptation.md)

讨论代理需求时先读[维护规则](rules.md)和[决策索引](decisions.md)。下表按功能定位改动，每项列出适用范围、实现位置和升级时要保留的行为。编号在后续版本中保持不变。

| 编号 | 适配项 | 涉及范围 |
| --- | --- | --- |
| [001](changes/001-embedding.md) | 嵌入、启动与重开 | 入口、异常恢复、退出边界、独立运行 |
| [002](changes/002-navigation.md) | 导航与弹层 | 双导航、宽屏、扫码与返回 |
| [003](changes/003-theme.md) | 外观与窗口 | 主题、字号、独立版设置和窗口所有权 |
| [004](changes/004-brand.md) | 品牌与共存 | 系统身份、托盘、证书、助手和系统代理 |
| [005](changes/005-dashboard.md) | 仪表盘与工具 | 卡片顺序、工具、声明、开发者模式和更新 |
| [006](changes/006-storage.md) | 存储与备份 | 目录、偏好、数据库、WebDAV 及历史方案 |
| [007](changes/007-android.md) | Android 原生接入 | VPN 服务、通知、外部链接、文件可见性 |
| [008](changes/008-build.md) | 构建、信任与许可 | JNI、桌面构建、CA、内核和依赖 |
| [宿主扩展](extensions/README.md) | ONQ、WebRTC 等 | 区分已暂停的实现与讨论中的建议 |

## 按任务查找

- 查某个版本改过什么，见[上游与适配提交](upstream.md)和[逐文件差异](changes/files.md)。文件清单只统计 Fork，主仓接入位置见各编号条目。
- 同步上游、更新指针或处理冲突，见[升级步骤](upgrade.md)。核对完成情况，见[验收索引](verification.md)。
- 查产品布局与剩余差异，见[仪表盘实施方案](../proxy-dashboard.md)和[代理品牌与共存](../proxy-brand.md)。原有规范、决策表及验证记录继续在原址维护，本文提供检索入口。

代码路径以各条目注明的仓库根目录为准。主仓中的 `third_party/FlClash` 指向组织 Fork，独立版和嵌入版共用该仓库。
