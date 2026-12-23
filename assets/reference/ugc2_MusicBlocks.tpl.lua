-- ============================================================
-- 歌曲名 ｜ 迷你世界创作工具 2.0 ｜ 每行横向延时器链
-- ------------------------------------------------------------
-- 用法：把本文件整个粘进 2.0 脚本编辑器 → 转运行模式 → 对着地面瞄准
--       → 聊天框输入 g 启动 → 之后每 CFG.AUTO_SEC 秒自动铺 1 段
-- 为什么分段：远端区块还没加载就会静默失败，所以每段只铺几列，
--       铺之前先传送过去，铺完再抽样回读校验。
-- 方块规则全部取自开源项目 OWALabuy/MiniWorldMusicTool v1.13.1 实测逻辑：
--   音调方块 690低/691中/692高，data 0..11 = 音高
--   乐器方块 693鼓/694电子/695综合，data 0..7，必须放在音调方块正上方
--   倍低音：音调方块 690，上方 694 data 0，data d 代表半音 d-12
--   倍高音：音调方块 692，上方 695 data 7，data d 代表半音 36+d
-- 布局（时间轴沿玩家朝向，每列 = 0.1 秒 = 1 根默认档延时器）：
--   6 组乐器（主旋律/鼓/贝斯/和弦/吉他/其它）放在时间轴两侧不同距离处
--   每组内一行一条 702 延时器链，沿时间轴铺开；音调层 = oy + dy，乐器层 = oy + dy + 1
--   距离越远音量越小：改 GROUPS 里的 side / dy 即可调各组音量（见布局段注释）
--   电源：所有组的链首在起点前并到一条电源总线，总线接预留开关位的 415 星能块
--   输入 y：在预留开关位生成 415 星能块启动整首曲子（歌词/粒子/人声由 3.0 脚本负责）
--   串电风险：各组侧向列互不重叠且至少空 1 列；组内邻行用延时器隔开
-- ============================================================

--@@BLOCKS@@
--@@CIRCUIT@@

-- ======================== 可调配置 ========================
local CFG = {
    -- 音色：乐器方块 695「综合」的 data 0..7
    -- 【待确认】源码只核实了倍低音=694/0、倍高音=695/7 两处，其余 data→乐器
    -- 的对应关系仓库未给出。改这里的数字即可换音色，不用动其它代码。
    INSTR_ID      = 695,
    TIMBRE_BASS   = 0,
    TIMBRE_CHORD  = 1,
    TIMBRE_VOICE  = 2,
    TIMBRE_GUITAR = 3,
    TIMBRE_OTHER  = 4,
    TIMBRE_LOW    = 0,      -- 倍低音区 694 的 data，源码固定 0
    TIMBRE_HIGH   = 7,      -- 倍高音区 695 的 data，源码固定 7
    -- 鼓轨：693 的 data。【待确认】源码未给出 data→鼓件的对应表
    DRUM_ID   = 693,
    DRUM_DATA = { 0, 1, 2 },      -- 下标 1/2/3 = 底鼓/军鼓/镲

    SEG       = 8,          -- 每段多少列（1 列 = 0.1 秒 = 1 格）
    AUTO_SEC  = 2,          -- 自动生成间隔（秒），电脑卡就调大
    FOLLOW    = true,       -- 每段开始把玩家带到该段上空，保证区块已加载
    VIEW_UP   = 12,         -- 跟随点比地面高多少格
    FLY_ON    = true,       -- 进游戏自动切飞行（跟随传送时不会摔死）
    SPEED     = 30,         -- 移动/奔跑速度（游戏默认 10），飞行速度跟它走
    RETRY     = 3,          -- 全部段跑完后，对失败段最多再重试几轮

    -- ---------- 电路层 ----------
    -- 702 = 老版延时器，data = 档位组*4 + 朝向索引
    --   档位组：0=0.1s 1=0.2s 2=0.3s 3=0.4s（实测：右键依次切 0.1/0.2/0.3/0.4）
    --   朝向索引：0东 1西 2北 3南（实测，已按玩家朝向自动换算）
    -- 706 = 老版电线，无朝向，data 固定 0，延迟 0，只用来填满音符之间的空位
    DELAY_ID    = 702,
    WIRE_ID     = 706,      -- 蓝色星能线
    WIRE2_ID    = 1009,     -- 红色星能线（与蓝线互不串电，相邻列交替使用）
    WIRE_DATA   = 0,
    POWER_RAIL  = true,     -- 所有组链首在起点前用电源总线并到同一个开关
    SWITCH_ID   = 415,      -- 415 星能块：输入 y 时生成在预留开关位，给总线供电
    SWITCH_DATA = 0,
    CIRCUIT     = true,

    -- ---------- 主旋律增强 ----------
    MELODY_UP   = 0,        -- 主旋律(通道6)升高八度，0=不升（现在靠距离突出主旋律）

    -- ---------- 进游戏送的备件 ----------
    KIT_ITEMS  = { 702, 706 },   -- 老版延时器 + 老版电线
    KIT_STACK  = 64,             -- 一组 64 个
    KIT_GROUPS = 3,              -- 送几组
}

local function timbreOf(ch)
    if ch == 4 then return CFG.TIMBRE_BASS end
    if ch == 5 then return CFG.TIMBRE_CHORD end
    if ch == 6 then return CFG.TIMBRE_VOICE end
    if ch == 7 then return CFG.TIMBRE_GUITAR end
    return CFG.TIMBRE_OTHER
end

-- ======================== 生成状态 ========================
local S = {
    seg = 1,                -- 下一个要铺的段号（1..SEG_COUNT）
    ox = nil, oy = nil, oz = nil,
    auto = false,           -- 是否自动推进
    fail = {},              -- 写入失败的段号
    pending = nil,          -- 已传送过去、等下一轮铺的段号
    blocks = 0,
    uin = nil,              -- 发起生成的玩家（Game.RunTime 不带 eventobjid）
    dx = 1, dz = 0,         -- 时间轴方向（玩家朝向）
    px = 0, pz = 1,         -- 侧向（音符所在侧）= 时间轴逆时针 90°
    dir = 1,                -- 朝向编码：0西 1东 2南 3北
}

local function msg(text, UIN)
    Chat:sendSystemMsg(text, UIN)
end

-- ======================== 玩家姿态 ========================
local function setFly(UIN, on)
    Player:changPlayerMoveType(UIN, on and 1 or 0)
end

local function setSpeed(UIN, n)
    Player:setAttr(UIN, PLAYERATTR.WALK_SPEED, n)
    Player:setAttr(UIN, PLAYERATTR.RUN_SPEED, n)
end

-- 格坐标 (cx=时间轴列号, r=侧向偏移) -> 世界坐标
local function WX(cx, r) return S.ox + cx * S.dx + r * S.px end
local function WZ(cx, r) return S.oz + cx * S.dz + r * S.pz end

-- 设定朝向：只决定生成方向，方块本身无朝向
local function applyDir(d)
    S.dir = d
    if d == 0 then S.dx, S.dz = -1, 0
    elseif d == 1 then S.dx, S.dz = 1, 0
    elseif d == 2 then S.dx, S.dz = 0, -1   -- 南 = -Z
    else S.dx, S.dz = 0, 1 end             -- 北 = +Z
    S.px, S.pz = -S.dz, S.dx
    return S.dir
end

-- 延时器 data 换算（实测：data = 档位组*4 + 朝向索引）
-- 朝向索引 0东 1西 2北 3南；本脚本朝向编码 0西 1东 2南 3北
local DIR_IDX = { [0] = 1, [1] = 0, [2] = 3, [3] = 2 }
local function delayData(tier)
    return (tier or 0) * 4 + (DIR_IDX[S.dir] or 0)
end

local SEG_Z = {}
local function followTo(UIN, s)
    if not CFG.FOLLOW then return end
    local zr = SEG_Z[s]
    local z
    if zr then
        z = math.floor((zr[1] + zr[2]) / 2)
    else
        local c0 = (s - 1) * CFG.SEG
        local c1 = c0 + CFG.SEG - 1
        if c1 > Blocks.COLS - 1 then c1 = Blocks.COLS - 1 end
        z = math.floor((c0 + c1) / 2)
    end
    Actor:setPosition(UIN, WX(z, 0), S.oy + CFG.VIEW_UP, WZ(z, 0))
end

local function resetOrigin(UIN)
    local result, x, y, z = Player:getAimPos(UIN)
    if not x then
        msg('[生成器] 准星没有指向方块，请对着地面/方块再试', UIN)
        return false
    end
    S.ox, S.oy, S.oz = math.floor(x), math.floor(y), math.floor(z)
    local ok, fx, fy, fz = Actor:getFaceDirection(UIN)
    fx, fz = fx or 0, fz or 0
    local d
    if math.abs(fx) >= math.abs(fz) then
        d = (fx >= 0) and 1 or 0
    else
        d = (fz >= 0) and 3 or 2   -- +Z 是北
    end
    applyDir(d)
    msg(string.format('[生成器] 原点 (%d,%d,%d) 朝向 dir=%d，共 %d 段',
        S.ox, S.oy, S.oz, S.dir, SEG_COUNT), UIN)
    return true
end

-- 生成段 -> 待铺清单：按物理 z 分窗，每个窗口内所有分支的方块一起生成
-- 传送点 = 该窗口中心，先传送预加载、下一轮再铺，传送距离 = 生成距离
local SEG_PLACE, SEG_NOTE_PREFIX = {}, {}
local SEG_ZSTEP = 6
do
    local zmin, zmax = 1e9, -1e9
    for i = 1, #PLACE do
        local z = PLACE[i].z
        if z < zmin then zmin = z end
        if z > zmax then zmax = z end
    end
    SEG_COUNT = math.floor((zmax - zmin) / SEG_ZSTEP) + 1
    for s = 1, SEG_COUNT do
        local z0 = zmin + (s - 1) * SEG_ZSTEP
        SEG_Z[s] = { z0, z0 + SEG_ZSTEP - 1 }
    end
    for i = 1, #PLACE do
        local e = PLACE[i]
        local s = math.floor((e.z - zmin) / SEG_ZSTEP) + 1
        local t = SEG_PLACE[s]
        if not t then t = {}; SEG_PLACE[s] = t end
        t[#t + 1] = e
    end
    SEG_NOTE_PREFIX = {}
    local acc = 0
    for s = 1, SEG_COUNT do
        local list = SEG_PLACE[s] or {}
        for i = 1, #list do
            if list[i].note then acc = acc + 1 end
        end
        SEG_NOTE_PREFIX[s] = acc
    end
end

local function placeEntry(e)
    local s, z = e.side, e.z
    local x, wz = WX(z, s), WZ(z, s)
    local y = S.oy + (e.dy or 0)
    if e.note then
        local chunk = EV[e.ev]
        local pitch = MPITCH[e.ev] or dec36(chunk, 4, 2)
        local ch = B36[string.sub(chunk, 6, 6)] or 0
        if ch == 6 and CFG.MELODY_UP and CFG.MELODY_UP ~= 0 then
            local np = pitch + CFG.MELODY_UP
            if np <= 47 then pitch = np end
        end
        local ok
        if ch <= 3 then
            ok = (Block:setBlockAll(x, y, wz, ID.DRUM, CFG.DRUM_DATA[ch] or 0) == 0)
        else
            local toneId, toneData, insId, insData
            if pitch <= 11 then
                toneId, toneData = ID.TONE_LOW, pitch
                insId,  insData  = ID.ELEC, CFG.TIMBRE_LOW
            elseif pitch <= 23 then
                toneId, toneData = ID.TONE_LOW, pitch - 12
                insId,  insData  = CFG.INSTR_ID, timbreOf(ch)
            elseif pitch <= 35 then
                toneId, toneData = ID.TONE_MID, pitch - 24
                insId,  insData  = CFG.INSTR_ID, timbreOf(ch)
            elseif pitch <= 47 then
                toneId, toneData = ID.TONE_HIGH, pitch - 36
                insId,  insData  = CFG.INSTR_ID, timbreOf(ch)
            else
                toneId, toneData = ID.TONE_HIGH, pitch - 48
                insId,  insData  = ID.SYNTH, CFG.TIMBRE_HIGH
            end
            local a = Block:setBlockAll(x, y + 1, wz, insId, insData)
            local b = Block:setBlockAll(x, y, wz, toneId, toneData)
            ok = (a == 0) and (b == 0)
        end
        S.blocks = S.blocks + 1
        S.notes = (S.notes or 0) + 1
        return ok
    elseif e.id == ID.DELAY then
        local dd
        if e.busdir then
            local vx, vz = S.px * e.busdir, S.pz * e.busdir
            local code
            if vx > 0 then code = 1
            elseif vx < 0 then code = 0
            elseif vz > 0 then code = 3
            else code = 2 end
            dd = (e.tier or 0) * 4 + (DIR_IDX[code] or 0)
        else
            dd = delayData(e.tier)
        end
        return Block:setBlockAll(x, y, wz, ID.DELAY, dd) == 0
    else
        return Block:setBlockAll(x, y, wz, ID.WIRE, CFG.WIRE_DATA) == 0
    end
end

local function buildPowerRail(UIN)
    local x, z = WX(SWITCH_Z, SWITCH_SIDE), WZ(SWITCH_Z, SWITCH_SIDE)
    local y = S.oy + SWITCH_DY
    msg('[生成器] 开关位（' .. CFG.SWITCH_ID .. ' 星能块）在 x=' .. x .. ', y=' .. y ..
        ', z=' .. z .. '，输入 y 在此生成 415 启动电路', UIN)
end

local function placeSwitch(UIN)
    if not S.ox then
        if not resetOrigin(UIN) then return false end
    end
    local x, z = WX(SWITCH_Z, SWITCH_SIDE), WZ(SWITCH_Z, SWITCH_SIDE)
    local y = S.oy + SWITCH_DY
    local ok = (Block:setBlockAll(x, y, z, CFG.SWITCH_ID, CFG.SWITCH_DATA) == 0)
    if ok then
        msg(string.format('[生成器] 已在开关位 (%d,%d,%d) 生成 %d 星能块，电路启动', x, y, z, CFG.SWITCH_ID), UIN)
    else
        msg('[生成器] 开关位写入失败，请靠近后重试', UIN)
    end
    return ok
end

local function followToZ(UIN, z)
    if not CFG.FOLLOW then return end
    Actor:setPosition(UIN, WX(z, 0), S.oy + CFG.VIEW_UP, WZ(z, 0))
end

local function runSegment(UIN, s, skipTeleport)
    local list = SEG_PLACE[s]
    if not list then return 0, false end
    if not skipTeleport then
        local zr = SEG_Z[s]
        if zr then followToZ(UIN, math.floor((zr[1] + zr[2]) / 2)) end
    end
    local bad = false
    for i = 1, #list do
        if not placeEntry(list[i]) then bad = true end
    end
    if not bad then
        local step = math.max(1, math.floor(#list / 8))
        local i = 1
        while i <= #list do
            local e = list[i]
            if e.note then
                local r, id = Block:getBlockID(WX(e.z, e.side), S.oy + (e.dy or 0), WZ(e.z, e.side))
                if r ~= 0 then bad = true break end
            end
            i = i + step
        end
    end
    return #list, bad
end

local function report(UIN)
    msg(string.format('[生成器] 第 %d / %d 段，已铺 %d / %d 个音符',
        S.seg - 1, SEG_COUNT, SEG_NOTE_PREFIX[S.seg - 1] or 0, #EV), UIN)
end

local function clearAll(UIN)
    local done = S.seg - 1
    for s = 1, done do
        local list = SEG_PLACE[s] or {}
        for i = 1, #list do
            local e = list[i]
            local x, wz = WX(e.z, e.side), WZ(e.z, e.side)
            local y = S.oy + (e.dy or 0)
            if e.note then
                Block:destroyBlock(x, y, wz, false)
                Block:destroyBlock(x, y + 1, wz, false)
            else
                Block:destroyBlock(x, y, wz, false)
            end
        end
    end
    if S.ox then
        Block:destroyBlock(WX(SWITCH_Z, SWITCH_SIDE), S.oy + SWITCH_DY, WZ(SWITCH_Z, SWITCH_SIDE), false)
    end
    S.seg, S.blocks, S.notes, S.fail, S.pending = 1, 0, 0, {}, nil
    msg(string.format('[生成器] 已清除前 %d 段的音符和电路，开关位已清空，进度归零', done), UIN)
end

local function help(UIN)
    msg('[生成器] g=开始/继续  p=暂停+进度  g0=一口气铺完  c=清空', UIN)
    msg('[生成器] r=重锚原点  d=切朝向  f=跟随  t=测试台  i=领备件  y=在开关位生成415启动电路  h=帮助', UIN)
end

-- 送备件：老版延时器 + 电线 各 KIT_GROUPS 组
local function giveKit(UIN)
    local n = CFG.KIT_STACK * CFG.KIT_GROUPS
    for i = 1, #CFG.KIT_ITEMS do
        Player:gainItems(UIN, CFG.KIT_ITEMS[i], n, 2)
    end
    msg(string.format('[生成器] 已放入背包：%d × %d 个，%d × %d 个',
        CFG.KIT_ITEMS[1], n, CFG.KIT_ITEMS[2], n), UIN)
end

-- 诊断测试台：3 行并排，每行 电源线 → 延时器 → 音符 → 延时器 → 音符…
-- 行 1/2 的电源线与行 0 的电源线同 z 贴侧面（分叉），验证标注图连接方式
local function testBench(UIN)
    if not S.ox then
        if not resetOrigin(UIN) then return end
    end
    for r = 0, 2 do
        Block:setBlockAll(WX(-1, r), S.oy, WZ(-1, r), ID.WIRE, CFG.WIRE_DATA)
        for c = 0, 3 do
            local zd = c * 2
            local zn = c * 2 + 1
            Block:setBlockAll(WX(zd, r), S.oy, WZ(zd, r), ID.DELAY, delayData(0))
            Block:setBlockAll(WX(zn, r), S.oy + 1, WZ(zn, r), ID.SYNTH, 0)
            Block:setBlockAll(WX(zn, r), S.oy, WZ(zn, r), ID.TONE_MID, 0)
        end
    end
    msg('[测试台] 已铺 3 行并排：每行 电源线→延时器→音符→延时器→音符…，' ..
        '开关接 x=' .. WX(START_COORD, 0) .. ' z=' .. WZ(START_COORD, 0) .. '，每列 3 行应同时响、列间 0.1 秒', UIN)
end

local function advance(UIN)
    if not S.ox then
        if not resetOrigin(UIN) then return end
    end
    if S.pending then
        local _, bad = runSegment(UIN, S.pending, true)
        if bad then S.fail[#S.fail + 1] = S.pending end
        S.pending = nil
    end
    if S.seg > SEG_COUNT then
        S.auto = false
        if #S.fail > 0 then
            msg(string.format('[生成器] 完成，但 %d 段写入失败，输入 g0 重试', #S.fail), UIN)
        else
            msg('[生成器] 全部铺完了。', UIN)
        end
        return
    end
    local nz = SEG_Z[S.seg]
    if nz then followToZ(UIN, math.floor((nz[1] + nz[2]) / 2)) end
    S.pending = S.seg
    S.seg = S.seg + 1
    if S.seg % 5 == 2 or S.seg > SEG_COUNT then report(UIN) end
end

-- ======================== 事件入口 ========================
local function OnInput(event)
    local UIN = event.eventobjid
    S.uin = UIN
    local cmd = string.lower(event.content or '')

    if cmd == 'g' or cmd == '生成' then
        if not S.ox and not resetOrigin(UIN) then return 0 end
        S.auto = true
        msg('[生成器] 开始分段生成，每 ' .. CFG.AUTO_SEC .. ' 秒 1 段。输入 p 暂停。', UIN)
        advance(UIN)
    elseif cmd == 'g0' or cmd == '全' then
        if not S.ox and not resetOrigin(UIN) then return 0 end
        S.auto = false
        while S.seg <= SEG_COUNT do advance(UIN) end
        buildPowerRail(UIN)
        if S.pending then                        -- 收尾：最后一段还没铺
            local _, bad = runSegment(UIN, S.pending)
            if bad then S.fail[#S.fail + 1] = S.pending end
            S.pending = nil
        end
        local round = 0
        while #S.fail > 0 and round < CFG.RETRY do
            round = round + 1
            local back, again = S.fail, {}
            msg(string.format('[生成器] 第 %d 轮重试 %d 段……', round, #back), UIN)
            for i = 1, #back do
                local s = back[i]
                local _, bad = runSegment(UIN, s)
                if bad then again[#again + 1] = s end
            end
            S.fail = again
        end
        report(UIN)
    elseif cmd == 'p' or cmd == '进度' then
        S.auto = false
        report(UIN)
        msg('[生成器] 已暂停', UIN)
    elseif cmd == 'c' or cmd == '清' then
        if not S.ox then
            msg('[生成器] 还没有原点，没法清空', UIN)
        else
            S.auto = false
            clearAll(UIN)
        end
    elseif cmd == 'r' or cmd == '锚' then
        resetOrigin(UIN)
    elseif cmd == 'f' or cmd == '跟随' then
        CFG.FOLLOW = not CFG.FOLLOW
        msg(string.format('[生成器] 跟随传送：%s', CFG.FOLLOW and '开' or '关'), UIN)
    elseif cmd == 'd' or cmd == '朝向' then
        local nd = ((S.dir or 0) + 1) % 4
        applyDir(nd)
        local NAMES = { [0] = '西', [1] = '东', [2] = '南', [3] = '北' }
        msg(string.format('[生成器] 朝向=%s（沿此方向铺时间轴）', NAMES[nd]), UIN)
    elseif cmd == 't' or cmd == '测试' then
        testBench(UIN)
    elseif cmd == 'i' or cmd == '备件' then
        giveKit(UIN)
    elseif cmd == 'y' or cmd == '词' then
        placeSwitch(UIN)
    elseif cmd == 'h' or cmd == '帮' then
        help(UIN)
    end
    return 0
end

-- 自动推进：Game.RunTime 是逐帧触发的，必须靠 event.second 变化去重，
-- 否则一秒内会连推几十段，看起来就像「一起生成」。
local lastSec = nil
local function OnRunTime(event)
    local sec = event.second
    if not sec then return 0 end
    if not S.auto or not S.uin then lastSec = sec; return 0 end
    if sec < (lastSec or -1) then lastSec = -1 end
    if lastSec and (sec - lastSec) < CFG.AUTO_SEC then return 0 end
    lastSec = sec
    advance(S.uin)
    return 0
end

local function OnEnter(event)
    local UIN = event.eventobjid
    S.uin = UIN
    if CFG.FLY_ON then setFly(UIN, true) end
    setSpeed(UIN, CFG.SPEED)
    msg('[生成器] 音符块生成器已加载', UIN)
    msg(string.format('[生成器] %d 列谱面，%d 组合奏共 %d 行，共 %d 段',
        Blocks.COLS, #GROUPS, TOTAL_ROWS, SEG_COUNT), UIN)
    for gi, g in ipairs(GROUPS) do
        msg(string.format('[布局] %s：%d 行，侧向 %d，高度 +%d', g.name, g.rows, g.side, g.dy), UIN)
    end
    if LAYOUT_WARN then msg('[警告] ' .. LAYOUT_WARN, UIN) end
    giveKit(UIN)
    help(UIN)
    return 0
end

ScriptSupportEvent:registerEvent([=[Player.NewInputContent]=], OnInput)
ScriptSupportEvent:registerEvent([=[Game.RunTime]=], OnRunTime)
ScriptSupportEvent:registerEvent([=[Game.AnyPlayer.EnterGame]=], OnEnter)
