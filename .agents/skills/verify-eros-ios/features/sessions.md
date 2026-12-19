# 升级与账号切换

升级应保留原身份，换账号后各入口只显示新身份。

## Sub-features

升级兼容、站点权限、登录取消、跨账号隔离。

## How to get to it (user POV)

覆盖安装后打开设置，点头像查看身份。设置 → E·H → 画廊站点。另查线上收藏、论坛、网页设置及旧下载。

## Driving it with Flutter and devicectl

- [读回版本](../references/versions.md)后，对照升级前的身份、站点、偏好和下载。首次启动前保留数据。改一项可还原偏好，冷启核对再恢复。缺字段另用隔离匿名 Hive 样本，省略 `cfClearance`、`cfDuid`、`userAgent`，读取、保存、重启，确认缺省值与无关标记保留。
- 按权限切换 EH / EX，逐看列表缩略图、详情封面及阅读内页。授权且能恢复原账号时，用两个测试账号依次登录，刷新各入口，冷启再查，最后还原身份和站点。
- `ioscase ipad_settings_avatar` 验证 Web 打开和取消。宿主可用 `.fvm/flutter_sdk/bin/flutter test --no-pub test/session_cookies_test.dart` 查过期凭据、重定向及退出后的迟到响应。

## Gotchas

仅一个账号时跨账号未测。未登录、无 EX 权限、站点限流分开记录，限流时停止在线项。只记脱敏的身份是否一致，不保存凭据。
