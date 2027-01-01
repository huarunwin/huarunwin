# FlClash 升级步骤

[适配档案](README.md) · [现有基准](upstream.md) · [完整升级规范](../flclash-adaptation.md#升级与验收)

1. **核对起点。** 分别检查主仓和 Fork 的状态，保留本地改动。阅读[维护规则](rules.md)、[决策索引](decisions.md)和 [Fork 约定](../../third_party/FlClash/AGENTS.md)。在主仓执行 `python3 tool/ci/check_flclash.py`。
2. **比较正式版候选。** 按[原有步骤](../flclash-adaptation.md#升级与验收)取得候选正式版标签或提交，再运行下方命令。与基准不同会生成 `build/proxy/flclash-review-*.txt` 并返回非零，须查看具体输出。报告将重命名计为删除和新增，统计口径与[文件清单](changes/files.md)不同。
3. **逐项确认。** 对照发布说明、代码、依赖和界面，检查默认值、网络、权限、后台任务及平台差异。按[确认流程](../flclash-adaptation.md#上游新功能确认流程)在[原决策表](../flclash-adaptation.md#上游新功能决策记录)登记并记录答复。候选夹带未确认功能时不推进适配分支和子模块。
4. **按授权执行。** Fork 的 `main` 只同步上游，适配在 `huarunwin` 维护。按[最小改动原则](rules.md#最小改动原则)逐项核对已有补丁能否由上游能力替代，分别复核独立版和嵌入版的行为与冲突。核对依赖、许可、资源和源码。适配提交已推送且可获取后，主仓才更新子模块指针。
5. **同步档案与核验。** 更新规范中唯一的完整比较链接、固定版本、变更记录、文件清单、[进度](../proxy-dashboard.md#分项进度与剩余差异)及[验证记录](verification.md)。核对主仓暂存区指针和实际检出，再运行固定版本检查。回退时一起恢复相匹配的指针、依赖锁、声明和文档，另行评估数据库兼容性。

在主仓将占位符替换为已获取的候选版本。

```sh
python3 tool/ci/check_flclash.py --candidate '<正式版标签或提交>'
```
