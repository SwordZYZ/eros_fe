# 分栏浏览与详情返回

从列表打开详情、切换作品或调整左右栏宽度后，用户应能在原位置继续浏览。

## Sub-features

- `divider` 拖动、停住、反向和松手。
- `detail-back` 打开一篇返回、换另一篇再返回。

## How to get to it (user POV)

宽窗双栏 → 左侧画廊滚至中段 → 点卡片 → 右栏返回。再打开一篇，拖动分隔线，点左栏另一篇后返回。

## Driving it with integration_test

前提是 iPad 双栏，能看到分隔线。画廊用例自带本地卡片。

- `ioscase ipad_gallery_back` 查两条 `IPAD_GALLERY_BACK`。右栏详情退出，左栏前后可见条目 gid 相同，纵坐标和滚动偏移差均小于 1 逻辑像素，error 为空。继续滚动检查列表仍可用。
- `ioscase ipad_split_view` 从 `ResizableSplitView.handleKey` 拖右 40，停 500 ms，再拖左 30。核对停住和松手后无追赶，净位移 10，左右导航栈与右栏内容保留。

## Gotchas

第二项使用测试详情页。真实卡片返回看第一项。跨重启的比例保存要用普通安装重开核对。模拟器位置断言不证明手指跟随感或 Stage Manager 的真实窗口行为，真机另记。
