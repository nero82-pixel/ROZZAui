# The herb and ore sparkle's rays (Media/Nodes/rays.tga): 256x256, white, tinted in
# code. A soft round glow with uneven rays. Drawn from nothing but maths.
#   python dev/art/make_sparkle.py Media/Nodes
import sys, os
import numpy as np
from PIL import Image

out = sys.argv[1]; os.makedirs(out, exist_ok=True)
N, S = 256, 3
rng = np.random.default_rng(7)
y, x = np.mgrid[0:N * S, 0:N * S]
c = (N * S - 1) / 2
dx, dy = (x - c) / c, (y - c) / c
r, a = np.hypot(dx, dy), np.arctan2(dy, dx)
v = 0.75 * np.exp(-(r / 0.26) ** 2) + 0.28 * np.exp(-(r / 0.5) ** 2)
for i in range(16):
    ang = i * 2 * np.pi / 16 + rng.uniform(-0.12, 0.12)
    ln = rng.uniform(0.5, 0.98) if i % 2 else rng.uniform(0.75, 0.98)
    wd = rng.uniform(0.045, 0.10)
    off = np.angle(np.exp(1j * (a - ang)))
    v += rng.uniform(0.35, 0.65) * np.exp(-(off / wd) ** 2) * np.clip(1 - r / ln, 0, 1) ** 1.1
v *= np.clip((0.99 - r) / 0.12, 0, 1)
al = Image.fromarray((np.clip(v, 0, 1) * 255).astype("uint8")).resize((N, N), Image.LANCZOS)
w = Image.new("L", (N, N), 255)
Image.merge("RGBA", (w, w, w, al)).save(os.path.join(out, "rays.tga"))
