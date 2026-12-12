# A frost proc bracket in the style of Myles's arcane drawing: the same crescent
# spine, with faceted ice shards growing out of it instead of lightning.
# Drawn at 4x and scaled down for clean edges.
import sys, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

out = sys.argv[1]
seed = int(sys.argv[2]) if len(sys.argv) > 2 else 6
S = 4
W, H = 300, 520
rng = np.random.default_rng(seed)

A = np.array([262.0, 34.0]); C = np.array([-12.0, 262.0]); B = np.array([266.0, 506.0])
def P(t): return (1 - t) ** 2 * A + 2 * (1 - t) * t * C + t * t * B
def Tan(t):
    d = 2 * (1 - t) * (C - A) + 2 * t * (B - C); return d / np.linalg.norm(d)
def Nrm(t):
    d = Tan(t); return np.array([d[1], -d[0]]) * -1  # outward (left)
def taper(t): return math.sin(math.pi * t) ** 0.6

def sc(p): return (float(p[0]) * S, float(p[1]) * S)

def spine_poly(maxw):
    L, R = [], []
    for i in range(121):
        t = i / 120; p = P(t); n = Nrm(t); w = maxw * taper(t) * (1 + 0.4 * (0.5 - t)) / 2
        L.append(sc(p + n * w)); R.append(sc(p - n * w))
    return L + R[::-1]

def rot(v, a):
    c, s = math.cos(a), math.sin(a); return np.array([v[0] * c - v[1] * s, v[0] * s + v[1] * c])

shards = []  # (light half, dark half, outline)
def shard(base, d, length, width):
    tan = np.array([-d[1], d[0]])
    b1 = base + tan * width / 2; b2 = base - tan * width / 2
    tip = base + d * length
    mid = base + d * length * 0.12
    shards.append(([sc(b1), sc(tip), sc(mid)], [sc(mid), sc(tip), sc(b2)], [sc(b1), sc(tip), sc(b2)]))

up = np.array([0.0, -1.0])
for i in range(19):
    t = 0.06 + 0.88 * (i + rng.uniform(0.15, 0.6)) / 19
    p = P(t); n = Nrm(t); tp = taper(t)
    inside = rng.random() < 0.22
    d = -n if inside else n
    d = d + up * rng.uniform(0.0, 0.55)            # lean up a little
    d = rot(d / np.linalg.norm(d), rng.uniform(-0.25, 0.25))
    L = (rng.uniform(24, 58) if not inside else rng.uniform(8, 20)) * (0.35 + 0.65 * tp)
    wdt = rng.uniform(11, 18) * (0.5 + 0.5 * tp)
    shard(p, d, L, wdt)
    if not inside:                                  # a cluster: smaller crystals fanned beside it
        for k in range(rng.integers(1, 3)):
            fd = rot(d, rng.choice([-1, 1]) * rng.uniform(0.3, 0.6))
            shard(p + Tan(t) * rng.uniform(-6, 6), fd, L * rng.uniform(0.4, 0.7), wdt * 0.7)
    if not inside and L > 30 and rng.random() < 0.7:  # side spike at 50-60 degrees
        q = p + d * L * rng.uniform(0.35, 0.6)
        sd = rot(d, rng.choice([-1, 1]) * rng.uniform(0.8, 1.05))
        shard(q, sd, L * rng.uniform(0.28, 0.45), wdt * 0.55)

def layer():
    return Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))

# glow under everything
gl = layer(); g = ImageDraw.Draw(gl)
g.polygon(spine_poly(20), fill=(120, 190, 255, 255))
for a_, b_, o in shards: g.polygon(o, fill=(110, 180, 255, 230))
gl = gl.filter(ImageFilter.GaussianBlur(10 * S))
gl = Image.alpha_composite(gl, gl)

sh = layer(); s_ = ImageDraw.Draw(sh)
for a_, b_, o in shards:
    s_.polygon(o, fill=(20, 60, 120, 255))                          # dark outline (drawn big)
for a_, b_, o in shards:
    s_.polygon(a_, fill=(226, 244, 255, 245))                       # lit facet
    s_.polygon(b_, fill=(118, 170, 230, 235))                       # shaded facet
    s_.line(o + [o[0]], fill=(24, 70, 135, 255), width=int(1.1 * S))

sp = layer(); p_ = ImageDraw.Draw(sp)
p_.polygon(spine_poly(8), fill=(150, 205, 255, 255))
p_.polygon(spine_poly(3.2), fill=(255, 255, 255, 255))
spg = sp.filter(ImageFilter.GaussianBlur(2.5 * S))

# sparkles
spk = layer(); k_ = ImageDraw.Draw(spk)
for _ in range(8):
    t = rng.uniform(0.08, 0.92); p = P(t) + Nrm(t) * rng.uniform(25, 80) * taper(t) + up * rng.uniform(0, 20)
    r = rng.uniform(2.5, 5)
    cx, cy = sc(p)
    k_.polygon([(cx, cy - r * S), (cx + r * S * 0.22, cy), (cx, cy + r * S), (cx - r * S * 0.22, cy)], fill=(235, 248, 255, 230))
    k_.polygon([(cx - r * S * 0.7, cy), (cx, cy + r * S * 0.18), (cx + r * S * 0.7, cy), (cx, cy - r * S * 0.18)], fill=(235, 248, 255, 230))

# top flare
fl = layer(); f_ = ImageDraw.Draw(fl)
tx, ty = sc(P(0.055))
f_.ellipse([tx - 12 * S, ty - 8 * S, tx + 12 * S, ty + 8 * S], fill=(200, 232, 255, 255))
f_.ellipse([tx - 5 * S, ty - 3.5 * S, tx + 5 * S, ty + 3.5 * S], fill=(255, 255, 255, 255))
fl = fl.filter(ImageFilter.GaussianBlur(3.5 * S))

img = layer()
for lay in (gl, sh, spg, sp, spk, fl):
    img = Image.alpha_composite(img, lay)
img = img.resize((W, H), Image.LANCZOS)
if not (len(sys.argv) > 3 and sys.argv[3] == 'full'): img = img.crop(img.getbbox())
img.save(out)
print("saved", out, img.size)
