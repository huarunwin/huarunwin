# ONQ 客户端实现

最后更新：2026-12-31

华润赢的 ONQ 第一阶段只接入 FlClash 的**手动节点延迟测速**。适配层在主项目侧监听 FlClash 已有的 Riverpod 状态，不修改 `third_party/FlClash`，也不把服务检测或出口探针混入机场节点结果。

## 流程

1. 用户在代理页面完成手动节点测速。
2. `OnqProbeAdapter` 监听测速队列从非空变为空，读取本轮结果和当时的配置快照。
3. 记录写入应用支持目录下的 `onq/measurements.json`。未通过白名单的节点原名只留在本机。
4. 用户从“设置 → 网络质量分享”选择同一订阅的测速轮次，逐个勾选节点，再预览即将公开的 JSON。
5. 配置了限定仓库权限的 GitHub App 时，用户可完成 Device Flow 授权，并在再次确认后直连 GitHub 创建 Issue。

华润赢不运行投稿服务器。GitHub token 使用系统安全存储，不写入 SharedPreferences、测速记录或日志。公开的 App client ID 和目标仓库数字 ID 保存在 `lib/onq/onq_github_config.dart`，它们不具备授权能力。发行构建可以使用以下参数覆盖这两个公开标识：

```shell
fvm flutter build macos \
  --dart-define=ONQ_GITHUB_CLIENT_ID=<github-app-client-id> \
  --dart-define=ONQ_GITHUB_REPOSITORY_ID=<repository-id>
```

GitHub App 已开启 Device Flow，并仅安装到目标仓库，授予元数据读取和 Issues 读写权限。访问令牌失效后需重新授权。系统安全存储不可用时，本次授权仅在内存中使用，下次分享需重新授权。客户端固定投稿到 `huarunwin/open-network-quality`，授权请求携带 `repository_id` 限制用户 token 的仓库范围。Issue 正文只有一个 `json` 围栏代码块。创建请求没有明确响应时，客户端不会自动重试，以免产生重复投稿。仓库中不得加入 App secret、私钥、access token 或 refresh token。

## 本地与公开数据

本地记录保留订阅配置标签、测速 URL、原始节点名、协议、状态和延迟，方便之后选择时间范围。公开投影只保留订阅 hostname、网络条件、标准目标代号、协议、延迟、状态和通过白名单的节点名称。URL、IP、端口、UUID、token、密码、流量、到期信息和私人备注会触发整名替换为 `脱敏节点`。

节点列表展示原名、公开名称、成功次数、测量次数和成功延迟中位数。首次不勾选节点，订阅域名默认隐藏。取消节点会排除该节点的全部候选记录。只有选中节点保留在逐轮 JSON 中，空轮次自动省略。测速目标按实际 URL 区分，同批不同目标分开记录。

勾选记忆后，在预览时将选择保存在本机偏好中。只在同一配置 ID 和更新时间内，按协议和原名识别直接配置的节点。更新订阅后重新选择。无法确认版本、来自外部代理提供者或旧版历史的条目分开列出，不沿用旧勾选。关闭记忆会清除该订阅的选择。

网络条件缺省为 `CN`、`unknown`、`unknown`，不会调用第三方 IP 定位服务。

## 清理

删除分享页面中的本地记录会直接改写 `measurements.json`。清除应用数据会由操作系统删除整个应用支持目录。GitHub 已创建的 Issue、浏览器缓存和 GitHub token 不会由删除测速记录自动撤回，token 可以在 GitHub 账户设置中撤销。
