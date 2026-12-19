# 阅读工具栏和图片分享

用户点图片唤出工具栏，能切换阅读设置，并分享当前图片。

## Sub-features

- `toolbar` 宽窄布局、页码、按钮、安全区和返回。
- `share` 重采样图、原图、失败提示与窗口缩放。

## How to get to it (user POV)

画廊详情开始阅读，或从已完成下载进入 → 点图片中央 → 更多 → 阅读设置 → 返回。再从工具栏分享，分别选重采样图片和原图。

## Driving it with integration_test

`ioscase ipad_reader_toolbar` 从应用资源创建本地单页样本并直接打开阅读器。点 `ImageGestureDetector` 后应出现居中 `1/1`，返回、分享、更多可点，退出阅读设置后仍能操作。

- 核对 `READER_SHARE_RESIZE`，延迟下载和缩窗后分享锚点应落在当前按钮。
- 核对 `READER_RESAMPLED_SHARE`，检查分享文件字节与无关缓存文件，失败分支显示 `fixture share failed`，没有未处理异常。

## Gotchas

测试截获分享通道，未验证两个来源入口、离线翻页或系统菜单。按改动另用真实入口打开，记录页码和图片。系统分享、取消后重开和接收端内容由使用者在真机确认。
