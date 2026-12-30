# -*- coding: utf-8 -*-
"""
MIDI -> 迷你世界「音符块矩阵」生成器
==================================
把整首曲子自动铺成「时间 × 音高」矩阵的音符块图纸，产出可直接粘进
迷你世界创作工具（2.0 / 3.0）的 Lua 脚本数据段。

方块规则全部取自开源项目 OWALabuy/MiniWorldMusicTool v1.13.1 的实测逻辑，
不是猜的：
  - 音调方块（决定音高）: 690 低音 / 691 中音 / 692 高音，data 0..11
    音高索引 p = (id-690)*12 + data，合法 0..35（三个八度 = 36 半音）
  - 乐器方块（决定音色）: 693 鼓 / 694 电子 / 695 综合，data 0..7
    必须放在音调方块正上方一格 (y+1)
  - 倍低音: 当音高 < 690 的范围时，上方放 694 data 0，音调方块固定 690
    此时 data d 代表半音 d-12（即 -12..-1）
  - 倍高音: 当音高 > 692 的范围时，上方放 695 data 7，音调方块固定 692
    此时 data d 代表半音 36+d（即 36..47）
    → 扩到 60 半音（-12..47）

布局（迷你世界音乐图的惯例，多音轨平行+X 轴走时间）：
  X = 时间列（1 格 / 列，相邻列紧挨）
  Z = 音高行（1 格 / 半音，共 60 行 = 60 格宽）
  Y = 地基高度：音调方块在 oy，乐器方块在 oy+1
  鼓轨独立放在 z = oz + 60 那一行（693 自带鼓音色，不需要乐器方块）

用法：
  python tools/midi2blocks.py <input.mid> [--grid 2] [--outdir DIR] [--name NAME]
  --grid 1 = 四分音符  2 = 八分音符(默认)  4 = 十六分音符
"""
import os, sys, argparse, collections, math

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from midi2lua import parse_midi, track_channel, note_channel, DRUM_MAP, CH_KICK, CH_SNARE, CH_HAT, \
    CH_BASS, CH_CHORD, CH_VOICE, CH_GUITAR, CH_OTHER, PIANO_BASS_MAX, PIANO_CHORD_MAX

B36 = '0123456789abcdefghijklmnopqrstuvwxyz'

# ---- 音高可达区间（半音，相对 MIDI 24 = C1）--------------------------------
SEM_LO, SEM_HI = -12, 47          # 60 个半音
SEM_COUNT = SEM_HI - SEM_LO + 1   # 60

# 同格冲突优先级：数字越大越优先（旋律 > 低音 > 和声 > 吉他 > 其他）
PRIORITY = {
    CH_VOICE: 5, CH_BASS: 4, CH_CHORD: 3, CH_GUITAR: 2, CH_OTHER: 1,
    CH_KICK: 9, CH_SNARE: 9, CH_HAT: 9,
}

# 鼓只看三个语义，同列冲突时按 军鼓 > 底鼓 > 镲 保留（军鼓最"抢耳"）
DRUM_PRIORITY = {CH_SNARE: 3, CH_KICK: 2, CH_HAT: 1}


def _b36(v, width):
    s = ''
    for _ in range(width):
        s = B36[v % 36] + s
        v //= 36
    if v:
        raise ValueError('base36 溢出 width=%d v=%d' % (width, v))
    return s


def pick_window(tracks, size=SEM_COUNT):
    """在 60 半音的窗口上滑动，选覆盖音符数最多的那个。
    返回 base_note：映射到半音 0 的那个 MIDI 音（窗口 = base-12 .. base+47）。
    """
    hist = collections.Counter()
    for tr in tracks:
        if not tr['ons']:
            continue
        if track_channel(tr['name'], 0) == 'DRUM':
            continue
        for tick, note, vel in tr['ons']:
            hist[note] += 1
    if not hist:
        return 60
    # 窗口 [base-12, base+47] 要覆盖最低音则 base <= min+12，要覆盖最高音则 base >= max-47
    lo = max(hist) - 47
    hi = min(hist) + 12
    if lo <= hi:
        best_base, best_hit = lo, -1
        for base in range(lo, hi + 1):
            hit = sum(v for n, v in hist.items() if base - 12 <= n <= base + 47)
            if hit > best_hit:
                best_base, best_hit = base, hit
        return best_base
    # 跨度超过 60 半音时没有完美窗口，全局扫描取命中最多
    best_base, best_hit = 60, -1
    for base in range(min(hist), max(hist) + 1):
        hit = sum(v for n, v in hist.items() if base - 12 <= n <= base + 47)
        if hit > best_hit:
            best_base, best_hit = base, hit
    return best_base


def build(matrix_cols, total_ms, tracks, base_note, cell_ms=0):
    """扫全部轨道 -> {(col,row): (prio, ch)} + {(col,ch): True}"""
    cells = {}       # (col,row) -> (prio, ch)
    drums = {}       # (col,ch) -> True（同一 0.1s 格内鼓的三种音色各留一个）
    skipped_out = 0
    folded = 0
    zone = collections.Counter()

    for tr in tracks:
        if not tr['ons']:
            continue
        t2s = tr['t2s']                     # 每条分轨用自己文件的 tempo 表换算
        for tick, note, vel in tr['ons']:
            ch = note_channel(tr['name'], note)
            ms = int(round(t2s(tick) * 1000))
            if cell_ms > 0:
                col = int(math.floor(ms / float(cell_ms) + 0.5))
            else:
                col = int(math.floor(ms * matrix_cols / float(total_ms) + 0.5))
            if col >= matrix_cols:
                col = matrix_cols - 1
            if ch == 'DRUM':
                c = DRUM_MAP.get(note)
                if c is None:
                    continue
                drums[(col, c)] = True
                continue
            sem = note - base_note                  # 窗口 = -12 .. 47
            while sem > SEM_HI:                     # 超出 60 半音就整八度下折
                sem -= 12
                folded += 1
            if sem < SEM_LO:
                skipped_out += 1                    # 太低了，丢弃
                continue
            row = sem - SEM_LO                      # 0..59
            if sem < 0:
                zone['倍低音(694/0)'] += 1
            elif sem > 35:
                zone['倍高音(695/7)'] += 1
            else:
                zone['标准 690..692'] += 1
            key = (col, row)
            prio = PRIORITY.get(ch, 1)
            if key not in cells or cells[key][0] < prio:
                cells[key] = (prio, ch)
    return cells, drums, skipped_out, folded, zone


def encode(cells, drums):
    """定宽 6 字符/事件：dt(3 b36) + row(2 b36) + ch(1)
    鼓事件 row 恒写 00，ch = 1/2/3（底鼓/军鼓/镲）。
    """
    ev = []
    for (col, row), (_, ch) in cells.items():
        ev.append((col, row, ch))
    for (col, ch) in drums.keys():
        ev.append((col, 0, ch))
    ev.sort(key=lambda x: (x[0], x[2], x[1]))

    prev = 0
    out = []
    for col, row, ch in ev:
        dt = col - prev
        prev = col
        if dt > 46655:
            raise ValueError('列间隔过大')
        out.append(_b36(dt, 3) + _b36(row, 2) + str(ch))
    return ''.join(out), len(ev)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('mids', nargs='+', help='一个或多个 .mid（分轨文件会合并成同一首曲子）')
    ap.add_argument('--grid', type=int, default=2,
                    help='每拍切几列：1=四分 2=八分(默认) 4=十六分')
    ap.add_argument('--cell-ms', type=int, default=0,
                    help='按毫秒网格切列（如 100 = 每 0.1 秒一列，对应一根默认档延时器），优先于 --grid')
    ap.add_argument('--base', type=int, default=None,
                    help='映射到半音 0 的 MIDI 音（China-X 定为 45：保高音旋律，仅 23 个超高音整八度下折；'
                         'auto 会自动选 40，导致 G#5 等 194 个高音下折）')
    ap.add_argument('--outdir',
                    default=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                                         'miniworld', 'src'))
    ap.add_argument('--name', default='CallYourName')
    a = ap.parse_args()

    # 多个分轨 MIDI 分别解析：各自的 tick->秒 换算可能不同，不能混用同一个 t2s
    tracks = []
    total_ms = 0
    total_ticks_max = 0
    for path in a.mids:
        fmt, div, tks, tempos, t2s = parse_midi(path)
        for tr in tks:
            tr['t2s'] = t2s
            tracks.append(tr)
        ticks = max([e[0] for tr in tks for e in tr['ons']] + [0])
        ms = int(round(t2s(ticks) * 1000))
        if ms > total_ms:
            total_ms = ms
        if ticks > total_ticks_max:
            total_ticks_max = ticks

    # 拍长：取全曲加权平均（有变速时按时间占比加权）
    beats = total_ticks_max / float(div) if div else 0
    sec_per_beat = (total_ms / 1000.0) / beats if beats else 0.5
    if a.cell_ms > 0:
        cols = int(math.ceil(total_ms / float(a.cell_ms)))
    else:
        cols = int(round(beats * a.grid))

    print('source      :', ', '.join(os.path.basename(p) for p in a.mids))
    print('duration    : %.3f s' % (total_ms / 1000.0))
    print('tracks      :')
    for tr in tracks:
        if not tr['ons']:
            continue
        n = (tr['name'] or '').lower()
        if 'drum' in n or '鼓' in n:
            label = 'DRUM'
        else:
            dist = collections.Counter(note_channel(tr['name'], note) for _, note, _ in tr['ons'])
            label = ' '.join('ch%d:%d' % (k, dist[k]) for k in sorted(dist))
        print('   %-22s ons=%d  -> %s' % (tr['name'] or '(无名)', len(tr['ons']), label))
    print('beats       : %.1f   sec/beat=%.3f  (~%.1f BPM)' % (
        beats, sec_per_beat, 60.0 / sec_per_beat if sec_per_beat else 0))
    if a.cell_ms > 0:
        print('grid        : %d ms/格  -> %d 列' % (a.cell_ms, cols))
    else:
        print('grid        : 1/%d 拍  -> %d 列' % (a.grid, cols))

    base = a.base if a.base is not None else pick_window(tracks)

    cells, drums, skipped, folded, zone = build(cols, total_ms, tracks, base, a.cell_ms)
    data, n = encode(cells, drums)
    print('pitch window: base=%d  覆盖 MIDI %d..%d' % (base, base - 12, base + 47))
    print('cells       : %d  (折八度 %d 次, 丢弃 %d 个过低音)' % (len(cells), folded, skipped))
    for k in ('标准 690..692', '倍低音(694/0)', '倍高音(695/7)'):
        print('   %-14s %d' % (k, zone[k]))
    print('drum cols   : %d' % len(drums))
    print('events      : %d' % n)
    print('payload     : %.1f KB' % (len(data) / 1024.0))
    print('footprint   : X=%d  Z=%d  Y=2' % (cols, SEM_COUNT + 1))

    lua = []
    lua.append('-- ============================================================')
    lua.append('-- %s  音符块矩阵（由 midi2blocks.py 从 MIDI 自动生成，勿手改）' % a.name)
    lua.append('-- 总时长 %.3fs ｜ %d 列 ｜ %d 个方块事件 ｜ 60 半音 + 1 条鼓轨' % (
        total_ms / 1000.0, cols, n))
    lua.append('-- 每事件定宽 6 字符 = dt(3位base36,列增量) + row(2位base36,音高行) + ch(1位)')
    lua.append('-- ch 1/2/3 = 底鼓/军鼓/镲（row 恒 00）；ch 4=贝斯(钢琴<=%d) 5=和弦(%d..%d) 6=主旋律(>=%d)' % (
        PIANO_BASS_MAX, PIANO_BASS_MAX + 1, PIANO_CHORD_MAX, PIANO_CHORD_MAX + 1))
    lua.append('-- ============================================================')
    lua.append('local Blocks = {}')
    lua.append('Blocks.TOTAL_MS = %d' % total_ms)
    lua.append('Blocks.COLS = %d' % cols)
    lua.append('Blocks.EVENT_COUNT = %d' % n)
    lua.append('Blocks.ROWS = %d' % SEM_COUNT)
    lua.append('Blocks.GRID = %d' % a.grid)
    lua.append('Blocks.CELL_MS = %d' % a.cell_ms)
    STEP = 6 * 200
    for i in range(0, len(data), STEP):
        seg = data[i:i + STEP]
        if i == 0:
            lua.append('Blocks.DATA = [[%s' % seg)
        else:
            lua.append(seg)
    lua.append(']]')
    lua.append('return Blocks')
    text = '\n'.join(lua) + '\n'

    os.makedirs(a.outdir, exist_ok=True)
    out = os.path.join(a.outdir, 'blocks_%s.lua' % a.name)
    open(out, 'w', encoding='utf-8', newline='\n').write(text)
    print('written     :', out, '(%.1f KB)' % (len(text.encode('utf-8')) / 1024.0))


if __name__ == '__main__':
    main()
