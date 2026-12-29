<div align="center">

<img src="assets/brand/huarun-icon.png" alt="华润赢" width="88">

# 华润赢 · HuarunWin

跨平台的翻墙应用商店，让发现、下载和安装更简单。<br>
内置基于 Concord 内核的代理功能，支持 Clash 格式配置。

[![最新正式版](https://img.shields.io/github/v/release/huarunwin/huarunwin?style=flat-square&label=release)](https://github.com/huarunwin/huarunwin/releases/latest)
[![GitHub 下载量](https://img.shields.io/github/downloads/huarunwin/huarunwin/total?style=flat-square&logo=github)](https://github.com/huarunwin/huarunwin/releases)
[![GPL-3.0-only](https://img.shields.io/badge/license-GPL--3.0--only-2E7D32?style=flat-square)](LICENSE)
[![Telegram 频道](https://img.shields.io/badge/Telegram-channel-26A5E4?style=flat-square&logo=telegram&logoColor=white)](https://t.me/huarunying)

[官网](https://huarun.win/) · **[下载](#下载)** · [快速开始](#快速开始) · [从源码运行](#从源码运行) · [项目文档](docs/README.md)

</div>

<p align="center">
  <strong>常规模式</strong> · 发现应用<br>
  <img src="docs/images/preview.png" alt="华润赢发现页：桌面和手机均展示全部平台的应用，桌面为网格，手机为列表" width="92%">
</p>

<p align="center">
  <strong>翻墙优先</strong> · 代理仪表盘<br>
  <img src="docs/images/preview-proxy.png" alt="华润赢代理仪表盘：桌面端和 Android 端展示示例订阅、出站模式、策略组和网络速度" width="92%">
</p>

## 功能

- 在「**发现**」中搜索代理客户端、服务端、订阅工具、规则与配置。可按平台、内核、代码状态和价格筛选客户端。
- 从应用详情页**下载和安装**适合设备的版本。Android 支持导入和重签 APK，macOS 提供安装助手，Windows 调用系统安装器，Linux 支持发行版软件包和 AppImage。[查看安装流程](docs/installation.md)
- 在「**应用库**」中管理下载任务、重试失败的下载，查看已安装应用和可用更新。
- 通过[**内置代理**](docs/proxy-dashboard.md)导入订阅或本地配置，测试节点延迟、切换出站模式、查看网速和流量统计。
- 按条件筛选 **VPS 和机场**，在应用内查看详情。应用和服务资料来自 [huarun.win](https://huarun.win/)。
- 界面适配**手机、平板和桌面**，支持浅色和深色主题。
- 客户端**无内置广告、分析统计或崩溃上报**。详见[隐私说明](docs/privacy.md)。

## 下载

从 GitHub Releases 下载[最新正式版](https://github.com/huarunwin/huarunwin/releases/latest)或[测试版](https://github.com/huarunwin/huarunwin/releases/tag/pre)，在 **Assets** 中按系统和处理器选择安装包。

| 平台 | 安装包 | 选择与安装 |
| --- | --- | --- |
| Android | APK | 大多数手机选 `arm64-v8a`，32 位 ARM 设备选 `armeabi-v7a`，x64 设备选 `x86_64`。 |
| Windows | 安装版 EXE 或便携版 ZIP | x64 选 `amd64`（Windows 10 1809 及以上），ARM64 选 `arm64`（Windows 11 及以上）。便携版需完整解压。 |
| macOS 13 及以上 | DMG | Apple 芯片选 `arm64`，Intel 芯片选 `amd64`。首次打开受阻时请看[常见问题排查](#常见问题排查)。 |
| Linux | `amd64` tar.gz | 完整解压后运行 `huarunwin`。已在 Ubuntu 24.04 x86_64 验证，详见[运行依赖与更新步骤](docs/installation.md#linux-运行与安装)。 |

预览图展示当前源码的界面。内置代理和导航模式以[各版本的发布说明](https://github.com/huarunwin/huarunwin/releases)为准，平台测试范围见[验证记录](docs/verification.md)。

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

**下载应用**　打开「发现」，搜索应用并进入详情页，选择安装包。下载开始后，在「应用库 → 下载任务」中查看进度，完成后按提示安装。

**导入订阅**　常规模式下，打开「翻墙」，点击仪表盘右上角的「管理配置」。在「翻墙优先」模式下可直接打开「配置」。导入自己的订阅或本地文件后，回到仪表盘选择节点并启动代理。

**切换导航**　在「设置 → 外观 → 导航模式」中选择「常规模式」或「翻墙优先」。切换时保留当前配置和连接。

## 从源码运行

以 Android 为例，先按[运行与构建](docs/development.md#android)准备工具链，连接设备后执行以下命令。

```sh
git clone --recurse-submodules https://github.com/huarunwin/huarunwin.git
cd huarunwin
fvm flutter pub get
python3 tool/build_proxy_android.py
fvm flutter run
```

其他平台的依赖和启动命令见[运行与构建](docs/development.md)。

## 反馈与支持

加入 [Telegram 群组](https://t.me/hunrunwin)交流使用经验，或关注 [Telegram 频道](https://t.me/huarunying)获取更新通知。

- 功能建议、使用问题和已公开的审计结论请提交到 [GitHub Issues](https://github.com/huarunwin/huarunwin/issues)。请先遮去日志和截图中的订阅地址、令牌和个人信息。
- 安全漏洞请按 [SECURITY.md](SECURITY.md) 私密报告。
- 更多资料见[文档索引](docs/README.md)。贡献代码前请阅读 [AGENTS.md](AGENTS.md)。

## 许可与致谢

Copyright © 2026 华润赢项目著作权人。除另有说明外，本项目自本次许可变更起按 [GNU General Public License 第 3 版](LICENSE)（`GPL-3.0-only`）授权。你可以依照该许可使用、研究、修改和再分发本软件。分发时请保留许可和版权声明，注明修改，分发二进制时按许可提供完整对应源码。本软件不附带任何担保。

第三方依赖遵循各自许可证，其权利不受项目许可缩减。项目许可与第三方许可可在“设置 → 关于华润赢 → 软件许可”查看，随附的原生依赖声明位于 [assets/licenses](assets/licenses/)。

代理功能基于 [FlClash](https://github.com/concord-net/FlClash) 和 [Concord](https://github.com/concord-net/concord)。感谢两个项目的贡献者。详见 [FlClash 适配与许可声明](assets/licenses/flclash.txt)和 [Concord 第三方声明](assets/licenses/concord.txt)。

感谢 [Flutter](https://flutter.dev/)、[Komi Store](https://github.com/komi-store/komi-store) 和 [AppManager](https://github.com/MuntashirAkon/AppManager) 提供的工具与设计参考。Android APK 修改使用 [ARSCLib](https://github.com/REAndroid/ARSCLib)（Apache-2.0），并参考 [APKEditor](https://github.com/REAndroid/APKEditor) 与 [Apktool](https://github.com/iBotPeaches/Apktool)。
