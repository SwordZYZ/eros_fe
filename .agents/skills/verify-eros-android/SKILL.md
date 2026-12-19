---
name: verify-eros-android
description: Eros-FE Android 开发验收。用于验证构建、模拟器 UI、下载与离线阅读、SAF、版本对照、覆盖升级或排查启动问题。
---

# Eros-FE Android

从用户能观察到的结果和最可能受影响的路径选验证范围。下列命令可组合、跳过或替换。优先复用可靠脚本，简单操作直接用 adb。文档或纯逻辑改动可只做相关检查；涉及运行表现就实际驱动应用。说明证据为何充分、仍有哪些风险。

## Launch

从仓库根目录执行。已有专用设备时替换下列任务、AVD 和端口。首次准备看[平台手册](../../../docs/android-development.md)。空设备首次启动会自动初始化数据库，首页标签可操作才算可用。

```sh
task=android-check
avd=Eros-API35
port=5576
dev(){ scripts/android_dev.sh "$1" --task "$task" --avd "$avd" --port "$port"; }
proof(){ scripts/android_verify.py --task "$task" "$@"; }
ad(){ adb -s "emulator-$port" "$@"; }
dev build && dev start && dev install && dev smoke
```

同任务已有匹配构建可省 build；运行中的已核实会话可省 start。跨任务用[复用与对照](references/versions.md)。不接管未知设备，不并行驱动同一会话。

## Doctor

`proof status` 只读核对会话、安装包哈希和前台 Activity。工具链用 `dev doctor`。异常按需查[环境与故障](references/troubleshooting.md)。

## Drive

`proof ui --match Tab` 筛选标签，`proof tap 'Settings, Tab 5 of 5'` 按当前唯一完整标签点击，`proof ui --png` 取结果。根据语言和实际布局调整。按需选[功能地图](features/README.md)中的一页。

## Evidence

`dev report` 存步骤快照，`proof index` 按会话索引动作与校验值。另记真实操作、前后状态和关键副作用。区分宿主、模拟器和真机结论，保留失败与复测。只回传结论、边界和[证据路径](references/evidence.md)，避免贴整份日志。

## Cleanup

恢复本次改动的网络和转发，停止自建服务。`dev stop` 后用 `adb devices` 核实。仅清除本次创建且不再需要的临时设备和副本，确认报告与证据仍可读。

## Helpers

`proof pixel` 取屏幕中心 RGB，对照 `scripts/gallery_fixture.py rgb 1`。合成画廊、慢响应、429/509 和文件核验见[样本工具](references/fixtures.md)。只在需要时读取。
