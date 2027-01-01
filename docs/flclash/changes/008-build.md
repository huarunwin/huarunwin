# 008 构建、信任与许可

[适配档案](../README.md) · [维护策略](../../flclash-adaptation.md#维护策略) · [验收索引](../verification.md)

2026-12-27 接入，12-29 补齐宿主资源。适用于 Android 与桌面。

Android 直接使用固定 Fork 的 JNI。桌面构建钩子按架构准备内核资源。嵌入版限制 HTTP 与证书信任作用域，不能替换宿主全局网络策略。Concord 和 Prism UI 使用固定提交，保留来源、许可与对应源码。

## 实现位置

- 主仓涉及 [`tool/build_proxy_android.py`](../../../tool/build_proxy_android.py)、[`tool/package_proxy_sources.py`](../../../tool/package_proxy_sources.py)、[`tool/ci/check_flclash.py`](../../../tool/ci/check_flclash.py)、[`assets/licenses/flclash.txt`](../../../assets/licenses/flclash.txt)、[`macos/embed_concord.sh`](../../../macos/embed_concord.sh)。
- Fork 涉及 [`android/core/jni`](https://github.com/huarunwin/FlClash/tree/03489ab40ec0b52214b357b6e271c031f5431cb3/android/core/jni)、[`lib/providers/http.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/providers/http.dart)、[`lib/common/request.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/lib/common/request.dart)、[`plugins/setup/setup_hooks/lib/src/embedded.dart`](https://github.com/huarunwin/FlClash/blob/03489ab40ec0b52214b357b6e271c031f5431cb3/plugins/setup/setup_hooks/lib/src/embedded.dart)。
- [相关提交](../upstream.md#适配历史)包括 `9832d06a`、`7565db56`、`36440ce9`。

## 升级复核

核对嵌套提交、JNI 与资源清单、CA 摘要、原生库、依赖许可和离线声明。按平台记录构建与运行结果，证书异常不能通过关闭校验处理。
