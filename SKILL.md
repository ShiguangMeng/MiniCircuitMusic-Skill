---
name: miniworld-circuit-music
description: Build MiniWorld 2.0 music-block circuit generators and 3.0 UI lyric/vocal/autopilot scripts from MIDI. Use for 迷你世界音乐电路、音符块、歌词UI、人声播放、自动寻路、走路跟随、按钮绑定排查 or troubleshooting. Not for non-MiniWorld music maps.
---

# MiniWorld Circuit Music

把一首歌的 MIDI / 分轨人声，做成「迷你世界 2.0 音乐电路生成器 + 3.0 组件脚本」的完整交付。
2.0 只负责铺电路/地板/建筑和放 415；歌词 UI、人声播放、总控播放、自动寻路（有地板优先走路）、播放调速全部放 3.0。

## 铁律（必须遵守）

### 官方 API 1.54

1. 3.0 接口只能来自本 Skill 内置官方资料 `assets/official_api_1.54/`：`迷你世界3.0_api_1.54.txt`、`接口库（所有可使用的函数）.lua`、`接口库（接口权限情况）.lua`；禁止编造。
2. 用接口前核对参数顺序、类型、返回值与权限；优先 ✅/🟢，🟡 不用于常规开发，🔴 内部 API 不用。
3. 3.0 脚本必须遵循组件结构：`local Script = {}` + `Script.propertys`（配置面板）+ `Script.openFnArgs`（触发器/跨组件指令）+ `OnStart` 等生命周期；组件表除这两个字段外只放函数；数据初始化放 `OnStart`；局部变量/函数用 `local`；禁止 `loadstring/load/require/dofile/loadfile`。
4. 2.0 与 3.0 API 完全隔离，3.0 大写开头，2.0 小写开头，禁止混用。
5. 详细规则与已核实签名见 `references/official-api-1.54.md`、`references/miniworld-api.md`。
6. **区块加载**：远处未加载区块的 `setBlockAll/ReplaceBlock/GetBlockID` 会静默失败或返回 0；所有结构必须“等玩家传送到位并等待加载后再铺/再读”，附属建筑按分段就近生成；`g0` 同步连铺不可靠，优先 `g`。
7. **属性旧值与按钮绑定**：改 `propertys.default` 不会覆盖编辑器里已保存的旧属性值；启动时自动识别原点/朝向并提示同步属性。按钮优先用 `self:AddTriggerEvent(TriggerEvent.UIButtonClick, fn, elementId)` 专属绑定 + 通用匹配兜底 + 去重，日志同时打印实际 `event.uielement` 与配置 ID。
8. **走路优先**：有地板/走道时自动寻路用 `MoveType.Walking` + `WalkSpeed/RunSpeed`，不需要飞行属性；无地板场景才用飞行。
9. 经验增量与血泪教训统一查 `references/lessons-china-x.md`（含 China-X 复盘、验证清单、审美与沟通规则）。

### 业务约束

- 未核实的地图坐标、资源 ID、界面 ID、API 行为一律标【待确认】，不猜不编。
- 默认不启用摄像机运镜（`cameraOn=false`）；粒子特效不纳入交付。
- 不把歌曲音频、MIDI、完整歌词数据放进 skill 仓库；参考模板已脱敏。

## 必须收集的输入

开始生成前先对照 `references/input-format.md`，缺项先反问：

1. 歌名、歌手、MIDI 文件（或已生成的 `blocks_<Name>.lua`）。
2. 分轨人声 WAV（校准歌词时间）与 LRC/歌词文本——纯音乐/无歌词项目可缺省，脚本不要硬塞歌词 UI。
3. 2.0 生成后按 `r` 打印的 `原点 (x,y,z) 朝向 dir=?`。
4. 3.0 界面 ID、英文行元件 ID、中文行元素 ID、总控按钮 ID、人声按钮 ID（无歌词/人声时只需总控按钮 ID）。
5. 3.0 导入人声后的音乐资源 ID、音量、是否循环、启动延迟（无人声可省）。
6. 功能开关：自动寻路（走路/飞行）、是否播放时调速、摄像机运镜。
7. 建筑/演出需求：是否有地板/走道、是否把非主旋律组抬高到侧边台面、主旋律是否移入走廊、玻璃走道宽度、装饰风格与配色；是否需要预览图先确认外观。

## 工作流

### 1. 生成谱面数据

- `scripts/midi2lua.py` 解析 MIDI，通道语义：1 底鼓 2 军鼓 3 镲 4 贝斯 5 和弦 6 人声/主旋律 7 吉他 8 其它；识别中文轨名；`note_channel()` 可把**单条钢琴轨按音域拆三组**（≤58 贝斯、59..72 和弦、>72 主旋律）；鼓映射含 41/63/64→军鼓组。
- `scripts/midi2blocks.py` 生成 `blocks_<Name>.lua`：支持多个分轨 MIDI 合并（每个文件独立 `t2s`）；0.1 秒网格，`col=floor(ms/100+0.5)`，tick=col+1；事件 6 字符 `dt(3位base36, 0.1秒单位)+row(2位base36)+ch(1)`；音高窗口按可行区间选覆盖最多（`pick_window` 已修），超过 47 整八度下折、过低丢弃；同列同音高按优先级覆盖；`--base` 默认自动，保高音旋律可手动如 `--base 45`，并统计 folded 数量。
- 时序严格性：所有延时器档位是 0.1 秒整数倍，链内累计 tick 必须等于列号，禁止用取整改变原曲速度；记录平均/中位/最大量化误差（`floor(x+0.5)`）。

### 2. 共享电路布局

`assets/reference/circuit_shared.lua` 是 2.0/3.0 共用布局推算参考实现，构建时同时注入，保证坐标一致。

- 6 组乐器：主旋律 side=0，鼓 12，贝斯 -12，和弦 22，吉他 -22，其它 32；距离控制音量。
- 全局压缩 Z 映射；行内空档 >10 tick 断开；子行通过分支接父行。
- 蓝色星能线 706 单段 ≤10 格；超长用 702 延时器续电，MAX_WIRE=4 均匀分布。
- 唯一电源 415 在开关位；总线过长按 `busDelayCount` 加续电延时器，并在组链扣减同样 tick 保持同步。
- 主旋律不升八度；超过标准音域整八度下折；禁用 695 data7 倍高音。
- **一体化走道（可选但常见）**：非主旋律组可整体抬高到 `dy=4` 放在地板表面、横向 side 保持原距离；主旋律移入走道侧边（如 `side 4..6`），只在走道中线 `side -5..+5` 铺透明玻璃，其余实体地板；总线竖井穿地板的 3 格必须跳过地板保留电线。
- **净空校验**：玩家寻路走廊（如 `side -3..+3`、`dy 4..7`）必须 0 方块；最低横梁/吊灯保留 ≥4~5 格净高；装饰陈设不得压住乐器台面与总线竖井；每段 `c` 清空后世界剩余 0；方向旋转（dir=2 等）时 415 与 3.0 推算一致。

### 3. 2.0 电路生成器

- 输出单文件 `ugc2_MusicBlocks_<Name>.lua`，粘贴到 2.0 脚本编辑器。
- 命令：`g` 开始分段铺电路（`g0/gN`），`r` 打印原点/朝向，`y` 在开关位放 415，`c` 清空，`f` 飞行，`t` 测速，`d` 调试，`h` 帮助。
- 每段先传送到该段上空再铺，铺完抽样回读；失败段重试。
- **附属建筑/门楼/亭子/山花必须按分段就近铺**：起点山花第 1 段、起点门楼第 2 段、终点山花倒数第 3 段、终点亭倒数第 2 段、终点门楼最后 1 段；`segFocusZ(s)` 把这些段传送点移到结构旁；每段只加几百块。禁止把远端结构全塞第 1 段（远处未加载写入失败，表现为“只有电路那段走廊，建筑没做完”）。
- `y` 放 415 前先 `Actor:setPosition` 传送到开关位旁，避免人在终点时写入远处失败；并在聊天框打印 415 实际坐标。
- 2.0 不含歌词、探测、UI、人声逻辑。

### 4. 3.0 组件脚本（界面内脚本）

输出单文件 `ugc3_UI_<Name>.lua`。新生成/修改的脚本必须按官方 1.54 规则写成组件：`Script.propertys` 暴露界面 ID/按钮 ID/原点朝向/人声资源 ID/音量/延迟/功能开关；`Script.openFnArgs` 暴露总控播放、停止等触发器指令；在 `OnStart` 里注册事件和定时器。

必须实现：

- **歌词**：`CustomUI:SetText` 更新英文/中文两行；播放前显示歌名/歌手；用 2.0 探测点（702 未通电 / 703 通电）推进；只取主旋律首行 + 贝斯尾段探测点；轮询 0.05s；探测点连续 1 秒失效才归零，避免区块瞬时未加载误停播。
- **总控按钮**：在推算开关位放/拆 415；开始播放强制恢复人声开启；停止时拆 415、停止人声、恢复玩家速度/移动模式、歌词回歌名歌手。
  - **按钮绑定**：`AddTriggerEvent(UIButtonClick, fn)` 通用注册 + `AddTriggerEvent(UIButtonClick, boundFn, CFG.btnPlay)` 第三参 elementid 专属绑定双保险；`trimStr(event.uielement)` 比较；属性为空回退默认 ID；`clickHandled` 防止一次点击被两个回调切换两次；不匹配时打印 `点击了未绑定元件：[实际ID]，属性里填的ID=[配置ID]`。
  - **启动稳健链**：点击开始 → 传送到走道起点 → 等 2 个轮询周期（约 0.1s）加载区块 → 自动识别原点/朝向（采样 PROBES 读 702/703，尝试 4 个 dir 与默认原点 (0,10,0) 回退）→ 必要时传送到修正后的起点 → 再等 2 个周期 → 放 415 并打印实际坐标与朝向。禁止在玩家远处时直接写 415 或依赖未加载探针启动。
  - **属性旧值**：`propertys.default` 不会覆盖编辑器已保存值；启动日志要打印实际生效配置，并在自动识别到差异时提示同步修改属性。
- **人声**：`Player:PlayMusic(objid, musicId, volume, pitch, isLoop)`，`musicId` 为 string；原始值 → 数字字符串 → 数字依次尝试；记录实际成功 ID 并用于停止；启动延迟默认 `0.05s`（人声偏慢就减小到 0，偏快就调大）。
- **自动寻路**：有地板/走道时用走路模式（`MoveType.Walking`，只在开始/识别时设置一次，不每 0.05s 重复切）；路径沿主旋律走道中线，高度 `originY + 4`（玻璃地板上表面）；速度按路段位移动态计算并写入 `RoleAttr.WalkSpeed/RunSpeed`（限制 6..30），停止恢复 `defaultSpeed` 且保持走路。无地板场景才用飞行（`MoveType.Flying` + `FlySpeed`）。每 0.05s `Actor:SetPosition`；连续 1 秒位置未变化输出“自动寻路未生效”。属性面板不要再保留无意义的 `keepFlying`。
- **摄像机**：默认 `cameraOn=false`，不调用任何摄像机接口。若用户明确要求，先读 `references/miniworld-api.md` 的摄像机警告，且必须可一键关闭。
- **调试**：`debug` 可输出按钮/415/人声日志；界面内脚本无 `Chat` 时改 `print`。

### 5. 验证

- `python scripts/build.py <Name>` 通过，无残留 `--@@...@@` 占位符。
- 数据校验：事件数、音符数、缺失/多余/时序错为 0；记录总方块数。
- 布局校验：单行最长连续电线 ≤10；任意电线到最近延时器/开关 ≤10 步；总线连通；组间不串电；电线不贴音符；695 data7=0。
- 走道/净空校验：寻路带在玩家身高区间 0 方块；横梁/吊灯净高足够；抬高组所有乐器/延时器在预期 dy；总线竖井保留电线。
- 生成完整性：完整 `g` 后起点门楼、终点亭、终点门楼、山花全部存在；`c` 清空后世界剩余 0；`dir` 旋转一致性通过。
- 3.0 模拟：点击按钮 → 传送等待 → 自动识别 → 415 在正确坐标（有 0.2s 延迟）→ 探测推进 → 走路模式 `Mode=Walking` → 速度随路段变化 → 停止恢复默认速度并保持走路；重复点击只切换一次；人声播放/停止、歌词随探测推进通过。
- 按钮诊断：专属绑定、通用匹配、空属性回退、带空格、错误 ID 日志都验证。
- 组件合规：`propertys`、`openFnArgs` 存在；组件表无非函数字段；所有 3.0 接口能在 `assets/official_api_1.54/` 查到。
- 实机注意：`Actor:SetPosition`、`Chat:SendSystemMsg`、`PlayMusic` 资源 ID 类型可能受 UI 内脚本沙箱或版本影响；编辑器已有组件属性可能保留旧值，交付时列出用户必须核对的属性清单。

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
- `references/lessons-china-x.md`：China-X 实战复盘（音域拆分、抬高组+玻璃走道、走路寻路、启动传送与自动识别、按钮专属绑定、分段就近铺装、审美与验证清单）。
- `references/prompt-template.md`：可直接复制的用户提示词模板与 AI 回复模板。
- `assets/official_api_1.54/`：内置 3.0 官方接口总表、函数库、权限库。
- `assets/reference/`：脱敏后的 2.0/3.0 参考模板、共享布局实现，以及符合 1.54 结构的 `ugc3_component_skeleton.lua` 组件骨架（propertys + openFnArgs）。
