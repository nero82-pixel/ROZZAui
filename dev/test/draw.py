#!/usr/bin/env python3
"""Draw ROZZAui's windows without the game.

    pip install lupa pillow numpy     (once)
    python dev/test/draw.py <folder for the pictures> [scene ...]

Lays the real frames out on wow_mock.lua + draw.lua and paints them with the
real textures and fonts. scenes.lua says what to open. Also lists words that
are cut off or drawn over other words. Game icons are plain coloured squares.
"""
import os, re, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from lupa import LuaRuntime

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.abspath(os.path.join(here, "..", ".."))
out = sys.argv[1]; only = sys.argv[2:]
os.makedirs(out, exist_ok=True)
Z = 1.5  # pixels to a UI unit

fonts, texes = {}, {}
def media(path): return os.path.join(root, path.replace("\\", "/").split("ROZZAui/", 1)[-1])
def font(path, size):
    k = (path, round(size * 4))
    if k not in fonts:
        p = media(path) if "ROZZAui" in path else os.path.join(root, "Media", "Cabin-Regular.ttf")
        fonts[k] = ImageFont.truetype(p, max(1, size))
    return fonts[k]
CODE = re.compile(r"\|c([0-9a-fA-F]{8})|\|r|\|T([^|]*)\|t|\|H[^|]*\|h|\|h|\n")
def runs(text, base):
    """[(words, colour) | (None, inline picture) | ("\\n", None)]"""
    o, col, at = [], base, 0
    for m in CODE.finditer(text):
        if m.start() > at: o.append((text[at:m.start()], col))
        at = m.end(); g = m.group(0)
        if m.group(1): c = m.group(1); col = tuple(int(c[i:i + 2], 16) for i in (2, 4, 6))
        elif g == "|r": col = base
        elif m.group(2) is not None: o.append((None, m.group(2)))
        elif g == "\n": o.append(("\n", None))
    if at < len(text): o.append((text[at:], col))
    return o
def pic(spec, size):
    n = spec.split(":"); w = float(n[1]) if len(n) > 1 and n[1] else 0
    return n[0], (float(n[2]) if len(n) > 2 and n[2] else w) or size, n
def lines(path, size, text, width, maxl):
    """Broken into lines, each a list of (words, colour)"""
    f = font(path, size * 4); o, cur, x = [], [], 0.0
    for w, c in runs(text, None):
        if w == "\n": o.append(cur); cur, x = [], 0.0; continue
        if w is None: cur.append((w, c)); x += pic(c, size)[1]; continue
        for part in re.findall(r"\s+|[^\s]+", w):
            pw = f.getlength(part) / 4
            if width and x + pw > width + 0.6 and cur and part.strip():
                while len(cur) > 1 and cur[-1][0] and not cur[-1][0].strip(): cur.pop()
                o.append(cur); cur, x = [], 0.0
            if not cur and o and not part.strip(): continue
            cur.append((part, c)); x += pw
    o.append(cur)
    return o[:maxl] if maxl else o
def width_of(path, size, line):
    f = font(path, size * 4)
    return sum(pic(c, size)[1] if w is None else f.getlength(w) / 4 for w, c in line)
def measure(path, size, text): return max(width_of(path, size, l) for l in lines(path, size, text, 0, 0))
def nlines(path, size, text, width, maxl): return len(lines(path, size, text, width, int(maxl)))

def texture(path):
    k = str(path)
    if k in texes: return texes[k]
    im = None
    if isinstance(path, str) and "ROZZAui" in path:
        p = media(path)
        for e in ("", ".tga", ".blp"):
            if os.path.isfile(p + e): im = Image.open(p + e).convert("RGBA"); break
        if im is None: print("  MISSING TEXTURE", path)
    elif isinstance(path, str) and "WHITE8" in path.upper(): im = Image.new("RGBA", (8, 8), "white")
    if im is None:  # something of the game's
        h = abs(hash(k)) if not k.isdigit() else int(k) * 2654435761
        c = np.array([90 + h % 90, 80 + h // 97 % 90, 80 + h // 9973 % 100])
        y, x = np.mgrid[0:64, 0:64]; v = 1.15 - (x + y) / 170
        im = Image.fromarray(np.dstack([np.clip(c[i] * v, 0, 255) for i in range(3)] + [np.full((64, 64), 255)]).astype("uint8"), "RGBA")
    texes[k] = im
    return im

def paint(cv, d, ox, oy, notes):
    """cv: float canvas, premultiplied over an opaque ground"""
    H, W = cv.shape[:2]
    def X(v): return (v - ox) * Z
    def Y(v): return (oy - v) * Z
    clip = (0, 0, W, H)
    if d.clip: clip = (max(0, round(X(d.clip[1]))), max(0, round(Y(d.clip[4]))), min(W, round(X(d.clip[3]))), min(H, round(Y(d.clip[2]))))
    def lay(im, x, y, add=False):
        x0, y0, x1, y1 = max(clip[0], x), max(clip[1], y), min(clip[2], x + im.shape[1]), min(clip[3], y + im.shape[0])
        if x1 <= x0 or y1 <= y0: return
        s = im[y0 - y:y1 - y, x0 - x:x1 - x]; a = s[..., 3:4]
        v = cv[y0:y1, x0:x1]
        v[:] = v + s[..., :3] * a if add else v * (1 - a) + s[..., :3] * a
    if d.kind == "tex":
        x0, y0, x1, y1 = round(X(d.l)), round(Y(d.t)), round(X(d.r)), round(Y(d.b))
        w, h = max(1, x1 - x0), max(1, y1 - y0)
        if d.solid:
            c = [d.solid[i] for i in (1, 2, 3, 4)]
            im = np.empty((h, w, 4)); im[:] = c
        else:
            t = texture(d.tex); tc = [d.tc[i] for i in range(1, len(d.tc) + 1)] if d.tc else [0, 1, 0, 1]
            if len(tc) == 8: tc = [tc[0], tc[4], tc[1], tc[3]]
            tw, th = t.size
            u0, u1, v0, v1 = tc[0] * tw, tc[1] * tw, tc[2] * th, tc[3] * th
            if d.rep and (u1 > tw + .5 or v1 > th + .5):
                nx, ny = int(np.ceil(u1 / tw)), int(np.ceil(v1 / th)); big = Image.new("RGBA", (tw * nx, th * ny))
                for i in range(nx):
                    for j in range(ny): big.paste(t, (i * tw, j * th))
                t = big
            fl, fv = u1 < u0, v1 < v0
            box = (min(u0, u1), min(v0, v1), max(u0, u1), max(v0, v1))
            if box[2] - box[0] < .01 or box[3] - box[1] < .01: return
            # premultiplied, so see-through edges don't darken
            a = np.asarray(t).astype("float32") / 255; a = np.dstack([a[..., :3] * a[..., 3:], a[..., 3]])
            im = np.dstack([np.asarray(Image.fromarray(a[..., i]).resize((w, h), Image.BILINEAR if w * h > (box[2] - box[0]) * (box[3] - box[1]) else Image.BOX, box=box)) for i in range(4)])
            al = np.maximum(im[..., 3:], 1e-6); im = np.dstack([im[..., :3] / al, im[..., 3]])
            if fl: im = im[:, ::-1]
            if fv: im = im[::-1]
            if d.grey: im[..., :3] = im[..., :3].mean(axis=2, keepdims=True)
        im = im.copy()
        if d.vc and not d.solid: im *= [d.vc[i] for i in (1, 2, 3, 4)]
        im[..., 3] *= d.alpha
        lay(im, x0, y0, d.blend == "ADD")
        return
    s = d.s; w = (d.r - d.l) / s
    ls = lines(d.font, d.size, d.text, w if d.wrap else 0, int(d.maxl))
    base = tuple(int(255 * min(1, d.col[i])) for i in (1, 2, 3))
    plain = CODE.sub("", d.text)
    Q = 3; f = font(d.font, d.size * s * Z * Q)  # drawn big, then shrunk: letter widths come out true
    lh = (d.size + d.gap) * s
    total = lh * len(ls)
    top = d.t if d.jv == "TOP" else d.b + total if d.jv == "BOTTOM" else (d.t + d.b + total) / 2
    if d.wrap and total > (d.t - d.b) + lh * .5: notes.append(("too tall", plain, d.l, d.t))
    for i, l in enumerate(ls):
        lw = width_of(d.font, d.size, l)
        if d.bound and lw > w + 1:
            notes.append(("cut off", plain, d.l, d.t))
            cut = []; x = 0; dots = f.getlength("...") / s / Z / Q
            for part, c in l:
                if part is None: cut.append((part, c)); continue
                for ch in part:
                    cw = f.getlength(ch) / s / Z / Q
                    if x + cw + dots > w: break
                    cut.append((ch, c)); x += cw
                else: continue
                break
            l = cut + [("...", None)]; lw = min(w, x + dots)
        x = d.l if d.jh == "LEFT" else d.r - lw * s if d.jh == "RIGHT" else (d.l + d.r - lw * s) / 2
        px, py = X(x), Y(top - lh * i)
        ww, hh = int(lw * s * Z) + 14, int(lh * Z * 1.7) + 8
        im = Image.new("RGBA", (ww * Q, hh * Q)); g = ImageDraw.Draw(im)
        asc, desc = f.getmetrics(); ty = 3 * Q + (lh * Z * Q - (asc + desc)) / 2
        for p, col in ((1.4 * Q, (0, 0, 0, 190)), (0, None)):
            at = (3 + px % 1) * Q
            for part, c in l:
                if part is None:
                    path, pw, n = pic(c, d.size)
                    if not p:
                        t = texture(path); k = max(1, int(pw * s * Z * Q))
                        if len(n) > 10 and t.size == (int(n[5]), int(n[6])): t = t.crop((int(n[7]), int(n[9]), int(n[8]), int(n[10])))
                        t = t.resize((k, k))
                        if len(n) > 13: t = Image.fromarray((np.asarray(t) * np.array([int(n[11]) / 255, int(n[12]) / 255, int(n[13]) / 255, 1])).astype("uint8"), "RGBA")
                        im.alpha_composite(t, (int(at), max(0, int(3 * Q + (lh * Z * Q - k) / 2))))
                    at += pw * s * Z * Q; continue
                g.text((at + p, ty + p), part, font=f, fill=col or (c or base) + (255,)); at += f.getlength(part)
        im = im.convert("RGBa").resize((ww, hh), Image.BOX).convert("RGBA")
        a = np.asarray(im).astype("float32") / 255; a = a.copy(); a[..., 3] *= d.alpha * d.col[4]
        lay(a, int(px) - 3, round(py) - 3)
        b = (x, top - lh * (i + 1), x + lw * s, top - lh * i)
        if d.clip: b = (max(b[0], d.clip[1]), max(b[1], d.clip[2]), min(b[2], d.clip[3]), min(b[3], d.clip[4]))
        if b[2] > b[0] and b[3] > b[1]: notes.append(("at", plain, b, d.alpha, d.strata))

L = LuaRuntime(unpack_returned_tuples=True)
g = L.globals(); g.ROOT = root; g.MEASURE = measure; g.LINES = nlines
for f in ("wow_mock.lua", "draw.lua", "scenes.lua"): L.execute(open(os.path.join(here, f), encoding="utf8").read())

def ground(w, h):
    y = np.linspace(0, 1, h)[:, None, None]; return np.tile(np.array([0.17, 0.20, 0.26]) * (1 - y) + np.array([0.30, 0.27, 0.22]) * y, (1, w, 1)).astype("float32")

for i in range(1, len(g.SCENES) + 1):
    name = g.SCENES[i][1]
    if only and not any(name.startswith(o) for o in only): continue
    ok = L.eval("function(i) return xpcall(SCENES[i][2], debug.traceback) end")(i)
    if ok is not True and ok[0] is not True: print(name, "FAILED", ok[1]); continue
    roots = ok[1] if isinstance(ok, tuple) else None
    if not roots: print(name, "nothing to draw"); continue
    dl = g.DRAWLIST(roots); items = [dl[k] for k in range(1, len(dl) + 1)]
    if not items: print(name, "empty"); continue
    seen = [d for d in items if not d.clip and d.r - d.l < 1900] or items
    l, r = min(d.l for d in seen) - 14, max(d.r for d in seen) + 14; b, t = min(d.b for d in seen) - 14, max(d.t for d in seen) + 14
    l, r, b, t = max(l, -40), min(r, 1960), max(b, -40), min(t, 1120)
    cv = ground(int((r - l) * Z), int((t - b) * Z)); notes = []
    for d in items: paint(cv, d, l, t, notes)
    Image.fromarray((np.clip(cv, 0, 1) * 255).astype("uint8")).save(os.path.join(out, name + ".png"))
    print("%s  %dx%d" % (name, r - l, t - b))
    for n in notes:
        if n[0] != "at": print("   %s: %r" % (n[0], n[1][:90]))
    at = [n for n in notes if n[0] == "at" and n[3] > .05]
    for a in range(len(at)):
        for c in range(a + 1, len(at)):
            p, q = at[a], at[c]
            if p[4] != q[4]: continue
            ox, oy = min(p[2][2], q[2][2]) - max(p[2][0], q[2][0]), min(p[2][3], q[2][3]) - max(p[2][1], q[2][1])
            if ox > 1.5 and oy > 3: print("   over each other: %r / %r" % (p[1][:50], q[1][:50]))
