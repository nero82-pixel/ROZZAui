# A fire proc bracket in the style of Myles's arcane drawing: the same crescent
# spine (white-hot core, coloured body), but flame tongues licking up and out
# instead of lightning. Rendered as a heat field mapped through a fire ramp.
import sys
import numpy as np
from PIL import Image, ImageFilter

out = sys.argv[1]
seed = int(sys.argv[2]) if len(sys.argv) > 2 else 4
W, H = 300, 520
rng = np.random.default_rng(seed)

# spine: same shape as the arcane drawing (top-right tip, bows left, bottom-right tip)
A = np.array([262.0, 34.0]); C = np.array([-12.0, 262.0]); B = np.array([266.0, 506.0])
T = np.linspace(0, 1, 500)
P = ((1 - T)[:, None] ** 2) * A + (2 * (1 - T) * T)[:, None] * C + (T ** 2)[:, None] * B
D = 2 * (1 - T)[:, None] * (C - A) + 2 * T[:, None] * (B - C)
Nrm = np.stack([-D[:, 1], D[:, 0]], 1); Nrm /= np.linalg.norm(Nrm, axis=1, keepdims=True)  # points left (outward)

ys, xs = np.mgrid[0:H, 0:W].astype(np.float64)
pts = np.stack([xs.ravel(), ys.ravel()], 1)
dist = np.full(len(pts), 1e9); tnear = np.zeros(len(pts)); side = np.zeros(len(pts))
for i in range(0, len(T), 25):
    seg = P[i:i + 25]
    dd = np.linalg.norm(pts[:, None, :] - seg[None, :, :], axis=2)
    j = dd.argmin(1); m = dd[np.arange(len(pts)), j]
    better = m < dist
    dist[better] = m[better]; tnear[better] = T[i + j[better]]
    v = pts[better] - P[i + j[better]]
    side[better] = np.sign((v * Nrm[i + j[better]]).sum(1))
dist = dist.reshape(H, W); tnear = tnear.reshape(H, W); side = side.reshape(H, W)

def noise(sx, sy, octaves=4):
    tot = np.zeros((H, W)); amp = 1.0; norm = 0
    for o in range(octaves):
        gw, gh = int(W / sx * 2 ** o) + 3, int(H / sy * 2 ** o) + 3
        g = rng.random((gh, gw))
        fx = xs / W * (gw - 3); fy = ys / H * (gh - 3)
        x0 = fx.astype(int); y0 = fy.astype(int); tx = fx - x0; ty = fy - y0
        tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty)
        a = g[y0, x0] * (1 - tx) + g[y0, x0 + 1] * tx
        b = g[y0 + 1, x0] * (1 - tx) + g[y0 + 1, x0 + 1] * tx
        tot += amp * (a * (1 - ty) + b * ty); norm += amp; amp *= 0.5
    return tot / norm

taper = np.sin(np.pi * tnear) ** 0.6
top = np.exp(-((tnear - 0.03) / 0.06) ** 2)          # flare at the top tip

core = np.exp(-(dist / (2.2 * taper + 0.6)) ** 2)
body = np.exp(-(dist / (6.5 * taper + 1.2)) ** 2)
glow = np.exp(-(dist / (16 * taper + 3)) ** 2)

# flame tongues: outward from the spine, leaning up, ragged with noise
n1 = noise(26, 22); n2 = noise(7, 38, 3)
reach = 78 * taper * (0.55 + 0.9 * n1)
lean = tnear - dist / 900.0                          # further out = further up
tongue = 0.5 + 0.5 * np.cos(2 * np.pi * (lean * 11 + n1 * 1.4))
reach *= 0.22 + 0.78 * tongue ** 2.6
reach = np.where(side > 0, reach, reach * 0.28)      # small licks on the inside
f = np.clip(1 - dist / np.maximum(reach, 1e-3), 0, 1)
flame = (f ** 1.15) * (0.5 + 0.75 * n2) * 1.12

heat = np.maximum.reduce([core * 1.15, body * 0.85, glow * 0.38, flame * 0.9]) + top * 0.9 * glow
heat = np.clip(heat, 0, 1.2)

# embers drifting up and out
emb = np.zeros((H, W))
for _ in range(22):
    t = rng.uniform(0.08, 0.9); i = int(t * (len(T) - 1))
    d = rng.uniform(30, 95) * np.sin(np.pi * t) ** 0.5
    ex, ey = P[i] + Nrm[i] * d + np.array([0, -rng.uniform(5, 40)])
    r = rng.uniform(0.7, 1.5)
    emb = np.maximum(emb, rng.uniform(0.5, 1) * np.exp(-((xs - ex) ** 2 + (ys - ey) ** 2) / (r * r)))
heat = np.maximum(heat, emb * 0.85)

# fire ramp: heat -> colour
stops = np.array([0.0, 0.12, 0.32, 0.55, 0.8, 1.0])
cols = np.array([[90, 10, 4], [150, 24, 6], [235, 80, 14], [255, 150, 40], [255, 222, 120], [255, 252, 235]], float)
rgb = np.stack([np.interp(heat, stops, cols[:, k]) for k in range(3)], -1)
alpha = np.clip(heat / 0.32, 0, 1) ** 1.2
img = np.dstack([rgb, alpha * 255]).astype(np.uint8)
im = Image.fromarray(img, "RGBA")
if not (len(sys.argv) > 3 and sys.argv[3] == 'full'): im = im.crop(im.getbbox())
im.save(out)
print("saved", out, im.size)
