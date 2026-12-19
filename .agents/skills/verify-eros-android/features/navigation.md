# 从首页进入下载设置再返回

## Sub-features

冷启动可交互，设置子页可达，返回后仍可切换标签。

## How to get to it (user POV)

首页底部设置 → 下载 → 返回设置 → 画廊。底部另有下载标签，打开的是任务列表。

## Driving it with adb

用 SKILL.md 中的函数。英文默认布局已验证，其他语言先查当前标签。

```sh
proof status
proof ui --match 'Tab '
proof tap 'Settings, Tab 5 of 5'
proof ui --match Download
proof tap Download
proof ui --png
ad shell input keyevent BACK
proof ui --match Settings
proof tap 'Gallery, Tab 1 of 5'
proof ui --match Popular
```

下载设置应有 Download Location、并发选项和 Restore tasks data。返回后看到 Settings 标题，再回首页能看到 Popular。若改动涉及设置持久化，改一项可恢复的测试值，冷启核对后还原。

## Gotchas

离线或站点限制可能使列表空白。标签可用只证明本地导航，线上详情和封面要另验。弹窗、无障碍节点合并或自定义标签顺序会改变文本。先确认可见控件再点，别复用历史坐标。
