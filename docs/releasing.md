# 发布与许可

文中的命令和源码路径以仓库根目录为基准。

项目仓库统一归属 [huarunwin](https://github.com/huarunwin) GitHub 组织，维护者个人账号为 `freephilx`：[客户端源码与安装包](https://github.com/huarunwin/huarunwin)、[公共更新资源](https://github.com/huarunwin/huarunwin-hub)。

## GitHub Actions 自动打包

工作流为 [release.yml](../.github/workflows/release.yml)，配置打包 Android、Linux、macOS 和 Windows。检查、PR、Mac、Linux 启动验证及发布使用 GitHub 托管机。受保护的 Android、Linux 和 Windows 打包可使用[专用自托管 runner](#专用自托管-runner)。

从 2027-01-02 起，`main` 用于日常开发，`pre` 取代 `dev`，是唯一自动打预发布包的分支。分支与标签同名，使用完整 Git 引用区分。

| 事件 | 行为 |
| --- | --- |
| 推送到 `refs/heads/pre` | 每次推送的最新提交都构建全平台安装包，包括只改文档或忽略规则的推送。全部检查成功后才可替换固定的 [pre 预发布](https://github.com/huarunwin/huarunwin/releases/tag/pre)，不占用 Latest。 |
| 更新 `refs/tags/pre` | 仅记录已经发布的提交，标签移动不触发工作流。 |
| 推送正式标签 `refs/tags/vX.Y.Z` | 独立发布正式版。三段数字不得有前导零，不接受后缀。安装工具链前校验公开 Hub 中该版本的唯一、非空日志。 |
| 向 `pre` 提交 PR | 只检查，不发布。仅修改 Markdown、`docs/` 或 `.gitignore` 时跳过检查，随包分发的 `docs/privacy.md` 除外。 |
| 推送到 `main` 或其他分支，或向它们提交 PR | 不触发工作流。 |

发布最新主分支时，先推送需要发布的提交到 `main`，再使用以下命令。推送不会移动同名标签。若无法快进，先核对分支差异，避免覆盖单独提交的改动。

```sh
git fetch origin
git push origin refs/remotes/origin/main:refs/heads/pre
git ls-remote origin refs/heads/pre refs/tags/pre
```

预发布与 PR 无需提前准备 Hub 版本日志。支持手动运行预发布分支或正式标签，其他引用不发布。预发布使用独立构建号、`debug` 更新渠道及既有签名身份，不自动修改 Hub 的版本指针。各次构建可以并行，最终发布按完整引用[排队执行](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)。上传前和公开下载核验后都检查分支最新提交，过时任务不替换原包。构建或上传核验失败时保留上一版。

- 产物为 Android `armeabi-v7a`、`arm64-v8a`、`x86_64` 三份 APK，Linux `amd64` 一份 tar.gz，macOS 的 Apple Silicon `arm64`、Intel `amd64` 两份 DMG，Windows `amd64`／`arm64` 各一份安装版 EXE 和便携 ZIP，以及 Android 签名清单、代理依赖源码归档和 SHA-256 校验文件。校验文件覆盖上述全部附件，不另行上传日志 JSON。Linux 包是 Flutter 的可移植 Release bundle，解压后运行 `huarunwin`，需要系统提供 GTK 3、libsecret 等[运行依赖](installation.md#linux-运行与安装)。macOS 当前使用 ad-hoc 签名，尚未配置 Developer ID 签名和 Apple 公证；Windows 尚未配置 Authenticode 签名。各平台实际构建和安装验收状态见[验证记录](verification.md)。
- Flutter 版本固定读取 `.fvmrc`。预发布名称为 `基础版本-pre.运行序号`，Android `versionName`、Windows 文本版本资源及 Dart 中的版本保留完整预发布标识，Mac 原生版本和 Windows 数字版本字段保持数字格式。内部构建号使用 Actions 的运行序号；Flutter 3.50.3 的 Android 分架构 APK 在该值上分别增加 1000／2000／4000，流水线验证实际版本码，升级 Flutter 时须同时复核此规则。

默认首轮检查使用 `macos-15`，托管的 Android 和 Linux 构建、Linux 包烟雾测试与发布任务使用 `ubuntu-24.04`，Mac 构建矩阵分别使用 `macos-15`（Apple Silicon）和 `macos-15-intel`（Intel）。GitHub 镜像提供 Xcode、Python 3、CocoaPods、Homebrew 和 Android SDK；Android 任务另固定 Temurin JDK 17。工作流先校验更新日志，再使用固定提交的 `subosito/flutter-action`，通过 `flutter-version-file: .fvmrc` 安装指定 Flutter SDK；构建脚本核对实际 SDK 版本与 `.fvmrc` 一致后，直接调用 Action 配置的 `flutter`／`dart`。本机继续使用 FVM。预发布和 PR 启用 SDK 与依赖缓存，正式 tag 从干净 SDK 安装开始。Android 编译 Debug 应用及 instrumentation APK，确保 Kotlin、Manifest 和原生测试源码进入编译；此步骤不启动设备或运行 instrumentation 测试。Linux 在 Ubuntu amd64 上编译并校验可运行的 Release bundle，打包成 tar.gz；后续 Ubuntu job 下载该 tar.gz，在 Xvfb 中启动解压后的 `huarunwin`，通过后发布任务才会继续。Mac 两个架构和检查任务可同时启动，各自校验版本后独立构建。打包前核对主程序与安装助手均仅包含目标架构，并验证应用签名；DMG 中提供应用和 Applications 快捷入口，不再生成 Universal 包或 ZIP。发布任务等待检查、Android、Linux、Linux 包烟雾测试、两个 Mac 和两个 Windows 构建全部成功后，合并同次运行的构建附件、生成 SHA-256 并上传 Release。

2026-12-27 起，检查和桌面打包任务使用固定提交的 `actions/setup-go` 预装 Go 1.27.3，与 Concord 的 tsnet 构建要求一致。Windows 的[原生工具准备脚本](../tool/ci/setup_windows_core.ps1)参照 [FlClash 固定版本工作流](https://github.com/huarunwin/FlClash/blob/0e55bcd24ecb4d084a5810789e67f5450cc9a30b/.github/workflows/build.yaml)（GPL-3.0-only）配置工具链。x64 使用 GCC 和 NASM，ARM64 校验并解压 [LLVM-MinGW 20261104](https://github.com/mstorsjo/llvm-mingw/releases/tag/20261104) 供 cgo 编译使用，bindgen 使用系统 LLVM。仅将嵌入的 Concord 的 Cargo 产物放入 runner 临时目录的 `core` 下，避免 BoringSSL 的 CMake 工程路径过长。工具链本身不随安装包分发。

桌面打包自 2026-12-27 起纳入嵌入版 Concord、平台动态库和适用的助手。Windows 和 Linux 通过构建清单校验内核，Windows 安装版和便携包均需保留同一份清单。从 `pre.73` 后的构建起，Windows 由 [windows/loopback](../windows/loopback) 为每个目标架构编译华润赢回环工具。入口仍使用 `EnableLoopback.exe`，打包校验 PE 架构与内部名称 `HuarunWinLoopback`。发行源码包排除 Fork 中同名预编译文件，客户端源码含新实现。历史版本见[来源核查](verification.md#2026-12-29-windows-升级与发布准备)。代理助手的 Cargo 依赖纳入对应源码归档。

Flutter 测试会在原生库旁生成带本机绝对路径的 `native_assets.json`。Linux 和 Windows 的 CMake 安装步骤排除该测试清单，保留动态库及应用使用的 `data/flutter_assets/NativeAssetsManifest.json`。Linux 压缩包启动检查会拒绝包含 `lib/native_assets.json` 或缺少有效运行清单文件的包。Windows 增量构建同时清理旧构建留在运行目录的测试清单。打包前检查运行清单等必需文件存在且非空，安装器与便携包继续使用同一份筛选后的运行目录。

仓库的 `.gitattributes` 将 Shell 脚本固定为 LF，避免从 Windows 检出后在 WSL 中运行打包脚本时因 CRLF 解析失败，也让各平台随包附带的 Linux 更新脚本保持相同换行。

Windows 托管回退参照 [FlClash 的构建矩阵](https://github.com/chen08209/FlClash/blob/main/.github/workflows/build.yaml)，分别使用 `windows-2022`（x64）与 `windows-11-arm`（ARM64），独立实现打包脚本，不复用代理服务或强制结束进程的安装逻辑。两种架构均通过 Flutter Action 读取 `.fvmrc`。x64 使用 `stable` 安装通道；若托管镜像[缺少 unzip](https://github.com/subosito/flutter-action/issues/408)，仅在该任务的临时目录提供兼容命令，使用 Windows 自带的 `tar.exe` 解压固定 Action 请求的 SDK ZIP，不在线安装额外工具。ARM64 因 stable 缺少原生主机 SDK 压缩包，参照 FlClash 使用 `master` 安装通道克隆 Flutter 后检出 `.fvmrc` 指定的精确 tag，由该 SDK 获取原生 ARM64 Dart；不跟随 master 最新提交。CI 不再下载 FVM 或维护其架构、入口与摘要配置。Windows Python 开启 UTF-8 模式以保存中文日志。PR 编译两种架构的 Debug 应用，预发布分支和正式标签构建 release 模式的完整运行目录。

[package_windows.ps1](../tool/ci/package_windows.ps1) 从 Visual C++ Redist 的有效数字版本目录中按版本降序查找对应架构的运行库，跳过 `v143` 等工具集目录名；打包时排除 CMake 已复制到 Flutter 产物中的同名运行库，只从选定的 Redist 目录收集匹配目标架构的版本，再用 dumpbin 核对运行目录中各 EXE／DLL 引用的 Visual C++ DLL 均已随包提供，核对实际 PE 架构、应用身份和完整文本版本。便携 ZIP 包含主程序、插件 DLL、运行库及 Flutter data；[windows_setup.iss](../tool/ci/windows_setup.iss) 使用 Inno Setup 6 包装相同目录，默认安装到当前用户的应用目录，展示项目许可并提供开始菜单入口及可选桌面快捷方式。安装器使用稳定的应用 ID，覆盖安装沿系统确认和 Restart Manager 关闭应用流程，不调用 `taskkill`；卸载程序不删除客户端用户数据。WebView2 Runtime 缺失时仍由客户端引导打开微软官方渠道，不在打包或安装中静默下载。安装器资源中的厂商、产品名、完整版本和安装器标记须通过验证后才能上传。

Android 本地 Debug 构建可通过忽略的 `android/debug-signing.local.properties` 指定固定调试身份，模板见 [`debug-signing.local.properties.example`](../android/debug-signing.local.properties.example)；未配置时使用 Android 默认调试密钥。文件存在但配置无效时明确失败。本地 release 构建使用 `android/key.properties`，模板见 [`key.properties.example`](../android/key.properties.example)，缺失时不回退调试签名。两份配置与密钥、密码均不得提交。

CI 在仓库 Settings → Secrets and variables → Actions 配置两组固定身份。预发布分支的 `debug` 更新渠道使用 `ANDROID_DEBUG_*`，正式 tag 的 `release` 渠道使用 `ANDROID_RELEASE_*`。两种渠道都采用 release 编译优化，签名按更新渠道分别选择；没有回退到另一组的逻辑。

| Debug Secret | Release Secret | 内容 |
| --- | --- | --- |
| `ANDROID_DEBUG_KEYSTORE_BASE64` | `ANDROID_RELEASE_KEYSTORE_BASE64` | 对应 keystore 文件的 Base64 内容，允许换行 |
| `ANDROID_DEBUG_KEYSTORE_PASSWORD` | `ANDROID_RELEASE_KEYSTORE_PASSWORD` | keystore 密码 |
| `ANDROID_DEBUG_KEY_ALIAS` | `ANDROID_RELEASE_KEY_ALIAS` | 密钥别名 |
| `ANDROID_DEBUG_KEY_PASSWORD` | `ANDROID_RELEASE_KEY_PASSWORD` | 私钥密码 |
| `ANDROID_DEBUG_SIGNING_CERT_SHA256` | `ANDROID_RELEASE_SIGNING_CERT_SHA256` | 该证书的完整 SHA-256 指纹，64 位十六进制或冒号分隔格式 |

[release.py](../tool/ci/release.py) 从已经核验的发布身份导出签名前缀，工作流仅将该渠道的五项 Secrets 映射到构建脚本的通用环境变量。[android_release.py](../tool/ci/android_release.py) 在临时目录还原密钥、临时创建忽略的 `key.properties`，无论成功或失败都清理自己创建的配置，不覆盖已有本机配置。缺少对应渠道 Secrets 会阻止发布；CI 不生成替代密钥。

每份 APK 都须通过 `apksigner verify`、当前渠道的固定证书指纹、应用 ID `win.huarun.huarunwin`、完整版本名称、预期版本码及实际原生库 ABI 检查。正式 `release` 渠道额外拒绝 Android Debug 证书；`debug` 渠道只接受其已配置的精确证书，不接受任意 runner 自动生成的调试身份。公开的 `*-android-signing.json` 记录渠道、文件名、应用身份、版本、证书和文件 SHA-256，供下载者核对；其中没有私钥或密码。这些检查不代替源码与二进制一致性证明或真实覆盖升级验收。

2026-10-20 按维护者要求保留现有 Debug 证书身份，另建独立 Release 密钥，并写入仓库的上述 10 项 Actions Secrets，已核对名称齐全。两份 keystore 和仅供本机使用的 `android-signing.json` 密码配置保存在维护者指定的私有目录，权限分别为目录 700、文件 600，并排除 Git 跟踪；实际目录、密码和私钥不写入项目文档。此前 main 渠道已完成 Actions 预发布及实际附件核验；正式 tag 的 Release 身份此前通过本地构建检查，当时尚未执行该渠道的远端发布验收，具体范围见 [验证记录](verification.md)。

2026-10-21 正式版本 [v0.3.0](https://github.com/huarunwin/huarunwin/releases/tag/v0.3.0) 已完成全部托管构建及发布任务，11 个公开附件均可匿名完整下载，文件大小与全部摘要核验通过。两种 Mac 包中的应用名均为“华润赢”；Android 正式签名身份与 v0.2.0 一致。此次验证不包含新包启动或真实覆盖升级，完整范围见 [验证记录](verification.md)。

构建任务仅有仓库内容读取权限，发布任务单独授予 `contents: write`，使用 GitHub 自动提供的短期 `GITHUB_TOKEN`，工作流不接收个人 Token、runner 注册凭据或网站部署凭据。工作流也在目标为 `pre` 的 Pull Request 上运行日志格式校验、分析、测试、安装器检查、Android 原生编译及两种架构的 Windows Debug 编译；PR 不读取签名 Secrets、不解析发布身份、不上传安装包或创建 Release。PR 按各自编号独立排队，新提交取消该 PR 的旧检查；同一引用的发布操作串行执行。私有仓库的托管 runner 消耗账户包含的 Actions 额度；公开仓库使用标准托管 runner 的运行时间免费，存储与其他费用按 GitHub 当前计费规则执行。

安装包按 `HuarunWin-版本-平台-架构.扩展名` 命名，Windows 安装版另加 `-setup`，例如 `HuarunWin-0.1.0-android-arm64-v8a.apk`、`HuarunWin-0.1.0-linux-amd64.tar.gz`、`HuarunWin-0.1.0-macos-arm64.dmg`、`HuarunWin-0.1.0-windows-amd64-setup.exe` 和 `HuarunWin-0.1.0-windows-arm64.zip`。文件名中的版本不带 tag 的 `v`，预发布使用完整版本（如 `0.1.0-pre.42`）。Release 正文保留更新日志，按 Android／Linux／Windows／macOS 分组展示带架构标签的下载徽章；Android 使用 Android 图标，macOS 使用 Apple 图标，Windows 区分 Setup／Portable，顶部使用 GitHub 图标的该 Release 下载量徽章。徽章通过 Shields.io 渲染，点击仍直达本次已上传并核对的实际附件，不使用跨版本的 latest 下载地址；图片无法显示时保留含平台、包格式和架构的替代文字。末尾保留源码提交、构建记录和校验文件说明。签名清单和校验文件共用相同版本前缀，分别以 `-android-signing.json` 和 `.sha256` 结尾，清单中的文件名与附件一致。

macOS 应用包为 `华润赢.app`，`CFBundleName`、`CFBundleDisplayName` 和 DMG 挂载卷名均为“华润赢”；打包脚本从应用的 `Info.plist` 读取实际可执行文件名。Release 附件继续沿用上述 ASCII 文件名，Bundle ID 保持 `win.huarun.huarunwin`，Hub 无需修改安装包地址格式。

Windows 的原生窗口标题及主程序 `FileDescription`、安装器 `AppName`、开始菜单／可选桌面快捷方式与卸载列表均显示“华润赢”。覆盖安装时清理旧安装器生成的两处 `HuarunWin.lnk`，避免中英文入口重复。主程序文件名仍为 `huarunwin.exe`，安装器 `AppId` 仍为 `win.huarun.huarunwin`，安装目录沿用 `%LOCALAPPDATA%\Programs\HuarunWin`；`CompanyName: win.huarun`、`InternalName`／`ProductName: huarunwin` 继续用于既有数据目录及更新身份识别。安装器的 `OriginalFilename: huarunwin-setup.exe`、`FileDescription: HuarunWin Setup` 同样保留，供已发布客户端校验。Inno 模板以带 BOM 的 UTF-8 保存中文。上述显示名调整不改变 Release 附件名称或 Hub 地址格式。

上述架构拆分从下一次构建生效，已发布的 Universal DMG／ZIP 保持原有内容；不将旧包改名冒充单架构包。正式版本已发布的安装包不会由同版本重跑替换，发布新的正式包须使用新版本。

托管 Apple Silicon 容量不足时，如果 GitHub 在任何步骤运行前取消任务，先在原构建中选择只重跑失败任务。总检查和 arm64 DMG 重跑时请求 `macos-15-intel`。如需新构建从首轮就使用备用机，可临时把仓库变量 `MACOS_HOSTED_FALLBACK` 设为 `intel`，任务分配后清除；未设置时首轮仍使用 `macos-15`。该变量只在两种 GitHub 托管镜像间选择，不接受自定义 runner 标签。目标架构与主机架构分开设置，交叉编译的 DMG 同样检查主程序、安装助手、内核和动态库的架构，校验签名与磁盘镜像。使用 Intel 构建 arm64 不等于在 Apple Silicon 设备上运行。

### 受保护预发布分支的托管缓存

2026-12-29 增加 [actions/cache v6.1.0](https://github.com/actions/cache/tree/55cc8345863c7cc4c66a329aec7e433d2d1c52a9)（MIT，固定提交，未修改，仅用于构建）。下列新增缓存仅在受保护的 `pre` 非 PR 运行中启用。正式 tag 正常从源码构建，不恢复这些缓存。

- Windows 和 Linux 按系统、架构、镜像版本、FlClash 提交、工具及依赖文件区分缓存，恢复嵌入版 Concord 工作目录、Cargo 编译目录、助手、Flutter 原生插件及 Cargo 注册表。保留嵌入版源码副本可避免每次检出都刷新其时间戳；构建钩子仍逐文件比对。桌面和检查任务用 `setup-go` 按 tsnet 的 `go.sum` 复用 Go 缓存。
- Android 托管内核任务复用 Cargo 与 Go 下载缓存；Debug 和签名任务按任务 ID、系统、架构和依赖文件分别保存 Gradle 分发包、模块依赖、Cargo 注册表与 Flutter 原生插件编译目录。签名配置、密钥和最终安装包不放入缓存。
- 仍需运行构建和成品检查。缓存未命中、过期或淘汰时重新构建，远程恢复与回传也占用时间。现有的 Flutter SDK 和 Pub 缓存独立管理。

### 专用自托管 runner

2026-12-29 起使用仓库变量 `PACKAGING_RUNNER=self-hosted`。仅本仓库受保护的 `pre` 分支、正式版本标签 push 或手动运行可用。预发布分支还须设置 `PRE_RUNNER_READY=true`，未设置时使用 GitHub 托管机，不影响正式标签的调度。主分支不触发构建。自托管机器按操作系统分别注册，每个实例只执行一个任务：

| 专用标签及默认标签 | 任务 | 产物 | 托管回退 |
| --- | --- | --- | --- |
| `huarunwin-linux`、`self-hosted,Linux,X64` | `android-core`、`android`、`linux` | 内核及配套源码、三个分架构签名 APK、Linux amd64 tar.gz | Ubuntu 24.04 |
| `huarunwin-windows`、`self-hosted,Windows,X64` | `windows` 两种架构 | x64 原生编译和 ARM64 交叉编译，各一份安装器和 ZIP | windows-2022、windows-11-arm 原生构建 |

PR 全程托管且没有签名任务。检查、Android Debug 和 instrumentation、两份 DMG、Linux 启动验收及写入 Release 始终托管。Linux ARM64 尚未纳入正式清单。发布任务在调用写入 API 前检查完整文件集合、Android 渠道、包名、版本码、签名清单和摘要。

1. `android-core` 一次准备三种 ABI 的 Concord、tsnet 和 JNI，非 PR 另行打包对应源码。九个库以 `android-cores` 中间附件传递，保留两天，不进入 Release。
2. `android-check` 在托管机上编译 Debug 和 instrumentation APK；非 PR 的 `android` 同时编译、签名并校验分架构 APK。两个任务各自检出源码，使用上游任务输出的 SHA-256 核对同次运行的 tar，再解压到 `build/proxy/jniLibs`。仅签名步骤接收渠道密钥。
3. 托管打包验证与正式发布均等待两条路径成功。分开调度会额外消耗检出、环境准备和附件传输时间，实际收益取决于队列和缓存。

启用步骤：

1. 限制分支 `refs/heads/pre` 和正式标签 `refs/tags/v*.*.*` 的创建、更新和删除，启用外部贡献者工作流审批。使用本仓库独立的非管理员 Windows 服务账户和独立的非 root Linux 用户。WSL 部署时隔离 Windows 挂载和个人目录，配置重启或登录后启动并核实在线状态。
2. 两端预装 Go 1.27.3、Rust 1.99.0 和 1.100.0、Python、Git、Bash、jq 及平台工具链。Linux 使用 Ubuntu 24.04，预装 GTK 等开发依赖、JDK 17、工作流列出的 Android SDK、NDK 及三个 Rust 目标。Windows 使用 PowerShell 7、Git Bash、Inno Setup、MinGW、LLVM、NASM 和[交叉工具链](development.md#本机桌面-arm64-交叉打包)。设置 `HUARUNWIN_ARM64_ENV` 为受保护的 PowerShell 脚本，由 ARM64 任务加载，负责设置目标编译器及 Cargo 配置、比对当前 SDK 的 engine.stamp 并将对应引擎放入 SDK 缓存。引擎版本不匹配时停止。CI 使用 Flutter Action 选取 x64 SDK，托管 Windows ARM64 仍使用原生 SDK。
3. 在每台机器把[启动钩子](../tool/ci/guard_packaging_runner.sh) 安装到检出和 runner 目录之外，仅管理员可改，设置 `ACTIONS_RUNNER_HOOK_JOB_STARTED` 指向该副本。Windows 通过 PowerShell 入口调用 Git Bash 并返回其退出码。钩子独立核对仓库、事件、系统与任务、受保护引用、工作流路径和提交，不从检出自动同步。
4. 从旧分支迁移时，先保持 `PRE_RUNNER_READY` 未设置。在 Linux 与 Windows 的独立安装位置更新启动钩子，保留原所有者、权限和 Windows 入口。核对两份钩子仅允许受保护的 `refs/heads/pre` 和正式版本标签，拒绝同名标签、旧分支与 PR。两台机器在线并核对标签后，启用 `PACKAGING_RUNNER=self-hosted` 和 `PRE_RUNNER_READY=true`。临时回退时取消等待的运行，选择原引用手动运行并勾选 `hosted`。长期回退可删除 `PACKAGING_RUNNER`。已排队任务不会自动改派。旧的 `ANDROID_RUNNER` 不参与新工作流。

[GitHub 对公开仓库自托管的安全提示](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/add-runners)同样适用。标签只用于调度，审批、受保护引用及[任务启动钩子](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/run-scripts)都无法保证常驻机器在任务间完全隔离。可信构建会在本机使用签名 Secrets。怀疑工作区或缓存被污染时应先停用 runner，排查并清理后再启用。

以下 Android 内核成品复用策略仅用于本仓库受保护的 `pre` 自托管任务。PR、托管回退和正式 tag 均从源码构建 Android 内核。正式 tag 的 Android Flutter SDK 安装到本次任务的临时目录。

- 自托管的 `pre` 使用 runner 工具目录内按版本和架构区分的 Flutter SDK，继续校验 `.fvmrc`，跳过 GitHub 远程 SDK 和 Pub 缓存的下载与回传。Gradle 启用本地构建缓存，复用满足 Gradle 输入检查的任务输出。
- 预装 Go 固定为 1.27.3。已验证的内核归档位于 `$RUNNER_TOOL_CACHE/huarunwin-android-pre/cores`。桌面预发布的 Concord 编译目录按平台和架构隔离；正式标签不复用该目录或预发布内核归档。
- 内核缓存仅用于可信的本地存储。归档中的摘要可检测损坏，无法防止有写权限的人同时替换库与清单。命中缓存仍重新打包对应源码、编译应用、签名并检查最终 APK。

### Android 代理内核及对应源码

构建前运行 [FlClash 固定版本检查](../tool/ci/check_flclash.py)，核对[适配规范](flclash-adaptation.md)中的比较链接、子模块和离线许可。Android 包中的 `third_party/FlClash/pubspec.yaml` 须与检出的版本文件逐字节相同，代理从中读取自身版本。

托管的 Android 内核和 APK 构建均通过 `$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager` 安装固定版本的 SDK 组件。托管镜像预装了命令行工具，但工作流的 PATH 不一定包含该目录。遇到下载超时等安装失败时，[安装脚本](../tool/ci/install_android_sdk.sh) 分别等待 10 秒和 30 秒后重试，第三次失败保留原退出码并停止构建。

[内核构建脚本](../tool/build_proxy_android.py) 按架构处理 Concord、Go 模块和 FlClash JNI。需要编译的架构共用宿主编译产物，核对上游归档 SHA-256、锁定版本和构建清单。启用[本地内核缓存](development.md)时，脚本对照构建输入和清单，逐库核对 SHA-256、ELF 架构、类型和 16 KiB 页对齐，未命中或损坏的架构单独重编。Flutter 原生钩子继续编译 Fork 的 Rust 插件。仓库根目录的 [Cargo 配置](../.cargo/config.toml) 为 Android 目标显式传入 `-Wl,-z,max-page-size=16384`，让 `libnative.so` 在链接阶段按 16 KiB 对齐，不依赖构建机的默认页大小。签名后通过 `zipalign -c -P 16 4` 检查 APK 的 ZIP 对齐，再核对包中的 Flutter 引擎、应用、三个内核库、FlClash 原生插件及 SQLite 是否齐全。检查包中所有原生库的 ELF 类型及每个 LOAD 段的对齐。按 [Android 页大小说明](https://developer.android.com/guide/practices/page-sizes)，`arm64-v8a` 和 `x86_64` 的所有库至少按 16 KiB 对齐。`armeabi-v7a` 的 Concord、tsnet 和 JNI 仍要求至少 16 KiB，其余 32 位库至少 4 KiB。检查使用 NDK 的 `llvm-readelf`，包括插件带入的库。核对 Flutter 资源和内核中包含同一份固定根证书包。另核对唯一声明 VPN 动作的服务为 `com.follow.clash.service.VpnService`、绑定权限及非导出设置，并将 GPL、第三方声明和隐私说明逐字节与本次源码对照。

发布说明链接构建提交、对应的客户端源码 ZIP 以及同版本的 `*-proxy-source.tar.gz`。后者由 [package_proxy_sources.py](../tool/package_proxy_sources.py) 按客户端固定的 Git 子模块提交归档 FlClash 适配分支，核对其中的 Concord、Prism UI 指针，并收集两者、Gson 2.14.0、Concord、JNI 与原生插件依赖的 Cargo 包以及 Go 的已校验源码归档，另含构建说明、许可索引、上游声明和内部 SHA-256 清单。客户端源码 ZIP 包含宿主适配和构建脚本。JNI 源码与锁文件位于配套附件内的 FlClash 归档中，与构建共用 `android/core/jni`，子模块源码从配套附件恢复，见[运行与构建](development.md)。归档不包含工作目录、构建缓存、签名材料或编译出来的内核库。新增的源码附件不用于客户端安装或更新。

完整 Release 需要 13 个附件，包括 10 个平台安装包或便携包、Android 签名清单、代理依赖源码包和总摘要文件。预发布沿用固定 `pre` 入口。下载验收需按实际版本和构建提交核对所有附件、证书和摘要，确认对应源码可取得，并在隔离的 Android 设备上验证代理操作。历史已发布版本保留原许可和附件。

[发布脚本](../tool/ci/release.py) 在上传前匿名下载发布说明所指的客户端源码 ZIP，逐文件比对本次提交的 Git 归档。缺少、重复、多出或内容不一致的文件均阻止发布。上传时核对返回的名称、大小、完成状态及 GitHub 提供的摘要。缺少摘要或摘要不符均视为失败。

更新一个已经公开的 `pre` 时，先保留原有标签、说明和附件。利用新旧文件名中的不同构建号，匿名下载全部新附件并与本地文件对照，再确认 `refs/heads/pre` 仍指向本次构建的提交。此阶段失败时，仅尝试移除本次新上传的附件。核对完成后才移动标签、更新说明并清理旧附件。清理中断后重试时，仍会先复核该构建的全部下载和 `refs/heads/pre` 指向。未公开的草稿要等发布后才能匿名下载。

发布后读取公开标签的实际提交，检查说明中的代码、许可、构建记录及每个附件的固定链接，匿名下载全部附件，复核 GitHub 摘要、同次构建的校验清单和三份 APK 签名记录。签名记录须符合应用 ID、更新渠道、版本、ABI、版本码、APK 摘要及同一证书。重新调度已发布的正式标签时，保留既有安装包，用原构建记录验证提交和版本码。发布后的下载检查失败会使工作流报错，已完成的发布不会自动回退。

### 安装包隐私检查

上传构建产物前以及发布任务下载所有安装包后，单独运行 [check_privacy.py](../tool/ci/check_privacy.py)。此步骤只读取待发布内容，不接收签名口令或发布令牌。发现个人目录、凭据特征、签名库、环境文件时阻止发布。检查失败或超出解包限制时也会中止，只记录类别、数量或异常类型。

- ZIP、APK 和 tar 包按条目读取，检查嵌套内容。macOS 检查制作 DMG 前的应用，Windows 检查安装器与便携包共用的目录。最终 DMG 和安装器仅检查外层字节。此检查不能覆盖任意编码、加密内容和所有构建器元数据。
- 代理依赖源码保留上游原件。部分上游测试包含示例路径、测试密钥或故意损坏的压缩样本。[已复核依赖](../tool/ci/reviewed_sources.json)按完整相对路径和 SHA-256 核对上游归档，对内嵌子模块只单独核对已复查的示例文件。驱动调试记录和内核字符串采用限定文件和内容摘要匹配，仍检查同一文件中的其他内容。更新时核对上游固定版本、锁文件与命中内容，确认仅来自公开上游后方可调整。禁止按目录、扩展名或关键词整体放行。
- 排查时在受控环境使用 `python3 -IB tool/ci/check_privacy.py build/release/packages`。不要把命中内容复制到公开日志、提交或问题单。修复生成源后重新构建并验收。检查不会修改签名、安装包或 Hub 更新指针。

## 版本与更新日志

客户端更新信息独立存放于公开的 [huarunwin-hub](https://github.com/huarunwin/huarunwin-hub)，读取地址固定为：

```text
https://raw.githubusercontent.com/huarunwin/huarunwin-hub/main/api/updates.json
```

`api/updates.json` 按 `release`（正式）、`debug`（测试）分别保存更新信息。以下仅为格式示例：

```json
{
  "release": {
    "publishedVersion": "0.1.0",
    "releases": [
      {
        "version": "0.1.0",
        "changes": ["首次发布"]
      }
    ]
  },
  "debug": {
    "publishedVersion": null,
    "releases": []
  }
}
```

每个渠道仅比较自己的 `publishedVersion` 与本机版本；`null` 表示该渠道暂无更新目标。非空指针必须对应唯一且有非空日志的记录。正式渠道版本使用 `X.Y.Z`；debug 信息随新增正式 tag 同步对应的 `X.Y.Z`，预发布分支仍使用完整版本，如 `0.1.0-pre.42`。版本不带 `v` 或 `+构建号`，不另存日期、tag 或发布序号。Git tag 为 `v0.1.0` 时，这里的版本仍写 `0.1.0`。仅添加高版本日志、不修改指针不会触发更新；删除尚未发布版本的安装包后，应清理失效的显式下载地址，可保留该版本的预备日志。

每条远端版本记录的 `downloadUrl` 可省略或为 `null`，此时默认使用 `https://github.com/huarunwin/huarunwin/releases/tag/v<version>`，例如 `0.1.0` 对应 `/releases/tag/v0.1.0`。显式配置的绝对 HTTPS 地址优先；空字符串、类型错误或无效地址仍报错，不改用默认地址。点击“前往下载”后读取该确切发布页的真实附件，或使用显式安装包直链；默认规则只生成发布页地址，不构造安装包地址，也不读取 Latest 选择版本。可选 `packages` 继续按平台、架构配置真实直链和 SHA-256，各项安装包的 `downloadUrl` 仍必填。正式和测试渠道独立处理，缺少渠道、发布页或本机安装包时提示失败，不互相回退。格式、身份要求及平台行为见 [客户端自身更新](self-updating.md)。

默认地址保留完整预发布版本，不自动映射到固定 `pre`。当前预发布分支构建发布在 `pre` 标签下，启用 Hub 测试渠道时须用显式版本安装包直链或 `packages` 绑定目标包。旧客户端仍要求顶层 `downloadUrl`，兼容这些版本时应继续提供该字段；省略规则在支持本次解析逻辑的客户端中生效。

下载由现有下载管理器处理，显示进度并支持取消、重试；完成后衔接系统安装或独立桌面更新进程。Android 保留系统覆盖安装确认，macOS／Windows／Linux AppImage 替换前明确确认退出，iOS 使用 App Store／TestFlight。Linux 当前发布的 tar.gz 需下载后完整解压并重新启动，具体步骤见[安装流程](installation.md#linux-运行与安装)。自身更新不提供改包或重签入口，失败保留安装包；关闭更新页后仍可从下载管理继续安装，后台完成下载不会自行安装。此流程与第三方应用的安装助手分开。

本地 Flutter debug 运行默认使用 `debug` 渠道，release/profile 默认使用 `release`。可通过 `--dart-define=HUARUNWIN_UPDATE_CHANNEL=debug` 或 `release` 显式选择；CI 的预发布构建选择 `debug`，正式 tag 选择 `release`，与实际采用的 release 编译优化模式独立。

正式 tag 创建前，先将对应版本的预备日志提交推送到 Hub `main` 的 `release.releases`，例如 tag `v0.1.0` 对应 `version: "0.1.0"` 和非空字符串数组 `changes`。同一次新增 tag 任务必须在 `debug.releases` 新增或更新该版本的唯一记录并补齐非空日志，保留历史记录，将 `debug.publishedVersion` 设置为去掉 tag 的 `v` 前缀后的版本；与正式渠道日志一起提交推送，不等构建完成或另行询问。`release.publishedVersion` 保留原值，正式渠道首次发布前保持 `null`。仅在相邻仓库修改 JSON 不算完成此步骤。

在客户端仓库根目录执行前置校验，成功后才创建并推送 tag。下例使用 `v0.1.0` 展示命令，实际操作时替换为尚未使用的目标版本：

```bash
python3 tool/ci/release.py check-tag v0.1.0 &&
  git tag -a v0.1.0 -m "Release v0.1.0" &&
  git push origin refs/tags/v0.1.0
```

`check-tag` 是只读检查，校验 tag 格式及匿名读取的公开 Hub 正式渠道，不使用未推送的本地 Hub 文件替代远端。`downloadUrl` 可省略，不要求发布页或安装包在构建前已经存在；版本记录必须唯一且日志非空。网络失败、非法 JSON 或缺少记录时返回失败，不创建 tag。Actions 中的 `validate` 对正式 tag 再执行同样的检查；它能阻止构建，但不能撤销已经通过其他方式创建的 tag。

已有 tag 的构建若因缺少 Hub 日志而停在 `Validate formal tag Hub changelog`，先按上述规则补齐正式及 debug 版本记录、同步 debug 指针并推送 Hub `main`，再运行 `check-tag` 确认公开数据已经生效。通过后，用有权限的账号在 Actions 中重跑原次构建即可；tag 继续使用原有源码提交。

构建上传安装包并确认下载地址可匿名访问后，再按正式发布任务范围修改 `release.publishedVersion`。下载地址或 Release 尚未公开时，正式渠道首次发布继续保持 `null`，已有正式版本则保留原指针。debug 指针按新增 tag 同步目标版本，构建完成前可能尚无可下载附件；这只同步更新信息，不改变实际构建渠道、签名身份及安装校验。Hub 同步由执行 tag 任务的代理完成，Actions 本身不跨仓库修改指针，客户端不需要持有 Token。

Hub `api/updates.json` 是客户端日志、发布校验及 Release 说明的唯一数据源，客户端仓库和安装包不再保存独立日志 JSON。正式 Release 说明取 `release.releases` 中与 tag 精确匹配的版本记录，不受发布指针是否已推进影响；预发布说明只取 `debug.releases` 中当前完整预发布版本的记录，尚未准备该记录时省略日志段，不使用正式渠道或基础版本日志。元数据生成及发布时匿名读取 Hub，网络或渠道数据无效时停止发布。正式编译版本取 tag，预发布版本取 `pubspec.yaml` 的基础版本及运行序号；macOS 原生版本保留数字部分，完整版本通过 `--dart-define=HUARUNWIN_VERSION=…` 写入应用。内部构建号不参与更新判断。

Release 仅上传安装包、签名清单及其校验文件，不另行上传日志快照。正式版本相同提交且附件完整时，重复发布保留既有附件与说明；已公开版本来源不符或附件不完整时停止并要求检查，改变已发布安装包需使用新版本。客户端不依赖 GitHub Latest。

应用启动静默检查一次；设置提供手动检查、实际构建版本和当前渠道的 Hub 日志。打开日志页或刷新时在线读取，预备版本标注“尚未发布”，空列表显示当前渠道暂无日志；读取失败显示错误并允许重试，不使用随包日志回退。测试渠道的更新提醒明确显示“测试版本”。检查失败不显示为“已是最新版本”，自动检查保持安静，手动检查允许重试；当前版本更高时不提示降级。

更新浮层按 FlClash 默认视觉独立实现，在所有窗口宽度下居中显示。标题 17/22 dp、版本 22/28 dp、日志 15/20 dp，最大宽度 348 dp、连续圆角 34 dp；日志可选择、可滚动。底部提供中性“取消”“本版本不再提示”和主题色“前往下载”，三个按钮不足以并排显示时依次上下排列为下载、忽略、取消。弹性入场、退出淡出及按压反馈遵循减少动画设置。取消仅关闭本次浮层，不写入忽略记录。

“本版本不再提示”按渠道保存精确版本列表到本机偏好（`appUpdates.ignoredVersions.release`／`debug`）。自动检查跳过已忽略的版本，其他版本和另一渠道不受影响；重启后保留。手动检查绕过忽略列表，仍按 `publishedVersion` 比较版本。关闭浮层不等于忽略，保存失败会提示重试，不将未成功保存的选择视为已忽略。

## 分发、许可与品牌资源

2026-10-20 仓库公开前的匿名核对中，源码仓库的 Release 页面返回 404，Hub 的 `release` 与 `debug` 发布指针均为 `null`，当时尚无可匿名下载的发布包。仓库改为公开不会自动更新 Hub；更新对应渠道指针前，仍需确认目标附件可匿名访问，并启用和核对根目录 [SECURITY.md](../SECURITY.md) 的私密报告渠道。本地文档和流水线改动不会自动完成这些远端设置。

macOS 当前使用 ad-hoc 签名，尚未配置 Developer ID 签名或 Apple 公证。管理员助手因此采用首次系统授权安装 root 所有的 legacy launchd／XPC 服务，不能宣称已具备要求公证的 `SMAppService.daemon` 注册条件；当前签名下的持续复用、客户端更新迁移与助手代码升级限制见[安装流程](installation.md#mac-管理员助手)。[README 的常见问题排查](../README.md#常见问题排查)与包含 macOS DMG 的 Release 正文提供首次打开被拦截时的处理提示：核对来源与摘要后，仅对实际安装的应用执行 `xattr -rd com.apple.quarantine`，或按「系统设置 → 隐私与安全性」中的提示处理。命令路径须匹配该版本的真实应用名，已发布的 v0.2.0 使用 `HuarunWin.app`，中文名新构建使用 `华润赢.app`；权限不足时才使用 `sudo`。移除隔离标记不能修复真实损坏、无效签名或架构不兼容，公开源码、签名校验和文件摘要均不能替代 Apple 公证。

自 2026-12-27 本次许可变更起，华润赢有权授权的项目内容按 [GNU GPL 第 3 版](../LICENSE)（`GPL-3.0-only`）开源。保留原著作权归属，已发布的历史版本仍按其随附声明处理。第三方代码、素材及依赖各自保留其许可和声明。项目不授予以名称或标识暗示官方认可的商标权。源码可用性本身不构成安全认证或构建一致性证明。

根目录 `LICENSE` 采用 GNU 发布的未改动英文正文，作为 Flutter 资源随所有平台构建分发。「设置 → 关于华润赢 → 软件许可」置顶列出华润赢客户端的版权、版本选择、无担保声明和许可正文。对 FlClash 的修改和来源见 [FlClash 声明](../assets/licenses/flclash.txt)。

根目录 `.gitattributes` 规定 `LICENSE`、`assets/licenses/*.txt` 和 `docs/privacy.md` 使用 LF，避免 Windows 检出时改写 Flutter 资源的换行符。Windows 安装目录另附的 `LICENSE.txt` 使用带 BOM 的 UTF-8 编码，随应用的 Flutter 许可正文不添加 BOM。

发布时按 GPL 第 4 至 6 条保留声明、标明修改和日期，并在下载位置提供完整对应源码。Release 说明按构建提交而非浮动分支链接源树和源码包。发布前核对收件人能够免费取得相同版本的源文件、构建与安装脚本及应随附的依赖源码。归档未含子模块、补丁、外部库或构建所需文件时，补齐对应材料后再分发。使用其他托管位置时同样须提供清晰的获取路径。私有凭据不放入源码包。

Android 改包名直接依赖 [ARSCLib 1.4.0](https://github.com/REAndroid/ARSCLib)，采用 Apache-2.0，完整许可与版权声明随 `assets/licenses/arsclib.txt` 分发，并注册到应用许可页。APKEditor 与 Apktool 作为实现思路参考，不嵌入其命令行工具；AppManager 仅作为重签／密钥设计参考，不复制其 GPL-3.0-or-later 源码。

应用图标与侧栏标记采用网站蓝底白色 H Logo，原始 SVG 从网站的 `public/brand/huayun-icon.svg` 原样保存到 `assets/brand/huarun-icon.svg`。在 macOS 项目根目录运行 `swift tool/create_icons.swift`，可生成 macOS／iOS／Android／Windows 图标及侧栏 PNG，无需联网或访问网站源码。macOS 保留系统图标留白，iOS 使用不透明蓝底并由系统裁切圆角。

代理状态图标单独维护。使用 Pillow（本次 13.0.0）运行 `python3 tool/proxy_icons.py` 生成 Windows、Linux 和 macOS 托盘资源，附加可用于分发的中文字体文件路径可同时生成 Android TV 横幅。Android 通知与快捷设置使用宿主的单色 `ic_service.xml`。打包时逐项核对桌面托盘资源，Android 核对代理证书模块资源、应用及通知渠道名称和图标项。见[代理品牌与共存](proxy-brand.md)。
