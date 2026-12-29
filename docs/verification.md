# 验证记录

## 2026-12-30 启动恢复、应用库刷新与下载副本

- Windows x64 使用 FVM 固定的 Flutter 3.50.3 执行 `fvm flutter analyze --no-pub`，无问题。全量 Flutter 测试 602 项通过，23 项按平台条件跳过。首轮 Windows 安装交接组件测试停在等待历史写入，修正无恢复任务时的等待逻辑后重新跑完。新增用例覆盖启动并发、异常目录设置、较大历史文件、启动中关闭、刷新时序、缓存警告、慢速副本与取消。
- Linux x64 全量 Flutter 测试 610 项通过，15 项按平台条件跳过。首轮界面测试中，Linux 直接查询宿主软件包，未经过测试替换的原生通道，导致等待页面稳定超时。布局、导航和刷新测试改用独立的空应用清单后，Windows 和 Linux 分别从头复跑通过。Linux 安装器的文件及软件包专项用例保留。
- `python -m unittest discover -s tool/ci -p 'test_*.py'` 的 56 项测试通过。`python tool/ci/check_flclash.py` 通过，固定的代理子模块未变。
- Android 14 x86_64 隔离模拟器实际执行 50 项原生测试，全部通过。首轮安装器测试一次性读取较大的 Debug APK 导致内存不足，改为分块计算 SHA-256 后复测通过。目录授权测试覆盖逐目录释放、进程重启、重新选择、兼容旧记录和释放失败后重试。调试包使用固定版本的 x86_64 原生库和测试签名。
- 在模拟器内打开应用库，断网下拉后看到缓存提示和“更新检查未完成”，重新联网点击“重试”后提示消失。在系统选择器先后选中两个空白测试文件夹，核对第一项持久授权释放、第二项保留读写权限，恢复默认后两项持久授权均已释放。系统管理的临时 Activity 授权与持久授权分别核对。
- 使用 1,000 条有效合成记录、1 条重复记录和 1 条损坏记录冷启动。核对原文件备份逐字节一致、有效记录顺序及中断任务状态。应用库显示 1,000 项和恢复提示。未使用个人下载记录。
- 临时工程直接调用 Gradle 时，首次未传入 Flutter 版本，显示无效的默认版本。按 `pubspec.yaml` 传入版本后重新构建，核对系统版本名、版本码和设置页均正确，再次执行 50 项原生测试通过。并行测试时一次启动等待超时，之后界面可用。其他测试退出后，带着 1,000 条历史和一条已保存副本的导入任务连续冷启动 3 次，均成功进入发现页，记录完整。
- 在系统选择器导入本次构建的测试 APK。拒绝通知权限后仍能保存原始副本。连续保存两次仅生成一份文档，核对 URI 复用、SHA-256 一致、任务仍为下载完成，目标文件夹无遗留临时文档。切到已有同名不同内容文件的文件夹后，新副本带编号且摘要一致，目标目录的原文件和旧目录已完成的副本均保留。
- `fvm dart tool/check_live_html.dart` 分别检查主站与 GitHub Pages。两站各解析到 342 个应用、5 条 FlClash 版本、48 个 VPS 条目和 60 个机场条目，详情与 APK 入口检查通过。数量仅为当次观察，未下载这些附件。

本轮未在 ARM 真机、云端文档提供方或正式签名的发布包上执行端到端验证。

## 2026-12-29 发布候选 pre.75

[主仓 abba8d0](https://github.com/huarunwin/huarunwin/commit/abba8d0eb89c64851e8e1e3d55f067092fb31d18) · [Actions #75](https://github.com/huarunwin/huarunwin/actions/runs/52541388121)。相对 #74 只改工作流与开发文档。为解决托管机连续未分配，本轮临时选择 GitHub 托管 Intel Mac，已确认两份 DMG 和总检查均开始执行，随后删除临时变量并核对恢复默认配置。客户端 `main` 与 `dev` 同步，只触发一次 `dev` 构建。

- 托管总检查：静态分析无问题，56 项 Python 和 612 项 Flutter 测试通过。安装与管理员助手检查通过。该结论来自 #75 任务日志，不是把本地平台跳过的用例计为通过。
- Windows：x64、ARM64 的 ZIP 分别包含 328、327 个文件，架构、回环工具身份、内核摘要、许可及更新脚本通过。同架构相较 #74 未缺文件。用 `v0.10.0` 原版更新脚本核对两架构新安装器，均接受匹配版本并拒绝错误版本，交接前取消。Windows x64 正常退出旧版后实际覆盖安装，返回 0，无需重启，安装目录的 328 份文件均与 ZIP 一致。新版回环工具只读检查通过，主程序和内核正常运行。设置页显示「华润赢 版本 0.11.0-pre.75」，手动检查提示当前已是最新版本。日志页显示 `0.11.0` 尚未发布，5 条日志完整，包含旧便携版更新提示。
- Android：核对三种 ABI 的 SHA-256、版本码和签名记录，证书与 #74 一致。Android 14 x86_64 模拟器重启后，保留数据从 #74 覆盖升级到 #75，版本码由 4074 变为 4075。升级前后均可手动开启 VPN，通过原先选择的 B 节点获得隔离服务的回显。升级后冷启动未自动连接；停止后 VPN、隧道和服务退出，未见崩溃。没有在 ARM 真机上安装或以正式渠道证书测试升级。
- Android 原生测试：从同轮公开客户端 ZIP 与代理源码包还原独立工程，使用 FVM 固定的 Flutter 3.50.3、Gradle 9.8.0 和临时调试签名构建 x86_64 Debug 与 instrumentation APK，分别用时 291 秒和 44 秒。核对包名和测试目标，Debug 包中 `libconcord.so`、`libconcord_tsnet.so`、`libcore_jni.so` 与 #75 对应 APK 逐字节一致。另开空白 Android 14 模拟器，实际执行 `EmbeddedProxyTest` 两项，后台启动的独立存储路径、偏好前缀与内核加载均通过。此处仅执行这两个原生测试，区别于 CI 的 instrumentation 编译检查。
- Linux：托管 Ubuntu 启动检查通过。本机下载后核对 340 个文件，较 #74 仅版本信息及应用库内容变化。主程序、内核、助手和动态库均为 x64，内核摘要、许可及 16 张托盘图标一致。
- macOS：两种架构的签名及镜像检查通过。本机下载并只读展开，两份镜像的应用名称、Bundle ID、构建号 75、定位文案、8 张单色和 16 张彩色菜单栏图标符合预期。各自识别到的 3 个可执行文件和 6 个动态库均为目标架构。未在 Mac 上实际运行。
- 源码：公开客户端 ZIP 的 458 个文件与该提交的 Git 归档逐字节一致。代理源码包的 666 项内部摘要全部匹配，607 条 Cargo 许可记录对应实际归档，固定 Fork 含 JNI 源码，未夹带旧版回环工具。
- 发布结果：11 项任务全部成功。从工作流创建到发布任务结束共 61 分 29 秒。公开 `pre` 切换至 `0.11.0-pre.75`，指向 `abba8d0`，旧附件已清理。13 个公开附件齐全，12 份本地候选文件摘要均与 GitHub 及公开清单一致。匿名重新下载 Windows x64 安装器及校验清单，安装器与实测包摘要相同，清单与本机按发布脚本生成的内容逐字节一致。`check-tag v0.11.0` 再次通过，正式 Latest 仍为 `v0.10.0`。

本轮各任务用时按 GitHub 的开始与结束时间计算，包含环境准备和上传。不同任务可并行，不能直接求和当作总等待时间。

| 任务 | 构建机 | 用时 |
| --- | --- | ---: |
| Linux amd64 | 专用 Linux x64 | 3 分 00 秒 |
| Linux 启动检查 | 托管 Ubuntu | 47 秒 |
| Android 内核与代理源码 | 专用 Linux x64 | 2 分 32 秒 |
| Android 三份签名 APK | 专用 Linux x64 | 7 分 37 秒 |
| Android Debug 和 instrumentation 编译 | 托管 Ubuntu | 6 分 41 秒 |
| Windows ARM64 两包 | 专用 Windows x64 | 5 分 37 秒 |
| Windows x64 两包 | 专用 Windows x64 | 7 分 14 秒 |
| macOS ARM64 DMG | 托管 Intel Mac | 49 分 56 秒 |
| macOS x64 DMG | 托管 Intel Mac | 52 分 09 秒 |
| 分析、测试与安装助手检查 | 托管 Intel Mac | 56 分 54 秒 |
| 上传、匿名下载核验与更新预发布 | 托管 Ubuntu | 4 分 15 秒 |

## 2026-12-29 候选包升级与代理实测

[主仓 7a98e94](https://github.com/huarunwin/huarunwin/commit/7a98e94b40e4a6c331af6c325dca3d3488b212b0) · [Actions #74](https://github.com/huarunwin/huarunwin/actions/runs/52526078524)。以下安装使用该次构建的 `0.11.0-pre.74` 附件，前一版为 `0.11.0-pre.73`。两个版本均为预发布渠道。

- Windows x64：在旧客户端运行时启动新安装器，静默安装返回 7，原文件未变，客户端仍响应。正常退出主程序和内核后用同一安装器重试，返回 0，无需重启。安装目录的 328 个文件与便携版逐个比对 SHA-256 一致，主程序版本为 `0.11.0-pre.74+74`，重开后窗口标题为「华润赢」，主程序和内核均在运行。安装目录中的回环工具通过只读枚举。两种架构的 ZIP 都已核对新工具标识、PE 架构、内核摘要、更新脚本和许可文件。未在 Windows ARM64 真机运行。
- Android：三份 APK 与签名清单摘要一致，各 ABI 的证书指纹与上一版相同，版本码均递增 1。在独立 Android 14 x86_64 模拟器中，先用旧版导入临时订阅，系统授权页显示华润赢。未给请求指定代理，开启 VPN 后分别通过节点 A、B 收到对应的唯一回显，停用后重开仍选 B。保留数据覆盖安装新版，冷启动成功，未自行连接。启动后确认系统 VPN、隧道和服务均存在，两次请求都收到 B 的回显；停止后三者均退出，未发现崩溃。测试服务仅响应隔离目标，不转发到外网，未使用个人订阅或操作手机。
- 本机 Flutter：直接运行测试时，Concord 默认输出目录过深，BoringSSL 的 CMake 编译探测出现 MSBuild `MSB3491`。改用 `tool/ci/package_local.py` 的 `desktop_cache` 短目录，在固定 FVM 下运行主项目测试，589 项通过，23 项按平台条件跳过，无失败。复跑 24 项 Android 导航测试通过。在同一短目录配置周期内连续运行 14 项应用更新测试，两次均通过，各耗时约 22 秒和 20 秒，均出现 `File modified during build. Build must be rerun.` 提示并重写原生依赖清单。受版本控制的源码无变动，尚未定位重复构建的具体触发项。
- 旧版更新入口：下载 `v0.10.0` 的 Windows x64、ARM64 便携包并核对摘要。两个包内的更新脚本与该标签源码一致，用各自的旧主程序和对应架构的新安装器验证，均接受 `0.11.0-pre.74`，也都拒绝人为填错的版本。在安装交接前取消，未运行旧版或在 ARM64 设备安装。正式版三份 Android APK 的签名清单与预发布证书不同，正式渠道升级须另验。
- Android 新用户：在同一模拟器创建无应用数据的临时用户，首次启动进入发现，目录正常加载，VPN 未开启。切换翻墙优先后保留设置页、底栏即时更新。关于页可进入软件许可，首项「华润赢客户端」显示 GPL 第 3 版正文，FlClash 项包含上游、适配分支及固定提交。
- Windows 系统代理：在隔离环境对固定 Fork 的原生接管与恢复逻辑使用内存读写，验证重复接管后恢复、保留第三方改写、失败重试和 PAC。未修改宿主系统代理、网卡、回环豁免或信任证书，不能据此认定已完成真实系统接管测试。
- Linux x64：托管机启动检查通过。下载 tar.gz 后核对主程序、内核、助手和动态库的 ELF 架构、内核摘要、许可、16 张托盘图标和「华润赢」桌面入口。另用固定 Fork 的 Dart 接管与恢复函数、手动构造的 GNOME 命令计划和独立 GSettings keyfile 验证配置归属。最初逐条跨系统启动进程出现读取失败，改用单一测试进程调用真实 `gsettings` 后，重复接管并还原 8 项配置、PAC 还原、再次接管、第三方改写后不覆盖均通过。未操作真实桌面会话，未覆盖 KDE 或 MATE。
- 托管机分配：#74 的 `build` 和 `macOS arm64` 连续三轮均在执行任何步骤前因 GitHub 未分配 `macos-15` 而取消，发布跳过，原 `pre` 保留。其余 8 项任务通过。为此增加[托管 Intel 备用调度](releasing.md)，原工作流与修改版均通过 actionlint 1.7.12。此前 [Actions #70](https://github.com/huarunwin/huarunwin/actions/runs/52416237826) 的两份 DMG 与总检查均曾在托管 Intel 上成功，但该次整体未通过。
- 托管 Intel Mac：DMG 构建成功，任务用时 54 分 34 秒。下载并只读展开后，应用名称与显示名均为华润赢，Bundle ID、Wi-Fi 定位说明正确。8 张单色与 16 张彩色菜单栏图像均与仓库一致。未在 Mac 图形界面运行。
- 代理源码归档：逐项核对 666 个内层文件的 SHA-256、607 条 Cargo 许可记录与归档对应关系。固定 Fork 是 `03489ab4`，包含 Android JNI，不含旧版预编译回环工具。
- 客户端源码：匿名下载候选提交的公开 ZIP。Windows 默认 Git 导出有 387 个文件仅换行不同，单次使用 `git -c core.autocrlf=false archive` 导出后，458 个文件路径和内容逐字节一致，包含主仓回环工具源码。
- [Hub 8963df0](https://github.com/huarunwin/huarunwin-hub/commit/8963df0) 已补齐两个渠道的 `0.11.0` 预备日志，含旧版 Windows ZIP 升级说明。公开数据通过 `python3 tool/ci/release.py check-tag v0.11.0`，检查时两个渠道仍指向 `0.10.0`。正式标签及指针切换按[发布流程](releasing.md)另行执行。

## 2026-12-29 Windows 升级与发布准备

以下 Windows 修复在 `pre.73` 构建之后完成，尚未进入该公开包。

- 安装版：旧日志记录 Windows Restart Manager 识别到主程序与内核后，等了约 31 秒仍未能全部关闭，随后回滚。日志不能确定哪个退出步骤超时。新版在写入前检查目标目录的主程序和内核占用，提示用户退出后重试，不强制结束进程。用已有 x64 载荷和 Inno Setup 6 编译成功；用相同的安装前检查代码、独立安装标识及无窗口测试程序验证全新安装、两种运行中占用和两次退出后重试。占用时静默安装均返回 7，原进程和文件保留；三次可安装场景均返回 0。未用这版安装器覆盖真实客户端。
- 便携版：修复 ZIP 更新漏掉代理内核、助手和清单。用 Windows PowerShell 执行 `tool/check_windows_self_update.py` 的 12 个隔离用例，通过正常升级、备份、重启、取消、无效包拒绝和占用回滚。另用公开校验清单与 Actions 的 Windows x64 ZIP 运行生产更新脚本，328 个文件全部暂存且 SHA-256 与解包内容一致，替换前取消成功。旧版升级方式见[自身更新](self-updating.md)。
- 代理：Windows 上用 FVM 运行固定 Fork 的代理管理、VPN、退出清理、订阅信任、TUN 设置及模型七组测试。测试副本补齐根证书和着色器后，首次运行 66 项通过、2 项缺少内核定义文件；加入固定的 `concord/schema/config-schema.json` 后复跑 68 项通过。测试副本关闭原生构建钩子，不代表真实 VPN 或系统代理接管。未检测到可用的 Android 调试设备，本轮没有操作真实订阅、TUN、系统代理或证书。
- 回环工具：固定 Fork 的 `windows/EnableLoopback.exe` 为 Progress Software Corporation 签名的 1.4.3.0，签名验证有效，SHA-256 为 `0ccf6f4b2f6e89ddb50b3075fd6b604ef7c0d6b13ce377781d898dcd8f9c91d7`。[官方扩展页](https://www.telerik.com/fiddler/add-ons)提供的独立安装包内是 2012 年的程序，文件表未见独立许可文件；[现行 Fiddler Classic 许可](https://www.telerik.com/purchase/license-agreement/fiddler)注明适用于 Fiddler Classic 6.0.20262 及后续版本。两者均不足以确认上述旧版独立工具的再分发授权。
- 处理结果：保留固定 Fork，以主仓 GPL-3.0-only 的 `windows/loopback` 自行编译，不再分发旧工具。已单独编译 x64 与 ARM64，x64 通过系统只读枚举及初始选择比对，隔离数据验证保存、冲突拒绝、权限失败及移除最后一项，未修改本机真实豁免。实际生成 Fork 归档，已排除预编译工具并保留 JNI。新增错误工具身份拒绝场景后，13 项 Windows 更新测试、56 项发布脚本测试均通过。

## 2026-12-29 代理品牌发布验证

[适配提交 03489ab4](https://github.com/huarunwin/FlClash/commit/03489ab40ec0b52214b357b6e271c031f5431cb3) 补齐文件入口与文案，快捷操作使用宿主蓝。Windows 上按 UTF-8 运行 56 项发布脚本测试通过。Fork 首轮 161 项通过、6 项失败，其中 Linux 信任库测试夹具在 Windows 上误拆盘符，仪表盘测试等待持续动画超时。改用相对目录和平台路径拼接，布局完成后检查原有导航断言；Windows 复跑 167 项全部通过。Linux 在导航测试修正后、Windows 夹具修正前也通过同组 167 项。测试覆盖嵌入入口、偏好、WebDAV、证书、托盘与实时状态，按测试范围约定跳过重复构建 Concord，没有操作真实证书或代理设置。

[主仓 718c6fa](https://github.com/huarunwin/huarunwin/commit/718c6faac451e75fa3c7047ea46a52ac2cc47397) 的 [Actions 第 73 次构建](https://github.com/huarunwin/huarunwin/actions/runs/52490182241) 中，主仓静态分析无问题，56 项 Python 测试和 612 项 Flutter 测试通过。从该构建下载 Windows x64 安装器与便携包，覆盖安装 `0.11.0-pre.72`。首次自动退出时旧进程未完全结束，安装器中止并回滚；核实旧进程无窗口、无连接、内核已退出后结束残留进程，再次安装成功。安装后 328 个文件与便携包逐个比对 SHA-256 一致。主程序和同目录内核运行，窗口、开始菜单和卸载项显示华润赢。

- Windows 实际操作：仪表盘、配置和添加菜单、发现应用、设置、关于页、备份与恢复、常规设置可访问；子页可返回。深色与跟随系统、常规模式与翻墙优先可以切换，已恢复原偏好。版本信息显示华润赢 `0.11.0-pre.73`，手动检查更新返回当前已是最新版本。常规页底部保留模块署名，目录中的 FlClash 是独立应用条目。
- GitHub 构建产物：三份签名 APK 的摘要均与清单一致。核对通知图标路径、应用名、服务渠道、证书模块及长按快捷操作底色 `#0071E3`，三份电视横幅与源图逐像素一致。Windows 两种架构的安装器、主程序及本机安装后的主程序均包含与仓库图标一致的 16、24、32、48、64、128、256 像素七档图像。Windows x64、ARM64 的四种托盘 ICO 和 Linux amd64 的 16 张托盘 PNG 各自与仓库资源一致，内核摘要、嵌入版 PAC 路径及适配许可版本匹配。Linux 启动检查通过。Android 与 Windows ARM64 未在真机安装。
- Intel Mac 与 Apple Silicon：从同一次构建下载两份 DMG，只读解压核对应用的 `Info.plist`，名称和显示名均为华润赢，标识为 `win.huarun.huarunwin`，按需连接的 Wi-Fi 定位说明使用宿主名。镜像包含与仓库逐字节一致的 8 张单色和 16 张彩色菜单栏图片。未在 Mac 上运行。
- 发布进度：前五次 Apple Silicon 任务均因 GitHub 未分配托管机而在编译前取消，发布任务跳过。第六次获得托管机，构建和发布成功。公开 `pre` 切换到 `0.11.0-pre.73`，指向 `718c6fa`，13 个附件齐全。匿名下载公开校验清单和 Windows x64 安装器，核对清单中的全部 12 个文件与 GitHub 的 SHA-256 一致，11 份已下载构建产物也与公开摘要一致。公开安装器与此前实测的 Actions 安装器逐字节摘要相同。
- Windows 本地转发：使用安装目录中同一份内核和独立临时配置，只允许回环目标，关闭 TUN、DNS 与局域网访问。分别显式指定 HTTP 和 SOCKS5 代理访问本机 HTTP 服务，两次均收到预期请求路径且客户端收到逐字节匹配的随机回显。临时内核已退出，原客户端和内核仍在运行。该检查不覆盖外部节点、订阅、系统代理接管或真实 TUN 流量。
- 临时隔离验收：同一个托盘对象在嵌入后按四种状态读取安装目录的宿主 ICO，解除嵌入后恢复原始路径。通过回环 WebDAV 服务验证新位置上传和下载、旧位置只读导入，没有连接真实账户。未直接观察 Windows 通知区域图标，未接管系统网络、验证真实订阅或安装证书。

## 2026-12-29 代理品牌与共存

[方案与进度](proxy-brand.md) · [适配提交 5670df59](https://github.com/huarunwin/FlClash/commit/5670df5923e5c6d0c872bf530f6cce274633929a)。主仓 `tool/ci/check_flclash.py` 已核对适配提交、许可、内核版本、嵌入约束、宿主身份和 Android 系统入口。主仓与 Fork 的 Flutter 静态分析、Windows 原生插件 `cargo check --locked --offline` 通过。

本地构建使用 `0.11.0-local.73`，与已发布的 `0.11.0-pre.72` 分开记录。未运行测试套件，未覆盖安装、写入真实 WebDAV、修改系统代理或安装证书。

- Android：复用未改动的现有三种 ABI 内核库，在隔离工作区使用一次性签名打出 arm64-v8a、armeabi-v7a、x86_64 APK。成功分包及核对用时 416.64 秒，不含首次失败重试和内核编译。首次构建发现 Android Gradle 插件拒绝直接传入任务作为资源目录，改用 Variant API 后通过。已核对应用身份、版本、ABI、签名、应用和服务渠道名称、通知矢量图、电视横幅及证书模块资源。三个包内横幅均为 320 × 180，与源图像素相同。未安装到设备。
- Windows x64：生成安装器 EXE、便携 ZIP，用时 1078.83 秒，其中 Flutter 及原生编译 1030.1 秒，Inno Setup 41.125 秒。本轮重新编译 Concord，不与命中缓存的历史数据直接比较。主程序描述为「华润赢」。ZIP 中内核摘要与清单一致，原生插件包含嵌入版 PAC 路径，应用快照包含宿主托盘目录、新 WebDAV 目录和证书导出名；四个宿主托盘图标与源文件逐字节一致。未启动新版。
- Linux amd64：首轮 tar.gz 耗时 885.54 秒，同版本复跑 22.79 秒。两次均提示 `File modified during build. Build must be rerun.`，打包均成功；比较两个压缩包内 341 个普通文件，路径、权限与 SHA-256 一致。核对了 16 张托盘 PNG、桌面入口和对应图标、内核摘要、原生插件 PAC 路径。未在图形会话启动。本次未重新定位 Flutter 提示的原因。
- 语言：核对中、英、日、韩、法、西、俄每种新增 23 个资源键。新增文案中仅 Windows 拦截提示保留实际文件名 `FlClashCore.exe`。客户端来源风险提示在中、英文中使用宿主名，其余语言直接说明 TUN 地址的影响。未逐语言操作界面。
- 图标：Windows 四个 ICO 各含 16、20、24、32、40、48、64、128、256 像素九档。Linux 与 macOS 共用 16 张彩色 PNG，macOS 另含 8 张透明黑色模板，四档尺寸为 18、36、54、72 像素。已解析 Mac 的 Info.plist 和两套 entitlements，未在 Xcode 编译、签名或验收定位授权。

## 2026-12-29 本机分支扩展至九包

在 `ci/local-packaging` 分支保留下方六包批次，用相同版本 `0.11.0-local.3` 追加三个交叉编译包。Windows ARM64 属于现有发行目标，Linux ARM64 仅在本机试验。未改正式清单、Hub 或 Actions 矩阵。

| 目标 | 首次成功打包 | 同版本复跑 | 产物与验证 |
| --- | ---: | ---: | --- |
| Windows ARM64 | 182.19 秒 | 63.44 秒 | 安装器 EXE 和便携 ZIP。安装器身份、运行库依赖和内核摘要检查通过；ZIP 内 22 个原生 PE 均为 ARM64，另有固定摘要的托管工具，Dart 快照为 AArch64。两次 ZIP 中 323 个普通文件的路径和摘要一致。未在 Windows ARM64 上安装或运行 |
| Linux ARM64 | 582.99 秒 | 27.02 秒 | tar.gz 中 11 个 ELF 均为 AArch64，内核摘要匹配。两次解压后的 322 个普通文件路径、权限和摘要一致。用 QEMU 10.2.1 和 Xvfb 模拟启动，35 秒时窗口存在，日志确认 IPC 连接、握手和引擎状态调用，测试结束后无残留模拟器或虚拟显示进程 |

九包及 Android 签名清单通过 `verify_local.py --include-arm64`，已生成 SHA-256 和计时报告。五组成功打包命令用时合计 1151.25 秒，不代表实际等待时间。两项交叉编译都已预先编译部分依赖，Windows 预编译过原生内核，Linux 复用了相同输入生成的 ARM64 快照；准备工具链、预编译、失败重试和验包均另计。两项复跑在不同检出中部分并行，均命中缓存。两轮均出现下文的 Flutter 文件变动提示；比对范围为包内普通文件，未要求安装器或压缩容器逐字节一致。

Linux ARM64 在 PRoot 下遇到模拟器内部错误，直接用 QEMU 启动主程序能打开窗口，但 x64 系统不能直接执行 ARM64 子进程。最终用 [模拟启动脚本](../tool/ci/test_linux_arm64.sh) 在临时解压目录让 QEMU 同时运行原版主程序和原版内核。未做 ARM64 真机、系统代理或提权安装测试。macOS 两种架构仍需 Mac 和 Xcode，iOS 不在当前发行清单内。

## 2026-12-29 本机分支六包验收

在 `ci/local-packaging` 分支，Windows 和 WSL2 检出相同构建提交 `7561a4f`，复用已有缓存，改用 `0.11.0-local.3`。按 Android、Linux、Windows 顺序构建，成功打包步骤累计 386.07 秒，测试、搬运与复核时间另计。

| 目标 | 打包耗时 | 产物与检查 |
| --- | ---: | --- |
| Android ARM64、ARM32、x86_64 | 163.88 秒 | 内核缓存恢复共 1.13 秒，9 个库与首轮摘要匹配。三份 APK 用一次性证书签名，通过应用身份、版本、签名、ABI、对齐及签名清单检查，临时签名配置已清理 |
| Linux amd64 | 94.57 秒 | tar.gz 解压后在 Xvfb 中启动 20 秒，日志确认已连接内核 |
| Windows x64 | 127.62 秒 | Flutter 构建 89.5 秒，Inno Setup 30.97 秒。安装器与便携包通过脚本检查；从 ZIP 独立解压启动，20 秒后窗口标题为「华润赢」、窗口响应正常且同目录内核在运行，随后退出 |

本地集合校验通过：恰好六个包及一份签名清单，两个桌面包内核摘要匹配，已生成 SHA-256 与计时报告。Linux 再次提示 `File modified during build. Build must be rerun.`，相同构建号复跑耗时 21.65 秒，提示仍存在，两次解压的 322 个普通文件路径、权限和摘要一致。检查发现 `hooks_runner` 1.6.4 把 986 个没有结尾分隔符的目录依赖按文件检查，均标记为需要重新计算。没有改动依赖或屏蔽提示。

WSL2 中的 13 项 Android 内核缓存与签名打包测试、29 项 Flutter 测试通过。后者选取 Android 包推荐、Windows 下载和应用库管理、Linux 安装与下载页五个测试文件。另修复 Linux 启动检查退出后残留虚拟显示进程的问题：由虚拟显示会话内的脚本结束应用，使 `xvfb-run` 正常清理。用本轮汇总目录的 tar.gz 复验，启动 20 秒、内核连接及进程退出检查均通过。

本轮只做本机验证。未执行 Windows 安装器、安装 Android APK、注册 runner、推送或发布。

## 2026-12-29 本地复用缓存并变更构建号

沿用下文首轮的 Windows x64 与 WSL2 Linux x64 检出和工具链，将构建号改为 `0.11.0-local.2`，按 Android、Linux、Windows 顺序打包。保留已有编译目录，使用本地脚本默认并行度。三平台成功步骤共 462.87 秒，不含 SDK 准备、生成测试证书、提前填充内核归档和单独的启动检查。首轮有并发，复测有热缓存且负载不同，不能据此推算全新 runner 的耗时或各项改动独立贡献。

| 平台 | 首轮（秒） | 复用缓存、更换构建号（秒） | 复测范围 |
| --- | ---: | ---: | --- |
| Android 三架构 | 2131.40 | 203.06 | 三份内核归档恢复与校验 0.39、0.35、0.36 秒；一次编译、临时签名和校验三份 APK 201.96 秒。复制后 SHA-256 与签名清单一致 |
| Linux amd64 | 1425.38 | 107.79 | tar.gz 含 322 个普通文件，另通过 Xvfb 20 秒启动检查。仍打印一次 `File modified during build. Build must be rerun.`，命令返回成功 |
| Windows amd64 | 1851.95 | 152.02 | Flutter 构建 108.3 秒，Inno Setup 36.52 秒；安装器及便携包通过脚本检查，ZIP 的 324 个条目通过 CRC 检查 |

使用既有 Cargo 编译目录补建三份 Android 内核 ZIP 用时 146.13 秒。移走原输出后命中全部归档，9 个库与首轮的 SHA-256 相同。另按任务间传递方式在本地打 tar，核对摘要并在独立目录解压，9 个库均一致，追加字节后的 tar 摘要不匹配。通过 FlClash 固定版本检查、Python 语法检查以及 actionlint 1.7.12 工作流静态检查。未上机安装、运行 GitHub Actions 或验证远端缓存恢复、任务并行与正式签名耗时。

## 2026-12-29 Windows x64 与 WSL2 本地打包

在 Windows 11 x64 和同机 WSL2 Ubuntu 24.04 x64 的独立检出中，用 Flutter 3.50.3、固定子模块及本地计时脚本构建 `0.11.0-local.1`。三平台部分时段并行，使用已准备的工具链和依赖缓存；结果是这次运行的墙钟耗时，不是单任务基准。首次安装工具链、单独准备依赖和失败重试不计入成功步骤。

- Windows x64：1,851.95 秒，含内核与助手构建 25 分 33 秒、Inno Setup 压缩 69.49 秒。安装器与便携 ZIP 均通过打包脚本检查，另检查 ZIP 中的 324 个条目。首次等待 Rustup 补装其他目标时中止，改为仅使用已安装的固定版本，设置 `RUSTUP_AUTO_INSTALL=0`。未执行安装器。
- Linux x64：首次 1,425.38 秒，复用缓存重打包 28.64 秒。两轮均打印 `File modified during build. Build must be rerun.`，命令均返回成功。两次 tar.gz 解压后的 322 个普通文件路径、权限和 SHA-256 一致。第二份通过 Xvfb 解压启动检查，进程保持 20 秒且日志显示内核已连接。
- Android：ARM64、ARM32、x86_64 依次编译内核与 JNI，分别为 867.21、440.52、366.28 秒，首项含共享构建工具。三份 APK 一次性编译、临时证书签名及校验 457.39 秒，合计 2,131.40 秒。Gradle 单独解析依赖耗时 13 分 39 秒，与内核构建重叠，未计入合计。初次环境缺少插件使用的 SDK 35、36 和 Build Tools 36，另需让 SDK 正确识别 Platform 37.0。补齐后，三份 APK 通过应用 ID、版本、证书、ABI、原生库与对齐校验，复制回 Windows 后 SHA-256 与签名清单一致。未使用发布密钥，未安装到设备。

以上仅验证本机分平台打包，未注册 runner、触发 GitHub Actions 或发布 Release。未构建 Windows ARM64、Linux ARM64 或 Apple 平台包。

## 2026-12-29 Android 构建缓存与单任务打包

在本机独立检出目录用固定子模块和工具链验证。首次未使用内核成品缓存，三架构源码编译耗时 36 分 18 秒。移走原生编译目录和全部输出后，重新运行同一命令，恢复与校验耗时 2.26 秒。三个 ABI 共 9 个库逐字节匹配本次编译和 [#67](https://github.com/huarunwin/huarunwin/actions/runs/52302404834) 留存的产物。修改缓存副本内 arm64 JNI 的一个字节并重新打 ZIP 后，脚本拒绝恢复，未写入输出。Go 安装脚本在禁止下载时能复用正确归档并拒绝损坏的归档。

用恢复出的库构建 Debug APK 和 instrumentation APK 共耗时 7 分 30 秒。一次性测试证书签名、分架构打包和发布脚本的 APK 校验共耗时 8 分 36 秒，三份 APK 的签名记录及摘要均匹配。单独打包的代理源码归档通过内部清单的 666 项摘要校验。以上计时只覆盖列出的步骤，已有依赖缓存，未使用仓库签名密钥，未在设备上安装或执行 instrumentation 测试。

已通过 `python3 tool/ci/check_flclash.py`、构建脚本单元测试（55 项）、`fvm flutter pub get --enforce-lockfile`、`fvm flutter analyze --no-pub`、actionlint 1.7.12、Go 安装脚本的 `bash -n` 和 `git diff --check`。

## 2026-12-28 Android 自托管 runner 配置

已通过 GitHub API 确认全部外部贡献者的 fork PR 工作流需要审批，`dev` 和版本标签规则已启用，只有一台在线 Intel Mac 匹配专用标签，`ANDROID_RUNNER` 为 `self-hosted`。已核对服务加载的启动脚本与仓库副本一致，构建目录与个人工作区分开。常驻服务仍使用本机账户，文件访问限制无法提供虚拟机级别的隔离。

工作流通过 actionlint 1.7.12 和 YAML 解析，启动脚本通过 `bash -n`，差异通过 `git diff --check`。本次配置检查未执行编译、签名或发布，未验证真实任务在启动钩子中的环境变量，也未验证断电后的清理。

## 2026-12-28 FlClash 嵌入边界修复与门禁

Fork `huarunwin` 分支已推送[适配提交 36440ce9](https://github.com/huarunwin/FlClash/commit/36440ce9a3b6f8fd33fc7cfce899b3ff70be7095)（上游基准 `3bd22c49`、Concord `75f4014f`、Prism UI `c661c804` 均未变化），主仓已同步子模块指针、离线许可、适配规范与 `AGENTS.md` 嵌入红线。

- 静态检查与门禁：`python3 tool/ci/check_flclash.py`、`python3 -m unittest discover -s tool/ci -p "test_*.py"`（51 项）、`git diff --check`、Fork 的 `bash tool/check_changed.sh`（生成文件、格式、注释密度与静态分析 4 项）以及主仓 `fvm flutter analyze` 均通过。
- 单元测试（因本机 Go 版本与 Concord 要求不同，测试期间临时禁用 `setup.build_assets` 并在结束后还原 `pubspec.yaml` 与 `pubspec.lock`）：主仓 `test/embedded_proxy_test.dart` 与 `test/android_navigation_test.dart` 共 28 项全部通过（含新增的合并设置页 `MediaQuery.textScaler` 隔离测试）；Fork 的 `test/core/desktop/lifecycle_test.dart`、`test/core/service_test.dart`、`test/core/lib_test.dart`、`test/common/tray_lifecycle_test.dart`、`test/providers/system_action_test.dart`、`test/providers/store_action_test.dart`、`test/views/general_config_test.dart`、`test/views/tools_test.dart`、`test/manager/window_manager_test.dart`、`test/lint/agent_doc_names_test.dart` 及 `test/embedded_test.dart` 新增的 3 项用例（`AppPath` 延迟重绑、隐藏更新下载测试/窗口模糊/静默启动、`handleModuleExit` 不关闭宿主窗口或调用 `forceExit`）全部通过。`test/embedded_test.dart` 原有的 `dashboard shortcuts follow the embedded navigation mode` 仍因 `initProvider == false` 时的卡片加载动画在 `pumpAndSettle` 超时，未在本次修改。
- 本次未在真机或 Windows/Linux/macOS 实机构建并验证真实网络接管、托盘清理或自更新流程，具体发布构建交由 GitHub Actions。

## 2026-12-27 FlClash 维护与 Android JNI

主仓原来的 9 个 JNI 文件共 663 行，与固定 Fork `5c53ed57` 的 `android/core/jni` 逐字节一致，已移除主仓副本。上游基准、适配提交、Concord 和 Prism UI 指针均未变化。固定版本与离线许可检查、Python 语法检查和差异空白检查通过。用上游 v0.9.7 标签提交 `d488ab61` 与现行基准反向比较生成报告，双方适配重叠路径为零，JNI 和依赖指针无变化。候选与基准不同按预期返回非零，未合入代码。浅克隆中的提交列表可能不完整。

使用 `tool/build_proxy_android.py` 分别构建 arm64-v8a、armeabi-v7a、x86_64，均从 Fork 编译 JNI，内核清单和三个架构的动态库 16 KiB 对齐检查通过。Cargo 1.100 同时查询多个目标的元数据时崩溃，改为逐目标查询并按包标识去重后，`tool/package_proxy_sources.py` 完成归档。共收录 607 个 Cargo 和 54 个 Go 依赖源码包，核对了 `SHA256SUMS` 的全部 666 项及 FlClash 内嵌归档中 9 个 JNI 文件的内容。

本次未运行自动化测试，未组装或安装 APK，未从无 Git 元数据的源码 ZIP 进行完整构建，也未发布。macOS 调试会话热更新成功，未改动 Dart 界面或代理业务。

## 2026-12-27 宽屏发现与应用类型筛选

macOS 调试版热更新成功。翻墙优先模式下，侧栏“发现”只有一个入口。已确认“应用”位于“平台”左侧，菜单含全部及五种类型。选择服务端后隐藏客户端条件，切到流量统计再返回仍显示服务端，选回全部后恢复五项筛选。已更新导航、窗口宽度切换及平台偏好相关用例，`fvm dart analyze lib test` 通过。按项目约定未运行自动化测试。

## 2026-12-27 桌面 FlClash 接入与宽屏分组

主仓 `main` 本地工作区使用[适配提交 5c53ed57](https://github.com/huarunwin/FlClash/commit/5c53ed57901c28a70c1c3a1b16e58ee100087806)，已核对远端适配分支、主仓子模块指针及离线许可。主仓 `fvm dart analyze lib test/android_navigation_test.dart`、Fork 主包及 setup_hooks 静态分析通过。Helper 在 macOS 使用 Rust 1.100.0 和嵌入身份通过 `cargo check --locked`。本机默认的旧 Rust 不符合最低版本，嵌入构建已为 Helper 单独指定版本。

在 macOS arm64 使用 `fvm flutter run -d macos --debug --dart-define=DEVELOPER=true` 构建并运行。已确认应用内的 FlClashCore 和 tsnet 库、签名完整性及内核通信，查看常规模式和翻墙优先的侧栏分组、仪表盘、设置及流量统计。切换模式时设置页保留，窗口调整后的代码热更新成功。开发者构建限制系统接管；未导入真实订阅、接管系统网络或验证 TUN、登录项、快捷键、托盘退出、更新安装和异常恢复。

按项目约定未运行自动化测试。本轮未在 Windows、Linux、Intel Mac 和 Android 上构建运行，未制作发行包。Windows 回环豁免工具保留固定上游版本，正式发布前仍需核实再分发许可。

## 2026-12-27 固定双导航所需的 FlClash 适配提交

Fork 的 [桌面构建钩子](https://github.com/huarunwin/FlClash/commit/7565db5) 和 [嵌入导航接口](https://github.com/huarunwin/FlClash/commit/0e55bcd24ecb4d084a5810789e67f5450cc9a30b) 已推送到 `huarunwin` 分支。上游、Concord 和 Prism UI 基准未变。主仓同步子模块指针、离线许可和适配清单后，`python3 tool/ci/check_flclash.py` 通过。此前记录中的未提交状态仅适用于当时的工作区。

主仓和 Fork 主包静态分析通过，构建钩子包静态分析通过。原生插件单独分析仍有一条已有的订阅未取消提示。格式、差异空白及 Fork 注释比例检查通过。此次提交前未运行自动化测试，也未重新构建各平台安装包。

## 2026-12-27 翻墙优先的发现页共用页头

将标题、应用库和分段控件移到同一个滚动页头。补充了页头部分滚出后切换目录的用例，检查页头位置、滑块状态及参与滚动的列表数量。按项目约定未执行自动化测试。主仓静态分析、格式及差异空白检查通过。

调试会话未连上，重新构建 Android ARM64 独立调试包。核对目录相关源码、包名和签名，确认调试版无活动服务后保留数据覆盖安装。手机上的 APK 摘要与构建一致，应用进程已启动。安装后手机处于息屏状态，未实际核对页头切换、滚动位置恢复或下拉刷新。

## 2026-12-27 翻墙优先的发现目录切换

无侧栏时，发现页采用 FlClash 请求页同款 Prism UI 分段控件。已补充用例，检查三个目录切换时保留同一个控件状态。按项目约定未运行自动化测试。主仓静态分析、格式和差异空白检查通过。

Android 真机热重载未载入改动，热重启后已在浅色模式核对发现页的三项等宽、选中样式及与搜索框的对齐。此次仅更新运行中的调试会话，未重新安装 APK。未实测拖动、跨目录状态恢复、深色及中等宽度布局。

## 2026-12-27 翻墙优先的仪表盘操作

对照 FlClash 上游 `3bd22c49` 的仪表盘源码。翻墙优先使用原生编辑按钮，常规模式保留管理配置、工具、编辑。Fork 静态分析、格式、注释密度和差异空白检查通过。已调整两种模式的回归用例，按项目约定本轮未运行自动化测试。主仓 `python3 tool/ci/check_flclash.py` 仍因 Fork 有未提交改动未通过。

热更新未能连接。Android ARM64 独立调试包构建成功，已核对包名、签名、仪表盘源码和许可资源。确认调试版无活动服务后保留数据更新，设备 APK 摘要一致。调试进程已启动，手机处于息屏状态，未目视核对按钮及编辑操作。


## 2026-12-27 Android 导航模式卡片

设置顶部的外观分组直接并排展示常规模式与翻墙优先。两种模式共用主题卡片样式和设置列表的滚动位置，点击模式不再恢复页签，普通冷启动仍读取对应模式的手动选择。已调整相关用例，按项目约定本轮未运行自动化测试。

Dart 静态分析、格式及差异空白检查通过。热更新未连上原调试会话，改用 Android ARM64 独立调试包。已核对包名、签名、主要改动源码与隐私资源，确认调试版无活动服务后保留数据覆盖安装并启动，设备上的 APK 摘要与构建一致。在手机前台确认翻墙优先的设置页将外观放在代理工具之前。未实际切换两种模式或核对 VPN 连接保持。


## 2026-12-27 Android 常规模式与翻墙优先

本地接入[双导航模式](proxy-dashboard.md#导航)。主仓与 Fork 的 Dart 静态分析、格式与差异空白检查通过。Fork 的 `bash tool/check_changed.sh` 对本次文件的生成文件、格式、注释密度和静态分析四项检查通过。主仓 `python3 tool/ci/check_flclash.py` 报告子模块有未提交改动，开始工作时即存在，本次嵌入改动也尚未提交，固定提交和许可链接未推进。

本次误启动自动化测试。主仓原有导航用例 18 项通过，运行时尚未接入宿主双导航。新增导航用例因原生构建锁冲突未执行，Fork 的自动化测试已中止。这些结果不能证明新模式的交互行为。

未能在原会话完成热更新。Android ARM64 独立调试包构建成功，核对包名、版本、签名与包内主要改动源码。确认该调试版无运行中的服务后，保留数据覆盖安装并启动，设备上的 APK 摘要与构建产物一致。后续调试连接中断，息屏期间 Dart VM 源码核对超时。未实测模式切换、抓包入口、订阅导入、通知、跨宽度或已连接 VPN 的持续性。

## 2026-12-27 Android 网页登录自动填充

核对固定版本的 Flutter、WebView 插件和 Android 的表单自动填充机制。沿用系统的填充和保存流程，补充 HTTPS 登录表单的字段语义。新增 Android 成功加载、HTTP、加载失败及 macOS 平台隔离的用例。按项目约定未运行测试。Dart 静态分析、格式、脚本语法和差异空白检查通过。

已启用 Google 自动填充的真机调试会话完成热更新，通过 Dart VM 核对 `web_page.dart` 与 `web_form_autofill.dart` 的运行源码。ARM64 独立调试包构建成功，核对签名、应用身份、两份源码及隐私资源。未使用真实账号登录，未验证密码建议、填充、保存或更新提示。

## 2026-12-27 Android 网页关闭按钮

购买、访问网站和反馈页根据 WebView 的实际回退能力，在返回按钮右侧显示关闭入口。补充首层隐藏、逐页回退、页内锚点变化及直接关闭的回归用例。相关 Dart 文件静态分析、格式和差异空白检查通过。按项目约定未执行测试。

热更新报告重载 0 个库。确认独立调试版无前台服务后，保留数据覆盖安装 ARM64 Debug 包并启动。核对调试签名与安装包摘要，通过 Dart VM 确认运行中的 `web_page.dart` 和 `page_components.dart` 与工作区一致。未在真机点按验证多层网页跳转和关闭。

## 2026-12-27 Android 内置网页打开应用链接

更新前确认 Telegram 网页的「START BOT」使用 `tg:resolve`，Android 能为同形式的可浏览链接匹配 Telegram。购买、访问网站和反馈共用网页组件现将应用链接交给 Android，保留目标参数。补充普通网页、自定义协议、Android Intent 链接及无法打开时保留网页的回归用例。相关 Dart 静态分析、格式及差异空白检查通过，按项目约定未运行测试。

ARM64 独立调试包构建成功，核对应用身份、签名、版本、原生通道、网页组件源码及隐私说明。经确认后保留数据覆盖安装，安装包摘要一致，调试版已在前台显示「翻墙」页，原 VPN 连接已断开。未启动机器人、执行支付或导入订阅，未实测更新后网页唤起外部应用的完整流程。

## 2026-12-27 机场名称、目录报价与多周期套餐

使用客户端解析器读取当日官网和 GitHub Pages 的机场目录静态 HTML。两边各 7 页、409 条，逐条对照名称、付款数值或空值及原始购买地址。每个来源有 8 条用首字母代替图标、4 条显示下架提示、4 条价格暂不可比。无可比价格的记录仍保留网页明示的付款周期。金额为 99、周期为 `1 year` 的记录单独提取金额，筛选和排序值为 99。

抽查官网 10 个机场详情。赔钱机场的 6 款套餐读到 11 条报价，另核对单周期、同周期多价、原币与参考价、按量、零金额及待核验的报价。未逐页检查全部机场详情或访问购买目标。

补充名称、图标、价格、提示和周期筛选的回归用例。相关 Dart 文件静态分析、格式及差异空白检查通过。macOS Release 与 Android ARM64 独立调试包构建成功，已核对调试包身份、签名及本次源码。按项目约定未运行自动化测试。未替换已安装的 Mac 应用。手机调试会话未连接，VPN 仍在使用，未覆盖安装或验证真机界面。

## 2026-12-27 Android 仪表盘初始顺序与 FlClash 许可入口

[适配提交 22fa7783](https://github.com/huarunwin/FlClash/commit/22fa7783d7d1e97f260b8c343b4584d4998cdcfa) 调整新建配置的卡片顺序，移除嵌入版工具中的关于入口和空分组，将开发者模式的五次点按操作移至「常规」底部的版本号。宿主软件许可中的 FlClash 详情增加原项目和适配分支链接，离线声明补充图标设计署名。上游、Concord 与 Prism UI 基准未变。

Fork 执行代码生成，`bash tool/check_changed.sh` 的生成文件、格式、注释密度和静态分析四项检查通过。主仓对许可页、入口和代理接入文件的静态分析、`python3 tool/ci/check_flclash.py` 和差异空白检查通过。补充新旧布局、工具入口和五次点按的回归用例。按项目约定未运行自动化测试。

Flutter 未连上热更新会话。Android ARM64 Debug 包构建成功，核对独立调试包的应用身份、签名、修改后的 Dart 源码与许可资源，确认该包没有运行中的服务后保留数据覆盖安装。安装后 APK 摘要与构建产物一致，正式版安装路径未变。系统接受打开代理的请求，调试进程在运行。手机处于息屏状态，未目视核对界面、点按或外链跳转，未清除配置验证首次布局。

## 2026-12-27 Android 记住上次手动选择的页签

Android 启动时按本机偏好恢复一级页签。补充底栏与侧栏切换、应用库不参与记忆、代理不可用时回退和通知优先的回归用例。按项目约定未运行自动化测试。对 `lib/ui/home.dart`、`lib/integrations/flclash/proxy_tab.dart` 和 `test/android_navigation_test.dart` 的静态分析及 `python3 tool/ci/check_flclash.py` 通过。

调试会话未能连接。确认独立调试版无运行中的前台服务后，核对 Android ARM64 Debug 包的身份、签名和资源，保留数据覆盖更新。安装后 APK 摘要与构建产物一致，正式版未变。本次包含上次移除猫咪连接提示的修改。启动后收到打开代理的请求，显示「翻墙」页签，未写入手动选择记录。未逐项验证手动切换后重启恢复或 VPN 连接。

## 2026-12-27 Android 移除导航连接提示

按用户要求移除底栏和侧栏猫咪图标的连接绿点、连接状态语义及宿主监听。仪表盘和系统通知保持原有行为。下方导航入口的绿点验证仅适用于此前版本。

本轮对 `lib/ui/home.dart`、`lib/integrations/flclash/proxy_tab.dart` 及 `test/android_navigation_test.dart` 的静态分析通过，`python3 tool/ci/check_flclash.py` 通过。按项目约定未运行测试。尝试连接调试会话未成功，未覆盖安装或中断正在运行的 VPN。

## 2026-12-27 Android「翻墙」导航入口

宿主底栏和侧栏将「代理」改为「翻墙」，共用按 24 单位画布绘制的猫咪图标。沿用原有连接状态和模块内部术语，未改动 FlClash。

- `fvm flutter test --no-pub test/android_navigation_test.dart test/embedded_proxy_test.dart test/narrow_layout_test.dart test/site_navigation_test.dart` 全部 33 项通过。覆盖导航顺序、28 dp 底栏图标、22 dp 侧栏图标、折叠提示、连接状态语义、绿点位置与断开隐藏、切换宽度及页面状态保留。
- `fvm flutter analyze --no-pub` 和 `python3 tool/ci/check_flclash.py` 通过。连接状态由测试模拟，本轮未在真机连接 VPN 或核对显示效果。

## 2026-12-27 Android 代理导航与弹层

FlClash 适配分支已推送 [03456a99](https://github.com/huarunwin/FlClash/commit/03456a99b5358d0a6ea6aadf23623c433ad6d295)，主仓工作区已更新子模块指针。上游基准仍为 `3bd22c49`，Concord 与 Prism UI 未变。验收条件见 [Android 导航与弹层规则](flclash-adaptation.md#android-导航与弹层规则)。

- 主仓 `python3 tool/ci/check_flclash.py` 和 `fvm flutter analyze --no-pub` 通过。Fork 的 `bash tool/check_changed.sh` 通过生成文件、格式、注释密度与静态分析检查。已补充导航、提示和扫码回归用例，本轮未运行 Flutter 测试。Fork 检查脚本因缺少可复用的 Concord 和原生库构建产物跳过测试。
- 原调试会话未能重新连接，改为构建 Android ARM64 Debug 包。核对独立调试包的应用 ID、版本码、签名与适配许可记录后，保留数据更新并启动代理入口，未覆盖正式版。设备安装包的 SHA-256 与本次构建一致。通过 Dart VM 核对运行中的宿主 `home.dart`、`proxy_tab.dart` 和 Fork 的 `embedding.dart`、`scan.dart`，源码均与工作区一致。启动日志未见 Flutter 异常。
- 本轮未逐项操作真机界面。弹层遮罩与手势返回、键盘与滚动、横竖屏与侧栏切换、扫码相机停用及恢复、延后提示和系统栏外观仍待交互验证。未启用 VPN。

## 2026-12-27 Android 代理主题与重开

本轮推送 FlClash 适配分支 `df70b885`，主仓同步子模块指针。上游与 Fork 的 `main` 均为 `3bd22c49`，Concord 与 Prism UI 指针未变化。未引入新上游功能。具体差异见[适配规范](flclash-adaptation.md)。

- Android 15 临时模拟器验证代理默认跟随华润赢主题色和明暗，切到自定义深色、恢复跟随、再次关闭后保留自定义深色。切换宿主深色后代理同步。重新选择自定义紫色和深色，跟随开关往返切换后恢复自定义配色，冷启动后仍保留。通用设置显示隐藏整个应用的提示。打开和关闭「从最近任务隐藏」，系统最近任务中的华润赢卡片相应消失和恢复。关于页显示模块版本 0.9.7。
- 在模拟器中损坏模块配置，启动后从错误页确认重置，再次打开代理回到仪表盘，宿主进程与深色设置保留。另在最终 Debug 包中通过开发者模式清除代理数据，确认提示说明影响范围，点「重新打开代理」后回到仪表盘，进程未变，日志未见清理失败或未捕获异常。
- 主仓静态分析、595 项 Flutter 测试、49 项 CI 脚本测试和工作流语法检查通过。Fork 的格式、生成文件、注释密度和分析检查通过。临时副本载入本地编译的 Rust 插件后，扩大回归有一项导入用例遇到系统时钟回拨，整组重跑 1809 项通过，另有 9 项因缺少 Concord 程序跳过。用固定源码离线构建 Concord 后，补跑包含这 9 项的配置和覆盖规则测试，364 项全部通过。两组用例有重叠。
- 构建 ARM64 Debug 和 instrumentation APK。Android 服务模块 41 项单元测试通过，包括文件选择器在独立版与嵌入版的保护范围。检查 Debug 包的架构、代理库、VPN 服务、根证书、离线文档和模块版本文件。重新生成代理依赖源码包并核对 575 项摘要，抽查归档内适配源码与子模块一致。
- 固定版本检查通过。候选版本检查接受同一基准，使用适配提交模拟不同候选时输出差异并返回非零。人工审核与用户决定仍按[上游新功能确认流程](flclash-adaptation.md#上游新功能确认流程)执行。
- 本轮未操作真机、启用 VPN、运行 instrumentation 用例、重打各平台 Release 或触发发布。下节发布前结果仅适用于当时的提交。尚未完成的原版同条件对照见[分项进度](proxy-dashboard.md#分项进度与剩余差异)。

## 2026-12-27 Android 代理发布前核验

本轮使用 FlClash 适配分支 `9832d06a`，上游基准、Concord 和 Prism UI 提交未变。下节真机结果对应之前的独立测试包。本轮 Android 操作均在临时模拟器内完成，未覆盖真机上的应用。

- 对照上游构建流程，补齐源码占位文件缺少的 121 张公共根证书。临时 HTTPS 服务使用测试根签发的证书，模块订阅请求和 WebDAV OPTIONS 成功，宿主普通客户端在测试前后均拒绝该证书。测试根与私钥不随应用分发。
- 用损坏的代理设置验证错误提示、取消和确认重置。取消后原数据保留，确认后仅移除代理设置，宿主测试键保留。未模拟整个共享偏好文件不可读或磁盘写入失败。
- 主仓和 Fork 静态分析、工作流语法检查及 45 项发布脚本测试通过。主仓 Flutter 首轮有一项报告缺少 `ink_sparkle.frag`，单独复测及全量重跑通过，共 595 项。Fork 在临时副本执行 HTTP、资源、启动和备份等相关回归，202 项通过。补齐原生库、Concord 测试程序及子模块索引后，追加的初始化、配置、仪表盘和规范等 549 项测试通过。
- Android 15 模拟器上用独立 Debug 包导入临时直连订阅。将测试数据的刷新间隔设为一分钟、上次更新时间设为已过期，未改动应用定时器。启动时成功刷新，运行本机代理并退到系统桌面后，同一进程在约 20 分钟时再次请求订阅，服务返回 200。未测试厂商省电限制、多日驻留或进程被系统终止后的行为。
- 三个 Android 架构的代理原生库均构建成功。对应源码包内 575 项 SHA-256 校验通过，另比对适配源码、证书包、离线许可和构建说明。
- 使用本机发布签名构建三份 `0.11.0` 分架构 APK。构建号 57 仅用于本地升级验证，仓库版本不变。对照 `0.10.0` 发布清单，三个架构的证书一致，版本码均递增。核对 APK 身份、架构、根证书、离线文档、VPN 服务权限、ZIP 和 ELF 对齐。初次校验发现 ARMv7 的 `libbarhopper_v3.so` 和 `libnative.so` 为 4 KiB，按[分架构检查规则](releasing.md)修正校验和测试后，三份原包均通过。
- Android 15 ARM64 模拟器从已发布的 `0.10.0` 覆盖安装，应用首次安装时间保持不变。通过代理入口冷启动，导入临时订阅并启用开机恢复。关闭 VPN 时，重启前后通过本机代理向临时 HTTP 服务发送请求均得到 200。重启后先确认服务与请求，再打开应用核对运行状态。
- 同一模拟器切换到 VPN 模式并授权，重启后由开机广播拉起 VPN 服务，系统显示 VPN 已连接。在系统设置中选择「忘记 VPN」，授权撤销且服务停止。再次重启确认接收器收到广播，系统拒绝未授权的 VPN，未启动 VPN 或本机代理服务，打开仪表盘显示未运行。未在用户手机上重启或撤销授权。
- 重新构建常规应用 ID 的 ARM64 Debug 和 Android instrumentation APK，核对 Debug 包版本、架构、服务、资源和离线文档。未在此轮重新运行 instrumentation 用例。
- macOS 两种架构均在 Apple Silicon 上构建 Release，核对主程序与助手架构、离线文档、ad-hoc 签名和 DMG 校验和。安装包检查、管理员助手非提权检查和临时应用的自更新测试通过。未在 Intel 设备上启动，未做 Developer ID 签名或公证。
- 未执行 Windows 和 Linux 原生打包、安装或运行检查。未触发发布工作流，未修改 Hub、更新日志或发布指针。

## 2026-12-27 Android 独立测试包真机验证

使用独立应用 ID 安装 ARM64 Debug 包，未覆盖手机原有应用。Fork 的 `huarunwin` 分支已推送至 `183bb972`，主仓子模块指针同步更新，Fork 的 `main`、Concord 和 Prism UI 未改动。以下为本轮真机实测范围，后续按[分项进度与剩余差异](proxy-dashboard.md#分项进度与剩余差异)继续对照。

- 全新模块首次进入仪表盘时不显示免责声明或复述弹窗，工具中无声明入口，同意版本仍为零。修复手机竖屏下工具按钮被折叠的问题，复测右上角配置、工具、编辑入口及返回。覆盖安装并重启进程后，订阅和设置保留。
- 通过安装配置链接导入远程订阅并手动刷新。该样本解析为 17 个节点、3 个代理组、16 条规则，11 份外部规则文件落盘。验证节点搜索、批量测速返回延迟、选择节点、切换规则／全局／直连模式、增删 DNS 覆盖及切换主题。未逐一验证所有节点和规则的流量路径。
- 短暂启动设备 VPN，核对系统服务、VPN 网络、非零流量和停止状态。独立版占用默认端口时，仅调整测试包的混合端口。通过本机代理在规则和全局模式下分别取得 CONNECT 200 和 HTTPS 204。切换宿主页签后服务仍在，快捷停止后服务退出。
- 查看日、周、月用量、请求、资源、访问控制、Tailscale 和 MITM 设置。验证日志捕获开关，取消证书生成。未登录组网账号、安装证书或启用 HTTPS 解密。
- 用系统文件选择器导出本地 ZIP，校验归档后仅恢复配置成功。使用临时 WebDAV 服务验证连接、创建目录、上传和下载，分别完成仅恢复配置及完整恢复。空目录读取时服务返回 404，页面显示错误。结束后删除临时账号和备份，关闭日志捕获和测试包代理服务。
- 主仓与 Fork 静态分析通过。宿主导航与存储相关测试 17 项、Android 真机存储与 JNI 测试 2 项、Fork Android JVM 测试 550 项通过。Fork 的 Flutter 回归测试在临时副本使用本地构建的 Concord 和原生库，最终并发度为 2 时 1,944 项全部通过。此前并发度为 4 时，`setup_action_test.dart` 的 SSID 暂停与 VPN 重启用例曾失败一次，单独重跑三次及整文件复测均通过，原因未确定。
- 恢复常规应用 ID 并重新构建 Debug 和 instrumentation APK，核对常规包身份、原生库、服务、资源、离线许可、隐私说明和备份排除规则。对应源码包 574 项 SHA-256 校验通过。未将常规包安装到手机，未发布。

本轮没有在相同条件下逐项对照独立版。纯 provider 配置、脚本、长期后台更新、开机恢复、权限撤销、第三方 WebDAV 兼容及失败回滚等仍需专项验证。

## 2026-12-27 Android 独立 FlClash 模块

本节对应[独立初始化与数据范围](proxy-dashboard.md#独立初始化与数据范围)。下方记录中的宿主迁移、补迁、WebDAV 账号密钥库桥接和额外每日总量开关仅适用于当时的试验实现。当前模块使用独立存储，旧数据留在原处。宿主旧代理和依赖它的调试预览已移除。

- 已核对远端适配分支与主仓子模块指针均为 `fc9d7c2a`，Fork 的 `main` 保持在 `3bd22c49`。对照该基准，数据库、配置模型、providers、配置及统计页面、备份恢复页面、WebDAV 传输、仪表盘网格、Android 内核源码与统计缓存实现一致。Concord `75f4014f`、Prism UI `c661c804` 未变更。
- 在临时副本完成代码生成，核对产物后沿用上游对应版本的生成文件。主仓与 Fork 静态分析、格式与差异检查通过，发布工作流通过 actionlint。原样恢复的上游网格文件单独按 10% 注释比例上限检查，其余文件使用仓库默认值。
- ARM64 Debug APK 和 Android instrumentation APK 编译通过。对实际安装包执行 `verify_payload`，核对 VPN 服务、五份必需的原生库、离线文档、备份排除规则和资源。12 份原生库的 ELF LOAD 段对齐均至少为 16 KiB。检查 DEX 与 Dart 调试产物，确认新存储名称存在，未检出旧宿主代理包和迁移入口标识。
- 生成对应源码包，核对 574 项 SHA-256，包含 516 份 Cargo 和 54 份 Go 模块源码。抽查存储隔离、备份、统计、工具、Android 服务及声明文件，确认归档中不含旧迁移文件和过渡共享包。

已补充偏好隔离与清理、Android 存储位置及 JNI 加载用例。按项目约定未运行测试。检查时无在线 Android 设备或 Flutter 调试会话，未安装或热更新。首次使用、旧数据隔离、VPN、订阅更新、WebDAV 往返和工具交互仍需真机对照。未构建正式包或发布主项目。

## 2026-12-27 WebDAV 恢复上游行为

已核对组织 Fork 的 `huarunwin` 与子模块指针为 `8822c7ce`。对照上游 `3bd22c49`，备份恢复页、WebDAV 传输文件、连接检查与上传下载方法、归档生成方法和账号序列化代码一致。嵌入模式保留独立 HTTP 客户端、本机密钥库保护和旧文件导入。恢复缺少每日总量选项的备份时沿用本机该选项。远端 404 不再触发旧目录请求。备份凭据的影响见[客户端隐私](privacy.md#android-代理)。

宿主、Fork 主包及共享插件静态分析通过。Fork 格式、注释比例、提交信息及变更空白检查通过。ARM64 Debug 与 instrumentation APK 编译通过，实际安装包的 `verify_payload` 检查通过，重新生成的配套源码包 574 项 SHA-256 校验通过。按项目约定未运行测试。检查时没有在线 Android 设备或 Flutter 调试会话，未热更新或连接 WebDAV 服务器，重定向及备份往返仍待实测。

## 2026-12-27 Android 旧代理数据迁移与补迁

此记录对应已取消的宿主数据合并方案，现行规范见[独立初始化与数据范围](proxy-dashboard.md#独立初始化与数据范围)。已核对组织 Fork 远端 `huarunwin` 与主仓子模块指针均为 `ade176e4`，远端 `main` 仍为 `3bd22c49`，Concord `75f4014f` 和 Prism UI `c661c804` 未变更。

- 使用 FVM 生成本地化和模型代码。宿主、Fork 主包与 `flclash_embed` 的静态分析均无问题。Fork 的格式、注释比例、提交消息和暂存变更空白检查通过。宿主的工作流 actionlint 与变更空白检查通过。
- Gradle 编译 ARM64 Debug APK 和 Android instrumentation APK 通过。对实际包运行 `verify_payload`，核对服务与权限、五个必需原生库、离线文档和许可。旧 VPN 服务未注册。核对了备份规则、地理数据、字体、服务声明和着色器，包内 12 个原生库的 ELF LOAD 段均至少按 16 KiB 对齐。
- 重新生成配套源码包，校验 574 项 SHA-256，含 516 份 Cargo 和 54 份 Go 源码。比对归档内的迁移入口、流量合并、备份读取、Android 统计缓存、服务适配、工具、原生锁文件以及许可索引和构建文档。

按项目约定未运行测试。检查时无在线 Android 设备及 Flutter 运行或附加会话。未安装、热更新或操作实际用户数据，未连接 VPN、WebDAV 或订阅服务。旧库首次升级与补迁、中断恢复、账号解密、系统信任、组网身份、按日统计和真机功能对照仍需实测。未构建正式发行包或发布主项目。

## 2026-12-27 Android 代理切换到 FlClash 运行环境

对应[当前实现与剩余差异](proxy-dashboard.md#分项进度与剩余差异)。从组织 Fork 递归检出 `huarunwin`，核对适配提交 `cbb1d4b7`、上游基准 `3bd22c49`、Concord `75f4014f` 和 Prism UI `c661c804`。主项目 gitlink 指向同一适配提交。

- 宿主 `fvm flutter pub get --enforce-lockfile`、`fvm flutter analyze --no-pub`、工作流 actionlint 及变更空白检查通过。Fork 主包和 setup 插件静态分析无问题。native 插件单独分析在未修改的 `lib/window.dart:253` 有一条 `cancel_subscriptions` 提示。Fork 提交前检查了格式、注释比例与提交信息。
- ARM64 Debug APK 和 Android instrumentation 编译通过。用实际 APK 和 aapt 输出执行 `verify_payload`，核对唯一 VPN 服务及绑定权限、非导出设置、五个必需原生库、架构与四份离线文档。旧 VPN 服务未注册。核对了本机代理服务、快捷开关、开机接收器、备份规则、地理数据、字体、服务图标声明和着色器。包内 12 个原生库的 ELF LOAD 段对齐均至少为 16 KiB。
- 本地生成配套代理源码包，校验 574 项 SHA-256，含 516 份 Cargo 和 54 份 Go 模块源码。抽查 Fork 归档中的嵌入入口、工具页、Android 服务适配、原生锁文件，并比对构建文档和许可索引。

按项目约定未运行测试。检查时有 Android 设备在线，客户端未运行，无可热更新的 Flutter 会话。未覆盖安装、启动 VPN、读取真实订阅或访问 WebDAV，尚未完成旧数据升级、后台调度、网络行为和交互的真机对照。未构建其他架构、独立版或正式发行包，未触发主项目发布。

## 2026-12-27 FlClash 子模块首次接入

此记录仅适用于早期共享包阶段。从组织 Fork 重新递归检出 `huarunwin`，确认适配提交 `f952529b`、Concord `75f4014f` 和 Prism UI `c661c804` 与本地一致。`main` 保持上游 `3bd22c49`。

- Fork 独立版和 `plugins/flclash_embed` 静态分析均无问题。提交前检查的生成文件完整性、格式、注释比例及两项分析通过。在临时副本关闭原生构建钩子，分别重新生成上游与适配版代码。适配版模型和数据库生成文件与仓库一致。三份 Riverpod 文件与仓库有差异，两次生成结果相同，未提交无关生成改动。
- 宿主 `fvm flutter pub get --enforce-lockfile`、`fvm flutter analyze --no-pub`、`git diff --check` 和工作流 `actionlint` 通过。复用现有 ARM64 库，Gradle `:app:assembleDebug` 分包成功，核对了三份原生库及随包的项目许可、隐私说明、FlClash 和 Concord 声明。
- 本地构建代理源码附件，核对全部 509 项 SHA-256、Fork 归档内的共享包源码、依赖声明和许可。未触发远端 CI 或发布。

按项目约定未运行测试。未构建独立版安装包或其他平台。没有可用的 Android 设备或 Flutter 调试会话，未安装、热更新、启动 VPN 或连接 WebDAV。尚未验收完整代理页面、运行行为和数据迁移。

## 2026-12-27 Android 代理工具与配置加载

本节对应[代理功能对齐计划](proxy-dashboard.md#android-功能对齐计划)。对照 FlClash `3bd22c49` 和 Concord `75f4014f`，未修改内核源码。使用 `fvm flutter analyze --no-pub` 检查无问题，`git diff --check` 通过。使用 `python3 tool/build_proxy_android.py --abi arm64-v8a` 构建原生库，随后通过 Gradle `:app:assembleDebug` 构建 ARM64 分包。已核对包内包含 `libconcord.so`、`libconcord_tsnet.so` 和 `libcore_jni.so`，项目许可、隐私说明及 FlClash、Concord 声明与当前文件一致。

同日接入应用级订阅调度、WebDAV、本地 ZIP 迁移、高级配置覆盖和流量分析后，重新执行静态分析和 ARM64 Debug 构建，均通过。构建包含 `verifyProxyLibraries`，已再次核对上述三份原生库及四份随包文档。新增了订阅逐项更新、归档字段、覆盖项和统计周期的测试源码。

本次没有运行测试，也没有可用的 Android 设备或调试会话。未安装、热更新或启动 VPN，未验证真实订阅、外部资源、脚本、DNS、MITM 和组网行为。WebDAV 服务器互操作、FlClash 备份往返恢复、后台进程调度及流量采集与清除均待设备对照。下方旧版的设备验证结果不覆盖本次改动。

## 2026-12-27 Android 代理仪表盘与 GPL 本地候选版

本节对应 `0.11.0+15` 的本地构建。下方同日的调试预览仅记录早期阶段。已按[实施方案](proxy-dashboard.md)接入 Android 代理页，保留华润赢的包名、应用库和更新体系。客户端的 GPL 正文来自根目录 `LICENSE`。在模拟器的“关于华润赢 → 软件许可”中确认项目置顶，可打开全文。

### 已公开的旧包

匿名下载 [pre](https://github.com/huarunwin/huarunwin/releases/tag/pre) 当时指向的 `0.8.0-pre.51` 与 [v0.10.0](https://github.com/huarunwin/huarunwin/releases/tag/v0.10.0) 各 12 个附件。24 个下载均成功，清单中各包的 SHA-256 和两组 Android 签名记录均核对通过。两次构建共六份 APK 均无 Concord，随包许可仍为旧版源码查看与审计许可。上述结果只适用于当时的旧包。另按两份发布提交和当时的主分支提交下载公开源码 ZIP，与相应 Git 归档逐文件核对通过。

两组旧包还检查了 4 份 Windows 便携 ZIP 的主程序架构及压缩内容完整性、2 份 Linux 归档的 ELF 架构与执行权限，以及 4 份只读挂载的 macOS DMG 中的应用身份、架构及本地签名完整性。旧版桌面包内的 Flutter 许可正文与其各自提交相同，旧 Windows 包使用 CRLF 换行。4 个 Windows 安装 EXE 只核对了摘要和 PE 文件头，没有运行安装程序。新增的 `.gitattributes` 在隔离仓库启用 `core.autocrlf=true` 后验证，普通对照文件转换为 CRLF，7 份许可与隐私正文仍与源码逐字节一致。

将两份公开的 x86_64 APK 分别安装在空白、断网的 Android 15 模拟器中，核对包名、版本和版本码。预发布版为 `0.8.0-pre.51`（4051），正式版为 `0.10.0`（4056）。两者均能冷启动，窄屏的应用库仍在底栏第二项，发现右上角没有入口，宽屏和窄屏均没有代理页。分别打开“关于华润赢 → 软件许可 → 华润赢客户端”，两者都显示“华润赢源码查看与审计许可 1.0”。未使用联网的目录数据。并行构建期间正式版所在模拟器出现过系统进程无响应，宽屏重启命令一次等待超时，随后实际页面正常显示。当时的事件日志未见华润赢进程的崩溃或无响应记录。

增加更新固定预发布前的匿名下载检查后，再次用当时公开的 12 个 `pre` 附件实测，全部与本地保留的历史包摘要一致。此时 `dev` 与 `pre` 指向同一提交 `6e479d22`，公开 Hub 两个渠道仍为 `0.10.0`。新流程对 13 个附件的上传、检查失败保留旧包、构建期间分支前进及中断后重试通过模拟测试。本轮没有触发远程发布。

### 本地 Android 验收

- 在 Android 15 的独立 x86_64 模拟器上核对发现页右上角应用库、返回路径、五项底栏、侧栏中机场下方的代理入口、卡片编辑、拖动和替换。切换宽度及覆盖安装后重新核对配置、模式和卡片布局。
- 无配置时点击启停进入添加页，不申请 VPN 权限。通过系统文件选择器导入虚构的内联 YAML。核对拒绝授权后重试、通知授权后补发、通知断开、后台运行、系统撤销 VPN 后状态归零和再次连接。未读取个人订阅。
- 使用独立的回环测试服务。直连收到 32,907 字节，拒绝规则下目标没有收到请求，全局模式下经 SOCKS5 代理收到一次性响应。传输中切换宽窄屏，核对连接统计和列表一致、单独结束连接后隧道仍在。关闭 VPN 再启动本机代理时，HTTP 与 SOCKS5 均可用，未建立 VPN 隧道。断开后本机端口拒绝连接。
- 最后一轮在同签名覆盖安装的 Profile 包上冷启动成功。使用测试节点持续传输 7,028,736 字节，宽屏切到窄屏后传输完成，接收内容的 SHA-256 与发送内容一致。核对满 60 个采样点后的速度曲线，两个宽度下均未遮挡累计数值。断开后计时归零，系统隧道已移除。
- 核对暗色双列与四栏、流量按日期选择、暂停及重新启用。覆盖安装后保留旧版当天流量。在断开状态下通过服务管理拖动排序、停用一项并保存，卡片改为显示排序后的前四个已启用服务。未发起外部服务探测。
- 通过 `AndroidJUnitRunner` 运行 `ProxyCoreTest` 和 `DailyTrafficTest`，共 2 项通过。覆盖打包的 JNI 内核、本机转发、连接计数、单日记录迁移、停用再开启、清除、跨午夜及夏令时的七日窗口。一次多项构建并行时调试包冷启动出现等待超时和跳帧，随后确认目录与仪表盘均可进入。没有以该次结果推断正式包性能。
- 本地调试签名与上述两次公开构建的签名均不同。模拟器覆盖安装只验证了本地同签名版本，不能据此判断公开包升级结果。没有 Android ARM 真机端到端验证，没有使用真实订阅或逐项探测外部服务。

### 本地 Release 优化验证

在单独的工作副本中使用一次性测试证书和 `0.11.0-qa.15` 标识，调用 Android CI 的构建与签名校验脚本。只验证 Release 优化和本地流程，未使用 GitHub 的签名身份，也没有把测试证书或这批 APK 作为交付物。三份 APK 各含 7 个原生库和共 403 个文件。对实际签名包检查了应用 ID、证书、版本、ABI、原生库的 ELF 类型及所有 LOAD 段对齐、ZIP 对齐、VPN 服务、随包文档和个人路径。R8 映射保留 JNI 入口、回调接口及 VPN 服务名称。

另用空白的 Android 15 x86_64 模拟器冷启动该优化包。关闭出口 IP 查询，通过系统文件选择器导入虚构的 YAML，切到全局模式并选中本机回环节点。首次授权前没有系统隧道，授权后出现隧道和通知授权提示。首次长传输期间模拟器截图命令超时，该轮没有取得最终摘要。将截图与传输分开后，在飞行模式、Wi-Fi 关闭、无默认网络的环境中，测试流量经 VPN 和本机 SOCKS5 节点转发。宽屏切回窄屏，完整收到 4,685,824 字节且 SHA-256 一致。断开后系统隧道消失，再次冷启动不自动重连，配置、所选节点、模式与出口显示设置均保留。另核对应用库的系统返回路径、GPL 正文、侧栏、卡片编辑和内存详情。

### 项目检查

`fvm flutter analyze --no-pub` 无问题，`fvm flutter test --no-pub --concurrency=2 --reporter expanded` 共 628 项通过。发布脚本 `python3 -m unittest discover -s tool/ci -p 'test_*.py'` 共 44 项通过，工作流 actionlint、打包脚本语法和 `git diff --check` 通过。macOS 安装助手和管理员助手的本地检查通过，未安装系统服务。代理依赖源码包包含 451 份 Cargo 依赖、54 份 Go 模块和 Concord、Prism UI、Gson 源码，核对 508 个 SHA-256 及随包声明。

- Android 的 Debug 与 Profile 共 6 份 APK 均核对包名、签名、版本、ABI、内核库、ELF 与 ZIP 的 16 KiB 对齐、VPN 服务的非导出及权限限制、项目许可、两份第三方说明和隐私正文。armeabi-v7a、arm64-v8a、x86_64 的版本码依次为 1015、2015、4015。每份 Profile 包检查 582 个文件，未发现本机个人路径。
- 重新运行固定版本的三架构原生构建，9 个库均与隔离打包前保留的输入逐字节相同。对输入执行 NDK 的 `llvm-strip --strip-unneeded` 后与各 Profile 包中的对应文件核对。
- Apple Silicon 和 Intel 的两份 macOS DMG 均通过镜像校验。分别只读挂载，核对主程序、Flutter 应用框架和安装助手的架构以及应用身份、本地签名和随包四份文档。每份检查 54 个文件，未发现本机个人路径。未据此推断在两种硬件上的启动结果。

### 范围

本轮只给 Android 接入内核。当前支持 IPv4 隧道、系统 DNS 和内联节点、组及规则，详细差异见[当前实现](proxy-dashboard.md#当前实现)。没有验证与上游逐像素相同。桌面默认不启用代理，iOS 保持原导航。未在本机生成 Windows、Linux 或 iOS 新安装包。未使用 GitHub 渠道密钥、Developer ID 或公证服务。

## 2026-12-27 工具链对齐与代理导航调试预览

按[代理仪表盘实施方案](proxy-dashboard.md)将本地与 CI 共用的 Flutter 版本升至 3.50.3，随附 Dart 3.14.3。本地通过 `fvm flutter analyze --no-pub`、`fvm flutter test --no-pub --concurrency=4` 全部 595 项、`python3 -m unittest discover -s tool/ci -p 'test_*.py'` 全部 32 项和 `git diff --check`。

- Android 用 `fvm flutter build apk --debug --no-pub` 生成通用 APK。通过 `aapt dump badging` 核对应用 ID 为 `win.huarun.huarunwin`，版本为 `0.10.0+14`，最低 API 24，编译和目标 API 37。Gradle 的 `:app:assembleDebugAndroidTest` 已编译设备测试包，`:app:testDebugUnitTest` 报告 `NO-SOURCE`。构建仍有 Gradle 10 兼容性弃用提示，设备测试中的 `sharedUserId` 也有弃用警告。
- 通过 `fvm flutter build apk --debug --no-pub --split-per-abi --dart-define=HUARUNWIN_PROXY_PREVIEW=true` 生成三份调试预览包。使用 Android SDK 的 `aapt` 核对包名、版本、API 和实际 ABI，armeabi-v7a、arm64-v8a、x86_64 版本码分别为 1014、2014、4014，三份均通过 `apksigner verify`。
- macOS 使用 `fvm flutter build macos --release --no-pub` 构建成功。通过 `codesign --verify --deep --strict` 本地校验，主程序、App.framework 和安装助手均含 x86_64 与 arm64。`python3 tool/check_installer.py` 普通用户检查通过。`python3 tool/check_admin_helper.py` 首次并行编译超时，单独重跑通过，未安装系统服务。此结果未验证 Developer ID 签名或公证。
- 新增测试覆盖 899/900 dp 导航切换、图标侧栏、连接状态读屏提示、窄屏应用库返回和下载跳转、iOS 原导航、布局偏好恢复、卡片增删和顺序保存、四栏替换与双倍字号。
- 使用 Flutter 测试渲染器检查发现、代理、卡片编辑底部面板和宽屏侧栏，使用示例目录和本地测试字体。连接提示使用测试状态源，卡片内容为调试预览，未发起 VPN 授权或代理连接。

本次未做 Android 真机安装和 instrumentation 运行，未构建 iOS、Linux 或 Windows，未发布安装包。正式构建仍沿用原导航。代理内核、配置导入、节点选择、实时流量及逐项视觉对照仍待实施。

## 2026-12-24 移除旧静态镜像内容源

移除 `huarunwin/huarunwin-static` 对应的 `GitHub 镜像`、`GH-Proxy` 与 `jsDelivr 镜像` 内容来源，保留“自动（华润赢网站 → GitHub Pages）”“华润赢网站”“GitHub Pages”三个选项；已保存的旧内容源偏好升级时自动迁回自动模式，客户端更新与 GitHub Release 安装包下载继续保留直连与 GH-Proxy 自动回退。

本地通过 `fvm flutter analyze`（0 issue）、`fvm flutter test` 全部 588 项以及 `git diff --check`。覆盖自动与固定来源、两小时回退保持、已退役偏好迁移、Hub/Release 下载自动加速保持及仓库回退到 `huarunwin.github.io`。本次未发布安装包或执行真机安装。

## 2026-12-20 GitHub Pages 阅读来源

候选源码通过 `fvm flutter analyze --no-pub`、`fvm flutter test --no-pub --concurrency=2` 全部 594 项和 `git diff --check`。这次未发布安装包。v0.9.1 的解析器仍会漏掉超过 10 条的版本记录，不能用候选检查结果代表旧客户端。

使用[公开提交 b2e0842](https://github.com/huarunwin/huarunwin-static/tree/b2e0842b076ef390082ab3859522f229a052aa5b)和本地生成的阅读站目录，分别运行 `fvm dart tool/verify_catalog.dart <快照目录>` 与 `fvm dart tool/verify_catalog.dart --pages <阅读站目录>`。两边均读出 322 个应用条目及详情、236 份版本页和 12,849 个附件，逐项核对标签、文件名、下载地址与已公开的摘要。Zarp 的 16 个版本全部保留。

将两站成品按线上路径放在同一目录下，用 `fvm dart tool/verify_sections.dart <阅读站目录>` 核对 VPS 首页 48 张、机场首页 60 张卡片、下一页和各自首个详情。以上为 HTML 验证，不覆盖实机安装或每张历史图片下载。

## 2026-12-13 五类目录与公开镜像

使用项目固定的 Flutter 版本通过静态分析和 591 项测试。首次运行时 AppImage 执行位测试受进程 umask 077 影响，按常规 umask 022 重新运行全套通过。用 `fvm dart tool/verify_catalog.dart ../huarunwin-static` 对应的校验器读取[固定镜像](https://github.com/huarunwin/huarunwin-static/commit/2c3dca3d0ed99732106a841610db125d730d4956)的公开 HTML，289 个条目与详情、208 个版本页和 11,287 条附件记录通过。此项检查不下载第三方附件，也不代表已执行真机安装。

## 2026-12-12 目录日期与镜像兼容性

`fvm flutter analyze --no-pub` 通过，`fvm flutter test --no-pub --concurrency=4` 的 590 项测试全部通过。覆盖有效日期、明确空值、旧页、非法日期、按类型区分同名条目、刷新和并发回退。非 Windows 平台选择多份 Windows 压缩包时，测试确认没有默认勾选，手动选择后才允许确认；未修改下载器行为。

对 [公开快照](https://github.com/huarunwin/huarunwin-static/tree/373d5640850dfe1d8fdfdd79c4cfaa50f66d9141) 做离线精简试验，5,810 个原生支持页面的精简前后解析结果相同，另 500 个页面不属原生解析范围。单独用新版卡片渲染的同批目录样本中，客户端识别 281 项（12 项明确无日期），按最近更新排序无需额外请求详情。以上为本地验证，不代表已发布客户端或所有来源均已更新。

## 2026-12-05 Windows 应用更新复用已下载安装器

本机 Windows x64 调试版热更新后，关闭此前打开的下载弹窗，FlClash 详情页在已下载 v0.9.5 正式版 EXE 的情况下显示“安装更新”。`fvm flutter analyze --no-pub` 通过。此次实机核对止于安装入口，未运行第三方安装器或自动化测试。

## 2026-12-05 Windows 更新默认选择正式安装器

Windows x64 调试版热更新后，从 FlClash 应用介绍点击“更新”。v0.9.5 稳定版的附件列表首项是便携 ZIP，弹窗实际勾选第二项 `FlClash-0.9.5-windows-amd64-setup.exe`，显示“推荐”和 41.3 MB。“确认下载”按钮可用。此次实机核对止于下载确认弹窗。`fvm flutter analyze --no-pub` 通过。

## 2026-12-05 Windows 下载任务目录丢失后重试

在 Windows 调试版的应用管理页，对原先显示 0 KB 的 FlClash v0.9.5 便携 ZIP 点击“重新下载”。客户端在原位置重建目录并完成下载，页面显示 100% 和“SHA-256 已验证”。独立读取落盘文件共 69,287,213 字节，计算的 SHA-256 与该任务记录的预期摘要一致。

修复前，回归用例复现了历史任务的下载根目录缺失、任务目录被普通文件占用两种情况。修复后可在原路径下载。目录被占用时，客户端显示写入错误并保留占用文件，解除占用后可重试完成。下载管理、目录、续传、可靠性、Windows 下载与自身更新六组测试在 Windows 通过 61 项，按平台与符号链接权限跳过 4 项。`fvm flutter analyze --no-pub` 通过。

## 2026-12-05 Windows 已安装应用识别与手动版本检查

Windows x64 Debug 构建成功。在“应用库 → FlClash → 应用管理”核对到系统登记的 0.9.1 本机版本及构建号，手动检查显示可更新至 v0.9.5；重新启动调试版后仍能识别。此次实机验证覆盖识别和查询，没有执行安装或卸载。

`fvm flutter analyze --no-pub` 通过。已安装应用、Windows 应用管理、应用库、卸载与下载按钮五组共 54 项测试通过，覆盖带标记的版本后缀、不匹配的版本、多份注册项、跨会话重新核对，以及只有 ZIP 或本机查询失败时的手动版本查询和联网失败重试。

## 2026-11-23 v0.8.0 tag 发布校验修复

`v0.8.0` 的[第 52 次构建](https://github.com/huarunwin/huarunwin/actions/runs/45035832740)首次运行在各平台的 `Validate formal tag Hub changelog` 步骤失败，原因为公开 Hub 缺少 `release.releases` 中的 `0.8.0` 日志，尚未进入编译。

Hub 提交 `c5d8079` 在两个渠道补齐该版本的唯一记录及非空日志，将 `debug.publishedVersion` 同步为 `0.8.0`，保留正式更新目标 `0.7.0`。本地使用现有发布脚本核对两个渠道、历史记录和指针后推送；匿名读取公开 Hub 的 `python3 tool/ci/release.py check-tag v0.8.0` 通过，随后重跑原构建。客户端 tag 仍指向 `6e479d2`。本次未在本机运行自动化测试。

第 2 次运行的全部 9 项任务成功，包括分析与回归检查、Android 正式签名校验、两种 macOS、两种 Windows、Linux 打包及 Linux 安装包启动检查，已发布 [v0.8.0](https://github.com/huarunwin/huarunwin/releases/tag/v0.8.0)。核对 Release 的源码提交、构建链接及 Hub 日志；预期的 12 个附件齐全且非空，发布页匿名读取成功，全部附件的匿名 HEAD 请求成功。实际下载 `.sha256` 与 Android 签名清单，清单内 11 个文件的 SHA-256 与 GitHub 附件摘要全部一致；Android 清单为正式渠道，三个 ABI 的应用身份均为 `win.huarun.huarunwin`、版本均为 `0.8.0`，使用同一证书，各自 APK 摘要与校验清单匹配，版本码分别为 `1052`、`2052`、`4052`。本机仅核对发布资料与下载可访问性，未完整下载或安装各平台安装包。

## 2026-11-22 WebView 使用网页标题

Android／Apple WebView 在加载完成及页面内 URL 变化后读取当前网页标题，Windows 使用网页标题事件更新。取得非空标题后替换顶部入口名称并用于分享，未取得、标题为空或读取失败时保留原入口名称；新页面开始加载时清除旧标题，过期的异步标题结果不回写。

`fvm flutter analyze --no-pub`、`git diff --check` 和 Android ARM64 Debug 构建通过。核对签名兼容后通过 ADB 覆盖安装，并确认设备 APK 的 SHA-256 与本次产物一致。真机打开 DediOne 购买配置页，加载前显示“访问网站”，完成后显示“Shopping Cart - DediOne.com”，长标题在共用标题栏内换行；系统分享面板同步显示该网页标题及带查询参数的当前网址，关闭后返回网页。本次未运行自动化测试，未实测其他平台、空标题及加载后的动态标题变化。

## 2026-11-22 WebView 分享入口

购买、访问网站和反馈页右上角使用共用分享按钮。Android／Apple WebView 的 URL 变化回调与 Windows URL 事件同步更新分享地址，保留查询参数和锚点；已有纠错页的模拟导航委托同步支持 URL 变化回调。

`fvm flutter analyze --no-pub`、`git diff --check` 和 Android ARM64 Debug 构建通过。核对与现有预发布包的签名兼容后，通过 ADB 覆盖安装并确认设备 APK 的 SHA-256 与本次产物一致。真机打开 DediOne 购买配置页，确认右上角分享按钮可见，点击后正常弹出系统分享面板，内容为重定向后的当前网址及完整查询参数；关闭面板后返回原网页。本次未运行自动化测试，未在其他平台实测分享，也未单独实测锚点变化。

## 2026-11-22 预发布流水线静态分析修复

`dev` 的[第 49 次构建](https://github.com/huarunwin/huarunwin/actions/runs/45020368476)在静态分析阶段因 Linux 安装器的两处多余非空断言失败，后续 macOS 构建和发布任务被跳过。桌面启动项解析已在返回前检查名称与执行命令非空，移除返回值中重复的 `!` 后沿用 Dart 的类型提升。

本机 `fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未在本机运行测试，未发现运行中的 Flutter 调试会话，本次未热更新界面。

[第 50 次构建](https://github.com/huarunwin/huarunwin/actions/runs/45022365791)的共用分析与回归检查、Android、Linux、两种 macOS 架构、两种 Windows 架构、Linux 包启动检查及发布任务全部通过。`pre` 已更新为 `0.8.0-pre.50`，12 个预期附件均已上传，tag 与 Release 说明记录的源码均为修复提交 `a3cd938`。本次未实测新包的安装或覆盖升级，Hub 无需变更。

## 2026-11-22 VPS 厂商目录切换

通过 ADB 确认手机当前为 GoMami 目录，显示 31 条套餐。修改前，从 GoMami 切到 DediOne 的真机录屏中，筛选栏和列表曾同时变为空白。切换目录现保留原内容，新目录加载完成后一起更新厂商和套餐。已补充旧内容在等待和失败时保留、快速切换后只显示最后一次选择的组件用例。

修改的 Dart 文件通过静态检查。Android ARM64 Debug 客户端已覆盖安装到手机并核对 APK 的 SHA-256。安装后手机锁屏，在 Android 15 模拟器上用同一构建和公开 GitHub 镜像首次切到 GoMami。ADB 录屏的 41 个采样帧里筛选栏和列表区域均有内容，最终显示 GoMami 的 31 条套餐。本次未运行自动化测试。

## 2026-11-22 Android 应用库、VPS 和机场的筛选按钮宽度

修改前通过 ADB 在手机上测得“下载任务”约 83 dp，“更新优先”约 109 dp。修改后，在 Android 15 窄屏模拟器上用 ADB 切换并测量了三个页签。

- 应用库从“状态”切到“下载任务”，按钮从约 83 dp 增至 109 dp，与“更新优先”等宽。系统字号调至 1.5 倍后，两个四字按钮均约 136 dp。
- VPS 的“地区”选中“洛杉矶”后从约 83 dp 增至 96 dp，旁边的“付款周期”保持约 109 dp。横向滑动可到达参考价和分类目录，排序选为“参考价从低到高”时也随文字增宽。
- 机场的“月流量”选中 200 GB/月下限后从约 96 dp 增至 127 dp，恢复“不限”后回到 96 dp。“付款周期”和“综合排序”在切换期间均约 109 dp。

修改的 Dart 文件通过静态检查，已有组件用例补充了按钮独立伸缩的断言。Android ARM64 Debug 构建成功，手机已覆盖安装并核对 APK 的 SHA-256。真机复测时处于锁屏状态，以上修改后的尺寸来自模拟器，VPS 和机场使用应用内的 GitHub 镜像加载。本次未运行自动化测试。

## 2026-11-22 Android 所选密钥显示备份状态

“所选密钥”按当前密钥的成功导出记录显示“导出密钥备份”或“已备份”。已备份时显示上次导出时间，点按可再次导出。组件测试断言已同步更新，覆盖首次导出取消、成功后切换状态和再次打开备份表单。

修改的 Dart 文件通过格式与静态检查。Android ARM64 Debug 客户端已覆盖安装并启动，设备上的 APK 与构建产物的 SHA-256 一致。核对页面时设备已锁屏，本次未在设备上确认“已备份”的实际显示，未运行自动化测试。

## 2026-11-22 Android 密钥管理移除外部备份删除入口

密钥管理面板移除了删除外部备份的操作，Android 端也移除了相应的文件选择和删除接口。已导出的 `.p12` 文件由用户在保存它的文件管理器或网盘中管理。

修改的 Dart 文件通过静态检查。Android ARM64 Debug 客户端已覆盖安装，设备上的 APK 与构建产物的 SHA-256 一致。通过 ADB 返回原先打开的密钥管理面板，确认“已有备份”中只有“导入密钥备份”，所选密钥下可见“导出密钥备份”和“删除本机密钥”。按项目约定未运行自动化测试。

## 2026-11-22 Android 重签后直接安装

应用库的重签面板按所选操作显示“重签并安装”或“修改包名重签并安装”。确认后复用安装前重签流程，对新生成的 APK 执行安装检查。组件测试断言已同步更新，覆盖按钮随开关切换及无效包名禁用确认。

修改的 Dart 文件通过格式与静态检查。Android ARM64 Debug 客户端已通过 ADB 覆盖安装并启动，设备上的 APK 与本次构建产物的 SHA-256 一致。按项目约定未运行自动化测试，本次也未在设备上实际安装重签 APK。

## 2026-11-22 Android 删除本机重签密钥和备份文件

“管理密钥”增加两项分别确认的删除操作。补充了本机密钥占用、删除默认及旧版密钥、导入备份恢复原签名、旧应用更新和文件选择器取消等回归用例。

本次改动的 9 个 Dart 文件通过格式和静态检查。`fvm flutter analyze --no-pub` 仍报告 Linux 安装器中已有的两处多余非空断言。Android ARM64 Debug 应用和 instrumentation APK 均已编译，Flutter 输出与 Gradle 组装的应用包一致。按项目约定未运行自动化测试。没有发现本项目正在运行的 Android 模拟器或 Flutter 调试会话，本次未在设备上验证实际删除及网盘交互。

## 2026-11-22 Android 重签密钥按需备份

首次确认重签和手动新建个人密钥后都直接继续。备份表单由“管理密钥 → 导出密钥备份”打开。已更新下载、安装和密钥管理界面的组件测试断言。

本次修改的 8 个 Dart 文件通过格式与静态检查。全仓静态分析报告 Linux 安装器中已有的两处多余非空断言。按项目约定未运行自动化测试。尝试连接运行中的 Android 客户端时未取得 Flutter 调试会话，本次未完成设备热更新。

## 2026-11-07 Linux 发布包与导航回归

修正自定义 `CompactNavigation` 替换 Material `NavigationBar` 后遗留的测试定位，补充 Linux 发布包在独立 Ubuntu job 中的下载与启动验收。GitHub Actions [run 48](https://github.com/huarunwin/huarunwin/actions/runs/42263610165) 使用 Flutter 3.47.6，567 项 Flutter 测试、Android、Linux amd64、Linux 包 smoke test、macOS 两种架构及 Windows 两种架构全部通过；release job 成功。

Linux smoke test 从同次运行的 `package-linux-amd64` artifact 下载 `HuarunWin-0.7.0-pre.48-linux-amd64.tar.gz`，在 Ubuntu 24.04 amd64 安装 GTK、EGL、GLES 与 Xvfb 运行库后解压，并在虚拟 X11 显示中启动 `huarunwin` 进程通过 20 秒存活检查。`pre` 预发布 Release 已包含 Linux amd64 tar.gz 及其他平台附件。

## 2026-11-07 Linux 安装流程对齐 Komi Store

Linux 安装器改为按 Komi Store 的顺序处理本地安装包：AppImage 移动到用户 `~/Applications`、授予执行权限并立即启动，同名文件自动编号；Ubuntu 的 DEB 依次尝试 `pkexec apt install -y`、依赖修复和 `gdebi-gtk`，失败后在终端回退；RPM 依次尝试 dnf、yum、zypper、rpm，Arch 包仅在 Arch 系统使用 pacman。安装包路径始终作为参数传递，原包在系统包交接失败时保留。下载页、安装文档及项目约定同步更新，页面测试改为验证新的立即启动说明。

使用项目锁定的 Flutter 3.47.6 在 Linux 环境通过 `fvm flutter analyze --no-pub`，并通过 Linux 安装器、Linux 下载页和下载可靠性定向测试；Linux 安装器测试共 17 项，组合定向回归共 22 项。Ubuntu 24.04 x86_64 Release 构建成功并启动华润赢；使用同一 FlClash DEB 在 Ubuntu 中完成实际 `apt` 安装，`dpkg` 状态为 `install ok installed`，安装路径为 `/opt/FlClash`，随后以普通用户启动程序进程成功。`pkexec` 的真实授权窗口未能通过 VirtualBox `guestcontrol` 会话附着到 GNOME 的 polkit 会话，返回 `Not authorized`；因此授权弹窗本身未记为通过，系统包实际安装结果由同一包管理器命令单独核验。未修改 Hub 或网站仓库，未提交或推送。

## 2026-10-24 新增 tag 同步 debug 更新信息

同步客户端与 Hub 的项目约定和发布文档：新增正式 tag 时，一起维护 Hub 的 `debug.releases` 日志，将 `debug.publishedVersion` 设为去掉 tag 的 `v` 前缀后的版本，并在推送 tag 前提交推送 Hub 信息。正式渠道指针继续独立维护，固定 `pre` 仍使用完整预发布版本。补齐当前 `0.7.0` 的 debug 日志和指针，正式渠道保留 `0.6.0`。

使用现有发布脚本校验两个渠道的数据格式、指针与版本日志，debug 日志与同版本正式日志一致，`git diff --check` 通过。按项目约定未运行测试，本轮未重新构建或创建 tag。

## 2026-10-24 v0.7.0 发布检查修复

首次 `v0.7.0` 流水线的 Android、Windows 构建通过，共用 Flutter 界面测试因旧断言失败，后续 macOS 构建和发布被跳过。同步目录、类型及设备筛选测试中的“发现”标题，iOS 设置测试改为确认不显示空的应用目录分组；高级设置重置测试在滚动后等待布局刷新再点击。保留现有产品界面及发布检查。

所改测试文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未在本机运行测试。[修复后的发布流水线](https://github.com/huarunwin/huarunwin/actions/runs/40069608611) 的共用检查、Android、macOS 两种架构、Windows 两种架构及发布任务全部通过。[v0.7.0 Release](https://github.com/huarunwin/huarunwin/releases/tag/v0.7.0) 已公开，11 个预期附件齐全，来源提交与修复提交一致；发布页与所有附件的匿名 HEAD 请求均返回 HTTP 200。保留 Hub 原有的正式更新指针。

## 2026-10-24 设置首页隐藏下载目录具体位置

设置首页的“下载目录”入口移除具体路径或目录 URI 副标题，仅展示图标、名称和进入箭头。独立下载目录页继续展示可选择复制、允许换行的完整位置；目录配置和操作沿用原逻辑。同步功能文档与项目约定。

`fvm dart format lib/ui/settings.dart`、`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试，未重新构建或进行设备页面验证。

## 2026-10-24 Telegram 社区入口移至设置首页

将 Telegram 群组与频道从关于页移到设置首页的“帮助与反馈”分组，排在反馈之后；继续复用原有链接和系统打开方式。关于页移除重复社区入口及对应说明，将“网站与社区”分组更名为“网站”，保留访问网站。各平台使用同一设置布局，同步功能文档和项目约定。

`fvm dart format lib/ui/settings.dart lib/ui/about_page.dart`、`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试，未重新构建或进行设备页面验证。

## 2026-10-24 桌面中等宽度保留完整底部导航

修复桌面窗口在 600–899 dp 时将 VPS 和机场入口隐藏的问题。底部导航项不再依赖正文是否使用窄屏视觉；桌面未显示侧栏时始终保留发现、应用库、VPS、机场和设置，达到 900 dp 后继续使用原侧栏。正文布局、浮动导航留白、页面树及非窄屏 iOS 三项导航沿用原规则。

`fvm dart format lib/ui/home.dart`、`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试，未重新构建或进行设备页面验证。

## 2026-10-24 发现页标题与导航统一

将窄屏首页及宽屏全部目录的主标题由“应用”改为“发现”，与底部导航及桌面侧栏命名一致；宽屏具体应用类型页继续显示对应类型名称。同步功能文档和项目约定。

`fvm dart format lib/ui/home.dart`、`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试，未重新构建或进行设备页面验证。

## 2026-10-24 移除应用截图预览切换按钮

应用详情的截图预览分区在所有平台及窗口宽度移除标题右侧的左右切换按钮，并清理仅供按钮使用的滚动状态监听与跳转逻辑；保留横向滚动、滚动位置和点击放大。

`fvm dart format lib/ui/detail_components.dart`、`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试，未重新构建或进行设备页面验证。

## 2026-10-24 应用详情预览与更新分区顺序

应用详情在元信息栏之后先展示截图预览，再展示“新功能／版本信息”，随后为应用介绍；手机与桌面使用相同顺序。同步功能文档和项目约定。

`fvm dart format lib/ui/detail.dart`、`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试，未重新构建或进行设备页面验证。

## 2026-10-24 应用详情平台名称分隔

修复“详细信息 → 适用平台”将相邻 HTML 平台链接直接拼接的问题，按独立链接提取名称并使用 ` · ` 分隔；沿用原生可选择文本的自然换行。核对现有 FlClash、Clash Verge Rev HTML 样本及线上 FlClash 详情，线上页面返回 200，平台仍以独立链接提供。

`fvm dart format lib/data/html_parser.dart`、`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试，未重新构建或进行设备页面验证。

以下迁自原 README，保留各次改动的验证范围、设备条件和未覆盖事项。记录仅代表当时版本，不表示当前全部平台或最新改动均已验证；当前功能约定见 [AGENTS.md](../AGENTS.md)。文中的命令和源码路径以仓库根目录为基准。

历史记录中的 Flutter／Dart 命令统一以项目 FVM 入口表示，个人安装路径、设备名称和代理地址已省略；这仅是命令与环境信息的通用化，不代表重新执行了历史检查。

## 2026-10-24 下载目录交给文件管理器打开

Android 的“查看下载文件”改为“打开目录”，不再跳转应用库。通过目录 MIME 的 `ACTION_VIEW` 打开当前已授权的自选文件夹，仅临时授予该目录及子文档读取权限，不修改目录偏好；默认应用专用目录、授权失效、没有可用处理程序或交接失败时显示对应原因，不改开其他位置。桌面保持原有打开目录行为。

所改 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 无问题，`fvm flutter build apk --debug --no-pub --target-platform android-arm64` 成功，`git diff --check` 与新增内容个人环境信息检查通过。按项目约定未运行测试，未在模拟器或真机验证文件管理器及目录提供方兼容性，本轮未发布安装包。

## 2026-10-24 修改下载目录时定位当前位置

Android API 26 及以上打开文件夹选择器时，通过 `EXTRA_INITIAL_URI` 优先定位当前自选目录；使用应用专用默认位置时从公共“下载”目录开始，不绕过内部目录及 `Android/data` 的访问限制。失效目录由系统选择器回退，旧系统继续使用默认位置，取消选择不修改偏好。桌面原有的当前目录初始化行为保持。

`fvm flutter build apk --debug --no-pub --target-platform android-arm64` 成功，`git diff --check` 与新增内容个人环境信息检查通过。按项目约定未运行测试，未在模拟器或真机验证选择器定位及系统回退；本轮未修改 Dart，未重新运行 Flutter 静态分析，未发布安装包。

## 2026-10-24 Android 下载目录具体位置展示

Android 的当前下载目录改为显示实际完整位置：未启用自选目录时读取当前受管理路径；系统外部存储提供方的自选文件夹结合真实存储卷信息显示完整路径，其他提供方或无法确认本机路径时显示完整目录 URI。设置首页同步使用该值，独立页继续支持选择复制与换行，恢复默认确认框展示真实默认路径。展示路径不参与复制、校验或清理，自选目录仍通过 SAF 访问。

所改 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 无问题，`fvm flutter build apk --debug --no-pub --target-platform android-arm64` 成功，`git diff --check` 与新增内容个人环境信息检查通过。按项目约定未运行测试，未在模拟器或真机核对页面、存储卷及文档提供方显示，本轮未发布安装包。

## 2026-10-24 下载目录入口合并

Android 下载目录页合并为当前下载目录、修改目录及恢复默认，保留查看下载文件入口。移除内部／外部存储选择、独立副本分组及自动保存开关；修改目录直接打开系统文件夹选择器，选择后自动保存之后完成的原始 APK 副本。首页与独立页共用默认位置或所选文件夹描述。恢复默认同时恢复应用管理的默认位置并停用、清除自选目录，不删除已有文件；旧版关闭自动保存的目录不再作为有效保存目标，仍可重新选择。

所改 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 无问题，`fvm flutter build apk --debug --no-pub --target-platform android-arm64` 成功，`git diff --check` 与新增内容个人环境信息检查通过。按项目约定未运行测试或模拟器、真机验证，本轮未发布安装包。

## 2026-10-24 Android 自选文件夹保存下载副本

“设置 → 应用目录 → 下载目录”新增“保存下载副本”，参照 Neo Store 的完成后复制方式独立实现。默认关闭，通过系统文件夹选择器保存目录授权；完成下载的原始 APK 可自动复制，已有或导入的原始包可主动保存，重签派生包不自动复制。应用库列表和文件卡片分别显示保存状态，支持取消及重试，副本失败不影响原始包安装。文件同名时核对内容并按需编号，不删除已完成的共享副本。临时文件清理同时核对本功能记录的 URI 与名称，避免中断恢复误删已重命名的成品；启动只读取本机偏好，目录验证按需进行。

所改 Dart 文件经 `fvm dart format` 格式化；`fvm flutter analyze --no-pub` 无问题，`fvm flutter build apk --debug --no-pub --target-platform android-arm64` 成功，`git diff --check` 及新增内容个人环境信息检查通过。新增 5 项回归用例，覆盖自动保存开关、失败重试、取消与删除互斥、中断恢复及删除原件保留副本；按项目约定未运行测试。未在模拟器或真机验证 SAF 选择、持久授权、文件复制或外部存储提供方行为，不将编译成功视为运行验证。本轮未修改参考项目或 Hub，未发布安装包。

## 2026-10-24 Android 下载目录与统一目录名

Android 在“设置 → 下载与安装 → 下载目录”提供独立页面，可确认选择应用内部存储或可用的应用专用外部存储，并可恢复默认或返回应用库查看文件。默认目录名统一为 `downloads`；桌面新安装及恢复默认使用系统下载目录中的同名子目录，已有目录和文件不搬迁。目录偏好兼容旧键并保留全部历史受管理根目录。外部导入的 APK 先暂存，按当前选择复制并持久化后才清理暂存副本；Android 安装、重签和 FileProvider 的许可范围只增加应用专用外部目录下的 `downloads`。

`fvm flutter analyze --no-pub`、15 项目录与 APK 导入回归、Android ARM64 Debug 和 instrumentation 构建、`git diff --check` 通过。回归覆盖旧偏好迁移、目录切换与恢复默认、任意共享路径拒绝、旧任务重试与删除、外部导入重启恢复与重复交接，以及历史保存失败保留暂存副本。

Android 13／API 33 ARM64 模拟器上的 4 项原生检查通过：外部目录 APK 读取、安装器文件交接及只读 URI 可读，内部原目录仍可用，目录外 APK 与摘要变化被拒绝。实际进入目录页切换到应用专用外部存储并冷启动后，通过外部 content URI 导入一份 459,397 字节的测试 APK，记录与文件位于新目录，本机包名和证书成功读取，可进入安装确认面板；暂存副本已清理，原有两份 FlClash 文件与记录仍保留。未继续安装测试 APK；本轮未重跑全部 Flutter 测试，也未运行 Windows、macOS 或 iOS 页面。

## 2026-10-24 独立版本 HTML 与设置回归

按用户要求，网站采集最近 5 个 GitHub 发布及其真实附件，通过独立 `/apps/{slug}/releases` HTML 供客户端按需解析；原详情页不添加版本资料或入口，版本页不进入 sitemap，HTML robots／Googlebot 及 HTTP X-Robots-Tag 标记 noindex、nofollow、noarchive。客户端下载保留原始文件地址和公开摘要，并沿统一来源选择使用 GH-Proxy；缺少资料与主动载入更多版本仍沿用公开 GitHub HTML。

`fvm flutter analyze --no-pub`、完整 `fvm flutter test --no-pub` 的 **556 项测试**、Android ARM64 Debug 构建和 `git diff --check` 通过。设置首页顺序、独立关于页、反馈文案、版本页解析与应用身份校验、来源隔离缓存、刷新和失败回退、已收录版本与资源选择均已纳入本次回归。

网站提交 `b7b2e8f4` 的[完整发布任务](https://github.com/QiuZhiFei/fanqiang/actions/runs/40008900151)成功，部署后确认应用目录修订 263，并同步静态镜像提交 `c5fd0dbe702d0483a0f55537d82f8ed3c6573713`。网站八组回归在本机及发布设备均通过。线上网站、Raw 镜像和 GH-Proxy 的 FlClash 独立版本 HTML 均返回 200，包含相同的 5 个版本、80 个真实附件和 80 份 SHA-256；网站 HTTP 与 HTML 不收录标记有效，详情 HTML／页面数据不包含新增版本历史，sitemap 无版本页。

Android 13／API 33 ARM64 模拟器安装本次 Debug APK 后，实际核对设置首页顺序、关于页、项目许可置顶和重启后保留 GH-Proxy 选择。下载面板默认推荐 v0.9.1 的 ARM64 APK，切换 v0.9.0 再返回 v0.9.1 正常；调试日志确认 `releases.catalog` 读取 5 个版本，初次选择及切换均未发出 GitHub Release HTML 请求。通过 GH-Proxy 完整下载 v0.9.1，共 **60,894,491 字节**；设备独立计算 SHA-256 为 `7a8aeedbe3c376b724a1f76521f5322df1da4bb8d8e09833a2fa804b2913ecc2`，与公开摘要及客户端校验记录一致。沿默认“华润赢安装”完成来源授权和系统最终确认，系统读取版本为 0.9.1、版本码 2026103702、包名 `com.follow.clash`，安装来源为华润赢，任务记录为已安装且可打开。

测试网络曾短暂无法解析 GH-Proxy，定位时仅给模拟器临时指定公共 DNS。恢复原 DNS 配置后，清除该应用的版本 HTML 缓存，重新联网读取 5 个版本，再通过 GH-Proxy 完整下载 v0.9.0 的 ARM64 APK，共 **61,435,621 字节**；设备独立 SHA-256 为 `ed06fb1ccf73156dbea07cf906b0ab2f2bececca29a510b288a5621868ff2bcf`，与公开摘要一致。下载期间的续传资料确认实际传输地址使用 `https://gh-proxy.com/https://github.com/...`，原始地址仍为官方 GitHub URL。两次均为完整文件验收；未逐个下载其他应用或其他平台安装包，本轮未执行“载入更多版本”的 GitHub 实网回退。

## 2026-10-24 反馈入口上移与高级设置

手机设置首页依次展示外观、应用目录、反馈、版本信息、关于华润赢和高级设置，桌面另保留下载目录入口。反馈在版本信息上方独立展示，关于与高级设置放在末尾；来源选择及状态移入“高级设置 → 内容来源”，首页不再展示网络分组或当前来源。来源继续默认自动并保留已有选择，高级设置沿用共用滚动标题、返回、安全区和本机偏好刷新。单独入口复用无分组标题的列表容器，保持 16 dp 分组底部间距。

所改 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 无问题，`git diff --check` 通过。按项目约定未运行测试，未构建或进行设备页面验证。

## 2026-10-24 纠错入口更名为反馈

客户端设置入口、阅读菜单和网页容器标题统一改为“反馈”，刷新提示和加载失败文案随标题同步；继续打开原有网站表单。同步现有用例中的文案与产品文档。

所改 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 无问题，`git diff --check` 通过。按项目约定未运行测试，未构建或进行设备页面验证。

## 2026-10-24 设置首页常用入口调整

当前版本、检查更新和更新日志恢复到设置首页的“版本信息”，纠错与关于入口归入“帮助与关于”。关于页保留隐私与许可、网站说明、网站与社区三组。设置首页分组底部间距由 22 dp 收紧为 16 dp，其他页面保持原有间距；版本操作及纠错网页继续复用原有流程，纠错导航用例同步恢复为从设置首页进入。

所改 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 无问题，`git diff --check` 通过。按项目约定未运行测试，未构建或安装客户端，未进行设备页面操作验证。

## 2026-10-24 独立关于页面

设置首页将版本、隐私许可、网站说明与社区反馈收拢为单个“关于华润赢”入口。独立页面按版本信息、隐私与许可、网站说明、联系与反馈分组，复用共用页面背景、安全区、滚动标题、返回与下拉刷新；网站隐私入口明确命名，客户端隐私和软件许可继续离线阅读。版本检查与更新日志复用已有组件，网站说明仍原生阅读，纠错仍使用应用内 WebView，社区链接仍交给系统浏览器。导航用例与文档中的入口路径同步调整。

所改 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 无问题，`git diff --check` 通过。按项目约定未运行测试，未构建或安装客户端，未进行设备页面操作验证。

## 2026-10-24 内容来源移入网络分组

设置中的“内容来源”移到独立的“网络”分组，应用目录分组保留平台与设备筛选重置。产品约定与功能、内容来源文档同步更新入口位置。

`fvm dart format lib/ui/settings.dart`、`fvm flutter analyze --no-pub` 和 `git diff --check` 通过。按项目约定未运行测试，未构建或安装客户端。

## 2026-10-24 内容来源统一选择

设置统一为自动、华润赢网站、GitHub 镜像、GH-Proxy 和 jsDelivr 镜像五个来源，移除独立加速入口、页面及选项分组。GitHub 镜像固定直连，GH-Proxy 固定代理内容、图片及后续应用内 GitHub 文件请求；其他选择下，GitHub 更新信息与文件下载自动回退。来源保存成功后同步配置内部传输服务、重载内容并使旧请求结果失效，已开始的下载保留开始时的线路。兼容读取旧组合，新保存的单一来源优先于旧偏好；刷新设置重新读取当前选择。

已对所改 Dart 文件执行 `fvm dart format`，`fvm flutter analyze --no-pub` 无问题，客户端与 Hub 的 `git diff --check` 通过。更新图片选择用例并补充旧偏好恢复、实际 HTML 传输地址、下载线路快照及刷新后单一选择优先的检查用例，按项目约定未运行测试；本轮未构建或安装客户端，未进行设备页面操作或真实网络回退验证。Hub 仅在已有 README 传输说明上同步统一选择规则，未修改更新 JSON、版本、渠道或发布指针。

## 2026-10-23 GitHub 镜像图片加速与线路展示

内容来源继续保留自动、网站、GitHub 镜像与 jsDelivr 四个选项。GitHub 镜像图片接入独立的加速设置，自动时跟随最近成功 Raw 线路并允许单张图片回退；固定来源和固定线路各自生效，官网、jsDelivr 及外部图片保持原传输方式。图片按实际 URL 分开缓存，切换设置后更新图片选择，加载结果不写入任何全局保持期。内容来源入口及详情页展示组合状态，例如“GitHub 镜像 · 经 GH-Proxy”。两项均为自动时继续沿网站、Raw 直连、GH-Proxy、jsDelivr 顺延，HTML 的 GitHub 两条线路仍共用 5 秒预算。

`fvm flutter analyze --no-pub` 与客户端、Hub 的 `git diff --check` 通过。补充图片回退顺序、固定模式组合、保持期不受图片影响及外部地址排除用例，按项目约定未运行测试、未编译或启动平台应用，未重新执行在线代理请求。Hub 本轮无新增修改，保留上一轮的 README 传输说明；更新 JSON、版本及发布指针均未变更。

## 2026-10-23 GitHub 文件加速

增加独立的“GitHub 加速”设置，支持自动、直连和 GH-Proxy。公开 Raw 文本与应用内文件下载分别保存两小时回退状态，支持重启沿用、到期重试及手动清除。模型与下载任务保留原始地址；没有预期摘要时跨线路重新下载，有摘要时继续执行 Range 和最终摘要校验，校验失败不记录回退成功。

本轮通过匿名 HTTP 请求核对服务范围：FlClash 的公开 Release 列表直连返回含版本条目的 HTML；GH-Proxy 对应列表返回自有脚本页面，版本详情和附件 HTML 返回 HTTP 403，因此这些页面继续直连。对公开 APK 和 Hub Raw 文件的 `bytes=0-1023` 请求均收到 HTTP 206 及对应 Content-Range，APK 前缀为 ZIP/APK 文件头。只读取了各 1 KiB，未下载完整安装包，未执行安装或声称测得 Android 网络性能。

`fvm flutter analyze --no-pub` 和两个仓库的 `git diff --check` 通过。已补充回退保持期、固定模式、取消、错误响应、跨来源续传和校验失败的回归用例，按本次项目约定未运行测试、未构建或运行平台应用。Hub 只同步传输方式说明，更新 JSON、渠道、发布指针及版本未改动。

## 2026-10-22 macOS 管理员权限按需申请

移除独立的管理员助手页面、设置入口及对应的状态、启用和停用通道。安装、卸载或客户端更新实际需要权限时，在当前操作中首次申请系统授权，后续持续复用，重启后保留；取消授权仍保留文件并允许重试。助手探测失败且尚未派发变更时，可在当前操作中重新确认授权修复，不自动重发结果未确认的安装或卸载。文档与异常提示同步取消跳转助手管理页的要求。

`fvm flutter analyze --no-pub`、16 项安装／卸载确认回归及 `python3 tool/check_admin_helper.py` 通过；macOS Debug 重新构建成功，应用包及内置助手严格签名校验通过。重新启动本轮 Debug 客户端，确认设置的“下载与安装”仅显示下载目录，已无管理员助手入口；`git diff --check` 通过。本轮未重新构建 Release、安装真实系统服务、输入管理员密码或执行真实提权及跨重启验证。下节为移除管理页之前的验证记录，其页面及 5 项页面测试已随本次交互调整删除。

## 2026-10-22 macOS 管理员助手持续复用

首次系统管理员授权改为安装 root 所有的 legacy launchd／XPC 助手，后续安装、卸载和 `/Applications` 内客户端更新复用。设置增加助手状态、启用、停用、后台项目与手动刷新；普通安装仍先尝试用户权限，已启用助手的卸载直接复用，避免回收界面再次按操作询问管理员权限。客户端更新成功后迁移客户端签名信任，常驻 root 代码保持首次授权版本。现有 ad-hoc 签名及未公证状态保持，未使用要求公证的 `SMAppService.daemon`。

生产 XPC 校验双方代码签名、实际连接用户及客户端进程，受限操作固定参数，不提供任意执行接口；事务锁保护启停与安装。文件读取、复制及检查工具降权，常驻进程通过 Security 与内核查询身份和运行状态，自身更新通过原用户 GUI 会话重新启动客户端。安装核心从命令入口拆到 `macos/Installer/InstallerOperations.swift`，既有检查脚本与构建同步编译共享实现。

本轮实际执行：

- `fvm flutter analyze --no-pub` 无问题；21 项管理员助手页面、卸载及安装确认回归通过，覆盖启用一次后刷新／重新激活、系统停用、取消与停用确认，以及既有安装／卸载边界。
- `python3 tool/check_admin_helper.py` 通过真实代码签名与生产 XPC 监听器的握手、双向签名拒绝、用户隔离、非客户端变更拒绝、普通权限启用拒绝、根信任路径及暂存目录边界检查；附带当前 Debug 应用路径执行时，真实运行客户端的动态代码身份与内核运行路径核对通过。
- `python3 tool/check_self_update.py` 的 9 项临时应用更新、重启、取消与拒绝检查通过；`python3 tool/check_installer.py` 的 9 项 ZIP／DMG 准备及安全拒绝检查、`python3 tool/check_installer_process.py` 的 5 项输出与超时检查通过。未使用 `--install-fixture`。
- macOS Debug 与 Release 构建、应用包与内置助手的深层严格签名检查、Xcode 工程格式及 `git diff --check` 通过；Release 主程序及助手均包含 arm64 和 x86_64。发现仅改动 Dart 的增量编译未刷新外层应用签名，已补充框架嵌入阶段的输出依赖；再次仅修改 Dart 并编译后，外层及嵌套签名均有效。在本机打开设置中的管理员助手页面，核对未启用状态、入口与手动刷新。

本轮未安装系统常驻服务、输入管理员密码、改动真实应用或重启系统；首次系统授权、真实 root 安装／卸载、跨重启复用和已授权服务中的自身更新信任迁移仍须实机验收。普通权限夹具与 XPC 检查不代表上述 root 路径已完成验收。客户端更新字段、版本、渠道和下载规则未变化；已联动读取 Hub 约定并核对工作区，Hub 无需修改且保持干净。

## 2026-10-21 v0.3.0 正式发布

正式标签 `v0.3.0` 指向 `1008d7dbd92a59139bcf30e3c6ba6bc4ee34d6d9`，包含 Android 服务链接内置网页、应用库文件明细闪烁修复、详情分享，以及 macOS／Windows 中文应用名和 Mac 首次打开提示。Hub 先提交对应版本日志，客户端匿名执行 `python3 tool/ci/release.py check-tag v0.3.0` 通过后才创建并推送标签。

[本次 Actions](https://github.com/huarunwin/huarunwin/actions/runs/39464940720) 的七个任务全部成功；CI 执行既有检查，32 项 Python 测试与 516 项 Flutter 测试通过，静态分析无问题，安装器检查通过。Android 应用及 instrumentation 源码编译通过，但没有运行设备 instrumentation；三种 ABI 的正式 APK 通过流水线的签名、应用身份、版本码与架构检查。两个 Mac 架构及两个 Windows 架构均完成构建和打包。

[Release](https://github.com/huarunwin/huarunwin/releases/tag/v0.3.0) 已公开，匿名完整下载 11 个附件：三份 APK、两份 DMG、四份 Windows 安装／便携包、Android 签名清单和 SHA-256 文件。附件集合、大小、全部十项摘要、Release 源码及构建记录、Hub 日志与发布正文一致。Android 签名清单中的证书延续 v0.2.0，三份 APK 的版本码均高于对应旧包。

两份 DMG 均通过镜像检查，只读挂载后确认应用包名为 `华润赢.app`，名称、显示名和可执行文件名均为“华润赢”，应用 ID、0.3.0 版本、目标架构与代码签名验证通过；检查后均已卸载镜像。两个 Windows 便携 ZIP 的 CRC、主程序 PE 架构、中文显示名及分享插件文件检查通过。

Hub 在上述下载核验后，将正式渠道发布指针从 `0.2.0` 推进到 `0.3.0`，测试渠道继续为 `null`；对应配置提交已可匿名读取。GitHub 的 Latest 发布页已指向 v0.3.0。

本轮未启动新发布包或执行真实覆盖更新、系统分享发送及第三方安装；上述检查不代替各平台设备验收。原始日志、下载附件与核对报告仅保存在忽略的 `build/v0.3.0-release/`，没有提交个人环境信息或凭据。

## 2026-10-21 Windows 中文应用名

Windows 原生窗口标题和程序描述改为“华润赢”；安装器应用名、开始菜单、可选桌面快捷方式及卸载列表同步使用中文。覆盖安装时清理旧版的 `HuarunWin.lnk` 入口，Inno 模板使用带 BOM 的 UTF-8 保存。保留可执行文件名、应用 ID、安装目录及数据目录／更新身份字段，避免名称调整影响既有设置、下载记录或旧客户端的更新包校验。Release 附件命名及 Hub 配置无需修改。

本轮仅修改显示名与对应文档，`git diff --check` 通过；按项目约定未运行测试、重新编译安装包或执行安装／卸载验收。新名称从后续构建生效，已下载和已发布的 v0.2.0 安装包保持原样。

## 2026-10-21 各平台详情分享入口

应用、VPS、机场和阅读详情的顶部操作统一接入 `ShareLinkButton`，原网页跳转图标改为分享图标，宽窄布局均提供入口；页面菜单中的“复制链接 / 分享”改为与实际操作一致的“复制链接”。新增 `share_plus` 13.3.1 及其平台接口，Android、iOS、macOS 与支持的 Windows 通过原生分享面板处理当前标题和完整链接，Apple 浮层使用按钮的实际屏幕位置。分享期间防止重复打开；取消不复制或发送。Linux、使用邮件回退的旧版 Windows 以及调用失败时，改为由用户明确选择复制链接，避免自动外跳。

`fvm flutter analyze --no-pub` 无问题，`fvm flutter build apk --debug --target-platform android-arm64 --no-pub`、`fvm flutter build macos --debug --no-pub` 与 `git diff --check` 通过。依赖解析仅新增上述两个包，自动生成的 macOS／Windows 原生插件注册文件同步更新。本轮未运行测试，未实测各系统的分享面板或执行实际发送，未编译 iOS、Windows 和 Linux。构建日志仅保存在忽略的 `build/detail-sharing/`，Hub 无需修改。

## 2026-10-21 Android 应用库文件明细闪烁

文件明细首次读取 APK 信息后，页面自动刷新会再次触发读取；原界面在等待期间隐藏已有信息，造成卡片高度与操作位置变化。现复用同一文件的本次运行展示快照，后台读取时保留已显示的包名、版本、实际大小和证书信息；路径、摘要或已知修改时间变化后重新读取，失败仍提供重试。展示快照不写入下载历史，安装前继续独立检查。

`fvm flutter analyze --no-pub` 无问题，`fvm flutter build apk --debug --target-platform android-arm64 --no-pub` 与 `git diff --check` 通过。Android 13／API 33 arm64 模拟器中，以独立包名运行生产入口，通过系统文件选择器导入自制单文件 APK，检查从应用库进入明细、返回重进及下拉刷新。已有包信息在进入和刷新期间保持显示，观察到的卡片及操作位置稳定，刷新完成后指示动画结束。

因模拟器原有应用与本地调试包签名不同，本轮未覆盖原有应用；核对前后其下载历史内容一致。临时应用与设备上的本轮文件已清理，截图、录屏及构建日志仅存于忽略的 `build/android-library-flicker/`。本轮未运行自动化测试，未验证用户真机、被导入 APK 的安装／重签、读取失败场景或其他平台。Hub 无需修改。

## 2026-10-20 macOS 首次打开提示

README 与自动 Release 正文增加“应用已损坏／无法验证开发者”的处理说明，包含当前签名与公证状态、针对具体应用的隔离标记命令、实际路径与权限提示，以及系统“仍要打开”入口。自动正文仅在包含 macOS DMG 时展示此段，中文名新构建使用 `华润赢.app`，同时说明旧包名的路径。

已在线补充 [v0.2.0 Release](https://github.com/huarunwin/huarunwin/releases/tag/v0.2.0) 的说明，命令按此前核验的真实包名使用 `HuarunWin.app`；写入后回读确认正文一致，附件、标签与发布属性保持原值。Python 语法解析、正文生成预览及 `git diff --check` 通过；本轮未运行测试、重新打包或执行隔离标记移除命令。Hub 无需修改，正文前后快照仅保存在忽略的 `build/release-note-check/`。

## 2026-10-20 macOS 中文应用名

macOS 产品名改为“华润赢”，同步 Xcode 产品引用、Scheme、测试宿主路径与 DMG 打包路径。新应用包为 `华润赢.app`，DMG 挂载卷名同为“华润赢”；Bundle ID 与 Release 附件命名规则保持原有约定，已联动检查 Hub，无需修改其配置。

使用项目固定的 Flutter 3.47.6，按 CI 的 arm64 架构参数执行 `fvm flutter build macos --release --no-pub` 成功，并通过生产脚本 `tool/ci/package_macos.sh` 生成本地核对用 DMG。主程序与安装助手均为 arm64，应用签名检查和 `hdiutil verify` 通过。只读挂载后确认镜像包含 `华润赢.app` 与 `/Applications` 快捷入口；`CFBundleName`、`CFBundleDisplayName`、`CFBundleExecutable`、Foundation 读取的显示名称／本地化名称及卷名均为“华润赢”，检查后已卸载镜像。

Plist／Xcode 项目、Scheme XML、打包脚本语法及 `git diff --check` 通过。本轮未运行测试，未验收 Intel 构建、应用启动或安装／自身更新流程，未发布或替换已有 Release。核对报告与构建日志仅保存在忽略的 `build/macos-name-check/`。

## 2026-10-20 Windows 本机运行与回归

按用户要求，以 `main` 的 `6557f03` 为基线，使用项目固定的 Flutter 3.47.6 编译、运行并测试 Windows Release。完整运行目录更新至当前用户的 `%LOCALAPPDATA%\Programs\HuarunWin`，24 个安装文件的 SHA-256 与最终构建逐项一致，包含本轮修复后的更新脚本。本轮提交仅包含客户端修复、回归工具与验证记录，没有修改依赖版本、网站或 Hub。

实测发现并修复：

- Windows 自更新在严格模式下读取文件的 `Parent` 属性失败，正常安装包也无法准备；文件改为读取 `Directory`，目录继续读取 `Parent`。
- 从 PowerShell 7 启动客户端时继承的模块搜索路径会影响 Windows PowerShell 的摘要等命令；更新脚本改为显式从本进程的系统模块目录加载所需模块。
- 更新时 `Move-Item` 遇到被占用的目录子文件可能已经移动部分内容，再失败便无法完整回滚；同卷替换及回滚改用文件／目录的原子重命名。
- 应用及 VPS／机场窄屏详情的按钮样式合并顺序错误，实心品牌色和字号被通用样式覆盖；调整合并顺序，保留宽屏中性胶囊、窄屏品牌色及加载时的颜色。

最终检查结果：

- `fvm flutter analyze --no-pub`：无问题；`fvm flutter test --no-pub --reporter expanded`：489 项通过、23 项按平台／权限条件跳过，无失败。跳过项不计为通过，涉及其他平台行为、POSIX 权限或本机未授予的符号链接权限。详情专项 12 项通过，覆盖宽窄切换、深浅主题、大字号、主按钮颜色及返回交互。
- `python -m unittest discover -s tool/ci -p 'test_*.py'`：23 项通过；MSVC C++17 重新编译并执行 `test/windows_package_file_test.cpp`：14 项原生路径检查通过，涵盖实际重定向、中文／空格／特殊字符及不支持路径拒绝。
- 新增 `python tool/check_windows_self_update.py`：Windows 自带的 Windows PowerShell 实际执行生产更新脚本，8 项通过。正常 ZIP 替换用例检查准备、退出前不替换、备份及实际重启；另有取消、摘要不符、版本不符、结构缺失、路径穿越，以及目录子文件／运行库占用的两个独立保留与回滚用例。此工具只操作自制无窗口程序，不替换日常客户端。
- 生产仓库与 DOM 解析器重新读取 34 个真实公开 HTML 页面通过，覆盖统一应用目录、四类详情、公开栏目、代表性阅读／服务详情及分页；当次首页 214 个条目，仅作观察，不写为固定验收数量。
- 最终 `fvm flutter build windows --release --no-pub` 成功，安装后再次冷启动、载入目录并打开窄屏详情，实心蓝色按钮已实际确认；Dart 格式检查、Python 语法检查及 `git diff --check` 通过。

提交前已整合远端 `08a73a6`，合并后的 Windows 原生更新工具 8 项复验通过；其余检查对应前述基线与本轮修复，未在整合后重复执行。

Windows 界面实测覆盖应用库恢复历史、搜索、筛选与明细、资源管理器正确定位原安装包、VPS 内存筛选、机场目录、独立下载目录页与原生选择器取消、深色切换及恢复、离线隐私与软件许可正文、手动检查更新和纠错 WebView 加载／刷新／返回。约 500 dp 窗口已检查单列目录、底部五项导航、隐藏刷新、详情布局及页签状态保留；使用纠错网页后再次关闭并启动客户端成功，没有提交真实纠错、登录或购买。

GitHub 真实版本与附件 HTML 可加载，版本取消和资源选择不提前创建任务；最终确认后跳转同一个应用库的下载任务筛选。实际下载 v2rayN ZIP，取消、重试及再次取消成功；未执行该第三方软件。导入仅含文本的自制 ZIP，受管理副本与源文件摘要一致，系统资源管理器可浏览压缩包内容，客户端保留“已交给系统／结果未确认”。临时 ZIP 与网络下载任务通过生产管理器清理，逐项核对原有两条下载及文件内容不变，偏好文件与本轮开始前一致。

本轮没有验收 MSIX、自更新 EXE／MSI 安装器内部流程、UAC、Authenticode 签名升级或任意第三方安装器。Hub 两个渠道仍未发布，Windows 原生临时程序替换成功不等于公开安装包在线端到端升级已完成。首次关闭构建目录测试程序时曾观察到无主窗口的残留进程并终止该自启动进程以完成构建；安装版的普通关闭及使用纠错网页后的关闭复测未再出现，尚不能断言该偶发情况的原因。Android、macOS、Linux 的本轮设备运行不在此次 Windows 验证范围内。原始日志与本机证据仅保存在忽略的 `build/windows-validation-20261020/`，不原样提交。

## 先前验证记录

2026-10-20 应用库独立导航调整：窄屏导航改为应用、应用库、VPS、机场和设置；桌面侧栏在应用分组后增加同级应用库，非窄屏 iOS 在发现后增加应用库。设置移除重复入口，进行中的任务数量移至导航入口。应用库按需创建，切换保留搜索、筛选、排序和滚动位置，重新进入刷新本机与文件状态，隐藏时停止继续派发版本检查。目录、详情及栏目中的下载统一回到同一个应用库的下载任务筛选，清空旧搜索并回到顶部。对应既有导航断言已调整，`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。本次按项目默认约定未运行测试或平台构建，下一条的平台实测发生在独立导航调整之前，不作为本次导航的运行验证。

2026-10-20 应用库本机验证：使用项目固定的 Flutter 3.47.6，macOS Debug 与 Android Debug 均构建并运行。`fvm flutter analyze --no-pub` 无问题，应用库、Android 导航、安装包列表、页面滚动及主界面相关的 38 项 Flutter 测试通过；`git diff --check` 通过。

macOS 实际联网读取目录并查询本机应用，检查已安装与可更新筛选、名称搜索与清空、名称排序，以及宽窗口和小于 600 dp 的窄窗口布局。当次识别 5 个目录内已安装应用，其中 3 个有可比较的新版本；数量仅为当次环境的观察结果。导入自制纯文本 ZIP 后，应用库将其显示为独立待安装条目，可进入文件详情；临时移走文件后刷新会隐藏安装与查看文件入口，恢复文件后刷新会恢复入口。测试下载记录和受管理 ZIP 已通过界面删除，原有应用保留。

Android 13／API 33 ARM64 模拟器使用临时 Flutter 集成测试入口运行生产页面与真实原生通道，1 项端到端用例通过。测试目录与公开版本由固定样本提供，系统中安装自制 1.0 APK，再以自制 2.0 APK 验证本机真实包名、版本和签名读取、更新识别、全部／可更新／已安装／待安装／下载任务筛选、安装包文件名搜索、文件详情、安装方式面板取消、排序、下拉刷新、网络失败保留已安装条目及重试、重新激活检查，以及文件丢失后保留本机应用和更新入口。集成测试未模拟安装通道返回值；版本详情与断网由受控仓库替身提供，不能据此声称 Android 真实网站请求或系统安装确认已完整验收。临时入口、集成测试依赖、APK 和测试应用均已清理，恢复普通 Android Debug 构建。

本轮未发现需要修改的产品问题。未执行第三方应用更新、实际 APK 覆盖安装、批量下载、密钥创建或重签；多份安装身份与独立 APK 归组、文件时间排序和最多 4 份详情 HTML 的并发限制由 Flutter 测试覆盖，未重新验收全部原生安装流程。

2026-10-19 GitHub Actions 托管 runner 迁移：macOS Universal 构建改用标准 `macos-15`，新增 Homebrew 安装 FVM 的步骤，Flutter 继续读取 `.fvmrc`；Release 发布改用 `ubuntu-24.04`。移除自托管 runner 安装脚本与专用标签配置，同步发布说明和项目约定。工作流 YAML、构建与发布脚本的 Python 语法解析及 `git diff --check` 通过。本轮未运行测试、平台构建或云端工作流，未停用或卸载现有机器上的 runner 服务；实际托管环境构建与发布仍待推送后验证。

2026-10-19 Windows 全量回归：拉取 `origin/main`，基线为 `0ca79b6`。使用 Flutter 3.47.6／Dart 3.13.5 在 Windows 11 x64 编译 Release，将完整运行目录安装到当前用户的 `%LOCALAPPDATA%\Programs\HuarunWin`，并创建“华润赢”开始菜单快捷方式。没有改动依赖锁文件或参考项目。

本轮修复目录初次加载／重定向时重新创建目录组件、丢失筛选与搜索状态的问题；修复窄窗口滚动时无条件清除焦点导致详情 Esc 失效的问题；修复 VPS／机场详情从正文搜索结果跳转后仍由输入框持有焦点、Esc 无法返回的问题。新增和扩展对应回归，保留弹层优先关闭的行为。原有测试中已过时的导航、即时筛选、刷新按钮和本机应用按钮断言按当前产品约定更新；组件测试使用确定的原生应用清单替身，安装通道专项测试仍可提供各自的返回值。

`fvm flutter analyze --no-pub` 无问题，`fvm flutter test --no-pub` 全量 425 项通过、21 项跳过；跳过项涉及非本机的 Mac 安装／路径行为、POSIX 权限和需要 Windows 特权的符号链接。14 项 MSVC C++17 原生路径检查、12 项 Python 发布逻辑测试通过。通过生产仓库及 DOM 解析器获取 34 个真实公开 HTML 页面，涵盖统一应用目录、四类详情、所有公开栏目、代表性阅读／服务详情和公开分页，均无失败；当时首页读取 213 个条目，数量不作为固定断言。请求没有使用网站或 GitHub JSON API。

安装后的界面已检查四类应用切换、详情加载／刷新、GitHub 历史版本与资源选择及取消、下载历史／刷新／资源管理器定位、VPS 筛选与详情、机场网格／列表、动态与人物阅读、正文查找与锚点、深浅主题切换和许可列表／正文。约 500 dp 窗口已检查底部导航、类型菜单、详情滚动和 Esc 返回。包含最后一次焦点修复的 Release 已重新安装，实际复测 VPS 正文搜索、跳转及 Esc 返回目录成功，安装文件摘要与构建产物一致。系统 EXE／MSI 交接实测和临时产物清理详见下一条 Windows 下载管理记录；原有第三方安装包与记录保留。

本轮仅完成 Windows 构建和运行验证。21 个跳过用例不计为通过；Android APK 修改／重签、macOS 安装助手和 Linux 原生安装仍需各自设备验收。Windows／Linux 纠错 WebView 继续按现有设计显示平台不支持说明，没有提交反馈、登录或购买。MSIX、第三方安装器内部流程及 UAC 确认仍未实测；不能据此宣称全部平台或任意外部安装包均无问题。

2026-10-19 Windows 下载管理：在 Windows 11 x64、Flutter 3.47.6 上复现从打包桌面环境启动后，安装器找不到下载包、资源管理器提示“位置不可用”。文件实际位于 Windows 重定向后的 LocalCache，外部程序收到的却是 AppData 逻辑路径。原生层改为通过文件句柄解析真实本地路径后再交接，保留原有路径限制和下载记录。

Release 构建、静态分析、14 项原生路径检查及 25 项相关 Flutter 回归通过；12 项不适用于本机的测试跳过。路径检查覆盖实际重定向、普通文件、中文／空格／特殊字符及不支持路径拒绝。更新下载页过时的窄屏刷新和返回按钮断言，并覆盖 Windows 与 Mac 的窄屏／宽屏刷新。原生路径检查源码在 `test/windows_package_file_test.cpp`，需 MSVC C++17；参数依次为待检查文件的逻辑路径、独立确认的物理路径和空测试目录。

界面实测“查看文件”已打开原有 Clash Verge Rev 安装包所在目录并选中文件；导入自制中文名称 EXE 后，点击“使用系统安装器”实际启动测试程序，确认独立启动标记，客户端保留“已交给系统／结果未确认”。MSI 界面交接已调用 Windows Installer；后续界面自动化无法激活窗口，改为编译调用同一生产 `Handle` 方法，使用重定向路径完成自制普通用户 MSI 的实际安装与文件定位，安装标记和 Windows Installer 成功日志均已核实。临时 MSI 已卸载，测试下载记录及受管理文件已清理，原有下载保留。未安装第三方应用，未验证 MSIX、第三方安装器内部流程或 UAC 确认。

2026-10-18 安装流程改进：静态分析、260 项 Flutter 测试、18 项原生安装检查及 5 项子进程检查通过，macOS Release 构建成功。Mac 实际验证自制 ZIP 导入、解压阶段反馈、普通权限安装与签名信息，以及无载荷 PKG 打开系统安装器后仍为“已交给系统”、刷新不误报成功；测试记录、安装包与自制应用均已清理。下载排队与取消、SHA-256 不一致及安装前变更、中断恢复、开发者变化确认由自动化测试覆盖。管理员授权弹窗与提权安装、真实 Developer ID 变化、Intel 实机及其他平台本轮尚未实测。

```sh
fvm flutter analyze
fvm flutter test
python3 tool/check_installer.py
python3 tool/check_installer_process.py
# 可选：普通权限安装唯一命名的自制测试应用，验证后清理；不使用 sudo
python3 tool/check_installer.py --install-fixture
```

2026-10-16：

- analyze 无问题，13 项 Flutter 测试通过，覆盖 HTML、元信息容错、缓存保护、下载成功／取消／重试／不完整响应／重启恢复，以及桌面到手机布局切换。
- macOS Debug、Release 构建通过；实际联网加载 167 款应用，验证搜索、详情、版本、收藏、主题和下载管理页面。数量为当时线上观察值。
- macOS Release 已验证窄窗口切换为底部导航和单列布局，重启后缓存、收藏和主题保留。
- iOS 模拟器无签名构建通过，产物为 `build/ios/iphonesimulator/Runner.app`；尚未进行 iPhone 真机测试。
- 原生 DMG／ZIP 预处理、架构验证、越界路径／包外链接／多应用包拒绝测试通过。
- 自制测试应用的普通权限安装、递归移除隔离属性、拒绝覆盖均通过，测试应用已清理。未安装或运行第三方应用。
- 管理员授权弹窗和提权安装、Intel Mac 实机运行尚未验证。
- Android SDK 许可状态在本机未就绪，未接受许可或宣称 Android 构建通过；Windows、Linux 尚未构建运行。

### Mac 下载流程更新

2026-10-17 验证：

- 新增 GitHub 真实发布 HTML、折叠附件 HTML、架构匹配、App Store 链接与删除任务测试，目前共 21 项测试通过。
- 静态分析及 macOS Release 构建通过；下载取消、重试、删除后的文件及历史清理、安装中禁止删除、拒绝删除托管目录外文件均有测试覆盖。
- 已在运行的客户端验证 Shadowrocket 下载按钮打开系统 App Store 产品页；FlClash 自动选择 ARM64 DMG，显示真实网络进度，取消、重试、下载完成、安装确认入口和删除均正常。删除后检查任务索引和安装包已清理。本轮未执行第三方应用安装。

### 平台下载行为验证（2026-10-17）

- 静态分析及 78 项回归测试通过，覆盖同平台／“全部”直接获取、跨平台弹窗、列表到详情的平台传递、取消、Windows 链接与 GitHub 多平台附件解析、异平台 ZIP 禁止 Mac 安装。
- macOS Release 与 iOS Simulator 无签名构建通过。Mac 实际确认 Windows Tab 下卡片和详情均先选择平台，选择 Windows 后只展示其 x64／ARM64 EXE，取消正常。本轮未下载或安装第三方应用，未进行 iOS 手动界面验收。
- 选择弹窗调整后，静态分析及 79 项回归测试通过，macOS Release 重新构建通过。实际检查平台与安装包的右侧勾选切换、取消，以及确认平台后进入安装包选择；安装包确认后才创建下载任务由测试覆盖。本次未下载或安装第三方应用，未重新构建 iOS。

### macOS 渲染

参考项目记录了 Flutter 3.47.6 的 Intel Impeller 闪烁及窗口尺寸变化问题。本项目设置 `FLTEnableImpeller = false`，第一版 macOS 使用 Skia，没有复制参考项目的引擎补丁。SDK 升级后再评估恢复 Impeller，Intel 仍需单独实机验收。

macOS 窗口隐藏系统标题并将标题栏设为透明，内容延伸到窗口顶部，不再显示独立的白色标题条。保留系统关闭／最小化／全屏按钮，顶部 32 dp 原生区域支持拖动和双击缩放；`lib/ui/mac_window.dart` 为详情和窄窗口提供同高避让，桌面主界面继续延伸至顶部。

2026-10-17 窗口调整验证：静态分析、68 项回归测试和 macOS Release 构建通过。实际启动检查了浅色／深色顶部融合、详情页返回、窄窗口布局、顶部拖动与双击缩放，并恢复系统主题及桌面窗口尺寸。

### 公开栏目扩展验证（2026-10-17）

- 静态分析通过，68 项测试通过，包含原有目录／下载回归、36 份线上公开 HTML 整理样本中的原生页面解析、链接参数、报价与未知值、缓存损坏保护、前后页合并、筛选、正文及表格查找、展开定位。
- 人物小传、应用纪事、独家文章、协议推荐、机场套餐均完成 390×844 手机与 1240×900 桌面布局测试，覆盖浅色／深色；手机“栏目”导航有组件测试。
- macOS Release 与 iOS Simulator 无签名构建通过。最终产物分别为 `build/macos/Build/Products/Release/HuarunWin.app` 和 `build/ios/iphonesimulator/Runner.app`。
- Mac 实际联网验证 VPS 筛选与详情、人物列表／小传、章节定位、人物动态到完整动态的导航。VPS 公开分页当次合并取得 642 个唯一条目，跨页搜索正常；这是该次公开分页的观察结果，不代表网站额外 JS 数据文件的总量，不写入业务规则。
- 本次没有更改网站、提交反馈／投票、购买服务或安装第三方应用；原生安装助手未修改，前轮安装验证范围继续适用。账号与网站专有动态交互仍通过系统浏览器完成，Android／Windows／Linux 不列为本轮构建通过的平台。

### 应用详情改版验证（2026-10-17）

- 详情采用 App Store 信息结构，保留网站公开事实及现有下载、安装流程；不补造评分、排名或本机更新状态。
- 静态分析、现有 68 项回归测试、macOS Release 与 iOS Simulator 无签名构建均通过。
- Mac 实际检查了桌面／窄窗口、浅色／深色布局、更新说明展开收起、截图切换及大图预览关闭，已恢复系统主题和桌面窗口尺寸。本轮未重新执行商店跳转或第三方下载安装，也未进行 iOS 手动界面验收。

### 应用目录筛选验证（2026-10-17）

- 静态分析和 89 项测试通过。新增覆盖价格与代码状态语义、缺失统计与已知零值、多内核分类、组合筛选、稳定排序、分类缓存隔离与回退、版本日期请求的并发上限／停止／重试，以及手机弹窗取消／确认和视图选择保存。
- macOS Release 构建通过。实际联网检查了内核分类、开源与免费组合、近 7 日新增 Star 排序、评分数排序、网格／列表切换及单条结果的版本日期按需加载。
- 手机布局与筛选弹窗通过组件测试；本轮未重新编译 iOS，未下载或安装第三方应用，也未修改参考网站。

### 目录筛选区视觉整理（2026-10-17）

- 平台改为下划线页签；桌面内核、代码状态、价格改为带当前值的下拉菜单，菜单以右侧勾选表示选中。排序菜单在左，结果数量与网格／列表分段切换在右，手机筛选继续确认后生效。
- 静态分析、16 项相关回归测试和 macOS Release 构建通过。Mac 实际检查了浅色／深色、桌面／较窄桌面／460 dp 窄窗口、平台与内核组合筛选、重置和手机筛选弹窗；390 dp 手机布局及取消／确认行为由组件测试覆盖。已恢复系统主题和桌面窗口，本轮未重新构建 iOS。

### FlClash 视觉对齐（2026-10-17）

- 参考当前 FlClash 的表面层级、平台分组和分段控件，独立实现中性灰背景、主题色实心选中态、连续曲率的圆润搜索／筛选按钮及菜单浮层；保留华润赢图标和 Logo 蓝色品牌色。
- 保留目录的三层结构，平台横向溢出时增加“全部平台”菜单，选择后自动滚动至当前平台；网格／列表切换与手机筛选弹窗采用一致的实心选中态。所有筛选与下载行为继续沿用现有流程。
- 静态分析及 90 项测试通过，新增覆盖隐藏平台选择、自动露出与窗口缩放后的重置；浮层和无障碍微调后，7 项目录测试再次通过。macOS Release 构建及实际浅色／深色、桌面／窄窗口、菜单与选中项检查通过。本轮未构建 iOS，未修改 FlClash 源码。

### 机场首页视觉对齐（2026-10-17）

- 机场首页采用“发现应用”的标题、圆润搜索框、下拉筛选、排序与网格／列表工具栏，所有控件随目录滚动。Mac／Windows／Linux 窄窗口继续保留付款周期、月流量和付款金额菜单，缩小水平留白，长选项可悬停查看全文，大字体下可换行。卡片分为名称与付款周期、流量／速度／设备数、付款金额与购买操作；深色主题为透明 Logo 提供浅色底。
- 已载入数量合并到结果栏，筛选后显示匹配数／已载入总数，搜索框保留范围提示；不再单独占一行显示页数和重复说明，“载入全部页”移到列表底部。保留公开 HTML 分页、刷新、资料链接及原始购买地址。月流量与套餐总量分开处理，付款金额不折算为月价；手机筛选先暂存，取消不应用、确认后应用。
- 静态分析与 94 项全量测试通过；购买按钮对齐后 11 项相关测试再次通过，图标底色调整后 3 项机场测试再次通过。覆盖分页搜索、金额边界校验、购买链接参数、手机取消／确认、标题滚动、卡片按需构建，以及 320／390／940／1240 dp 下两种视图的布局。
- macOS Release 构建通过，实际检查了桌面／窄窗口、浅色／深色、付款周期筛选、排序菜单、视图切换、手机筛选取消及公开分页加载。未购买服务，本轮未重新构建 iOS。

2026-10-17 机场切换修复：从首帧开始保持机场目录布局，加载中不显示零条或无结果；有效的已解析页面可直接恢复，手动刷新失败保留内容。内存最多保存 24 页，沿用 30 分钟有效期，不延长过期数据的更新时间。静态分析、114 项全量测试及 macOS Release 构建通过，Mac 实际检查首次进入与首页往返切换；首帧、慢加载、错误重试、刷新保留与详情路由由组件测试覆盖。本轮未重新构建 iOS。

2026-10-17 机场窄窗口筛选：静态分析、25 项目录与导航相关测试及 macOS Release 构建通过。Mac 实测 460 dp 下的三个下拉菜单、长流量选项与重置；三种桌面平台的组合筛选、缩放保持、大字体换行、自定义金额取消／确认及 Android／iOS 手机筛选由组件测试覆盖。本轮未编译 Windows／Linux，未重新构建 iOS。

### VPS 目录视觉对齐（2026-10-17）

- VPS 与机场共用目录布局，标题、搜索、桌面下拉筛选及结果／排序／网格与列表工具栏随内容滚动；“载入全部页”置于底部，首次进入保持目录结构，有效缓存直接恢复，刷新失败保留内容。
- 支持已载入套餐的厂商、地区、付款周期、公开网络标记、最低内存与人民币参考价格组合筛选，以及参考价／内存排序。桌面窄窗口保留紧凑菜单并按需换行，长选项可悬停查看全文；手机筛选和自定义金额都确认后生效，取消不应用。
- 卡片区分套餐身份、硬件与网络规格、原币官方报价和人民币参考价，保留原付款周期、未知数值与购买参数；不将套餐总流量当作月流量。公开分类合并到“分类目录”，厂商／地区／专题及套餐详情继续原生打开。
- 静态分析与 133 项全量测试通过，覆盖机场共用组件回归、VPS 分页搜索、筛选组合、未知值、报价与购买参数、手机取消／确认、首帧／缓存／错误重试，以及 320／390／460／940／1240 dp 的两种视图和大字体布局；分类菜单并入桌面筛选区后，静态分析与 29 项相关测试再次通过。
- macOS Release 构建通过，实际检查桌面网格／列表、460 dp 紧凑菜单、厂商与参考价格组合筛选、重置、原生套餐详情及机场页面回归。已恢复桌面宽度并停留在 VPS 目录。本轮手机行为由组件测试覆盖，未重新编译 iOS／Android／Windows／Linux。

2026-10-17 刷新反馈调整：应用首页、VPS／机场及其他公开栏目页在刷新按钮内显示加载动画，不再为普通刷新显示横向进度条；加载时按钮保持原尺寸并禁止重复请求，成功或失败后恢复，原有内容继续保留。跨页载入与版本日期收集仍有独立进度提示。静态分析、46 项相关测试及 macOS Release 构建通过；Mac 实测 VPS 刷新时的按钮动画、内容保留与结束后恢复。

### 统一应用类型（2026-10-17）

- 跟随网站的类型标记，将客户端、服务端、订阅工具和规则配置合并到“发现应用”，保留既有详情地址、官方入口和原生关联阅读。类型与 slug 共同隔离目录身份、详情缓存及更新日期；旧客户端缓存和下载记录兼容。
- 增加类型筛选，移除重复栏目入口；运行环境、运行方式及适配对象不参与客户端平台／内核／代码状态／价格筛选。其他类型的精确 GitHub 统计参与热度排序，版本、脚本版本和配置快照分别展示。
- 静态分析和 102 项测试通过，新增覆盖真实四类 HTML、同 slug 条目与缓存隔离、筛选语义、缺失／零值、版本日期与核验日期区分、官方入口、跨栏目详情跳转，以及手机类型筛选取消／确认。macOS Release 构建通过。
- Mac 实际加载当前 211 个条目并检查类型菜单、服务端／订阅工具／规则目录和详情；数量仅为当次线上观察值。服务端提供官方文档，Tower 保留商店入口，规则保留使用文档与配置快照。本轮未重新构建 iOS，未执行第三方下载或安装。

2026-10-17 窄窗口筛选验证：静态分析、118 项测试及 macOS Release 构建通过。Mac 实测 460 dp 窄窗口的四个菜单、长选项与重置；Mac／Windows／Linux 窄布局、窗口缩放、大字体换行及手机取消／确认由组件测试覆盖。Windows／Linux 本轮未编译，iOS 本轮未重新构建。

2026-10-17 应用类型侧栏调整：四类展开在“应用”下方，主区域移除重复类型菜单。静态分析、33 项相关测试和 macOS Release 构建通过；Mac 实测四类切换、全部应用入口以及 800 dp 窄窗口恢复类型菜单并保留选择。测试另覆盖选中状态、下载导航返回、重置保留类型、矮窗口大字体侧栏滚动及手机取消／确认。本轮未重新构建其他平台。

2026-10-17 侧栏栏目聚合：次要栏目归入三个可展开分组，保留所有公开入口。静态分析、20 项导航与类型相关测试及 macOS Release 构建通过；Mac 实测默认紧凑布局、分组互斥展开、原生纪事跳转、收起后内容与高亮保留，以及网站说明四个入口。矮窗口和大字体由组件测试覆盖，未重新构建其他平台。

2026-10-17 侧栏视觉更新：已核对 FlClash 远端 dev 与本地均为 `a8655b0809085905da71fad1d323fc1f34879e79`，独立实现紧凑侧栏及图标栏。静态分析、34 项相关测试和 macOS Release 构建通过；Mac 实测折叠、应用类型切换、分组自动展开、滚动与固定底部入口、偏好恢复及 Tab／Enter 操作。深浅色、图标栏和手机布局另做渲染检查。完整文字不弹重复提示，截断与图标模式保留提示；隔离导航语义节点后，原先滚动再切组的 Mac 无障碍树读取崩溃路径连续复测未再出现。本轮未重新构建其他平台。

### 设置与辅助页面视觉统一（2026-10-17）

- 参考 FlClash dev `a8655b0809085905da71fad1d323fc1f34879e79` 的灰阶分层、分组列表和主题预览，独立实现设置页、下载管理与手机栏目总览。统一连续曲率、图标底、字体、内缩分隔线、紧凑按钮及空状态；阅读页引用、代码和折叠区也使用相同的层次。
- 平台、安装包、安装和删除确认弹窗统一并排操作按钮；保留原下载、安装与授权流程。普通栏目筛选取消不应用、确认后生效。账号、纠错、Telegram、隐私和许可入口继续保留。
- 静态分析与 138 项全量测试通过，新增覆盖大字体下的主题与安装偏好持久化、许可入口及普通栏目筛选取消／确认。桌面／390 dp 手机的浅深色、下载状态与安装确认另做渲染检查。
- macOS Release 构建通过，实际检查桌面／460 dp 窄窗口、深浅色即时切换、社区与许可入口、原生阅读页搜索及正文定位、栏目分组和下载空状态。安装偏好使用可读出开关状态的原生语义，并补充语义回归。窗口已恢复桌面尺寸与原有浅色偏好。本轮未下载或安装第三方应用，未重新构建其他平台。

2026-10-17 应用分组折叠：侧栏“应用”默认展开，点击标题只展开／收起，不改变当前分类、搜索或筛选；与其他分组互斥展开，收起时保留选中提示，组内增加“全部应用”入口。静态分析、35 项相关测试及 macOS Release 构建通过；Mac 实测默认展开、反复折叠、服务端内容保留、分组互斥与全部应用导航。图标栏重新展开和筛选保留由组件测试覆盖。本轮未重新构建其他平台。

2026-10-17 分组进入行为统一：从其他页面点击收起的分组，展开并选中、展示第一项；当前分组内收起或重新展开继续保留原子项及筛选。静态分析、36 项相关测试和 macOS Release 构建通过，覆盖全部四个分组、跨组互斥、返回首项、当前页面保留，以及图标栏自动展开；Mac 实测全部应用、生态动态、应用纪事与关于网站的默认进入。本轮未重新构建其他平台。

2026-10-17 全页面顶部滚动统一：普通栏目与阅读页将标题、搜索、分类和结果工具栏合入同一纵向滚动区；应用详情与单独打开的下载页移除固定标题栏，返回及顶部操作随内容滚动。设置、下载、栏目总览继续采用滚动标题，许可列表与完整正文也改为相同行为，许可内容仍来自 Flutter 的应用内许可注册表。目录保留按需构建，正文查找与折叠锚点定位继续可用。

静态分析、150 项全量测试及 macOS Release 构建通过，新增覆盖桌面／390 dp 手机的顶部划走、返回顶部后搜索、详情快捷键、下载列表、设置／栏目总览及许可阅读返回。Mac 实测纪事与应用详情的桌面／460 dp 窄窗口，以及动态、设置和许可页面的桌面布局，标题与控件可全部划走，侧栏／底部导航保持固定，详情页 Esc 返回正常。窗口已恢复桌面尺寸并停留在应用纪事顶部；本轮未下载安装第三方应用，未重新构建其他平台。

2026-10-17 本地安装包导入修复：`file_picker_darwin` 在未启用 App Sandbox 的构建中仍检查用户所选文件权限，原先缺失声明导致文件窗口打开前报错。Debug／Profile 与 Release 均补齐只读声明，导入改用单文件选择，并区分选择窗口、权限配置和文件复制失败，取消选择不创建任务。

静态分析、11 项导入与下载相关测试及 macOS Release 构建通过。Mac 实测文件窗口打开、自建无可执行内容的 ZIP 导入、托管副本字节一致及历史保存；测试文件与记录已清理。本轮未执行安装，未重新构建其他平台。

2026-10-17 下载隔离处理默认化：安装确认和偏好设置移除对应开关，不再读取旧版偏好；普通安装与管理员授权后的重试统一处理本次安装应用的隔离属性。保留安装确认、应用结构与实际架构检查、同名应用保护及按需系统授权。

静态分析、23 项相关测试及 macOS Release 构建通过。安装通道模拟验证普通安装、取消安装、取消授权及授权重试；Mac 实测安装弹窗和设置页均不再显示隔离选项，下载记录保留。本轮未实际安装第三方应用，原生助手未修改，未重新构建其他平台。

2026-10-17 同一应用覆盖安装：移除“同名就拒绝”的限制，相同应用标识在验证完成后原子交换替换；不同应用标识、文件和符号链接保留，运行中的目标应用需先退出。确认弹窗同步说明替换行为。

静态分析、10 项相关 Flutter 测试及 macOS Release 构建通过；13 项原生检查使用唯一命名的自制应用，实测首次安装、同标识替换、无效包与交换失败保留旧版、不同标识／文件／符号链接保护，以及运行中阻止替换。测试应用、进程和挂载已清理。Mac 已核对新版确认弹窗；未安装或替换现有第三方应用，管理员授权替换未实测，未重新构建其他平台。

2026-10-17 下载状态刷新：下载管理新增手动刷新和每次进入自动刷新，按钮内显示加载动画，检查期间保留列表。依据安装包与已记录应用路径更新可用操作，不重复读取历史或影响正在进行的操作；路径检查失败保留原记录。

36 项下载、刷新、导入、安装确认和页面滚动相关测试、静态分析及 macOS Release 构建通过。Mac 实测手动刷新与切换后重新进入，现有记录的应用原路径不存在时恢复安装入口、保留安装包。本轮未执行第三方应用安装或启动，未重新构建其他平台。

2026-10-17 本机旧版更新入口：新增只读 Mac 应用包信息读取，卡片、列表与详情在唯一匹配的本机版本落后于公开版本时显示“更新”，点击继续使用原下载与安装流程。进入详情、刷新、重新激活和安装成功后重新检查；目录仅为匹配到的本机应用按需读取详情，不启动或下载全部应用。

60 项版本比较、原生通道、平台版本、下载选择、安装确认及页面导航相关 Flutter 测试、4 项原生临时应用包检查、静态分析及 macOS Release 构建通过。Mac 实测 FlClash 本机 0.9.0、网站 v0.9.1，卡片和详情均显示“更新”。本轮未下载、运行或更新 FlClash，未重新构建其他平台。

2026-10-17 运行中应用的安装衔接：安装助手返回经过身份核验的运行中目标，下载管理弹窗提供“取消”和“退出并继续安装”。确认后由主程序以普通权限请求目标正常退出，最多等待 20 秒，再重新执行完整安装验证；应用拒绝退出或仍有保存窗口时保留旧版并提示重试。管理员授权与退出确认分别处理，任意顺序均可衔接；不强制终止、不退出客户端自身。

29 项下载、安装确认、授权衔接与刷新相关 Flutter 测试、15 项原生检查、静态分析及 macOS Release 构建通过。Mac 实测自制应用的退出弹窗、取消后继续运行，以及确认退出后自动覆盖安装成功；测试记录、安装包、应用和进程已清理。FlClash 保持 0.9.0 且未被退出或更新；本轮未实测管理员提权安装，未重新构建其他平台。

## 后续实现与验证记录

2026-10-17 图标更新验证：41 个平台图标条目的尺寸、iOS RGB 无透明通道及 Windows ICO 帧结构检查通过；静态分析、68 项回归测试、macOS Release 与 iOS Simulator 构建均通过，重启 Mac 产物后已确认侧栏 Logo 显示正常。Android／Windows 本轮仅更新图标资源，未编译。

2026-10-17 Android APK 下载与安装：Android 手机的 Android 安装包进入应用内下载管理，完成后调用系统安装器；新增受限 FileProvider、安装来源授权、系统结果回传、包名状态刷新及打开应用。下载取消、重试、删除与历史恢复共用现有下载管理，不使用 GitHub JSON API。

静态分析、202 项全量 Flutter 测试及 Android ARM64 Debug 构建通过；卸载提示调整后，17 项 Android／下载刷新测试再次通过。已在 Android 16 真机安装新版，并用唯一命名的临时 APK 实测系统安装、结果回传、打开及卸载后的刷新；临时应用、APK 和记录已清理。权限拒绝、安装中禁止删除及进程中断后的恢复另由 Flutter 通道与组件测试覆盖。本轮未重新构建其他平台。

随后真机检查 FlClash ARM64 APK 的架构确认、应用内下载进度、取消及删除，并完整下载 Shadowsocks Android 的 25.0 MB APK，SHA-256 与 GitHub Release 附件 HTML 公布的值一致。系统安装器成功识别实际 APK，取消安装后返回客户端，保留文件及重试入口；未安装或替换真实第三方应用。测试下载、临时文件和记录已清理。

2026-10-18 Android 安装优化：参照 [Komi Store](https://github.com/komi-store/komi-store/tree/3351dd8d5eb417326b740aa19804c6333bd4027d) 的设备架构推荐和系统安装器交接，独立实现本地 APK 导入、安装信息确认及外部安装器选择。多个 APK 仍须确认；原生后台检查最低系统与实际原生 ABI，展示包名、安装包／本机版本及签名证书摘要，授权前后核对整个文件的 SHA-256。实际签名校验与安装结果由系统决定，外部安装器交接保持“已交给系统／结果未确认”。GitHub 直链从对应附件 HTML 补齐公开 SHA-256，下载和安装前均校验。

Android ARM64 Debug 原生构建及 36 项针对性测试通过，覆盖导入独立副本、检查期间禁止删除、预览摘要传递、系统取消、外部交接恢复及多架构确认。本轮没有连接 Android 设备，未重新实测安装器、来源授权和外部安装器选择；此前真机验证范围见上文。

2026-10-18 Windows 安装优化：参照同一 Komi Store 版本的系统安装器交接，独立实现 Windows 原生通道。支持本地 EXE／MSI／MSIX／ZIP 导入、系统架构推荐、公开附件 SHA-256 校验、系统安装器启动及资源管理器定位。MSI 调用系统 `msiexec /i`，EXE／MSIX 保留系统安装与授权界面，ZIP 交由用户选择位置解压；文件名作为路径处理，不拼接 `cmd` 命令。多个安装包必须确认，打开成功仅记为结果未确认，取消与失败后可重试，不推断安装目录或显示虚假的“已安装”。

Windows 的导入、校验拦截、取消／失败、交接历史恢复、架构选择确认和异平台界面由 Flutter 测试覆盖。当前 macOS 环境没有 Windows 构建及运行设备，原生 C++ 通道尚未在 Windows 编译或实测；EXE UAC、MSI、MSIX 文件关联和 ZIP 解压入口仍需 Windows 验收。

2026-10-18 Linux 安装优化：参照同一 Komi Store 版本的发行版识别与 AppImage 用户目录安装，独立实现 `lib/services/linux_installer.dart`。从 `/etc/os-release` 与 `uname -m` 推荐适合的 DEB／RPM／Arch `.pkg.tar.zst`／AppImage，多个安装包仍须确认；支持本地导入与公开 HTML SHA-256 校验。系统包与 ZIP 通过文件 URI 打开系统工具，格式不符时提示改选，不自动转换软件包，不调用特权 shell；打开成功保持结果未确认，没有处理程序时保留安装包并提示手动处理。

AppImage 检查实际 ELF／AppImage 标记及架构后复制到 `~/Applications/HuarunWin/app-*`，核对副本摘要、设置 `0700` 权限，保留源包与已有副本，安装时不启动。用户可点击“打开应用”；系统 FUSE、依赖及沙箱兼容性仍由实际运行环境决定。刷新按文件检查安装副本，删除下载记录保留已安装文件，安装目录和源文件的符号链接会被拒绝。

Linux 安装服务使用无可执行内容的 ELF 测试文件验证副本、摘要、架构、目录保护、权限失败清理、源包保留及交接恢复；实际临时副本的 `0700` 权限另经本机 POSIX `chmod` 检查。系统识别、系统窗口和应用启动使用模拟，界面覆盖安装确认／取消和点击后启动。本轮没有 Linux 构建或运行设备，未实测发行版软件中心、AppImage 执行、FUSE 或桌面集成；Windows 原生验证限制亦如上文所述。

三个平台改动完成后，静态分析、293 项全量 Flutter 测试、Android ARM64 Debug 与 macOS Release 构建通过。本轮未安装或启动第三方应用。

2026-10-18 版本与资源选择：参照同一 Komi Store 版本的 `VersionPicker` 与 `ReleaseAssetsPicker` 交互，独立实现四个平台共用的选择流程。静态分析、329 项全量 Flutter 测试、macOS Release 与 Android ARM64 Debug 构建通过。真实 GitHub 页面验证了 FlClash 最新稳定版、四个平台资源与下一页历史；Mac 界面实际验证 ARM64 DMG 默认选中、旧版本切换、全部资源和源码选择，以及取消后下载记录未新增。SHA-256 变化后的重新下载、普通资源下载与历史恢复、稳定版不在首页、预发布标识、分页失败重试、过期响应及小屏大字号由自动化测试覆盖。本轮未进行第三方应用安装，Android 真机与 Windows／Linux 构建和运行仍待验证。

2026-10-18 Android 下拉刷新：静态分析、343 项全量 Flutter 测试及 Android ARM64 Debug 构建通过。Android 模拟器验证了目录刷新动画、纠错加载失败后的下拉重试，以及下载空列表、设置和栏目总览下拉后内容与导航保持正常，右上角刷新按钮均已移除。模拟器访问网站出现网络连接失败，真实纠错表单与联网刷新成功场景未完成模拟器验收；内容更新、保留旧内容、重试、去重及 WebView 顶部手势由组件测试覆盖。本轮未重新构建桌面及 iOS。

2026-10-18 Mac／Android 运行回归：Mac Release 独立测试副本检查了目录搜索、详情刷新与返回、版本／资源切换及取消、VPS 目录与详情、深色主题、许可与纠错网页；本地导入无应用的测试 ZIP，确认安装失败保留文件与重试入口。Android ARM64 API 33 临时只读模拟器已成功访问线上内容，检查了目录搜索、详情、APK 架构推荐与取消、下载空状态、本地 APK 导入、包名／版本／最低系统／证书摘要确认、未授予来源安装权限后的恢复及重启后记录保留。纠错表单点击输入和网页滚动可用，没有提交测试内容。

运行检查发现 Android 纠错网页顶部的快速下拉可能丢掉手势交接时的首段位移，导致无法触发刷新；外层滚动改为从按下位置计算 Android 拖动距离，并使用真实 `PlatformViewSurface` 的手势竞争补充回归测试。相同模拟器手势已确认修复。344 项全量 Flutter 测试、静态分析、macOS Release、Android ARM64 Debug 构建及 18 项 Mac 原生安装助手检查通过，原生检查使用唯一命名的临时应用并自动清理。Android 本轮没有授予新的来源安装权限，未复测授权成功后的系统安装结果回传；真机及 Intel Mac 运行仍需单独验收。

2026-10-18 Android 导航：核对网站手机端公开 HTML 后，将窄屏底栏调整为应用、VPS、机场、动态、纪事；纪事默认人物，并保留协议、内核、应用、文章分区。下载管理、全部栏目与偏好设置收进滚动标题区的“更多”，打开后可返回原页签。修复切换页签导致应用目录滚动位置丢失，以及两倍字号下应用卡片高度不足的问题。

353 项全量 Flutter 测试、静态分析、Android ARM64 Debug 与 macOS Release 构建通过。API 33 临时只读模拟器冷启动后已读取线上应用、VPS、机场、动态、人物与协议纪事，确认底栏选中、分区切换及下载管理返回。搜索与滚动位置保持、离开后停止继续加载分页、下载后进入管理器、窄屏两倍字号、横向分区位置与桌面／iOS 导航回归由组件测试覆盖；本轮未在真机运行或安装第三方应用。

2026-10-18 Android APK 重签：GitHub 版本与资源面板在 Android APK 被选中时提供“下载后重签”，默认关闭，仅作用于本次下载。首次开启创建或选择本机 Android Keystore 密钥，之后可沿用或更换。密钥不可导出；卸载客户端、清除其数据或更换设备后无法继续使用该签名身份。重签版通常不能覆盖官方版，后续更新须使用相同密钥，应用自身的签名校验或部分功能也可能受影响。

使用 Apache 2.0 的 Android apksig 独立实现后台签名，不复用 GPL 项目源码；许可证纳入应用内许可页。原 APK 先通过公开 SHA-256（如有）与实际签名验证，再生成并验证独立副本；原包公开摘要、重签副本摘要和证书分别保存。失败、取消和进程中断保留原 APK，可重试重签，缺失密钥不会自动生成新身份。管理器可分别分享原包和重签副本；安装前校验副本摘要与证书，仍由用户点击并在系统安装器中确认，不自动卸载官方版或静默安装。

静态分析、375 项全量 Flutter 测试、Android ARM64 Debug 构建及 API 33 模拟器上 4 项原生签名测试通过。原生测试使用自制测试 APK，覆盖 v1／v2／v3 验证、原包保留、同一不可导出密钥复用、原签名损坏、原包摘要变化与密钥缺失。独立只读模拟器实测 FlClash 0.9.1 ARM64 APK 下载、创建本机密钥、重签成功、安装前证书确认和取消；主机 apksigner 独立验证通过，原包公开摘要和副本记录摘要均匹配，422 个非签名 ZIP 条目的字节保持一致。没有安装或运行 FlClash；测试实例及临时产物已清理。本轮未进行 Android 真机、其他 Android 版本及其他平台构建运行验证。

2026-10-18 Android 重签密钥备份：重签关闭时只显示开关，开启后提供密钥管理；新个人密钥使用 Bouncy Castle 1.86（MIT）生成标准 PKCS#12 备份，密码加密采用 PBKDF2-HMAC-SHA256、AES-256-CBC，并以 SHA-256 MAC 检查完整性，本机副本由 Android Keystore AES-256-GCM 加密。首次创建可立即备份或稍后处理，后续可导出和导入；旧不可导出密钥继续保留。损坏的本机副本明确标记不可用，可导入备份修复，不自动生成替代身份。许可证已纳入应用内许可页。

静态分析、384 项全量 Flutter 测试、Android ARM64 Debug 构建及 API 33 模拟器上 12 项原生测试通过。覆盖不同设备保护密钥下恢复同一私钥／证书并对真实测试 APK 完成 v1／v2／v3 重签验证、本机加密存储、重复导入、错误密码、损坏／超限／仅证书备份、旧密钥兼容和本机副本恢复；界面覆盖默认收起、首次提醒与稍后、导出时间、取消／重试／重复操作及 320×640、1.8 倍字号与键盘避让。系统文件选择器的请求与返回通过测试替身触发，读写使用真实 content URI，取消或无效保存位置不记录导出成功；本轮未手动操作系统文件选择界面，未验证真机、其他 Android 版本或 Release 构建。临时密钥与原生测试文件已清理。

产品约束和网站配合建议见 [AGENTS.md](../AGENTS.md)。

2026-10-18 Android 重签界面：核对 FlClash 远端最新 dev（`a8655b08`）后，独立调整密钥分组、证书展开、密码显隐及弹层填充层级，将重签选项并入资源滚动区。修复底部密钥表单在处理过程中可被拖动关闭的问题，加载反馈只在当前弹层的按钮内显示。

静态分析、388 项全量 Flutter 测试和 Android ARM64 Debug 构建通过。已查看 390×844 浅色／深色的下载、密钥、备份及键盘避让组件渲染；320×640、1.8 倍字号、密码清空、取消／返回／拖动限制和备份重试由组件测试覆盖。本轮未人工操作真机或系统文件选择器，原生签名及备份实现沿用上轮验证。

2026-10-18 Android 顶部透明：将页面顶部安全间距移入滚动内容，消除状态栏下方固定背景带，初始标题和刷新指示器继续避开状态栏；横屏保留两侧刘海避让，大屏侧栏保留顶部安全间距。82 项相关 Flutter 回归、静态分析和 Android ARM64 Debug 构建通过；已查看浅色／深色手机组件的初始与滚动渲染，非零状态栏安全区、横屏、大屏及下拉刷新由组件测试覆盖，本轮未进行模拟器或真机手动验收。

2026-10-18 Android 安装器：安装确认面板默认选择“华润赢安装”，也可选择系统或其他安装器，确认后才继续；原始 APK 可在安装前选择重签与管理备份密钥。华润赢通过 PackageInstaller 会话复制并核对整个 APK 的摘要，接收系统最终结果；系统安装与其他安装器交接均排除自身候选。支持从文件管理器或聊天软件打开／分享标准 APK content URI，先复制到私有目录、保存下载记录，再打开检查面板；外部待处理事件按顺序接收，失败可恢复，不改变 Android 的系统默认安装器。

静态分析、400 项全量 Flutter 测试、Android ARM64 Debug 与原生测试包构建通过；20 项原生检查在 API 33 模拟器上分批通过。备份准备首次遇到冷启动超时，测试等待窗口从 30 秒调整到 120 秒后复测通过，加密参数未改变。覆盖真实 content URI 复制、事件恢复与确认、异常分享、自身候选排除、摘要变化拦截、实际安装会话字节、取消及成功结果，以及现有重签和备份。真实 PackageInstaller 提交已确认返回系统待确认请求，测试拦截界面启动后中止会话；成功与取消结果另通过受控回调覆盖，没有安装第三方应用。已查看浅色／深色 390×844 组件渲染，320×640、1.8 倍字号与取消由组件测试覆盖；系统来源授权、确认界面、真机及其他 Android 版本仍需人工验收，本轮未重新构建其他平台。

2026-10-18 Android 下载条目拆分：原始包与重签包显示为独立条目，分别读取实际包名、版本、文件大小和证书，安装、分享与删除按所选文件执行；删除状态与安装结果所属文件保存到原下载任务，继续兼容旧目录。已调整原有删除界面用例及安装接口替身；源码格式化、`fvm dart analyze lib test` 和 `git diff --check` 通过。按项目约定，本轮未运行自动化测试、平台构建、模拟器或真机验收。

2026-10-18 下载管理排序：所有文件条目按各自安装包的最后修改时间降序，原始包与重签包分别参与排序；恢复、刷新、下载完成、导入及重签完成时读取文件时间，缺失时保留已保存的时间，无记录时暂按任务创建时间排列，同一时间保持原顺序。排序使用缓存的文件时间，界面重建不读取磁盘；排序变化保留对应条目的组件状态。源码格式化、`fvm dart analyze lib test` 和 `git diff --check` 通过，未运行测试、平台构建或设备验收。

2026-10-19 Android 修改包名并重签：参考 APKEditor／ARSCLib 的二进制资源编辑方式，固定依赖 ARSCLib 1.4.0，并复用现有 apksig、个人密钥及安装前检查。下载后／安装前重签均可主动开启改包名，保留原包与实际组件类名，处理 Provider、清单自定义权限引用与资源包命名空间，独立记录源包名、新包名、密钥及副本摘要；记录恢复、重试、删除、不同新包名的任务去重及版本选择沿用对应设置。AGENTS、README、安装与许可文档和应用许可页已补充相关参考。

源码格式化、`fvm dart analyze lib test`、`git diff --check` 均通过。使用 Flutter 3.47.6 与 Android Studio 内置 JDK 执行 Android Debug APK 打包和原生回归用例源码编译：

```sh
cd android
./gradlew :app:assembleDebug :app:compileDebugAndroidTestKotlin -Ptarget-platform=android-arm64 --console=plain
```

运行前通过 `JAVA_HOME` 配置所需 JDK。构建成功，包含新依赖的 DEX、重复类与资源打包检查。初次构建遇到验证环境中的失效 Gradle 代理，当时仅在命令中临时清空代理主机，没有修改全局配置；上面的通用命令不包含该环境专用参数。保留模板已有的 AGP／Kotlin 弃用提示。

新增回归用例源码覆盖组件类名保留、Provider 与权限隔离、共享 UID 拒绝、原包及版本保留、独立签名副本、包名不符拦截、历史恢复、同包名设置重试、临时文件删除，以及无效草稿和旧密钥缺失时不自动换身份。按项目约定未执行任何自动化测试，未运行模拟器、真机或安装第三方应用；改包 APK 的实际安装、启动、登录及推送兼容性尚未验收，不能将源码编译成功当作运行验证。

2026-10-19 Android APK 分类与连续处理：下载管理区分“原始包”（原包名、原签名）、“重签包”（包名不变、个人签名）和“改包重签”（修改包名、个人签名），三类均可从所选文件生成新的重签或改包副本。独立生成入口不自动安装，安装前重签也开放给已重签的 APK；已有副本或安装记录时创建独立任务，保存来源、最初包名和本次输入快照，保留源文件及先前安装结果。快照不重复列为原始包，删除派生条目时一并清理；派生条目的恢复与重试不依赖来源记录继续存在。改包后仅重签保留“改包重签”标识，改回最初包名归为“重签包”，后续版本选择沿用对应包名与密钥。

补充回归用例源码，涉及三类包的重新处理、不同密钥、连续修改、最初身份保留、删除源记录后的恢复与重试、派生文件清理、确认后源文件变化拦截，以及独立面板草稿与取消。源码格式化、`fvm dart analyze lib test`、`git diff --check` 通过；同一 Flutter 3.47.6 工具链下执行 `:app:assembleDebug -Ptarget-platform=android-arm64`，Android Debug 构建成功。按项目约定，本轮未执行自动化测试、模拟器或真机验收。

## 2026-10-19 Windows 本机 Android 构建与模拟器回归

按本次明确的测试要求，拉取并核对 `main`／`origin/main` 为 `0ca79b6`，保留工作区原有的 Windows 修复与测试改动。使用 Flutter 3.47.6、Dart 3.13.5、Android Studio JDK 21，在 Android 17／API 37、x86_64 模拟器编译、安装并运行 Debug 和 Release。Release APK 包含 armeabi-v7a、arm64-v8a、x86_64，最低 API 24、目标 API 36；本地包沿用工程现有 debug 签名配置，不是正式发布签名。

本轮发现并修复：

- Release 压缩删除 Bouncy Castle 反射注册的算法，首次个人密钥创建报 `no such algorithm: SHA256WITHRSA`；新增所需 provider 保留规则，实际创建和加密导出／导入通过。
- apksig 的 ASN.1 类及字段依赖注解与泛型反射，Release 重签报 `Failed to encode signature block`；保留注解、泛型签名和相应结构，实际重签、改包及连续处理通过。
- ARSCLib 1.4.0 的桌面 JAR 包含 `android/**`、`org/xmlpull/**` 系统接口占位类，R8 因此错误优化 FileProvider，实际分享报缺少路径元数据。构建时过滤这些占位类，继续使用 Android 系统实现；实际分享和其他安装器均能读取所选 APK。
- 派生任务使用 `/data/data` 的规范路径，path_provider 返回 `/data/user/0`，历史恢复的路径范围判断丢弃了派生任务。恢复时同时接受受管理目录及其规范路径，实际强制停止／重新启动后副本、分类和安装状态保留；增加目录别名回归用例（Windows 因符号链接权限跳过，Android 上实际验证）。
- 嵌入主页的栏目 Scaffold 与主页重复避让键盘，机场搜索虽显示匹配数，结果却被挤出可见区域。嵌入的服务目录、阅读目录与通用栏目交由外层避让；新增键盘可见时结果可点击的回归用例，Release 模拟器实测搜索结果可见，拖动可收起键盘。

另外，API 37 的 PackageInstaller 会话放弃操作异步完成，原生测试立即断言偶发失败；用有界等待核对会话清理，未修改安装成功判定。

最终自动检查：

- `fvm flutter test --reporter expanded`：427 项通过，22 项因当前主机平台／符号链接条件跳过，无失败。
- `fvm dart analyze lib test`、`git diff --check`：通过。
- `:app:assembleDebug :app:assembleDebugAndroidTest -Ptarget-platform=android-x64`：通过；API 37 上 29 项原生测试全部通过，覆盖实际 URI 读取、输入恢复、会话字节与摘要、安装器候选、重签、改包、密钥导出恢复及异常输入。
- `:app:assembleRelease -Ptarget-platform=android-arm,android-arm64,android-x64`：通过；最终 Release 已安装并进行下述运行回归。Windows 上 SDK 与 Pub 缓存跨盘，构建命令临时添加 `-Pkotlin.incremental=false`；使用本机缓存的 Gradle 9.3.1 bin，不改 wrapper、依赖版本或锁文件。

模拟器实际操作覆盖：

- 目录线上加载、平台／类型切换、跨类型搜索、Steam Deck 独立分类、最近更新及开源热度；客户端、服务端、人物和服务详情原生打开，正文查找与阅读目录锚点跳转。其余筛选组合、排序、弹层确认与取消、图片预览和响应式布局另由 Flutter 组件测试覆盖。
- 从公开 GitHub Release HTML 选择 FlClash 历史版本与 x86_64 APK，实际下载到 25% 后取消，重新下载完成并显示公开 SHA-256 验证通过；读取 APK 实际包名、版本、ABI、证书，打开系统安装确认后取消，未安装该第三方应用。
- 系统文件选择器导入自制普通 APK；真实“允许此来源安装应用”授权、系统安装确认、取消、成功回调、成功后打开应用。只安装本轮自制测试应用，没有模拟成功回调代替这一实测。
- Release 中生成个人密钥、系统文档选择器导出加密 `.p12`、导入同一备份且不重复新增身份；主机 JDK 独立读出有效的 PKCS#12 私钥条目。错误密码、损坏文件与跨设备保护密钥恢复由原生测试覆盖。
- 原包重新签名、改包为独立应用与原版共存、实际启动显示新包名；改包副本再次仅重签生成新的独立条目，保留源副本、原包及既有安装结果，重启后仍能恢复。系统实际拦截同包名不同证书覆盖；低版本 APK 在交接前按实际版本码拦截并保留文件。
- 分享与其他安装器由自制接收器读取真实 content URI、显示实际包名和 SHA-256，确认发送的是所选原包／重签包／改包副本；外部交接保持结果未确认。删除已安装条目的 APK 后，系统中应用仍可启动。
- VPS 内存筛选及套餐阅读，机场搜索、套餐阅读与跨页载入，底部切换保留搜索；平板宽度下动态、人物、文章、三类纪事、内核、协议目录均加载线上内容。
- 四个网站说明页面、许可列表与 ARSCLib 许可正文，真实纠错 WebView 页面与下拉刷新；不提交纠错、不登录、不执行购买。深色主题重启保留，断网启动与刷新保留目录缓存，恢复联网后可刷新；横屏、平板宽度及 1.6 倍系统字号查看无溢出异常。

日志与截图保存在忽略的 `build/android-validation/`；安装包为 `build/app/outputs/flutter-apk/app-release.apk`。测试结束清理自制应用、探针、测试包和客户端测试数据，恢复模拟器尺寸、字号及联网，保留最终客户端运行。

本次通过表示上述自动检查与此 API 37 模拟器覆盖的流程通过。未验证 Android 真机、其他系统版本／厂商 ROM、长期后台下载及第三方应用改包后的登录、推送等业务兼容性；不据此承诺任意 APK 均可改包运行。

## 2026-10-19 桌面下载目录设置

Windows、macOS、Linux 新增下载目录选择、打开与恢复默认。目录偏好与历史根目录独立保存，任务索引仍使用原应用支持目录的 `downloads/tasks.json`；新下载与导入使用所选目录，旧任务路径保持不变。新安装默认使用系统下载目录下的“华润赢”，已有用户保留旧目录。

本轮执行 `fvm flutter analyze --no-pub` 和 `git diff --check`，均通过。按项目约定未运行测试，也未重新构建或进行三种桌面系统的界面实测；此前的 Android 回归结果不代表本次目录设置已获运行验证。

## 2026-10-19 Windows 纠错网页组件

此前 `CorrectionsPage` 在 `WebViewPlatform.instance` 为空时直接显示“当前平台暂不支持应用内网页”，Windows 工程没有注册对应的 WebView 实现。新增 `webview_flutter_windows` 1.3.0，仅在 Windows 缺少原有 WebView 实现时使用 WebView2；保留原线上纠错 URL、刷新与失败重试、页面滚动及主题同步，离开页面时释放原生控制器与事件订阅。系统缺少 WebView2 运行时时提示具体原因，并提供 Microsoft 官方安装页面。

`fvm flutter analyze --no-pub`、`git diff --check` 与 `fvm flutter build windows --release --no-pub` 均通过；产物为 `build/windows/x64/runner/Release/huarunwin.exe`，同目录包含 `webview_flutter_windows_plugin.dll`。本轮构建也包含上节的桌面下载目录设置。没有升级既有依赖，仅新增 Windows WebView 插件及其锁定版本。主机未启用符号链接权限，构建缓存内使用目录 junction 接入插件，未修改系统开发者设置。

按项目约定未运行测试、未进行纠错页界面实测或提交真实纠错，未替换本机已安装客户端；macOS、Android、iOS 未重新构建，Linux 仍未接入应用内 WebView。

## 2026-10-19 Windows 最新代码编译与运行复测

按本次明确的重新测试要求，获取远端更新并核对 `main` 与 `origin/main` 均为 `0ca79b6`，保留工作区已有改动。使用 Flutter 3.47.6、Dart 3.13.5 和本机 MSVC 完成以下检查：

- `fvm flutter test --reporter expanded`：438 项通过，22 项因主机平台或符号链接条件跳过，无失败。包含新增的 7 项下载目录测试和 4 项 Windows 纠错组件测试。
- `fvm flutter analyze --no-pub`、`git diff --check`：通过。
- 重新编译并执行 Windows 原生路径测试：14 项通过，0 失败。
- 使用生产 repository 与解析器读取线上 HTML：34 页通过，0 失败；数量仅为本轮覆盖范围。
- `fvm flutter build windows --release --no-pub`：成功。将完整运行目录更新至 `%LOCALAPPDATA%\Programs\HuarunWin`，核对全部 19 个安装文件与本轮构建产物 SHA-256 一致，并启动安装版。

实测发现 WebView2 输入框获取原生焦点后，Flutter 无法接收 Esc 返回快捷键；增加网页按键消息桥接，并尊重输入法组合状态、网页已处理的事件和模态对话框。最终安装版在中文输入后按 Esc 返回设置已通过。离开纠错页时同时启动订阅取消与原生控制器释放，避免订阅清理延迟阻挡原生资源释放；组件测试覆盖初始化期间离开、加载错误、取消、重试、刷新及运行时缺失提示。

最终 Windows Release 实际操作覆盖：

- 应用内打开线上纠错页，中文输入、刷新、滚动标题、返回、离开后重进及深浅主题正常；不再显示“本平台不支持”。没有提交纠错、登录或购买。
- 下载目录选择器打开、取消、确认与打开真实目录；重启后新目录和主题保留；恢复默认目录的取消与确认正常，默认目录为 `%USERPROFILE%\Downloads\华润赢`。
- 通过系统文件选择器导入自制 ZIP 到所选目录，核对原文件和受管理副本摘要一致；系统交接打开资源管理器压缩包窗口，任务保持“已交给系统／结果未确认”。
- 清理本轮唯一自制任务及其受管理文件，核对原有两条下载的 ID、路径、状态、文件大小和文件存在性保持不变。恢复测试前的“跟随系统”主题与旧下载目录，移除临时测试目录登记，重新启动最终安装版并核对设置恢复。

日志、测试文件及安装目录备份保存在忽略的 `build/windows-validation/`，线上 HTML 报告为 `build/windows-installer-check/live-site-report.json`。本轮为 Windows 验证；未重新构建或运行其他平台，未在缺少 WebView2 的实机环境测试（该分支由组件替身覆盖），未实际复测窄窗口，也未提交真实纠错或执行第三方 EXE／MSI／MSIX 安装。上述通过结果仅适用于本轮明确覆盖的范围。

## 2026-10-19 macOS 主机 Android ARM64 编译与运行复测

按本次明确的编译、运行和测试要求，基于 `3a1bff0` 使用 Flutter 3.47.6、Dart 3.13.5 与 Android Studio JDK，在 Android 13／API 33 ARM64 模拟器运行 Debug 和 Release。本轮发现并修复两处问题：

- 派生 APK 使用 `/data/data` 规范路径，而受管理根目录由 path_provider 返回 `/data/user/0`，删除时误判为目录外文件。删除校验同时接受受管理根目录及其规范路径，继续检查父目录的实际位置，保留对子目录符号链接跳转的拦截；恢复后删除的回归用例同时验证任务目录清理、根目录与别名保留。下载目录测试的路径比较也改用实际规范路径，兼容 macOS 的 `/var`／`/private/var` 别名。
- 手机切换应用类型后，首页标题变成“服务端”等类型名称。窄屏标题统一保持“应用”，宽屏继续显示具体类型；组件回归覆盖缩宽、变窄后内容和类型选择保留，最终 Release 手机上已核对。

另外补充下载删除失败的异常日志，便于后续定位；用户提示保持原有行为。

最终自动检查：

- `fvm flutter test --no-pub --reporter expanded`：460 项通过，无失败。
- `fvm dart analyze lib test`、`git diff --check`：通过。
- `:app:assembleDebug :app:assembleDebugAndroidTest -Ptarget-platform=android-arm64`：通过；API 33 上 29 项原生测试通过，覆盖 PackageInstaller 会话字节与摘要、安装器候选、外部 content URI 接收恢复、实际重签与改包、密钥加密备份恢复及异常输入。之后仅修改 Dart，原生代码未变。
- 最终 `:app:assembleDebug :app:assembleRelease -Ptarget-platform=android-arm64`：通过。重新安装 Release，核对设备中的 base APK 与构建产物 SHA-256 一致：`fb510e076ba8cd7019c37f906d0d441a649abc931f329e3d285582b2ca652feb`。

模拟器实际操作覆盖：

- 线上应用目录、Android 平台筛选、跨平台搜索、类型切换与详情；真实 GitHub Release HTML 版本及资源面板加载、ARM64 推荐、资源选择及取消。VPS 列表、机场搜索与套餐详情可用，机场搜索结果在键盘弹出时仍可点击，拖动收起键盘。
- FlClash 0.9.1 ARM64 APK 真实下载至 49% 后取消，再次下载完成；60,894,491 字节，公开 SHA-256、下载记录中的验证值及独立 `sha256sum` 结果均为 `7a8aeedbe3c376b724a1f76521f5322df1da4bb8d8e09833a2fa804b2913ecc2`。界面显示实际包名、版本、证书及“SHA-256 已验证”，未安装该第三方应用。
- 系统文件选择器导入自制 APK；安装方式默认“华润赢安装”，选择后取消不执行。实际完成来源安装授权、系统确认取消与重试、安装成功回调及打开应用。
- 确认后首次生成个人密钥，通过真实系统文档选择器导出加密 `.p12`，主机 JDK 独立读出有效的 PKCS#12 私钥条目。原包生成重签副本、修改包名后与原版共存并启动、改包副本再次仅重签生成独立任务，强制停止后分类、身份和安装结果保留。拉取三份生成副本，`apksigner verify` 均通过，DEX 字节与原包一致。
- 同包名不同证书实际覆盖被系统拒绝，页面显示中文签名冲突原因，展开详情保留 `INSTALL_FAILED_UPDATE_INCOMPATIBLE` 和错误码 `-7`；导入低版本测试包后，在安装方式面板出现前按实际版本码拦截。两种失败均保留 APK。
- 所选改包副本可打开系统分享面板；删除确认只显示当前文件，取消保持条目。重启后的派生目录可删除，其输入快照和临时文件一并清理，其他 APK 保留；已安装的原包及改包应用在其下载条目删除后仍能启动。
- 深色主题、真实纠错 WebView 输入、下拉刷新及返回正常，未提交纠错或执行购买。

模拟器最初的 DNS 解析导致线上刷新超时，临时启用 Private DNS 后完成上述联网验收，结束时恢复原设置；Gradle 仅在本轮命令中清空失效代理参数，未改系统代理或项目构建配置。测试完成后通过界面删除本轮下载，卸载两个自制测试应用，移除测试密钥及外部备份，恢复原偏好、空下载记录和安装来源授权设置，保留最终 Release 客户端运行。

日志、截图与测试夹具保存在忽略的 `build/android-validation-20261019/`；产物为 `build/app/outputs/flutter-apk/app-release.apk`（仅 ARM64，约 25 MB，沿用工程现有 debug 签名配置，不是正式发布签名）。本轮未验证 Android 真机、其他系统版本／厂商 ROM、长期后台下载、任意第三方 APK 的登录或推送兼容性，也未重新构建其他平台；上述结果仅适用于本轮明确覆盖的检查与 API 33 模拟器流程。

## 2026-10-19 客户端版本日志与更新检查

按本轮确认的方案新增根目录 `changelog.json`，仅维护 `publishedVersion` 和各版本的 `version`、`changes`。客户端从已发布 GitHub Release 附件读取元数据，仅比较 `publishedVersion`，不根据日志最高版本、tag 或构建号判断更新。设置展示真实构建版本与本地日志，启动静默检查，手动检查失败保留重试入口。

tag 构建限定 `v<version>`，校验提前到 FVM 安装之前；缺少对应日志、版本重复、空日志或无效发布指针直接失败。Release 从同一记录生成更新说明，版本 tag 上传 JSON 快照及其 SHA-256；固定 `pre` 构建不提供更新元数据。新增相关回归用例供后续 CI 执行。

本轮使用指定 Flutter 3.47.6 SDK 完成依赖解析及 Dart 格式化；`fvm dart analyze lib test` 无问题，Python 脚本和 JSON 语法检查通过。按项目约定未运行 Flutter／Python 测试、未构建安装包、未进行界面实测或发布验证。远端更新入口需公开仓库成功发布首个正式 Release 后才能匿名访问。


## 2026-10-19 独立公开 Hub 与更新渠道

按本轮要求创建公开仓库 `freephilx/huarunwin-hub`，初始提交 `199764d` 包含 `updates.json`、README 和 MIT 许可；提交者联系信息不在本项目文档中记录。在线更新入口改为 `https://raw.githubusercontent.com/freephilx/huarunwin-hub/main/updates.json`，不再从客户端仓库的 Latest Release 附件读取；该规则替代上一节的远端读取方式。

正式／测试渠道各自维护 `publishedVersion`、版本日志和独立 HTTPS `downloadUrl`。本地 debug 默认选择测试渠道，CI main 和预发布 tag 的 release 优化构建显式指定测试渠道，正式 tag 使用正式渠道。测试更新标题明确标注测试版本。缺少指定渠道或下载地址非法时检查失败，不自动换渠道。客户端源码仓库仍为私有且仅有私有预发布包，因此 Hub 两个渠道均以 `publishedVersion: null` 初始化，`0.1.0` 日志与发布页地址仅为预备记录，不触发更新；未复制或发布安装包。

指定 Flutter 3.47.6 SDK 的 `fvm dart analyze lib test` 无问题，Dart 格式化、Python AST 语法、JSON 语法及 `git diff --check` 通过。匿名 HTTP 请求确认 Hub `updates.json` 返回 200，GitHub 公开接口确认仓库为 public、默认分支为 main；Hub 本地工作区与 origin/main 同步。相关回归用例已更新，按项目约定未执行 Flutter／Python 测试、未构建安装包、未触发客户端 CI。本轮客户端改动保留本地，未提交或推送客户端源码仓库。


## 2026-10-19 Hub 静态读取入口归入 api 目录

按用户最终指定的目录，将 Hub 更新文件移至 `api/updates.json`，客户端读取地址、相关断言、文档和项目约定同步调整。Hub 提交 `522abe0` 已推送，JSON 内容保持不变，最终匿名读取地址为 `https://raw.githubusercontent.com/freephilx/huarunwin-hub/main/api/updates.json`；本节路径替代上文初始化时的根目录入口。

## 2026-10-19 更新浮层与按版本忽略

参照本机 FlClash 当前默认样式独立实现客户端更新提醒：所有宽度居中显示，标题与版本分开，日志支持选择和滚动，使用连续圆角与胶囊按钮、弹性入场和按压反馈，尊重减少动画设置。新增“本版本不再提示”，按当前渠道保存精确版本列表；自动检查跳过这些版本，手动检查仍可查看，其他新版本继续提示，关闭弹窗不保存忽略记录。

使用指定 Flutter 3.47.6 SDK 完成格式化，`fvm dart analyze lib test` 无问题。隔离的 macOS Debug 预览工程构建成功，直接调用本项目实际更新组件，查看了 360 dp 与 704 dp 宽度的浅色、深色浮层，按钮分别上下与并排排列，无可见溢出。截图保存在忽略的 `build/update-preview/update-centered-light.png` 和 `update-centered-dark.png`；预览内容为示例版本，不代表 Hub 已发布该版本。

按项目约定未执行 Flutter／Python 测试，新增忽略版本、持久化恢复、手动检查与渠道隔离的回归用例供后续执行；未在 Android 真机验证、未构建正式客户端安装包、未触发 CI。本轮未提交或推送客户端改动。

同日补充独立“取消”按钮，仅关闭当次更新提醒，不保存忽略记录。三个按钮按实际文字宽度判断排列，放不下时下载在上、忽略居中、取消在下。指定 SDK 的格式化与针对更新弹窗和调用方的 Dart 静态分析通过，`git diff --check` 通过；未运行测试或重新构建预览，上述截图对应补充取消按钮前的界面。

匿名 HTTP 请求确认新地址返回 200，内容与本地 JSON 一致；JSON 语法及两仓库 `git diff --check` 通过。本轮仅调整文件位置与引用，未运行测试或构建。Hub 已同步，客户端源码改动仍保留本地，未提交或推送。

## 2026-10-19 客户端自身下载与安装更新

点击更新提醒中的“前往下载”进入应用内更新页，按当前渠道、真实平台与架构解析 Hub 安装包配置或其指定 GitHub 发布页的真实附件。支持进度、取消、重试和完成后衔接安装；多个不唯一的候选先确认。自身更新任务持久化渠道、版本及桌面安装任务目录，不经过第三方应用改包或重签流程；关闭页面后的后台下载不主动安装。

Android 验证真实应用标识、精确版本、APK 签名与当前证书，保留系统最终覆盖安装确认。macOS 新增独立更新助手，准备完成并确认退出后同卷原子替换，保留旧应用、恢复原用户身份并重新打开；构建阶段将完整版本和渠道写入签名资源。Windows ZIP 备份／替换／恢复及系统安装器交接、Linux AppImage 替换及软件包交接、iOS App Store／TestFlight 跳转均已接入。桌面准备和退出前检查记录保存，失败取消退出；下载管理恢复明确的成功／错误结果，不推断系统安装器交接成功即安装成功。详情见 [客户端自身更新](self-updating.md)。

本轮通过 FVM 使用项目 `.fvmrc` 指定的 Flutter 3.47.6 SDK 完成：

- `fvm dart analyze lib test`：无问题，Dart 格式化和 `git diff --check` 通过。
- `fvm flutter build apk --debug --no-pub`：成功，包含 Android 自身安装的 Kotlin 校验。
- `fvm flutter build macos --debug --no-pub`：成功，包含新的原生通道及独立安装助手；构建出的 `huarunwin-build.plist` 为版本 `0.1.0`、渠道 `debug`，`codesign --verify --deep --strict` 通过。
- Linux 更新脚本与 Mac 助手构建脚本通过 `/bin/sh -n`；Windows 更新脚本通过官方便携 PowerShell 7.6.7 的解析器语法检查；Xcode 项目文件通过 `plutil -lint`。

补充安装包配置拒绝、平台不回退、Latest 拒绝、iOS 渠道限制、更新结果恢复及记录保存失败的回归用例，按项目约定未执行 Flutter／Python／原生测试。Windows 脚本未在其实际使用的 Windows PowerShell 5.1 环境执行，Windows／Linux／iOS 未完成实机更新验收；本轮也未执行 Android 覆盖安装或 Mac 退出替换，未测试管理员授权及真实升级后的恢复。Hub 两个渠道依然未发布，无公开包可进行端到端更新；未修改 Hub 发布指针、触发 CI、提交或推送客户端改动。

## 2026-10-19 客户端版本更新专项测试

按用户“commit，并测试版本更新”的明确要求，使用指定 Flutter 3.47.6 SDK 执行更新专项及相关回归；本节补充上一节未执行测试的状态，不将历史验证范围扩大到本轮未覆盖的平台。

- Flutter 共 118 项通过：11 项更新元数据与版本／忽略规则、10 项选包／实际下载文件／摘要校验／记录恢复、8 项更新提醒和下载页交互、89 项下载管理及各平台安装相关回归。下载测试使用受控 HTTP 响应与临时目录，验证从发布指针到固定版本安装包的解析、真实字节落盘、摘要失败清理及重试；相同地址的不同版本或渠道不合并。准备更新后记录保存失败会写出取消标记并保留安装包。
- 更新浮层交互覆盖 320 × 640、1240 × 900、深浅主题及 1.8 倍文字：取消／忽略／下载各自返回正确动作，Esc 关闭，无溢出。下载页覆盖推荐包自动下载、多候选先选择再确认、取消重试、完成后仅打开一次安装确认，以及页面不在前台时不自动安装。
- `python3 -m unittest -v test_release`（在 `tool/ci` 下运行）：17 项通过，包含 tag 缺少日志、语义化版本、发布指针及重复发布保护。
- `python3 tool/check_self_update.py`：9 项 macOS 原生助手验证通过。临时、无窗口、ad-hoc 签名应用实际完成稳定版与预发布版的等待退出、原子替换、保留旧版及重新启动；拒绝错误 Bundle ID、完整预发布版本不符、错误渠道、签名被修改和降级，取消与另一实例仍运行时保留旧版。脚本清理临时应用、备份及 LaunchServices 登记，不替换本机安装的真实客户端，不请求管理员权限。
- Android 13／API 33 ARM64 模拟器上 10 项原生测试通过（8 项安装器、2 项外部 APK 接收），其中新增 6 项自身更新检查：错误应用、版本不符、摘要变化、签名损坏、有效但不同证书签名，以及合法包到达来源授权后拒绝并保留文件。系统可能在读取 PackageInfo 时提前拒绝缺失签名的 APK，测试同时接受这一安全拒绝；另用临时内存密钥真正重签同一包，独立验证证书不兼容分支。使用 `.updateqa` 包名及动态测试 Provider authority，未覆盖原客户端；系统界面请求由测试 Activity 拦截，未执行真实 Android 覆盖安装。结束后核对 QA 应用及其测试包已移除，保留原有正常客户端与测试包。
- `fvm dart analyze lib test`：无问题；`git diff --check`、Python AST 语法、Linux 更新脚本及 Mac 构建脚本语法检查通过。

匿名读取实际 Hub 地址返回 200，`release.publishedVersion` 与 `debug.publishedVersion` 均为 `null`，当前不会触发真实更新。未修改 Hub 或发布虚假版本／安装包。本轮未完成公开包在线端到端升级、Android 实际自覆盖、macOS 管理员授权、Windows／Linux／iOS 运行时更新或恢复验收；此前 Windows PowerShell 语法解析不能替代 Windows PowerShell 5.1 实际执行。

Android 日志与结果保存在忽略的 `build/self-update-qa/android-tests.log` 和 `build/app/outputs/androidTest-results/connected/debug/`。复验命令和隔离测试方式见 [客户端自身更新](self-updating.md#本地复验)。

## 2026-10-20 源码公开前准备

补齐客户端隐私文档及设置中的离线正文、安全问题报告说明、Android 正式签名配置和 PR 检查。下载历史改为逐条恢复，损坏时先保留完整原始字节的独立备份；备份或读取失败时保护主历史，刷新可重试并合并期间新增任务，文件检查错误不丢弃有效记录。

本轮实际执行的检查：

- `fvm flutter analyze --no-pub` 无问题；相关 Dart 文件格式化、`git diff --check` 通过。
- `python3 tool/ci/release.py validate` 通过；改动的 Python 文件通过 AST 语法解析，工作流 YAML 及许可、隐私资源声明解析正常。PR 仅执行日志校验和检查，不依赖发布身份或生成发布附件。
- Gradle 离线配置任务 `:app:tasks` 正常。缺少发布配置时，`:app:verifyReleaseSigning` 明确拒绝；临时使用不完整占位配置时，`:app:preDebugBuild` 正常，正式签名校验仍按预期拒绝，检查后已移除临时配置。没有生成发布密钥或验证真实签名 APK。
- 匿名访问 Release 页面返回 404；Hub 更新信息可读取，正式与测试渠道的 `publishedVersion` 均为 `null`。下载说明已反映尚无可匿名下载发布包的状态，未改变远端发布配置。

补充损坏记录后的继续恢复、重复恢复、完整原文件独立备份、备份失败保护、历史读取重试合并和文件检查异常的回归用例，以及 PR 上下文独立校验日志的用例。按当前约定未执行 Flutter、Python 或原生测试，也未运行设备验收、远端 CI 或实际发布；静态检查不代表这些流程已通过。未提交、推送或修改 Hub 及其他项目。

## 2026-10-20 对照 Komi Store 的后续修正

本轮按用户选择保留现有 Source Available 许可，完成其他已确认的修正：Android 原生编译与固定签名发布流水线、安全断点续传和有限重试、Android 前台下载通知、APK 实际身份归组及逐份待安装判断，以及缓存回退时的更新检查失败提示。参考 [Komi Store](https://github.com/komi-store/komi-store) 的组织与下载行为，代码在本项目独立实现。

使用 `.fvmrc` 指定的 Flutter 3.47.6 实际完成：

- `fvm dart analyze lib test` 无问题，修改的 Dart 文件格式化通过。
- `fvm flutter build apk --debug --no-pub --target-platform android-arm64` 构建成功，包含新的前台服务、APK 元数据与本机证书读取通道。
- 在 `android/` 下配置 `JAVA_HOME` 后执行 `./gradlew :app:assembleDebugAndroidTest -Ptarget-platform=android-arm64` 编译成功；仅生成原生测试 APK，没有执行设备测试。
- CI Python 文件通过 AST 语法解析，工作流 YAML 解析及 Android／macOS 发布依赖检查正常；`python3 tool/ci/release.py validate` 与 `git diff --check` 通过。

补充续传响应、范围／校验标记变化、取消、有限重试、实际包名与长版本码、不同签名副本、导入归组、缓存失败标记，以及发布证书／应用身份／版本／ABI 拒绝的回归用例。按项目约定未执行 Flutter、Python 或原生测试；编译与静态检查不等于这些用例已通过。尚未在设备验证后台下载、通知取消与恢复、系统服务时限或应用库新交互。

GitHub 五项签名 Secrets 由维护者后续配置，本轮没有生成发布密钥，也没有运行正式签名构建、远端 CI、真实覆盖升级或公开发布。更新 Hub 指针和源码仓库公开状态均未改变，客户端改动未提交或推送。构建日志保存在忽略的 `build/review-fixes/`，不得将其中未脱敏的本机路径复制到仓库文档。

## 2026-10-20 Debug／Release 签名分别保存与配置

按用户随后明确要求，将现有 Debug 私钥和证书迁入指定私有目录的 PKCS#12 文件并使用独立随机密码保护，证书摘要保持一致；另生成 RSA 4096 位 Release 密钥，两个渠道身份独立。keystore、密码配置及本机 Gradle 配置均限制文件权限并排除 Git 跟踪。本节完成上一节待办的签名配置，不改动项目许可。

已向客户端仓库写入 `ANDROID_DEBUG_*` 和 `ANDROID_RELEASE_*` 两组、共 10 项 Actions Secrets，并通过写入返回结果及 Secrets 名称列表核对齐全；GitHub 不提供 Secret 明文回读。工作流从发布元数据选择对应组，无缺失时回退逻辑，PR 继续不使用这些 Secrets。Debug 渠道只允许配置中的固定证书，正式渠道继续拒绝 Android Debug 证书。

实际完成的本地验证：

- Gradle `:app:signingReport` 确认 Debug 与 Release 分别读取配置的私有 keystore，证书与保存记录一致。
- `fvm flutter build apk --release --no-pub --split-per-abi` 成功；ARMv7、ARM64、x86_64 三份真实 APK 均通过 `apksigner verify`、Release 固定证书、应用 ID、完整版本名称、版本码和 ABI 校验。验签脚本兼容旧版 `Signer #1` 和新版按签名方案标注的 `V2 Signer:` 输出，仍要求单一且精确匹配的签名身份。
- `fvm flutter build apk --debug --no-pub --target-platform android-arm64` 成功，实际 APK 签名与迁移前 Debug 证书一致。
- CI Python AST、工作流 YAML 与渠道引用检查、更新日志校验和 `git diff --check` 通过；待提交文件未发现本轮生成的私钥密码或个人路径。

按项目约定未运行测试。未触发远端 CI、发布安装包或执行覆盖安装，Hub 指针未变化；工作流修改尚未提交推送，本地签名构建成功不代表远端发布已完成。构建与签名报告保存在忽略的 `build/review-fixes/`，包含本机信息，不得原样提交。

## 2026-10-20 提交前完整回归

按用户“commit push，并测试 GitHub Actions 产物”的明确要求执行测试。本节补充前述未运行测试的状态，保留原有 Source Available 许可及 Hub 发布指针。

- `fvm flutter analyze --no-pub`：无问题；本轮修改的 Dart 文件格式检查与 `git diff --check` 通过。
- `fvm flutter test --no-pub --reporter expanded`：511 项全部通过，涵盖目录与详情、应用库、下载续传、历史恢复、各平台安装、重签、客户端更新及界面交互。
- 首轮全量回归暴露 3 项旧重签恢复测试的问题：用清空已恢复的同一个管理器模拟重启，会被防止重复载入的保护跳过。测试改为销毁并重新创建管理器，24 项重签专项及上述全量回归均通过；没有移除生产代码的重复恢复保护。
- `python3 -m unittest discover -s tool/ci -p 'test_*.py'`：23 项通过，包含渠道元数据、发布保护与 Android 签名、版本、ABI 拒绝规则。
- `python3 tool/check_installer.py`：9 项 macOS 原生安装准备检查通过，包括真实 ZIP／DMG、架构、签名分类、路径与多应用拒绝；未执行管理员授权或替换已安装客户端。
- 待提交的源码、配置及文档未检出本轮私钥密码或个人路径，实际签名配置仍被 Git 忽略。

本节记录提交前的本地结果；远端 Actions 构建与实际附件另行核对。Android 前台服务的设备运行、系统时限和真实覆盖更新不能由单元测试或静态验签替代。

## 2026-10-20 GitHub Actions 实际产物验收

功能提交 `a16068f1765d2217e62c856942b0e5d8871b7202` 已推送至 main，[Actions #18](https://github.com/freephilx/huarunwin/actions/runs/39405447996) 的 Android、macOS 与发布任务全部成功。`pre` tag 和 Release 说明均指向该提交及本次运行，版本为 `0.1.0-pre.18`；本节后续仅补充文档，不改变已验证的功能源码。

实际下载并核对同次 Actions 的 Mac 构建附件和 Release 的 Android／摘要附件：

- 共 7 个发布附件：ARMv7、ARM64、x86_64 APK，Mac Universal DMG／ZIP，Android 签名清单及 SHA-256 文件。所有文件的大小和 SHA-256 与 GitHub 资产记录一致，摘要文件中的 6 条记录全部匹配，未残留旧版附件。
- 3 份 APK 均通过 `apksigner verify`，实际证书与本机保存的固定 Debug 身份一致；应用 ID 为 `win.huarun.huarunwin`，完整版本为 `0.1.0-pre.18`，实际版本码依次为 1018／2018／4018。APK 不可调试，ELF 架构与文件名一致，`zipalign -c -P 16 4` 通过，项目许可资源与仓库正文一致，未发现本轮签名密码或 keystore 文件进入产物。签名清单与三份实际文件逐项一致。
- Mac 主程序、安装助手、App 与 Flutter 框架均具有 arm64／x86_64。应用 ID、数字版本 `0.1.0`、构建号 18 及签名资源中的完整版本／debug 渠道正确；`codesign --verify --deep --strict` 通过，实际为 ad-hoc 签名。DMG 验证及只读挂载通过，DMG 与 ZIP 的应用文件及符号链接逐项一致，许可资源正确；挂载已解除。
- 另在独立 Android 13／API 33 ARM64 模拟器上执行 10 项安装器和外部 APK 接收原生测试，全部通过；测试使用 `.updateqa` 身份，结束后确认 QA 包已移除。
- 将本次实际 ARM64 Release 附件安装至同一隔离模拟器，安装与冷启动成功，线上目录正常载入，应用库可进入，设置实际显示 `0.1.0-pre.18`，未发现启动崩溃。通过公开 HTML 取得 FlClash 的真实版本和 APK 资源并开始下载；首次出现通知权限请求，允许后切至桌面，原生 `dataSync` 前台服务与进度通知仍运行。点击通知“取消下载”后服务停止，返回应用库仍有该任务及重试入口；没有安装第三方应用。测试模拟器已停止并移除，未替换日常客户端或更改其数据。

本轮实际远端验收为 main／debug 更新渠道，两平台均为 release 优化构建。正式 tag 的独立 Release 签名此前仅通过本地真实 APK 验证，尚未在 Actions 实跑该渠道；未为验收创建虚假正式版本。Android 实际自覆盖更新、前台服务系统时限及通知拒绝后的行为未在本轮实测，Mac Developer ID／公证、管理员更新和其他平台运行验收范围仍按前述记录。

产物、原始日志、两张运行截图和结构化验收报告保存于忽略的 `build/review-fixes/`，未将私有配置或个人环境信息提交。Hub 发布指针与源码仓库可见性保持不变；私有仓库预发布不作为可匿名下载的公开分发。

## 2026-10-20 GitHub 组织迁移

按维护者要求，将个人账号恢复为 `freephilx`，创建免费的 `huarunwin` GitHub 组织，并将客户端与 Hub 两个公开仓库转入该组织。实际核对个人账号身份保持不变、组织归属为 Organization，`freephilx` 具有有效 Owner 权限；迁移后仓库地址分别为 `huarunwin/huarunwin` 和 `huarunwin/huarunwin-hub`。

迁移前后对比仓库记录：两个仓库的 ID、分支、tag、Actions 开关及默认工作流权限保持一致；客户端 10 项签名 Secrets 的名称及创建、更新时间保持一致，GitHub 不支持回读 Secret 明文。正式版 `v0.1.0` 的 Release 与 8 个附件 ID、文件名、大小和 GitHub 记录的 SHA-256 均保持不变，没有重新编译或替换安装包。

匿名访问迁移后的 Release 页面，以及旧、新两组 Hub `api/updates.json` 地址均返回 HTTP 200；旧 Release 地址正确跳转到组织仓库。另对 Android arm64 APK 与 Mac Universal DMG 的组织下载地址执行匿名 HEAD 请求，均返回 HTTP 200。Hub 的正式与测试渠道指针仍为 `null`。客户端固定更新地址、隐私与安全反馈入口、当前文档和 Hub 本地资料统一使用组织地址；历史验证记录保留当时地址。本轮未运行本地测试或重新编译安装包。

后续核对更新路径时，将 Hub 预备记录 `0.1.0` 的 `downloadUrl` 从尚不存在的 Hub Release 改为客户端仓库已有的 `v0.1.0` Release，相关文档示例同步使用客户端仓库；在线更新元数据仍从 Hub 读取。两个渠道的发布指针继续为 `null`。提交前的 Python AST、工作流 YAML、Bash 及 Hub JSON 语法检查和两个仓库的 `git diff --check` 通过，未运行本地测试。

## 2026-10-20 Windows 打包与 Release 下载徽章

参照 FlClash 的构建矩阵和维护者提供的下载区样式，增加 `windows-2022`／`windows-11-arm` 两个任务，分别生成 x64／ARM64 安装版 EXE 和完整便携 ZIP。独立实现 Inno Setup 模板、运行库收集、架构与版本资源核对，并调整客户端自身更新对安装器的身份检查；原有主程序身份、完整版本、摘要及签名兼容性检查继续保留。Release 正文按 Android／Windows／macOS 展示架构下载徽章及带 GitHub 图标的下载量徽章，链接对应同次发布附件。

本轮实际完成的静态检查：

- 修改的发布脚本及回归用例通过 Python AST 语法解析，Actions 工作流通过 YAML 语法解析。
- Windows 打包脚本和更新脚本通过 PowerShell 7.6.7 解析器语法检查；只解析源码，没有执行脚本中的构建、安装或替换操作。
- `git diff --check` 通过，改动文件未检出个人路径或 GitHub 令牌标记。

补充 Windows 附件完整性和固定版本下载徽章链接的回归用例，按项目约定未运行测试。未在 Windows runner 执行编译、Inno Setup 打包或安装、启动、自身更新验收，也未在 Windows PowerShell 5.1 实际执行更新脚本；上述语法检查不能代替这些验证。本轮未触发远端 Actions、提交推送或修改现有 Release、Hub 发布指针，Windows 安装包从后续成功构建起提供。

## 2026-10-20 预发布切换到 dev 分支

按维护者要求，将分支推送和 PR 目标筛选切换为 `dev`，固定 `pre` Release 的版本生成及发布前最新提交核对均改为读取 `dev`。`main` 推送和面向 `main` 的 PR 不再自动触发工作流；手动选择 `main` 或其他不支持的分支时跳过所有任务，其并发组与 dev 预发布隔离。保留版本 tag 发布及手动运行 dev／版本 tag，未修改 Hub 更新信息来源或发布指针。

工作流 YAML、发布脚本及调整后的回归用例 Python AST 语法解析和 `git diff --check` 通过。回归用例同步包含 main 发布拒绝及 dev 过期提交保护，按项目约定未执行测试，也未运行远端 Actions、创建分支、提交或推送；前述 main 的历史产物验收记录继续保留原有背景。

## 2026-10-20 正式 tag 格式与 Hub 失效记录

按维护者确认，正式 tag 仅使用 `vX.Y.Z`，dev 自动维护的 `pre` 继续作为唯一例外。Actions 的 tag 推送筛选收紧为三段数字，发布脚本另拒绝前导零、缺少 `v`、预发布后缀及构建元数据。正式 tag 使用 release 渠道，dev 继续使用 debug 渠道；调整已有回归用例，保留对 dev 预发布及固定版本下载链接的检查。

匿名读取 Hub 时，两个渠道的 `publishedVersion` 均为 `null`，不会触发更新，但正式渠道仍有指向已删除 `v0.1.0` 的预备记录；该下载页面实际返回 HTTP 404。已在本地 Hub 仓库移除这条失效记录，保持两个渠道指针为 `null`、版本列表为空，并说明 Git tag 的 `v` 前缀不进入更新 JSON 的版本字段。客户端 `changelog.json` 中的随包日志保留，未据此启用在线更新。

Python AST、工作流 YAML、Hub JSON 语法及两个仓库的 `git diff --check` 通过。按项目约定未运行测试，未创建 tag、触发 Actions 或发布安装包；本节代码和 Hub 配置改动尚未提交推送，线上 Hub 内容仍以远端文件为准。

## 2026-10-20 可选更新下载地址

按维护者要求，远端版本记录省略 `downloadUrl` 或将其设为 `null` 时，客户端按已校验的完整版本使用 `https://github.com/huarunwin/huarunwin/releases/tag/v<version>`；显式 HTTPS 地址优先，空字符串、错误类型和不合法地址仍报错。默认规则只生成发布页，不构造安装包直链，也不把预发布版本改为固定 `pre`。显式 `packages` 的来源地址同步使用解析后的发布页，各项安装包 URL 仍须提供。随包日志及 `publishedVersion` 控制规则保持原有行为。

客户端发布／更新文档与 Hub README 已同步说明字段省略方式及旧客户端兼容条件；Hub 两个渠道的发布指针仍为 `null`。补充缺失／null 地址、完整版本、未发布指针、无效显式地址及无顶层地址的 packages 回归用例，按项目约定未执行测试。

修改的三个 Dart 文件通过格式化及 `fvm dart analyze` 静态分析，无问题；Hub JSON 语法和两个仓库的 `git diff --check` 通过。未执行实际在线更新或平台安装验收，未提交推送两个仓库的本地改动。

## 2026-10-20 正式 tag 前校验 Hub 日志

此前创建 `v0.1.0` 时仅核对客户端随包日志，Hub 正式渠道仍为空。新增只读命令 `python3 tool/ci/release.py check-tag vX.Y.Z`，同时校验本地日志与匿名读取的 Hub `main/api/updates.json`：正式渠道须包含精确版本的唯一记录及非空字符串日志，允许预备记录保留 `publishedVersion: null` 或原发布指针，不要求提前存在安装包。正式 tag 的 Actions 在安装工具链前执行同样的校验；dev／PR 保留本地日志检查。

对当时的线上空列表执行 `check-tag v0.1.0`，命令以失败状态报告缺少 Hub 日志；随后补齐并推送 Hub 的 `0.1.0` 预备日志，保留两个渠道指针为 `null`，再次通过公开地址执行同一命令成功。现有 `v0.1.0` tag 未移动，新增 CI 校验仅适用于包含该改动的提交。

发布脚本与回归用例的 Python AST、工作流 YAML、本地 Hub 日志结构及两个仓库的 `git diff --check` 通过。补充渠道隔离、空日志、重复版本、未发布指针、网络与 JSON 失败及 CI 入口的回归用例，按项目约定未运行测试，也未执行平台构建或安装验证。

## 2026-10-20 更新日志统一由 Hub 提供

按维护者要求，删除客户端根目录 `changelog.json` 及其 Flutter 资源声明，移除随包读取与独立日志模型。更新检查和设置日志页共用 Hub 渠道解析；日志页在线读取当前渠道，支持空列表、未发布指针和失败重试。正式 tag 前置校验及 Release 说明只读取公开 Hub 的精确版本，dev 仅使用 debug 渠道的完整预发布版本日志，缺少记录时省略日志段，不借用正式渠道或基础版本记录。

发布流程不再生成或上传日志 JSON 快照；已公开正式版本改为依据来源提交和完整附件集合保留既有内容，不再依赖日志附件作为发布标记。双方 AGENTS、Hub README、客户端功能、架构、发布、更新与隐私文档已同步。前述随包日志和双份日志校验记录仅保留为历史背景。

四个修改的 Dart 文件经 `fvm dart format` 格式化并通过 `fvm dart analyze`，无问题；发布脚本及回归用例通过 Python AST 解析，工作流与 pubspec YAML、Hub JSON 和两个仓库的 `git diff --check` 通过。删除本地日志文件后，`python3 tool/ci/release.py check-tag v0.1.0` 仍通过公开 Hub 校验。按项目约定未运行测试，未进行页面运行、平台构建或安装验证；现有 tag 未移动，Hub 发布指针未推进。

## 2026-10-20 CI Flutter 安装与 Windows 打包修复

核对 [Actions #25](https://github.com/huarunwin/huarunwin/actions/runs/39427438624) 的实际日志：旧 `v0.1.0` 指向提交 `a4b69d1`，检查、Android 签名构建及两种 macOS DMG 构建均成功；Windows 两个任务失败，最终 Release 任务跳过。

- x64 已完成 Flutter 编译，随后收集 Visual C++ 运行库时，将 `v143` 工具集目录名转换为 `System.Version` 导致失败。打包脚本先筛选可解析的数字版本目录，再按版本排序并查找对应架构的运行库。
- ARM64 在安装 FVM 时失败：FVM 4.3.2 的 ARM64 压缩包实际提供 `fvm.bat`，旧流程只查找 `fvm.exe`。按维护者要求改用 FlClash 的 CI 方案，全部构建任务通过固定提交的 Flutter Action 读取 `.fvmrc`，不再安装 FVM。Windows ARM64 使用 `master` 安装通道检出精确版本 tag，其他平台使用 stable SDK；构建前核对实际版本。本机命令与本机执行构建脚本仍使用 FVM。

已核对 FlClash 工作流、Flutter Action 的版本文件读取及 tag 检出实现，以及官方 Flutter 3.47.6 Windows stable 清单仅包含 x64 的事实。双方项目约定、客户端运行与发布文档同步区分本机和 CI。Hub 的更新协议、预备日志和两个发布指针保持不变。

提交前，修改的 Python 脚本、工作流 YAML、Windows 打包及工作流 PowerShell 命令、Hub JSON 和两个仓库的 `git diff --check` 均通过语法或差异检查。本机 `python3 tool/ci/build.py setup` 仍经 FVM 成功核对 Flutter 3.47.6；`python3 tool/ci/release.py check-tag v0.1.0` 通过匿名远端 Hub 校验。本地未运行测试，远端构建与既有检查将在重建 tag 后由 Actions 执行。

首次切换后的 [Actions](https://github.com/huarunwin/huarunwin/actions/runs/39434108622) 中，两种 Windows 的 Flutter Action 安装成功，但首次执行 `--version --machine` 时 SDK 初始化输出导致 JSON 解析失败。版本核对增加一次普通 `--version`，先完成冷启动初始化，再单独读取机器格式版本；继续要求实际版本精确匹配 `.fvmrc`。

第二轮 [Actions](https://github.com/huarunwin/huarunwin/actions/runs/39434938256) 中，两个 Windows SDK 版本校验、应用编译及数字版本运行库目录选择均通过；ARM64 在打包架构检查中发现运行库目录中的不匹配 DLL，x64 在安装器身份检查中失败。运行库收集改为按实际 PE 架构筛选，并通过 dumpbin 检查受管理运行库依赖完整性；安装器编译输出完整日志，身份核对输出实际版本字段以便诊断，继续严格拒绝错误身份和版本。

第三轮 [Actions](https://github.com/huarunwin/huarunwin/actions/runs/39437166742) 的 x64 安装器已编译成功；实际版本资源显示 Inno Setup 6.7.1 在厂商、产品、版本及安装器标记后填充 ASCII 空格，原精确比较误报身份错误。CI 和客户端 Windows 自身更新校验同步仅去掉这些尾部 ASCII 空格，再执行原有精确身份、完整版本及安装器标记比较；不移除前导字符、不降低签名或摘要要求。两个修改的 PowerShell 脚本通过解析器语法检查，实际安装和更新交接尚未在本机执行。

最终以提交 `b2662242aba13aac639a6f65140f36d80d4442d3` 重建 `v0.1.0`，[Actions #29](https://github.com/huarunwin/huarunwin/actions/runs/39438644584) 的检查、Android、Windows x64／ARM64、macOS Intel／Apple Silicon 和 Release 发布任务全部成功。CI 中 32 项 Python 测试、Flutter 静态分析与测试、Mac 安装器检查通过；两个 Windows runner 均核对到 `.fvmrc` 指定的 Flutter 3.47.6，完成运行库依赖、PE 架构及安装器身份检查。

发布后匿名核对 [v0.1.0 正式版](https://github.com/huarunwin/huarunwin/releases/tag/v0.1.0)：

- Release 为公开正式版，正文中的源码提交与 Actions 链接对应上述运行，远端 tag 指向同一源码提交。
- 附件恰好 11 个且均非空：3 种架构的 Android APK、2 种架构的 Windows 安装版 EXE 与便携 ZIP、2 种架构的 macOS DMG、Android 签名清单及 SHA-256 文件；全部实际下载地址的匿名 HEAD 请求返回 HTTP 200。
- SHA-256 文件的 10 条记录与 GitHub 附件记录的摘要逐项一致；实际下载的摘要文件与签名清单也通过摘要核对。签名清单含 3 份正式渠道 APK，应用 ID 为 `win.huarun.huarunwin`，版本均为 `0.1.0`，各文件摘要与清单一致。本轮没有重新下载全部安装包做本地验签。

本轮未执行 Windows 实际安装、启动或客户端自身更新交接，打包成功不代替这些运行验证。Hub 的预备日志保持不变，两个 `publishedVersion` 仍为 `null`；未启用客户端在线更新提示。后续仅补充本节验证记录，已发布 tag 保留在上述源码提交。

## 2026-10-20 Android 机场与 VPS 购买／访问 WebView

Android 的机场与 VPS 目录、详情保留原生展示，购买、访问网站及“查看网页”入口改为应用内 WebView；站内详情、分类、分页及安装包下载仍按原有流程处理。网页容器保留原始 URL、查询参数与锚点，机场购买仍使用原始 `/jichang/{id}/buy`；网页内 HTTP／HTTPS 导航继续留在应用内。复用纠错页的返回、下拉刷新及失败重试，纠错入口继续单独同步主题。

`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试；本轮未构建安装包、未进行 Android 设备运行验证，真实网页跳转和手势仍需设备验收。


## 2026-10-21 内容来源切换与一次性 GitHub 镜像

设置新增“自动／华润赢网站／GitHub 镜像”，保存选择及最近成功来源。目录、详情、分页及站内图片按所选来源加载；网络故障回退仅适用于自动模式。HTML 缓存按来源隔离，显式切换使旧请求及旧页面结果失效；应用库保留本机安装事实并重新取得版本详情。下载、购买、纠错、分享及外部链接保留原地址。

镜像以一次性匿名抓取生成，已发布到 [huarunwin/huarunwin-static](https://github.com/huarunwin/huarunwin-static)，提交 `deed1ecec6e4a976bd71281f97d303d7bcec922d`。收录 2,948 个 HTML 页面及 1,345 个资源文件；28 个已返回 404 的旧候选路径未收录，已识别的站内引用资源无抓取失败。再次读取首页、VPS、机场、动态、人物及文章目录后，去掉脚本与预加载标记的正文 DOM 一致；本次仍按实际抓取窗口记录，不将其称为某次构建的原子备份。

已完成的检查：

- GitHub 确认仓库公开、默认分支为 `main`、未启用 Pages，完整文件树含 4,295 个文件（包含 README 与忽略规则），未截断。
- 匿名读取 12 个 Raw 文件，覆盖首页、各主要栏目、应用详情、VPS／机场分页、文章及两种图片格式，均为 HTTP 200，SHA-256 与本地快照逐一一致。HTML 响应为 `text/plain; charset=utf-8`，由客户端镜像请求单独接受。
- 发布文件检查未发现源码映射、符号链接、开发者真实本机路径、GitHub 访问令牌或私钥标记；网站源码及私有构建产物未复制进镜像。同步脱敏旧验证记录中的设备标识，历史提交未改写。
- 修改的 Dart 文件经 FVM 格式化，`fvm flutter analyze --no-pub` 无问题；差异检查通过。

按项目约定未运行测试，未构建安装包或进行 Android 真机的来源切换、网络失败与离线恢复验证。网站仓库保持干净，打包、部署和同步脚本未修改；未配置镜像自动同步。客户端源码改动留在工作区，未提交或推送；镜像仓库的提交与推送已单独完成。

## 2026-10-21 Android 内容来源页面背景修复

“内容来源”原先将不绘制整页背景的 `ContentPage` 直接作为独立路由，缺少其他设置子页使用的页面容器，Android 可露出黑色底层。现补齐 `Scaffold` 与 `PageSafeArea`，使用统一主题背景并处理系统安全区，保留来源选择与返回行为。

`fvm dart format lib/ui/settings.dart`、`fvm flutter analyze --no-pub` 和 `git diff --check` 通过。按项目约定未运行测试，本轮未进行 Android 真机验证。

## 2026-10-21 GitHub 版本加载状态与 Debug 日志

根据 Android FlClash 更新弹窗的失败截图，修正“版本读取失败”仍显示加载文案，以及等待选择弹窗关闭时底下更新按钮继续转圈的问题。GitHub Release HTML 请求新增 30 秒总时限与超时取消；初始版本／资源选择和切换新增 45 秒总时限，迟到结果不得覆盖错误或新选择。网络、超时及 HTTP 状态分别提示，保留重试和网站下载入口。

按维护者要求，新增仅 Debug 模式输出的 `[GitHub]` 日志，覆盖共用客户端的 GitHub／Raw 请求准备、当前版本 UA、耗时、状态、重定向，以及版本／资源解析、缓存、选择和失败阶段。日志不输出凭据、查询参数、完整请求头、响应正文、连接 IP／端口或本机路径，不上传到远端；启用方式见[运行与构建](development.md)。

六个相关 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 无问题，`git diff --check` 通过。按项目约定未运行测试；本轮没有重新构建、安装、重启或操作 Android 真机，等待维护者热重启调试会话后手动复现。当前只确认加载状态和诊断代码已修改，手机访问 GitHub 失败的实际原因仍需日志确认，未据电脑请求成功推断真机网络正常。

## 2026-10-21 缩短内容来源切换等待

目录、详情及分页 HTML 改为每个来源整次请求最多 5 秒，连接与发送阶段各 3 秒；总时限包含请求准备及重定向，自动模式超时后立即尝试另一来源。固定来源使用相同上限但不切源。每次尝试独立取消，避免一个页面超时取消其他并发请求；显式切换来源和销毁仓库仍取消全部旧请求，并保留修订号校验。原有缓存回退和不切源的错误类别保持原规则，图片、GitHub Release 版本选择及安装包下载继续使用各自时限。

`fvm dart format lib/data/repository.dart`、`fvm flutter analyze --no-pub` 和 `git diff --check` 通过。按项目约定未运行测试，未进行 Android 真机或受限网络下的切源计时验证。

## 2026-10-21 应用库与其他窄屏页签的标题行对齐

应用库的导入加号带有至少 48 dp 的触控区域，原共用标题行按内容决定高度，无操作按钮的其他窄屏页签只有标题文字高度，导致下方搜索框位置不同。`PageHeader` 现统一使用 48 dp 最小行高，大字号或标题换行仍可自然增高；加号、返回和其他顶部操作继续保留原有触控范围及行为。

`fvm dart format lib/ui/page_components.dart`、`fvm flutter analyze --no-pub` 和 `git diff --check` 通过。按项目约定未运行测试，未操作 Android 真机验证页面对齐和大字号显示。

## 2026-10-21 应用库统一进入应用管理

应用库点击条目统一打开“应用管理”，在同一滚动页面展示本机版本、公开版本与更新状态、安装包及资源；没有本地安装包时也保留已确认的本机信息和可用操作。匹配目录的应用提供“检查更新”和次要入口“查看应用介绍”。多个已安装身份分别显示并提供打开入口，多份安装包继续逐份安装、重签、分享与删除，不自动选定对象。

管理页通过现有 `DownloadsPage` 承载概览和文件控件，共用应用库的刷新与状态，安装直接复用当前文件页的处理流程。Android 在管理页停留期间保留已知包名，删除下载记录后继续向系统核对；文件为空时显示“暂无本地安装包”。开始新下载继续切回原有应用库的下载任务筛选。同步更新产品约定、功能和结构文档。

四个相关 Dart 文件经 `fvm dart format` 检查，`fvm flutter analyze --no-pub` 无问题，`git diff --check` 通过。按项目约定未运行测试，未构建、安装或操作 Android 真机；待手动验证有／无安装包、多个身份、删除最后一份安装包及刷新失败场景。

## 2026-10-21 机场与 VPS 详情连接失败排查

通过 ADB 读取 Android 真机当前页面、内容来源偏好与应用日志：详情显示“详情暂时不可用”，内容来源为自动，最近成功来源为 GitHub 镜像。机场与 VPS 的 Raw HTML 请求均在 TLS 握手阶段失败，被 Dio 包装为 `unknown`，原自动切源分支没有处理此类连接中断。目录仍可显示已有缓存，不能据此判断详情请求正常。

内容请求现仅将 Dart 明确报告的 `HandshakeException('Connection terminated during handshake')` 且无底层错误码的情况纳入自动切源；证书校验失败、其他 TLS 错误、固定来源、取消及原有请求时限保持原行为。

在同一真机临时选择网站来源后，Nexitally 奶昔的套餐详情及 VMISS `KR.SEL.INTL.Basic` 的报价、规格和介绍均正常显示。排查后已恢复自动模式，最近成功来源为华润赢网站，并向匹配设备与当前工作区的既有 Flutter 调试会话请求热重载。

`fvm dart format lib/data/repository.dart`、`fvm flutter analyze --no-pub` 通过。按项目约定未运行自动化测试，未重新构建或安装 APK；本轮确认了真机网络失败及网站来源恢复，未单独验证修复后的镜像优先自动切源过程。

## 2026-10-21 提交前针对性回归

按维护者本次测试要求，运行应用库、文件页及刷新、内容仓库、机场／VPS 详情与下载按钮的现有回归用例。检查发现文件页将 Future 赋值表达式直接用作 `setState` 回调，会触发 Flutter 调试断言；已改为同步语句块。下载按钮用例同时补齐包版本插件的模拟数据，使实时 User-Agent 的请求准备可在测试环境完成。

修复后，上述六个测试文件共 62 项检查全部通过。检查范围不代替 Android 真机的安装、页面和系统交接验证；真机结果在实际执行后另行记录。

## 2026-10-21 Android 应用管理卸载入口

应用管理顶部本机信息卡片增加用户主动卸载：单个已安装身份在“打开／更新”下方、“检查更新”“查看应用介绍”之后提供红色文字“卸载应用”；多个身份在各自包名下分别提供“打开”和“卸载”，未确认已安装时隐藏。卸载确认显示名称、所选实际包名和已读取版本，提示应用数据会清除、APK 与下载记录保留；取消或关闭确认框不调用系统卸载。

原生通过普通 `REQUEST_DELETE_PACKAGES` 请求权限和显式系统 `ACTION_UNINSTALL_PACKAGE` 界面交接，交接前重新检查所选包名，安装与卸载互斥。返回只表示系统界面关闭，共用应用库的本机及文件刷新再次核对实际状态，不据回调直接标记已卸载；取消、失败和进程中断不删除安装包或下载记录。产品约定、功能、安装、结构及离线隐私说明同步更新。

使用 `.fvmrc` 固定的 Flutter 3.47.6，`fvm dart format lib/services/downloads.dart lib/ui/app_library_overview.dart lib/ui/app_library_page.dart`、`fvm flutter analyze --no-pub`、`fvm flutter build apk --debug --no-pub --target-platform android-arm64` 和 `git diff --check` 通过。按项目约定未运行测试，未安装本轮 APK 或在设备上执行卸载；单／多身份、大字号、系统确认与取消、受限卸载、返回刷新及进程中断仍待实测。

## 2026-10-21 应用管理跨平台卸载

按后续平台范围要求，将同一“应用管理”次要卸载操作扩展到桌面，并为 iOS 提供系统指引。macOS 在确认前读取实际应用包信息，原生交接前复核路径、Bundle ID 和版本，拒绝系统、自身及运行中的应用，通过 Finder 移到废纸篓；失败保留原状态并定位 Finder。Windows 查询真实 HKCU／HKLM 卸载注册项，多个身份分别选择，重读身份、名称及版本后使用标准本地卸载 EXE 或 MSI；不可安全解析的命令交给系统应用管理，另提供通用系统入口。Linux 查询发行版数据库，按实际包名精确匹配，在系统终端及授权中交给包管理器核对依赖并确认；不自动同意、不执行 purge／autoremove。受管理 AppImage 通过 gio 移到回收站，目录及符号链接检查不通过时拒绝，不永久删除文件。iOS 仅展示主屏幕与储存空间指引，没有使用私有接口。

本机安装状态与“可打开”分开处理，Windows／Linux 缺少可靠可执行路径时显示已安装和管理操作；发行版 epoch／revision 保留原值展示，不作为上游预发布版本比较。多个真实桌面安装身份分别展示，不自动指定打开或更新对象。交接或回调不直接标记已卸载；返回、重新激活及手动刷新后重新核对。下载文件与历史保留，相关产品、功能、安装、结构及离线隐私说明同步更新。

使用 `.fvmrc` 固定的 Flutter 3.47.6，所改 Dart 文件格式化、`fvm flutter analyze --no-pub`、`fvm flutter build macos --debug --no-pub`、`fvm flutter build ios --simulator --debug --no-pub`、`fvm flutter build apk --debug --no-pub --target-platform android-arm64` 和 `git diff --check` 通过。按项目约定未运行测试；构建结果未安装或启动，本轮没有对真实应用执行卸载。当前主机未提供 Windows／Linux 构建工具链，因此两者原生构建、真实卸载程序、系统终端、依赖确认、权限拒绝及回收站兼容性仍待对应平台验证；macOS Finder 确认与权限、取消、运行中保护、各平台多身份及返回刷新也尚未运行验收。新增内容已检查无个人环境标记。

## 2026-10-22 macOS 卸载权限不足时的系统授权

针对普通权限移到废纸篓被拒绝的问题，macOS 仅在系统返回权限错误时提示“需要管理员授权”，再次展示目标名称、路径、Bundle ID 与本机版本；确认“授权并卸载”后，后台系统授权调用内置受限 `trash` 助手。页面显示等待状态并禁止重复卸载，取消或失败保留文件及记录，随后重新核对本机状态。

助手核对发起客户端及用户、应用路径、设备／inode、Bundle ID、版本、系统保护与运行状态；废纸篓由普通用户预先取得，授权后核对其路径、归属、权限及同卷关系，通过目录句柄执行不覆盖已有文件的移动，重名时使用唯一名称。不使用 root 废纸篓、不跨卷复制后删除、不永久删除或改变应用权限，不清理应用外的数据；其他失败保留 Finder 手动处理入口。产品约定、功能、安装、结构和离线隐私说明同步更新。

所改 Dart 文件格式化、`xcrun swiftc -typecheck macos/Installer/main.swift macos/Runner/InstallerProcess.swift`、`fvm flutter analyze --no-pub`、`fvm flutter build macos --debug --no-pub` 和 `git diff --check` 通过。按项目约定未运行测试；未安装或启动本轮产物，未请求管理员授权，也未对真实应用执行移动或卸载。系统授权确认及取消、实际权限拒绝、废纸篓重名、目标变化、运行中保护与返回刷新仍待交互验证；本轮未重新构建其他平台。

## 2026-10-22 编译与卸载回归实测

按维护者明确要求，重新编译并运行测试。`fvm flutter build macos --debug --no-pub`、`fvm flutter build apk --debug --no-pub --target-platform android-arm64` 和 `fvm flutter build ios --simulator --debug --no-pub` 均通过；macOS 实测启动的是本轮编译产物。

应用库、已安装应用、下载刷新、安装流程与 Linux 安装器的 49 项既有回归通过；新增 `test/app_library_uninstall_test.dart` 的 4 项界面回归通过，覆盖取消卸载不调用原生、取消应用内授权后可重试、模拟系统取消后清除等待状态并保留文件记录，以及原生交接返回后按实际查询结果刷新状态。等待授权期间卸载按钮不可重复操作，原生返回但目标仍安装时继续保留卸载入口。

`python3 tool/check_installer.py` 通过 ZIP／DMG 准备、架构及签名分类、越界符号链接、路径穿越、多应用歧义和未准备安装请求检查，未启用 `--install-fixture`。另直接调用本轮产物内的 `trash` 助手，确认普通用户不能绕过系统授权执行特权移动。

macOS 以唯一 Bundle ID、路径及标记的临时应用做实际界面测试，未卸载现有应用：

- 多个已安装身份分别展示；确认框对应所选临时应用的实际路径、Bundle ID 与版本，取消后应用保留。
- 确认框打开后修改临时应用版本，原生拒绝卸载并刷新版本；临时应用运行时拒绝卸载，退出后可重试。
- 普通权限卸载成功，临时应用实际移入原用户废纸篓，页面随后移除该已安装身份；已有应用及应用包外的保留标记未变化。
- 仅对临时副本设置删除拒绝 ACL，成功触发“需要管理员授权”；取消应用内授权后副本保留，卸载入口可重试，继续操作后客户端显示等待系统授权状态。

新增测试文件格式检查、`fvm flutter analyze --no-pub`、`git diff --check` 及新增内容的个人环境信息检查通过。

真实系统认证窗口受自动化工具的安全限制，工具不能读取或操作，需要维护者在系统窗口完成或取消；权限测试副本等待本次请求结束后再清理。当前未把特权助手实际移动、废纸篓重名处理或真实系统取消记为实测通过；界面回归中的系统取消使用模拟结果。Windows／Linux 原生构建及真实卸载、Android 设备卸载和 iOS 系统指引尚未运行验收。

## 2026-10-22 jsDelivr 内容镜像

“内容来源”新增“jsDelivr 镜像”，通过 `https://cdn.jsdelivr.net/gh/huarunwin/huarunwin-static@main/` 读取现有公开快照。自动模式优先最近成功来源，其余按网站、GitHub Raw、jsDelivr 的顺序各尝试一次；每次 HTML 请求仍以 5 秒为上限，全部无响应时合计约 15 秒。固定来源不切换，HTML 与站内图片共用候选顺序，图片失败不改变全局偏好。jsDelivr 的 HTML 缓存独立存入 `jsdelivr/`，旧网站与 GitHub 缓存路径保持兼容；分享、购买、下载及纠错继续使用原地址。

已匿名读取首页、FlClash 详情、机场目录、VPS 目录、Nexitally 奶昔详情及一份 SVG 图片，对应 GitHub Raw 与 jsDelivr 均返回 HTTP 200，无地址重定向，六份文件的 SHA-256 逐一相同。HTML 响应为 `text/plain; charset=utf-8`，已纳入 jsDelivr 的响应类型检查；CDN 对分支内容另有缓存，客户端刷新不会清除该缓存。新增来源同步纳入脱敏的 Debug 网络诊断，产品约定、功能、结构、内容来源及离线隐私说明已更新。

所改 Dart 文件经 FVM 格式化，`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行自动化测试；本轮未构建或安装 APK，也未进行 Android 真机的来源切换、故障回退或缓存恢复验证。未修改网站、静态镜像或 Hub 仓库，未提交或推送。

## 2026-10-22 macOS 卸载授权后的废纸篓访问修复

针对管理员授权后仍提示 `Operation not permitted` 的反馈，系统日志确认受限助手访问用户废纸篓时被完整磁盘访问保护拒绝，另有客户端的 App 管理权限拒绝记录。原助手使用 `O_RDONLY` 打开目录，额外请求了读取废纸篓内容的权限；现改用 `O_SEARCH` 句柄核对目录属性及执行同卷移动，保留原用户归属、设备／inode、身份、运行状态、符号链接及不覆盖目标的检查。

废纸篓访问失败与实际移动失败分别处理。移动仍被权限拒绝时，应用内说明管理员授权与 App 管理权限相互独立，提供打开“隐私与安全性 → App 管理”的系统设置入口；取消或设置打开失败均保留卸载重试入口及文件记录，返回后须重新确认，不自动重试卸载。安装流程与离线隐私说明同步更新。

`xcrun swiftc -typecheck macos/Installer/main.swift macos/Runner/InstallerProcess.swift`、所改 Dart 文件格式检查、`fvm flutter analyze --no-pub`、`fvm flutter test --no-pub test/app_library_uninstall_test.dart` 的 7 项检查及 `fvm flutter build macos --debug --no-pub` 通过。新增 3 项界面回归覆盖权限指引取消、打开设置不重复卸载及设置打开失败的手动路径提示。另用独立临时目录验证：在仅有写入／搜索权限、没有目录读取权限时，旧读取方式被拒绝，新句柄仍可核对归属并完成保留内容的同卷移动。

已重新启动本轮 macOS 构建，确认应用库及原目标的应用管理页正常载入。未对真实应用执行卸载，未授予或更改系统隐私权限；本轮未将真实管理员授权后的移动或系统设置跳转记为实测通过。其他平台未重新构建。

## 2026-10-22 自动内容来源保持 2 小时

自动模式在回退成功解析后优先使用该来源 2 小时，普通成功请求不延长保持期；最近成功来源与起算时间在同一偏好记录中串行保存，重启后沿用剩余时间。到期后的下一次实际 HTML 网络请求重新按网站、GitHub Raw、jsDelivr 尝试，不启动后台探测或清除有效缓存；旧记录缺少起点、时间无效或时钟回拨时同样从网站开始。当前来源失败仍可立即切换，固定来源继续保持固定。

应用目录、详情、公开栏目和应用库的手动刷新立即重置保持期，同一次应用库刷新的目录与版本详情检查复用成功来源；其他页签已有的目录加载不会阻止新的主动刷新。来源选择代次阻止迟到请求恢复旧偏好或延长保持期，设置刷新先等待来源记录保存，并忽略读取期间已失效的来源状态。站内图片继续跟随最近成功来源，图片和缓存读取不改变保持期。

所改 Dart 文件经 `fvm dart format` 格式化，`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行自动化测试；本轮未构建或安装客户端，未进行 Android 真机的 2 小时等待、重启恢复、手动刷新或并发故障回退验证。产品约定、设置文案、内容来源、功能、结构及隐私说明已同步。

## 2026-10-23 宽屏导航名称统一

宽屏侧栏的“应用”分组更名为“发现”，与窄屏底部导航一致；共用标题同步用于折叠提示及无障碍名称。分组展开、分类入口和选中状态逻辑保持原有行为，既有图标栏提示断言及相关产品文档已同步更新。

`fvm dart format lib/ui/home.dart test/typed_applications_test.dart`、`fvm flutter analyze --no-pub` 与 `git diff --check` 通过。按项目约定未运行测试，本轮未构建或进行设备界面验证。

## 2026-10-23 macOS 与 Android 编译及回归

按用户明确要求，基于同步后的 `main`（`ab19eb2`，版本 `0.5.2+8`）执行完整检查，发现并修复两处问题：

- 设置页下拉刷新的既有 Widget 测试稳定出现 `pumpAndSettle timed out`，与正式 tag 工作流失败原因一致。内容来源写入队列原先在构造时预建空 Future，跨测试异步环境等待导致刷新无法结束；现仅保存实际待完成的写入，完成后清理引用，同时保留写入串行化和刷新等待。既有刷新用例通过，并新增 9 项检查覆盖来源顺序、jsDelivr 实际仓库回退、原始内容 URL、两小时保持及重启恢复、到期或时钟回拨、手动重试、显式切源、迟到结果、并发写入和旧偏好兼容。
- Android 原生的无效签名用例在构造 APK 夹具时，流式 ZIP 读取将填充内容视为重复的空名称条目，提前抛出 `ZipException`。改为从 ZIP 中央目录复制真实条目，并先验证夹具签名确实无效，再检查客户端拒绝更新且不申请安装权限。

本轮实际通过的检查：

- `fvm flutter pub get --enforce-lockfile`、`fvm flutter analyze --no-pub`；完整 `fvm flutter test --no-pub --reporter expanded` 共 **532 项通过**。
- `python3 -m unittest discover -s tool/ci -p 'test_*.py'` 共 **32 项通过**。
- `python3 tool/check_installer_process.py` 的 5 项进程检查、`python3 tool/check_installed_apps.py` 的 4 项本机应用识别检查，以及 `python3 tool/check_admin_helper.py` 的普通用户 XPC 身份及路径检查通过。
- `python3 tool/check_installer.py --install-fixture` 的 **18 项检查通过**：包含 ZIP／DMG 准备、签名分类、路径防护、普通权限安装、原子替换、失败保留旧应用、拒绝退出和正常退出后替换。仅使用唯一命名的临时应用，结束后已清理。
- `python3 tool/check_self_update.py` 的 **9 项检查通过**：临时应用升级及重新启动、预发布版本、身份／渠道／签名检查、降级拒绝、退出前取消和多实例保护。
- 修复后重新执行 `fvm flutter build macos --release --no-pub` 和 `fvm flutter build apk --release --no-pub`，均成功；Android Debug 构建也通过。在 Android 13 arm64 模拟器运行 `./gradlew :app:connectedDebugAndroidTest -Ptarget-platform=android-arm64`，**35 项通过，0 失败、0 跳过**。
- macOS 产物包含 arm64 和 x86_64，`codesign --verify --deep --strict` 通过；最终 APK 的 `apksigner verify --verbose` 通过，包身份、版本及三种 ABI 与构建配置一致。签名完整性检查不代表 Developer ID 公证或第三方安全认证。

macOS 在 Apple Silicon 上实际启动 Release，检查宽屏及折叠侧栏的“发现”、搜索与详情返回、jsDelivr 来源切换与内容加载、自动模式恢复、机场目录和应用库刷新；最终构建重启后仍可正常加载。Android 最终 Release APK 在模拟器安装成功，冷启动完成，主 Activity 保持前台运行，所采集的应用日志未发现崩溃或未处理的 Flutter 异常。

本轮没有连接 Android 真机；Android 页面行为由 Flutter Widget 测试覆盖，原生安装／重签／改包等由模拟器 instrumentation 覆盖，未将其写成真机逐页验收。Intel Mac 仅验证编译架构，未在 Intel 硬件运行；未重复进行真实管理员认证或替换用户已安装应用。构建中的第三方弃用／SDK 工具版本提示不影响本轮检查通过。两小时策略使用受控的持久化时间验证，没有实际等待两小时。

日志和安装包保留在忽略的 `build/qa-2026-10-23/`、`build/app/outputs/flutter-apk/` 与 `build/macos/Build/Products/Release/`；所改 Dart 文件格式及 `git diff --check` 通过。未修改 Hub 发布信息，本轮结果为本地验证，不代表旧 tag 的远端工作流已重新通过。

## 2026-10-24 下载目录参照 Komi Store

桌面新安装及恢复默认使用系统下载目录下的 `HuaRunWin Downloads`；系统目录无法取得时尝试用户主目录的 `Downloads`。Android 默认按主外部卷应用专用 `files/Download`、`files/downloads` 的顺序检查可写性，均不可用时使用内部 `files/downloads`。已有目录偏好与文件保留原位置；安装校验及 FileProvider 同时兼容新旧两个外部子目录。

`fvm dart format`、`fvm flutter analyze --no-pub`、FileProvider XML 解析及 `git diff --check` 通过。已补充目录选择回退的用例，并调整现有原生用例以覆盖新旧外部目录；按项目约定，本轮未执行测试、平台构建或模拟器验证，不将上一轮结果视为本次改动的运行验证。

## 2026-10-24 Android 真机下载目录跳转

按用户要求，通过 ADB 在 Android API 36 真机操作“设置 → 应用目录 → 下载目录”。原安装包尚未包含原生 `openDirectory` 功能，点击后显示通用的“无法打开下载目录，请检查文件夹是否可访问”，并非本轮观测到的系统权限拒绝。界面增加 `MissingPluginException` 的独立提示，说明需要更新安装包，避免误报为目录访问问题。

完成 Debug APK 构建并保留应用数据覆盖安装后，实测结果如下：

- 默认位置为应用专用的外部 `files/Download`；“打开目录”明确说明 Android 的访问限制。“修改目录”从公共 `Download` 开始，两者不是同一个目录。
- 在公共 `Download` 下创建唯一命名的临时空文件夹，通过系统选择器选择并授权后，设置显示其完整路径。点击“打开目录”，从系统打开方式中选择“文件”，准确进入该文件夹，没有权限报错，也没有进入文件夹选择模式。
- 再次点击“修改目录”，系统选择器从当前自选文件夹开始；取消选择后原设置保留。
- 验证结束通过应用恢复默认，确认自选目录设置已清除，并删除本轮创建的临时空文件夹；已有下载文件与应用数据保留。

`fvm dart format lib/ui/settings.dart`、`fvm flutter analyze --no-pub`、`fvm flutter build apk --debug --no-pub --target-platform android-arm64`、`git diff --check` 与新增内容的个人环境信息检查通过。本轮仅验证上述真机交互，未运行自动化测试、模拟器或其他平台检查；没有将默认应用专用目录记为可由外部文件管理器打开。

## 2026-10-24 Android 默认下载目录浏览修复

按用户再次反馈，通过 ADB 在 Android API 36 真机复现默认目录仍直接提示访问限制。上一轮只确认了自选公共文件夹可打开，未完成默认应用专用目录的浏览能力。本轮新增只读 `DownloadDocumentsProvider`，将当前实际下载目录中的完成文件通过标准文档接口交给系统文件管理器，保留原下载位置及应用内安装流程，不再要求用户先修改目录。

原生核对三个已知应用专用根目录的精确路径，文档 ID 与根目录绑定，读取时拒绝路径穿越和符号链接；根目录历史文件、历史备份、隐藏文件、下载与重签临时文件不可浏览或读取。文档接口不提供写入、新建、删除能力，受系统 `MANAGE_DOCUMENTS` 权限和临时 URI 读授权保护。补齐文档祖先路径，避免系统文件界面因无法定位而退回公共下载目录。优先解析支持目录浏览的系统文档应用，以新文档任务打开，避免部分系统“打开方式”选择器丢失任务标记后恢复旧子目录；没有匹配的系统处理方时仍交给常规目录打开方式。

最终 Debug APK 保留应用数据覆盖安装到真机，实际验证：

- 在默认外部 `files/Download` 中创建唯一临时目录和文本文件。点击“打开目录”直接进入系统“文件”的“华润赢 → 下载目录”，可进入该子目录并看到实际文件。
- 同目录中的隐藏文件、`.part` 和 `.part.json` 夹具没有显示。未获 URI 授权的外部查询被系统拒绝。
- 文件管理器停留在子目录时返回客户端，再次点击“打开目录”，准确进入当前下载根目录，没有恢复旧子目录或打开公共 Download。
- 结束后删除本轮创建的全部夹具，核对下载目录仍为原默认设置；没有修改用户的自选目录偏好或删除已有下载文件。

`fvm dart format`、`fvm flutter analyze --no-pub`、Android arm64 Debug APK 构建、`:app:assembleDebugAndroidTest`、`git diff --check` 及新增内容的个人环境信息检查通过。新增 6 项原生回归覆盖目录定位、读文件、只读限制、隐藏与临时文件、根目录范围及路径逃逸；测试 APK 安装被真机系统以 `INSTALL_FAILED_USER_RESTRICTED` 拒绝，因此这些自动化用例仅编译通过，未执行。真机界面验证通过 ADB 点击及截图核对完成；本轮未运行模拟器或其他平台，也未将其他文件管理器和失效 SAF 授权记为已验证。

## 2026-11-01 底部页签视觉与交互对齐

参照 FlClash 当前浮动底栏独立调整选中胶囊宽度、双层阴影、标签字重与字距、圆润实心图标，以及按压抬升、弹性回落和悬停反馈。桌面 600–899 dp 与窄屏共用浮动组件，沿用原有页签与页面状态。

本机 macOS Debug 已热更新，复核五个页签的选中与标题切换、横向拖动释放，以及 460 dp、800 dp 底栏和 1100 dp 侧栏之间的布局与当前页签保留；检查浅色和深色底栏的层次后，恢复浅色及窄窗口。调试进程在热重载后残留旧的 macOS 无障碍节点错误，热重启未清除，因此重新构建并启动当前调试进程，再次核对侧栏切换到底栏、窗口缩窄和拖动返回发现页的界面与无障碍树。所改 Dart 文件的格式化、定向静态分析和差异空白检查通过。

按用户约定未运行自动化测试。Android、iOS、Windows、Linux、系统大字号与减少动画设置尚未在本轮实际设备验证，不将源码支持记为平台验收。

## 2026-11-15 补齐 7 日评分变化与卡片统计展示

网站当前公开 HTML 的商店统计已包含 7 日净变化，客户端此前只解析「评分数」。现从桌面 `7日评分变化`／手机 `7日变化` 两种标签按区块顺序只取一个精确值，不相加；支持 `+N`／`0`／`-N` 与千分位，百分比、`data-missing` 和没有 7 天基线的条目保持未知。`CatalogApp` 增加字段与序列化，详情重建时透传；目录与详情缓存仍为原始 HTML，不需要缓存迁移或本地补数。

展示按网站双列结构重做：评分数排序的卡片与有 7 日变化数据的综合排序卡片显示「7日评分变化／评分数」，窄屏详情元信息栏单列变化值，均保留网站 `title` 的来源与观察时间提示；评分数与变化值按网站口径显示千分位，详情数值沿用 18 dp 统计样式。本节初稿所写「线上 19 个公开 7 日变化的应用均为 iOS／tvOS／Android，Mac 平台筛选下不显示变化列属于数据缺失」经复核有误，详见下一节。

`fvm dart format`、`fvm dart analyze`、`fvm flutter test`（574 项全部通过）与 `git diff --check` 通过；静态分析仅剩 `lib/services/linux_installer.dart` 两处既有 `unnecessary_non_null_assertion` 警告。新增测试覆盖桌面／手机重复区块不相加、正负值与真实零、百分比和缺失标记、序列化与详情透传，以及组件双列渲染与缺失值处理。

本机 macOS Debug 通过现有调试会话完成热重载与热重启，核对增量编译产物已更新、应用状态重建；界面核对评分数排序下的双列统计、千分位数值、悬停提示和详情元信息栏，结束后返回原「评分数 + Mac」列表视图。本轮未构建 Release、未运行其他平台或真机验证，不将源码支持记为平台验收。

## 2026-11-15 补记：7 日变化列在无基线时保留

用户指出 V2Box 卡片曾显示「7日评分变化 +192／评分数 99,017」。回溯公开静态镜像提交：该截图对应 2026-11-10T13:01Z 快照，同日 20:54Z 为 +240／99,106，2026-11-13 起该应用的 7 天基线消失；当前网站首页、线上镜像与 `/apps/v2box` 详情页均为「评分数 99,110」，RSC 中该应用 `change7Days`／`change30Days`／`baseline7At` 全为 null，观察时间 2026-11-14T18:07Z。因此客户端未显示 +192 是忠实跟随当前数据源，不是解析遗漏，也不回填历史值。

前节结论更正：7 日净变化是应用级 App Store 统计，与卡片是否支持 Mac 无关；当前 19 个带变化值的应用中，Surge、Egern、Tunna、OnlyNet、Jamjams、RabbitHole、Pixel-Proxy 均支持 macOS。V2Box 无变化列只是该应用本次快照缺少 7 天前基线。

按用户要求调整展示：评分数排序下即使没有 7 天基线仍保留「7日评分变化」列，以 `—` 表示未知并在 Tooltip 说明「本次快照未提供 7 天前基线」；综合排序与窄屏详情元信息栏仍只在有真实变化值时显示。不从 RSC 内部对象、镜像历史或本地记录推算变化值。

`fvm dart format`、`fvm dart analyze`、全量 `fvm flutter test` 与 `git diff --check` 通过；组件测试新增无基线时保留列的断言。本机 macOS Debug 调试会话已再次热重载并截屏核对「7日评分变化 —／评分数 99,110」。本轮仍未构建 Release，未做其他平台或真机验证。

## 2026-11-15 开源热度卡片统计重做

按用户截图将开源热度卡片底部原先的单行蓝字（「{周期}新增 Star：N」或「{周期}新增比例：x%」）改为与商店评分共用的三列结构：所选周期新增数、按同一精确新增数 ÷ 有效正数总 Star 计算并保留 1 位小数的新增比例、总 Star。正值带 `+`、总数带千分位、真实零保留 `0`／`0.0%`，缺失值以 `—` 保留该列；当前排序依据对应的列用品牌色高亮，切换周期或依据即时更新。统计区窄于 230 dp 时改短标签（`7日`／`比例`／`Star`）与更窄分隔线，三列都不省略。Tooltip 合并排序口径与网站 `title` 的来源、观察时间与加号说明；详情元信息栏的 GitHub Star 也统一千分位。排序仍按未四舍五入值，不从已舍入比例反推数量，也不新增按总 Star 排序的维度。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。新增组件测试覆盖三列标签与数值、千分位、缺失占位及排序依据高亮；同步更新目录筛选测试中原单行文案的断言。

本机 macOS Debug 通过现有调试会话热重载后定向截屏核对：开源热度／7 日／新增数下，Clash Verge Rev 显示「7 日新增 +1,528／新增比例 +1.0%／总 Star 158,424」且新增数列为蓝色；切到新增比例后 bowel 的「+100.0%」变为蓝色；随后恢复「新增数」。窗口最终留在开源热度／7 日／新增数视图以展示新设计。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 开源热度统计语义与触屏说明修正

评审后修正前节设计的三处语义问题，不改数据来源与排序口径：

- 第二列由「新增比例」改为随周期的「{周期}新增占比」，并移除数值前的 `+`；`1.0%` 是新增 Star 在总 Star 中的占比，加号容易让人读成「Star 增长 1%」。排序依据菜单、排序口径说明与项目文档统一改称「新增占比」，仅测试夹具中模拟网站 HTML 的旧 dt 文本保留原样。
- 品牌色统一只表示「当前排序依据列」：开源热度按新增数／新增占比高亮对应列，评分数排序高亮「评分数」列，7 日评分变化的正值改回中性色，综合排序不出现品牌蓝。Tooltip 补充蓝色含义说明。
- 三列由按内容宽度的 `Flexible` 改为等分 `Expanded`，跨卡片列边界不再随数值长度漂移；窄屏短标签由「比例」改为「占比」，并保留右侧说明图标。点按图标打开自适应弹层，解释该周期新增数、占比公式（新增 Star ÷ 总 Star，不是增长率）、总 Star、蓝色与 `—` 的含义，触屏无需长按 Tooltip 即可查看。弹层末尾只保留排序口径首句，网站原始 `title`（观察时间与旧术语）仍留在悬停 Tooltip 中，避免窄屏面板被长文案淹没。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test` 与 `git diff --check` 通过。组件测试新增断言：正值不再使用品牌色、评分数排序高亮评分数列、占比无加号且随周期命名、窄屏短标签与说明图标、点按弹层内容与关闭行为；目录筛选测试的排序依据 Tooltip 文案同步更新。

本机 macOS Debug 通过现有调试会话两次热重载后定向截屏核对：开源热度／7 日／新增数下 Clash Verge Rev 显示「7 日新增 +1,528／7 日新增占比 1.0%／总 Star 158,424」，只有新增数列为蓝色，右侧说明图标可见且两张卡片的分隔线位置对齐；切到「新增占比」后列表重排，bowel 的 `100.0%` 变为蓝色、`+496` 与 `496` 保持中性；评分数排序下 V2Box 的「评分数 99,110」为蓝色、「7日评分变化 —」为灰色，Tooltip 出现「蓝色数值为当前排序依据列」。点按说明图标在窄窗口以底部面板打开「开源热度统计说明」，文案精简后不再包含网站原始长标题，「知道了」可关闭。结束后恢复开源热度／7 日／新增数视图。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 卡片统计区精简：移除说明图标与排序高亮

按用户截图意见再简化目录卡片：开源热度统计区右侧的 ⓘ 说明图标及其触屏口径弹层移除；卡片统计数值不再按当前排序依据显示品牌蓝，统一回到中性正文色，评分数排序下的「评分数」列同步去掉高亮，两种卡片页脚规则保持一致。Tooltip 只保留排序口径、网站 `title` 的来源与观察时间，不再提示颜色含义或点按图标；当前排序仍由目录的排序控件表达。`OpenSourceGrowthMetrics` 不再接收排序依据参数，弹层与文案辅助函数一并删除，组件文件不再依赖 `adaptive_dialog.dart`。

同步更新 `AGENTS.md`、`docs/features.md` 与 `docs/architecture.md` 的展示约定；组件测试改为断言三列数值均为中性色、窄屏与常规宽度都没有说明图标、Tooltip 保留排序口径与原始来源。`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。随后向现有 macOS Debug 会话发送热重载信号，定向截屏核对：开源热度／7 日／新增数下，Clash Verge Rev、FlClash、v2rayN 的「7 日新增 +1,528／+1,314／+523」以及新增占比、总 Star 全部为中性正文色，统计行右侧不再显示说明图标；调试输出显示热重载已重新载入变更的库。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 统计行改为纯留白分隔

按评审意见去掉卡片统计区的 1px 竖线：`_metricDivider` 整个删除，开源热度三列与商店评分两列统一改用列间 `SizedBox` 留白，常规 14 dp、窄屏（统计区 < 230 dp）8 dp；三列仍由 `Expanded` 等分，标签、字号、数值颜色与 Tooltip 一律不变，避免切换排序时出现「有线／无线」两套风格。`_metricColumn` 注释补充相邻列靠留白分组的说明；`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 的分隔约定同步更新。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。向现有 macOS Debug 会话发送热重载信号后，直接抓取应用窗口画面核对：开源热度／7 日／新增数下三张卡片的三列之间不再有竖线，列位置仍对齐、数值保持中性色，窄屏短标签规则与排序控件不变。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 统计行与描述之间增加呼吸空间

评审后给卡片统计行加 6 dp 上间距，避免三列被读成描述段落的延续。定位时发现窄窗口（宽度小于 900 dp 且启用移动设计）实际走 `_mobileAppItem`，统计行上方已有 12 dp；`_appListItem` 与 `_compactAppItem` 两处原为 0 dp。因此按「各布局在原有基础上多 6 dp」处理：移动卡片 12→18 dp、宽屏列表与紧凑卡片各 0→6 dp，网格卡片沿用 `Spacer`／20 dp 不叠加。本轮只改 `lib/ui/home.dart` 的三处 `SizedBox`，统计组件、字号、颜色、列间留白与 Tooltip 均不变；`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步补充间距约定。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。热重载核对时先用临时标签探针确认重载生效并定位到实际卡片布局，随后完整还原探针；改前／改后窗口图按像素偏移对齐后对比，第一张卡片描述末行到「7 日新增」标签之间的空白增加约 6 dp，三列数值、跨卡片对齐与中性色不变，无探针文字残留。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 移除目录卡片的统计口径悬停提示

用户截图指出开源热度排序下统计区悬停时弹出的深灰横幅不必要：它由排序口径说明（`catalogStarNotice`／`CatalogSort.notice`）拼接网站 `title` 原文（`starNote`）构成，长文本会撑成横跨内容区、遮住卡片的浮层。按同一方向移除目录卡片上全部解释性悬停提示：`OpenSourceGrowthMetrics` 与 `StoreRatingMetrics` 去掉 `Tooltip` 包装及 `note` 参数，`_sortMetadata` 里的日期文字也不再包 Tooltip；`_sortNotice`、`CatalogSort.notice` 与 `catalogStarNotice` 随之成为死代码并删除。数值、标签、中性色、列间留白、上间距与缺失值 `—` 占位均不变；`starNote`／`ratingNote` 字段、HTML 解析、缓存和详情元信息栏的悬停说明保留，未改动数据来源。`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步约定。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。组件测试把 Tooltip 文案断言改为确认统计区不存在 Tooltip，并移除 `note` 用例。向现有 macOS Debug 会话发送热重载信号，回显 `Reloaded 31 of 2199 libraries in 5,443ms`；抓取窗口核对：开源热度／7 日／新增数下 181 款应用，三列统计正常、数值中性、无竖线，深灰横幅不再出现。本轮未构建 Release，未做其他平台或真机验证；详情元信息栏的悬停说明本次未改动，也未重新核对。

## 2026-11-15 卡片统计与下载按钮合成一行

按用户截图意见把桌面网格卡片底部两行（统计行、平台＋按钮行）合成一行：三列统计占左侧，下载状态按钮占右侧固定 64 dp 槽；支持平台／运行环境并入标题副标题，不再单独占行。固定宽度槽保证按钮文案在「下载／更新／打开／查看详情」之间变化时，各卡片统计列边界仍对齐。统计组件相应适配窄统计区：数值由 `FittedBox` 等比缩小而不省略，开源热度短标签字号 13→12 dp、列间留白 8→6 dp，商店评分两列在窄于 230 dp 时改用「7日变化」短标签与 6 dp 留白。宽屏列表、窄屏移动与紧凑卡片保持原有按钮位置；尝试把宽屏列表也改并排时，固定 150 dp 的列表卡片与 1.5 倍大字号短窗口会出现 5.5～14 px 溢出，因此回退该布局，不为它抬高卡片高度。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。组件测试新增 130 dp 窄统计区断言：短标签保留、数值文本完整且不带省略、数值位于 `FittedBox` 内。macOS Debug 会话热重载后，直接按窗口 ID 抓图一度拿到被遮挡窗口的冻结旧帧，改抓全屏截图确认改动已生效；最终窗口图显示开源热度／7 日／新增数下 181 款应用，三列统计与「下载／更新／打开」同行、数值完整、无溢出条纹。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 收小卡片统计数值字号

用户截图指出统计列与「下载」按钮合成一行后，三个粗体数值相对按钮文字与上方灰标签偏大。把 `lib/ui/components.dart` 的统计数值从常规 14 dp／窄统计区 12 dp 收为 13 dp／11 dp，`_metricColumn` 的默认参数同步；标签 11 dp、半粗字重、中性色、`FittedBox` 等比缩小、列间留白与固定 64 dp 按钮槽均不变。开源热度三列与商店评分两列共用同一组字号，切换排序不出现两种尺寸。`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步字号约定。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。向现有 macOS Debug 会话发送热重载信号，回显 `Reloaded 26 of 2199 libraries in 2,770ms`；改前、改后全屏截图按同一坐标裁出第一张卡片统计行并上下拼接放大对比：改后数值收小一档、标签尺寸一致，`+1,528`／`1.0%`／`158,424` 完整无省略、无溢出条纹，与「下载」按钮的重量关系更均衡。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 撤回统计与按钮并排，恢复两行卡片底部

用户认为三列统计与下载按钮合成一行并不合适，要求统计行回到下载按钮上方单独一行，并恢复按钮左侧原来的「支持平台／运行环境」文字。把 `lib/ui/home.dart` 的桌面网格卡片 `_appCard` 精确还原为已提交版本的两行结构：副标题不再拼接平台信息；`if (_showTrailingMetrics(app))` 的统计行重新单独成行并保留 8 dp 下间距；下面一行恢复「平台文字 + 下载状态按钮」（无界布局分两行、有界布局为左文字右按钮的 `Row`）；删除不再使用的 `_metricsFooter` 与固定 64 dp 按钮槽。还原后 `git diff -- lib/ui/home.dart` 为空，即与已提交版本完全一致。字号调整、中性色、纯留白、上间距、`FittedBox` 等比缩小、窄统计区短标签与组件测试断言均保留。`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步回两行约定。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。向现有 macOS Debug 会话发送热重载信号，回显 `Reloaded 2 of 2199 libraries in 699ms`；当前窗口显示综合排序下的两列商店统计，截屏确认统计行（如「7日评分变化 +5／评分数 1,030」）单独成行，其下一行左侧为 `iOS · Mac · tvOS` 平台文字、右侧为价格／下载按钮，副标题不再含平台文字，数值完整且无溢出条纹；与并排版局部截图上下拼接对比确认结构差异。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 统计列改为固定宽度、固定间距、左对齐

用户按窄窗口截图（开源热度／7 日／新增数、181 款应用）指出三列按 `Expanded` 等分铺满，列宽随卡片宽度变化，建议每列固定宽度加固定间距且左对齐。把 `lib/ui/components.dart` 的 `_metricColumn` 从 `Expanded` 改为 `SizedBox(width:)`，新增 `_metricColumnWidth`：首选列宽常规 84 dp／窄统计区 68 dp，乘 `MediaQuery.textScalerOf(context).scale(1)` 跟随系统字号，再以 `(available - gap × (columns - 1)) / columns` 为上限，空间不足时回退等分；间距沿用常规 14 dp／窄统计区 6 dp，`Row` 默认左对齐不铺满，右侧留白。开源热度三列与商店评分两列（按实际列数计算）统一，`_metricColumn` 的调用点全部传入列宽。字号、中性色、`FittedBox` 等比缩小、短标签、Tooltip 规则与卡片两行底部布局均不变。`test/catalog_filters_test.dart` 新增 600 dp 宽容器下三列起点间距 98 dp、右侧留白的断言。`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步列宽约定。

`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（575 项全部通过）与 `git diff --check` 通过。向现有 macOS Debug 会话发送热重载信号，回显 `Reloaded 26 of 2199 libraries in 741ms`。为复现用户截图，尝试用 AppleScript `System Events` 调整窗口尺寸被系统自动化权限拒绝（-10004），改用 Swift `AXUIElement` 设置窗口尺寸成功；把 Debug 窗口临时调至 460 × 900 后切到窄屏单列布局，截屏确认三列靠左聚拢、间距均匀、右侧留白，`+1,528`／`1.0%`／`158,424` 完整无省略、无溢出条纹，随后把窗口尺寸恢复为 460 × 1005。用户原截图与改后截图按统计行同坐标裁切并上下拼接对比，确认列位置从铺满变为靠左。本轮未构建 Release，未做其他平台或真机验证。

## 2026-11-15 宽屏列表统计移到下载按钮左侧并居中

用户按列表模式截图指出：红框里的三列统计仍在卡片左下方，应该放到「下载」按钮左侧并与按钮居中对齐。只改 `lib/ui/home.dart` 的 `_appListItem`：把统计行从左侧 `Column`（标题／描述／平台之下）移出，作为 `Row` 中紧挨操作按钮左侧的独立子项，`crossAxisAlignment.center` 让统计组与按钮垂直居中；左侧文字列改为 `mainAxisSize.min` 由 `Row` 居中。用 `LayoutBuilder` 按图标、两处间距与按钮预留宽度（随系统字号缩放）算出统计组的有界上限，窄窗口或大字号时由 `_metricColumnWidth` 回退等分，不改变固定 150 dp 的列表卡片高度。`lib/ui/components.dart` 的两个统计 `Row` 增加 `mainAxisSize: MainAxisSize.min`，使两列商店统计也能紧贴按钮而不占满预留宽度；固定列宽、间距、左对齐、字号、中性色、`FittedBox` 等比缩小、窄区短标签全部不变。桌面网格卡片的两行底部、窄屏移动与紧凑卡片结构均未改动；宽屏列表不再有「统计行上方 6 dp」这段间距。`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步新的布局约定与上间距例外。

`test/catalog_filters_test.dart` 新增两项断言：1240 × 900 列表视图下统计组右缘紧邻按钮左侧、两者垂直中心对齐、三列起点仍为 98 dp 间距；940 × 600 配合 1.5 倍字号的窄窗口同样保持同一行且无溢出。`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（577 项全部通过）与 `git diff --check` 通过。向现有 macOS Debug 会话发送热重载信号，回显 `Reloaded 2 of 2199 libraries in 9,740ms`；按窗口 ID 抓取实际画面，确认 Clash Verge Rev／FlClash／v2rayN／bowel 四张列表卡片的统计组都在「下载／更新／打开」左侧并垂直居中，`+1,528`／`1.0%`／`158,424` 完整无省略、无溢出条纹；改前改后同坐标裁切上下拼接对比确认位置变化。副作用：左侧文字列变窄，描述与平台行会按单行省略号截断。本轮未构建 Release，未做其他平台或真机验证，未提交或推送。

## 2026-11-15 窄屏缺失 7 日评分变化时省略占位列

用户按窄窗口（评分数排序、41 款应用）截图指出：红框里的「7日评分变化 —」是网站没有发布 7 天基线时评分数排序保留的占位列，窄屏下应整列不显示，只显示「评分数」并左移。改 `lib/ui/components.dart` 的 `StoreRatingMetrics`：把 `showChange` 计算移入 `LayoutBuilder`，新增 `narrowWindow`（`MediaQuery.sizeOf(context).width < compactLayoutBreakpoint`）判定；只有当 `change != null`，或宽屏且统计区不窄（`>= 230 dp`）的评分数排序，才保留这一列。窄屏窗口或窄统计区在 `count != null && change == null` 时列数变为 1，配合上一轮的 `mainAxisSize.min` 与固定列宽左对齐，「评分数」自然回到统计区起点，向左移动约 98 dp。真实有变化数据的应用（如 `+60`）仍显示两列；宽屏列表的占位列不变。`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步例外约定。

`test/catalog_filters_test.dart` 把原用例改名为「宽屏保留、窄屏省略」，新增 460 × 900 窄窗口断言（`7日评分变化` 与 `—` 均不出现、评分数左移超过 90 dp）和 130 dp 窄统计区断言（同样只剩评分数）；宽屏评分数排序仍保留 `—` 占位列的原断言不变。`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（577 项全部通过）与 `git diff --check` 通过。向现有 macOS Debug 会话发送热重载信号，回显 `Reloaded 1 of 2199 libraries in 6,287ms`；用 Swift `AXUIElement` 把窗口临时调至 460 × 900 复现用户截图（评分数排序、41 款应用），截屏确认 V2Box／Shadowrocket／incy 只剩「评分数 99,110／12,357／7,304」且贴左，无 `—` 占位；再把窗口调回 992 × 979，确认 V2Box／Shadowrocket／incy 仍显示「7日评分变化 — + 评分数」，Potatso 的 `+60` 正常，统计组仍在下载按钮左侧；最后把窗口尺寸恢复为 612 × 937。用户原截图与改后窄窗口截屏左右拼接对比确认变化。本轮未构建 Release，未做其他平台或真机验证，未提交或推送。

## 2026-11-15 宽屏缺失 7 日评分变化时也隐藏占位列

用户按宽屏（评分数排序、41 款应用）截图指出：V2Box／Shadowrocket／incy 的「7日评分变化 —」仍是网站没有发布 7 天基线时保留的占位列，宽屏也应直接隐藏。把 `StoreRatingMetrics` 统一为「只展示网站确实发布的数值」：`showChange` 恒等于 `change != null`，不再按排序方式、窗口宽度或统计区宽度保留 `—`；删除已无用的 `ratingSort` 构造参数、`MediaQuery` 窄屏判定与 `—` 的 `onSurfaceVariant` 着色，`home.dart` 的调用点与注释同步简化。列数按真实字段计算，配合 `mainAxisSize.min` 与固定列宽左对齐，只剩「评分数」时该列位于统计组起点；在宽屏列表中统计组整体紧贴下载按钮左侧，因此「评分数」仍与有变化值卡片的第二列保持同一横向位置，跨卡片对齐稳定。有真实变化值的应用仍显示两列。`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步为全宽度统一约定。

`test/catalog_filters_test.dart` 把用例改名为「无发布值时隐藏变化列」，宽屏 800 dp 断言改为「7日评分变化」「—」均不出现、评分数保持中性色且相对两列布局左移超过 90 dp；保留 460 × 900 窄窗口与 130 dp 窄统计区的回归断言，以及有真实值时窄区两列、`FittedBox` 不省略的断言。`fvm dart format`、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（577 项全部通过）与 `git diff --check` 通过。向现有 macOS Debug 会话发送热重载信号，回显 `Reloaded 26 of 2199 libraries in 4,007ms`；用 Swift `AXUIElement` 把窗口调至 992 × 905，截屏确认 V2Box／Shadowrocket／incy 只剩「评分数 99,110／12,357／7,304」、无 `—` 占位，Potatso `+60` 与 Streisand `+6` 仍显示两列；再调至 460 × 900 确认窄屏规则一致，最后恢复 612 × 937。用户原截图与改后宽屏截屏按同一卡片区域裁切上下拼接对比确认变化。本轮未构建 Release，未做其他平台或真机验证，未提交或推送。

## 2026-11-15 最近更新日期改用统计列样式

用户按窄屏「最近更新／248 款应用」截图指出：卡片底部的更新日期仍是品牌蓝 11 dp 单行小字，应像评分数统计一样收敛。在 `lib/ui/components.dart` 新增 `UpdateDateMetric`，复用 `_metricColumn` 与 `_metricColumnWidth`：`更新日期` 灰色 11 dp 标签 + 13 dp 半粗中性色数值，单列 84 dp（窄统计区 68 dp）固定宽度、左对齐，`FittedBox` 等比缩小而不省略；`lib/ui/home.dart` 的 `_sortMetadata` 在最近更新排序时改用它，删除原来的品牌蓝 `Text`。`日期未读取`／`日期未记录` 占位文字继续由 `_sortValue` 提供，但按 `updateDates[app.key] == null` 改用 `onSurfaceVariant` 弱化，不新增悬停说明，也不隐藏或补造日期。`AGENTS.md`、`docs/features.md`、`docs/architecture.md` 同步约定。

`test/catalog_filters_test.dart` 新增组件断言（标签与数值、中性色而非 `primary`、半粗 13 dp、左对齐且右边界在列宽内、无 Tooltip、窄统计区不省略、占位文字弱化），并在桌面「最近更新」流程断言里补充标签与颜色检查。`fvm dart format`（仅本次改动文件）、`fvm dart analyze`（仅 `lib/services/linux_installer.dart` 两处既有警告）、全量 `fvm flutter test`（578 项全部通过）与 `git diff --check` 通过。向现有 macOS Debug 会话发送热重载信号，回显 `Reloaded 37 of 2199 libraries in 788ms`；窗口当时已处于用户截图相同的 460 × 900「最近更新／248 款应用」状态，截屏确认 V2Fly Domain List Community／Custom OpenClash Rules 的日期由蓝色单行变为「更新日期 + 2026-11-15」两行，宽屏 992 × 905 下列表卡片的日期组仍在「查看详情／下载」按钮左侧并垂直居中，无溢出；窗口最后恢复为窄屏 460 dp。用户原截图与改后截屏按日期区域裁切上下拼接对比确认变化。本轮未构建 Release，未做其他平台或真机验证，未提交或推送。
