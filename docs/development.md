# 运行与构建

文中的命令和源码路径以仓库根目录为基准。首次检出可用 `git clone --recurse-submodules https://github.com/huarunwin/huarunwin.git`。已有工作区在切换提交或拉取更新后，先保存子模块内的本地改动，再按下方命令同步。各平台都需要固定提交中的 `fl_clash` 和 `plugins/prism_ui`。Android 和桌面构建都需要 FlClash 原生插件。桌面构建通过 Flutter 钩子编译 Concord、Helper 和原生插件，需要 Rustup、Rust 1.100.0、原生插件指定的 Rust 1.99.0 和 Go 1.27.3，Concord 使用宿主提供的证书包，Windows 的额外工具和路径配置见[发布与许可](releasing.md#github-actions-自动打包)。iOS 跳过桌面内核。日常构建不使用 `--remote`。

版本固定在 `.fvmrc`，与[代理仪表盘方案](proxy-dashboard.md)选定的 FlClash 构建基准一致。Flutter 3.50.3 随附 Dart 3.14.3。Material 组件及本地化委托统一从 [material_ui](https://pub.dev/packages/material_ui) 导入。依赖源与 CI、锁文件保持一致。

```sh
git submodule sync --recursive
git submodule update --init --recursive
export PUB_HOSTED_URL=https://pub.flutter-io.cn
fvm use 3.50.3
fvm flutter pub get
fvm flutter run -d macos --dart-define=DEVELOPER=true
fvm flutter build macos --release
fvm flutter build ios --simulator --no-codesign
```

## 线上静态 HTML 检查

当网站结构变动或需要核实公开页面时，完成依赖安装后按需运行 `fvm dart tool/check_live_html.dart`。工具分别请求华润赢网站和 GitHub Pages 的应用目录、FlClash 详情与版本页、VPS 和机场目录，使用客户端解析器核对卡片、类型、版本、APK 入口和栏目条目。检查只读取公开静态 HTML，不执行网页脚本，也不下载安装包。

任一来源请求失败或解析结果缺少必需信息时，命令会指出来源并返回非零退出码。输出数量取自本次请求，不作为固定验收值。此检查依赖实时网络，独立于默认离线测试。

## Windows x64 的本地测试

直接运行 `fvm flutter test` 也会编译桌面内核。若 BoringSSL 在 CMake 的编译探测阶段报 `MSB3491`，且失败路径指向很深的 `TryCompile` 目录，可复用打包脚本的短路径。先执行 `fvm flutter pub get --enforce-lockfile`，再从仓库根目录用 PowerShell 运行：

```powershell
@'
import shutil, subprocess, sys
sys.path.insert(0, 'tool/ci')
from package_local import configure_workers, desktop_cache
configure_workers(6)
with desktop_cache('windows', 'amd64'):
    subprocess.run([shutil.which('fvm'), 'flutter', 'test', '--no-pub'], check=True)
'@ | python -
```

该配置仅用于 Concord，默认使用 `build/core`。如果仓库路径本身很长，可按下节设置 `HUARUNWIN_DESKTOP_CACHE`。运行时不要并行启动另一个使用同一检出的打包任务。

## 本地打包计时

在各系统独立检出源码，准备下文所列的工具链，并在根目录执行 `fvm flutter pub get --enforce-lockfile`。使用 [本地计时脚本](../tool/ci/package_local.py) 调用发布流程的构建和校验步骤，使用 `-local.1` 版本和 debug 更新渠道，不发布。可用 `--number 2` 等参数区分多次构建。在同一检出目录内串行运行。

| 主机 | 命令 | 计时范围 |
| --- | --- | --- |
| Windows | `python tool/ci/package_local.py windows` | 本机架构的 Release 编译、运行库与身份校验、安装器和便携 ZIP |
| Ubuntu 24.04 x64 | `python3 tool/ci/package_local.py linux` | Release 编译、文件检查和 tar.gz 打包 |
| Linux 或 macOS | `python3 tool/ci/package_local.py android` | 顺序构建三个 ABI 的内核与 JNI，再一次性编译、签名并校验三份 APK |

Windows 需要 PowerShell 7。Inno Setup 6 安装在非默认位置时，用环境变量 `INNO_SETUP_COMPILER` 指向 `ISCC.exe`。Android 需要 JDK 的 `keytool`，每次本地打包生成一次性证书，不能覆盖安装其他证书签名的版本。可依次用 `android-core` 和 `android-apk` 分段计时，后一段要求同一源码的三组原生库已构建完成。正式渠道继续使用原有签名校验。

建议一台机器一次只跑一个平台，Windows 与 WSL 也会竞争同一台主机的资源。脚本默认将 Cargo、CMake、Go 和 Gradle 的并行度设为可见逻辑处理器数的一半，最少 1、最多 6，可用 `--jobs N` 调整。这不是整机 CPU 上限。Gradle 启用本地构建缓存。保留 FVM、Pub、Cargo、Go 和 Gradle 的用户缓存目录，避免每次下载依赖。

- Android 默认按构建输入和 ABI 复用已验证内核，保存在 `$ANDROID_CORE_CACHE`，未设置时使用 `$XDG_CACHE_HOME/huarunwin/android-cores`（默认基目录为 `~/.cache`）。仅使用可信、个人可写的缓存目录。`--no-core-cache` 跳过内核 ZIP 的读写，仍可能命中 Cargo 等编译缓存。
- Windows 默认给 Concord 使用较短的 `build/core` 路径，Linux 默认沿用原生工程的 target。要在清理检出目录后保留 Cargo 编译产物，可将 `HUARUNWIN_DESKTOP_CACHE` 指向工作区外的可信短目录，脚本按系统和架构分开存放。已有的嵌入版 Cargo 配置优先。切换缓存目录后的首次构建需要重新编译。

产物位于 `build/release/packages/`。每次运行将各阶段秒数和成功状态写入 `build/release/local-<目标>.json`，同目标再次执行会更新记录。计时包含命令内部的下载、编译与校验，受缓存和并发负载影响；不含事先安装工具链、生成测试证书和独立的 Linux 启动检查。后者使用 `bash tool/ci/test_linux_package.sh <压缩包路径>`。

### 本机六包验收

两份检出保持相同提交，使用相同的新构建号（例如 `--number 3`）分别运行上表的三个目标。Linux 侧再运行启动检查，Android 侧可运行 `python3 -m unittest discover -s tool/ci -p 'test_android_*.py'`。Windows 使用 x64 主机。无需注册 runner 或提供发布凭据。

在一个新的批次目录（例如 `build/release/local.3/`）中，放入本次 `local-android.json`、`local-linux.json`、`local-windows.json`，在其 `packages/` 子目录只放同一版本的三份 APK、Android 签名清单、Windows amd64 安装器与便携 ZIP、Linux amd64 tar.gz。执行：

```sh
python tool/ci/verify_local.py build/release/local.3
```

[本地验包脚本](../tool/ci/verify_local.py) 检查计时记录、文件集合、APK 签名清单与摘要、Windows ZIP 完整性、Linux 可执行权限和两份桌面包中的内核摘要。通过后在批次目录写入 `benchmark.json` 和 `*.sha256`。该流程仅用于本地测试，不取代完整发行包及配套源码检查。

### 本机桌面 ARM64 交叉打包

本地计时入口的 `--arm64` 用于准备好交叉工具链的 Windows x64 或 Linux x64 检出。受保护的 Windows 打包任务采用相同的交叉编译路径，版本与签名由正式工作流提供；Linux ARM64 仅用于本机试验。两套架构共享 Flutter 临时输出，必须串行构建，切换架构时核对原生插件、内核、助手和 Dart 快照的实际架构。

先按上文准备相应平台的 x64 环境。Flutter 3.50.3 的高层命令会选择 Windows 主机架构或拒绝 Linux x64 → arm64；本地脚本只用它生成项目配置，再由目标架构的 CMake 工程调用 Flutter 自带的 `release_bundle_<平台>-arm64_assets`。使用独立的 FVM 缓存，避免覆盖日常开发所用 SDK。下面是本次工具链的准备条件：

- 核对 `.fvm/flutter_sdk/bin/cache/engine.stamp`。本次为 `95122026668d749d712dbdb069255e7385e5029f`，从 Flutter 官方 `https://storage.googleapis.com/flutter_infra_release/flutter/<engine>/` 获取目标 `windows-arm64-release/windows-arm64-flutter.zip` 或 `linux-arm64-release/linux-arm64-flutter-gtk.zip`，解压到该 SDK 的 `bin/cache/artifacts/engine/<平台>-arm64-release/`。保留 Windows PDB。使用同一引擎版本的 ICU 数据和 Windows C++ 包装源码。Windows 包的快照生成器可在 x64 上运行；Linux 使用 QEMU 用户态执行原版 ARM64 `gen_snapshot`，需提供对应动态加载器和运行库。不能用 x64 的引擎或快照替代。
- 两个 Rust 工具链（1.99.0、1.100.0）都安装对应平台的目标。Flutter 钩子仅转发部分环境变量；需要传给 Rust 构建脚本的编译器、归档工具、头文件和库路径可通过独立的 `CARGO_HOME/config.toml` 的 `[env]` 提供。不要把机器路径写入仓库配置。
- Windows 需要 Visual Studio 2022 的 x64→ARM64 编译器、ARM64 MSBuild 目标、Windows SDK、ARM64 CRT 库与可再分发 DLL。使用带目标架构的开发者环境，`cl`、`link`、`lib` 都必须产出 ARM64，汇编用目标为 `aarch64-pc-windows-msvc` 的 clang-cl，Go 使用 LLVM-MinGW 的 `aarch64-w64-mingw32-clang`。Rust 目标为 `aarch64-pc-windows-msvc`。BoringSSL 的 CMake 工具链需在包含 Concord 自带的 `cmake/boring-arm64-windows.cmake` 前设置 `CMAKE_SYSTEM_NAME=Windows` 和 `CMAKE_SYSTEM_PROCESSOR=ARM64`；若由 Cargo 指定，使用带连字符的目标专用键 `CMAKE_TOOLCHAIN_FILE_aarch64-pc-windows-msvc`。可用 `VCToolsRedistDir` 指向包含 `arm64/Microsoft.VC*.CRT` 的目录。
- Linux 使用 `aarch64-unknown-linux-gnu` 和 Ubuntu 24.04 arm64 sysroot，含 GTK、libsecret、liblzma 等开发包。设置 `HUARUNWIN_ARM64_SYSROOT`、`HUARUNWIN_ARM64_TOOLCHAIN`，分别指向 sysroot 和 CMake 交叉工具链文件。工具链需设置 Linux、aarch64，并将编译器、链接器和归档工具以 `FILEPATH` 写入 CMake 缓存；Flutter 还会在 C++ 编译器旁查找 `clang`。Cargo 指定目标 linker、CC、CXX、AR、pkg-config 目录和 bindgen 的 ARM64 头文件，确保不链接主机库。

在相应的独立环境中运行 `python tool/ci/package_local.py windows --arm64 --number 3` 或 `python3 tool/ci/package_local.py linux --arm64 --number 3`。将同版本的三份 ARM64 桌面产物和两份 `local-<平台>-arm64.json` 加入上述六包批次的副本，使用 `python tool/ci/verify_local.py <批次目录> --include-arm64` 检查共九份包及一份 Android 清单。实际验证范围见[验证记录](verification.md)。

Linux x64 上需另备 `xvfb-run`、`xwininfo`、QEMU 用户态模拟器和 sysroot 内的 Mesa 软件渲染库。保留 `HUARUNWIN_ARM64_SYSROOT`，用 `QEMU_AARCH64` 指向模拟器（默认 `qemu-aarch64`），执行 `bash tool/ci/test_linux_arm64.sh <linux-arm64.tar.gz>`。脚本先验包，再在临时解压目录为子进程加上 QEMU 启动器，检查窗口、内核连接和状态调用；不需要注册系统级 binfmt。原 tar.gz、应用和内核二进制不变。模拟启动不能替代 ARM64 真机验收。

## 桌面嵌入版

Flutter 的 setup 钩子按目标架构生成内核、tsnet 库及 Windows／Linux 的代理助手。输出位于子模块的 `libclash/embedded-<平台>-<架构>/`，由 `current` 指向同次构建。macOS 的 `macos/embed_concord.sh` 按 Xcode 要求的架构合并、签名。Windows 和 Linux 通过 CMake 3.19 或更高版本读取清单并校验内核摘要。Windows x64 需要 MinGW GCC 和 NASM，ARM64 需要支持 aarch64 的 LLVM-MinGW。Linux 需要 GTK、libsecret 的开发文件和 C 编译器。

在开发机查看页面使用 `fvm flutter run -d macos --dart-define=DEVELOPER=true`，其他桌面平台替换设备参数。该模式保留真实内核和界面，限制系统代理、TUN 与登录项变更。普通构建的接管与退出行为需在隔离环境另行验证。

## Android

先安装 Python 3.9 或更高版本、Rustup、Go 1.27.3、Android SDK 和 JDK。以下命令用于 macOS 构建主机，使用含 libclang 的完整 Xcode。Android 工具通过 `ANDROID_HOME` 定位，安装 Android SDK Command-line Tools（latest），确保 `rustup` 和 `go` 在 PATH 上。

```sh
"$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --install \
  'platforms;android-35' 'platforms;android-36' 'platforms;android-37.0' \
  'build-tools;36.0.0' 'build-tools;37.0.0' 'ndk;28.2.13676358' 'cmake;3.22.1'
export PATH="$ANDROID_HOME/cmake/3.22.1/bin:$PATH"
rustup toolchain install 1.100.0 --profile minimal --component rustfmt \
  --target aarch64-linux-android,armv7-linux-androideabi,x86_64-linux-android
rustup toolchain install 1.99.0 --profile minimal --target aarch64-linux-android,armv7-linux-androideabi,x86_64-linux-android
python3 tool/build_proxy_android.py
fvm flutter devices --machine | jq '.[] | select(.targetPlatform | startswith("android"))'
fvm flutter run -d "$ANDROID_SERIAL"
fvm flutter build apk --debug
```

Android 使用 Gradle 9.8.0、AGP 9.4.1、内置 Kotlin、新版 DSL 和 Java/Kotlin 17 编译目标。Kotlin 插件版本声明为 2.4.20。编译及目标 API 均为 37，本地使用 SDK Platform 37.0 和 Build Tools 37.0.0。最低 API 24 和 NDK 28.2.13676358 跟随固定的 Flutter SDK。文件选择器升级到 `file_picker` 13，桌面目录选择使用 `pickDirectory` 返回的文件 URI，Android 仍使用原有系统目录选择和授权流程。

Android 默认包含[代理仪表盘](proxy-dashboard.md)。宿主 Gradle 导入 Fork 的 `common`、`core`、`service` 和应用 Kotlin 源目录，使用预构建的 Concord 和 JNI，避免重复编译。Concord 使用 Rust 1.100.0。Flutter 构建钩子按 `plugins/native/rust/rust-toolchain.toml` 使用 Rust 1.99.0 编译 `libnative.so`。不要用全局工具链覆盖两个项目各自的版本。

Android 构建与源码打包共用 `third_party/FlClash/android/core/jni/`，包括 Cargo 清单、锁文件和 Rust 源码。Git 工作区在编译前会自动核对主仓子模块指针、Fork 检出、Concord 和 Prism UI 的固定提交及离线许可。可先执行 `python3 tool/ci/check_flclash.py`。遇到版本不符时先保留本地改动并检查子模块状态，升级步骤见[适配规范](flclash-adaptation.md#升级与验收)。

首次构建会下载校验固定的 Concord 源码，按锁文件构建 Rust、Go 和 JNI。输出位于 `build/proxy/jniLibs/<ABI>/`。只调试某个架构时可用 `python3 tool/build_proxy_android.py --abi arm64-v8a`，搭配 `fvm flutter build apk --debug --target-platform android-arm64 --split-per-abi`。另两组分别为 `armeabi-v7a` 与 `android-arm`、`x86_64` 与 `android-x64`。缺少所选架构的任一库时 Gradle 会中止构建。完整 APK 和流水线需要三个架构。执行 `fvm flutter clean` 或更新内核、JNI、工具链后重新构建，可用 `--cache` 指定独立的原生构建缓存。再次运行会根据已校验的归档恢复缺失或不一致的内核源文件。不要在缓存目录手动修改源码。Rust、JNI 及 ARMv7 的 Go 链接步骤均要求与 16 KiB 内存页兼容。ARMv7 使用生成的 NDK 编译器包装脚本，链接参数在上游生成构建摘要前生效。

如需在清理工作区后复用已编译的库，可设置 `ANDROID_CORE_CACHE` 指向工作区外仅本人可写的专用目录，运行 `python3 tool/build_proxy_android.py --library-cache "${ANDROID_CORE_CACHE:?}"`。此选项默认关闭，和保存源码及 Cargo 中间文件的 `--cache` 相互独立。脚本按 ABI 保存三个库及摘要，核对构建脚本、Concord 固定版本及归档摘要、JNI 文件、证书包、Cargo 配置、工具链版本和相关编译参数。仅修改 Flutter 页面时可直接恢复通过校验的库。缓存目录需要可信，不能导入他人提供的 ZIP。需要从源码重编时省略 `--library-cache`。

内核构建脚本按固定 SHA-256 核对 `assets/proxy/ca-certificates.crt`，把它写入临时解压的 Concord 源码目录，保留子模块原始占位文件。Flutter 的代理请求使用同一份证书包和独立的 `SecurityContext`。更新上游基准时对照 Fork 的 `.github/workflows/build.yaml` 中的 `CA_BUNDLE` 和 `CA_BUNDLE_SHA256`，同步证书文件、构建摘要和许可说明，再重建全部架构。发布校验同时核对 APK 中的 Flutter 资源和内核二进制，旧内核缺少该证书包时必须重新构建。

同次 Release 的 `*-proxy-source.tar.gz` 可与对应提交的客户端源码 ZIP 一起使用。在解压后的 `proxy-source` 目录用 `shasum -a 256 -c SHA256SUMS` 核对归档。将固定版本的 `concord-*.tar.gz` 放入 `build/proxy/native/` 可复用源码。GitHub 自动生成的客户端 ZIP 不含子模块内容。用 ZIP 构建时，将配套源码包内 `FlClash-*.tar.gz` 的顶层目录内容解压到 `third_party/FlClash/`，再分别将 `prism_ui-*.tar.gz` 和 `concord-*.tar.gz` 去掉顶层目录后解压到其 `plugins/prism_ui/` 和 `concord/`，跳过上面的 Git 命令。无 Git 元数据时，Android 构建脚本核对 JNI 必要文件、离线声明和下载摘要，无法从 Git 确认提交，须使用同一次发布的配套归档。Cargo、Go 及 Gson 源码归档可分别解压查阅或用于本地依赖镜像。正常构建仍需访问 Flutter、Pub、Maven、Cargo 和 Go 依赖源。在已同步子模块的 Git 工作区生成本地源码包可执行 `python3 tool/package_proxy_sources.py --output build/proxy/source.tar.gz`。

单独核对嵌入版存储位置和原生库加载时，在隔离的测试设备上安装 Debug 应用和同一次构建的 `:app:assembleDebugAndroidTest` 测试包，执行以下命令。用例核对 Android 模块目录、偏好前缀及 JNI 加载，不发起代理连接。

```sh
adb -s "$ANDROID_SERIAL" shell am instrument -w \
  -e class win.huarun.huarunwin.proxy.EmbeddedProxyTest \
  win.huarun.huarunwin.test/androidx.test.runner.AndroidJUnitRunner
```

Android 正式渠道不能使用调试签名。复制 `android/key.properties.example` 为 `android/key.properties`，填写 Release 密钥路径、别名和密码，并把密钥文件保存在仓库之外；`key.properties` 与密钥文件已加入忽略规则。缺少有效配置时，本地 release 构建会明确失败。

本地 Debug 身份可用 `android/debug-signing.local.properties.example` 复制为 `android/debug-signing.local.properties` 后指定。已有身份迁移目录或更换 keystore 密码时保留原私钥和证书，不重新生成 Debug 身份。未提供该文件时仍使用 Android 默认调试配置，便于首次本地编译；已提供但不可用时不静默回退。

`storeFile` 建议使用构建机的绝对路径，模板中的 `/path/to/huarunwin-release.jks` 仅为占位符；Windows 路径可使用正斜杠。若使用相对路径，则以 `android/app` 为基准。缺少或未填完签名配置不影响 debug 构建；正式发布后须保管同一密钥及备份，不能靠换用调试签名完成覆盖升级。

GitHub Actions 的 Android 任务编译 Debug 应用与 instrumentation APK，PR 无需签名 Secrets；预发布分支和正式标签 还会构建三种 ABI 的签名 APK，核对身份、版本和证书。Debug／Release 两组各五项签名 Secrets、产物清单和配置状态见[发布与许可](releasing.md)。本地仅编译 instrumentation（不运行设备测试）可在 `android/` 下执行 `./gradlew :app:assembleDebugAndroidTest -Ptarget-platform=android-arm64`，运行前按本机配置设置 `JAVA_HOME` 和 `ANDROID_HOME`。

本机统一通过 `fvm flutter ...` 使用 `.fvmrc` 指定的 Flutter SDK，避免受系统 PATH 中其他 Flutter 版本影响。IDE 的 Flutter SDK 路径可配置为项目内的 `.fvm/flutter_sdk`。GitHub Actions 使用固定提交的 Flutter Action 读取同一 `.fvmrc` 安装 SDK，核对实际版本后直接执行 `flutter`／`dart`；CI 不安装 FVM，详见[发布与许可](releasing.md)。

Dart 检查同样使用 `fvm dart ...`，例如 `fvm dart analyze lib test`。Android 构建所需的 JDK、Android SDK 和目标设备分别通过 `JAVA_HOME`、`ANDROID_HOME`、`ANDROID_SERIAL` 等标准环境变量配置；具体值由开发者在本地设置，不写入仓库。文档命令使用仓库相对路径或占位符，不包含个人用户目录、机器标识、代理配置及参考项目的个人检出位置。

Debug 模式下，共用 HTML 客户端对 `github.com`、`raw.githubusercontent.com` 和镜像使用的 `cdn.jsdelivr.net` 输出以 `[GitHub]` 开头的诊断日志，可在 `fvm flutter run` 控制台或 Android logcat 中筛选。日志包含请求编号、耗时、当前版本 User-Agent、HTTP 状态、重定向、响应类型与长度，以及版本列表、附件解析数量、推荐选择和失败阶段；`http.start` 在读取包信息之前输出，`http.send` 表示已准备好发送请求。连接失败记录 Dio 类型、底层错误类别及可用的系统错误码，不输出凭据、查询参数、完整请求头、HTML 正文、连接 IP／端口或本机路径，也不上传日志。Profile／Release 模式不输出这些诊断。新增拦截器后，在已有 Flutter 调试会话中按大写 `R` 热重启以重新创建客户端，再手动复现；仅热重载可能仍沿用原有拦截器。

客户端自身更新的本地 debug 运行默认使用 `debug` 渠道，release/profile 默认使用 `release`。`HUARUNWIN_UPDATE_CHANNEL` 只选择更新渠道，不自动更换本地签名文件；需要经过 release 优化且沿用 Debug 身份的测试包时，使用 CI 的 `pre` 分支流程，由工作流明确选择 Debug Secrets。两类渠道的日志与下载地址均配置在公开仓库 `huarunwin-hub/api/updates.json`；详情见[发布与许可](releasing.md)。

纠错页的 Debug 与正式构建均固定使用 `https://huarun.win/corrections/app`，不再读取局域网覆盖参数。页面及样式是静态文件，提交仍使用网站既有在线接口；可直接运行客户端检查线上页面，验收无需提交真实纠错。

Windows 纠错页通过 [`webview_flutter_windows`](https://pub.dev/packages/webview_flutter_windows) 1.3.0 接入 WebView2，最低 Windows 10 1809，运行时需要 Microsoft Edge WebView2 Runtime。客户端检查运行时是否存在，缺失时提供官方安装页面；不会自动下载安装。插件使用当前用户 LocalAppData 下的独立网页数据目录保存会话，不在程序安装目录写入。新增原生插件后须重新编译 Windows 客户端，热重载无法添加原生能力。构建需要 Visual Studio 2022 C++ 工具链，插件通过 NuGet 获取 WebView2 SDK 与 WIL。

本机 Windows 使用目标架构对应的 Windows 主机与 FVM，执行 `fvm flutter build windows --release`；当前 Flutter 按运行 SDK 的主机架构选择 x64／ARM64。产物分别位于 `build/windows/x64/runner/Release` 和 `build/windows/arm64/runner/Release`。Windows CMake 禁用仅由 Android 依赖引入的 JNI 探测，客户端在 Windows 不依赖 JVM。CI 的 EXE／ZIP 包装另需 Inno Setup 6 及对应架构的 Visual C++ 可再分发运行库，详见[发布与许可](releasing.md)。

Windows 应用显示名称为“华润赢”，覆盖原生窗口标题、程序描述、安装器、快捷方式和卸载列表；主程序仍为 `huarunwin.exe`。名称变更从重新构建／打包后生效，既有 Release 附件保持原样。

macOS 产物：`build/macos/Build/Products/Release/华润赢.app`，应用名称统一为“华润赢”。最低 macOS 13，本机构建默认包含 arm64 和 x86_64，CI 按架构分别构建。构建自动编译并嵌入 Swift 安装助手。`macos/Installer/main.swift` 为命令入口，`InstallerOperations.swift` 复用安装／卸载／自身更新检查，`AdminService.swift` 提供首次授权后的受限常驻服务；Runner 的 `AdminHelper.swift` 和 `AdminServiceProtocol.swift` 负责客户端与双向 XPC 身份校验。按需授权及当前本地签名限制见[安装流程](installation.md#mac-管理员助手)。

Flutter 框架嵌入阶段显式声明应用包内的框架输出，使仅改动 Dart 的增量构建也重新签署外层应用，避免助手严格核对客户端时拒绝旧的嵌套代码签名。

macOS 窗口在 Flutter 首帧完成绘制后显示，避免冷启动初始化期间露出黑色空窗；目录网络请求异步进行，不作为显示窗口的条件。

## Linux

Linux 发布目标为 amd64（x86_64），CI 在 Ubuntu 24.04 上构建 Flutter GTK Release bundle，并对下载后的 tar.gz 执行解压和启动检查。本地构建同样需要 Linux 主机，以下命令用于在 Ubuntu 24.04 上准备构建依赖、运行和构建客户端。

```sh
sudo apt-get update
sudo apt-get install -y --no-install-recommends clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev liblzma-dev
fvm flutter pub get
fvm flutter config --enable-linux-desktop
fvm flutter run -d linux
fvm flutter build linux --release
```

产物位于 `build/linux/x64/release/bundle/`，运行其中的 `huarunwin` 时须保留同级 `lib/` 与 `data/`。CI 使用 `python3 tool/ci/build.py package-linux`，结合该次发布的元数据生成 `build/release/packages/HuarunWin-版本-linux-amd64.tar.gz`。客户端运行依赖和解压步骤见[安装流程](installation.md#linux-运行与安装)。

如需桌面菜单入口，确保桌面会话的 `PATH` 能找到解压目录中的 `huarunwin`。将包内 `win.huarun.huarunwin.desktop` 复制到用户数据目录下的 `applications/`，将同名 PNG 复制到 `icons/hicolor/256x256/apps/`。用户数据目录为 `${XDG_DATA_HOME:-$HOME/.local/share}`。压缩包不会自动写入这些位置。

应用库支持按发行版软件包数据库与桌面启动项匹配本机应用，并提供 AppImage 安装、打开及卸载。Linux 的纠错页尚未接入 WebView，当前 tar.gz 客户端通过下载新版后完整解压更新，具体能力和限制见[功能与界面](features.md)及[客户端自身更新](self-updating.md#平台安装方式)。

自动打包及 runner 配置见[发布与许可](releasing.md)，检查命令和历史验证范围见[验证记录](verification.md)。
