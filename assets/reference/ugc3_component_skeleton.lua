--[[
迷你世界 3.0 音乐地图组件脚本骨架（符合 1.54 资料：propertys + openFnArgs）
说明：
  - 仅作为组件结构参考，不含完整歌词/寻路/电路布局逻辑；
  - 所有 3.0 接口必须先在 assets/official_api_1.54/ 中核对签名与权限；
  - 组件表除 propertys / openFnArgs 外只能放函数；
  - 初始化数据必须在 OnStart 中进行（不要挂在 Script 表上）。
]]

local Script = {}

-- ======================== 配置面板属性 ========================
Script.propertys = {
    uiId = {
        type = Mini.String,
        default = "",
        displayName = "界面ID",
    },
    uiEn = {
        type = Mini.String,
        default = "",
        displayName = "英文歌词元件ID",
    },
    uiZh = {
        type = Mini.String,
        default = "",
        displayName = "中文歌词元件ID",
    },
    btnPlay = {
        type = Mini.String,
        default = "",
        displayName = "总控按钮ID",
    },
    btnVocal = {
        type = Mini.String,
        default = "",
        displayName = "人声按钮ID",
    },
    originX = {
        type = Mini.Number,
        default = 0,
        displayName = "电路原点X",
    },
    originY = {
        type = Mini.Number,
        default = 64,
        displayName = "电路原点Y",
    },
    originZ = {
        type = Mini.Number,
        default = 0,
        displayName = "电路原点Z",
    },
    circuitDir = {
        type = Mini.Number,
        default = 1,
        displayName = "电路朝向(0西1东2南3北)",
    },
    vocalMusicId = {
        type = Mini.String,
        default = "",
        displayName = "人声资源ID",
    },
    vocalVolume = {
        type = Mini.Number,
        default = 100,
        displayName = "人声音量",
    },
    vocalStartDelaySec = {
        type = Mini.Number,
        default = 0.05,
        displayName = "人声启动延迟(秒)",
    },
    autoPilot = {
        type = Mini.Bool,
        default = true,
        displayName = "自动寻路",
    },
    boostOnPlay = {
        type = Mini.Bool,
        default = true,
        displayName = "播放时自动调速",
    },
}

-- 注意：
-- 1) propertys.default 不会覆盖编辑器里已保存的旧属性值，启动时打印实际生效值；
-- 2) 按钮绑定优先用 AddTriggerEvent 第三参 elementId，同时保留通用回调兜底 + 去重。

-- ======================== 开放给触发器/其他组件的函数指令 ========================
Script.openFnArgs = {
    StartShow = {
        displayName = "开始播放",
        params = {},
        returnType = Mini.Bool,
    },
    StopShow = {
        displayName = "停止播放",
        params = {},
        returnType = Mini.Bool,
    },
}

-- ======================== 内部状态（脚本内局部变量） ========================
local state = {
    playing = false,
    vocalOn = true,
    vocalStarted = false,
    vocalPlayedId = nil,
    probeIdx = 0,
    shownIdx = -2,
}

-- ======================== 生命周期 ========================
function Script:OnStart()
    -- 初始化状态，注册事件与周期任务
    self:AddTriggerEvent(TriggerEvent.UIButtonClick, self.OnUIButtonClick)
    if self.btnPlay and self.btnPlay ~= "" then
        pcall(function()
            self:AddTriggerEvent(TriggerEvent.UIButtonClick, self.OnBoundPlayClick, self.btnPlay)
        end)
    end
    self:DoPeriodicTask(self.OnPoll, 0.05)
end

local clickHandled = false

function Script:OnBoundPlayClick(event)
    -- 专属绑定：不再比对 event.uielement，直接处理
    if clickHandled then return end
    clickHandled = true
    if state.playing then self:StopShow() else self:StartShow() end
end

function Script:OnUIButtonClick(event)
    if not event or clickHandled then return end
    local elem = event.uielement
    if elem == self.btnPlay then
        clickHandled = true
        if state.playing then
            self:StopShow()
        else
            self:StartShow()
        end
    elseif elem == self.btnVocal then
        state.vocalOn = not state.vocalOn
        -- 注意：PauseMusic / PlayMusic 参数以 1.54 总表为准
    else
        -- 建议：打印 event.uielement 实际值与 self.btnPlay，便于排查填错/空格/子元件
    end
end

function Script:OnPoll()
    clickHandled = false
    -- 每 0.05 秒：探测 702/703 进度、更新歌词、自动寻路、检查人声
end

-- ======================== 开放指令实现 ========================
function Script:StartShow()
    -- 1) 先传送到走道起点并等 2 个周期让区块加载（避免远处写 415 失败）
    -- 2) 采样 PROBES 的 702/703 自动识别原点/朝向（属性旧值可能过期）
    -- 3) 在推算开关位放置 415（优先使用权限表 🟢 接口），并打印实际坐标
    -- 4) 播放人声：Player:PlayMusic(pid, self.vocalMusicId, self.vocalVolume, 1.0, false)
    -- 5) 有地板：ChangPlayerMoveType(pid, MoveType.Walking) + WalkSpeed/RunSpeed；无地板才飞行
    state.playing = true
    return true
end

function Script:StopShow()
    -- 1) 拆除 415
    -- 2) 停止人声：Player:StopMusic(pid, state.vocalPlayedId or self.vocalMusicId)
    -- 3) 恢复默认速度；有地板保持走路模式
    state.playing = false
    return true
end

return Script
