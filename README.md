# MiniCircuitMusic-Skill

迷你世界音乐地图制作 Skill：把 MIDI 与分轨人声做成 **2.0 音乐电路生成器** + **3.0 组件脚本（歌词 UI / 人声播放 / 总控 / 自动寻路 / 临时飞行加速）**。

本版已并入 **迷你世界 3.0 官方 API 1.54 资料（v1.2.7）** 的使用规则：所有 3.0 接口必须查资料核实、避开 🟡/🔴 权限接口、采用 `propertys + openFnArgs` 组件结构。

## 能力

- MIDI → 0.1 秒网格音符块数据（`blocks_<Name>.lua`）。
- 2.0 单文件电路生成器：6 组乐器分侧向摆放、单一 415 开关总线、超长电线自动加延时器续电并补偿同步。
- 3.0 组件脚本：702/703 进度探测歌词、UI 总控放/拆 415、`Player:PlayMusic` 播放人声、沿主旋律自动寻路、播放时临时飞行/加速；运镜默认关闭。
- 官方 API 查表与合规清单：只使用 `assets/official_api_1.54/` 中真实存在的接口与枚举。

## 仓库结构

```text
.
├── SKILL.md                         # Skill 主说明（AI 入口）
├── README.md                        # 人类使用说明
├── references/
│   ├── input-format.md              # 用户必须提供什么、AI 必须反问什么
│   ├── official-api-1.54.md         # 官方 API 1.54 使用规则、组件结构
│   ├── miniworld-api.md             # 已核实接口、方块 ID、权限结论
│   ├── architecture.md              # 数据编码、布局算法、歌词/寻路实现
│   ├── troubleshooting.md           # 症状 → 原因 → 修复
│   └── prompt-template.md           # 标准提示词与交付模板
├── scripts/
│   ├── midi2lua.py                  # MIDI 解析与谱面事件
│   ├── midi2blocks.py               # MIDI → 音符块数据
│   └── build.py                     # 数据 + 布局注入模板，产出单文件脚本
└── assets/
    ├── official_api_1.54/           # 3.0 接口总表 / 函数库 / 权限库
    └── reference/                   # 脱敏 Lua 参考模板 + 共享布局
```

## 安装为 Skill

克隆到全局 skills 目录，并把目标文件夹命名为 `miniworld-circuit-music`：

```bash
git clone https://github.com/ShiguangMeng/MiniCircuitMusic-Skill.git ~/.trae-cn/skills/miniworld-circuit-music
```

或放到项目级 `<你的项目>/.trae/skills/miniworld-circuit-music/`。

## 用户需要准备什么

| 类别 | 必须提供 | 说明 |
|---|---|---|
| 歌曲 | 歌名、歌手 | 用于歌词 UI 开头显示 |
| 谱面 | MIDI 文件 | 标准 `.mid`；脚本按通道语义分轨 |
| 人声 | 分轨人声 WAV | 用于校准歌词时间；3.0 播放导入游戏后的人声资源 |
| 歌词 | LRC 或带时间文本 | 英文原文 + 中文翻译，保留空行 |
| 2.0 电路定位 | `原点 (x,y,z) 朝向 dir=?` | 2.0 生成器输入 `r` 后聊天框打印，必须完全一致 |
| 3.0 界面 | 界面 ID、英文行元件 ID、中文行元件 ID | 在 3.0 界面编辑器复制 |
| 3.0 按钮 | 总控按钮 ID、人声按钮 ID | 两个按钮分别控制总播放/停止、人声开关 |
| 人声资源 | 3.0 导入人声后的音乐资源 ID | 官方类型为 string，形如 `s_...`；脚本兼容数字兜底 |
| 播放参数 | 人声音量、循环、启动延迟 | 默认音量 100（可按需调）、不循环、延迟 0.05s |
| 可选功能 | 自动寻路、临时飞行加速、运镜 | 默认寻路开、加速开、运镜关 |

完整格式见 [references/input-format.md](references/input-format.md)。

## 怎么添加进迷你地图

### 1. 生成 2.0 电路

1. `python scripts/midi2blocks.py <song.mid> <Name>` 生成 `blocks_<Name>.lua`。
2. 准备 `miniworld/src/circuit_<Name>.lua`、`ugc2_MusicBlocks_<Name>.tpl.lua`、`ugc3_UI_<Name>.tpl.lua`（可基于 `assets/reference/` 模板改）。
3. 运行 `python scripts/build.py <Name>`，得到：
   - `miniworld/ugc2_MusicBlocks_<Name>.lua`
   - `miniworld/ugc3_UI_<Name>.lua`
4. 把 2.0 脚本整份粘贴到 2.0 脚本编辑器，转运行模式，对地面瞄准。
5. 聊天框输入 `g` 分段铺电路；铺完输入 `r` 记下 `原点 (x,y,z) 朝向 dir=?`；需要启动时输入 `y` 放 415。

### 2. 配置 3.0 组件脚本

1. 3.0 地图建好歌词界面：英文文本、中文文本、总控按钮、人声按钮。
2. 把 `ugc3_UI_<Name>.lua` 粘贴到该界面的「界面内脚本」；新脚本必须包含 `Script.propertys` 与 `Script.openFnArgs`，接口只能来自 `assets/official_api_1.54/`。
3. 在组件配置面板填写：
   - `UI_ID / UI_EN / UI_ZH / BTN_PLAY / BTN_VOCAL`
   - `originX / originY / originZ / circuitDir`（2.0 的 `r` 输出）
   - `VOCAL_MUSIC_ID`、`VOCAL_VOLUME`、`VOCAL_START_DELAY_SEC`
   - 自动寻路、临时飞行加速、运镜开关
4. 打开界面点总控：放 415 启动电路 + 播放人声 + 自动寻路；再点一次停止并拆 415。
5. 人声按钮只控制人声；每次重新点总控会强制恢复人声开启。

### 3. 实机验证顺序

1. 核对 415 开关位是否等于 `origin + 布局推算坐标`。
2. 看调试输出：按钮命中、415 放置成功/失败、人声播放成功/失败原因。
3. 检查歌词是否随电路推进；人声偏快调大 `VOCAL_START_DELAY_SEC`，偏慢调小（当前 0.05，可到 0）。
4. 检查玩家是否沿主旋律正上方飞行；若提示自动寻路未生效，UI 内脚本可能限制 `Actor:SetPosition`，需迁到 3.0 世界脚本。
5. 运镜保持 `cameraOn=false`。

## 官方 API 1.54 使用规则

- 资料位于 `assets/official_api_1.54/`：`迷你世界3.0_api_1.54.txt`、`接口库（所有可使用的函数）.lua`、`接口库（接口权限情况）.lua`。
- 只使用真实存在的接口与枚举；用前核对参数/返回值/权限。
- 优先 ✅/🟢；🟡 权限不足不用于常规开发；🔴 内部 API 不用。
- 3.0 脚本必须按组件结构：`local Script = {}` + `Script.propertys` + `Script.openFnArgs` + 生命周期回调；组件表除这两个字段外只能放函数；初始化放 `OnStart`。
- 详见 [references/official-api-1.54.md](references/official-api-1.54.md)。

### 关于参考模板

`assets/reference/` 是 1.54 资料到手前的可运行参考实现，逻辑完整但尚未重构为 `propertys + openFnArgs` 组件结构，且使用了带内部权限标注的 `Block:SetBlockAll`。新生成或修改脚本时必须先按 `references/official-api-1.54.md` 做组件结构迁移与权限替换；`assets/reference/ugc3_component_skeleton.lua` 提供符合 1.54 规则的组件骨架（propertys + openFnArgs）。

## 常见问题

见 [references/troubleshooting.md](references/troubleshooting.md)。高频结论：

- **人声不响**：`musicId` 按官方类型传 string，脚本会依次尝试原始值、数字字符串、数字；检查资源 ID 是否为 3.0 人声音乐资源。
- **人声偏慢/偏快**：调 `VOCAL_START_DELAY_SEC`（当前 0.05；偏慢改 0，偏快调大）。
- **歌词不对**：歌词时间必须按实际导入的人声 WAV 校准；探测点瞬时读不到不会立刻停播。
- **主旋律高潮少音/不和谐**：不要用 695 data7；超过行 47 的音整八度下折，同 tick 撞音再降八度。
- **电线不传电**：蓝色星能线单段 ≤10 格，超长加延时器；总线续电要在组链扣 tick 补偿。
- **镜头转圈/飞出地图**：运镜已关闭；`RotateCamera` 是相对旋转，`SetCameraPosTransformTo` 位置是世界坐标。
- **组件编译报错“定义的表中不能有非函数字段”**：组件表只保留 `propertys`、`openFnArgs` 和函数；初始化移到 `OnStart`。

## 声明

- 参考实现来自《Call your name》地图制作经验，已脱敏移除歌曲数据、歌词、地图坐标与个人资源 ID。
- 仓库不包含音频、MIDI、完整歌词或游戏地图存档。
- 官方 API 资料来自用户提供的《迷你世界API大全 v1.2.7》，仅供开发查阅；接口行为以你当前编辑器版本为准，未核实项标【待确认】。
