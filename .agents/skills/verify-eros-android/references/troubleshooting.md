# 根据现象查一项

| 现象 | 先取证，再决定处理 |
| --- | --- |
| 没有可驱动设备 | [平台手册](../../../../docs/android-development.md)列出 FVM、SDK 包和 AVD 创建命令。检查已有镜像及 ABI、加速、磁盘与空闲偶数端口。可复用已安装的同 API Play 镜像。使用新 AVD 名，首次启动等待桌面稳定。 |
| ADB unauthorized | 用 `adb devices -l` 区分离线和未授权。核对首次启动 AVD 与现有 ADB 服务使用的 HOME、ANDROID_USER_HOME 和密钥来源。隔离构建环境可单独设置，设备操作保持一致。切换 HOME 未必修复已初始化的 AVD，可用同一设备环境另建空白专用 AVD 对照。保留原设备，不重置全局 ADB 或密钥。 |
| doctor 选错 JDK | 对照 JAVA_HOME、项目的 `.fvm/flutter_sdk/bin/flutter doctor -v` 中 Java binary at 和 SDK 路径。Flutter 可能优先用 Android Studio 或旧配置。优先已有隔离 HOME，保持同一任务的设备锁目录一致。不擅改全局配置。 |
| Gradle 看似反复下载 | 核对 wrapper URL、校验值、GRADLE_USER_HOME 中 wrapper/dists 与 caches/modules-2/files-2.1，确认 Android Studio 与 CLI 使用同一缓存。比较相同坐标、内容哈希、有效字节增长、构建日志与磁盘。缓存总量不等于网络下载量。重复同一失败先查代理、证书、仓库元数据或锁竞争，别清共享缓存或无限重试。离线缺动态索引不证明缺包。 |
| 选择构建环境 | build 会重新生成受跟踪文件。需要隔离时可用独立检出，核对待测改动也在副本中。切换 HOME 前定位 SDK、FVM、PUB_CACHE 和 GRADLE_USER_HOME，避免重复拉取。Pub 的 Downloading packages 提示不能单独证明有重复下载。 |
| 新构建失败 | `dev report` 指向最新尝试。按步骤日志定位，保留失败编号。当前公开构建无需 Firebase 占位。旧版诊断修改仅在明确的隔离历史对照使用，不更改共享 Pub 缓存、签名或裁剪条件。 |
| Launch failed | 先保存失败记录。CLI 检查 am start -W 的 Status，再检查进程与前台。单独复测见下。保留首轮，按需做同机同签名同数据对照。 |
| 会话不匹配 | `adb devices`、`ad emu avd name` 和 `ad emu avd path` 只读核对归属。脚本受控重启用 `dev reboot`，等待超时后同命令只复核 pending。裸 reboot 或换机不得直接改 boot ID，按平台手册处理。 |
| UI 空或点错 | 先看当前 Activity、弹窗、语言和转场。用 `proof ui --match Download`。唯一匹配的长标签会完整输出并带 shell 转义，可作为 tap 参数。无法用标签时依据本次截图与 bounds 选择 adb 操作，记录坐标及尺寸。系统选择器用原生工具。 |

## 冷启复测

核实任务设备和未保存数据，沿用入口变量。单次采样输出落在新目录，原始日志只留本地。

```sh
d=$(mktemp -d "docs/work/local/$task/debug/start.XXXXXXXX")
pkg=com.honjow.fehviewer
ad shell wm size >"$d/display"
ad shell am force-stop "$pkg"
ad shell am start -W -n "$pkg/.MainActivity" >"$d/am" 2>&1
ad logcat -d -s ActivityTaskManager | grep -F "$pkg" >"$d/activity"
ad shell dumpsys activity activities | grep ResumedActivity >"$d/front"
```

超时后再观察是否出现同次 START 对应的 Displayed、崩溃或 ANR。区分系统等待时间、首帧与可交互。怀疑系统争用时在启动前同步采集 `ad shell top -b -n 20 -d 1 -m 10`，控制分辨率、渲染器、开机时长和缓存。既往对照中两版 Debug 在高负载下均超时后显示，撤压后恢复。它提示一种可能原因，不能代替本次证据。不要自动放宽阈值或把重试算成首轮通过。
