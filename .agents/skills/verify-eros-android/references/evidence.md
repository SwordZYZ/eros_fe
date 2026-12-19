# 复核与收尾

从 `docs/work/local/$task/` 开始。每次 build 或显式 reuse 前先给需要保留的尝试执行 `dev report`。同构建多次启动按 session 区分，重启后 boot ID 变化。

| 路径 | 留什么 |
| --- | --- |
| cli/current → cli/编号/ | build/app-debug.apk、logs/、evidence/apk.json、steps.log 和独立 report 快照 |
| cli/编号/evidence/时间-随机值-动作/ | proof 输出事件目录名，内含 event.json、UI 层级、可选截图。tap 保存操作前的树，sent 只说明已发出。另取结果。 |
| evidence/REPORT.md | 任务结论，按构建编号链接步骤、动作、结果和副作用。平台与版本分开。 |
| logs/、debug/、build/ | 额外日志、恢复材料和临时包。任务断点放 docs/work/任务.md，记录最后一步、下一步、设备归属、剩余进程、占用空间和清理清单。 |

`proof index` 读取当前尝试的 APK 清单及 UI、tap、pixel 目录，生成一对新的 index-*.md 和 .sha256。入口只输出路径、事件数和不完整数。在该 evidence 目录用 `shasum -a 256 -c` 加本次 .sha256 文件名复核。它不包含可变日志、APK 本体或另存的专项文件。未完成的动作也会列出，先核对再下结论。

复核时报告可只写「目标与范围 → 版本、环境和前提 → 操作与期望 → 实际结果和相对路径 → 未测风险及清理」。区分通过、失败、阻塞、未测；既有问题、新回归、原因未定要有相应的对照依据。原始日志和图像只留本机，分享前去掉账号、密钥、会话、私有内容和 URL。默认只读摘要，需要时才打开原件。

先确认 CLI 快照、附件及校验值可读。记录服务、转发、网络和设备还原情况。停止设备前记录 AVD 路径，停机后确认 serial 消失，只有本次新建且不再需要的 AVD 可用相同环境的 `avdmanager delete avd -n "$avd"` 删除。复用设备保留用户数据。临时 checkout 回收前把所需证据带回主目录。按任务清理大副本，不碰共享缓存。最后复查链接、哈希和 `git status --short`。
