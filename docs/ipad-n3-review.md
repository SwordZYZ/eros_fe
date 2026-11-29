# N3 iPad 导航改动与验收

基线为 `1924593e`。第一轮实现提交为 `961dbc27`，后续修订位于 `codex/ipad-navigation-n3` 分支。模拟器使用 iOS 27.2，覆盖 iPad Pro 11 英寸（M5）和 iPhone 17 Pro。真机记录来自 iPad Pro 11 英寸（M4）的 [N3 真机清单](ipad-n3-device-checklist.md)。

| 任务 | 修改内容 | 模拟器结果 | 真机结果 |
| --- | --- | --- | --- |
| 602 · 统一防跳顶 | 导航容器标记单栏、左栏和右栏。公共脚手架隔离 iPad 单栏及左栏的系统状态栏回顶，复用路由滚动控制器。迁移画廊、收藏、排行、搜索、历史和下载等列表。 | 5 次回归通过。详情往返、单双栏切换和状态栏事件保留可见条目与偏移，画廊仍可主动回顶。 | iPad 单栏和双栏防跳顶、详情及评论逐级返回通过。搜索、评论和下载的主动回顶入口差异转入 603。 |
| 603 · 补齐主动回顶 | 普通搜索、收藏搜索、快捷搜索和评论支持点标题回顶。下载重按已选「画廊／归档」或当前底栏标签可回顶，两段各自保留位置。评论输入区独立滚动。 | 4 次回归通过。覆盖标题回顶、下载分段与底栏、「更多」下载、评论缩窗及 iPhone 快捷搜索原生状态栏回顶。 | iPad 各项回顶与防跳顶通过，评论输入及滚动正常。历史、下载从单栏打开后拉宽仍占满窗口的问题转入 604。 |
| 604 · 修复历史、下载入口缩放 | iPad 上的左上角直达和「更多」入口统一把历史、下载推入已挂载的左栏导航栈。页面随栏宽调整，历史详情沿用右栏流程。 | iPad 单栏、双栏和 iPhone 回归均通过。历史、下载的四条入口路径缩放后保留页面实例和滚动偏移。历史详情返回、下载回顶及防跳顶通过。 | 四项全部通过。历史和下载拉宽后留在左栏，历史详情出现在右栏，返回保留原条目。下载保留所选分段及两张列表的位置。 |
| 605 · 修复缩窗后选词返回（P2） | 点选快捷搜索词条时，经页面实际所属的 Navigator 弹出并返回选词结果。 | iPad 双栏打开快捷搜索，缩成单栏后选词，确认原搜索页实例保留、词条回填且光标停在末尾。 | 选词回填通过。快捷搜索铺满窗口的布局问题转入 606。 |
| 606 · 快捷搜索随左栏缩放 | 首页的画廊搜索和收藏搜索使用已挂载的左栏导航栈，快捷搜索沿用原搜索页所在的栈。 | iPad 单栏拉宽和双栏缩窄均通过，验证页面实例、滚动偏移和选词回填。iPhone 复验通过，覆盖标题回顶、原生状态栏回顶及选词。 | 两项全部通过。窄窗打开后拉宽，快捷搜索留在左栏，分隔条及右栏可见，列表位置保留；双栏缩回单栏后仍可选词并回填原搜索页。 |

各轮完整 Flutter 测试均为 32 项通过，静态分析相对各轮对照无新增诊断。iPad 清单已测项均通过。iPhone 真机对照仍待测，发布评论留在 [E3](ipad-navigation-todo.md#待补证)。

## 模拟器证据

- [602 模拟器记录](/private/tmp/eros-ipad-n3.59BQWz/REPORT.md)
- [603 模拟器记录](/private/tmp/eros-ipad-n3.59BQWz/explicit-top/RESUMED-REPORT.md)
- [604 模拟器结果](/private/tmp/eros-ipad-n3.59BQWz/left-menu/simulator-results.txt) · [604 四条入口缩放日志](/private/tmp/eros-ipad-n3.59BQWz/left-menu/ipad-single.log)
- [605 iPad 缩窗选词日志](/private/tmp/eros-ipad-n3.59BQWz/quick-search-resize/ipad-split.log)
- [606 iPad 单栏拉宽](/private/tmp/eros-ipad-n3.59BQWz/quick-search-left/ipad-single.log) · [双栏缩窄](/private/tmp/eros-ipad-n3.59BQWz/quick-search-left/ipad-split.log) · [iPhone 复验](/private/tmp/eros-ipad-n3.59BQWz/quick-search-left/iphone-retry.log)
