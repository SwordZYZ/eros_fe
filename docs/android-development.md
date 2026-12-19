# Android 公开构建与专用模拟器

在仓库根目录执行。入口为 [android_dev.sh](../scripts/android_dev.sh)，版本见 [.fvmrc](../.fvmrc) 和 [android_toolchain.json](../scripts/android_toolchain.json)。适用于 macOS/Linux、Bash、Python 3.9+ 和 Git。脚本不解密 Firebase 文件，不需要占位 JSON。ML Kit 继续使用独立原生依赖。

日常验收从 [Android Skill](../.agents/skills/verify-eros-android/SKILL.md) 进入。[功能地图](../.agents/skills/verify-eros-android/features/README.md) 按用户行为选测试。会话取证和本地样本的参数分别见 `scripts/android_verify.py --help` 和 `scripts/gallery_fixture.py --help`。

## 首次准备

1. 安装 FVM 与 JDK 17。执行 `fvm install 3.47.3`，再执行 `fvm use 3.47.3 --skip-pub-get`，核对 `.fvm/flutter_sdk`。选择 JDK 17 作为 `JAVA_HOME`，把其 bin 放在 PATH 首位。若 Flutter 使用其他 JDK，可用项目 Flutter 的 `config --jdk-dir` 指向它，该选项会影响当前用户的其他 Flutter 工程。
2. 安装 Android SDK Command-line Tools，设置绝对路径 `ANDROID_HOME`。若已有 `ANDROID_SDK_ROOT`，保持两者一致。首次下载、解压、Gradle 缓存、构建和 AVD 需额外磁盘空间，建议预留 35 GiB 以上。CLI 的 4 GiB 检查仅作低空间预警并中止构建准备。检查硬件虚拟化，Linux 还需当前用户有 KVM 权限。
3. 在已阅读并接受 SDK 许可的本机准备下列包。Apple Silicon 使用 arm64-v8a，Intel/AMD 主机改用 x86_64。AGP 子工程和 blurhash_ffi 可能单独选择 NDK 27.0 和 25.2，主工程使用 28.2。首次运行需要能够访问 Flutter、Pub、Gradle、Google 和 Maven 仓库。

```bash
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
sdkmanager --licenses
IMAGE='system-images;android-35;google_apis;arm64-v8a'
sdkmanager platform-tools emulator 'platforms;android-36' 'build-tools;35.0.0' \
  'ndk;28.2.13676358' 'ndk;27.0.12077973' 'ndk;25.2.9519653' "$IMAGE"
avdmanager create avd -n Eros-API35 -k "$IMAGE"
```

只在首次创建专用 AVD 时执行最后一行。不要强制覆盖同名设备。已有独占设备可用 `--avd Eros-名称 --port 5576` 指定，所有设备命令使用相同参数。仅接受 Eros- 或 Eros_ 前缀和偶数控制台端口。请勿借用个人设备。冷启动禁用快照加载和保存，保留虚拟磁盘数据。需要干净环境时另建专用 AVD。

## 签名与入口

默认使用 SDK 的本地 Debug 密钥。跨机器或跨任务覆盖时，从安全存储载入同一专用 Debug 签名，设置 `ANDROID_DEBUG_STORE`（仓库外绝对路径）、`ANDROID_DEBUG_ALIAS`、`ANDROID_DEBUG_STORE_PASSWORD`、`ANDROID_DEBUG_PASSWORD`。四项一起设置或全部不设。不要把密码写入命令记录或脚本。私钥应独立备份。若默认密钥被重新生成，旧安装无法直接覆盖。发行签名仍由发行工作流单独验证。

```bash
scripts/android_dev.sh doctor
scripts/android_dev.sh build
scripts/android_dev.sh start
scripts/android_dev.sh install
scripts/android_dev.sh smoke
# 需要验证系统重启时执行以下两行
scripts/android_dev.sh reboot
scripts/android_dev.sh smoke
scripts/android_dev.sh stop
scripts/android_dev.sh report
```

- `prepare` 按锁恢复、生成代码和本地配置，由 Flutter 恢复被忽略的 Gradle Wrapper。仓库固定 Gradle 8.14.3 及校验值、AGP 8.11.1、Kotlin 2.2.20。若工具链升级，重新检查 Flutter 的兼容警告和两个 Android 迁移开关。
- `check` 包含准备和 Debug/Release 任务图检查。`build` 包含检查，正常构建 Debug APK 并验签。使用常规 Pub 与 Gradle 缓存，可用独立的 `GRADLE_USER_HOME` 隔离诊断缓存。首次构建可能较慢。保留原混淆和资源裁剪配置，AGP 对 debuggable 构建会禁用混淆与代码优化。
- 安装只针对本次启动并核实名称、API 和启动标识的模拟器。覆盖前核对现有包签名和版本号，失败时不会卸载、降级或清空数据。冒烟检查冷启、前台 Activity、进程存活和崩溃记录。业务验收需另外执行，特别是 SAF 授权、文件身份、下载续传、ML Kit 与真实外置卡测试。
- 独立任务在每条命令附加同一 `--task AC1-example`。同一 checkout 的 CLI 操作串行，设备操作跨 checkout 按 AVD 和端口互斥。不要同时用 Android Studio、裸 Gradle 或其他脚本修改同一设备或构建目录。宿主回归用 `.fvm/flutter_sdk/bin/flutter test --no-pub` 和 `python3 -B -m unittest discover -s scripts/tests -p test_android_dev.py -v`。

## 受控重启

用同一组 `--task`、`--avd` 和 `--port` 执行 `reboot`。脚本先核对当前会话，再向指定模拟器发送一次系统重启命令。等待系统就绪且 boot ID 变化后，复核名称、端口、API、AVD 路径和 Android ID 的组合摘要，再更新会话。随后可直接执行 `smoke` 或 `stop`。依赖端口转发的专项需另行确认转发是否仍然有效。

重启命令成功返回后，会话进入待复核状态。若等待超时，再次执行 `reboot` 只继续复核。待复核期间禁止安装、冒烟和停机。设备不符时先排查端口和 AVD 归属。脚本不会接管外部重启的设备，也不会因身份不符自动停机。若命令中断且未写入待复核记录，按下文过期会话流程处理。

## 故障恢复和收尾

任务根目录为 `docs/work/local/<任务>/`，默认任务名为 `android-dev`。每次执行 `build` 都会先打印新的构建编号，即使同一秒连跑、APK 哈希相同或预检失败也会单独留档。`cli/current` 指向最近一次尝试。启动记录仍在任务根目录的 `debug/session.json`，切换构建不会改变设备身份校验。

在任务根目录下查看 `cli/<构建编号>/` 中的文件。

| 路径 | 内容 |
| --- | --- |
| `build/app-debug.apk` | 本次构建的 Debug 包 |
| `logs/` | 准备、构建和模拟器原始日志。每次启动独立写入 `emulator-<会话编号>.log`，按步骤记录中的 `session=` 查找。系统重启沿用该会话 |
| `evidence/apk.json` | 成功构建的编号、SHA-256、证书和源码信息 |
| `evidence/steps.log` | 本次尝试的操作时间、编号和结果 |
| `evidence/report-*.md` | 每次执行 `report` 生成的独立快照，命令输出完整路径 |

`install`、`smoke` 和 `report` 只使用最近一次尝试。新构建失败时可以执行 `report` 查看失败记录，安装和冒烟会拒绝使用旧包。重新构建成功后再安装和冒烟。需要分享某次验收时，在下一次构建前执行 `report`。此前的快照、APK、步骤和日志仍在原编号下。每次构建会增加磁盘占用，清理时按编号核对保留范围。

首次构建之前的操作单独记在 `cli/unbuilt/`。旧版的 `build/`、`logs/` 和 `evidence/` 保持原样。旧记录缺少构建编号，不自动导入。升级脚本后先运行一次 `build`。人工报告继续放在任务根目录的 `evidence/REPORT.md`。原始日志可能含本地路径及设备信息，仅本地使用。分享前复核报告。

缺工具或网络失败时先恢复依赖和剩余空间，保留锁文件，重新执行失败步骤。签名不符时找回匹配的密钥或另建专用设备。启动记录过期时，先用 `adb devices`、`adb -s emulator-5576 emu avd name` 核实设备和归属，确认原会话已经结束后再移走对应任务的 debug/session.json。禁止清空其他设备或全局停止 ADB。

停止后核对设备列表。手工取证添加的端口转发、服务和测试探针由创建者单独撤销。按[临时文件约定](temporary-files.md)记录并保留复验所需的日志、APK 和快照，确认任务结束后清理专用产物。共享缓存另行管理。提交前检查 `git status --short` 和 `git diff --cached --name-status`。

## Release 编译检查

在按锁准备后执行 `.fvm/flutter_sdk/bin/flutter build apk --release`，再执行 `git diff --exit-code -- pubspec.lock`。Flutter 3.47.3 需要保留默认的 Pub 步骤才能按 Release 模式重新生成 Android 插件注册文件，跳过此步骤可能残留 integration_test 引用。切回 Debug 时重新执行 prepare。没有发行密钥时只验证编译，不能把未签名输出当作发行包。
