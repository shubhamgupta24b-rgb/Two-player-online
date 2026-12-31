#!/usr/bin/env python3
"""Turns icon.svg and the RivalRooms name into everything the app draws. Run from anywhere, no packages needed.

Writes name.svg, mobile/lib/core/ui/logo_art.dart and the Android splash drawable.
Then, from mobile/:  flutter test tool/render_logo_test.dart   (all the PNG icons)
"""
import math, pathlib, re, struct
import xml.etree.ElementTree as ET
HERE = pathlib.Path(__file__).parent; MOBILE = HERE / '../../mobile'
INK, BLUE, RED = '#101b29', '#56b4ff', '#ff7058'

# --- shapes: (path as absolute M/L/C/Z segments, fill, stroke, width) with '#rrggbb' or '#aarrggbb'
f = lambda x: f'{x:.2f}'.rstrip('0').rstrip('.').replace('-0', '0') if abs(x) < .005 else f'{x:.2f}'.rstrip('0').rstrip('.')
def mul(a, b): return (a[0]*b[0]+a[2]*b[1], a[1]*b[0]+a[3]*b[1], a[0]*b[2]+a[2]*b[3], a[1]*b[2]+a[3]*b[3], a[0]*b[4]+a[2]*b[5]+a[4], a[1]*b[4]+a[3]*b[5]+a[5])
def matrix(t):
    m = (1, 0, 0, 1, 0, 0)
    for name, args in re.findall(r'(\w+)\(([^)]*)\)', t or ''):
        v = [float(x) for x in re.split(r'[ ,]+', args.strip())]
        if name == 'translate': n = (1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0)
        elif name == 'scale': n = (v[0], 0, 0, v[-1], 0, 0)
        else:
            c, s = math.cos(math.radians(v[0])), math.sin(math.radians(v[0])); n = (c, s, -s, c, 0, 0)
            if len(v) == 3: n = mul(mul((1, 0, 0, 1, v[1], v[2]), n), (1, 0, 0, 1, -v[1], -v[2]))
        m = mul(m, n)
    return m
def segments(d):
    t = re.findall(r'[a-zA-Z]|-?(?:\d+\.?\d*|\.\d+)', d); i = 0; x = y = sx = sy = 0.; bend = None; cmd = ''; out = []
    def n():
        nonlocal i; i += 1; return float(t[i-1])
    while i < len(t):
        if t[i].isalpha(): cmd = t[i]; i += 1
        r = cmd.islower(); ox, oy = (x, y) if r else (0, 0); c = cmd.upper(); b = None
        if c == 'M': x, y = ox+n(), oy+n(); sx, sy = x, y; out.append(('M', [(x, y)])); cmd = 'l' if r else 'L'
        elif c == 'L': x, y = ox+n(), oy+n(); out.append(('L', [(x, y)]))
        elif c == 'H': x = ox+n(); out.append(('L', [(x, y)]))
        elif c == 'V': y = oy+n(); out.append(('L', [(x, y)]))
        elif c in 'CS':
            a = (ox+n(), oy+n()) if c == 'C' else ((2*x-bend[0], 2*y-bend[1]) if bend else (x, y))
            b = (ox+n(), oy+n()); x, y = ox+n(), oy+n(); out.append(('C', [a, b, (x, y)]))
        elif c == 'Q':
            q = (ox+n(), oy+n()); e = (ox+n(), oy+n())
            out.append(('C', [(x+2/3*(q[0]-x), y+2/3*(q[1]-y)), (e[0]+2/3*(q[0]-e[0]), e[1]+2/3*(q[1]-e[1])), e])); x, y = e
        elif c == 'Z': out.append(('Z', [])); x, y = sx, sy
        else: raise ValueError(cmd)
        bend = b
    return out
def ellipse(cx, cy, rx, ry):
    a, b = rx*.5523, ry*.5523
    return f'M{cx-rx} {cy}C{cx-rx} {cy-b} {cx-a} {cy-ry} {cx} {cy-ry}C{cx+a} {cy-ry} {cx+rx} {cy-b} {cx+rx} {cy}C{cx+rx} {cy+b} {cx+a} {cy+ry} {cx} {cy+ry}C{cx-a} {cy+ry} {cx-rx} {cy+b} {cx-rx} {cy}Z'
def bake(d, m):
    return ''.join(c + ' '.join(f'{f(m[0]*x+m[2]*y+m[4])} {f(m[1]*x+m[3]*y+m[5])}' for x, y in p) for c, p in segments(d))
def colour(c, o, env):
    if c in (None, 'none'): return None
    c = env[c[6:-1]] if c.startswith('var(') else c
    c = c.lstrip('#'); c = ''.join(q*2 for q in c) if len(c) == 3 else c
    return '#' + (f'{round(255*o):02x}' if o < 1 else '') + c.lower()
def read_svg(text):
    root = ET.fromstring(text); ids = {e.get('id'): e for e in root.iter() if e.get('id')}; out = []
    def walk(e, m, a, env):
        a = dict(a); a.update({k: v for k, v in e.attrib.items() if k not in ('id', 'transform')})
        env = env | dict(re.findall(r'--(\w+):(#\w+)', e.get('style', ''))); m = mul(m, matrix(e.get('transform'))); tag = e.tag.split('}')[1]
        g = lambda k: float(e.get(k, 0)); d = None
        if tag == 'defs': return
        if tag == 'use': return walk(ids[e.get('href')[1:]], m, a, env)
        if tag == 'path': d = e.get('d')
        if tag == 'ellipse': d = ellipse(g('cx'), g('cy'), g('rx'), g('ry'))
        if tag == 'rect': d = f"M-60 -60H160V160H-60Z"  # the floor, with room to spare for masked icons
        if d:
            o = float(e.get('opacity', 1))
            out.append((bake(d, m), colour(a.get('fill', '#000000'), o, env), colour(a.get('stroke'), o*float(a.get('stroke-opacity', 1)), env), float(a.get('stroke-width', 1))*math.hypot(m[0], m[1])))
        for c in e: walk(c, m, a, env)
    groups = []
    for child in root:
        out = []
        walk(child, (1, 0, 0, 1, 0, 0), {}, {})
        if out: groups.append(out)
    return groups

# --- the letters, read straight from the bundled Barlow Condensed
class Font:
    def __init__(s, path):
        b = s.b = path.read_bytes(); n = struct.unpack('>H', b[4:6])[0]
        s.t = {b[12+16*i:16+16*i].decode(): struct.unpack('>I', b[20+16*i:24+16*i])[0] for i in range(n)}
        s.em = s.u('>H', s.t['head']+18); s.long = s.u('>h', s.t['head']+50); s.nh = s.u('>H', s.t['hhea']+34)
        c = s.t['cmap']; s.map = next(o for o in (c+s.u('>I', c+8+8*i) for i in range(s.u('>H', c+2))) if s.u('>H', o) == 4)
    def u(s, k, o): return struct.unpack_from(k, s.b, o)[0]
    def gid(s, ch):
        c, o = ord(ch), s.map; n = s.u('>H', o+6)
        for i in range(0, n, 2):
            if c <= s.u('>H', o+14+i):
                lo = s.u('>H', o+16+n+i); dl = s.u('>h', o+16+2*n+i); p = o+16+3*n+i; r = s.u('>H', p)
                return (c+dl) & 65535 if r == 0 else (s.u('>H', p+r+2*(c-lo))+dl) & 65535
    def glyph(s, ch):
        g = s.gid(ch); adv = s.u('>H', s.t['hmtx']+4*min(g, s.nh-1))
        l = s.t['loca']; o = s.t['glyf']+(s.u('>I', l+4*g) if s.long else 2*s.u('>H', l+2*g)); n = s.u('>h', o); assert n > 0, ch
        ends = [s.u('>H', o+10+2*i) for i in range(n)]; p = o+10+2*n; p += 2+s.u('>H', p); flags = []
        while len(flags) <= ends[-1]:
            q = s.b[p]; p += 1; flags.append(q)
            if q & 8: flags += [q]*s.b[p]; p += 1
        axes = []
        for short, same in ((2, 16), (4, 32)):
            v, a = 0, []
            for q in flags:
                if q & short: v += s.b[p] if q & same else -s.b[p]; p += 1
                elif not q & same: v += s.u('>h', p); p += 2
                a.append(v)
            axes.append(a)
        pts = list(zip(axes[0], axes[1], [q & 1 for q in flags])); d = ''; st = 0
        for e in ends:
            c = pts[st:e+1]; st = e+1; full = []
            for i, a in enumerate(c):
                b = c[(i+1) % len(c)]; full.append(a)
                if not a[2] and not b[2]: full.append(((a[0]+b[0])/2, (a[1]+b[1])/2, 1))
            k = next(i for i, a in enumerate(full) if a[2]); full = full[k:]+full[:k+1]; d += f'M{full[0][0]} {full[0][1]}'; i = 1
            while i < len(full):
                if full[i][2]: d += f'L{full[i][0]} {full[i][1]}'; i += 1
                else: d += f'Q{full[i][0]} {full[i][1]} {full[i+1][0]} {full[i+1][1]}'; i += 2
            d += 'Z'
        return d, adv

def name():
    font = Font(MOBILE/'assets/fonts/BarlowCondensed-Bold.ttf'); size = 98; k = size/font.em; cap = 700*k; W = 300
    kern = {'VA': -5, 'IV': 1, 'AL': 1}; back, front = [], []
    def letter(d, col): back.append((bake(d, (1, 0, 0, 1, 0, 8)), INK, INK, 11)); front.append((d, None, INK, 11)); front.append((d, col, None, 0))
    def line(word, base, col):
        x, parts = 0, []
        for i, ch in enumerate(word):
            if ch == 'O': parts.append((None, x+1)); x += 58; continue
            d, adv = font.glyph(ch); x += kern.get(word[i-1:i+1], 0) if i else 0
            parts.append((bake(d, (k, 0, 0, -k, x, base)), 0)); x += adv*k+2
        shift = (W-x)/2; heads = 0
        for d, at in parts:
            if d: letter(bake(d, (1, 0, 0, 1, shift, 0)), col)
            else: rival(shift+at+28, base-cap/2, cap/2, heads); heads += 1
    def rival(cx, cy, h, second):
        """An O that is one of the two rivals: the first the right way up, the second upside down."""
        w = 26.5; m = (1, 0, 0, 1, cx, cy); m = mul(m, (-1, 0, 0, -1, 0, 0)) if second else m
        body = f'M{-w} {-h+25}C{-w} {-h+7} {-w+9} {-h-1} 0 {-h-1}S{w} {-h+7} {w} {-h+25}V{h-24}C{w} {h-7} {w-9} {h+1} 0 {h+1}S{-w} {h-7} {-w} {h-24}Z'
        d = bake(body, m); letter(d, RED if second else BLUE)
        for q, fill, stroke, sw in [
            (f'M{-w+7} {-h+19}Q{-w+9} {-h+9} {-w+18} {-h+7}', None, '#bfffffff', 4.2),
            (ellipse(-8.5, 1, 9, 11.5), '#fff7df', INK, 4), (ellipse(12, 1, 9, 11.5), '#fff7df', INK, 4),
            ('M-5.5 0V4M15 0V4', None, INK, 7.5), ('M-19-15-3-9.500M22-14 9-9.500', None, INK, 5), ('M-6 20Q4 25 12 18', None, INK, 4.2)]:
            front.append((bake(q, m), fill, stroke, sw))
    line('RIVAL', 82, BLUE); line('ROOMS', 170, RED)
    return (W, 188), back+front

def svg(size, shapes):
    c = lambda a, v: '' if not v else f' {a}="#{v[-6:]}"' + (f' {a}-opacity="{int(v[1:3], 16)/255:.2f}"' if len(v) == 9 else '')
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {size[0]} {size[1]}"><g stroke-linecap="round" stroke-linejoin="round">' + ''.join(
        f'<path d="{d}"' + (c('fill', a) or ' fill="none"') + c('stroke', s) + (f' stroke-width="{f(w)}"' if s else '') + '/>' for d, a, s, w in shapes) + '</g></svg>\n'
def dart_shape(shape):
    h = lambda v: '0x' + (v[1:] if len(v) == 9 else 'ff'+v[1:]).upper()
    d, a, s, w = shape
    return f"FlatShape('{d}'" + (f', fill: {h(a)}' if a else '') + (f', stroke: {h(s)}, width: {f(w)}' if s else '') + ')'

def dart(n, doc, shapes):
    return f'/// {doc}\nconst {n} = <FlatShape>[\n' + ''.join(f'  {dart_shape(shape)},\n' for shape in shapes) + '];\n'

if __name__ == '__main__':
    tile, red, blue = read_svg((HERE/'icon.svg').read_text().replace('xlink:href', 'href')); size, word = name()
    icon = tile + red + blue
    (HERE/'name.svg').write_text(svg(size, word))
    (MOBILE/'lib/core/ui/logo_art.dart').write_text("// Made by docs/app-logo/make_logo.py. Change icon.svg or that script, not this file.\nimport 'flat_art.dart';\n\n"
        + f'const logoRedFloor = {dart_shape(red[0])};\n'
        + f'const logoBlueFloor = {dart_shape(blue[0])};\n\n'
        + dart('logoRedRival', 'The far rival, upside down on the 100-unit tile.', red[1:]) + '\n'
        + dart('logoBlueRival', 'The near rival, upright on the 100-unit tile.', blue[1:]) + '\n'
        + '/// The two rivals, with floor art that extends past the tile for masked icons.\n'
        + f'const logoIconArt = <FlatShape>[\n  {dart_shape(tile[0])},\n'
        + '  logoRedFloor,\n  ...logoRedRival,\n  logoBlueFloor,\n  ...logoBlueRival,\n];\n\n'
        + dart('logoNameArt', f'"RIVAL ROOMS", its two Os being the rivals. {size[0]} by {size[1]} units.', word))
    a = lambda v: '#' + v[1:].upper()
    k = 1.86; t = 144-50*k  # the splash shows a 192-unit circle out of 288
    (MOBILE/'android/app/src/main/res/drawable/rivalrooms_splash.xml').write_text('''<?xml version="1.0" encoding="utf-8"?>
<!-- Made by docs/app-logo/make_logo.py -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="288dp"
    android:height="288dp"
    android:viewportWidth="288"
    android:viewportHeight="288">
    <group>
        <clip-path android:pathData="''' + bake(ellipse(144, 144, 92, 92), (1, 0, 0, 1, 0, 0)) + '" />\n' + ''.join(
        f'        <path android:pathData="{bake(d, (k, 0, 0, k, t, t))}"' + (f' android:fillColor="{a(q)}"' if q else '')
        + (f' android:strokeColor="{a(s)}" android:strokeWidth="{f(w*k)}" android:strokeLineCap="round" android:strokeLineJoin="round"' if s else '') + ' />\n' for d, q, s, w in icon)
        + '    </group>\n</vector>\n')
