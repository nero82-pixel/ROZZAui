# The window skin: dark leather, aged bronze, crimson enamel, blue gems. All drawn
# here from scratch (no game or addon art): height maps lit from the top left,
# then coloured with a ramp. Sizes in the comments are UI units; the pictures are
# two pixels per unit.
#
#   python -P dev/art/make_skin.py <repo root> [preview folder]
#
# Writes Media/Skin/*.tga. Widgets.lua (W.Art) knows how big each picture is
# inside its texture, so change both together.
import os, math, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
ROOT = sys.argv[1]
OUT = os.path.join(ROOT, "Media", "Skin"); os.makedirs(OUT, exist_ok=True)
PREVIEW = sys.argv[2] if len(sys.argv) > 2 else None
img = {}
S = 4            # drawn at 4 px per unit
hx = lambda s: np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], float)

def box1(a, r, ax):
    a = np.moveaxis(a, ax, 0); n = a.shape[0]; r = min(r, n - 1)
    p = np.concatenate([a[1:r + 1][::-1], a, a[-r - 1:-1][::-1]], 0) if r else a
    c = np.concatenate([np.zeros((1,) + p.shape[1:]), np.cumsum(p, 0)], 0)
    return np.moveaxis((c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1), 0, ax)
def blur(a, sigma):
    r = max(1, int(round(sigma * 1.0)))
    for _ in range(3):
        a = box1(box1(a, r, 0), r, 1)
    return a
def noise(h, w, cell, seed, tile=False):
    g = np.random.default_rng(seed)
    ny, nx = max(2, round(h / cell)), max(2, round(w / cell))
    v = g.random((ny, nx)).astype("float32")
    v = np.pad(v, 3, mode="wrap")
    sy, sx = h / ny, w / nx
    im = Image.fromarray(v).resize((round((nx + 6) * sx), round((ny + 6) * sy)), Image.BICUBIC)
    a = np.asarray(im); oy, ox = round(3 * sy), round(3 * sx)
    return a[oy:oy + h, ox:ox + w] - 0.5
def fbm(h, w, cell, seed, oct=5, gain=0.5):
    t, amp = np.zeros((h, w)), 1.0
    for i in range(oct):
        if cell < 1: break
        t += noise(h, w, cell, seed + i * 31) * amp
        cell /= 2; amp *= gain
    return t
def ramp(v, stops):
    v = np.clip(v, 0, 1); xs = np.linspace(0, 1, len(stops)); cs = [hx(s) for s in stops]
    return np.stack([np.interp(v, xs, [c[i] for c in cs]) for i in range(3)], -1)
def light(h, k=1.0, spec=0.5, power=24, amb=0.16, seed=3, rough=0.10, cav=0.0):
    """height in px -> brightness 0..1"""
    gy, gx = np.gradient(h * k)
    nz = 1 / np.sqrt(gx * gx + gy * gy + 1); nx, ny = -gx * nz, -gy * nz
    L = np.array([-0.46, -0.66, 0.60]); L /= np.linalg.norm(L)
    H = L + np.array([0, 0, 1]); H /= np.linalg.norm(H)
    d = np.clip(nx * L[0] + ny * L[1] + nz * L[2], 0, 1)
    s = np.clip(nx * H[0] + ny * H[1] + nz * H[2], 0, 1) ** power
    v = amb + 0.62 * d + spec * s
    if cav: v += np.clip((h - blur(h, 2.2 * S)) * cav, -0.30, 0.16)
    if rough: v *= 1 + fbm(h.shape[0], h.shape[1], 9 * S, seed, 5, 0.65) * rough * 2
    return v
def save(name, rgb, al, scale=2):
    al = np.clip(al, 0, 1); h, w = al.shape
    size = (round(w / S * scale), round(h / S * scale))
    a = np.dstack([rgb * al[..., None], al * 255]).astype("float32")
    ch = [np.asarray(Image.fromarray(a[..., i]).resize(size, Image.BOX)) for i in range(4)]
    k = np.maximum(ch[3] / 255, 1e-4)
    im = np.dstack([np.clip(c / k, 0, 255) for c in ch[:3]] + [np.clip(ch[3], 0, 255)])
    im[ch[3] < 0.5, :3] = 0
    img[name.replace("_bronze", "")] = Image.fromarray(im.round().astype("uint8"), "RGBA")
def over(rgb1, a1, rgb0, a0):
    a = a1 + a0 * (1 - a1)
    return (rgb1 * a1[..., None] + rgb0 * (a0 * (1 - a1))[..., None]) / np.maximum(a, 1e-5)[..., None], a
def grid(w, h):
    y, x = np.mgrid[:int(h * S), :int(w * S)]
    return (x + 0.5) / S, (y + 0.5) / S
def sdbox(x, y, x0, y0, x1, y1, r=0, cut=0):
    """distance to a box, negative inside; r rounds corners, cut chamfers them"""
    cx, cy, hw, hh = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    dx, dy = np.abs(x - cx) - hw + r, np.abs(y - cy) - hh + r
    d = np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - r
    if cut: d = np.maximum(d, (np.abs(x - cx) - hw + np.abs(y - cy) - hh + cut) / math.sqrt(2))
    return d
aa = lambda d: np.clip(0.5 - d * S, 0, 1)          # coverage from a distance
def tube(d, r): return np.sqrt(np.clip(r * r - d * d, 0, None))   # round bar, d = distance from its middle
def balls(h, pts, x, y):
    """a tapering bar through pts (px, py, radius)"""
    H, W = h.shape
    for px, py, r in pts:
        a, b = max(0, int((px - r) * S) - 1), min(W, int((px + r) * S) + 2)
        c, d = max(0, int((py - r) * S) - 1), min(H, int((py + r) * S) + 2)
        if a >= b or c >= d: continue
        q = r * r - (x[c:d, a:b] - px) ** 2 - (y[c:d, a:b] - py) ** 2
        h[c:d, a:b] = np.maximum(h[c:d, a:b], np.sqrt(np.clip(q, 0, None)))
def spiral(cx, cy, r0, r1, a0, turns, w0, w1, n=170):
    out = []
    for i in range(n):
        t = i / (n - 1); r = r0 * (r1 / r0) ** t; a = a0 + turns * 2 * math.pi * t
        out.append((cx + r * math.cos(a), cy + r * math.sin(a), w0 + (w1 - w0) * t))
    return out
def curve(p0, p1, p2, w0, w1, n=80):
    out = []
    for i in range(n):
        t = i / (n - 1); u = 1 - t
        w = w0 + (w1 - w0) * t
        out.append((u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0], u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1], max(w, 0.15)))
    return out
def gem(x, y, cx, cy, r, stops, facets=8):
    d = np.hypot(x - cx, y - cy); a = np.arctan2(y - cy, x - cx)
    fl = np.cos((np.floor(a / (2 * math.pi / facets)) + 0.5) * 2 * math.pi / facets + math.radians(128)) # which facet
    v = 0.44 + 0.20 * fl * np.clip(d / r, 0, 1) - 0.12 * (y - cy) / r * -1
    v = np.where(d < r * 0.52, 0.55 + 0.28 * ((y - cy) / r) , v)
    v += 0.75 * np.exp(-(((x - cx + r * .30) / (r * .20)) ** 2 + ((y - cy + r * .34) / (r * .15)) ** 2))
    return ramp(v, stops), aa(d - r)

SKINS = {
  "bronze": dict(metal=["#0d0704", "#2f1c0d", "#6d4920", "#b08040", "#e6c277", "#fff4d2"],
                 gem=["#04121f", "#0b3f63", "#1f8fc0", "#7fe0f5", "#f2ffff"], enamel=["#1c0406", "#4d0c14", "#8c1c26", "#c14a48"],
                 strap=["#120c08", "#2a1c13", "#463021", "#6a4c33"]),
}

# ------------------------------------------------------------------ frames
def frame(sk, name="frame"):
    N, C = 192, 64                      # 192 units, 64-unit corners
    x, y = grid(N, N); st = SKINS[sk]
    h = np.zeros_like(x)
    d = sdbox(x, y, 8, 8, N - 8, N - 8, 5)      # outer line of the frame, 8 in from the picture's edge
    plate = aa(d) * aa(-(d + 12.5))
    h += np.where((d < 0) & (d > -12.5), 1.2, 0)
    h = np.maximum(h, 1.0 + tube(d + 1.9, 1.9) * 1.1)
    h = np.maximum(h, 1.0 + tube(d + 11.0, 1.5) * 1.1)
    # rope between the two rails (8 units a twist, so the edges tile)
    along = np.where(np.minimum(np.abs(y - 8), np.abs(N - 8 - y)) < np.minimum(np.abs(x - 8), np.abs(N - 8 - x)), x, y)
    q = (d + 6.4)
    tw = ((along + q * 1.1) % 8) / 8
    rope = tube(q, 3.0) * (0.55 + 0.75 * np.sin(tw * math.pi) ** 0.7)
    h = np.maximum(h, 0.9 + rope * 1.0)
    mask = plate.copy()
    # corner work, one quarter then mirrored
    hc = np.zeros_like(x)
    def both(pts):
        balls(hc, pts, x, y); balls(hc, [(b, a, r) for a, b, r in pts], x, y)
    both(curve((14, 14), (34, 7), (56, 13), 5.2, 0.8))                     # leaf along each rail
    both(curve((16, 18), (34, 16), (46, 22), 3.6, 1.2))
    both(spiral(44.0, 27.0, 6.2, 1.3, -math.pi / 2.2, 1.35, 1.9, 1.5))     # scroll at its tip
    both(curve((18, 18), (30, 21), (33, 31), 3.0, 0.7))
    balls(hc, curve((16, 16), (26, 26), (37, 37), 5.0, 0.5), x, y)          # point into the window
    balls(hc, curve((14, 14), (9, 9), (3.2, 3.2), 6.0, 0.6), x, y)          # and one out of it
    d0 = np.hypot(x - 17, y - 17)
    hc = np.maximum(hc, np.where(d0 < 11.2, 5.0 + tube(d0 - 9.2, 2.0) * 1.2, 0))
    hc = np.where(d0 < 7.4, 4.2, hc)
    hc = np.maximum.reduce([hc, hc[:, ::-1], hc[::-1], hc[::-1, ::-1]])
    corner = np.clip(hc * 2.2, 0, 1)
    h = np.where(hc > 0.12, np.maximum(h, 2.0 + hc * 1.15), h)
    mask = np.maximum(mask, corner)
    hs = blur(h * S * 0.62, 0.5 * S)
    v = light(hs, 0.95, 0.42, 20, 0.10, seed=11, rough=0.16, cav=0.045)
    rgb, al = ramp(v, st["metal"]), mask
    # a thin dark seat round everything, so it sits on the panel
    sh = blur(mask, 2.6 * S); sh = np.clip(sh * 1.5, 0, 0.75) * (sdbox(x, y, 2, 2, N - 2, N - 2) < 40)
    rgb, al = over(rgb, al, np.zeros_like(rgb) + hx("#050302"), sh)
    for cx in (17, N - 17):
        for cy in (17, N - 17):
            g, ga = gem(x, y, cx, cy, 7.0, st["gem"])
            rgb, al = over(g, ga, rgb, al)
    save(name + "_" + sk, rgb, al)

def sframe(sk):
    """lighter frame for small pieces: one rail, pinned corners. 96 units, 28 corners"""
    N = 96; x, y = grid(N, N); st = SKINS[sk]
    d = sdbox(x, y, 6, 6, N - 6, N - 6, 0, 9)
    h = np.where((d < 0) & (d > -5.4), 0.8, 0); h = np.maximum(h, 0.6 + tube(d + 1.6, 1.6)); h = np.maximum(h, 0.5 + tube(d + 4.5, 0.9))
    mask = aa(d) * aa(-(d + 5.4))
    hc = np.zeros_like(x)
    for a in (0, 1):
        p = curve((10, 10), (17, 6.5), (26, 9), 3.0, 0.5); balls(hc, [(b, c, r) for b, c, r in p] if a else [(c, b, r) for b, c, r in p], x, y)
    balls(hc, curve((10, 10), (14, 14), (19, 19), 2.8, 0.4), x, y); balls(hc, curve((10, 10), (7, 7), (3.5, 3.5), 3.2, 0.4), x, y)
    d0 = np.hypot(x - 10.5, y - 10.5); hc = np.maximum(hc, np.where(d0 < 4.6, 2.4 + tube(d0, 4.6) * 0.75, 0))
    hc = np.maximum.reduce([hc, hc[:, ::-1], hc[::-1], hc[::-1, ::-1]])
    h = np.where(hc > 0.1, np.maximum(h, 1.2 + hc), h); mask = np.maximum(mask, np.clip(hc * 2.4, 0, 1))
    v = light(blur(h * S * 0.75, 0.4 * S), 0.95, 0.42, 20, 0.10, seed=5, rough=0.16, cav=0.05)
    sh = np.clip(blur(mask, 1.8 * S) * 1.5, 0, 0.7)
    save("small_" + sk, *over(ramp(v, st["metal"]), mask, np.zeros(x.shape + (3,)), sh))

def card(sk):
    """a tray sunk into the panel. 48 units, 16 corners"""
    N = 48; x, y = grid(N, N); st = SKINS[sk]
    d = sdbox(x, y, 1.5, 1.5, N - 1.5, N - 1.5, 0, 5)
    h = tube(d + 1.0, 1.0)
    v = light(blur(h * S * 0.9, 0.25 * S), 1.0, 0.3, 14, 0.08, seed=9, rough=0.2) * 0.80
    rgb, al = ramp(v, st["metal"]), aa(d) * aa(-(d + 2.0))
    ins = aa(d + 1.9)
    depth = np.clip(1 - (-d - 1.9) / 9, 0, 1) * np.clip(1.15 - y / N, 0.35, 1)
    light_skin = sk == "iron"
    fill = np.zeros(x.shape + (3,)) + (hx("#6b4a22") if light_skin else hx("#050303"))
    fa = ins * ((0.10 + 0.22 * depth ** 1.6) if light_skin else (0.40 + 0.38 * depth ** 1.6))
    save("card_" + sk, *over(rgb, al, fill, fa))

def plaque(sk):
    """nameplate over the top edge. 220x46, 70-unit ends"""
    W, H = 220, 46; x, y = grid(W, H); st = SKINS[sk]
    ex = np.abs(x - W / 2); half = 78
    # a plate with pointed ends
    d = np.maximum(np.abs(y - 23) - 16, (ex - half - 16 + np.abs(y - 23) * 0.95) / 1.38)
    h = np.where(d < 0, 1.4, 0); h = np.maximum(h, np.where(d < 0, 1.0 + tube(d + 2.0, 2.0) * 1.1, 0)); h = np.maximum(h, np.where(d < 0, 0.7 + tube(d + 5.4, 0.9), 0))
    mask = aa(d)
    hc = np.zeros_like(x)
    for s in (0, 1):
        for p in (curve((96, 23), (106, 23), (109.2, 23), 3.6, 0.5), spiral(88, 12.5, 6.5, 1.1, 1.3, -1.3, 1.9, 1.2), spiral(88, 33.5, 6.5, 1.1, -1.3, 1.3, 1.9, 1.2),
                  curve((96, 21), (98, 9), (84, 4.4), 2.6, 0.5), curve((96, 25), (98, 37), (84, 41.6), 2.6, 0.5)):
            balls(hc, [((W / 2 + a) if s else (W / 2 - a), b, r) for a, b, r in p], x, y)
    h = np.where(hc > 0.1, np.maximum(h, 1.8 + hc * 1.1), h); mask = np.maximum(mask, np.clip(hc * 2.2, 0, 1))
    v = light(blur(h * S * 0.7, 0.45 * S), 0.95, 0.42, 20, 0.10, seed=21, rough=0.16, cav=0.045)
    rgb = ramp(v, st["metal"])
    inn = aa(d + 6.4) * (hc < 0.1)
    e = ramp(0.30 + 0.30 * (1 - y / H) + fbm(*x.shape, 14 * S, 4, 5) * 0.16, st["enamel"])
    e *= (0.55 + 0.45 * np.clip((-d - 6.4) / 6, 0, 1))[..., None]
    rgb = rgb * (1 - inn[..., None]) + e * inn[..., None]
    sh = np.clip(blur(mask, 2.4 * S) * 1.5, 0, 0.8)
    save("plaque_" + sk, *over(rgb, mask, np.zeros_like(rgb), sh))

def buttons(sk):
    """60x30, 14-unit corners: main, plain, and their pressed-in glow"""
    st = SKINS[sk]
    for name, body in (("main", st["enamel"]), ("plain", st["strap"])):
        W, H = 60, 30; x, y = grid(W, H)
        d = sdbox(x, y, 1.5, 1.5, W - 1.5, H - 1.5, 0, 6)
        h = np.maximum(np.where(d < 0, 0.4, 0), np.where(d < 0, tube(d + 1.5, 1.5) * 1.2, 0))
        v = light(blur(h * S * 0.85, 0.3 * S), 1.0, 0.45, 18, 0.10, seed=31, rough=0.14)
        rgb = ramp(v, st["metal"]); al = aa(d); inn = aa(d + 2.9)
        g = 0.62 - 0.36 * (y / H) + 0.10 * np.exp(-((y - 6.0) / 2.2) ** 2) + fbm(*x.shape, 8 * S, 6, 5) * 0.10
        g -= 0.30 * np.clip(1 - (-d - 2.9) / 3.0, 0, 1)
        rgb = rgb * (1 - inn[..., None]) + ramp(g, body) * inn[..., None]
        save("btn_%s_%s" % (name, sk), rgb, al)

def toggles(sk):
    W, H = 46, 24; x, y = grid(W, H); st = SKINS[sk]
    for on in (0, 1):
        d = sdbox(x, y, 3, 4, W - 3, H - 4, 8)
        h = np.where(d < 0, tube(d + 1.4, 1.4) * 1.2, 0)
        rgb = ramp(light(blur(h * S * .85, .3 * S), 1, .45, 18, .10, seed=2, rough=.12), st["metal"]); al = aa(d); inn = aa(d + 2.6)
        slot = np.zeros_like(rgb) + (hx("#070504") if not on else 0)
        if on:
            glow = np.exp(-((x - (W - 12)) / 13) ** 2); slot = ramp(0.10 + 0.34 * glow, st["gem"])
        slot = slot * (0.45 + 0.55 * np.clip((y - 6) / 9, 0, 1))[..., None]
        rgb = rgb * (1 - inn[..., None]) + slot * inn[..., None]
        cx = W - 12 if on else 12; dk = np.hypot(x - cx, y - 12)
        hk = np.where(dk < 9.6, 2 + tube(dk - 7.9, 1.7) * 1.3, 0)
        kr = ramp(light(blur(hk * S * .8, .3 * S), 1, .5, 18, .10, seed=8, rough=.12), st["metal"])
        rgb, al = over(kr, aa(dk - 9.6), rgb, al)
        dull = ["#0b0a09", "#1f1c1a", "#38332f", "#5b544d", "#8f877d"]
        g, ga = gem(x, y, cx, 12, 6.5, st["gem"] if on else dull); rgb, al = over(g, ga, rgb, al)
        if on:
            halo = np.exp(-(dk / 8.5) ** 2) * 0.55
            rgb, al = over(rgb, al, np.zeros_like(rgb) + hx(st["gem"][2]), halo)
        save("toggle_%s_%s" % ("on" if on else "off", sk), rgb, al)

def sockets(sk):
    """round setting for a side bar icon, 52 units: plain and lit"""
    N = 52; x, y = grid(N, N); st = SKINS[sk]; d0 = np.hypot(x - 26, y - 26); a = np.arctan2(y - 26, x - 26)
    for lit in (0, 1):
        h = np.where(d0 < 22, 1 + tube(d0 - 19.4, 2.4) * 1.25, 0); h = np.maximum(h, np.where(d0 < 17, 0.4 + tube(d0 - 16.2, 0.9), 0))
        for k in range(4):                                  # four claws
            t = math.pi / 4 + k * math.pi / 2; ux, uy = math.cos(t), math.sin(t)
            balls(h, [(26 + ux * q, 26 + uy * q, 2.9 - abs(q - 20) * 0.42) for q in np.linspace(15.5, 24.6, 40)], x, y)
        mask = np.maximum(aa(d0 - 21.8), np.clip(h * 1.5, 0, 1))
        rgb = ramp(light(blur(h * S * .72, .4 * S), 1, .45, 20, .10, seed=17, rough=.14, cav=.05), st["metal"])
        inn = aa(d0 - 15.4)
        well = ramp(0.16 + 0.34 * (y / N) + fbm(N * S, N * S, 10 * S, 8) * .12, st["strap"]) * (0.35 + 0.65 * np.clip((15.4 - d0) / 7, 0, 1))[..., None]
        if lit: well = ramp(0.62 - 0.46 * (d0 / 15.4) ** 1.5 + fbm(N * S, N * S, 10 * S, 8) * .12, st["gem"][:4])
        rgb = rgb * (1 - inn[..., None]) + well * inn[..., None]
        halo = np.exp(-np.clip(d0 - 17, 0, None) / 3.0) * 0.8 if lit else np.clip(blur(mask, 1.8 * S) * 1.4, 0, .7)
        rgb, al = over(rgb, mask, np.zeros_like(rgb) + (hx(st["gem"][2]) if lit else 0), halo * (d0 < 26))
        save("socket_%s_%s" % ("lit" if lit else "plain", sk), rgb, al)

def ribbon(sk):
    """the chosen page's marker in the list: enamel strap, swallow tail. 80x36, 24 ends"""
    W, H = 80, 36; x, y = grid(W, H); st = SKINS[sk]
    tail = W - 1.5 - 9 * (1 - np.abs(y - H / 2) / (H / 2))
    d = np.maximum(np.maximum(np.abs(y - H / 2) - (H / 2 - 2), 1 - x), (x - tail) * .8)
    h = np.where(d < 0, tube(d + 1.3, 1.3), 0); rgb = ramp(light(blur(h * S * .9, .3 * S), 1, .4, 18, .1, seed=6, rough=.14), st["metal"])
    inn = aa(d + 2.5); g = .56 - .30 * (y / H) + fbm(H * S, W * S, 10 * S, 14) * .16 - .3 * np.clip(1 - (-d - 2.5) / 3, 0, 1)
    dash = (np.abs(d + 4.6) < .45) & ((x % 5) < 3) & (y > 0)
    e = ramp(g, st["enamel"]); e = np.where(dash[..., None], hx(st["metal"][4]) * .8, e)
    rgb = rgb * (1 - inn[..., None]) + e * inn[..., None]
    save("ribbon_" + sk, *over(rgb, aa(d), np.zeros_like(rgb), np.clip(blur(aa(d), 1.5 * S) * 1.2, 0, .6)))

def divider(sk):
    W, H = 260, 16; x, y = grid(W, H); st = SKINS[sk]; h = np.zeros_like(x); c = W / 2
    for s in (-1, 1):
        balls(h, [(c + s * t, 8, max(.25, 1.0 * (1 - t / 128))) for t in np.linspace(10, 126, 400)], x, y)
        balls(h, [(c + s * a, b, r) for a, b, r in spiral(18, 8 - 2.6, 3.0, .8, 1.5, -1.2, 1.0, .7)], x, y)
        balls(h, [(c + s * a, b, r) for a, b, r in spiral(18, 8 + 2.6, 3.0, .8, -1.5, 1.2, 1.0, .7)], x, y)
    dd = np.abs(x - c) + np.abs(y - 8); h = np.maximum(h, np.where(dd < 7.5, (7.5 - dd) * .6, 0))
    rgb = ramp(light(blur(h * S * .8, .25 * S), 1, .45, 18, .12, seed=4, rough=.12), st["metal"])
    save("divider_" + sk, rgb, np.clip(h * 2.4, 0, 1))

def crest(sk):
    """the R medallion, 76 units"""
    N = 76; x, y = grid(N, N); st = SKINS[sk]; c = 38; d0 = np.hypot(x - c, y - c); h = np.where(d0 < 29, 1 + tube(d0 - 26, 3.2) * 1.2, 0)
    h = np.maximum(h, np.where(d0 < 22.6, .6 + tube(d0 - 21.4, 1.0), 0))
    for k in range(8):
        t = k * math.pi / 4; ux, uy = math.cos(t), math.sin(t); L = 37 if k % 2 == 0 else 32.5
        balls(h, [(c + ux * q, c + uy * q, max(.3, (3.6 if k % 2 == 0 else 2.4) * (L - q) / (L - 24))) for q in np.linspace(24, L - .5, 60)], x, y)
        balls(h, [(c + math.cos(t + math.pi / 8) * 26.2, c + math.sin(t + math.pi / 8) * 26.2, 2.0)], x, y) if False else None
    mask = np.maximum(aa(d0 - 28.8), np.clip(h * 1.6, 0, 1))
    rgb = ramp(light(blur(h * S * .7, .45 * S), 1, .45, 20, .10, seed=13, rough=.15, cav=.045), st["metal"])
    inn = aa(d0 - 20.4); e = ramp(.70 - .52 * (d0 / 20.4) ** 1.4 + fbm(N * S, N * S, 12 * S, 3) * .22, st["enamel"])
    rgb = rgb * (1 - inn[..., None]) + e * inn[..., None]
    # the letter, raised
    f = ImageFont.truetype(os.path.join(ROOT, "dev", "art", "source", "Marcellus.ttf"), 34 * S)
    im = Image.new("L", (N * S, N * S)); ImageDraw.Draw(im).text((c * S, c * S + 1 * S), "R", fill=255, font=f, anchor="mm")
    m = np.asarray(im) / 255.0; hl = (blur(m, .5 * S) + blur(m, 1.4 * S)) * 1.6
    lr = ramp(light(hl * S * .8, 1, .5, 14, .20, seed=1, rough=.08) * 1.08, st["metal"])
    sh = np.clip(blur(np.roll(m, (S, S), (0, 1)), 1.0 * S) * .9, 0, .8); rgb = rgb * (1 - sh * inn)[..., None]
    rgb = rgb * (1 - m[..., None]) + lr * m[..., None]
    save("crest_" + sk, *over(rgb, mask, np.zeros_like(rgb), np.clip(blur(mask, 2.4 * S) * 1.4, 0, .75)))

def tab(sk):
    """a tab standing on the page's rail: chosen and not. 60x34, 16 ends"""
    W, H = 60, 34; x, y = grid(W, H); st = SKINS[sk]
    for on in (0, 1):
        d = np.maximum(sdbox(x, y, 1.5, 1.5 + (0 if on else 4), W - 1.5, H + 20, 0, 7), -100)
        h = np.where(d < 0, tube(d + 1.3, 1.3), 0); rgb = ramp(light(blur(h * S * .9, .3 * S), 1, .4, 18, .1, seed=6, rough=.14) * (1 if on else .62), st["metal"])
        inn = aa(d + 2.5); g = (.60 if on else .30) - (.34 if on else .22) * (y / H) + fbm(H * S, W * S, 9 * S, 4) * .12
        rgb = rgb * (1 - inn[..., None]) + ramp(g, st["enamel"] if on else st["strap"]) * inn[..., None]
        save("tab_%s_%s" % ("on" if on else "off", sk), rgb, aa(d))

def closer(sk):
    N = 30; x, y = grid(N, N); st = SKINS[sk]; d0 = np.hypot(x - 15, y - 15)
    h = np.where(d0 < 13, 1 + tube(d0 - 11.2, 1.9) * 1.25, 0); rgb = ramp(light(blur(h * S * .8, .3 * S), 1, .45, 18, .1, seed=2, rough=.12), st["metal"])
    inn = aa(d0 - 9.4); rgb = rgb * (1 - inn[..., None]) + ramp(.62 - .5 * (d0 / 9.4) ** 1.6, st["enamel"]) * inn[..., None]
    hh = np.zeros_like(x)
    for s in (1, -1): balls(hh, [(15 + t, 15 + s * t, 1.25) for t in np.linspace(-4.2, 4.2, 50)], x, y)
    rgb, al = over(ramp(light(blur(hh * S, .3 * S), 1, .5, 14, .3, rough=0) * 1.1, st["metal"]), np.clip(hh * 2, 0, 1), rgb, aa(d0 - 12.9))
    save("close_" + sk, rgb, al)

# ------------------------------------------------------------------ panel fills (seamless)
def fill(name, rgb):
    img[name.replace("_bronze", "")] = Image.fromarray(np.clip(rgb, 0, 255).round().astype("uint8")).convert("RGBA")
def panels():
    n = 512
    # leather: small pebbles
    g = np.random.default_rng(5); k = 3000; px, py = g.random(k) * n, g.random(k) * n
    yy, xx = np.mgrid[:n, :n]; f1 = np.full((n, n), 99.0); f2 = f1.copy()
    for a, b in zip(px, py):
        r = 24; ix = np.arange(int(a) - r, int(a) + r); iy = np.arange(int(b) - r, int(b) + r)
        d = np.hypot(ix[None] - a, iy[:, None] - b); I = np.ix_(iy % n, ix % n); o1, o2 = f1[I], f2[I]
        f2[I] = np.where(d < o1, o1, np.minimum(o2, d)); f1[I] = np.minimum(o1, d)
    hgt = np.clip((f2 - f1) / 5, 0, 1) ** .6 * 1.6 + fbm(n, n, 64, 40, 5) * 5
    def wrapgrad(h):
        return (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2, (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2
    def lit(h, k):
        gy, gx = wrapgrad(h * k); nz = 1 / np.sqrt(gx * gx + gy * gy + 1); return np.clip((gx * .46 + gy * .66 + .60) * nz / 1.0, 0, 1.4)
    big = fbm(n, n, 256, 90, 4, .55)
    v = .60 + (lit(hgt, .55) - .60) * .60 + big * .30
    fill("panel_bronze", ramp(v * .5, ["#0c0806", "#241812", "#3a281c", "#523a28"]))

def slot(sk):
    """item square: a sunk tray, quality colour goes on top in CSS / vertex colour in game"""
    N = 44; x, y = grid(N, N); d = sdbox(x, y, 1, 1, N - 1, N - 1, 3); h = tube(d + 1.5, 1.5)
    rgb = ramp(light(blur(h * S * .8, .25 * S), 1, .4, 16, .1, rough=.12), SKINS[sk]["metal"]) * .8; inn = aa(d + 2.6)
    rgb = rgb * (1 - inn[..., None]) + ramp(.12 + .20 * y / N, ["#000000", "#0d0907", "#2a1d15"]) * inn[..., None]
    save("slot_" + sk, rgb, aa(d))


# ------------------------------------------------------------------ emblems
# solid little carvings, 32 units, one per page (the module's id)
def glyph(name, draw):
    K = 8; im = Image.new("L", (32 * K, 32 * K)); D = ImageDraw.Draw(im)
    p = lambda pts, f=255: D.polygon([(a * K, b * K) for a, b in pts], fill=f)
    o = lambda x0, y0, x1, y1, f=255: D.ellipse([x0 * K, y0 * K, x1 * K, y1 * K], fill=f)
    l = lambda pts, w, f=255: (D.line([(a * K, b * K) for a, b in pts], fill=f, width=int(w * K), joint="curve"),
                               [o(a - w / 2, b - w / 2, a + w / 2, b + w / 2, f) for a, b in (pts[0], pts[-1])])
    draw(p, o, l, D, K)
    m = np.asarray(im.resize((32 * S, 32 * S), Image.BOX)) / 255.0
    for sk in SKINS:
        h = (blur(m, .35 * S) * .7 + blur(m, .9 * S) * 1.2 + blur(m, 2.2 * S) * 1.5) * m
        v = light(h * S * .62, 1, .5, 14, .18, seed=1, rough=.12, cav=.05) * 1.08
        sh = np.clip(blur(np.roll(m, (int(1.0 * S), int(.6 * S)), (0, 1)), .9 * S) * 1.3, 0, .85)
        save("ic_%s_%s" % (name, sk), *over(ramp(v, SKINS[sk]["metal"]), m, np.zeros(m.shape + (3,)), sh))
def bez(p0, p1, p2, n=24): return [(((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]), ((1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1])) for t in np.linspace(0, 1, n)]

def economy(p, o, l, D, K):
    for y, x in ((22, 15), (17, 17), (12, 15)):
        o(x - 10.5, y - 4.6 + 1.6, x + 10.5, y + 4.6 + 1.6, 0); o(x - 10, y - 4 + 1.4, x + 10, y + 4 + 1.4); o(x - 10, y - 4.4, x + 10, y + 3.6, 0); o(x - 9.6, y - 4.4, x + 9.6, y + 3)
    o(10.5, 9.4, 19.5, 13.2, 0); o(11.6, 10, 18.4, 12.6)
def bags(p, o, l, D, K):
    l(bez((10, 11), (16, -2), (22, 11)), 2.2)
    D.rounded_rectangle([4 * K, 10 * K, 28 * K, 28 * K], 4 * K, fill=255); l(bez((4, 15), (16, 27), (28, 15)), 1.3, 0)
    D.rounded_rectangle([12.6 * K, 16.5 * K, 19.4 * K, 24 * K], 1.2 * K, fill=0); D.rounded_rectangle([13.6 * K, 17.5 * K, 18.4 * K, 23 * K], 1 * K, fill=255); o(15, 19, 17, 21.4, 0)
def buffs(p, o, l, D, K):
    c = 16
    for k in range(8):
        t = k * math.pi / 4 - math.pi / 2; L = 14.5 if k % 2 == 0 else 8.6; w = .34 if k % 2 == 0 else .5
        p([(c + L * math.cos(t), c + L * math.sin(t)), (c + 4.6 * math.cos(t + w), c + 4.6 * math.sin(t + w)), (c, c), (c + 4.6 * math.cos(t - w), c + 4.6 * math.sin(t - w))])
    o(11.6, 11.6, 20.4, 20.4, 0); o(12.8, 12.8, 19.2, 19.2)
def combat(p, o, l, D, K):
    for s in (1, -1):
        f = lambda pts: [(16 + s * (a - 16), b) for a, b in pts]
        if s == -1: l(f([(6, 5), (22, 23)]), 5.4, 0)
        p(f([(3, 2.5), (8.4, 4), (23.4, 20.8), (20.4, 23.6), (4.8, 8)])); l(f([(17.6, 26), (26, 18)]), 2.6); l(f([(23, 23.4), (27.4, 28)]), 2.8); o(16 + s * 11.6 - 2.3, 26.2, 16 + s * 11.6 + 2.3, 30.8)
def procs(p, o, l, D, K):
    p(bez((16, 1), (18, 9), (24, 13)) + bez((24, 13), (30, 21), (23, 28)) + bez((23, 28), (16, 33), (9, 28)) + bez((9, 28), (2, 20), (9, 13)) + bez((9, 13), (10, 17), (12.6, 17)) + bez((12.6, 17), (12, 8), (16, 1)))
    p(bez((16.6, 14), (18, 19), (21, 22)) + bez((21, 22), (21.6, 27), (16, 28.4)) + bez((16, 28.4), (10.4, 27), (12, 22)) + bez((12, 22), (15.6, 20), (16.6, 14)), 0)
    p(bez((16.4, 19), (17.4, 22), (18.8, 23.4)) + bez((18.8, 23.4), (18.4, 26.4), (16, 26.8)) + bez((16, 26.8), (13.4, 26), (14, 23.4)) + bez((14, 23.4), (15.8, 22), (16.4, 19)))
def farm(p, o, l, D, K):
    l([(23.6, 10.4), (6.5, 27.5)], 3.2)
    p(bez((9, 5.6), (20, 1.6), (27, 7)) + bez((27, 7), (31.4, 14), (27.6, 24)) + bez((27.6, 24), (26.6, 14), (22.6, 11.2)) + bez((22.6, 11.2), (18, 7), (9, 5.6)))
def finder(p, o, l, D, K):
    p(bez((1.5, 16), (16, 0), (30.5, 16)) + bez((30.5, 16), (16, 32), (1.5, 16))); p(bez((5.4, 16), (16, 4.4), (26.6, 16)) + bez((26.6, 16), (16, 27.6), (5.4, 16)), 0)
    o(9.6, 9.6, 22.4, 22.4); o(12.4, 12.4, 19.6, 19.6, 0); o(14, 14, 18, 18)
def fishing(p, o, l, D, K):
    p(bez((1.5, 17), (10, 5), (22.6, 15)) + bez((22.6, 15), (26, 11), (30.6, 8)) + bez((30.6, 8), (27, 16.6), (30.6, 26)) + bez((30.6, 26), (26, 23), (22.6, 19.6)) + bez((22.6, 19.6), (10, 29), (1.5, 17)))
    p(bez((9, 10.4), (14, 3.4), (19.6, 5)) + bez((19.6, 5), (17, 8), (18.4, 11.6))); p(bez((11, 23.4), (13, 28), (17, 28.4)) + bez((17, 28.4), (15.6, 25), (17, 22)))
    l(bez((10.6, 11.6), (13.4, 17), (10.6, 22.6)), 1.1, 0); o(5.6, 13.4, 8.4, 16.2, 0)
def flight(p, o, l, D, K):
    for i, (a, b, c) in enumerate((((4, 25), (12, 5), (30, 3)), ((6, 26), (14, 13), (28, 11)), ((8, 27), (15, 19), (25, 18.5)), ((9, 28.5), (15, 25), (20.5, 24.8)))):
        q = bez(a, b, c); r = bez(c, ((b[0] + c[0]) / 2 + 2, b[1] + 6.5), (a[0] + 5, a[1] + 1)); l(q + r, 1.5, 0); p(q + r)
def nodes(p, o, l, D, K):
    p(bez((5, 27), (1, 5), (28, 3)) + bez((28, 3), (31, 27), (9, 25))); l(bez((4, 30), (11, 18), (23, 8)), 1.5, 0); l([(3.4, 30), (7.4, 24.4)], 2.2)
    for a, b in (((11, 19), (10, 12)), ((15.4, 14.6), (15.4, 8.4)), ((13, 18), (20, 19)), ((17.6, 13), (23.6, 13.6))): l([a, b], .9, 0)
def social(p, o, l, D, K):
    p(bez((4, 7), (12, 15), (22, 14)) + bez((22, 14), (30, 13), (29, 3)) + bez((29, 3), (32, 24), (18, 25)) + bez((18, 25), (6, 25), (4, 7))); l([(20.4, 13.4), (21.6, 25)], 1.1, 0); l([(12, 13), (10, 22)], 1.1, 0)
    l(bez((9, 24), (16, 34), (24, 23)), 1.5); o(1.4, 4.4, 6.4, 9.4)
def threat(p, o, l, D, K):
    p([(16, 1.5)] + bez((16, 1.5), (22, 6), (28, 5.4)) + bez((28, 5.4), (29, 23), (16, 30.6)) + bez((16, 30.6), (3, 23), (4, 5.4)) + bez((4, 5.4), (10, 6), (16, 1.5)))
    p(bez((16, 5.2), (21, 8.6), (25.4, 8.4)) + bez((25.4, 8.4), (25.6, 21), (16, 27)) + bez((16, 27), (6.4, 21), (6.6, 8.4)) + bez((6.6, 8.4), (11, 8.6), (16, 5.2)), 0)
    o(10.2, 9.6, 21.8, 20); D.rounded_rectangle([12.6 * K, 17 * K, 19.4 * K, 23.4 * K], 1 * K, fill=255); o(11.8, 13, 15, 16.6, 0); o(17, 13, 20.2, 16.6, 0); l([(16, 20.4), (16, 23.6)], .8, 0); p([(16, 16.4), (17, 18.6), (15, 18.6)], 0)
def settings(p, o, l, D, K):
    c = 16
    for k in range(8):
        t = k * math.pi / 4; q = lambda r, a: (c + r * math.cos(t + a), c + r * math.sin(t + a)); p([q(8, -.36), q(14.6, -.17), q(14.6, .17), q(8, .36)])
    o(5.2, 5.2, 26.8, 26.8); o(9.4, 9.4, 22.6, 22.6, 0); o(11.8, 11.8, 20.2, 20.2); o(14.2, 14.2, 17.8, 17.8, 0)
def graphics(p, o, l, D, K):
    D.rounded_rectangle([1.6 * K, 4 * K, 30.4 * K, 28 * K], 3 * K, fill=255); D.rounded_rectangle([4.4 * K, 6.8 * K, 27.6 * K, 25.2 * K], 1.2 * K, fill=0)
    o(19.4, 8.8, 24.8, 14.2); p([(5.4, 24.2), (12.6, 11.4), (19.8, 24.2)]); p([(17.4, 18.4), (19.8, 15.6), (26.6, 24.2), (21, 24.2)])
def stack(p, o, l, D, K):
    for y in (21, 15.5, 10): p([(16, y - 8), (29.4, y), (16, y + 8), (2.6, y)], 0); p([(16, y - 6.6), (27.6, y), (16, y + 6.6), (4.4, y)])
def search(p, o, l, D, K):
    l([(19.6, 19.6), (27.4, 27.4)], 4.2); o(3, 3, 23.4, 23.4); o(6.4, 6.4, 20, 20, 0)
def chevron(p, o, l, D, K):
    p([(9, 4), (14, 4), (25, 16), (14, 28), (9, 28), (18, 16)])
def drop(p, o, l, D, K):
    p(bez((16, 1.5), (19, 10), (25, 17)) + bez((25, 17), (28, 29.4), (16, 30)) + bez((16, 30), (4, 29.4), (7, 17)) + bez((7, 17), (13, 10), (16, 1.5)))
    p(bez((11, 18), (9.6, 25), (15, 26.4)) + bez((15, 26.4), (11.6, 23), (11, 18)), 0)
for f in (economy, bags, buffs, combat, procs, farm, finder, fishing, flight, nodes, social, threat, settings, graphics, stack, search, chevron, drop): glyph(f.__name__, f)

# ------------------------------------------------------------------ textures
for f in (frame, sframe, card, plaque, buttons, toggles, sockets, ribbon, divider, crest, tab, closer, slot): f("bronze")
panels()

def pad(name, w, h):
    """into the top left of a power-of-two texture"""
    im = Image.new("RGBA", (w, h)); im.paste(img[name], (0, 0)); return im
def seam(im, ax):
    """64 units of rail that repeat: the first 8 (one twist) blend in from the 8 that follow"""
    a = np.asarray(im).astype(float); a = np.moveaxis(a, ax, 0); n = 128; o = a[:n].copy()
    t = (np.arange(16) + .5)[:, None, None] / 16; pre = lambda q: np.dstack([q[..., :3] * q[..., 3:] / 255, q[..., 3:]])
    m = pre(a[n:n + 16]) * (1 - t) + pre(a[:16]) * t
    o[:16] = np.dstack([m[..., :3] * 255 / np.maximum(m[..., 3:], 1e-3), m[..., 3:]])
    return Image.fromarray(np.moveaxis(o, 0, ax).clip(0, 255).round().astype("uint8"), "RGBA")

tex = {}
F = img["frame"]                       # 384 px: corners 128, one texture with all four; the rails on their own
c = Image.new("RGBA", (256, 256))
for i, x in enumerate((0, 256)):
    for j, y in enumerate((0, 256)): c.paste(F.crop((x, y, x + 128, y + 128)), (i * 128, j * 128))
tex["frame"] = c
tex["frame_t"] = seam(F.crop((128, 0, 272, 64)), 1); tex["frame_b"] = seam(F.crop((128, 320, 272, 384)), 1)
tex["frame_l"] = seam(F.crop((0, 128, 64, 272)), 0); tex["frame_r"] = seam(F.crop((320, 128, 384, 272)), 0)
tex["panel"] = img["panel"]
for n, w, h in (("small", 256, 256), ("card", 128, 128), ("plaque", 512, 128), ("btn_main", 128, 64), ("btn_plain", 128, 64), ("toggle_on", 128, 64), ("toggle_off", 128, 64),
                ("socket_plain", 128, 128), ("socket_lit", 128, 128), ("ribbon", 256, 128), ("crest", 256, 256), ("tab_on", 128, 128), ("tab_off", 128, 128), ("close", 64, 64), ("slot", 128, 128)):
    tex[n] = pad(n, w, h)
for n in ("economy", "bags", "farm", "nodes", "threat", "buffs", "procs", "combat", "finder", "fishing", "flight", "social", "settings", "graphics"): tex["ic_" + n] = img["ic_" + n]
# a soft light bar (tinted in code) and a window's darker edges
y = (np.arange(32) + .5) / 32; b = np.clip(.98 - .42 * y + .30 * np.exp(-((y - .16) / .09) ** 2) - .25 * np.exp(-((y - 1) / .10) ** 2), 0, 1)
tex["bar"] = Image.fromarray(np.dstack([np.repeat((b * 255)[:, None], 8, 1)] * 3 + [np.full((32, 8), 255.0)]).round().astype("uint8"), "RGBA")
yy, xx = np.mgrid[:128, :128]; q = np.maximum(np.abs(xx - 63.5), np.abs(yy - 63.5)) / 64; q = .5 * q + .5 * np.hypot(xx - 63.5, yy - 63.5) / 90
tex["shade"] = Image.fromarray(np.dstack([np.zeros((128, 128))] * 3 + [np.clip((q - .45) / .55, 0, 1) ** 1.6 * 150]).round().astype("uint8"), "RGBA")
for n, im in tex.items():
    im.save(os.path.join(OUT, n + ".tga"))
    if PREVIEW: im.save(os.path.join(PREVIEW, n + ".png"))
print(len(tex), "textures", sum(os.path.getsize(os.path.join(OUT, n + ".tga")) for n in tex) // 1024, "KB")
