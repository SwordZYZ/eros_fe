# 复用、对照与真机

## 先识别构建

同一任务核对 commit、工作区差异与测试源码哈希、锁文件、SDK、入口、模式、架构、Bundle ID、版本和 Build。模拟器 Debug、真机 Debug、签名 Profile、未签名 Release 分开记录。换分支或依赖后重新 prepare。普通模拟器入口可用 `iosdev build ios --simulator --debug` 或 `iosdev run --debug -d "$udid"`。冒烟和 `ioscase` 使用各自的测试入口，不能用现成的普通包替代。

- 调试会话里 `r` 热重载，`R` 热重启，`q` 停止。Swift、插件、签名或构建配置改变后重建。复用既有包只证明该包的行为。
- 回归对照先测候选，再在相同机型、窗口、数据、网络和冷热条件下复测基线异常点。覆盖升级单独验，在可保留数据的普通安装上记录旧版设置、列表位置、任务和文件，覆盖后重启核对。集成测试可能卸载 App，不能用于此路径。

## 只读核对已装版本

沿用入口的 `run` 和证据目录，用 `xcrun devicectl list devices` 确认 `IPAD_UDID`，指定开发标识 `bundle_id` 后，执行 `xcrun devicectl device info apps --device "$IPAD_UDID" --bundle-id "$bundle_id" --json-output "$run/evidence/installed.json"`。只读复核到此即可。当前版本不能证明升级首次启动或历史事件，空日志记无证据。

## 真机安装验收

遵守本机 `AGENTS.md`、`docs/ios-development.md` 和主 checkout 的 `docs/ios-ipa-version.md`。新建真机验收包前先在共用版本锁内登记来源和编号。缺登记信息时先完成模拟器可验证项。普通自动化和模拟器测试不分配发行编号。不要向日用或手动验收的 Bundle ID 安装集成测试。真机冒烟另用专门 checkout、标识和未登录数据。

用 `xcrun devicectl list devices` 确认已准备的目标，`IPAD_UDID` 为实际设备，`bundle_id` 为本地开发标识。锁屏回归先通过同源码 `iosdev ci`。以下为已登记 `version` 和 `number` 的签名 Profile 示例。构建后先核对包内信息并回填记录，失败或取消也登记，编号不复用。

```sh
app="$PWD/build/ios/iphoneos/fehviewer.app"
iosdev prepare --device && iosdev build ios --profile \
  --build-name "$version" --build-number "$number" &&
  codesign --verify --strict "$app" &&
  plutil -p "$app/Info.plist" | grep -E 'CFBundle(Identifier|ShortVersionString|Version)'
```

签名、application-identifier、版本及覆盖目标一致才安装。各 checkout 对同一设备串行。只在获准设备执行，保留原容器，失败不卸载、不清数据。

```sh
python3 scripts/ios_lock.py -- xcrun devicectl device install app \
  --device "$IPAD_UDID" --timeout 60 "$app" &&
  xcrun devicectl device process launch --device "$IPAD_UDID" --timeout 20 \
    --json-output "$run/evidence/launch.json" "$bundle_id"
```

同一 Profile 可单独启动。Debug 需调试连接，预先按登记值用 `iosdev build ios --debug` 加相同版本参数构建，再 `FLUTTER_LLDB_DEBUGGING=true iosdev run --debug -d "$IPAD_UDID" --use-application-binary "$app"`。交付记录实际安装状态和待使用者操作的步骤。未签名 IPA 走独立发行流程。
