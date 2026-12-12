# 更新日志

本分支（`huang.audioplus` / **Audio Plus**）的改动，相对上游
[Ziryt/omarchy-plugin-audio](https://github.com/Ziryt/omarchy-plugin-audio) 记录如下。
上游自身的变更史见 `docs/UPSTREAM-README.md`。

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
