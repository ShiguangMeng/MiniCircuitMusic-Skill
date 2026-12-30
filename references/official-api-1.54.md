# 官方 API 资料 1.54 使用规则

本 Skill 的 3.0 脚本必须以官方资料为准，禁止凭记忆编造接口。

## 资料位置

仓库内已内置核心三件套（来源：用户提供《迷你世界API大全 v1.2.7》）：

- `assets/official_api_1.54/迷你世界3.0_api_1.54.txt` —— 接口与枚举总表（重点）
- `assets/official_api_1.54/接口库（所有可使用的函数）.lua` —— 全部可用函数签名
- `assets/official_api_1.54/接口库（接口权限情况）.lua` —— 每个接口权限标注

完整资料在原项目 `docs/miniworld_api_v1.2.7/`（含 2.0 API、底层 structured.lua、id 库、使用说明等）。

## 强制规则

1. 只使用资料里真实存在的接口与枚举，禁止编造。
2. 用接口前先核对：参数顺序、参数类型、返回值、权限。
3. 标注 🟡 权限不足的接口不用于常规开发；优先使用 ✅ / 🟢 接口。
4. 标注 🔴「需要特殊脚本文件」「内部 API」的接口（例如 `Block:SetBlockAll` 在权限表 InternalApi 段落中出现 🔴），常规组件不要用；改用 🟢 的 `CreateBlock` / `DestroyBlock` / `ReplaceBlock` 等。
5. 2.0 与 3.0 接口完全分开：3.0 用大写开头模块方法 `Player:PlayMusic`，2.0 用小写 `Player:changPlayerMoveType`，不要混用。
6. 未在资料核实的行为、资源 ID、地图坐标标【待确认】。

## 3.0 脚本组件结构

依据 `迷你世界3.0_api_1.54.txt`「组件函数访问权限配置」：

```lua
local Script = {} -- 组件表

-- 配置面板属性：编辑器据此生成控件，脚本里用 self.xxx 读写
Script.propertys = {
    vocalVolume = {
        type = Mini.Number,
        default = 100,
        displayName = "人声音量",
    },
    uiId = {
        type = Mini.String,
        default = "",
        displayName = "界面ID",
    },
}

-- 开放给其他组件/触发器的函数指令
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

function Script:OnStart()
    -- 初始化数据、读取 self.propertys、注册事件、创建定时器
    self:AddTriggerEvent(TriggerEvent.UIButtonClick, self.OnUIButtonClick)
    self:DoPeriodicTask(self.OnPoll, 0.05)
end

function Script:StartShow()
    -- 实际逻辑
    return true
end

function Script:StopShow()
    -- 实际逻辑
    return true
end

function Script:OnPoll()
    -- 定时轮询
end

return Script
```

硬性约束：

- 组件表除 `propertys`、`openFnArgs` 外只能放函数；不能在 `Script` 上挂普通数据字段。
- 初始化数据必须在 `OnStart` 中进行；所有局部函数/变量用 `local` 声明。
- 不能使用 `loadstring/load/require/dofile/loadfile` 等符号。
- 仅需要被触发器/其他组件调用的函数才写进 `openFnArgs`；内部函数不开放。
- 属性类型参考 `Mini.Number / Mini.String / Mini.Bool / Mini.Color / Mini.Enum / Mini.Array / Mini.CustomData / Mini.Picture`，具体以总表为准。
- **属性默认值不覆盖已保存值**：`propertys.default` 只在没有保存值时生效；修改脚本默认值后，编辑器里旧组件仍可能保留旧值。启动日志打印生效配置，必要时自动识别并提示同步属性。
- **按钮绑定**：`AddTriggerEvent(TriggerEvent.UIButtonClick, self.OnBoundClick, "元件ID")` 为官方资料示例用法，只有该元件点击触发；`event.uielement` 可做通用匹配但不保证与配置字符串完全相等，需 `trimStr` 并打印实际 ID 便于排查。两类回调同时注册时用标记防止一次点击重复触发。

## 本项目已核实的关键接口

| 接口 | 签名（按 1.54 资料） | 备注 |
|---|---|---|
| `Player:PlayMusic` | `(objid:number, musicId:string, volume:number, pitch:number, isLoop:boolean) -> bool` | `musicId` 是字符串，示例传 `10002` 但类型标注 string |
| `Player:StopMusic` | `(objid:number, musicId:string) -> bool` | 停止必须用实际播放成功的 musicId |
| `Player:PauseMusic` | `(objid:number, musicId:string, pause:boolean) -> bool` | true 暂停 / false 恢复 |
| `Player:SetCameraPosTransformTo` | `(playerid:number, vec:table, animid:Easing, time:number) -> bool` | vec 是世界坐标；本项目默认关闭运镜 |
| `Player:SetCameraRotTransformTo` | `(playerid:number, vec:table, animid:Easing, time:number) -> bool` | 绝对角度；`RotateCamera` 是相对旋转，禁止逐帧用它设绝对角度 |
| `Block:GetBlockID` | `(x, y, z, worldId) -> id:number` | 直接返回数字，不是 `(ret, id)` |
| `Block:SetBlockAll` | `(x, y, z, blockid, data, worldId, btrigger)` | 权限表同时出现 🟢 与 🔴 内部 API，常规组件优先改用 CreateBlock/ReplaceBlock |
| `CustomUI:SetText` | `(playerId, uiId, elementId, text, ...)` | 以总表完整参数为准 |
| `CustomUI:ShowElement` / `HideElement` | `(playerId, uiId, elementId, effectid, time)` | 以总表为准 |
| `self:AddTriggerEvent` | `(TriggerEvent.xxx, callback)`；UIButtonClick 官方示例带第三参 `(TriggerEvent.UIButtonClick, callback, elementId)` | 在 OnStart 注册；按钮优先专属绑定第三参 elementId + 通用回调兜底 |
| `self:DoPeriodicTask` | `(fn, interval, delay, count)` | 参数为回调、间隔秒、延迟秒、次数 |
| `Chat:SendSystemMsg` | `(str)` | 界面内脚本环境可能不可用【待确认】 |

## 查表方法

- 找函数签名：在 `接口库（所有可使用的函数）.lua` 搜 `"函数名" = function(self, ...)`，或查 3.0 总表中对应模块章节。
- 找权限：在 `接口库（接口权限情况）.lua` 搜函数名，看注释里的 ✅ / 🟢 / 🟡 / 🔴。
- 找枚举：在 3.0 总表枚举章节或 `进阶指南/枚举参考` 中核对，不手写猜测数值。
- 找不到接口：停止使用并标【待确认】，不要用“看起来差不多”的函数替代。

## 与旧版脚本的差异

本项目 `assets/reference/ugc3_UI.tpl.lua` 是 1.54 资料到手前的可运行参考实现，逻辑完整但**尚未重构为 `Script.propertys + Script.openFnArgs` 结构**，且使用了带内部权限标注的 `Block:SetBlockAll`。新生成或修改 3.0 脚本时必须按本页规则先做组件结构迁移，再交付。
