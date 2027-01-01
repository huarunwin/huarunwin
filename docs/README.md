# 项目文档

[返回项目首页](../README.md)

| 文档 | 内容 |
| --- | --- |
| [功能与界面](features.md) | 应用目录、公开栏目、响应式布局与交互说明 |
| [FlClash 适配档案](flclash/README.md) | 讨论和维护代理的起点，按编号查规则、用户决定、Fork 改动、宿主扩展和验证范围 |
| [FlClash 适配规范与差异清单](flclash-adaptation.md) | 代理开发必读，包含允许的差异、[上游新功能确认流程](flclash-adaptation.md#上游新功能确认流程)、用户决定和升级验收 |
| [代理仪表盘实施方案](proxy-dashboard.md) | FlClash Fork 与子模块、Android 与桌面嵌入架构、功能规划与验收进度 |
| [代理品牌与共存](proxy-brand.md) | 2026-12-29 确认的应用身份、系统资源隔离、兼容策略及实施进度 |
| [运行与构建](development.md) | Flutter 工具链、本地运行、各平台构建与产物 |
| [数据与结构](architecture.md) | HTML 解析、缓存、筛选排序、模块职责及下载来源 |
| [内容来源与静态镜像](content-sources.md) | 来源切换、GH-Proxy 图片与文件加速、HTML 版本资料、缓存隔离与镜像同步 |
| [安装流程](installation.md) | Android 安装与重签、Linux 客户端运行与软件包安装、Windows 系统交接、Mac 管理员助手及各平台卸载 |
| [发布与许可](releasing.md) | GitHub Actions、Android 自托管 runner、分发、项目与第三方许可、图标生成 |
| [英国公司持有与美区 iOS 发行预算](uk-company-and-ios-budget.md) | 四家中介首年及续年比价、YCF 代办与自办分工、大陆居民受理情况、YCF 与 1st Formations 案例、资质核查、英文询价模板、年度申报清单和独立的 Apple 会员预算 |
| [客户端自身更新](self-updating.md) | Hub 安装包配置、应用内下载、各平台更新安装与恢复限制 |
| [客户端隐私说明](privacy.md) | 客户端网络请求、本机数据、权限与删除方式 |
| [网络质量与 ONQ 分享](onq-client.md) | 暂停开放，保留本机记录、脱敏与分享流程的设计说明 |
| [验证记录](verification.md) | 历次实现记录、检查命令、验证结果及覆盖限制 |
| [README 预览图](images/README.md) | 常规模式与翻墙优先预览、素材来源与历史版本 |

## 文档维护

- README 作为开源项目入口，只保留简介、主要功能、下载、快速开始、反馈与许可等必要信息；项目授权以根目录 [LICENSE](../LICENSE) 为准。
- 开发说明、架构设计、实现方案、调研结论、平台限制、发布操作和验证记录统一存放在 `docs/`；后续必要文档也放在这里。
- 优先更新对应主题的已有文档；新增主题时使用含义明确的文件名，并更新本索引。
- 产品与开发约束保留在 [AGENTS.md](../AGENTS.md)，按任务需要从本索引读取详细说明。
- 历史验证保留日期、版本背景、实际执行范围及未覆盖事项，不把旧记录当作最新验证结论；仅在实际执行检查后记录结果。
- 文中的命令和源码路径默认以仓库根目录为基准，Markdown 相对链接以所在文件为基准。
