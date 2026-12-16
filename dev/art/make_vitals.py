# Warlock health and mana arcs from Myles's drawing (dev/art/source/HnMbars.png,
# 2048x512, silver, transparent).
#
#   python -P dev/art/make_vitals.py <repo root>
#
# Writes Media/Vitals/*.tga: health and mana (recoloured; mana flipped upside
# down for the bottom of the screen) cut into left and right halves (each half
# drains toward the middle on its own), their glows, the empty track, the
# arc-shaped masks, the soft "liquid" edge masks, plus the flowing light band,
# a bubble and the spark.
# Prints the arc's spine (its middle line) as y = A*u^2 + B*u + C, with u and y
# 0-1 across and down the texture, for Vitals.lua.
import sys, os, math
from PIL import Image, ImageFilter

root = sys.argv[1]
src = os.path.join(root, "dev", "art", "source", "HnMbars.png")
out = os.path.join(root, "Media", "Vitals")
os.makedirs(out, exist_ok=True)
W, H = 1024, 256
base = Image.open(src).convert("RGBA").resize((W, H), Image.LANCZOS)
px = base.load()

# brightness range of the drawn bar, stretched before recolouring so both the
# darks and the highlights carry through
ls = sorted(0.2126 * r + 0.7152 * g + 0.0722 * b
            for y in range(H) for x in range(0, W, 2)
            for (r, g, b, a) in [px[x, y]] if a > 160)
lo, hi = ls[int(len(ls) * 0.03)], ls[int(len(ls) * 0.995)]

def hexc(s): return tuple(int(s[i:i + 2], 16) for i in (1, 3, 5))
def lerp(a, b, t): return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))

def recolour(stops):
    A, B, C = (hexc(s) for s in stops)
    o = base.copy(); q = o.load()
    for y in range(H):
        for x in range(W):
            r, g, b, a = q[x, y]
            if a == 0: continue
            l = min(1, max(0, (0.2126 * r + 0.7152 * g + 0.0722 * b - lo) / max(1, hi - lo)))
            q[x, y] = (lerp(A, B, l / 0.55) if l < 0.55 else lerp(B, C, (l - 0.55) / 0.45)) + (a,)
    return o

def glow(im):
    g = im.filter(ImageFilter.GaussianBlur(14))
    r, gg, b, a = g.split()
    a = a.point(lambda v: min(255, int(v * 1.6)))
    return Image.merge("RGBA", (r, gg, b, a)).resize((512, 128), Image.LANCZOS)

def flip(im): return im.transpose(Image.FLIP_TOP_BOTTOM)

def save(im, name):
    im.save(os.path.join(out, name + ".tga"))
    print("wrote", name, im.size)

def halves(im, name):
    w, h = im.size
    save(im.crop((0, 0, w // 2, h)), name + "_l")
    save(im.crop((w // 2, 0, w, h)), name + "_r")

health = recolour(["#5A0C14", "#E0303C", "#FFD9D2"])
mana = flip(recolour(["#0C1A5A", "#3D6BFF", "#DCE7FF"]))
halves(health, "health"); halves(glow(health), "health_glow")
halves(mana, "mana"); halves(glow(mana), "mana_glow")

# the liquid edge: stretched over the filled part of each half, solid most of
# the way, then a soft fade over the last 12% at the end it drains from
edge = Image.new("RGBA", (256, 8))
for x in range(256):
    u = x / 255
    a = 1.0 if u < 0.88 else max(0.0, 1 - (u - 0.88) / 0.12)
    a = a * a * (3 - 2 * a)
    for y in range(8): edge.putpixel((x, y), (255, 255, 255, int(255 * a)))
save(edge, "edge_r"); save(edge.transpose(Image.FLIP_LEFT_RIGHT), "edge_l")

# the empty track: dark and faint
track = base.copy(); q = track.load()
for y in range(H):
    for x in range(W):
        r, g, b, a = q[x, y]
        if a: q[x, y] = (int(r * 0.18), int(g * 0.18), int(b * 0.2), int(a * 0.55))
save(track, "track"); save(flip(track), "track_mana")

# masks: white, the arc's own shape in alpha (flowing light and sparks stay on the bar)
alpha = base.split()[3].filter(ImageFilter.GaussianBlur(2)).resize((512, 128), Image.LANCZOS)
mask = Image.merge("RGBA", (Image.new("L", alpha.size, 255),) * 3 + (alpha,))
save(mask, "mask"); save(flip(mask), "mask_mana")

# flowing light: a soft upright band
sheen = Image.new("RGBA", (128, 32))
for x in range(128):
    a = int(255 * math.exp(-((x - 63.5) / 22) ** 2))
    for y in range(32): sheen.putpixel((x, y), (255, 255, 255, a))
save(sheen, "sheen")

# a bubble: thin bright ring, faint inside, a glint top-left
bub = Image.new("RGBA", (32, 32))
for y in range(32):
    for x in range(32):
        d = math.hypot(x - 15.5, y - 15.5)
        a = 0.85 * math.exp(-((d - 12) / 1.4) ** 2) + (0.15 if d < 12 else 0)
        a += 0.9 * math.exp(-(math.hypot(x - 10.5, y - 10.5) / 2.0) ** 2)
        bub.putpixel((x, y), (255, 255, 255, min(255, int(a * 255))))
save(bub, "bubble")

# the spark where it drains from: a soft round glow, white in the middle
sp = Image.new("RGBA", (64, 64))
for y in range(64):
    for x in range(64):
        d = math.hypot(x - 31.5, y - 31.5) / 31.5
        sp.putpixel((x, y), (255, 255, 255, int(255 * max(0, 1 - d) ** 2.2)))
save(sp, "spark")

# the spine: weighted middle row per column, then a parabola (top arc)
xs, ys = [], []
for x in range(0, W, 8):
    tw = ty = 0
    for y in range(H):
        a = px[x, y][3]
        if a > 120: tw += a; ty += a * y
    if tw > 2000: xs.append(x / W); ys.append(ty / tw / H)
n = len(xs)
S = [sum(x ** k for x in xs) for k in range(5)]
T = [sum(y * x ** k for x, y in zip(xs, ys)) for k in range(3)]
# normal equations for y = A u^2 + B u + C
import numpy as np
M = np.array([[S[4], S[3], S[2]], [S[3], S[2], S[1]], [S[2], S[1], S[0]]])
A, B, C = np.linalg.solve(M, np.array([T[2], T[1], T[0]]))
print("spine A=%.5f B=%.5f C=%.5f  (u from %.3f to %.3f; middle y %.3f)" % (A, B, C, xs[0], xs[-1], A * .25 + B * .5 + C))
