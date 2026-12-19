# 下载、重试和离线阅读

用户暂停、继续或重下后，应能读到完整且顺序正确的页面。

## Sub-features

并发、短暂中断、补下耗尽、重下、冷启离线阅读。

## How to get to it (user POV)

详情 → 下载，或设置 → 下载 → 恢复下载任务数据。底部下载 → 卡片控制键、长按重新下载、点正文阅读。恢复路径不证明从详情新建。

## Driving it with simctl and gallery_fixture

空白专用模拟器可用普通 Debug 安装。核对 Bundle ID 和下载路径后，在另一终端用同一组变量生成[本地样本](../../../../scripts/gallery_fixture.py)。仅向不存在的测试子目录写入，端口冲突时换端口重新生成。

```sh
data=$(xcrun simctl get_app_container "$udid" "$bundle_id" data) &&
  root="$data/Documents/Download" &&
  scripts/gallery_fixture.py --port 18571 seed "$root" A B D &&
  scripts/gallery_fixture.py --port 18571 serve --delay 2
```

服务显示 Ready 后恢复任务。另开终端审计时沿用同一 root。A、B 各有一页，D 已完成。用真实界面或专用驱动操作，记录请求时间与前后状态。

- 并发设 2，暂停 A 时 B 仍前进。恢复 A，完成后速度清空。中途短暂中断样本服务，核对实际失败请求和自动恢复。
- 仅对测试副本长按重下。完成后用 `scripts/gallery_fixture.py audit "$root" A B D` 对照文件、哈希和 `.info`。同一页三位与四位文件名并存也算异常。
- 停止本轮服务，保留容器冷启，点卡片看首中末页，对照 `scripts/gallery_fixture.py rgb 1` 等预期色。查 12–14 页及回翻 13 用长样本 L。还原设置。

## Gotchas

启动时可加 `--dart-define=DOWNLOAD_RETRY_TRACE=true`，筛 `[download-retry]` 看 `image-retry`、`stall`、`quick-restart` 和 `paused-at-limit`。三轮补下耗尽与普通恢复分判。持续 503 可能反复触发停滞恢复。可另用本地替身让单页返回 200 image/png 但正文为 HTML。暂停时先对照界面、`.info` 和磁盘，留意上轮旧文件。出现耗尽提示后恢复服务、手动继续，核对只补缺页、完好页未改。未触发就单列。内置 U 的 429/509 仅用于限流。停回环服务只证明样本源不可达。
