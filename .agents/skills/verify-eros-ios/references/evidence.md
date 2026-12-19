# 取证、复核与收尾

任务目录为 `docs/work/local/$task/`。沿用入口的 `run`、`IOS_LOG_DIR`。清单按 UTC 时间、步骤和 PID 命名，重试单独留档。

| 路径 | 复核内容 |
| --- | --- |
| `logs/*.json` 和同名 `.log` | [取证脚本](../../../../scripts/ios_evidence.py)记录命令、commit、工作区、跟踪差异与源码哈希、状态和退出码。核对 device_id、入口、参数、日志断言和最终结果。缺失的设备、未跟踪原生代码等另记。 |
| `logs/diagnostics-*/collection.json` | 逐项看退出码、ABSENT 和附件。自动卸载后可能无容器，截图也可能已是桌面。 |
| `evidence/REPORT.md` | 目标、前提、机型、UDID、系统版本及 build、App 版本与 Build、Bundle ID、模式、命令、操作、期望和实际，链接本轮清单及专项证据。 |
| `debug/`、`build/` | 复现材料、需复用的候选包和符号。断点记在 `docs/work/$task.md`，列出设备归属、进程、产物和下一步。 |

自定义 `--target` 和夹具可能只留下路径。开跑前对清单未覆盖的源文件可用 `shasum -a 256 "$target" "$fixture" > "$(mktemp "$run/evidence/sources.XXXXXXXX")"`（变量指向本次文件）。报告按时间把操作、请求、截图和落盘变化关联到同一轮，避免混用重试结果。

## 留下可复查的证据

- 先记入口和前态，再记动作、结果及独立副作用，如重开后位置、文件字节或服务端写入次数。把对应测试源码和清单关联起来。只在现有外部边界替代依赖；直接路由、夹具和内部状态检查标明覆盖边界。试运行也核实是否实际写文件、联网或启动设备。
- 先确认截图确实显示目标页。集成测试即便断言通过，系统截图仍可能只有 `Test starting...`。这种情况仅报告测试断言，视觉验收改用普通 Debug 会话或[基线驱动](fixtures.md)复现。
- 在本轮模拟器显示目标状态时，用 `xcrun simctl io "$udid" screenshot "$run/evidence/after.png"`，按步骤换文件名。`iosdev logs simulator "$udid" "$bundle_id"` 或 `iosdev logs device "$IPAD_UDID" "$bundle_id"` 采集系统诊断。run 持锁时先在另一终端用原生只读命令留现场。崩溃保留新增 .ips，断连保留宿主输出，重启重装前取证。
- 分开写通过、失败、阻塞、未测。失败保留首次尝试和复测条件。无同条件基线不推断回归。日志、设备号、VM 认证 URL 和截图只留本地，分享前脱敏。

## 收尾

核对本轮会话，停止自建服务、撤销临时改动，按 UDID 停独占设备。复用设备保留数据，其他任务使用中的设备由其收尾。记录编译目录和缓存，用户确认后按本机项目约定清理。仅对本次新建、已关机且不再需要的临时机用 `xcrun simctl delete "$udid"`，再核对 `xcrun simctl list devices`。不按名称杀进程，不清共享缓存。

移除隔离副本前将报告和附件带回主 checkout。可在报告定稿后索引全部日志和证据，再于清理后复查。增补材料另取清单名。

```sh
(cd "$run" && find logs evidence -type f -exec shasum -a 256 {} + > SHA256SUMS)
(cd "$run" && shasum -a 256 -c SHA256SUMS)
git status --short
```
