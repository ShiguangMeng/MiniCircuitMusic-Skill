-- ============================================================
-- 共享电路布局（2.0 / 3.0 通用参考实现）（build.py 自动注入 2.0 / 3.0 脚本，勿单独运行）
-- 依赖：Blocks.DATA（由 build.py 注入）
-- 产出：ID / EV / ECOL / SEG_COUNT / MPITCH / GROUPS / PLACE /
--       START_COORD / BUS_Z / SWITCH_Z / SWITCH_SIDE / SWITCH_DY / PROBES
-- ============================================================
local ID = {
    TONE_LOW  = 690,
    TONE_MID  = 691,
    TONE_HIGH = 692,
    DRUM      = 693,
    ELEC      = 694,
    SYNTH     = 695,
    DELAY     = 702,
    WIRE      = 706,
    WIRE2     = 1009,
}

-- ======================== 事件解码 ========================
local B36 = {}
do
    local s = '0123456789abcdefghijklmnopqrstuvwxyz'
    for i = 1, #s do B36[string.sub(s, i, i)] = i - 1 end
end

local function dec36(str, from, len)
    local v = 0
    for k = from, from + len - 1 do
        v = v * 36 + (B36[string.sub(str, k, k)] or 0)
    end
    return v
end

-- 数据段按行折行，先削掉空白再按 6 字符切块
local EV = {}
do
    local d = string.gsub(Blocks.DATA or '', '%s', '')
    for k = 1, #d, 6 do EV[#EV + 1] = string.sub(d, k, k + 5) end
end

-- 事件按列递增排列，预扫一遍算出每个事件的绝对列号，
-- 以及「第 s 段最后一个事件的下标」。列号预存是为了让重试可以原地重放。
local ECOL, SEG_END, SEG_COUNT = {}, {}, 0
do
    local col, cur = 0, 0
    SEG_COUNT = math.floor((Blocks.COLS - 1) / 8) + 1
    for k = 1, #EV do
        col = col + dec36(EV[k], 1, 3)
        ECOL[k] = col
        local s = math.floor(col / 8) + 1
        for t = cur + 1, s - 1 do SEG_END[t] = k - 1 end
        cur = s
        SEG_END[s] = k
    end
    for t = cur + 1, SEG_COUNT do SEG_END[t] = #EV end
end

-- 音高修正：迷你世界标准音域只有 3 个八度（半音 0..35，对应音高行 12..47），
-- 行 >47 要用「倍高音」乐器，实机经常发不出声。这里把所有超上限的音按整八度下折
-- 收进标准音域（音名/音程不变，避免与和弦、双音冲突），同 tick 撞音再降一个八度。
local MPITCH = {}
do
    local used = {}
    local hiBy = {}
    for k = 1, #EV do
        local ch = B36[string.sub(EV[k], 6, 6)] or 0
        local p = dec36(EV[k], 4, 2)
        MPITCH[k] = p
        if p > 47 then
            local key = (ECOL[k] + 1) .. '|' .. ch
            local b = hiBy[key]
            if not b then b = {}; hiBy[key] = b end
            b[#b + 1] = k
        else
            used[(ECOL[k] + 1) .. '|' .. ch .. '|' .. p] = true
        end
    end
    for key, list in pairs(hiBy) do
        table.sort(list, function(a, b) return MPITCH[a] > MPITCH[b] end)
        for i = 1, #list do
            local k = list[i]
            local np = MPITCH[k]
            while np > 47 do np = np - 12 end
            while used[key .. '|' .. np] and np - 12 >= -12 do np = np - 12 end
            MPITCH[k] = np
            used[key .. '|' .. np] = true
        end
    end
end


-- ======================== 合奏分组与布局（全局压缩坐标 + 中途分叉） ========================
-- 6 组乐器分布在时间轴两侧不同距离处，所有组共用同一张 tick->坐标 映射，
-- 保证同一时刻各组的音符在时间轴上对齐；每组内部仍是一行一条延时器链。
-- 音量随玩家与音符块的距离衰减：
--   * side 离 0 越远 = 离玩家路径越远 = 该组越轻
--   * dy 越高 = 离地面层玩家越远 = 该组越轻
-- 想让哪组更突出，就把它的 side 往 0 调；改这里即可，不用动其它代码。
-- 注意：侧向列可以复用（像现在这样上下叠），但同侧两组的 dy 至少差 3 格，
--       否则上下相邻会串电；侧向列若离得近且 dy 差 <3 会在进游戏时打印警告。
local GROUPS = {
    -- ch: 通道（1底鼓 2军鼓 3镲 4贝斯 5和弦 6主旋律 7吉他 8其它）
    -- side: 组内第 0 行的侧向偏移（相对时间轴，0=玩家路径正下方）
    -- dir : 组内多行往哪边排（1=side 递增，-1=side 递减）
    -- dy  : 整组抬高格数（0=贴地面层；同侧分组按 0/3/6 错开）
    -- 主旋律贴着玩家路径（side 0），玩家在旋律线上跑就能听清主旋律；
    -- 其它组按 12/22/32 格逐级拉开，越远越轻。改 side 即可调音量/距离。
    { name = '主旋律', ch = { [6] = true }, side = 0, dir = 1, dy = 0 },
    { name = '鼓',     ch = { [1] = true, [2] = true, [3] = true }, side = 12, dir = 1, dy = 0 },
    { name = '贝斯',   ch = { [4] = true }, side = -12, dir = -1, dy = 0 },
    { name = '和弦',   ch = { [5] = true }, side = 22, dir = 1, dy = 0 },
    { name = '吉他',   ch = { [7] = true }, side = -22, dir = -1, dy = 0 },
    { name = '其它',   ch = { [8] = true }, side = 32, dir = 1, dy = 0 },
}

-- 电源总线沿侧向轴铺开；蓝色星能线单段最多传 10 格，超出的地方插 0.1s 延时器续电。
-- 续电延时器会给远端组提前加 tick，布局时从该组链内延时器总 tick 里扣掉，保证仍然同步。
local SWITCH_SIDE, SWITCH_DY = 0, 0
local BUS_REPEAT_START, BUS_REPEAT_STEP = 6, 10
local function busDelayCount(side)
    local d = math.abs(side - SWITCH_SIDE)
    if d < BUS_REPEAT_START then return 0 end
    return math.floor((d - BUS_REPEAT_START) / BUS_REPEAT_STEP) + 1
end
for gi, g in ipairs(GROUPS) do
    g.delay = busDelayCount(g.side)
end

local CH_GROUP = {}
for gi = 1, #GROUPS do
    for ch in pairs(GROUPS[gi].ch) do CH_GROUP[ch] = gi end
end

local GNOTES = {}
for gi = 1, #GROUPS do GNOTES[gi] = {} end
for k = 1, #EV do
    local ch = B36[string.sub(EV[k], 6, 6)] or 0
    local gi = CH_GROUP[ch] or #GROUPS
    local list = GNOTES[gi]
    list[#list + 1] = { tick = ECOL[k] + 1, col = ECOL[k], ev = k, ch = ch }
end

-- 组内分行：同一 tick 同时响的音符 + 相邻 tick 不能共用同一行（给分叉线留位置）
-- 每一物理行分配唯一行号 rid，行号之间只在同组内相邻，避免不同组复用侧向列时互相干扰
local ROW_NOTES, NOTE_TICK = {}, {}
local ROW_SIDE, ROW_DY, ROW_NB = {}, {}, {}
local TOTAL_ROWS, LAYOUT_WARN = 0, nil
do
    local rid = 0
    for gi, g in ipairs(GROUPS) do
        local notes = GNOTES[gi]
        local cnt, byTick, tickList = {}, {}, {}
        for i = 1, #notes do
            local t = notes[i].tick
            cnt[t] = (cnt[t] or 0) + 1
            local b = byTick[t]
            if not b then b = {}; byTick[t] = b; tickList[#tickList + 1] = t end
            b[#b + 1] = i
        end
        table.sort(tickList)
        local nrows = 1
        for t, n in pairs(cnt) do
            if n > nrows then nrows = n end
            local s = n + (cnt[t - 1] or 0)
            if s > nrows then nrows = s end
        end
        g.rows = nrows
        TOTAL_ROWS = TOTAL_ROWS + nrows
        local sub = {}
        local prevUsed, prevTick = {}, -2
        for i = 1, #tickList do
            local t = tickList[i]
            if t ~= prevTick + 1 then prevUsed = {} end
            local avail = {}
            for r = 0, nrows - 1 do
                if not prevUsed[r] then avail[#avail + 1] = r end
            end
            local u = {}
            local list = byTick[t]
            for j = 1, #list do
                local r = avail[j]
                sub[list[j]] = r
                u[r] = true
            end
            prevUsed = u
            prevTick = t
        end
        local ids = {}
        for r = 0, nrows - 1 do
            rid = rid + 1
            ids[r] = rid
            ROW_SIDE[rid] = g.side + g.dir * r
            ROW_DY[rid] = g.dy
            ROW_NOTES[rid] = {}
        end
        g.ids = ids
        for r = 0, nrows - 1 do
            local nb = {}
            if r > 0 then nb[#nb + 1] = ids[r - 1] end
            if r < nrows - 1 then nb[#nb + 1] = ids[r + 1] end
            ROW_NB[ids[r]] = nb
        end
        for i = 1, #notes do
            local e = notes[i]
            local id = ids[sub[i]]
            NOTE_TICK[e.tick] = true
            local list = ROW_NOTES[id]
            list[#list + 1] = e
        end
    end
    for id, list in pairs(ROW_NOTES) do
        table.sort(list, function(a, b) return a.tick < b.tick end)
    end
    for i = 1, #GROUPS do
        local a = GROUPS[i]
        local a1, a2 = a.side, a.side + a.dir * (a.rows - 1)
        local amin, amax = math.min(a1, a2), math.max(a1, a2)
        for j = i + 1, #GROUPS do
            local b = GROUPS[j]
            local b1, b2 = b.side, b.side + b.dir * (b.rows - 1)
            local bmin, bmax = math.min(b1, b2), math.max(b1, b2)
            local closeSide = not (amax + 1 < bmin or bmax + 1 < amin)
            local closeDy = math.abs(a.dy - b.dy) < 3
            if closeSide and closeDy and not LAYOUT_WARN then
                LAYOUT_WARN = string.format('组「%s」与「%s」侧向列过近且高度差 <3，可能串电，请调整 GROUPS', a.name, b.name)
            end
        end
    end
end

local BREAK_GAP = 10
-- 全局 tick -> 压缩坐标 Z：任意一行相邻两音之间要放得下延时器
-- 间隔 g 需要至少 max(2, ceil(g/4)+1) 格（中间至少 1 格延时器，每格最多 4 tick）
local GT, Z = {}, {}
do
    for t, _ in pairs(NOTE_TICK) do GT[#GT + 1] = t end
    table.sort(GT)
    local idx = {}
    for i = 1, #GT do idx[GT[i]] = i end
    local cons = {}
    for i = 1, #GT do cons[i] = {} end
    for id, list in pairs(ROW_NOTES) do
        for i = 1, #list - 1 do
            local t1, t2 = list[i].tick, list[i + 1].tick
            local g = t2 - t1
            local need = math.max(2, math.ceil(g / 4) + 1)
            local a, b = idx[t1], idx[t2]
            cons[b][#cons[b] + 1] = { a, need }
        end
    end
    local zz = {}
    zz[1] = 0
    for i = 2, #GT do
        local v = zz[i - 1] + 1
        local c = cons[i]
        for j = 1, #c do
            local w = zz[c[j][1]] + c[j][2]
            if w > v then v = w end
        end
        zz[i] = v
    end
    for i = 1, #GT do Z[GT[i]] = zz[i] end
end

local NOTE_COORD = {}
for id, list in pairs(ROW_NOTES) do
    local m = {}
    for i = 1, #list do m[Z[list[i].tick]] = true end
    NOTE_COORD[id] = m
end

-- 在父行某段的两个特殊格之间插入分叉电线，子行从该格取电
local ROW_SEGS2 = {}
local function insertBranch(pr, cr, b, zf, f)
    if NOTE_COORD[pr] and NOTE_COORD[pr][b] then return nil end
    if NOTE_COORD[cr] and NOTE_COORD[cr][b] then return nil end
    local nbp, nbc = ROW_NB[pr] or {}, ROW_NB[cr] or {}
    for i = 1, #nbp do
        local n = nbp[i]
        if n ~= cr and NOTE_COORD[n] and NOTE_COORD[n][b] then return nil end
    end
    for i = 1, #nbc do
        local n = nbc[i]
        if n ~= pr and NOTE_COORD[n] and NOTE_COORD[n][b] then return nil end
    end
    local segs = ROW_SEGS2[pr]
    if not segs then return nil end
    local m = zf - b - 1
    if m < 1 then return nil end
    local loC = f - 4 * m
    local hiC = f - m
    for si = 1, #segs do
        local sp = segs[si].specials
        for i = 1, #sp do
            local s = sp[i]
            if s.kind == 'wire' and s.coord == b then
                if s.tick >= loC and s.tick <= hiC then return s.tick end
            end
        end
        for i = 1, #sp - 1 do
            local L, R = sp[i], sp[i + 1]
            if L.coord < b and b < R.coord then
                local m1 = b - L.coord - 1
                local m2 = R.coord - b - 1
                if m1 >= 1 and m2 >= 1 then
                    local loP = math.max(L.tick + m1, R.tick - 4 * m2)
                    local hiP = math.min(L.tick + 4 * m1, R.tick - m2)
                    local lo = math.max(loP, loC)
                    local hi = math.min(hiP, hiC)
                    if lo <= hi then
                        local tb = lo
                        table.insert(sp, i + 1, { coord = b, kind = 'wire', tick = tb })
                        return tb
                    end
                end
            end
        end
    end
    return nil
end

-- 所有组的链首对齐到同一个 z 起点（取各组首音所需起点里最靠前的），
-- 保证开头静音段压缩后每组都有足够格数放下延时器
local START_COORD = nil
for gi, g in ipairs(GROUPS) do
    local notes = ROW_NOTES[g.ids[0]] or {}
    if #notes > 0 then
        local f0 = notes[1].tick
        local zf0 = Z[f0] or 0
        local delta0 = f0 - g.delay
        if delta0 < 1 then delta0 = 1 end
        local m0 = math.ceil(delta0 / 4) + 1
        if m0 > delta0 then m0 = delta0 end
        local s0 = zf0 - m0 - 1
        if not START_COORD or s0 < START_COORD then START_COORD = s0 end
    end
end
if not START_COORD then START_COORD = 0 end

-- 每组第 0 行：从 z=START_COORD 的电源线起步，起始 tick = 总线续电延时器数量
for gi, g in ipairs(GROUPS) do
    local id0 = g.ids[0]
    local notes = ROW_NOTES[id0] or {}
    if #notes > 0 then
        local sp = { { coord = START_COORD, kind = 'wire', tick = g.delay } }
        for i = 1, #notes do
            local e = notes[i]
            sp[#sp + 1] = { coord = Z[e.tick], kind = 'note', tick = e.tick, col = e.col, ev = e.ev }
        end
        ROW_SEGS2[id0] = { { specials = sp } }
    end
end

-- 每组第 r 行（r>=1）：在组内上一行链上插分叉电线
for gi, g in ipairs(GROUPS) do
    for r = 1, g.rows - 1 do
        local pr = g.ids[r - 1]
        local cr = g.ids[r]
        local notes = ROW_NOTES[cr] or {}
        local segs = {}
        if #notes > 0 then
            local i = 1
            local prevLastCoord = START_COORD
            while i <= #notes do
                local j = i
                while j < #notes and notes[j + 1].tick - notes[j].tick <= BREAK_GAP do
                    j = j + 1
                end
                local f = notes[i].tick
                local zf = Z[f]
                local low = math.max(prevLastCoord + 2, START_COORD + 2)
                local b, tb = nil, nil
                for cand = zf - 2, low, -1 do
                    local t = insertBranch(pr, cr, cand, zf, f)
                    if t then b, tb = cand, t; break end
                end
                if b then
                    local sp = { { coord = b, kind = 'wire', tick = tb } }
                    for k = i, j do
                        local t = notes[k].tick
                        sp[#sp + 1] = { coord = Z[t], kind = 'note', tick = t, col = notes[k].col, ev = notes[k].ev }
                    end
                    segs[#segs + 1] = { specials = sp }
                    prevLastCoord = Z[notes[j].tick]
                    i = j + 1
                elseif #segs > 0 then
                    local sp = segs[#segs].specials
                    for k = i, j do
                        local t = notes[k].tick
                        sp[#sp + 1] = { coord = Z[t], kind = 'note', tick = t, col = notes[k].col, ev = notes[k].ev }
                    end
                    prevLastCoord = Z[notes[j].tick]
                    i = j + 1
                else
                    -- 首段兜底：直接在第一个音前一格放分叉线（父行必须已存在）
                    local sp = { { coord = zf - 2, kind = 'wire', tick = f - 1 } }
                    for k = i, j do
                        local t = notes[k].tick
                        sp[#sp + 1] = { coord = Z[t], kind = 'note', tick = t, col = notes[k].col, ev = notes[k].ev }
                    end
                    segs[#segs + 1] = { specials = sp }
                    prevLastCoord = Z[notes[j].tick]
                    i = j + 1
                end
            end
        end
        ROW_SEGS2[cr] = segs
    end
end

-- 各行特殊电线坐标（分叉线/段首线），用于填充时避免邻行电线误触
local SWIRE = {}
for id, segs in pairs(ROW_SEGS2) do
    local m = {}
    for si = 1, #segs do
        local sp = segs[si].specials
        for i = 1, #sp do
            if sp[i].kind == 'wire' then m[sp[i].coord] = true end
        end
    end
    SWIRE[id] = m
end

local ALL_ROWS = {}
for id, segs in pairs(ROW_SEGS2) do
    if #segs > 0 then ALL_ROWS[#ALL_ROWS + 1] = id end
end
table.sort(ALL_ROWS)

-- 蓝色星能线单段最多传 10 格，超过就送不到电；填充时每 MAX_WIRE 格至少插 1 个延时器续电
local MAX_WIRE = 4
local PLACE = {}
local ROW_WIRES = {}
for _, rid in ipairs(ALL_ROWS) do
    local s = ROW_SIDE[rid]
    local dy = ROW_DY[rid] or 0
    local rw = {}
    ROW_WIRES[rid] = rw
    local segs = ROW_SEGS2[rid] or {}
    local nbs = ROW_NB[rid] or {}
    for si = 1, #segs do
        local sp = segs[si].specials
        local first = sp[1]
        local c1, t1 = first.coord, first.tick
        PLACE[#PLACE + 1] = { tag = 0, side = s, dy = dy, z = c1, tick = t1, id = ID.WIRE }
        rw[c1] = true
        for i = 2, #sp do
            local spc = sp[i]
            local c2, t2 = spc.coord, spc.tick
            local m = c2 - c1 - 1
            local delta = t2 - t1
            if m > 0 then
                local prevKind = sp[1].kind
                if i > 2 then prevKind = sp[i - 1].kind end
                local isDelay = {}
                local used = 0
                local function mark(p)
                    if p >= 1 and p <= m and not isDelay[p] then
                        isDelay[p] = true
                        used = used + 1
                    end
                end
                if prevKind == 'note' or i == 2 then mark(1) end
                if spc.kind == 'note' then mark(m) end
                for j = 1, m do
                    local cc = c1 + j
                    for ni = 1, #nbs do
                        local n = nbs[ni]
                        if NOTE_COORD[n] and NOTE_COORD[n][cc] then mark(j) end
                        if SWIRE[n] and SWIRE[n][cc] then mark(j) end
                        if ROW_WIRES[n] and ROW_WIRES[n][cc] then mark(j) end
                    end
                end
                local k = math.ceil(delta / 4)
                if k < 1 then k = 1 end
                if prevKind == 'note' and spc.kind == 'note' and m >= 2 and k < 2 then k = 2 end
                local needGap = math.ceil(m / (MAX_WIRE + 1))
                if k < needGap then k = needGap end
                if k < used then k = used end
                if k > m then k = m end
                if k > delta then k = delta end
                if used < k then
                    local free = {}
                    for j = 1, m do
                        if not isDelay[j] then free[#free + 1] = j end
                    end
                    local add = k - used
                    if add > #free then add = #free end
                    for t = 1, add do
                        local idx = math.floor((t - 0.5) * #free / add) + 1
                        isDelay[free[idx]] = true
                    end
                end
                local extra = delta - k
                if extra < 0 then extra = 0 end
                local tick = t1
                for j = 1, m do
                    local cc = c1 + j
                    if isDelay[j] then
                        local add = extra
                        if add > 3 then add = 3 end
                        if add < 0 then add = 0 end
                        local ticks = 1 + add
                        extra = extra - add
                        tick = tick + ticks
                        PLACE[#PLACE + 1] = { tag = (spc.col or 0), side = s, dy = dy, z = cc, tick = tick, tick0 = tick - ticks, id = ID.DELAY, tier = ticks - 1 }
                    else
                        PLACE[#PLACE + 1] = { tag = (spc.col or 0), side = s, dy = dy, z = cc, tick = tick, id = ID.WIRE }
                        rw[cc] = true
                    end
                end
                t1 = tick
            end
            if spc.kind == 'wire' then
                PLACE[#PLACE + 1] = { tag = 0, side = s, dy = dy, z = c2, tick = t2, id = ID.WIRE }
                rw[c2] = true
            else
                PLACE[#PLACE + 1] = { tag = spc.col, side = s, dy = dy, z = c2, tick = t2, note = true, ev = spc.ev }
            end
            c1, t1 = c2, t2
        end
    end
end

-- 电源总线：所有组的链首（z=START_COORD，各自 side/dy）并到 z=BUS_Z 同一平面，
-- 再引到预留开关位（SWITCH_Z, side=0, dy=0），由 415 星能块供电。
-- 总线沿侧向轴铺开，每超过 10 格插一根 0.1s 延时器续电（位置与 busDelayCount 对应）
local BUS_Z = START_COORD - 1
local SWITCH_Z = START_COORD - 2
do
    local seen = {}
    local function addBus(s, d, id, extra)
        local k = s .. '|' .. d
        if seen[k] then return end
        seen[k] = true
        local e = { tag = 0, side = s, dy = d, z = BUS_Z, tick = 0, id = id or ID.WIRE }
        if extra then
            for kk, vv in pairs(extra) do e[kk] = vv end
        end
        PLACE[#PLACE + 1] = e
    end
    local minS, maxS = SWITCH_SIDE, SWITCH_SIDE
    for gi, g in ipairs(GROUPS) do
        if #ROW_NOTES[g.ids[0]] > 0 then
            if g.side < minS then minS = g.side end
            if g.side > maxS then maxS = g.side end
            for d = 1, g.dy do addBus(g.side, d, ID.WIRE) end
        end
    end
    for s = minS, maxS do
        local d = math.abs(s - SWITCH_SIDE)
        local isRep = (d >= BUS_REPEAT_START and (d - BUS_REPEAT_START) % BUS_REPEAT_STEP == 0)
        if isRep then
            addBus(s, 0, ID.DELAY, { tier = 0, busdir = (s > SWITCH_SIDE) and 1 or -1 })
        else
            addBus(s, 0, ID.WIRE)
        end
    end
end

-- 歌词探测点：沿链路取延时器（702 未通电 / 703 已通电），按 tick 排序。
-- 只用玩家附近的链：主旋律第 0 行（side 0，玩家脚下）覆盖到主旋律结尾，
-- 之后用贝斯第 0 行（side -12）补到曲尾；避免取远处未加载区块导致探测卡死。
local PROBES = {}
do
    local mel, bas = {}, {}
    for i = 1, #PLACE do
        local e = PLACE[i]
        if e.id == ID.DELAY and e.z >= START_COORD then
            local ticks = (e.tier or 0) + 1
            local p = {
                side = e.side, dy = e.dy, z = e.z,
                -- 702->703 是延时器输入通电瞬间，对应 tick0（输出要再等 ticks 个 tick）
                tick = (e.tick0 or e.tick),
            }
            if e.side == 0 and e.dy == 0 then
                mel[#mel + 1] = p
            elseif e.side == -12 and e.dy == 0 then
                bas[#bas + 1] = p
            end
        end
    end
    table.sort(mel, function(a, b) return a.tick < b.tick end)
    table.sort(bas, function(a, b) return a.tick < b.tick end)
    local melMax = (mel[#mel] and mel[#mel].tick) or 0
    for i = 1, #mel do PROBES[#PROBES + 1] = mel[i] end
    for i = 1, #bas do
        if bas[i].tick > melMax then PROBES[#PROBES + 1] = bas[i] end
    end
    table.sort(PROBES, function(a, b) return a.tick < b.tick end)
end


-- 电路相对坐标 -> 世界坐标（3.0 脚本用）
-- z=时间轴列号, side=侧向偏移, dy=高度偏移；dir 与 2.0 一致：0西 1东 2南 3北
local function circuitRelToWorld(ox, oy, oz, dir, z, side, dy)
    local dx, dz
    if dir == 0 then dx, dz = -1, 0
    elseif dir == 1 then dx, dz = 1, 0
    elseif dir == 2 then dx, dz = 0, -1
    else dx, dz = 0, 1 end
    local px, pz = -dz, dx
    return ox + z * dx + (side or 0) * px, oy + (dy or 0), oz + z * dz + (side or 0) * pz
end
