# 测试样本和本地基线

## 仓库自带

普通冒烟和功能地图的 `ioscase` 不需要私有探针。分栏使用本地卡片，收藏使用 [回环服务](../../../../test/fixtures/favorite_server.dart)，阅读使用应用内图片。回环结果不代表真实站点。额外专项可用 `ioscase ios_app_backup` 核对备份脱敏和损坏数据保护，或 `ioscase ipad_search_transport` 检查搜索请求，先读对应用例的前提和替代边界。

## Debug 探针

仅当需要固定画廊、种子或生命周期事件时读取。`local_tools/ios_baseline_probe.dart`、`local_tools/ios_baseline_driver.dart` 和 `local_tools/fixtures/ios_baseline_data.dart` 只保存在本机，缺失按本机手册从主 checkout 恢复，先确认目录受忽略且不覆盖。缺私有样本时记录阻塞。共享图片在 [integration_test/fixtures](../../../../integration_test/fixtures/ios_mlkit_images.dart)。

- 专用模拟器在入口 shell 运行 `iosdev run --debug -d "$udid" --target local_tools/ios_baseline_probe.dart`。真机按[登记和签名流程](versions.md)构建 Debug，在构建和运行时都指定该 target。整个 run 持锁，保留终端。
- 另一终端从同一根目录设置相同的 `task`、`run` 和 `IOS_LOG_DIR`，从本次 `*-run-*.log` 确认 `IOS_BASELINE_READY` 和 VM Service 已就绪。令 `RUN_LOG` 为这一个日志的路径，不把认证 URL 写进报告。每次调用写新结果。

```sh
baseline(){
  local result
  result=$(mktemp -d "$run/evidence/probe.XXXXXXXX") || return 1
  .fvm/flutter_sdk/bin/dart \
    --packages="$PWD/.fvm/flutter_sdk/packages/flutter_tools/.dart_tool/package_config.json" \
    local_tools/ios_baseline_driver.dart "$RUN_LOG" "$1" "$result/result.json" "${@:2}"
}
baseline snapshot && baseline gallery
```

模拟器可在 `baseline gallery`、`baseline torrent` 和 `baseline smoke` 后分别用 `xcrun simctl io "$udid" screenshot` 加不同的输出文件路径，核对详情、菜单、重开详情。查看每次 JSON 的 tap、result、error 和各项 status。`baseline torrent` 从详情开种子，`baseline smoke` 从种子菜单检查返回并重开画廊。`baseline privacy enabled=true` / `enabled=false` 在详情测试开关。`baseline lifecycle_begin label=lock` 与 `baseline lifecycle_end label=lock` 中间由使用者执行真实操作，见[锁屏恢复](../features/lifecycle.md)。

## 断连取证

锁屏前后分别保留 `xcrun devicectl device info processes --device "$IPAD_UDID" --search fehviewer`、设备详情和崩溃清单。断连时在重启前另取探针事件。普通 Profile 没有该文件。

```sh
snapshot_dir=$(mktemp -d "$run/evidence/device.XXXXXXXX") &&
  xcrun devicectl device copy from --device "$IPAD_UDID" \
    --domain-type appDataContainer --domain-identifier "$bundle_id" \
    --source Documents/ios-baseline-events.json \
    --destination "$snapshot_dir/events.json" --timeout 20 &&
  python3 -m json.tool "$snapshot_dir/events.json" > /dev/null
```

保留真实失败和需要原生观察的结果。驱动退出码、无异常或一次截图都不能替代使用者确认。还原设置，用 `q` 结束本轮会话，按[证据约定](evidence.md)复核。
