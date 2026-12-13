# 更新日志

本分支（`huang.audioplus` / **Audio Plus**）的改动，相对上游
[Ziryt/omarchy-plugin-audio](https://github.com/Ziryt/omarchy-plugin-audio) 记录如下。
上游自身的变更史见 `docs/UPSTREAM-README.md`。

## 4.0.6 — 2026-12-13

4.0 页的设置改的是"选择"，真正生效要重写 drop-in 并重启 PipeWire，但界面上的滑块看起来是实时的。

### 新增

- **「重新应用 4.0」按钮**：启用状态下改完延迟/设备，不用先关闭再启用，按一下就用当前选择
  重写配置。代价仍是约 2 秒静音（`target.delay.sec` 是 `libpipewire-module-loopback` 的
  实例化参数，运行中的模块改不了，见 4.0.5 的实测）。
- **未生效提示**：选择与正在运行的配置不一致时，延迟数值旁标「· 未生效」，顶部一行写明
  「改动尚未生效（当前生效延迟 N 毫秒）」。

### 修复

- "正在生效的值"取自 **drop-in 文件本身**（`~/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf`），
  不是面板里记的副本：重启 shell、手改文件、旧版本写的状态都不会让它说谎。
- `static-checks.sh` 增加接线检查：`reapplySurround()`、按钮、提示、drop-in 回读任一被删掉就报错。

## 4.0.5 — 2026-12-13

重启 PipeWire 后固定 `sleep 2` 太短，蓝牙目标设备还没回来，面板就拿着一份缺设备的列表去刷新。

### 修复

- 启用 4.0：重启后**轮询等两个目标 sink 真的出现**（最多 15 秒）再退出，
  不再猜时间；目标一直不出现时在 stderr 提示「蓝牙可能未连接」。
- 关闭 4.0：只有当被移除的配置引用了 `bluez_output` 时才等蓝牙回来，
  普通立体声 4.0 不会白等。
- 实测：完整重启 `pipewire` / `pipewire-pulse` / `wireplumber` 后，蓝牙 sink
  约 **6 秒**才重新出现（而旧代码只等 2 秒）。

## 4.0.4 — 2026-12-13

关闭（或启用）4.0 无线拆分后，面板的「输出」「播放」两个视图空着、看不到设备。

### 修复

- **根因**：两个 `Process.onExited` 处理器把 `id:` 当成属性访问，写成
  `root.surroundConfigFile.save()` / `root.profileSettleTimer.restart()`。`id` 只能
  用裸标识符访问，`root.<id>` 求值为 `undefined`，调用时抛
  `TypeError: Cannot call method 'save' of undefined`（shell 日志里可见），
  **其后的 `refreshDisplayAudioModels()` 就不再执行**——而这时列表正是
  PipeWire 重启期间拍下的空快照，于是一直空着。
- 换成裸 id / `saveSurroundConfig()`，并把刷新提到写状态文件**之前**：
  保存失败也不该让面板留在空列表上。
- 换声卡 profile 的路径有同一个笔误：`profileSwitching` 会永久卡在 `true`，
  此后所有刷新都提前返回——同样表现为看不到设备。已一并修掉。

### 测试

- 新增 `tests/static-checks.sh`（挂进 `make test`）：扫所有 `*.qml`，找出把
  本文件里只有 `id:` 的对象用 `root.`/`panel.` 访问的地方，并把命中行打出来。
  对 4.0.3 的代码它会报出上面两处。`qmllint` 查不出这类错误。

## 4.0.3 — 2026-12-12

市场 review 第二轮（[issue #18056](https://github.com/omacom/omarchy-plugin-marketplace/issues/18056)）
的最后一条 Medium：失败回滚必须把 live drop-in 和备份各自放回原处。

### 修复

- **apply 回滚不再拿第一个备份当兜底**：写之前把当前 live drop-in 快照到临时目录，
  重启失败时按快照恢复（原来恢复的是 `$conf.bak`，会丢掉最近一次能用的配置）。
- **disable 回滚不再丢用户的备份**：原来把用户的原始备份挪进 live 路径，重启失败
  就 `rm -f "$conf"`，用户的备份随之消失。现在用 `restored_bak` 记住它去了哪里，
  失败时先把它放回 `$conf.bak`，再把我们的 drop-in 放回 live 路径，一个文件都不删。

### 测试

- 新增 `tests/rollback.sh`：用沙箱 `HOME` + 假的 `systemctl`（可令 restart 失败）
  真跑这两个脚本，再逐字节比对 live 与备份。7 个用例，已接进 `make test`。
- 这两个用例在改之前的代码上会失败，正好复现 review 说的两件事：
  - 旧的 apply 回滚后 live 变成 `user-original`（丢掉了最近可用配置）；
  - 旧的 disable 回滚后备份变成空（用户的原始备份被删）。

## 4.0.2 — 2026-12-12

维护者 review（[issue #18056](https://github.com/omacom/omarchy-plugin-marketplace/issues/18056)）指出的三点全部落实。

### 修复

- **不再覆盖不是自己写的 drop-in**：`90-omarchy-surround-4.0.conf` 首行写入
  `# managed-by: huang.audioplus`。启用/关闭前先比对 marker，文件不是本插件生成的就拒绝
  执行（退出码 3），一个字节都不改，面板提示"未改动 / 未删除"。
- **备份只做一次**：重复启用不会再用当前内容覆盖 `$conf.bak`。关闭时若备份不含 marker
  （旧版本留下的用户原配置），把它还原回 `$conf` 而不是删掉。
- **失败可恢复**：PipeWire 重启失败时，启用会回滚（有备份则恢复、无备份则删除刚写的文件），
  关闭会把配置和备份放回原处，退出码 4，面板提示"已回滚 / 已恢复"，不再留下半应用的配置。
- **状态在成功后落盘**：`surroundEnabled` 不再于操作开始前写入 `surround.json`。只有进程
  退出码为 0 才保存启用状态；失败时写回回滚后的真实状态。

### 测试

- 新增 `test_surroundRemoveArgs`，并在 apply 侧断言 marker、拒绝逻辑、单次备份、回滚分支
  （199 passed）。
- 另用桩 `systemctl` 实跑 8 个场景：外来文件被拒（内容/备份都不动）、全新启用、重复启用
  不覆盖备份、重启失败回滚（有/无旧配置两种）、关闭时拒删外来文件、关闭时删除自己的文件、
  关闭时把用户原备份还原回去 —— 全部通过。

## 4.0.1 — 2026-12-12

响应 Omarchy 市场校验的两条 informational 提示，并为安全基线补文档。

### 修复

- **Qt 6.12 的 `Color` 遮蔽**：37 处裸 `Color.*` 全部改为 `Commons.Color.*`（11 个文件加
  `import qs.Commons as Commons`）。市场静态检查报的 `qt612-unqualified-color` 消除，
  45 个 QML 文件 `qmllint` 零告警。
- **不再访问第一方插件服务**：`bar?.shell?.firstPartyServiceFor("omarchy.media")` 被
  Omarchy 4.5+ 的第三方 facade 加固限制（市场报 `third-party-service-restricted`）。
  改为 `Model.activeMprisPlayer(Mpris.players)` 自己挑正在播放的播放器，行为不变，
  新增 `test_activeMprisPlayer` 覆盖（199 passed）。

### 文档

- 新增「权限边界」一节：唯一会改系统状态的动作是 4.0 环绕页的「应用/移除」——
  写 `~/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf` 并
  `systemctl --user restart pipewire pipewire-pulse wireplumber`（用户级，音频中断约 2 秒），
  其余只读，不联网不下载。
- 新增「Omarchy 4.5 / 4.6 兼容」一节。

## 4.0.0 — 2026-12-12

首个「Audio Plus」发布版：上游 Extended Audio + 汉化 + 4.0 无线环绕 + 修复。

本节列出的代码改动**由 AI 编码助手（pi）编写**，huang 提出需求、逐项审查、
运行 `make test` / `make coverage` / 真机切换验证后合并。上游代码本身是 Ziryt 手写的。

### 新增

- **4.0 无线后环绕**：FL/FR 走主输出、RL/RR 走蓝牙；主输出选蓝牙时前置随之改用蓝牙。
- **模式切换**：`4.0` / `2.0`。
- **中置 FC、低音 LFE 可拆到独立 sink**，未拆时折叠进前置由 channelmixer 下混。
- **前置延迟** 0–2000 毫秒，用于补偿蓝牙链路延迟。
- 启用后写入 `~/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf`
  并重启 PipeWire；关闭时连同 `.bak` 一起删除。
- 环绕设置持久化到 `surround.json`。

### 汉化

- 界面文案全面中文：八个视图标题、按钮、菜单、提示、设备名友好化、流标签。

### 修复

- **`pro-audio` 配置切换崩溃（SIGSEGV）**：设备缓存放回了已被 PipeWire 销毁的节点
  对象，Graph 的 `Repeater` 枚举到死指针。现在放回模型前用 `Model.isLiveNode()`
  校验引用，配置切换期间挂起设备刷新。
- **前置延迟放大 1000 倍**：毫秒值被直接写进 `target.delay.sec`（150 毫秒 → 150 秒）。
  改为除法换算，上限 5 秒（`panel/Commands.js`）。
- **测试**：补齐 12 个零覆盖的环绕函数；修正汉化后残留英文断言。`198 passed / 0 failed`，
  `make coverage` 门禁可用。

### 变更

- 插件 id：`ziryt.audio-4.0` → `huang.audioplus`；显示名 `Audio Plus`。
  与上游 `ziryt.audio` 不同名，可共存。
- 状态目录：`~/.local/state/omarchy/huang.audioplus/`。
- 源码纳入 git 管理，保留上游 MIT 版权声明。
