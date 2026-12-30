# -*- coding: utf-8 -*-
"""
MIDI -> 迷你世界 Lua 谱面生成器
=============================
用途：把标准 MIDI 文件转换成迷你世界 UGC 脚本可直接内联的紧凑谱面数据。
      输出两条数据：
        1) BEATS  节奏/旋律事件串，供脚本按时间轴触发音符块与粒子
        2) ENERGY 能量包络串，供脚本控制粒子的整体规模与亮度

设计取舍（为什么这么压）：
  - 迷你世界脚本编辑器对单个脚本体积敏感，原曲 5400+ 音符的朴素 Lua 表字面量
    约 400KB，粘贴即卡死。这里做语义降采样，只保留"看得见/听得出来"的骨架。
  - 力度(velocity)在本 MIDI 中被统一写成 100，没有强弱信息，
    所以视觉强弱改由「通道 + 音高 + 实时密度」三者决定，详见脚本端注释。

用法：
  python midi2lua.py <input.mid> [--outdir DIR] [--name NAME]
"""
import struct, sys, os, argparse, collections

# ---------------------------------------------------------------- MIDI 解析
def _vlq(d, i):
    v = 0
    while True:
        b = d[i]; i += 1
        v = (v << 7) | (b & 0x7F)
        if not (b & 0x80):
            return v, i

def parse_midi(path):
    d = open(path, 'rb').read()
    if d[:4] != b'MThd':
        raise ValueError('不是标准 MIDI 文件：' + path)
    hlen = struct.unpack('>I', d[4:8])[0]
    fmt, ntrk, div = struct.unpack('>HHH', d[8:14])
    tempos = [(0, 500000)]
    tracks = []
    i = 8 + hlen
    for _ in range(ntrk):
        tlen = struct.unpack('>I', d[i + 4:i + 8])[0]
        body = d[i + 8:i + 8 + tlen]; i += 8 + tlen
        j = 0; tick = 0; status = None
        name = ''; ons = []; offs = []
        while j < len(body):
            dt, j = _vlq(body, j); tick += dt
            b = body[j]
            if b & 0x80:
                status = b; j += 1
            if status == 0xFF:
                mt = body[j]; j += 1
                ln, j = _vlq(body, j)
                pl = body[j:j + ln]; j += ln
                if mt == 0x03:
                    name = pl.decode('utf-8', 'replace')
                elif mt == 0x51:
                    tempos.append((tick, int.from_bytes(pl, 'big')))
            elif status in (0xF0, 0xF7):
                ln, j = _vlq(body, j); j += ln
            else:
                st = status & 0xF0
                if st in (0x80, 0x90):
                    n = body[j]; v = body[j + 1]; j += 2
                    if st == 0x90 and v > 0:
                        ons.append((tick, n, v))
                    else:
                        offs.append((tick, n))
                elif st in (0xA0, 0xB0, 0xE0):
                    j += 2
                else:
                    j += 1
        tracks.append({'name': name, 'ons': ons, 'offs': offs})
    tempos.sort()

    def t2s(tick):
        sec = 0.0; pt = 0; pus = 500000
        for tt, us in tempos:
            if tt >= tick:
                break
            sec += (tt - pt) * pus / 1e6 / div
            pt, pus = tt, us
        return sec + (tick - pt) * pus / 1e6 / div

    return fmt, div, tracks, tempos, t2s

# ---------------------------------------------------------------- 通道语义
# c 通道编号约定，脚本端与此表一致
CH_KICK, CH_SNARE, CH_HAT, CH_BASS, CH_CHORD, CH_VOICE, CH_GUITAR, CH_OTHER = 1, 2, 3, 4, 5, 6, 7, 8

DRUM_MAP = {
    35: CH_KICK, 36: CH_KICK,
    38: CH_SNARE, 40: CH_SNARE, 39: CH_SNARE,
    41: CH_SNARE,                    # Low Floor Tom 归入军鼓组（China-X 鼓轨出现 5 次）
    63: CH_SNARE, 64: CH_SNARE,      # Hi/Low Conga 归入军鼓组（China-X 各出现 6 次）
    42: CH_HAT, 44: CH_HAT, 46: CH_HAT, 51: CH_HAT, 53: CH_HAT, 59: CH_HAT, 54: CH_HAT,
    49: CH_HAT, 57: CH_HAT,          # crash 归入镲组，视觉上做全弧闪
}

def track_channel(name, ch):
    n = name.lower()
    if 'drum' in n or ch == 9:
        return 'DRUM'
    if 'piano' in n or '钢琴' in n:
        return CH_CHORD
    if 'bass' in n or '贝斯' in n:
        return CH_BASS
    if 'choir' in n or 'vocal' in n or '人声' in n:
        return CH_VOICE
    if 'piccolo' in n or 'flute' in n:
        return CH_VOICE
    if 'guitar' in n or '吉他' in n:
        return CH_GUITAR
    if 'string' in n or 'pad' in n or 'ensemble' in n:
        return CH_OTHER
    return CH_OTHER

# China-X：只有一条钢琴轨（旋律+和弦+低音全在同一轨），按音域拆三组：
#   低音 <= 58 (F#2..A#3)  -> 贝斯组 ch=4，布局 side=-12
#   中音 60..72 (C4..C5)   -> 和弦组 ch=5，布局 side=22
#   高音 >= 73 (C#5 及以上) -> 主旋律组 ch=6，布局 side=0（贴近玩家）
PIANO_BASS_MAX, PIANO_CHORD_MAX = 58, 72

def note_channel(name, note):
    n = name.lower()
    if 'drum' in n or '鼓' in n:
        return 'DRUM'
    if 'piano' in n or '钢琴' in n:
        if note <= PIANO_BASS_MAX:
            return CH_BASS
        if note <= PIANO_CHORD_MAX:
            return CH_CHORD
        return CH_VOICE
    return track_channel(name, 0)

# 降采样窗口（毫秒）。窗口内只保留"最高音 + 最低音"，保住和弦轮廓。
DOWNSAMPLE_MS = {
    CH_CHORD:  60,
    CH_BASS:  120,
    CH_GUITAR: 200,
    CH_OTHER: 200,
    CH_VOICE:   0,   # 0 = 不过采样，全留
}

def build_events(tracks, t2s):
    raw = []
    for tr in tracks:
        if not tr['ons']:
            continue
        for tick, note, vel in tr['ons']:
            ch = note_channel(tr['name'], note)
            ms = int(round(t2s(tick) * 1000))
            if ch == 'DRUM':
                c = DRUM_MAP.get(note)
                if c is None:
                    continue
                raw.append((ms, note, vel, c, tr['name']))
            else:
                raw.append((ms, note, vel, ch, tr['name']))
    raw.sort(key=lambda x: (x[0], x[3]))

    # 按通道 + 时间窗做语义降采样
    out = []
    for c in sorted(set(r[3] for r in raw)):
        items = [r for r in raw if r[3] == c]
        win = DOWNSAMPLE_MS.get(c, 0)
        if win <= 0:
            out.extend(items)
            continue
        bucket = collections.defaultdict(list)
        for r in items:
            bucket[r[0] // win].append(r)
        for k in sorted(bucket):
            grp = bucket[k]
            hi = max(grp, key=lambda r: r[1])
            lo = min(grp, key=lambda r: r[1])
            out.append(hi)
            if lo[1] != hi[1]:
                out.append(lo)
    out.sort(key=lambda x: (x[0], x[3]))
    return out

B36 = '0123456789abcdefghijklmnopqrstuvwxyz'

def _b36(v, width):
    """整数转定宽 base36 字符串。"""
    s = ''
    for _ in range(width):
        s = B36[v % 36] + s
        v //= 36
    if v:
        raise ValueError('base36 溢出：值太大，width=%d' % width)
    return s

def encode_events(events):
    """
    定宽 6 字符/事件编码： dt(3位base36) + pitch(2位base36) + channel(1字符)
      - dt      相对上一事件的毫秒增量，上限 46655ms（46.5 秒），足够覆盖任何间隙
      - pitch   MIDI 音高 0..127
      - channel 1..8 语义通道
    力度字段被丢弃：本曲 MIDI 的 velocity 全部为 100，不含强弱信息，保留纯属浪费字节。
    定宽编码的意义：Lua 端用 string.sub 步进 6 字符即可解析，无分隔符、无 gmatch 开销。
    """
    prev = 0
    parts = []
    for ms, note, vel, ch, _ in events:
        dt = ms - prev
        prev = ms
        if dt > 46655:
            dt = 46655
        parts.append(_b36(dt, 3) + _b36(note, 2) + str(ch))
    return ''.join(parts)

def build_energy(events, total_ms, step_ms=250):
    """能量包络：每 step_ms 一档 0..35 的等级（base36 单字符编码）。"""
    n = total_ms // step_ms + 1
    cnt = [0] * n
    for ms, note, vel, ch, _ in events:
        k = ms // step_ms
        if k < n:
            # 鼓与主旋律权重更高
            cnt[k] += 3 if ch in (CH_KICK, CH_SNARE) else 1
    peak = max(cnt) or 1
    digits = '0123456789abcdefghijklmnopqrstuvwxyz'
    chars = []
    for v in cnt:
        lvl = int(round((v / peak) ** 0.6 * 35))   # 0.6 次幂压缩动态，低频段不至于全黑
        chars.append(digits[lvl])
    return ''.join(chars)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('mid')
    # 默认输出到 miniworld/src/，与 build.py 的输入路径保持一致
    ap.add_argument('--outdir',
                    default=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                                         'miniworld', 'src'))
    ap.add_argument('--name', default='CallYourName')
    a = ap.parse_args()

    fmt, div, tracks, tempos, t2s = parse_midi(a.mid)
    total_ticks = max([e[0] for tr in tracks for e in tr['ons']] + [0])
    total_ms = int(round(t2s(total_ticks) * 1000))

    events = build_events(tracks, t2s)
    beats = encode_events(events)
    energy = build_energy(events, total_ms)

    per_ch = collections.Counter(e[3] for e in events)
    print('source      :', os.path.basename(a.mid))
    print('duration    : %.3f s' % (total_ms / 1000.0))
    print('events      :', len(events))
    for c in sorted(per_ch):
        print('   channel %d : %d' % (c, per_ch[c]))
    print('beats bytes :', len(beats))
    print('energy pts  :', len(energy))
    print('lua payload : %.1f KB' % ((len(beats) + len(energy)) / 1024.0))

    lua = []
    lua.append('-- ============================================================')
    lua.append('-- %s  谱面数据（由 midi2lua.py 从 MIDI 自动生成，勿手改）' % a.name)
    lua.append('-- 总时长 %.3fs ｜ 事件 %d 个 ｜ 通道语义见脚本端 CH_* 常量' % (total_ms / 1000.0, len(events)))
    lua.append('-- BEATS : 定宽 6 字符/事件 = dt(3位base36,毫秒增量) + pitch(2位base36) + channel(1位)')
    lua.append('-- ENERGY: 每 250ms 一档 0..35（base36 单字符）的能量包络')
    lua.append('-- ============================================================')
    lua.append('local Beatmap = {}')
    lua.append('Beatmap.TOTAL_MS = %d' % total_ms)
    lua.append('Beatmap.EVENT_COUNT = %d' % len(events))
    lua.append('Beatmap.ENERGY_STEP_MS = 250')
    STEP = 6 * 200   # 每行 200 个事件，避免单行过长
    for i in range(0, len(beats), STEP):
        seg = beats[i:i + STEP]
        if i == 0:
            lua.append('Beatmap.BEATS = [[%s' % seg)
        else:
            lua.append(seg)
    lua.append(']]')
    for i in range(0, len(energy), 200):
        seg = energy[i:i + 200]
        if i == 0:
            lua.append('Beatmap.ENERGY = [[%s' % seg)
        else:
            lua.append(seg)
    lua.append(']]')
    lua.append('return Beatmap')
    text = '\n'.join(lua) + '\n'

    os.makedirs(a.outdir, exist_ok=True)
    out = os.path.join(a.outdir, 'beatmap_%s.lua' % a.name)
    open(out, 'w', encoding='utf-8').write(text)
    print('written     :', out, '(%.1f KB)' % (len(text.encode('utf-8')) / 1024.0))

if __name__ == '__main__':
    main()
