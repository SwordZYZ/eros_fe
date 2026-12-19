# 下载、排队和恢复

## Sub-features

新建与重下 DR1、活动槽位 DR2、动态并发与限流 DR3、历史任务恢复。

## How to get to it (user POV)

获准使用的画廊详情 → 下载 → 底部下载；或 设置 → 下载 → 恢复下载任务数据，再进底部下载。设置里的重建是另一项操作。

## Driving it with adb

`proof tap 'Download, Tab 4 of 5'`，用 `proof ui --png` 确认卡片、进度与按钮。也可用[合成数据](../references/fixtures.md)恢复 A、B、C、U，启动本地服务后在真实卡片上继续。恢复路径不证明从详情新建。

- DR1 在传输中重下，仅删除合成任务和内容后立即重建同一本。比较每轮请求、文件、进度，排除旧任务回写或误删。另验仅删任务保留内容后能恢复。
- DR2/3 在下载设置将 Max concurrent gallery downloads 设 2，Multi download 设 2，依次启动 A/B/C。切图片 2→1→2，交替暂停继续 A/B。把 UI 变化与服务时间线对齐，第三本应在有空槽后开始，两本都应有进展。核对落盘和离线阅读。
- 限流用 U 分别命中首页、第二页和图片。核对响应和后续请求、队列冻结、没有自动补下、解除后手动可恢复。未命中注入点就不能判通过。不要对真实站点压测。

## Gotchas

可用 `.fvm/flutter_sdk/bin/flutter test --no-pub test/common/controller/download_failure_test.dart test/download_completion_test.dart` 补充末页写失败、断流、伪图片、取消等宿主覆盖。没有在设备注入的异常单列。服务 sent 表示写出响应，不能证明客户端写入成功。
