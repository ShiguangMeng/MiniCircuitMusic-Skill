# 迷你世界 3.0 API 与方块结论

所有 3.0 脚本必须先按 `references/official-api-1.54.md` 查阅内置官方资料；本页只记录本项目已核实或实机验证过的结论。

## 0. 官方资料优先级

1. `assets/official_api_1.54/迷你世界3.0_api_1.54.txt`（接口与枚举总表）
2. `assets/official_api_1.54/接口库（所有可使用的函数）.lua`（函数签名）
3. `assets/official_api_1.54/接口库（接口权限情况）.lua`（权限：优先 ✅/🟢，不用 🟡，🔴 内部 API 不用于常规组件）
4. 本项目实测结论（本页）

未在资料中存在的接口/枚举不得使用。

## 1. 方块 ID

| 用途 | ID | data | 备注 |
|---|---|---|---|
| 低音调 | 690 | 0..11 | 音高行 0..11 |
| 中音调 | 691 | 0..11 | 音高行 12..23 |
| 高音调 | 692 | 0..11 | 音高行 24..35 |
| 鼓 | 693 | 0..7 | 放音调正上方 |
| 电子乐器 | 694 | 0..7 | 倍低音固定 694 data0 |
| 综合乐器 | 695 | 0..7 | 倍高音 695 data7 实机常无声，已弃用 |
| 延时器 | 702 | tier*4+朝向 | 档位 0.1/0.2/0.3/0.4s；未通电 |
| 延时器通电 | 703 | — | 用于 3.0 进度探测 |
| 蓝色星能线 | 706 | 0 | 单段 ≤10 格 |
| 红色星能线 | 1009 | 0 | 与蓝线不串电 |
| 开关星能块 | 415 | 0 | 唯一总开关 |

## 2. 3.0 组件结构（强制）

```lua
local Script = {}

Script.propertys = {
    -- 配置面板属性
    vocalVolume = { type = Mini.Number, default = 100, displayName = "人声音量" },
}

Script.openFnArgs = {
    -- 开放给触发器/其他组件的函数指令
    StartShow = { displayName = "开始播放", params = {}, returnType = Mini.Bool },
    StopShow  = { displayName = "停止播放", params = {}, returnType = Mini.Bool },
}

function Script:OnStart()
    self:AddTriggerEvent(TriggerEvent.UIButtonClick, self.OnUIButtonClick)
    self:DoPeriodicTask(self.OnPoll, 0.05)
end

return Script
```

- 组件表除 `propertys`/`openFnArgs` 外只能放函数；数据初始化放 `OnStart`。
- 函数与变量用 `local`；禁止 `loadstring/load/require/dofile/loadfile`。
- 界面内脚本无法调用某些接口时（如 `Actor:SetPosition`、`Chat:SendSystemMsg`），需把逻辑迁到世界脚本【待确认】。

## 3. 3.0 已核实接口

### 3.1 界面

- `CustomUI:SetText(playerId, uiId, elementId, text, animId, time, mode)`
- `CustomUI:ShowElement(playerId, uiId, elementId, effectid, time)`
- `CustomUI:HideElement(...)`
- `CustomUI:SetFontSize / SetColor`
- 事件：`TriggerEvent.UIShow`、`TriggerEvent.UIButtonClick`、`TriggerEvent.UIHide`
- 按钮事件字段：`CustomUI, content, customdata, eventobjid, x,y,z, uielement, eventworldid`；可用 `event.uielement` 区分按钮。
- **按钮绑定实测**：`event.uielement` 与属性字符串直接 `==` 容易因格式/空格/子元件/属性空失败；优先用官方第三参：
  `self:AddTriggerEvent(TriggerEvent.UIButtonClick, self.OnBoundClick, CFG.btnPlay)`；
  同时保留不带第三参的通用回调做 `trimStr` 匹配兜底与日志（打印实际 `uielement` 与配置 ID）；用 `clickHandled` 防止一次点击被两个回调触发两次。

### 3.2 方块与玩家

- `Block:GetBlockID(x,y,z,worldId)` → 直接返回 number（702/703）；未加载区块可能返回 0。
- `Block:SetBlockAll(x,y,z,blockid,data,worldId,btrigger)`：签名已核实，但权限表同时出现 🟢 与 🔴 内部 API 标注；常规组件优先用 🟢 的 `Block:CreateBlock` / `Block:DestroyBlock` / `Block:ReplaceBlock`，使用前查权限表【待确认】。
- 远端区块未加载时 `ReplaceBlock/SetBlockAll` 会静默失败；必须先传送再等片刻（3.0 用 `DoPeriodicTask` 等 2 个周期）再写块/读块。
- `Block:GetBlockPowerStatus(x, y, z, worldId)`
- `Actor:GetPosition(pid)`、`Actor:SetPosition(pid, x,y,z)`（UI 内脚本可能受限）
- `Actor:SetAttr(pid, RoleAttr.WalkSpeed/RunSpeed/FlySpeed, n)`：有地板走路时写 `WalkSpeed/RunSpeed`；停止恢复默认速度并保持走路。
- `Player:ChangPlayerMoveType(pid, MoveType.Flying/Walking)`（注意拼写 `Chang`）：有地板场景只在开始时切 `Walking` 一次，停止保持走路；不要每帧重复切。
- `World:GetAllPlayers(1)`
- `Chat:SendSystemMsg(str)`（UI 内脚本可能不可用【待确认】）

### 3.3 音频

- `Player:PlayMusic(objid, musicId:string, volume:number, pitch:number, isLoop:boolean) -> bool`
- `Player:StopMusic(objid, musicId:string) -> bool`
- `Player:PauseMusic(objid, musicId:string, pause:boolean) -> bool`
- `musicId` 官方类型是 **string**；脚本仍保留原始值 → 去前缀数字字符串 → 数字三种尝试，记录实际成功 ID 并用于停止。
- 人声音量按用户需求可设 250，但部分版本可能上限 100 或破音【待确认】。

### 3.4 摄像机（默认关闭）

- `Player:SetCameraPosTransformTo(pid, pos, animid, time)`：`pos` 是世界坐标。
- `Player:RotateCamera(...)`：**相对旋转**，逐帧调用会持续叠加转圈。
- `Player:SetCameraRotTransformTo(pid, rot, animid, time)`：绝对角度；坐标轴与 yaw 方向需实机确认【待确认】。
- `Player:SetCameraRotMode(pid, CameraRotate.NoTurn/AllDir)`、`Player:ResetCameraAttr(pid)`。
- 本项目经验：运镜实机表现不稳定，3.0 界面脚本默认 `cameraOn=false`，不调用任何摄像机接口。

### 3.5 粒子（已移除）

- `World:PlayParticle(pos, particleId, ptime, scale)` 只有 4 个参数；旧版按 7 参数调用导致完全不显示。
- 粒子特效最终因实机始终不生效，已从交付移除。

## 4. 脚本环境注意

- 2.0 与 3.0 方法名大小写不同，不要混用。
- 3.0 界面内脚本与 3.0 世界脚本权限可能不同；交付说明要给出接口失败时的降级/迁移方案。
- 单个脚本体积敏感；谱面用定宽 base36 压缩，模板内联后约 70~90KB。
- 调试日志优先 `print`；`Chat:SendSystemMsg` 在 UI 内脚本可用性未确认【待确认】。

## 5. 组件属性与实机踩坑

- 脚本里改 `propertys.default` **不会覆盖编辑器组件里已保存的旧属性值**（例如旧默认 `circuitDir=1`、`originY=64`）。交付前必须让用户在组件属性面板核对；脚本启动时应打印实际生效配置，并可用采样 PROBES 自动识别真实原点/朝向。
- 改完属性后必须重新进出地图/重载脚本，`OnStart` 才会用新值。
- 按钮事件属性与 `event.uielement` 的字符串可能不一致；用专属绑定第三参 elementId 最稳，同时保留通用匹配与诊断日志。
- 2.0 `g` 分段铺装时玩家会被传送到当前段；如果把所有附属建筑放第 1 段，远端结构会因未加载静默丢失——按分段就近生成。
- 3.0 启动必须先让玩家到起点并等区块加载，否则远处 415 放置失败、探针读不到 703、自动寻路永远不激活。
- 清空 `c` 依赖同一原点/朝向与同一份 CFG 开关；改几何参数或版本后旧残留需用旧脚本清掉。
