# 迷你世界 API 与方块结论

以下为本次制作中核实或实机验证过的结论；随编辑器版本变化的行为标【待确认】。

## 1. 方块 ID

| 用途 | ID | data | 备注 |
|---|---|---|---|
| 低音调 | 690 | 0..11 | 音高行 0..11 |
| 中音调 | 691 | 0..11 | 音高行 12..23 |
| 高音调 | 692 | 0..11 | 音高行 24..35 |
| 鼓 | 693 | 0..7 | 放音调正上方 |
| 电子乐器 | 694 | 0..7 | 倍低音固定 694 data0 |
| 综合乐器 | 695 | 0..7 | 倍高音固定 695 data7（实机常无声，已弃用） |
| 延时器 | 702 | tier*4+朝向 | 档位 0.1/0.2/0.3/0.4s；未通电 |
| 延时器通电 | 703 | — | 用于 3.0 进度探测 |
| 蓝色星能线 | 706 | 0 | 单段 ≤10 格 |
| 红色星能线 | 1009 | 0 | 与蓝线不串电 |
| 开关星能块 | 415 | 0 | 唯一总开关 |

## 2. 2.0 脚本 API（小写开头）

- `Chat:sendSystemMsg(text, UIN)`
- `Player:changPlayerMoveType(UIN, 0/1)`（0 步行 1 飞行）
- `Player:setAttr(UIN, PLAYERATTR.WALK_SPEED/RUN_SPEED, n)`
- `Block:getBlockID(x,y,z)` 返回 `(ret, id)`；用于 702/703 探测
- `Block:setBlockAll(x,y,z,id,data)` / `Block:destroyBlock` 等生成方块
- `Script:OnStart / OnEnter / OnHour / OnInput` 等入口
- 自定义 UI：`Customui:setText / showElement`

## 3. 3.0 脚本 API（大写开头，界面内脚本）

### 3.1 界面

- `CustomUI:SetText(playerId, uiId, elementId, text, animId, time, mode)`
- `CustomUI:ShowElement(playerId, uiId, elementId, effectid, time)`
- `CustomUI:HideElement(...)`
- `CustomUI:SetFontSize / SetColor`
- 事件：`TriggerEvent.UIShow`、`TriggerEvent.UIButtonClick`、`TriggerEvent.UIHide`
- `self:AddTriggerEvent(TriggerEvent.UIButtonClick, fn)`
- 按钮事件字段：`CustomUI, content, customdata, eventobjid, x,y,z, uielement, eventworldid`；用 `event.uielement` 区分按钮 ID。
- `self:DoPeriodicTask(fn, interval, delay, count)`

### 3.2 方块与玩家

- `Block:GetBlockID(x,y,z)` 返回 702/703（3.0 用于进度探测）
- `Block:SetBlockAll(x,y,z,id,data)` / `Block:DestroyBlock(x,y,z,dropItem)`
- `Block:GetBlockPowerStatus(x,y,z,nil)`
- `Actor:GetPosition(pid)` 返回 x,y,z
- `Actor:SetPosition(pid, x,y,z)`（UI 内脚本可能受限【待确认】）
- `Player:PlayMusic(uin, musicid, volume, pitch, isLoop) -> bool`
- `Player:StopMusic(uin, musicid)`
- `Player:PauseMusic(uin, musicid, pause)`
- `Player:ChangPlayerMoveType(pid, MoveType.Flying/Walking)`（注意拼写 Chang）
- `Actor:SetAttr(pid, RoleAttr.WalkSpeed/RunSpeed/FlySpeed, n)`
- `World:GetAllPlayers(1)`
- `Chat:SendSystemMsg(str)`（UI 内脚本可能不可用【待确认】）

### 3.3 音频与粒子

- 音频只需导入人声；电路音乐由 415 通电播放，不是 `PlayMusic`。
- `PlayMusic` 的 `musicid` 在声明中类型为 number，但 3.0 资源 ID 常形如 `s_5974...`；脚本按原始字符串 → 数字字符串 → 数字依次尝试，并以实际成功 ID 停止【待确认】。
- `World:PlayParticle(pos, particleId, ptime, scale)` 只有 4 个参数；曾按 7 参数调用导致粒子完全不显示。粒子特效最终因实机始终不生效已从交付移除。

### 3.4 摄像机（默认禁用）

- `Player:SetCameraPosTransformTo(pid, pos, animid, time)`：`pos` 是世界坐标；传小偏移会把镜头送到世界原点附近。
- `Player:RotateCamera(...)`：**相对旋转**，逐帧调用会持续叠加转圈；不要用它做绝对朝向。
- `Player:SetCameraRotTransformTo(pid, rot, animid, time)`：绝对角度；角度坐标轴按旧版约定 `x=水平偏航 yaw, y=俯仰 pitch, z=翻滚`，yaw 正北=0、由北向东为正，正东=90，pitch 正值向下、0=水平【待确认：不同版本可能轴不同】。
- `Player:SetCameraFovTransformTo(pid, fov, animid, time)`
- `Player:SetCameraRotMode(pid, CameraRotate.NoTurn/AllDir)`
- `Player:ResetCameraAttr(pid)`
- 3.0 的 `MoveType` / `RoleAttr` 枚举在本地声明只有字段名；脚本做兜底（飞行=1、步行=0），实机以编辑器枚举为准【待确认】。

## 4. 脚本环境注意

- 3.0 界面内脚本能否调用 `Actor:SetPosition`、`Block:SetBlockAll`、`Chat:SendSystemMsg` 取决于版本沙箱；若受限，需要把相关逻辑移到世界脚本。
- 2.0/3.0 方法名大小写不同，不要混用。
- 单个脚本体积敏感；谱面用定宽 base36 压缩，模板内联后约 70~90KB。
- 调试日志通过聊天框输出时，若界面内脚本无 `Chat`，改看 `print` 控制台日志。
