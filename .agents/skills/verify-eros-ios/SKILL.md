---
name: verify-eros-ios
description: Eros-FE iOS / iPadOS 开发验收。构建、模拟器 UI、分栏、收藏、下载与阅读、账号迁移、真机回归和启动排查。
---

# Eros-FE iOS / iPadOS

按用户可见结果和改动风险选路径。文档或纯逻辑可只查相关项，运行表现要实际驱动。下面的命令可组合或替换，保留项目锁、设备隔离和证据。原生操作优先用 Xcode CLI。

## Launch

先读本机 `docs/ios-development.md`。真机只读、覆盖安装见[版本与设备](references/versions.md)。以下为模拟器，在仓库根目录同一 shell 换用独立任务名。

```sh
task=ios-check
sim=auto
run="$PWD/docs/work/local/$task"
export IOS_LOG_DIR="$run/logs" IOS_FLUTTER_BIN="$PWD/.fvm/flutter_sdk/bin/flutter"
iosdev(){ scripts/ios_dev.sh "$@"; }
mkdir -p "$run/evidence" "$IOS_LOG_DIR"
python3 scripts/ios_simulator.py --check
```

`auto` 按 checkout 复用或新建 iPad。集成测试会覆盖安装且通常卸载。已有设备归属不明或需保留数据时，按[环境与隔离](references/troubleshooting.md)另建专机，设 `sim="$udid"`。

```sh
iosdev prepare --simulator &&
  udid=$(python3 scripts/ios_lock.py -- python3 scripts/ios_simulator.py "$sim") &&
  iosdev check && iosdev smoke --simulator "$udid"
```

核对本次 smoke 清单的 `device_id` 与 `$udid`。依赖已就绪可省准备。空机无需账号，冒烟自动构建启动。核对 `IOS_SMOKE` 的 `cold_start`、`settings`、`navigation` 三项 PASS 及退出码 0。

## Doctor

`python3 scripts/ios_simulator.py --check | grep -F "($udid) (Booted)"` 只读核对固定 runtime 和目标设备，对照本轮设备名和 UDID。冒烟退出后无需常驻 App。交互会话另查[安装身份及进程](references/troubleshooting.md)。不并行驱动同一设备。

## Drive

按[功能地图](features/README.md)选页。下例自动构建并点击设置 → 头像 → Web，再返回两次。冒烟仅直达样式页。

```sh
ioscase(){
  local suite="$1"
  shift
  python3 scripts/ios_lock.py -- python3 scripts/ios_evidence.py \
    --label "$suite" --device "$udid" --output "$IOS_LOG_DIR" -- \
    bundle exec "$IOS_FLUTTER_BIN" test "integration_test/${suite}_test.dart" \
    --no-pub -d "$udid" --reporter expanded "$@"
}
ioscase ipad_settings_avatar
```

## Evidence

核对 `$IOS_LOG_DIR` 中同名 JSON 和日志，另存实际操作、前后状态和文件或请求等副作用。分开报告宿主、模拟器和真机，保留失败与复测。只回传结论、未测项和[证据路径](references/evidence.md)。

## Cleanup

失败也先取证。用 `q` 结束本轮调试，恢复改过的设置，停自建服务。本轮独占且已用完的设备用 `xcrun simctl shutdown "$udid"`，再用 `python3 scripts/ios_simulator.py --check` 复核。按[清理约定](references/evidence.md)处理临时机和副本，复查证据。

## Helpers

`iosdev check-navigation` 检查导航源码，`iosdev ci` 串行跑宿主检查、准备和模拟器冒烟（使用 auto）。固定画廊、隐私与锁屏见[样本工具](references/fixtures.md)。
