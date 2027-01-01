# 华润赢代理品牌与共存

[FlClash 适配档案](flclash/README.md) · [文档索引](README.md) · [适配规范](flclash-adaptation.md) · [验证记录](verification.md)

2026-12-29 确认。以 0.11.0-pre.72 为排查基线。面向用户展示「华润赢」，技术标识用 HuarunWin。FlClash 作为代理模块保留版本、来源、作者和许可。宿主提供系统资源，Fork 只在嵌入模式选择这些资源；独立版、Concord 和 Prism UI 保持原有身份。

## 实施进度

| 阶段 | 内容 | 代码 | 验收 |
| --- | --- | --- | --- |
| 一 | WebDAV、证书、网卡、代理归属与打包缺口 | 已实现 | WebDAV 新旧路径、HTTP 与 SOCKS5 回环转发、Windows 内存及 GNOME 独立配置恢复通过；真实桌面与证书共存待验 |
| 二 | 各端系统图标和入口 | 已实现 | GitHub 三种 APK、Windows 两架构、Linux x64、两种 Mac 资源已核对；Windows x64 及 Android 模拟器已查看界面 |
| 三 | 七种语言、权限指引、模块版本和文件导出 | 已实现 | Windows 中文桌面已核对常用页面，Android 已核对宿主许可与模块来源；七种语言未逐项实显 |
| 四 | 发布检查、打包、安装和共存 | 已加入构建检查 | Windows x64 与 Android x86_64 已覆盖安装，Android VPN 经过隔离节点转发；Linux x64 启动检查通过 |

适配版本：[03489ab4](https://github.com/huarunwin/FlClash/commit/03489ab40ec0b52214b357b6e271c031f5431cb3)，基于上游 `3bd22c49`，Concord 和 Prism UI 未升级。主仓负责平台资源、声明与打包检查。详见[本次验证记录](verification.md#2026-12-29-代理品牌与共存)。

首次本地构建（2026-12-29）：`0.11.0-local.73` 生成三种 Android APK、Windows x64 安装器与便携包、Linux x64 压缩包。该批仅验证构建。

预发布验证（2026-12-29）：从 [Actions #73](https://github.com/huarunwin/huarunwin/actions/runs/52490182241) 下载 `0.11.0-pre.73` 并在 Windows x64 覆盖安装。Apple Silicon 在第六次分配到托管机后构建成功，[公开预发布](https://github.com/huarunwin/huarunwin/releases/tag/pre) 已更新到 `0.11.0-pre.73`，13 个附件齐全。详见[安装与界面验收](verification.md#2026-12-29-代理品牌发布验证)。

候选包验证（2026-12-29）：从 [Actions #74](https://github.com/huarunwin/huarunwin/actions/runs/52526078524) 下载 `0.11.0-pre.74`，复测 Windows 安装器占用拦截、退出重试、回环工具与 Android 升级后节点保留，核对源码归档已剔除原预编译工具。详见[候选包升级与代理实测](verification.md#2026-12-29-候选包升级与代理实测)。

发布候选（2026-12-29）：[Actions #75](https://github.com/huarunwin/huarunwin/actions/runs/52541388121) 使用 GitHub 托管 Intel Mac 作为备用构建机。Windows x64、Android 14 x86_64 模拟器从 `pre.74` 保留数据升级至 `pre.75`；Windows 实测版本页、更新检查与日志，Android 确认 VPN 转发、节点保留和退出。在另一个空白模拟器中还原公开工程，使用 APK 内原生库通过两项原生测试。未覆盖真实桌面网络接管、证书共存、Windows ARM64 与 Android ARM 真机。两个 Mac 包的架构及宿主标识核对通过。11 项任务全部成功，[公开预发布](https://github.com/huarunwin/huarunwin/releases/tag/pre) 已切换至 `0.11.0-pre.75`，13 个附件齐全。详见[本次验收](verification.md#2026-12-29-发布候选-pre75)。

## 数据与系统资源

- WebDAV 新备份写到用户基础路径下的 `HuarunWin/Proxy/backup.zip`，文件名可改。恢复时明确区分新位置与旧 `FlClash/`，后者只允许主动导入；不自动迁移、覆盖或删除。保留原格式及恢复范围确认。
- 新证书主题用「华润赢 CA」前缀，现有证书不自动重建。Linux 使用独立文件 `huarunwin-proxy-ca.crt` 和 NSS 别名 `HuarunWin Proxy CA`，验证证书归属后再移除。Android 系统模块 ID 为 `huarunwin_proxy_ca`，名称「华润赢代理证书」，打包检查资源完整性。保留所有授权、信任和风险提示。
- Windows、Linux 默认 TUN 设备名 HuarunWin，保留自定义名称，不删除旧设备。Windows 名称影响 GUID。值恰为 `FlClash` 时视作旧默认名。macOS 保持系统分配 utun；Android 内核仍用华润赢，VPN 会话跟随宿主。
- 保留 HuarunWin 自启动标识、Windows 的 HuarunWinProxyHelper 和 Linux 的 huarunwin-proxy.service、独立 socket。防火墙、PAC、系统代理清理仅处理本应用拥有的设置。共存不是同时独占默认路由、DNS 或全局代理的保证。

## 系统入口与文案

- Windows 多尺寸 ICO、Linux 多倍 PNG、macOS 彩色和单色菜单栏使用简化 H。未启动灰 #868B96、代理蓝 #0878DB、TUN 紫 #8957D5、开发构建橙 #F59E0B。Mac 模板和 Android 通知使用透明单色。Linux 补窗口图标与桌面入口，Android TV 补横幅，iOS 不变。
- Android 启动器、快捷设置、最近任务展示华润赢，长按快捷操作用宿主蓝色；文件入口「华润赢 · 代理」，渠道「代理服务」保留原 ID 和用户偏好，通知继续显示配置名。Windows 和 Linux 统一窗口及托盘名称。Mac 按需连接补定位用途说明和宿主指引。
- 七种语言覆盖扫码、电视接收、初始化、权限、HTTPS 解密、Tailscale、Helper 和策略报错。常规页底部显示「代理模块 · FlClash 版本」，保留连点五次。导出建议名为 HuarunWin-Proxy-Backup-时间.zip、HuarunWin-Proxy-Log-时间.log、HuarunWin-时间.har、HuarunWin-CA.crt。Android 系统安装流程另按证书主题保存，便于区分重新签发的证书，已有证书仍显示原主题。
- 保留猫咪导航、原生代理交互、FlClashCore、订阅 User-Agent、导入协议、RPC、JNI、数据库和存储命名空间、第三方署名、应用目录里真实的 FlClash 条目。检查具体入口，不按关键词全局替换。
- Windows 便携包中同时存在 `assets/brand/tray/windows/` 与依赖声明的 `packages/fl_clash/assets/images/tray/windows/`。嵌入时 `AppTray` 直接加载前者，后者为独立版原有资源，不在打包后手工删改 Flutter 资源清单。

### 图标对照

以下使用仓库中的彩色资源，便于比对不同状态。Windows 从同一图形生成多尺寸 ICO。macOS 单色模式使用系统着色，不按连接状态切换颜色。

| 未启动 | 代理已启动 | TUN | 开发构建 |
| :---: | :---: | :---: | :---: |
| ![灰色 H](../assets/brand/tray/unix/2.0x/status_1.png) | ![蓝色 H](../assets/brand/tray/unix/2.0x/status_2.png) | ![紫色 H](../assets/brand/tray/unix/2.0x/status_3.png) | ![橙色 H](../assets/brand/tray/unix/2.0x/status_4.png) |

Android TV 横幅（320 × 180），通知与快捷设置另用[透明单色矢量图](../android/app/src/main/res/drawable/ic_service.xml)：

![华润赢 Android TV 横幅](../android/app/src/main/res/drawable-xhdpi/tv_banner.png)

## 共存限制

桌面在当前进程内保存接管前与写入后的系统代理设置。退出时仅在当前值仍与写入值相符时尝试恢复；其他程序改写后不强制接管。无法区分其他程序重新写入完全相同的值。强杀、断电或系统设置写入中途失败后，不能保证自动恢复。Linux 不会自动移除旧别名下的受信任证书，升级时需另行核对。

## 验收范围

下列为设备验收标准，实际执行范围见[发布验证](verification.md#2026-12-29-代理品牌发布验证)。编译、资源检查和设备结果分开登记，旧版验证不计入新版。

| 场景 | 验收标准 |
| --- | --- |
| Android 升级、新装与电视 | 启动器、最近任务、快捷设置和系统文件入口名称正确；切换配置时通知保留配置名，既有渠道偏好不变；电视横幅清晰 |
| 桌面外观与权限 | 浅色、深色及不同缩放下核对托盘状态；Mac 单色模板跟随系统，按需连接显示定位用途，拒绝后保留权限指引 |
| WebDAV 与导出 | 使用隔离服务验证新目录上传和恢复；旧目录仅显式读取，取消恢复不写入本地；核对备份、日志、证书和 HAR 文件名 |
| 证书与 TUN | 在隔离设备上分别创建两套证书，移除华润赢证书后原版仍有效；默认网卡不重名，自定义网卡名保留 |
| 代理归属与退出 | 原有系统代理→华润赢接管→正常退出应还原；其他程序中途改写后退出应保持对方设置；同一进程重开后可再次接管 |
| 设置与许可 | 两种导航模式分别核对系统提示与模块版本；连点五次仍可开启开发者模式，许可页可查看原作者、源码和适配分支 |
