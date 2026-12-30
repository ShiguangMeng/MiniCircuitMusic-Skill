# 架构与实现细节

## 1. 谱面数据

### 1.1 通道语义

`midi2lua.py` / `midi2blocks.py` 按通道约定：

| ch | 含义 | 说明 |
|---|---|---|
| 1 | 底鼓 | 鼓方块 693 |
| 2 | 军鼓 | 鼓方块 693 |
| 3 | 镲 | 鼓方块 693 |
| 4 | 贝斯 | 694 电子音色 |
| 5 | 和弦 | 695 综合音色 |
| 6 | 人声/主旋律 | 695 综合音色，布局 side=0 贴近玩家 |
| 7 | 吉他 | 695 综合音色 |
| 8 | 其它 | 695 综合音色 |

### 1.2 Blocks 编码

`blocks_<Name>.lua`：

```lua
Blocks.TOTAL_MS = 256899   -- 原曲总时长（ms）
Blocks.COLS = 2569         -- 总列数 = round(TOTAL_MS / 100)
Blocks.EVENT_COUNT = 4531  -- 事件数
Blocks.ROWS = 60           -- 音高行数
Blocks.GRID = 2
Blocks.CELL_MS = 100       -- 每列 100ms
Blocks.DATA = [[...]]      -- 6 字符/事件
```

事件 6 字符：`dt(3位base36) + row(2位base36) + ch(1)`。

- `dt` 单位是 0.1 秒（1 列）；累计列号 `col`，实际时间约 `col * 100ms`，对应电路 tick = `col + 1`。
- 鼓事件 `row` 恒为 `00`，只用 ch 区分底鼓/军鼓/镲。
- 音高行：`row = sem + 12`，sem 为相对基准 MIDI 的半音，范围 -12..47（共 60 行）。
- 主旋律高潮超过 47 的音在 `circuit_shared.lua` 的 `MPITCH` 里整八度下折，同 tick 撞音再降八度；禁止使用 695 data7 倍高音。

### 1.3 时间严格性

- 全曲以 0.1 秒为最小网格；所有延时器档位是 0.1 秒整数倍（tier 0..3 = 0.1/0.2/0.3/0.4s = 1..4 tick）。
- 生成器链内累计 tick 必须等于列号；总线续电时在对应组链内扣减同样 tick，保证音符落点不变。
- 结尾变速由 MIDI 解析 `t2s` 处理，不靠改延时器档位模拟。

## 2. 方块规则

| 方块 | ID | data | 放置 |
|---|---|---|---|
| 透明玻璃 | 632 | 0 | 玻璃走道/平台；只铺主旋律走道带 |
| 水墨扩展方块 | 160003/160004/160005/160006/160007/160008/160010 | 0 | 黑墨/灰墨/墨灰砖/墨白砖/宣纸/瓦片/青瓦（均从方块定义 CSV 核实） |
| 香薰宫灯 | 687 | 0 | 光源 15，檐下/中轴吊灯 |
| 荧光晶块 | 550 | 0 | 光源 15，走道边缘/分支两侧地灯 |
| 低音调 | 690 | 0..11 | 音调层 `oy + dy` |
| 中音调 | 691 | 0..11 | 同上 |
| 高音调 | 692 | 0..11 | 同上 |
| 鼓 | 693 | 0..7 | 音调正上方 `oy + dy + 1` |
| 电子乐器 | 694 | 0..7 | 音调正上方 |
| 综合乐器 | 695 | 0..7 | 音调正上方 |
| 延时器 | 702 | tier*4 + 朝向索引 | 链层 |
| 星能线（蓝） | 706 | 0 | 链层，单段 ≤10 格 |
| 星能线（红） | 1009 | 0 | 与蓝线互不串电，相邻列交替 |
| 开关星能块 | 415 | 0 | 开关位，唯一总电源 |

- 702 data：tier 0..3；朝向索引 0 东 1 西 2 北 3 南，脚本 `DIR_IDX = { [0]=1, [1]=0, [2]=3, [3]=2 }`。
- 702 未通电；703 已通电（用于 3.0 歌词/进度探测）。
- 倍低音/倍高音规则保留在数据转换中，但主旋律超上限音一律下折到标准音域。

## 3. 2.0 电路布局

### 3.1 六组乐器

默认 `GROUPS`：

| 组 | 通道 | side | dir | 说明 |
|---|---|---|---|---|
| melody | 6 | 0 | 1 | 主旋律，玩家路径正上方/旁边 |
| drums | 1/2/3 | 12 | 1 | 鼓 |
| bass | 4 | -12 | -1 | 贝斯 |
| chord | 5 | 22 | 1 | 和弦 |
| guitar | 7 | -22 | -1 | 吉他 |
| other | 8 | 32 | 1 | 其它 |

距离越远游戏内音量越小；主旋律 side=0 最靠近玩家。

**China-X 变体（推荐用于有地板/走廊的场景）**：鼓/贝斯/和弦整组 `dy=4` 放在地板表面，主旋律移到走廊内 `side 4..6`、`dy=4`；只有主旋律走道带 `side -5..+5` 铺透明玻璃 632，其余为不透明地板；总线竖井穿地板的 3 格保留电线、跳过地板。2.0 与 3.0 必须共用同一份 `circuit` 的 `dy/side`。

### 3.1.1 单轨钢琴按音域拆分

只有一条钢琴轨时在 `midi2lua.py` 用 `note_channel()` 拆分：≤58 → ch4 贝斯（side -12/-17）、59..72 → ch5 和弦（side 22）、>72 → ch6 主旋律（side 0/4..6）；鼓映射含 41/63/64 → 军鼓组。拆完核对各通道事件数与 `folded` 数量。

### 3.2 时间轴压缩与分支

- 所有行共享 tick → Z 映射，DP 约束相邻列间隔 `need = max(2, ceil(g/4)+1)`。
- 行内空档 >10 tick 断开，减少无用电线。
- 子行通过 `insertBranch(pr, cr, b, zf, f)` 在父行特殊格插 wire 分叉；父行 wire 与子行首 wire 侧向相邻。
- 行号 rid 唯一，`ROW_NB[rid]` 仅同组相邻行；`LAYOUT_WARN` 检查组间侧向/高度安全距离（dy 差 <3 且列距 ≤1 警告）。

### 3.3 电源总线与 415

- `START_COORD` 取各组 `Z[f0] - m0 - 1` 最小值；`BUS_Z = START_COORD - 1`，`SWITCH_Z = START_COORD - 2`。
- 开关位：`side = 0, dy = 0`；世界坐标 = `origin + (SWITCH_Z 沿时间轴) + side 轴偏移`。
- 总线沿 side 轴在 `z=BUS_Z` 铺 wire；距 0 的侧向距离 `d >= 6 且 (d-6)%10==0` 处放 0.1s 延时器续电。
- `busDelayCount(side)`：`d<6 ? 0 : floor((d-6)/10)+1`；每组第 0 行起始 tick 要扣掉该组续电延时器 tick，保持全曲同步。
- 每组链首接总线，唯一电源是 415；输入 `y` 在开关位生成 415。

### 3.4 链内延时器

- `MAX_WIRE=4`，`k=max(ceil(delta/4), ceil(m/5), used)`；非强制格均匀补延时器，降低单根电线长度与 tier。
- 强制格包括邻行 note/wire/SWIRE、note 邻格、每段首格（`prevKind=='note' or i==2`）。
- 每个 PLACE delay 项含 `tick`（输出后）和 `tick0 = tick - ticks`（输入通电瞬间）、`tier = ticks - 1`。

### 3.5 探测点 PROBES

- 只取主旋律第 0 行（side 0, dy 0）的延时器；超过主旋律末尾 tick 用贝斯第 0 行（side -12, dy 0）补尾。
- `probe.tick = (e.tick0 or e.tick) + (ticks - 1) * 0.5`；优先用 `tick0` 作为输入通电时刻。
- 探测点同时用于歌词推进和自动寻路轨迹。

## 4. 2.0 生成器

- 单文件粘贴，运行模式对地面瞄准；命令：
  - `g` 开始分段生成；`g0` 重新开始；`gN` 跳到第 N 段。
  - `r` 打印原点/朝向；`y` 放 415；`c` 清空；`f` 飞行；`t` 测速；`d` 调试；`h` 帮助。
- 每段 `SEG=8` 列，先传送到该段上空保证区块加载，铺完抽样回读；失败段记录并重试 `RETRY` 轮。
- `AUTO_SEC=2` 自动推进间隔，电脑卡可调大。
- **附属建筑分段就近铺**：起点山花第 1 段、起点门楼第 2 段、终点山花倒数第 3 段、终点亭倒数第 2 段、终点门楼最后 1 段；`segFocusZ(s)` 把开头 2 段与末尾 3 段的传送点移到对应结构旁；每段只加几百块。所有远端结构禁止塞第 1 段（远处未加载会静默失败）。
- `y` 放 415 前先 `Actor:setPosition` 传送到开关位旁（`SWITCH_Z+2`），再写 415 并打印坐标。
- 清空 `c` 与铺设使用同一套分段回调和同一份 CFG 开关；改几何参数后需整片重清/重建。

## 5. 3.0 界面内脚本

### 5.1 歌词

- `LYRIC` 表每项 `{ms, en, zh}`，空字符串表示清空两行。
- 播放前 `idx<=0` 显示 `SONG_TITLE` / `SONG_ARTIST`。
- 轮询探测点（0.05s），当前探测点读到 703 就推进；连续 20 次（约 1 秒）读不到 703 才归零并停播，避免区块瞬时未加载误判。
- 歌词时间必须按实际导入的人声 WAV 校准；LRC 原始时间常有早有晚，空行应在上句唱完时切换。

### 5.2 总控与 415

- 点击总控：`Block:SetBlockAll(switchX, switchY, switchZ, 415, 0)` 放 415；失败尝试 `Block:ReplaceBlock` / 其他签名；停止时 `DestroyBlock` / 放空气。
- 每次开始播放：`vocalOn=true`、清停止保护计数、重置探测、启动人声（延迟 `VOCAL_START_DELAY_SEC`）。
- 停止：拆 415、`StopMusic`、恢复速度/飞行状态、歌词回到歌名/歌手。

### 5.3 人声

- `Player:PlayMusic(pid, musicId:string, volume, pitch, isLoop)`；`StopMusic(pid, musicId)`；`PauseMusic(pid, musicId, pause)`。官方 1.54 资料确认 `musicId` 类型为 string。
- ID 候选顺序：原始值 → 去前缀数字字符串 → `tonumber(digits)`；记录实际成功 ID，停止用同一个。
- 启动延迟默认 0.05s：人声偏慢改 0，偏快调大。
- 音量按用户要求可高于 100（如 250），但需提示部分版本可能钳制到 100 或破音。
- 人声与电路同时启动会有几十~几百毫秒差，`VOCAL_START_DELAY_SEC` 用来对齐。

### 5.4 自动寻路（有地板走路 / 无地板飞行）

- 由 `PROBES` 推算路径点：有地板/走道时路径在玻璃走道中线 `side=0`、高度 `originY+4`（地板表面）；主旋律移到走廊内时，玩家走道中线不变。
- 有地板时用走路：`Player:ChangPlayerMoveType(pid, MoveType.Walking)`，只在开始/识别时设置一次；速度 `Actor:SetAttr(pid, RoleAttr.WalkSpeed/RunSpeed, speed)`，按路段动态计算（约 7~8 格/秒，限制 6..30）；停止恢复 `defaultSpeed` 并保持走路，不再保留 `keepFlying`。
- 无地板时才用飞行：`MoveType.Flying` + `FlySpeed`。
- 每 0.05s `Actor:SetPosition(pid, px, py, pz)`；连续 1 秒位移无变化输出“自动寻路未生效”。
- 探测点读不到 703 时不会 `active`，玩家不会被带走；所以启动必须先确保玩家在起点附近区块已加载。

### 5.4.1 启动流程与按钮绑定（China-X 实机修复）

- **属性旧值**：脚本 `propertys.default` 不会覆盖编辑器已保存值；启动日志打印实际生效配置。
- **启动分阶段**：点击开始 → 传送到起点 → `pendingStartPolls=2`（约 0.1s）等待区块加载 → 自动识别原点/朝向 → 必要时传送到修正后的起点 → `pendingPowerPolls=2` → 放 415 并打印 `415 已放在 (x,y,z)，朝向 dir=N`。
- **自动识别**：采样 `PROBES` 延时器，候选原点（当前属性 + 默认 `(0,10,0)`）× 4 个方向，读 `Block:GetBlockID` 命中 702/703 最多且 ≥2 的即真实布局；修正后 `PATH=nil` 重算并日志提示用户同步属性。
- **按钮绑定**：`AddTriggerEvent(UIButtonClick, fn)` 通用 + `AddTriggerEvent(UIButtonClick, boundFn, CFG.btnPlay)` 第三参 elementid 专属；`trimStr` 比较/去空格；属性空回退默认 ID；`clickHandled` 防同一次点击被两个回调切换两次；未匹配打印 `点击了未绑定元件：[实际ID]，属性里填的ID=[配置ID]`。

### 5.5 摄像机

默认 `cameraOn=false`，不调用任何摄像机接口。历史实现问题：

- `Player:RotateCamera` 是相对旋转，逐帧调用会持续叠加导致转圈。
- `Player:SetCameraPosTransformTo` 传世界坐标，传小偏移会把镜头送到世界原点附近。
- 如需运镜，必须使用 `SetCameraRotTransformTo` 绝对角度并允许一键关闭。

### 5.6 官方 API 1.54 组件结构

3.0 脚本以 `assets/official_api_1.54/迷你世界3.0_api_1.54.txt` 为准：

- `local Script = {}`；`Script.propertys` 声明配置面板属性；`Script.openFnArgs` 声明开放给触发器/其他组件的函数指令。
- 组件表除 `propertys`/`openFnArgs` 外只能放函数；所有数据初始化在 `OnStart` 中完成；函数与变量用 `local`。
- 常规开发优先 ✅/🟢 接口；🟡 权限不足不用；🔴 内部 API（如权限表中标注特殊脚本文件的 `SetBlockAll`）不用，改用 🟢 的 `CreateBlock/ReplaceBlock/DestroyBlock`。
- 旧版非组件结构的参考模板已移除；新脚本必须直接按 1.54 组件结构生成（参考 `assets/reference/ugc3_component_skeleton.lua`）。

## 6. 构建

`scripts/build.py <Name>`：

- 读 `miniworld/src/blocks_<Name>.lua` 与 `miniworld/src/circuit_<Name>.lua`。
- 注入 `--@@BLOCKS@@`、`--@@CIRCUIT@@` 到 `ugc2_MusicBlocks_<Name>.tpl.lua` 与 `ugc3_UI_<Name>.tpl.lua`。
- 校验 `Blocks.DATA` 长度是 6 的倍数且事件数与头部一致；检查无残留占位符。
- 输出 `miniworld/ugc2_MusicBlocks_<Name>.lua`、`miniworld/ugc3_UI_<Name>.lua`。
