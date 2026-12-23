# MiniCircuitMusic-Skill

迷你世界音乐地图制作 Skill：把 MIDI 与分轨人声做成 **2.0 音乐电路生成器** + **3.0 界面内脚本（歌词 UI / 人声播放 / 总控 / 自动寻路 / 临时飞行加速）**。

## 这个 Skill 能做什么

- 从 MIDI 生成 0.1 秒网格的迷你世界音符块数据（`blocks_<Name>.lua`）。
- 生成 2.0 单文件电路生成器：6 组乐器分侧向摆放、单一 415 开关总线、超长电线自动加延时器续电并补偿同步。
- 生成 3.0 界面内脚本：702/703 进度探测歌词、UI 总控放/拆 415、`Player:PlayMusic` 播放人声、沿主旋律自动寻路、播放时临时飞行/加速。
- 提供排错手册：人声不响、歌词错位、主旋律少音、电线不传电、运镜转圈等历史问题均有结论。

## 仓库结构

```text
.
├── SKILL.md                     # Skill 主说明（AI 入口）
├── README.md                    # 人类使用说明（本文件）
├── references/
│   ├── input-format.md          # 用户必须提供什么、AI 必须反问什么
│   ├── architecture.md          # 数据编码、布局算法、歌词/寻路实现
│   ├── miniworld-api.md         # 2.0/3.0 方块与脚本 API 结论
│   ├── troubleshooting.md       # 症状 → 原因 → 修复
│   └── prompt-template.md       # 标准提示词与交付模板
├── scripts/
│   ├── midi2lua.py              # MIDI 解析与谱面事件
│   ├── midi2blocks.py           # MIDI → 音符块数据
│   └── build.py                 # 数据 + 布局注入模板，产出单文件脚本
└── assets/reference/            # 脱敏参考实现（Lua 模板 + 共享布局）
```

## 安装为 Skill

方式一（推荐）：把本仓库复制到全局 skills 目录，并把文件夹名改为 `miniworld-circuit-music`：

```bash
# Trae CN 用户级
git clone https://github.com/ShiguangMeng/MiniCircuitMusic-Skill.git ~/.trae-cn/skills/miniworld-circuit-music
```

方式二：项目级，放到 `<你的项目>/.trae/skills/miniworld-circuit-music/`。

安装后，对 AI 说「用 miniworld-circuit-music 做一首 XXX 的迷你世界音乐地图」即可触发；也可以直接把 `references/prompt-template.md` 填好发给 AI。

## 用户需要准备什么

| 类别 | 必须提供 | 说明 |
|---|---|---|
| 歌曲 | 歌名、歌手 | 用于歌词 UI 开头显示 |
| 谱面 | MIDI 文件 | 标准 `.mid`，多轨或单轨均可，脚本按通道名/编号分轨 |
| 人声 | 分轨人声 WAV | 只用于校准歌词时间；3.0 播放的是你导入游戏后的人声资源 |
| 歌词 | LRC 或带时间文本 | 英文原文 + 中文翻译，空行也要保留 |
| 2.0 电路定位 | `原点 (x,y,z) 朝向 dir=?` | 2.0 生成器输入 `r` 后聊天框打印，必须完全一致 |
| 3.0 界面 | 界面 ID、英文行元件 ID、中文行元件 ID | 在 3.0 界面编辑器里复制 |
| 3.0 按钮 | 总控按钮元件 ID、人声按钮元件 ID | 两个按钮，分别控制总播放/停止、人声开关 |
| 人声资源 | 3.0 导入人声后的音乐资源 ID | 形如 `s_...` 或数字；类型不确定时脚本会自动尝试多种格式 |
| 播放参数 | 人声音量、是否循环、启动延迟 | 默认音量 100（可调）、不循环、延迟 0.15s |
| 可选功能 | 是否自动寻路、是否临时飞行加速、是否运镜 | 默认寻路开、加速开、运镜关 |

完整格式见 [references/input-format.md](references/input-format.md)。

## 怎么添加进迷你地图

### 1. 生成 2.0 电路

1. 用 `scripts/midi2blocks.py` 生成 `blocks_<Name>.lua`。
2. 按你的歌曲名准备 `miniworld/src/circuit_<Name>.lua`、`ugc2_MusicBlocks_<Name>.tpl.lua`、`ugc3_UI_<Name>.tpl.lua`（可基于 `assets/reference/` 脱敏模板改）。
3. 运行 `python scripts/build.py <Name>`，得到：
   - `miniworld/ugc2_MusicBlocks_<Name>.lua`
   - `miniworld/ugc3_UI_<Name>.lua`
4. 把 2.0 脚本整份粘贴到 2.0 脚本编辑器，转运行模式，对着地面瞄准。
5. 聊天框输入 `g` 开始分段铺电路；铺完后输入 `r`，记下 `原点 (x,y,z) 朝向 dir=?`。
6. 需要启动电路时输入 `y`，会在开关位放 415。

### 2. 配置 3.0 界面内脚本

1. 在 3.0 地图里建好歌词界面：两个文本元件（英文、中文）和两个按钮（总控、人声）。
2. 把 `ugc3_UI_<Name>.lua` 整份粘贴到该界面的「界面内脚本」。
3. 修改脚本顶部 `CFG`：
   - `UI_ID / UI_EN / UI_ZH / BTN_PLAY / BTN_VOCAL`
   - `originX / originY / originZ / circuitDir`（填 2.0 的 `r` 输出）
   - `VOCAL_MUSIC_ID`（3.0 导入的人声资源 ID）
   - `VOCAL_VOLUME`、`VOCAL_START_DELAY_SEC`、`debug`
4. 打开界面点总控：同帧放 415 启动电路 + 播放人声 + 开始自动寻路；再点一次停止并拆 415。
5. 人声按钮只控制人声开关；每次重新点总控会自动恢复人声开启。

### 3. 实机验证顺序

1. 先确认 415 开关位是否等于 `origin + 布局推算坐标`（2.0 的 `r` 与 3.0 的 `origin/dir` 必须一致）。
2. 看聊天框 `[CallYourName UI]` 日志：按钮是否命中、415 是否放置成功、人声播放成功/失败原因。
3. 检查歌词是否随电路推进；人声偏快调大 `VOCAL_START_DELAY_SEC`，偏慢调小。
4. 检查玩家是否沿主旋律正上方飞行；若聊天框提示自动寻路未生效，说明 UI 内脚本环境限制 `Actor:SetPosition`，需要把寻路移到 3.0 世界脚本。
5. 不要开启运镜；`cameraOn=false` 是默认且推荐状态。

## 常见问题

见 [references/troubleshooting.md](references/troubleshooting.md)。高频结论：

- **人声不响**：先看聊天框是否 `人声播放失败`；检查 `VOCAL_MUSIC_ID` 是否为 3.0 音乐资源 ID；脚本会尝试原始字符串、去前缀数字字符串、数字三种格式。
- **人声比音乐快**：调大 `VOCAL_START_DELAY_SEC`（如 0.20）。
- **歌词不对**：歌词时间必须按你实际导入的人声 WAV 校准；探测点只取主旋律首行与贝斯尾段，瞬时读不到不会立刻停播。
- **主旋律高潮少音/不和谐**：不要用 695 data7 倍高音；超过行 47 的音整八度下折，同 tick 撞音再降八度。
- **电线不传电**：蓝色星能线单段不超过 10 格，超长加延时器；总线过长要续电并在组链扣 tick 补偿。
- **镜头转圈/飞出地图**：已关闭运镜；不要用 `RotateCamera` 逐帧调用（它是相对旋转），摄像机位置变换是世界坐标。

## 许可与声明

- 参考实现来自《Call your name》地图制作经验，已脱敏移除歌曲数据、歌词、地图坐标与个人资源 ID。
- 仓库不包含任何音频、MIDI、完整歌词或游戏地图存档。
- 迷你世界 API 可能随版本变化，所有接口行为以你当前编辑器版本为准；未核实项已在文档中标【待确认】。
