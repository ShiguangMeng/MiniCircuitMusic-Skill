--[[
==========================================================================================
 迷你世界 3.0 音乐地图 · 界面内脚本（参考实现，迁移前请按 propertys + openFnArgs 重构）（迷你世界 UGC 创作工具 3.0 自定义界面内部脚本）
==========================================================================================

 粘到哪里：3.0 编辑器 → 你已建好的歌词界面 → 界面脚本（UI 内脚本）编辑器，整份粘贴。

 职责（全部在 3.0）：
   1. 歌词 UI：用 2.0 电路延时器的 702/703 通电进度自动同步英文/中文两行歌词
   2. 总控播放/停止：在 2.0 电路的 415 开关位放/拆 415 星能块，启动/停止电路音乐
   3. 人声播放：Player:PlayMusic 播放导入的人声（和声），可与电路同时启停、也可单独开关
   4. 自动寻路：播放时强制玩家沿主旋律电路正上方 4 格飞行到电路终点，
      飞行速度按该段电路进度动态变化；主旋律结束后沿同一直线继续走到曲尾
   5. 摄像机运镜：同时修改摄像机位置和角度跟随音乐能量/高潮变化；
      播放时默认面朝东、水平朝前看，并锁定玩家视角直到音乐结束/停止

 使用前必须填的配置（见 CFG）：
   - UI_ID / UI_EN / UI_ZH ：界面与两个文本元件 ID（已按你 2.0 里用过的 ID 预填，若 3.0 重建了界面请改）
   - BTN_PLAY / BTN_VOCAL ：两个按钮元件 ID（在编辑器界面里点开元件复制）
   - originX/originY/originZ/circuitDir ：填 2.0 生成器里按 r 时打印的「原点 (x,y,z) 朝向 dir=?」
   - VOCAL_MUSIC_ID ：3.0 导入人声后的音乐资源 ID（形如 "s_..."；未导入时留空占位）

 接口依据（3.0 声明）：
   CustomUI:SetText(playerId, uiId, elementId, text)
   CustomUI:ShowElement(playerId, uiId, elementId)
   Player:PlayMusic(uin, musicid, volume, pitch, isLoop)
   Player:StopMusic(uin, musicid) / Player:PauseMusic(uin, musicid, pause)
   Block:SetBlockAll(x,y,z,blockid,data) / Block:DestroyBlock(x,y,z,dropItem)
   Block:GetBlockID(x,y,z) -> 702 未通电 / 703 已通电
   TriggerEvent.UIShow / TriggerEvent.UIButtonClick / TriggerEvent.UIHide
   self:DoPeriodicTask(fn, interval) / self:AddTriggerEvent(evt, fn)
==========================================================================================
]]

--@@BLOCKS@@
--@@CIRCUIT@@

local Script = {}

-- ======================== 可调配置 ========================
local CFG = {
    -- 界面 ID 与元件 ID
    UI_ID = "YOUR_UI_ID",
    UI_EN = "YOUR_UI_ID_EN_ELEMENT",     -- 英文歌词文本元件
    UI_ZH = "YOUR_UI_ID_ZH_ELEMENT",     -- 中文歌词文本元件
    BTN_PLAY  = "YOUR_PLAY_BUTTON_ELEMENT", -- 总控按钮（播放/停止电路 + 人声）
    BTN_VOCAL = "YOUR_VOCAL_BUTTON_ELEMENT", -- 人声开关按钮
    SONG_TITLE  = "Your Song Title",
    SONG_ARTIST = "Artist Name",

    -- 电路定位：与 2.0 生成器按 r 打印的完全一致
    -- dir：0=西 1=东 2=南 3=北
    originX    = 0,
    originY    = 64,
    originZ    = 0,
    circuitDir = 1,
    SWITCH_ID  = 415,

    -- 人声（和声）：3.0 导入人声音乐后把资源 ID 填到这里
    VOCAL_MUSIC_ID = "",,  -- 人声音乐资源 ID（0/""=未配置）
    VOCAL_VOLUME   = 100,    -- 人声音量（按需求提高到 250）
    VOCAL_PITCH    = 1.0,    -- 1=原速（严格跟随原曲，别改）
    VOCAL_LOOP     = false,

    -- 主循环周期（秒）：自动寻路/歌词/运镜都靠它，越小越平滑
    POLL_SEC = 0.05,

    -- 播放时临时给玩家飞行模式 + 速度加成（停止/播完自动恢复）
    boostOnPlay  = true,
    boostSpeed   = 30,       -- 起始飞行速度（之后由自动寻路按路段动态调整）
    defaultSpeed = 10,       -- 停止后恢复的默认速度

    -- 自动寻路：强制沿主旋律轨迹飞行，速度按电路进度动态变化
    autoPilot      = true,
    flyHeight      = 4,      -- 主旋律正上方格数（离电路 4 格）
    flySide        = 0,      -- 侧向偏移（0=正上方）
    keepFlying     = true,   -- 常驻飞行模式（停止后仍保持飞行，不切回步行）
    minFlySpeed    = 6,      -- 动态飞行速度下限（格/秒）
    maxFlySpeed    = 30,     -- 动态飞行速度上限（格/秒）

    -- 摄像机运镜已关闭：保留代码但不调用任何摄像机接口，避免干扰正常游玩
    cameraOn            = false,
    cameraBack          = 3,    -- 平缓段摄像机在玩家后方（西侧）距离
    cameraBackZoom      = 2,    -- 高潮段额外拉远距离
    cameraUp            = -1.5, -- 相对玩家路径点高度（-1.5=离电路更近，能看清音符）
    cameraUpZoom        = 1.5,  -- 高潮段额外升高
    cameraSideAmp       = 1,    -- 平缓段左右漂移幅度（格）
    cameraClimaxSideAmp = 2.5,  -- 高潮段左右漂移幅度（格）
    cameraSwayYaw       = 2,    -- 平缓段左右摆角（度）
    cameraClimaxSway    = 8,    -- 高潮段左右摆角（度）
    cameraClimaxPitch   = 6,    -- 高潮段向下俯视角度（度）；0=水平朝前
    cameraBaseFov       = 78,   -- 平缓段 FOV
    cameraZoomFov       = 16,   -- 高潮段 FOV 最多缩小多少
    cameraShakeMin      = 8,    -- 高潮镜头抖动强度下限
    cameraShakeMax      = 28,   -- 高潮镜头抖动强度上限
    -- 迷你世界角度约定：yaw 正北=0，由北向东为正方向 → 正东=90；
    -- 角度坐标轴：x=水平偏航(yaw)，y=俯仰(pitch，正值向下)，z=翻滚；
    -- 默认面朝东、水平朝前看：{x=90, y=0, z=0}。
    cameraEastYaw       = 90,

    -- 人声相对电路音乐的启动延迟（秒）：人声偏快就调大，偏慢就调小
    -- 当前默认 0.05 秒；人声偏慢可改为 0（立即启动），偏快则调大
    VOCAL_START_DELAY_SEC = 0.05,

    -- 调试日志：在聊天框输出按钮点击/人声播放结果，排查完可改 false
    debug = true,
}

-- ======================== 歌词数据 ========================
-- 时间轴按根目录「人声·原声.wav」的实际发声区间校正（原 LRC 有早有晚、空行偏早）。
-- 文本行在其实际开唱时间切换；空行在上一句唱完时切换，避免歌词提前消失。
local LYRIC = {
    { 1000, "First line (English)", "第一句中文翻译" },
    { 5000, "Second line (English)", "第二句中文翻译" },
}

local function lyricIndex(ms)
    local idx = 0
    for i = 1, #LYRIC do
        if LYRIC[i][1] <= ms then idx = i else break end
    end
    return idx
end

-- ======================== 运行状态 ========================
local uiPlayer = nil          -- 最近一次触发 UI 的玩家（用于刷新歌词文本）
local activePlayer = nil      -- 当前跟拍/寻路的玩家（关掉界面也继续）
local probeIdx = 0            -- 已通电到第几个探测点
local curTick = 1
local active = false          -- 电路正在播放
local playing = false         -- 总控状态
local vocalOn = true          -- 人声开关（期望状态）
local vocalStarted = false
local vocalPlayedId = nil
local probeInvalidPolls = 0
local shownIdx = -2
local pollTask = nil
local boostedPid = nil        -- 当前被加速/飞行的玩家
local flyingPid = nil         -- 已经切换为飞行模式的玩家（避免每帧重复调用）
local stopGuardPolls = 0      -- 刚停止后的保护轮数，避免残余 703 误判重新启动
local circuitEnded = false    -- 电路已播到曲尾
local pilotTick = 0           -- 自动寻路用的平滑进度 tick
local pilotActive = false     -- 是否已开始记录寻路进度
local vocalPendingPolls = 0   -- 人声延迟启动倒计时
local vocalPendingPid = nil
local lastSpeedSent = -1
local speedCounter = 0
local camEnergy = 0
local camClock = 0
local camFovLast = nil
local camShakeCooldown = 0
local camCalibrated = false
local camBasis = nil
local camPitchSign = 1
local cameraLocked = false
local cameraJustLocked = false
local camYawLast = nil
local camPitchLast = nil
local autopilotCheckCount = 0
local autopilotWarned = false

-- ======================== 安全调用 ========================
local function SafeCall(tag, fn)
    local ok, err = pcall(fn)
    if not ok then
        print("[CallYourName UI] " .. tag .. " 失败：" .. tostring(err))
    end
    return ok
end

local function debugMsg(text)
    if not CFG.debug then return end
    SafeCall("Chat", function()
        Chat:SendSystemMsg("[CallYourName UI] " .. text)
    end)
end

-- 解析触发事件的玩家ID；UI 事件取不到时回退到主机/第一个存活玩家
local function resolvePid(event)
    local pid = event and event.eventobjid
    if pid and pid ~= 0 then return pid end
    local p = nil
    SafeCall("GetHostUin", function()
        p = Player:GetHostUin()
    end)
    if (not p) or p == 0 then
        SafeCall("GetAllPlayers", function()
            local list = World:GetAllPlayers(1) or {}
            p = list[1]
        end)
    end
    return p
end

-- ======================== 临时飞行 + 速度加成 ========================
local function setRoleAttr(pid, key, val)
    local attr = RoleAttr and RoleAttr[key]
    if attr == nil then return end
    SafeCall("SetAttr" .. tostring(key), function()
        Actor:SetAttr(pid, attr, val)
    end)
end

local function setMoveSpeed(pid, speed)
    setRoleAttr(pid, "WalkSpeed", speed)
    setRoleAttr(pid, "RunSpeed", speed)
    setRoleAttr(pid, "FlySpeed", speed)
end

local function setMoveMode(pid, flying)
    local move
    if flying then
        move = (MoveType and MoveType.Flying) or 1
    else
        move = (MoveType and MoveType.Walking) or 0
    end
    SafeCall("ChangPlayerMoveType", function()
        Player:ChangPlayerMoveType(pid, move)
    end)
end

local function ensureFlying(pid)
    if not pid then return end
    if flyingPid == pid then return end
    if CFG.keepFlying or CFG.boostOnPlay or CFG.autoPilot then
        flyingPid = pid
        setMoveMode(pid, true)
    end
end

local function setBoost(pid, on)
    if not pid then return end
    local speed = on and CFG.boostSpeed or CFG.defaultSpeed
    -- 常驻飞行：关闭加速时仍保持飞行模式，只把速度恢复为默认值
    local flying = on or CFG.keepFlying
    setMoveMode(pid, flying)
    if flying then flyingPid = pid else flyingPid = nil end
    setMoveSpeed(pid, speed)
    if on then boostedPid = pid else boostedPid = nil end
end

local function restoreBoost()
    if boostedPid then
        setBoost(boostedPid, false)
    end
end

-- ======================== 文本渲染 ========================
local function renderLyric(pid, idx)
    if not pid then return end
    local en, zh
    if idx > 0 then
        en, zh = LYRIC[idx][2], LYRIC[idx][3]
    else
        en, zh = CFG.SONG_TITLE, CFG.SONG_ARTIST
    end
    if CFG.UI_ID ~= '' and CFG.UI_EN ~= '' and CFG.UI_ZH ~= '' then
        SafeCall("SetText", function() CustomUI:SetText(pid, CFG.UI_ID, CFG.UI_EN, en) end)
        SafeCall("SetText", function() CustomUI:SetText(pid, CFG.UI_ID, CFG.UI_ZH, zh) end)
    end
end

local function refreshLyric(pid)
    local t = (pilotActive and pilotTick > 0) and pilotTick or curTick
    local li = lyricIndex((t - 1) * 100)
    if li ~= shownIdx then
        shownIdx = li
        renderLyric(pid, li)
    end
end

-- ======================== 主旋律自动寻路路径 ========================
-- 所有组共用同一张 tick->z 映射，PROBES 覆盖主旋律行与贝斯尾段；
-- 主旋律结束后按最后一段继续沿同一方向延伸到电路终点（PLACE 最大 z）。
local PATH = nil
local END_TICK = (Blocks and Blocks.COLS) or 2569

local function buildPath()
    PATH = {}
    local maxZ = START_COORD or 0
    for i = 1, #PLACE do
        local e = PLACE[i]
        if e.z and e.z >= (START_COORD or 0) and e.z > maxZ then maxZ = e.z end
    end
    local side = CFG.flySide or 0
    local dy = CFG.flyHeight or 4
    local function addNode(tick, zcoord)
        local wx, wy, wz = circuitRelToWorld(CFG.originX, CFG.originY, CFG.originZ, CFG.circuitDir,
            zcoord, side, dy)
        PATH[#PATH + 1] = { tick = tick, wx = wx, wy = wy, wz = wz }
    end
    addNode(0, START_COORD or 0)
    local lastTick = -1
    for i = 1, #PROBES do
        local p = PROBES[i]
        if p.tick > lastTick then
            addNode(p.tick, p.z)
            lastTick = p.tick
        end
    end
    if lastTick < END_TICK then addNode(END_TICK, maxZ) end
end

local function pathPos(tick)
    if not PATH then buildPath() end
    local n = #PATH
    if n == 0 then
        return CFG.originX, CFG.originY + (CFG.flyHeight or 4), CFG.originZ
    end
    if tick <= PATH[1].tick then return PATH[1].wx, PATH[1].wy, PATH[1].wz end
    if tick >= PATH[n].tick then return PATH[n].wx, PATH[n].wy, PATH[n].wz end
    local lo, hi = 1, n
    while hi - lo > 1 do
        local mid = math.floor((lo + hi) / 2)
        if PATH[mid].tick <= tick then lo = mid else hi = mid end
    end
    local a, b = PATH[lo], PATH[hi]
    local span = b.tick - a.tick
    local u = span > 0 and (tick - a.tick) / span or 0
    return a.wx + (b.wx - a.wx) * u, a.wy + (b.wy - a.wy) * u, a.wz + (b.wz - a.wz) * u
end

local function pathSpeed(tick)
    local x1, _, z1 = pathPos(tick - 0.5)
    local x2, _, z2 = pathPos(tick + 0.5)
    return math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) * 10
end

-- ======================== 音乐能量（驱动运镜/高潮判断） ========================
local ENERGY = nil
local ENERGY_STEP = 20 -- 每 2 秒（20 tick）一个能量桶

local function buildEnergy()
    local n = math.floor(END_TICK / ENERGY_STEP) + 3
    ENERGY = {}
    for i = 1, n do ENERGY[i] = 0 end
    for k = 1, #EV do
        local tick = (ECOL[k] or 0) + 1
        local ch = B36[string.sub(EV[k], 6, 6)] or 0
        local w = 1
        if ch == 6 then w = 4
        elseif ch >= 1 and ch <= 3 then w = 2.5
        elseif ch == 5 then w = 2
        elseif ch == 7 then w = 1.5 end
        local b = math.floor(tick / ENERGY_STEP) + 1
        if b >= 1 and b <= n then ENERGY[b] = ENERGY[b] + w end
    end
    local mx = 0
    for i = 1, n do if ENERGY[i] > mx then mx = ENERGY[i] end end
    if mx <= 0 then mx = 1 end
    for i = 1, n do ENERGY[i] = ENERGY[i] / mx end
    for pass = 1, 3 do
        for i = 2, n - 1 do
            ENERGY[i] = (ENERGY[i - 1] + ENERGY[i] + ENERGY[i + 1]) / 3
        end
    end
end

local function energyAt(tick)
    if not ENERGY then buildEnergy() end
    local f = tick / ENERGY_STEP + 1
    local i = math.floor(f)
    local u = f - i
    local a = ENERGY[i] or 0
    local b = ENERGY[i + 1] or a
    return a + (b - a) * u
end

-- ======================== 摄像机运镜（位置 + 角度，随音乐能量变化） ========================
local function calibrateCamera()
    if camCalibrated then return end
    camCalibrated = true
    local v0, v90, vp
    SafeCall("CalcDir0", function() v0 = World:CalcDirectionByAngle(0, 0) end)
    SafeCall("CalcDir90", function() v90 = World:CalcDirectionByAngle(90, 0) end)
    SafeCall("CalcDirPitch", function() vp = World:CalcDirectionByAngle(0, 30) end)
    if v0 and v90 then camBasis = { v0 = v0, v90 = v90 } end
    if vp and vp.y then camPitchSign = (vp.y >= 0) and 1 or -1 end
end

local function cameraYawForVector(dx, dz)
    if camBasis then
        local v0, v90 = camBasis.v0, camBasis.v90
        local dotA = dx * (v0.x or 0) + dz * (v0.z or 0)
        local dotB = dx * (v90.x or 0) + dz * (v90.z or 0)
        local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
        return math.deg(atan2(dotB, dotA))
    end
    return CFG.cameraEastYaw or 0
end

-- 默认朝东的 yaw（官方约定：正北=0，由北向东为正，正东=90）
local function cameraEastYaw()
    return CFG.cameraEastYaw or 90
end

-- 绝对角度旋转：SetCameraRotTransformTo 是「旋转到角度」，不会像 RotateCamera 那样每帧累加旋转。
-- 角度坐标：{x=水平偏航, y=俯仰(正值向下), z=翻滚}
local function setCameraRot(pid, yaw, pitch)
    local rot = { x = yaw, y = pitch, z = 0 }
    local ok, ret = pcall(function()
        return Player:SetCameraRotTransformTo(pid, rot, (Easing and Easing.Linear) or 0, CFG.POLL_SEC or 0.05)
    end)
    if not ok then
        print("[CallYourName UI] SetCameraRotTransformTo 失败：" .. tostring(ret))
    end
end

-- SetCameraPosTransformTo 传的是世界坐标（传小偏移会把镜头送到世界原点附近）；
-- 但镜头必须始终锚定在玩家附近，否则玩家没跟拍时镜头会飞进未加载区块。
local function setCameraPos(pid, x, y, z)
    local pos = { x = x, y = y, z = z }
    local ok, ret = pcall(function()
        return Player:SetCameraPosTransformTo(pid, pos, (Easing and Easing.Linear) or 0, CFG.POLL_SEC or 0.05)
    end)
    if not ok then
        print("[CallYourName UI] SetCameraPosTransformTo 失败：" .. tostring(ret))
    end
end

-- 取玩家当前世界坐标；取不到时返回 nil
local function getPlayerPos(pid)
    local px, py, pz
    local ok = SafeCall("GetPositionCam", function()
        px, py, pz = Actor:GetPosition(pid)
    end)
    if ok and px and py and pz then return px, py, pz end
    return nil
end

-- 播放开始：锁定玩家视角、摄像机默认面朝东水平朝前看
local function lockCamera(pid)
    if not CFG.cameraOn or not pid or cameraLocked then return end
    cameraLocked = true
    cameraJustLocked = true
    local noTurn = CameraRotate and CameraRotate.NoTurn
    if noTurn ~= nil then
        SafeCall("SetCameraRotModeLock", function()
            Player:SetCameraRotMode(pid, noTurn)
        end)
    end
    local eastYaw = cameraEastYaw()
    setCameraRot(pid, eastYaw, 0)
    camYawLast = eastYaw
    camPitchLast = 0
    -- 初始镜头放在玩家附近（玩家若还没被寻路拉回起点，也不会把镜头甩到远处）
    local px, py, pz = getPlayerPos(pid)
    local _, pathY = pathPos(0)
    if not px then px, _, pz = pathPos(0) end
    setCameraPos(pid, px - CFG.cameraBack, pathY + CFG.cameraUp, pz)
    camClock = 0
    camEnergy = 0
    camFovLast = CFG.cameraBaseFov
    camShakeCooldown = 0
end

-- 音乐结束/停止：解除视角锁定并恢复默认摄像机
local function unlockCamera(pid)
    if not cameraLocked then return end
    cameraLocked = false
    cameraJustLocked = false
    if not pid then return end
    local allDir = CameraRotate and CameraRotate.AllDir
    if allDir ~= nil then
        SafeCall("SetCameraRotModeUnlock", function()
            Player:SetCameraRotMode(pid, allDir)
        end)
    end
    SafeCall("ResetCamera", function()
        Player:ResetCameraAttr(pid)
    end)
end

local function updateCamera(pid)
    if not CFG.cameraOn or not pid or not cameraLocked then return end
    local step = CFG.POLL_SEC or 0.05
    camClock = camClock + step
    local tick = pilotTick > 0 and pilotTick or curTick
    local targetE = active and energyAt(tick) or 0
    camEnergy = camEnergy + (targetE - camEnergy) * 0.12
    local e = camEnergy

    -- 摄像机位置：锚定在玩家当前世界坐标附近（后方/上方），随音乐能量拉远、升高、左右漂移；
    -- 高度使用路径点高度，避免玩家站在地面时镜头钻到地下。
    local back = CFG.cameraBack + CFG.cameraBackZoom * e
    local up = CFG.cameraUp + CFG.cameraUpZoom * e
    local sideAmp = CFG.cameraSideAmp + (CFG.cameraClimaxSideAmp - CFG.cameraSideAmp) * e
    local side = 0
    local bob = 0
    if not cameraJustLocked then
        side = math.sin(camClock * (0.45 + 1.0 * e)) * sideAmp
        bob = math.sin(camClock * (0.8 + 1.2 * e)) * (0.3 + 0.8 * e)
    end
    local ppx, _, ppz = getPlayerPos(pid)
    local pathX, pathY, pathZ = pathPos(tick)
    if not ppx then ppx, ppz = pathX, pathZ end
    setCameraPos(pid, ppx - back, pathY + up + bob, ppz + side)

    -- 摄像机角度：默认朝东水平，随能量摆动并逐渐俯视
    local yaw = cameraEastYaw()
    local pitch = 0
    if not cameraJustLocked then
        local swayAmp = CFG.cameraSwayYaw + (CFG.cameraClimaxSway - CFG.cameraSwayYaw) * e
        yaw = yaw + math.sin(camClock * (0.5 + 1.1 * e)) * swayAmp
        -- pitch 正值为向下俯视
        pitch = CFG.cameraClimaxPitch * e
            + math.sin(camClock * (0.8 + 1.4 * e)) * (0.4 + 1.2 * e)
    end
    cameraJustLocked = false
    -- 只在目标角度变化超过阈值时才更新，避免每帧重复插值叠加
    if (not camYawLast) or (not camPitchLast)
        or math.abs(yaw - camYawLast) >= 0.3 or math.abs(pitch - camPitchLast) >= 0.3 then
        camYawLast = yaw
        camPitchLast = pitch
        setCameraRot(pid, yaw, pitch)
    end

    local targetFov = CFG.cameraBaseFov - CFG.cameraZoomFov * e
    if (not camFovLast) or math.abs(targetFov - camFovLast) >= 1.5 then
        camFovLast = targetFov
        SafeCall("SetCameraFov", function()
            Player:SetCameraFovTransformTo(pid, targetFov, (Easing and Easing.Linear) or 0, 0.6)
        end)
    end

    camShakeCooldown = camShakeCooldown - step
    if e > 0.7 and camShakeCooldown <= 0 then
        camShakeCooldown = 2.5 + (1 - e) * 2
        local power = CFG.cameraShakeMin + (CFG.cameraShakeMax - CFG.cameraShakeMin) * e
        SafeCall("ShakeCamera", function()
            Player:ShakeCamera(pid, power, 0.35)
        end)
    end
end

-- ======================== 自动寻路：强制沿主旋律轨迹飞 ========================
local function updateAutoPilot(pid)
    if not CFG.autoPilot or not pid then return end
    ensureFlying(pid)
    if not active then return end
    local px, py, pz = pathPos(pilotTick > 0 and pilotTick or curTick)
    SafeCall("SetPosition", function()
        Actor:SetPosition(pid, px, py, pz)
    end)
    -- 诊断：连续 1 秒玩家位置都没被移动，说明 UI 内脚本环境限制了 Actor:SetPosition
    if not autopilotWarned then
        autopilotCheckCount = autopilotCheckCount + 1
        if autopilotCheckCount >= 20 then
            autopilotCheckCount = 0
            local ax, ay, az = getPlayerPos(pid)
            if ax then
                local dx, dy, dz = ax - px, ay - py, az - pz
                if dx * dx + dy * dy + dz * dz > 64 then
                    autopilotWarned = true
                    debugMsg("自动寻路未生效：玩家位置未被移动（Actor:SetPosition 可能受限）")
                end
            end
        end
    end
    if circuitEnded then return end
    speedCounter = speedCounter + 1
    if speedCounter >= 4 then
        speedCounter = 0
        local spd = pathSpeed(pilotTick > 0 and pilotTick or curTick)
        if spd < CFG.minFlySpeed then spd = CFG.minFlySpeed end
        if spd > CFG.maxFlySpeed then spd = CFG.maxFlySpeed end
        if math.abs(spd - lastSpeedSent) >= 1 then
            lastSpeedSent = spd
            setMoveSpeed(pid, spd)
        end
    end
end

-- ======================== 电路开关（415） ========================
local function switchPos()
    return circuitRelToWorld(CFG.originX, CFG.originY, CFG.originZ, CFG.circuitDir,
        SWITCH_Z, SWITCH_SIDE, SWITCH_DY)
end

local function powerOn(pid)
    local x, y, z = switchPos()
    local ok = false
    SafeCall("SetBlockAll", function()
        ok = Block:SetBlockAll(x, y, z, CFG.SWITCH_ID, 0)
    end)
    if not ok then
        SafeCall("Chat", function()
            Chat:SendSystemMsg("[CallYourName UI] 开关位写入失败：请靠近电路起点后重试")
        end)
    end
    return ok
end

local function powerOff(pid)
    local x, y, z = switchPos()
    SafeCall("DestroyBlock", function()
        Block:DestroyBlock(x, y, z, false)
    end)
end

-- ======================== 人声播放 ========================
-- 资源 ID 兼容数字与字符串（形如 "s_..."），0/""/nil 视为未配置
local function hasVocal()
    local id = CFG.VOCAL_MUSIC_ID
    if id == nil or id == 0 or id == "" then return false end
    return true
end

local function tryPlayMusic(pid, id)
    local ok, ret = pcall(function()
        return Player:PlayMusic(pid, id, CFG.VOCAL_VOLUME, CFG.VOCAL_PITCH, CFG.VOCAL_LOOP)
    end)
    if not ok then return false, tostring(ret) end
    if ret == false then return false, "接口返回 false" end
    return true, nil
end

local function cancelVocalPending()
    vocalPendingPolls = 0
    vocalPendingPid = nil
end

local function startVocalNow(pid)
    if not vocalOn then return end
    if not hasVocal() then
        debugMsg("人声未配置（VOCAL_MUSIC_ID=0），只播放电路")
        return
    end
    if not pid then
        debugMsg("人声播放失败：取不到玩家ID")
        return
    end
    local id = CFG.VOCAL_MUSIC_ID
    -- 依次尝试：原始ID -> 去掉前缀后的数字字符串 -> 数字ID（兼容接口 musicid 为 number 的情况）
    local candidates = { id }
    if type(id) == "string" then
        local digits = string.match(id, "(%d+)$")
        if digits and digits ~= id then
            candidates[#candidates + 1] = digits
            local num = tonumber(digits)
            if num ~= nil then candidates[#candidates + 1] = num end
        end
    end
    local ok, err = false, nil
    for i = 1, #candidates do
        local cid = candidates[i]
        local okTry, errTry = tryPlayMusic(pid, cid)
        if okTry then
            ok, err = true, nil
            vocalPlayedId = cid
            if i > 1 then
                debugMsg("人声使用备用ID播放成功：" .. tostring(cid))
            end
            break
        else
            if err == nil then err = tostring(errTry) else err = err .. "；" .. tostring(errTry) end
        end
    end
    if ok then
        vocalStarted = true
        debugMsg("人声已开始播放（ID=" .. tostring(id) .. "，延迟 "
            .. string.format("%.2f", CFG.VOCAL_START_DELAY_SEC or 0) .. "s）")
    else
        debugMsg("人声播放失败：" .. tostring(err) .. "（ID=" .. tostring(id) .. "）")
    end
end

-- 按配置延迟启动人声，避免人声比电路音乐快
local function startVocal(pid)
    if not vocalOn then return end
    if not hasVocal() then
        debugMsg("人声未配置（VOCAL_MUSIC_ID=0），只播放电路")
        return
    end
    if not pid then
        debugMsg("人声播放失败：取不到玩家ID")
        return
    end
    local delay = CFG.VOCAL_START_DELAY_SEC or 0
    if delay > 0 then
        vocalPendingPid = pid
        vocalPendingPolls = math.max(1, math.ceil(delay / (CFG.POLL_SEC or 0.05)))
    else
        cancelVocalPending()
        startVocalNow(pid)
    end
end

local function stopVocal(pid)
    cancelVocalPending()
    if not hasVocal() then vocalStarted = false return end
    if not pid then vocalStarted = false return end
    local stopId = vocalPlayedId or CFG.VOCAL_MUSIC_ID
    SafeCall("StopMusic", function()
        Player:StopMusic(pid, stopId)
    end)
    vocalStarted = false
    vocalPlayedId = nil
end

-- ======================== 播放总控 ========================
local function resetProbe()
    probeIdx = 0
    curTick = 1
    active = false
    shownIdx = -2
    circuitEnded = false
    pilotTick = 0
    pilotActive = false
    lastSpeedSent = -1
    speedCounter = 0
    probeInvalidPolls = 0
end

local function startAll(pid)
    activePlayer = pid
    resetProbe()
    stopGuardPolls = 0
    vocalOn = true          -- 每次开始播放默认带人声，避免之前误点人声开关后一直没声
    cancelVocalPending()
    playing = true
    local ok = powerOn(pid)
    debugMsg("开始播放：415放置" .. (ok and "成功" or "失败"))
    if ok then
        setBoost(pid, true)
        ensureFlying(pid)
        lockCamera(pid)
    end
    startVocal(pid)
    if pid then renderLyric(pid, 0) shownIdx = 0 end
end

local function stopAll(pid)
    activePlayer = pid
    playing = false
    powerOff(pid)
    stopVocal(pid)
    restoreBoost()
    resetProbe()
    stopGuardPolls = 2
    unlockCamera(pid)
    debugMsg("已停止播放")
    if pid then renderLyric(pid, 0) shownIdx = 0 end
end

-- ======================== 歌词/电路进度探测 ========================
local function probePowered(p)
    local x, y, z = circuitRelToWorld(CFG.originX, CFG.originY, CFG.originZ, CFG.circuitDir,
        p.z, p.side, p.dy)
    local id = 0
    SafeCall("GetBlockID", function()
        id = Block:GetBlockID(x, y, z)
    end)
    return id == 703
end

local function pollCircuit(pilotPid)
    if #PROBES == 0 then return end

    -- 刚停止后的短暂保护：等电路余电散掉，避免把残余 703 当成重新播放
    if stopGuardPolls > 0 then
        stopGuardPolls = stopGuardPolls - 1
        if not probePowered(PROBES[1]) then stopGuardPolls = 0 end
        return
    end

    -- 当前进度点失效（415 被移除/断电）：连续 1 秒读不到 703 才归零，
    -- 避免区块瞬时未加载导致误判停播、把人声也停掉
    if probeIdx > 0 and not probePowered(PROBES[probeIdx]) then
        probeInvalidPolls = probeInvalidPolls + 1
        if probeInvalidPolls < 20 then return end
        probeInvalidPolls = 0
        local wasPlaying = playing
        resetProbe()
        if wasPlaying then
            playing = false
            stopVocal(activePlayer or pilotPid)
            restoreBoost()
            unlockCamera(activePlayer or pilotPid)
        end
        if uiPlayer then renderLyric(uiPlayer, 0); shownIdx = 0 end
    else
        probeInvalidPolls = 0
    end

    local idx = probeIdx + 1
    local changed = false
    while idx <= #PROBES do
        local p = PROBES[idx]
        if probePowered(p) then
            curTick = p.tick
            active = true
            changed = true
            idx = idx + 1
        else
            break
        end
    end
    probeIdx = idx - 1
    if active then
        playing = true
        if probeIdx >= #PROBES then
            if not circuitEnded then
                circuitEnded = true
                pilotTick = END_TICK
                pilotActive = true
                -- 音乐结束：解除视角锁定，恢复玩家自由视角
                unlockCamera(activePlayer or pilotPid)
            end
        elseif changed or not pilotActive then
            pilotTick = curTick
            pilotActive = true
        else
            -- 探测点之间按主循环周期平滑推进，避免位置一跳一跳
            pilotTick = pilotTick + (CFG.POLL_SEC or 0.05) * 10
            local np = PROBES[probeIdx + 1]
            if np and pilotTick > np.tick then pilotTick = np.tick end
        end
        -- 兼容外部（如 2.0 输入 y）启动电路：通电后也临时给玩家飞行+加速
        if not circuitEnded and not boostedPid and pilotPid then
            setBoost(pilotPid, true)
        end
        if uiPlayer then refreshLyric(uiPlayer) end
    end
end

-- ======================== 事件入口 ========================
function Script:OnStart()
    self:AddTriggerEvent(TriggerEvent.UIShow, self.OnUIShow)
    self:AddTriggerEvent(TriggerEvent.UIHide, self.OnUIHide)
    self:AddTriggerEvent(TriggerEvent.UIButtonClick, self.OnUIButtonClick)
    pollTask = self:DoPeriodicTask(self.OnPoll, CFG.POLL_SEC)
    print("[CallYourName UI] 界面脚本已加载")
end

-- 兼容两种回调约定：引擎可能传 (self, event) 或只传 (event)
local function normalizeEvent(self, event)
    if event == nil and type(self) == "table" and self.eventobjid ~= nil then
        return self
    end
    return event
end

function Script:OnUIShow(event)
    event = normalizeEvent(self, event)
    if type(event) ~= "table" then return end
    local pid = resolvePid(event)
    uiPlayer = pid
    activePlayer = pid
    if CFG.autoPilot then ensureFlying(pid) end
    if CFG.UI_ID ~= '' and CFG.UI_EN ~= '' and CFG.UI_ZH ~= '' then
        SafeCall("ShowElement", function() CustomUI:ShowElement(pid, CFG.UI_ID, CFG.UI_EN) end)
        SafeCall("ShowElement", function() CustomUI:ShowElement(pid, CFG.UI_ID, CFG.UI_ZH) end)
    end
    shownIdx = -2
    if active then
        refreshLyric(pid)
    else
        renderLyric(pid, 0)
        shownIdx = 0
    end
end

function Script:OnUIHide(event)
    event = normalizeEvent(self, event)
    -- 关界面不停止播放/寻路，只停止向该玩家刷新歌词文本；下次打开会重新同步
    uiPlayer = nil
end

function Script:OnPoll()
    local pid = uiPlayer or activePlayer
    if not pid then pid = resolvePid(nil) end
    if not pid then return end
    activePlayer = pid

    -- 人声延迟启动倒计时
    if vocalPendingPolls > 0 then
        vocalPendingPolls = vocalPendingPolls - 1
        if vocalPendingPolls == 0 and vocalPendingPid then
            local vp = vocalPendingPid
            vocalPendingPid = nil
            if playing and vocalOn then startVocalNow(vp) end
        end
    end

    pollCircuit(pid)
    if CFG.autoPilot then updateAutoPilot(pid) end
    if active and not circuitEnded then updateCamera(pid) end
end

function Script:OnUIButtonClick(event)
    event = normalizeEvent(self, event)
    if type(event) ~= "table" then return end
    local pid = resolvePid(event)
    if not pid then
        debugMsg("按钮点击但取不到玩家ID")
        return
    end
    uiPlayer = pid
    activePlayer = pid
    if CFG.autoPilot then ensureFlying(pid) end
    local elem = event.uielement
    debugMsg("点击元件：" .. tostring(elem))

    if CFG.BTN_PLAY ~= '' and elem == CFG.BTN_PLAY then
        if playing then
            stopAll(pid)
        else
            startAll(pid)
        end
    elseif CFG.BTN_VOCAL ~= '' and elem == CFG.BTN_VOCAL then
        vocalOn = not vocalOn
        if vocalOn then
            if playing then startVocal(pid) end
        else
            stopVocal(pid)
        end
    end
end

return Script

--[[
==========================================================================================
 已知边界与风险（交付前必读）
==========================================================================================
 1. 【必须核对】BTN_PLAY / BTN_VOCAL 留空时点击按钮无反应；UI_ID/UI_EN/UI_ZH 必须与
    3.0 界面里实际元件 ID 一致，否则歌词不显示（不报错）。
 2. 【必须核对】originX/Y/Z + circuitDir 必须与 2.0 生成电路时按 r 打印的完全一致，
    否则 415 放错位置，歌词探测点也会全部读不到 703（永远停在歌名/歌手）。
 3. VOCAL_MUSIC_ID 为 0 或 "" 时不会播人声，但电路音乐照常播放。人声资源需先在 3.0 导入音乐。
 4. 歌词探测依赖主旋律链区块已加载；玩家离电路过远时 GetBlockID 可能返回 0，
    歌词会停在最后一句，靠近后恢复（与 2.0 同一边界）。
 5. 电路播到曲尾后 415 仍在原位，按钮第一次点击为「停止」（拆 415 + 停人声），
    第二次点击才重新开始。
 6. 自动寻路依赖 Actor:SetPosition 每 0.05 秒定位玩家；若 3.0 界面内脚本环境禁止
    该接口，需把整份脚本改挂到世界脚本。玩家会强制跟拍，无法自由飞行。
 7. 运镜依赖 Player:SetCameraPosTransformTo（世界坐标，锚定在玩家附近）/
    SetCameraRotTransformTo（绝对角度 {x=偏航, y=俯仰, z=翻滚}，不要用 RotateCamera
    逐帧调用，否则会不断累加旋转导致转圈）/ SetCameraFovTransformTo / ShakeCamera /
    SetCameraRotMode(CameraRotate.NoTurn/AllDir) / ResetCameraAttr；
    角度按官方约定：yaw 正北=0、由北向东为正（正东=90），pitch 正值向下、0=水平。
    cameraOn 默认 false：已关闭全部摄像机接口调用，只保留自动寻路、飞行加速、歌词与人声。
 8. 歌词时间按根目录「人声·原声.wav」校正；若导入的是其他剪辑版人声，需要重校
    LYRIC 时间。人声偏快/偏慢时调 VOCAL_START_DELAY_SEC（当前 0.05 秒）。
==========================================================================================
]]
