# MiniCircuitMusic-Skill

迷你世界音乐地图制作 Skill：把 MIDI 与分轨人声做成 **2.0 音乐电路生成器** + **3.0 组件脚本（歌词 UI / 人声播放 / 总控 / 自动寻路 / 走路跟随）**。

当前版本 **v1.1.1（China-X 复盘版）**：并入 3.0 官方 API 1.54 资料规则，以及 China-X 实战经验（钢琴按音域拆三组、抬高侧组+玻璃走道、有地板走路寻路、启动分阶段与朝向自动识别、按钮专属绑定、分段就近铺装）。完整增量见 [CHANGELOG.md](CHANGELOG.md) 与 [references/lessons-china-x.md](references/lessons-china-x.md)。本项目采用 [MIT 许可证](LICENSE)。

## 能力

- MIDI → 0.1 秒网格音符块数据（`blocks_<Name>.lua`）；支持多分轨 MIDI、中文轨名、单条钢琴轨按音域拆贝斯/和弦/主旋律。
- 2.0 单文件电路生成器：6 组乐器分侧向摆放、单一 415 开关总线、超长电线自动加延时器续电并补偿同步；可选抬高非主旋律组 `dy=4` + 仅主旋律走道铺透明玻璃；附属门楼/亭子/山花分段就近生成；`y` 前先传送到开关位。
- 3.0 组件脚本：702/703 进度探测歌词、UI 总控放/拆 415、`Player:PlayMusic` 播放人声、沿主旋律走道**走路**自动寻路（无地板可选飞行）、播放时动态调速；启动时传送起点等区块加载、自动识别真实原点/朝向、按钮专属绑定 + 通用兜底 + 去重；运镜默认关闭。
- 官方 API 查表与合规清单：只使用 `assets/official_api_1.54/` 中真实存在的接口与枚举。

## 仓库结构

```text
.
├── CHANGELOG.md                     # 版本变更记录
├── LICENSE                          # MIT 许可证
├── SKILL.md                         # Skill 主说明（AI 入口）
├── README.md                        # 人类使用说明
├── references/
│   ├── input-format.md              # 用户必须提供什么、AI 必须反问什么
│   ├── official-api-1.54.md         # 官方 API 1.54 使用规则、组件结构、按钮绑定
│   ├── miniworld-api.md             # 已核实接口、方块 ID、权限结论
│   ├── architecture.md              # 数据编码、布局算法、走路寻路/按钮/启动实现
│   ├── troubleshooting.md           # 症状 → 原因 → 修复
│   ├── lessons-china-x.md           # China-X 实战复盘与验证清单
│   └── prompt-template.md           # 标准提示词与交付模板
├── scripts/
│   ├── midi2lua.py                  # MIDI 解析、中文轨名、音域拆分、鼓映射
│   ├── midi2blocks.py               # 多 MIDI → 音符块数据（0.1s 网格）
│   └── build.py                     # 数据 + 布局注入模板，产出单文件脚本
└── assets/
    ├── official_api_1.54/           # 3.0 接口总表 / 函数库 / 权限库
    └── reference/                   # 共享布局实现 + 1.54 组件骨架（旧模板已移除）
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
| 可选功能 | 自动寻路（走路/飞行）、是否播放时调速、运镜 | 默认寻路开（有地板时走路跟随）、播放调速开、运镜关 |

完整格式见 [references/input-format.md](references/input-format.md)。

## 怎么添加进迷你地图

### 1. 生成 2.0 电路

1. `python scripts/midi2blocks.py <song.mid> <Name>` 生成 `blocks_<Name>.lua`。
2. 准备 `miniworld/src/circuit_<Name>.lua`、`ugc2_MusicBlocks_<Name>.tpl.lua`、`ugc3_UI_<Name>.tpl.lua`（参考 `assets/reference/circuit_shared.lua` 与 `ugc3_component_skeleton.lua`，按 1.54 组件规则编写）。
3. 运行 `python scripts/build.py <Name>`，得到：
   - `miniworld/ugc2_MusicBlocks_<Name>.lua`
   - `miniworld/ugc3_UI_<Name>.lua`
4. 把 2.0 脚本整份粘贴到 2.0 脚本编辑器，转运行模式，对地面瞄准。
5. 聊天框输入 `g` 分段铺电路；铺完输入 `r` 记下 `原点 (x,y,z) 朝向 dir=?`；需要启动时输入 `y` 放 415。

### 2. 配置 3.0 组件脚本

1. 3.0 地图建好歌词界面：英文文本、中文文本、总控按钮、人声按钮。
2. 把 `ugc3_UI_<Name>.lua` 粘贴到该界面的「界面内脚本」；新脚本必须包含 `Script.propertys` 与 `Script.openFnArgs`，接口只能来自 `assets/official_api_1.54/`。
3. 在组件配置面板填写：
   - `UI_ID / UI_EN / UI_ZH / BTN_PLAY / BTN_VOCAL`（无歌词/人声时可省略歌词相关）
   - `originX / originY / originZ / circuitDir`（2.0 的 `r` 输出；旧组件可能残留旧值，务必核对）
   - `VOCAL_MUSIC_ID`、`VOCAL_VOLUME`、`VOCAL_START_DELAY_SEC`
   - 自动寻路、播放时调速、运镜开关；`flyHeight` 显示为行走高度（地板表面），默认 4
4. 打开界面点总控：传送到起点（约 0.2s 等区块加载与自动识别朝向）→ 放 415 启动电路 + 播放人声 + 开始走路跟随；再点一次停止并拆 415。
5. 人声按钮只控制人声；每次重新点总控会强制恢复人声开启。

### 3. 实机验证顺序

1. 核对 415 开关位是否等于 `origin + 布局推算坐标`（聊天框会打印实际放置坐标）。
2. 看调试输出：按钮命中（专属绑定/实际 uielement）、自动识别的原点与朝向、415 放置坐标与朝向。
3. 检查歌词是否随电路推进；人声偏快调大 `VOCAL_START_DELAY_SEC`，偏慢调小（当前 0.05，可到 0）。
4. 检查玩家是否沿主旋律走道走路跟随；若提示自动寻路未生效，UI 内脚本可能限制 `Actor:SetPosition`，需迁到 3.0 世界脚本。
5. 检查起点门楼、终点亭、终点门楼、山花是否生成完整；若缺，确认用的是 `g` 而不是 `g0`。
6. 运镜保持 `cameraOn=false`。

## 官方 API 1.54 使用规则

- 资料位于 `assets/official_api_1.54/`：`迷你世界3.0_api_1.54.txt`、`接口库（所有可使用的函数）.lua`、`接口库（接口权限情况）.lua`。
- 只使用真实存在的接口与枚举；用前核对参数/返回值/权限。
- 优先 ✅/🟢；🟡 权限不足不用于常规开发；🔴 内部 API 不用。
- 3.0 脚本必须按组件结构：`local Script = {}` + `Script.propertys` + `Script.openFnArgs` + 生命周期回调；组件表除这两个字段外只能放函数；初始化放 `OnStart`。
- 详见 [references/official-api-1.54.md](references/official-api-1.54.md)。

### 关于参考文件

`assets/reference/` 仅保留 `circuit_shared.lua`（2.0/3.0 共享布局参考实现）和 `ugc3_component_skeleton.lua`（符合 1.54 规则的组件骨架：`propertys + openFnArgs` + 按钮专属绑定/走路寻路注释）。旧版非 1.54 结构的 `ugc2_MusicBlocks.tpl.lua`、`ugc3_UI.tpl.lua` 已移除，避免误粘贴不合规模板；生成或修改脚本时按 `references/official-api-1.54.md` 与 `references/lessons-china-x.md` 编写。

## 常见问题

见 [references/troubleshooting.md](references/troubleshooting.md) 与 [references/lessons-china-x.md](references/lessons-china-x.md)。高频结论：

- **只生成了电路那段走廊，门楼/亭子没生成**：远处区块未加载，远端结构被放在第 1 段写入失败。改为按分段就近铺（起点第 1/2 段、终点倒数 3 段），并用 `g`（不要用 `g0`）。
- **点击按钮提示“点击了未绑定元件”**：用 `AddTriggerEvent(UIButtonClick, fn, elementId)` 专属绑定 + 通用匹配兜底 + `trimStr`；日志会同时打印实际 `event.uielement` 与属性里填的 ID；改完属性需重载组件/重进地图。
- **看不到 415/不播放**：人不在起点时写远处 415 会失败，且旧组件可能残留旧朝向/旧原点。3.0 启动需先传送到起点、等待区块加载、采样 PROBES 自动识别原点与朝向后再放 415，并打印 415 坐标；2.0 的 `y` 也要先传送。
- **有地板还要走路**：自动寻路用 `MoveType.Walking` + `WalkSpeed/RunSpeed`，只在开始/识别时设置一次；停止恢复默认速度并保持走路，不再保留飞行属性。
- **人声不响**：`musicId` 按官方类型传 string，脚本会依次尝试原始值、数字字符串、数字；检查资源 ID 是否为 3.0 人声音乐资源。
- **人声偏慢/偏快**：调 `VOCAL_START_DELAY_SEC`（当前 0.05；偏慢改 0，偏快调大）。
- **歌词不对**：歌词时间必须按实际导入的人声 WAV 校准；探测点瞬时读不到不会立刻停播。
- **主旋律高潮少音/不和谐**：不要用 695 data7；超过行 47 的音整八度下折，同 tick 撞音再降八度；单条钢琴轨按音域拆三组并核对 `folded`。
- **电线不传电**：蓝色星能线单段 ≤10 格，超长加延时器；总线续电要在组链扣 tick 补偿。
- **镜头转圈/飞出地图**：运镜已关闭；`RotateCamera` 是相对旋转，`SetCameraPosTransformTo` 位置是世界坐标。
- **组件编译报错“定义的表中不能有非函数字段”**：组件表只保留 `propertys`、`openFnArgs` 和函数；初始化移到 `OnStart`。

## 声明

- 参考实现来自《Call your name》《China X》两张地图的制作经验，已脱敏移除歌曲数据、歌词、地图坐标与个人资源 ID。
- 仓库不包含音频、MIDI、完整歌词或游戏地图存档。
- 官方 API 资料来自用户提供的《迷你世界API大全 v1.2.7》，仅供开发查阅；接口行为以你当前编辑器版本为准，未核实项标【待确认】。
- 上传到第三方技能市场（如 Agensi）前，请先确认平台规则与官方 API 资料再分发权限；详见 `references/lessons-china-x.md` 的交付注意事项。
- 本仓库代码与文档采用 MIT License，详见 [LICENSE](LICENSE)。
