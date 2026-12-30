# -*- coding: utf-8 -*-
"""
构建脚本：把谱面 / 音符块数据 + 共享电路布局内联进脚本模板，
产出可直接粘贴到迷你世界编辑器的单文件。

产物（miniworld/ 下不带 .tpl 的文件）：
  ugc2_MusicBlocks_CallYourName.lua   2.0 电路生成器（铺音乐电路 + 透明玻璃地板 + y 放 415）
  ugc3_UI_CallYourName.lua            3.0 界面组件脚本（总控 415 播放/停止 + 自动寻路 + 临时飞行加速）

占位符：
  --@@BLOCKS@@   注入 blocks_CallYourName.lua
  --@@CIRCUIT@@  注入 circuit_CallYourName.lua（2.0/3.0 共用的布局推算）

用法：
  python tools/build.py
"""
import os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'miniworld', 'src')
OUT = os.path.join(ROOT, 'miniworld')

WIDTH = {'BEATS': 6, 'DATA': 6}


def load_data(prefix, name, varname, field):
    p = os.path.join(SRC, '%s%s.lua' % (prefix, name))
    txt = open(p, encoding='utf-8').read()
    # 内联时去掉末尾的 return，模板里数据是局部变量，后续代码还要用
    txt = re.sub(r'^\s*return\s+%s\s*$' % varname, '', txt, flags=re.M).rstrip() + '\n'

    m = re.search(r'%s\.%s\s*=\s*\[\[([\s\S]*?)\]\]' % (varname, field), txt)
    if not m:
        raise SystemExit('%s 里找不到 %s.%s' % (p, varname, field))
    blob = re.sub(r'\s', '', m.group(1))
    w = WIDTH[field]
    if len(blob) % w != 0:
        raise SystemExit('%s.%s 长度 %d 不是 %d 的倍数，编码有误' % (varname, field, len(blob), w))
    n = len(blob) // w

    m2 = re.search(r'%s\.EVENT_COUNT\s*=\s*(\d+)' % varname, txt)
    if m2 and int(m2.group(1)) != n:
        raise SystemExit('事件数不一致：头部声明 %s，实际解析 %d' % (m2.group(1), n))
    print('  %-8s 校验通过：%d 个事件，%d 字符' % (varname, n, len(blob)))
    return txt, n


def build(name='CallYourName'):
    print('构建 %s' % name)
    blocks, _ = load_data('blocks_', name, 'Blocks', 'DATA')
    circuit_path = os.path.join(SRC, 'circuit_%s.lua' % name)
    circuit = open(circuit_path, encoding='utf-8').read().rstrip()

    # 模板 -> 需要注入的数据表
    TEMPLATES = [
        ('ugc2_MusicBlocks_%s.tpl.lua', {'BLOCKS': blocks, 'CIRCUIT': circuit}),
        ('ugc3_UI_%s.tpl.lua', {'BLOCKS': blocks, 'CIRCUIT': circuit}),
    ]
    for pat, data_map in TEMPLATES:
        tpl_path = os.path.join(SRC, pat % name)
        if not os.path.exists(tpl_path):
            print('  跳过（模板不存在）：%s' % os.path.relpath(tpl_path, ROOT))
            continue
        tpl = open(tpl_path, encoding='utf-8').read()
        out_txt = tpl
        for key, data in data_map.items():
            ph = '--@@%s@@' % key
            # 只替换独占一行的占位符，避免注释里提到占位符时被误注入
            out_txt = re.sub(r'^' + re.escape(ph) + r'$', lambda m: data.rstrip(), out_txt, flags=re.M)
        left = re.findall(r'--@@[A-Z]+@@', out_txt)
        if left:
            raise SystemExit('%s 里还有未替换的占位符：%s' % (tpl_path, ','.join(left)))
        out_name = os.path.basename(tpl_path).replace('.tpl.lua', '.lua')
        out_path = os.path.join(OUT, out_name)
        os.makedirs(OUT, exist_ok=True)
        open(out_path, 'w', encoding='utf-8', newline='\n').write(out_txt)
        kb = len(out_txt.encode('utf-8')) / 1024.0
        print('  写出 %s（%.1f KB）' % (os.path.relpath(out_path, ROOT), kb))
    print('完成。把 miniworld/ 下不带 .tpl 的文件粘进编辑器即可。')


if __name__ == '__main__':
    build(sys.argv[1] if len(sys.argv) > 1 else 'CallYourName')
