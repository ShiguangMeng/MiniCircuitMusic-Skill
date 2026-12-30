# 更新日志

## v1.1.1

- 新增 MIT License（`LICENSE`）。
- 移除 `assets/reference/ugc2_MusicBlocks.tpl.lua`、`assets/reference/ugc3_UI.tpl.lua` 两份旧版非 1.54 结构参考模板，仅保留 `circuit_shared.lua` 与 `ugc3_component_skeleton.lua`。
- 更新 README / SKILL / 参考文档中对应说明，避免误粘贴不合规模板。

## v1.1.0（China-X 复盘版）

### 新增经验文档

- 新增 `references/lessons-china-x.md`：记录 China-X 项目的全部经验增量（钢琴按音域拆组、抬高侧组+玻璃走道、走路寻路、启动传送与自动识别朝向、按钮专属绑定、分段就近铺装、审美与交付验证清单）。

### 脚本升级

- `scripts/midi2lua.py`
  - 支持中文轨名（钢琴/鼓/贝斯/吉他）；
  - 鼓映射补全 41/63/64 → 军鼓组；
  - 新增 `note_channel()`：单条钢琴轨按音域拆成贝斯/和弦/主旋律三组（`PIANO_BASS_MAX=58`、`PIANO_CHORD_MAX=72`）。
- `scripts/midi2blocks.py`
  - 支持多个分轨 MIDI 合并（每个文件独立 `t2s`）；
  - 修复 `pick_window()` 音高窗口范围；
  - 量化改为 `floor(ms/cell_ms + 0.5)`，支持 `--cell-ms 100` 精确 0.1s 网格；
  - `--base` 说明补充“保高音旋律”场景（如 `--base 45`）。
- `scripts/build.py`：同步支持上述数据头校验与构建。

### 文档更新

- `SKILL.md` / `README.md`：补充有地板时走路寻路、启动分阶段、按钮绑定、属性旧值残留、远端区块加载等实战规则。
- `references/architecture.md`：新增音域拆分、抬高组/玻璃走道、走路寻路、启动阶段、按钮绑定章节。
- `references/miniworld-api.md`：补充 `AddTriggerEvent` 第三参 elementid 绑定、走路模式、按钮事件实测注意事项。
- `references/troubleshooting.md`：新增"只生成走廊/终点建筑没生成""点按钮提示未绑定""看不到开关/不播放""旧属性残留"等条目。

## v1.0.0

- 首个可用版本：2.0 电路生成器 + 3.0 歌词/人声/自动寻路组件，内置官方 API 1.54 资料。
