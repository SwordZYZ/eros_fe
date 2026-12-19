# 收藏、移动分类与取消

用户能确认收藏写入结果，失败后仍看到操作前的状态。

## Sub-features

- `remote` 快速加入、手选分类、移动和取消。
- `local` 本地收藏与账号收藏分开。

## How to get to it (user POV)

画廊详情 → 心形按钮。按设置短按加入上次分类，长按选分类，或直接从分类列表选择。再点已收藏的心形取消。另选本地收藏。

## Driving it with integration_test

`ioscase ios_favorite` 自建回环服务、测试身份和画廊，直接进入详情。按 `GalleryFavButton` 操作，核对 `IOS_FAVORITE button, category, count and server assertions PASS` 及退出码。

- 断连或拒绝时出现失败提示，心形、分类计数及服务端状态不变。接受后心形填充，从 0 移到 2 时两类计数一减一增，取消后变空。
- 列表选分类 1 再取消。选本地收藏再取消，服务端写入次数不增加。另核对刷新同步未改写上次分类。

## Gotchas

测试预设偏好、分类滚轮位置并直接触发刷新。真实账号仅在授权范围内写入，另从列表进入、手动刷新同账号网页和 App，核对同一作品及分类，恢复原状态。服务不可达时单列阻塞。
