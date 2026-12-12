# Audio Plus

Omarchy 音频面板的**中文汉化增强版**：在 [Ziryt](https://github.com/Ziryt) 的
**Extended Audio** 基础上，全面汉化、加入 **4.0 无线后环绕**，并修掉了若干会导致崩溃
或功能失效的缺陷。

面板替换 Omarchy 自带的音频部件，音量、设备、单应用混音、ALSA 硬件混音器、
`pw-top`、PipeWire 接线图全在一处。

## 复刻自谁

| | |
| --- | --- |
| 上游项目 | **Extended Audio**（`omarchy-plugin-audio`）by **Ziryt** |
| 上游地址 | https://github.com/Ziryt/omarchy-plugin-audio |
| 再上游 | Omarchy 内置部件 `omarchy.audio`，by David Heinemeier Hansson |
| 许可证 | MIT（原始版权声明完整保留，见 [LICENSE](LICENSE)） |
| 本分支 | 汉化、4.0 无线环绕、崩溃与缺陷修复，by huang |
| 谁写的代码 | **AI 写的**：汉化、4.0 环绕实现与全部修复由 AI 编码助手（pi）在 huang 的需求与审查下完成；huang 负责定方向、逐项验收、跑完 198 个测试并决定合并 |
| 上游原始 README | 存档于 [`docs/UPSTREAM-README.md`](docs/UPSTREAM-README.md) |
| 插件 id | `huang.audioplus`（与上游 `ziryt.audio` 不同名，可共存） |
| 市场显示名 | Audio Plus 4.0 无线环绕（市场里另有 `rtome85.audio-plus`、`pablohc.audio-plus` 两个同名插件，本插件靠 4.0 环绕与汉化区分） |

本仓库是对上游的**复刻 + 增强**，不是重写：面板的九视图结构、状态文件格式、
Patchbay 拖拽接线等全部来自上游；我们只做下表所列改动。

## 相比上游增加了什么

### 1. 4.0 无线后环绕

多出一个面板标签页，把两个立体声设备拼成一套 4.0：

- **前置** FL/FR → 主输出（有线、HDMI、USB 皆可）
- **后环绕** RL/RR → **蓝牙**设备（可延迟对齐）
- 主输出选 Bluetooth 时，前置自动改用蓝牙设备
- **模式**：`4.0`（前置+后环绕）或 `2.0`（仅前置，后环绕关闭）
- **声道分配可拆**：中置 FC、低音 LFE 可各自分配给独立 sink；未拆时折叠进前置，
  由 WirePlumber 的 channelmixer 下混，蓝牙那侧始终只收 RL/RR
- **前置延迟**：0–2000 毫秒滑杆，补偿蓝牙链路延迟（单位见下方"修复"）
- 启用后生成 `~/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf`
  并重启 PipeWire；关闭时删除配置和备份，回到原始设备
- 状态存在 `surround.json`，重启后保留

### 2. 全面汉化

界面文案（九个视图的标题、按钮、菜单、提示、设备名友好化、流标签等）全部中文。
上游英文原文可对照 `docs/UPSTREAM-README.md`。

### 3. 修复（相对上游 / 早期 AI 改版）

- **`pro-audio` 配置切换时崩溃（SIGSEGV）**：设备缓存会保留已析构节点的裸指针，
  配置切换使 PipeWire 重建节点后，Graph 视图的 `Repeater` 枚举死指针。现在缓存放回
  模型前校验引用是否仍在当前节点表里（`Model.isLiveNode`），并在配置切换期间挂起
  设备刷新。
- **前置延迟被放大 1000 倍**：滑杆与 `surround.json` 用毫秒，但生成参数时把数值直接
  写进 `target.delay.sec`，选 150 毫秒实际得到 150 秒。现已除以 1000（`panel/Commands.js`）。
- **测试与覆盖率**：补齐上游与 AI 新增环绕代码的 12 个零覆盖函数，`make coverage`
  可直接使用；修正汉化后残留的英文断言。当前 `198 passed / 0 failed`。

## 安装

```bash
omarchy plugin add https://github.com/huang1982/omarchy-plugin-audio-plus --enable
```

从本地目录安装（例如本机就是源码）：

```bash
omarchy plugin enable huang.audioplus
```

启用后会替换掉自带的 `omarchy.audio` 部件，位置保持不变。若自带部件不在栏上，
则落在右侧区域。

## 更新 / 卸载

```bash
omarchy plugin update huang.audioplus
omarchy plugin remove huang.audioplus
```

卸载只移除插件，保存的状态仍在 `~/.local/state/omarchy/huang.audioplus/`
（Graph 布局、流过滤、xrun 基线、环绕设置）。要一并清除：

```bash
rm -rf ~/.local/state/omarchy/huang.audioplus
```

## 配置

两项均可选，可在栏部件设置或 `~/.config/omarchy/shell.json` 里改：

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `outputSetDefaultScript` | `""` | 选择默认输出时执行 `<node-id> <sink-name>`；留空用 `omarchy-audio-output-set-default` |
| `inputSetDefaultScript` | `""` | 选择默认输入时执行 `<node-id> <source-name>`；留空用 `omarchy-audio-input-set-default` |

## 功能（沿用上游）

九个视图：

- **播放 / 录音**：每个输出、输入流的音量与静音
- **输出 / 输入**：设备选择，带音量、静音、设为默认
- **配置**：每块声卡的 profile 选择（就是会触发上面那个崩溃的地方，已修）
- **ALSA 混音器**：通过 `amixer` 控制硬件混音
- **PW-TOP**：实时 `pw-top` 表，采样率、quantum、延迟、DSP 负载、xrun 计数
- **Graph**：PipeWire 接线图，端口间拖拽即可连线/断线，节点位置会保存

PW-TOP 与 Graph 可独立成窗口，面板关闭时继续刷新。面板可全键盘操作。

## 依赖

Omarchy 4（Quattro）+ 标准安装自带的 `pipewire`、`libpulse`、`alsa-utils`。
无需 root，不额外装包。

## 权限边界

市场安全基线会给本插件标一条 `service-management`（因为它会重启用户级音频服务），
这里把边界写清楚：

- **不需要 root / sudo / polkit**，全部以当前用户身份运行。
- **唯一会改系统状态的动作**：在「4.0 环绕」页点「应用」或「移除」时，写
  `~/.config/pipewire/pipewire.conf.d/90-omarchy-surround-4.0.conf`
  （写前先备份成 `.bak`），然后执行
  `systemctl --user restart pipewire pipewire-pulse wireplumber`
  —— 用户级服务，不是系统服务，音频会中断约 2 秒。
  除了你点这两个按钮，它不会自己重启任何东西。
- 面板其余部分只读：读取 PipeWire 节点图、`pw-top` 统计、ALSA 硬件混音器；
  音量/静音走 PipeWire 客户端 API。
- **不联网、不下载、不执行远程代码**，没有自更新逻辑。


## Omarchy 4.5 / 4.6 兼容

- 颜色一律用 `import qs.Commons as Commons` 的 `Commons.Color.*`，避免 Qt 6.12 遮蔽裸
  `Color.*`（`qmllint` 干净，45 个 QML 文件零告警）。
- 不访问第一方插件的服务：正在播放的播放器由自己从 `Mpris.players` 里挑
  （`Model.activeMprisPlayer`），不调用被 4.5+ 加固的 `firstPartyServiceFor()`。

## 开发

```bash
make test        # .js 模块的无头 Qt Quick 测试
make coverage    # 有函数没测试就失败
make live-check  # 重启运行中的外壳并走一遍所有视图
```

详见 [`tests/README.md`](tests/README.md)。Quickshell 会缓存编译后的 `.js`，
改完 `.js` 要 `omarchy-restart-shell`，只 reload 不够。

## 致谢

- **Ziryt**：Extended Audio 本体，面板的一切基础功能都是他的。
- **David Heinemeier Hansson / Omarchy**：被复刻的 `omarchy.audio` 原始实现。
- 上游 README、demo 沙箱、截图脚本均原样保留，见 `docs/UPSTREAM-README.md`、`demo/`。

## 许可证

[MIT](LICENSE)。原始版权声明保留；本分支改动同样以 MIT 发布。
