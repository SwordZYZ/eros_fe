# 环境、隔离与故障

## 首次准备

从仓库根目录核对 `.fvmrc`、[工具链](../../../../scripts/ios_toolchain.json)、`xcodebuild -version`、`xcode-select -p`、`xcrun simctl list runtimes`、`bundle --version` 和磁盘。当前基线为 Apple Silicon、Xcode 27.2、arm64 iOS 27.2、Flutter 3.47.3。已有匹配 SDK 和缓存优先复用。缺 SDK 时用 `fvm install 3.47.3`、`fvm use 3.47.3 --skip-pub-get` 建好项目链接。不要回退系统 SDK。

`iosdev prepare --simulator` 从样例建立缺失的本地配置，按锁恢复 Pub、Bundler 和 Pods，并生成代码。无需私有 Firebase。保留 `pubspec.lock`、`Gemfile.lock`、`ios/Podfile.lock`，不升级依赖。`iosdev check` 核对环境，会写日志并枚举设备。缺 runtime 先安装匹配镜像。仅缺模拟设备时可先创建再 check。

## 独立设备

`auto` 按 checkout 路径选名，不按任务隔离。可先计算名称，和 `python3 scripts/ios_simulator.py --check` 对照。

```sh
python3 -c 'import hashlib,pathlib; print("Eros-FE-"+hashlib.sha256(str(pathlib.Path.cwd().resolve()).encode()).hexdigest()[:10])'
```

有其他任务、需空数据或无法确认归属时，用入口变量和新任务名。先用 `xcrun simctl list devicetypes` 核对型号。只创建一次，立即记录 UDID。

```sh
udid=$(python3 scripts/ios_lock.py -- xcrun simctl create "Eros-FE-$task" \
  com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11-inch-M5-12GB \
  com.apple.CoreSimulator.SimRuntime.iOS-27-2) &&
  printf '%s\n' "$udid" > "$run/evidence/udid.txt"
```

回到 Launch，设 `sim="$udid"`。已完成 prepare 和 check 时可直接 `iosdev smoke --simulator "$udid"`，它也会等待启动。`ioscase` 需要已启动的设备。`Booted` 可能还在迁移数据，等 `bootstatus` 完成。不要对未知设备安装、擦除或关机。

## 根据现象查一项

| 现象 | 处理 |
| --- | --- |
| 构建锁等待 | `IOS_LOCK_WAIT=0 scripts/ios_dev.sh check` 遇忙返回 75。核对持有者和调试会话，不删锁。同一 checkout 的 Pods 会随 SDK 切换，其他构建和安装也要走 `python3 scripts/ios_lock.py --`。并行用独立 worktree、生成目录和设备。 |
| 构建或启动失败 | 查最先报错的步骤、退出码和原始输出。用 `xcrun simctl list devices`、`xcodebuild -version` 或 `xcrun devicectl list devices` 区分工具和封装故障。对应日志无清单时另存外层 stderr。连接失败先查权限、runtime 挂载和 USB。 |
| 找不到控件 | 先核对机型、宽高、当前栏位、语言、登录与隐藏设置。按当前可见标签或 hitTestable 查找，等动画结束。不要降低断言或用旧坐标。 |
| 找不到 App | 测试结束后可能已卸载。要观察普通应用，用 `iosdev run --debug -d "$udid"`，另一个终端只读检查。不要在持锁的 run 内另起同锁构建。 |

普通会话用本轮实际 Bundle ID。示例按样例配置读取，若配置格式不同以包内值为准。以下命令只读，核对安装路径、版本、启动 PID 与本轮记录，进程存在还要观察页面能否操作。

```sh
bundle_id=$(awk '/^IOS_DEVELOPMENT_BUNDLE_IDENTIFIER[[:space:]]*=/{sub(/^[^=]*=[[:space:]]*/, ""); print $1}' ios/Flutter/Local.xcconfig)
app=$(xcrun simctl get_app_container "$udid" "$bundle_id" app) &&
  plutil -p "$app/Info.plist" | grep -E 'CFBundle(Identifier|ShortVersionString|Version)'
xcrun simctl spawn "$udid" launchctl list | grep -F "$bundle_id"
```
