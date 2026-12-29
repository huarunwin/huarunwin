<div align="center">

<img src="assets/brand/huarun-icon.png" alt="华润赢" width="88">

# 华润赢 · HuarunWin

跨平台的翻墙应用商店，让发现、下载和安装更简单。

[![Flutter](https://img.shields.io/badge/Flutter-3.50.3-02569B?style=flat-square&logo=flutter)](https://flutter.dev/)
[![Platforms](https://img.shields.io/badge/安装包-Android%20%7C%20Linux%20%7C%20macOS%20%7C%20Windows-0071E3?style=flat-square)](#下载)
[![License](https://img.shields.io/badge/许可-GPL--3.0--only-2E7D32?style=flat-square)](LICENSE)

[网站](https://huarun.win/) · [下载](#下载) · [项目文档](docs/README.md) · [问题反馈](https://github.com/huarunwin/huarunwin/issues)

</div>

<p align="center">
  <strong>常规模式</strong><br>
  <img src="docs/images/preview.png" alt="华润赢发现页：桌面和手机均展示全部平台的应用，桌面为网格，手机为列表" width="96%">
</p>

<p align="center">
  <strong>翻墙优先</strong><br>
  <img src="docs/images/preview-proxy.png" alt="华润赢代理仪表盘：桌面端和 Android 端展示示例订阅、出站模式、策略组和网络速度" width="96%">
</p>

华润赢是一个**跨平台的翻墙应用商店**，汇集代理客户端、服务端、订阅工具、规则与配置，并提供 VPS 与机场的公开资料。你可以在这里发现、下载、安装和管理翻墙工具，也可以通过内置的 [FlClash](https://github.com/concord-net/FlClash)（基于 Concord 内核）直接导入订阅、选择节点并连接，无需另装代理客户端。

应用、VPS 与机场资料来自 [huarun.win](https://huarun.win/)。华润赢适配手机、平板和桌面，采用 [GNU GPL 第 3 版](LICENSE) 开源。

## 功能

- **发现翻墙工具**：浏览代理客户端、服务端、订阅工具、规则与配置，按类型搜索，按平台、内核、代码状态和价格筛选客户端。
- **应用详情**：查看版本、更新说明、截图与官方渠道，按实际平台和架构选择安装包。
- **应用库**：集中查看下载任务、已安装与待安装的应用，以及可确认的更新；支持搜索、筛选、取消和重试。
- **Android 安装与 APK 处理**：导入本地 APK，经系统确认安装；可选个人密钥重签、修改包名，以及密钥导入与备份。
- **macOS 安装助手**：处理 DMG／ZIP 中的应用，检查应用身份、签名与架构，确认后安装或替换。
- **Linux 应用管理**支持按发行版和架构选择 DEB／RPM／Arch 包或 AppImage，安装后核对本机状态，提供可确认的打开、更新和卸载操作。
- **VPS 与机场**：浏览公开资料，按条件搜索与筛选，在应用内查看详情。
- **内置代理**支持导入订阅和本地配置、节点测速、切换出站模式和查看流量统计。Android 可使用系统 VPN 或本机代理，桌面端可使用系统代理或虚拟网卡。详见[代理仪表盘](docs/proxy-dashboard.md)。
- **导航模式**可在「设置 → 外观」中切换。常规模式优先展示应用和服务目录，翻墙优先模式把仪表盘、代理和配置放在前面。
- **适应不同屏幕**：手机、平板与桌面布局，浅色／深色主题和本地缓存；无内置广告、分析统计或崩溃上报。

## 下载

正式版见 [GitHub Releases](https://github.com/huarunwin/huarunwin/releases/latest)，Linux 安装包已在[测试版](https://github.com/huarunwin/huarunwin/releases/tag/pre)提供。

| 平台 | 安装包 | 说明 |
| --- | --- | --- |
| Android | `arm64`、`armv7`、`x64` APK | 大多数手机选择 `arm64`；其余按设备 ABI 选择。 |
| Linux | `amd64` tar.gz | 已在 Ubuntu 24.04 x86_64 验证，完整解压后运行 `huarunwin`。运行依赖及手动更新步骤见[安装流程](docs/installation.md#linux-运行与安装)。 |
| macOS 13 及以上 | `arm64`、`amd64` DMG | Apple Silicon 选择 `arm64`，Intel 选择 `amd64`。 |
| Windows | `amd64`、`arm64` 安装版 EXE／便携 ZIP | x64 需 Windows 10 1809 及以上，ARM64 需 Windows 11；ZIP 完整解压后运行。 |

当前源码已为 Android、macOS、Windows 和 Linux 接入代理功能。各平台的实际验证范围见[验证记录](docs/verification.md)，下载时请以对应版本的 [Release 说明和附件](https://github.com/huarunwin/huarunwin/releases)为准。Linux 构建条件见[运行与构建](docs/development.md#linux)。

## 常见问题排查

**macOS 提示“应用已损坏，无法打开”或“无法验证开发者”？**

macOS 安装包目前使用 ad-hoc 签名，尚未接入 Apple Developer ID 签名和公证，首次打开时可能被 Gatekeeper 拦截。确认安装包来自本项目 GitHub Releases，并核对 `.sha256` 附件中的校验值后，可以按以下方式处理：

1. 将应用拖入“应用程序”文件夹，打开“终端”，执行：

   ```sh
   xattr -rd com.apple.quarantine "/Applications/华润赢.app"
   ```

2. 或者在“系统设置 → 隐私与安全性”中点击“仍要打开”（如系统提供此按钮），按提示确认。

上述命令仅移除该应用的下载隔离标记，不等于签名或公证，也不能修复安装包损坏、无效签名或架构不兼容。仍无法打开时，请重新下载与设备架构对应的安装包。

## 快速开始

按 [运行与构建](docs/development.md) 安装项目固定的 Flutter 和目标平台工具链，先执行 `git submodule update --init --recursive`，再执行 `fvm flutter pub get`。构建 Android 时先运行 `python3 tool/build_proxy_android.py` 编译内核，再用 `fvm flutter run` 启动。

## 反馈与文档

功能建议、问题和审计结论请提交到 [GitHub Issues](https://github.com/huarunwin/huarunwin/issues)，安全漏洞请按 [SECURITY.md](SECURITY.md) 私密报告。提交前请移除日志与截图中的个人信息。

功能、架构、安装、发布及验证资料见[文档索引](docs/README.md)，客户端数据处理方式见[隐私说明](docs/privacy.md)。贡献代码前请阅读 [AGENTS.md](AGENTS.md)。

## 许可与致谢

Copyright © 2026 华润赢项目著作权人。除另有说明外，本项目自本次许可变更起按 [GNU General Public License 第 3 版](LICENSE)（`GPL-3.0-only`）授权。你可以依照该许可使用、研究、修改和再分发本软件。分发时请保留许可和版权声明，注明修改，分发二进制时按许可提供完整对应源码。本软件不附带任何担保。

第三方依赖遵循各自许可证，其权利不受项目许可缩减。项目许可与第三方许可可在“设置 → 关于华润赢 → 软件许可”查看，随附的原生依赖声明位于 [assets/licenses](assets/licenses/)。

代理功能基于 [FlClash](https://github.com/concord-net/FlClash) 和 [Concord](https://github.com/concord-net/concord)。感谢两个项目的贡献者。详见 [FlClash 适配与许可声明](assets/licenses/flclash.txt)和 [Concord 第三方声明](assets/licenses/concord.txt)。

感谢 [Flutter](https://flutter.dev/)、[Komi Store](https://github.com/komi-store/komi-store) 和 [AppManager](https://github.com/MuntashirAkon/AppManager) 提供的工具与设计参考。Android APK 修改使用 [ARSCLib](https://github.com/REAndroid/ARSCLib)（Apache-2.0），并参考 [APKEditor](https://github.com/REAndroid/APKEditor) 与 [Apktool](https://github.com/iBotPeaches/Apktool)。
