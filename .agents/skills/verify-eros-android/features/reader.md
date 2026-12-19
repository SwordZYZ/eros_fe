# 离线打开、翻页与大画廊

## Sub-features

离线完整性、恢复阅读位置、首屏耗时、默认目录与 SAF 差异。

## How to get to it (user POV)

底部下载 → 点击已完成卡片正文进入阅读器。返回后重新打开，观察是否从历史位置继续。新设备可用[合成 D](../references/fixtures.md)。

## Driving it with adb

- 记录网络及转发原状。在专用 AVD 移除本次反向转发，按需 `ad shell cmd connectivity airplane-mode enable`，查 `ad shell settings get global airplane_mode_on` 和实际连接，证明源不可达。
- `proof ui --match 'D '`，将当前完整卡片标签传给 `proof tap`。检查 `proof ui --png` 页码，比较 `proof pixel` 和 `scripts/gallery_fixture.py rgb 1`。依据当前方向与屏幕尺寸点击翻页区或滑动。默认从左到右可先试右侧约 90% 宽度、中高度。D 应依次读到 4/4，中心 RGB 依次为 [51,71,171]、[52,142,171]、[53,213,171]、[54,44,171]。恢复原网络。
- 大画廊先 L 再按需 P。分别记录首次打开、重复打开和第 13 页等目标页。用单调时钟从卡片点击到第一次采到目标色码，记录分辨率、页数、存储、是否有缓存、超时和采样成本。高频采样可在确认会话后用 `ad exec-out screencap` 和 scripts/android_verify.py 的 center，避免每帧校验整包。

## Gotchas

历史位置可能在末页，需反向读。工具栏、夜间滤镜和页面转场可能遮住采样点。色码只验证页序，另比哈希和实际离线重开。合成样本、Debug 包与 ADB 的耗时不能直接外推到实体 SD 卡或 Release。
