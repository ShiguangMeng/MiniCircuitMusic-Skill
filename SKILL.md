---
name: miniworld-circuit-music
description: Build MiniWorld 2.0 music-block circuit generators and 3.0 UI lyric/vocal/autopilot scripts from MIDI. Use for 迷你世界音乐电路、音符块、歌词UI、人声播放、自动寻路 or troubleshooting. Not for non-MiniWorld music maps.
---

# MiniWorld Circuit Music

把一首歌的 MIDI / 分轨人声，做成「迷你世界 2.0 音乐电路生成器 + 3.0 组件脚本」的完整交付。
2.0 只负责铺电路和放 415；歌词 UI、人声播放、总控播放、自动寻路、临时飞行加速全部放 3.0。

## 铁律（必须遵守）

### 官方 API 1.54

1. 3.0 接口只能来自本 Skill 内置官方资料 `assets/official_api_1.54/`：`迷你世界3.0_api_1.54.txt`、`接口库（所有可使用的函数）.lua`、`接口库（接口权限情况）.lua`；禁止编造。
2. 用接口前核对参数顺序、类型、返回值与权限；优先 ✅/🟢，🟡 不用于常规开发，🔴 内部 API 不用。
3. 3.0 脚本必须遵循组件结构：`local Script = {}` + `Script.propertys`（配置面板）+ `Script.openFnArgs`（触发器/跨组件指令）+ `OnStart` 等生命周期；组件表除这两个字段外只放函数；数据初始化放 `OnStart`；局部变量/函数用 `local`；禁止 `loadstring/load/require/dofile/loadfile`。
4. 2.0 与 3.0 API 完全隔离，3.0 大写开头，2.0 小写开头，禁止混用。
5. 详细规则与已核实签名见 `references/official-api-1.54.md`、`references/miniworld-api.md`。

### 业务约束

- 未核实的地图坐标、资源 ID、界面 ID、API 行为一律标【待确认】，不猜不编。
- 默认不启用摄像机运镜（`cameraOn=false`）；粒子特效不纳入交付。
- 不把歌曲音频、MIDI、完整歌词数据放进 skill 仓库；参考模板已脱敏。

## 必须收集的输入

开始生成前先对照 `references/input-format.md`，缺项先反问：

1. 歌名、歌手、MIDI 文件（或已生成的 `blocks_<Name>.lua`）。
2. 分轨人声 WAV（校准歌词时间）与 LRC/歌词文本。
3. 2.0 生成后按 `r` 打印的 `原点 (x,y,z) 朝向 dir=?`。
4. 3.0 界面 ID、英文行元件 ID、中文行元件 ID、总控按钮 ID、人声按钮 ID。
5. 3.0 导入人声后的音乐资源 ID、音量、是否循环、启动延迟。
6. 功能开关：自动寻路、临时飞行加速、摄像机运镜。

## 工作流

### 1. 生成谱面数据

- `scripts/midi2lua.py` 解析 MIDI，通道语义：1 底鼓 2 军鼓 3 镲 4 贝斯 5 和弦 6 人声/主旋律 7 吉他 8 其它。
- `scripts/midi2blocks.py` 生成 `blocks_<Name>.lua`：0.1 秒网格，`col=round(ms/100)`，tick=col+1；事件 6 字符 `dt(3位base36, 0.1秒单位)+row(2位base36)+ch(1)`；音高窗口 60 半音；超过 47 整八度下折、过低丢弃；同列同音高按优先级覆盖。
- 时序严格性：所有延时器档位是 0.1 秒整数倍，链内累计 tick 必须等于列号，禁止用取整改变原曲速度。

### 2. 共享电路布局

`assets/reference/circuit_shared.lua` 是 2.0/3.0 共用布局推算参考实现，构建时同时注入，保证坐标一致。

- 6 组乐器：主旋律 side=0，鼓 12，贝斯 -12，和弦 22，吉他 -22，其它 32；距离控制音量。
- 全局压缩 Z 映射；行内空档 >10 tick 断开；子行通过分支接父行。
- 蓝色星能线 706 单段 ≤10 格；超长用 702 延时器续电，MAX_WIRE=4 均匀分布。
- 唯一电源 415 在开关位；总线过长按 `busDelayCount` 加续电延时器，并在组链扣减同样 tick 保持同步。
- 主旋律不升八度；超过标准音域整八度下折；禁用 695 data7 倍高音。

### 3. 2.0 电路生成器

- 输出单文件 `ugc2_MusicBlocks_<Name>.lua`，粘贴到 2.0 脚本编辑器。
- 命令：`g` 开始分段铺电路（`g0/gN`），`r` 打印原点/朝向，`y` 在开关位放 415，`c` 清空，`f` 飞行，`t` 测速，`d` 调试，`h` 帮助。
- 每段先传送到该段上空再铺，铺完抽样回读；失败段重试。
- 2.0 不含歌词、探测、UI、人声逻辑。

### 4. 3.0 组件脚本（界面内脚本）

输出单文件 `ugc3_UI_<Name>.lua`。新生成/修改的脚本必须按官方 1.54 规则写成组件：`Script.propertys` 暴露界面 ID/按钮 ID/原点朝向/人声资源 ID/音量/延迟/功能开关；`Script.openFnArgs` 暴露总控播放、停止等触发器指令；在 `OnStart` 里注册事件和定时器。

必须实现：

- **歌词**：`CustomUI:SetText` 更新英文/中文两行；播放前显示歌名/歌手；用 2.0 探测点（702 未通电 / 703 通电）推进；只取主旋律首行 + 贝斯尾段探测点；轮询 0.05s；探测点连续 1 秒失效才归零，避免区块瞬时未加载误停播。
- **总控按钮**：在推算开关位放/拆 415；开始播放强制恢复人声开启；停止时拆 415、停止人声、恢复玩家速度/飞行状态、歌词回歌名歌手。
- **人声**：`Player:PlayMusic(objid, musicId, volume, pitch, isLoop)`，`musicId` 为 string；原始值 → 数字字符串 → 数字依次尝试；记录实际成功 ID 并用于停止；启动延迟默认 `0.05s`（人声偏慢就减小到 0，偏快就调大）。
- **自动寻路**：播放时玩家沿主旋律正上方 `flyHeight=4` 格飞行到终点；主旋律结束后沿同方向走到曲尾；速度按路段位移动态计算，限制在 `minFlySpeed..maxFlySpeed`；每 0.05s `Actor:SetPosition`；连续 1 秒位置未变化输出“自动寻路未生效”。
- **临时飞行/加速**：播放时飞行 + `boostSpeed=30`；停止恢复 `defaultSpeed=10`（`keepFlying=true` 时保留飞行）。
- **摄像机**：默认 `cameraOn=false`，不调用任何摄像机接口。若用户明确要求，先读 `references/miniworld-api.md` 的摄像机警告，且必须可一键关闭。
- **调试**：`debug` 可输出按钮/415/人声日志；界面内脚本无 `Chat` 时改 `print`。

### 5. 验证

- `python scripts/build.py <Name>` 通过，无残留 `--@@...@@` 占位符。
- 数据校验：事件数、音符数、缺失/多余/时序错为 0；记录总方块数。
- 布局校验：单行最长连续电线 ≤10；任意电线到最近延时器/开关 ≤10 步；总线连通；组间不串电；电线不贴音符；695 data7=0。
- 3.0 模拟：放/拆 415、人声播放/停止、歌词随探测推进、自动寻路位置、飞行/速度恢复通过。
- 组件合规：`propertys`、`openFnArgs` 存在；组件表无非函数字段；所有 3.0 接口能在 `assets/official_api_1.54/` 查到。
- 实机注意：`Actor:SetPosition`、`Chat:SendSystemMsg`、`PlayMusic` 资源 ID 类型可能受 UI 内脚本沙箱或版本影响。

## 交付契约

1. 2.0 生成器脚本（单文件可直接粘贴）。
2. 3.0 组件脚本（单文件可直接粘贴，符合 propertys + openFnArgs）。
3. 用户需填写的配置清单（占位项标【待确认】）。
4. 粘贴步骤与命令说明。
5. 验证结果与【注意】失效条件。

## 参考文档

- `references/input-format.md`：用户/AI 标准输入格式与提问清单。
- `references/official-api-1.54.md`：官方 API 资料使用规则、组件结构、已核实关键接口。
- `references/miniworld-api.md`：方块 ID、3.0 接口结论、权限与踩坑。
- `references/architecture.md`：谱面编码、布局算法、总线/延时器、歌词与寻路实现。
- `references/troubleshooting.md`：症状 → 原因 → 修复对照表。
- `references/prompt-template.md`：可直接复制的用户提示词模板与 AI 回复模板。
- `assets/official_api_1.54/`：内置 3.0 官方接口总表、函数库、权限库。
- `assets/reference/`：脱敏后的 2.0/3.0 参考模板、共享布局实现，以及符合 1.54 结构的 `ugc3_component_skeleton.lua` 组件骨架（propertys + openFnArgs）。
