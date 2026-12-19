# 本地样本与请求证据

只使用空白专用 AVD 和新目录。以下从仓库根目录执行，沿用入口的函数。生成器只用 Python 3.9+ 标准库，不需要历史缓存、数据库注入或外部素材。

## 无需服务的最小样本

```sh
run="docs/work/local/$task/cli/$(cat "docs/work/local/$task/cli/current")"
work=$(mktemp -d "$run/evidence/gallery.XXXXXXXX")
p=18571
sample(){ scripts/gallery_fixture.py --port "$p" "$@"; }
sample seed "$work/seed" D
proof status
root=/sdcard/Android/data/com.honjow.fehviewer/files/Download
ad shell "test ! -e $root/D && mkdir -p $root" && ad push "$work/seed/D" "$root/"
```

先在设置确认实际 Download Location。上面是英文默认目录。若使用 SAF，在系统选择器授权专用空树后改用该树实际可见的测试路径。只向新的子目录推送，拒绝覆盖。进入设置 → 下载 → Restore tasks data，返回后点底部 Download。卡片 D 应有 4 页。按[阅读页](../features/reader.md)验证。

```sh
mkdir "$work/pulled" && ad pull "$root/D" "$work/pulled/" &&
  sample audit "$work/pulled" D >"$work/D.json"
```

audit 针对完成态，按每页独立核对 SHA-256、缺页、重复数字文件名、额外文件、.info 计数、状态和路径，异常退出非零。它不证明 SAF 文档标识或图片来自网络。保留 JSON 和关键样本，确认后清理大文件副本。

## 按需换样本

| 命令（用新目录） | 用途 |
| --- | --- |
| `sample seed "$work/queue" A B C U` | 1/8、1/10、1/6、3/8 的暂停任务 |
| `sample seed "$work/broken" D --damage` | 仅生成故障副本，2 缺失、3 空、4 损坏，不碰设备已有文件 |
| `sample seed "$work/large" L P` | 两本各 200 页，320×480 纯色与 1200×1800 噪声头部大图，P 约 220 MiB，按需只选一本 |

同一字母有固定 gid，不要在同一任务库叠加不同版本。固定色码便于逐页复核。跨环境 zlib 输出可能不同，字节对照保留同轮原件。

## 联网续传与限流

先确认主机和设备端口空闲。服务只监听本机，生成、服务和转发使用同一端口。先启动后导入对应暂停任务，点击真实继续按钮。每次启动选新日志。

```sh
log=$(mktemp "$work/http.XXXXXXXX")
sample_server=scripts/gallery_fixture.py
"$sample_server" --port "$p" serve --delay 2 --fail image --code 429 >"$log" 2>&1 &
pid=$!
ad reverse --list
```

确认日志有 Ready 且该 PID 仍运行，执行 `ad reverse --no-rebind tcp:$p tcp:$p`，仅成功建立后登记归属。出现端口冲突时换端口并重新生成样本。U 的 first、next、image 分别匹配首页 ?p=0、分页 ?p=1、第 5 页图片。next 自动拆页。code 可用 429 或 509。慢响应和排队用 --delay 4，省掉 --fail。用日志中 begin、sent、HTTP 状态与 UI、文件交叉验证。停止故障服务后同端口启动正常服务，分页场景保留 --split。应用可能清除旧直链，确认实际请求命中。

在启动服务的同一 shell 中核对自己记录的 PID 后 `kill "$pid"; wait "$pid"`。只移除本次成功建立且仍匹配的转发 `ad reverse --remove tcp:$p`，再查 `ad reverse --list`。模拟器重启后复查转发。勿停止整台 adb 服务。
