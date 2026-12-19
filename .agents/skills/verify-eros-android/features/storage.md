# 目录授权、文件身份和坏页修复

## Sub-features

SAF 持久化、网络与缓存写入 DR4、坏页补写 DR5、暂停任务旧页缺失 R1。

## How to get to it (user POV)

设置 → 下载 → Download Location → 系统选择器 → Documents 下新建专用子目录并授权。与默认目录分别验证。恢复任务后从下载卡片进入。

## Driving it with adb

用 `proof ui --match Location` 核对当前路径。系统选择器属于其他包，用指定设备的 `ad exec-out uiautomator dump /dev/tty` 定位，按实际标签操作。仅在测试树中放[样本](../references/fixtures.md)。

- 保存授权、目录和文件名、提供方返回的文档标识、.info 和内容哈希。可从 `ad shell dumpsys uri_grants` 中筛选测试包及对应树。无结果时试 `ad shell dumpsys activity permissions`，核对 persisted 读写位。进程冷启、`dev reboot && dev smoke` 后断网再读，无需重授。只在隔离树可安全撤权时复验失权与重授，失权不应误报整本缺页。
- DR4 分开验证缓存命中、网络、同名重下和两次恢复。以请求记录等证明缓存来源。对照文件枚举、每页唯一身份和再次打开内容。001.png 与 0001.png 即使字节相同仍算残留，不能只看进度或 .info。路径不能证明文档 URI。
- DR5 先验完整 D，再用独立测试副本生成缺失、空、损坏页。离线识别异常，联网手动继续，检查只补 2/3/4，完好页 1 哈希不变。
- R1 用 U 让第 5 页受限，确认实际暂停进度。强停后仅移走已确认测试树中已完成的第 2 页到备份，冷启继续。若原为 4/8，应补 2、5–8，保留 1、3、4。补写成功不排除 DR4 同名残留。

## Gotchas

只有得到真实用户授权才操作实体卡。模拟卷不能证明慢卡、拔插、厂商提供方或真实外置存储行为。共享设备不能安全撤权时说明未测。模拟器 shell 能读目录也不能证明 App 仍有权限。
