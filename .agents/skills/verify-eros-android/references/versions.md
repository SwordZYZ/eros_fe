# 复用、版本对照与升级

同一任务先查 `docs/work/local/$task/cli/current` 指向的目录和 `evidence/apk.json`。核对 commit、dirty、构建条件、签名和哈希。dirty 还需要相应补丁或文件校验。复用历史包不证明当前源码能构建。

跨任务时令 `src` 指向可信 CLI 构建编号目录（含 build/app-debug.apk 和 evidence/apk.json）。用入口定义的函数，空任务先 `dev doctor` 初始化。AVD 已启动时省略 start。

```sh
proof reuse "$src" && dev start && dev install && dev smoke
```

复用会复制 APK 到新尝试，复核包名、版本、签名及哈希，记录 reused_from 和原构建编号。预留一份 APK 的空间。导入或构建失败后当前尝试不可安装，先查看失败记录，不回退旧包。只有散装 APK 时，另核来源、签名、版本和哈希，不伪造 CLI 清单。

- 判断回归时用同配置、同数据和相同触发条件，先验证候选，再对异常点跑基线。记录系统负载、网络和冷热状态。失败复测不覆盖首轮。历史诊断包单列，避免把构建差异当产品差异。
- 升级是独立问题。用新的专用 AVD 启动旧版，至少留一项完成、一项暂停，含 SAF 目录。保存任务数、进度、授权、页哈希和离线阅读证据。先 `dev report`，再在同一任务、同一会话 `proof reuse "$candidate" && dev install && dev smoke`，或从目标源码 `dev build` 后安装。CLI 校验签名和版本后 install -r。签名不匹配或降级时保留现场，不卸载、不清数据。
- 核实任务和目录身份、离线阅读、联网续传、重启后再次离线阅读。干净安装通过不能替代覆盖升级。若两包签名不同，记录阻塞，改用可信同签构建。
