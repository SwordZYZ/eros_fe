# 锁屏恢复、隐私与种子分享

用户离开画廊后能回到原场景，继续打开种子菜单。

## Sub-features

- `resume` 普通前后台切换和物理锁屏，分别检查隐私开关两态。
- `magnet` 种子菜单、系统分享、取消重开和复制。

## How to get to it (user POV)

设置 → 安全 → 最近任务中模糊处理。进入画廊详情，切至后台再返回，或锁屏至少 5 秒再解锁。点种子按钮，再点所选行的红色磁力图标。

## Driving it with devicectl and the baseline driver

前提是获准的专用 iPad 和[真机包](../references/versions.md)。普通 Profile 由使用者按上述路径操作。Debug 可配合[本地探针](../references/fixtures.md)。

- 记录原设置、PID 和崩溃清单。探针用 `baseline gallery`、`baseline privacy enabled=true`、`baseline lifecycle_begin label=lock`。使用者完成锁屏解锁后运行 `baseline lifecycle_end label=lock`。检查 paused → resumed、原 PID、原详情、菜单可重开和新增异常。关闭隐私再测，最后还原。
- `baseline torrent` 打开固定种子列表。由使用者点红色磁力图标，观察系统分享菜单，取消后再开，核对复制粘贴所得完整磁力链接和指定快捷指令收到的文本。

## Gotchas

探针仅 Debug 可用。遮罩是否可见、真实分享与触控由使用者确认。VM 断开时先保存设备快照和事件，再决定是否重启。分开记录连接丢失、进程退出和界面不能交互。
