# Effect textures for the proc brackets (Media/Procs):
#   burnmask_h.tga is it turned a quarter clockwise (512x256), for the top arc
#   burnmask.tga  256x512 mask: hidden above a ragged, feathered edge across the
#                 middle, shown below. Slid down the bracket to burn it away;
#                 slid sideways to make the edge lick.
#   spark.tga     128x128 white spark with a soft glow and four rays (tinted in code)
#   ember.tga     32x32 soft white dot (tinted in code)
import sys, os, math, random
from PIL import Image, ImageDraw, ImageFilter

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
random.seed(11)

# --- burn mask ---------------------------------------------------------------
W, H = 256, 512
def fbm(x, octaves=5):
    v, amp, tot = 0.0, 1.0, 0.0
    for o in range(octaves):
        f = 2 ** o
        v += amp * (math.sin(x * f * 0.045 + o * 1.7) * 0.6 + math.sin(x * f * 0.11 + o * 3.1) * 0.4)
        tot += amp; amp *= 0.55
    return v / tot
edge = [H / 2 + fbm(x) * 20 + random.uniform(-2.5, 2.5) for x in range(W)]
# a few deeper tongues so it reads as burning, not a wavy line
for _ in range(9):
    c = random.uniform(0, W); w = random.uniform(5, 14); d = random.uniform(10, 26) * random.choice([-1, 1])
    for x in range(W):
        edge[x] += d * math.exp(-((x - c) / w) ** 2)
mask = Image.new("L", (W, H))
px = mask.load()
FEATHER = 9.0
for x in range(W):
    for y in range(H):
        v = (y - edge[x]) / FEATHER + 0.5
        px[x, y] = int(255 * max(0, min(1, v)))
mask = mask.filter(ImageFilter.GaussianBlur(1.2))
Image.merge("RGBA", (mask, mask, mask, mask)).save(os.path.join(out, "burnmask.tga"))
# the same turned a quarter clockwise, for the top arc: hidden to the right of the edge
Image.merge("RGBA", (mask, mask, mask, mask)).rotate(-90, expand=True).save(os.path.join(out, "burnmask_h.tga"))

# --- spark -------------------------------------------------------------------
S, N = 4, 128
c = N * S / 2
glow = Image.new("L", (N * S, N * S)); g = ImageDraw.Draw(glow)
g.ellipse([c - 30 * S, c - 30 * S, c + 30 * S, c + 30 * S], fill=150)
glow = glow.filter(ImageFilter.GaussianBlur(14 * S))
rays = Image.new("L", (N * S, N * S)); r = ImageDraw.Draw(rays)
for ang, ln, wd in ((0, 58, 3.2), (90, 58, 3.2), (45, 26, 2), (135, 26, 2)):
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a); nx, ny = -dy, dx
    pts = [(c + dx * ln * S, c + dy * ln * S), (c + nx * wd * S, c + ny * wd * S),
           (c - dx * ln * S, c - dy * ln * S), (c - nx * wd * S, c - ny * wd * S)]
    r.polygon(pts, fill=255)
rays = rays.filter(ImageFilter.GaussianBlur(1.5 * S))
core = Image.new("L", (N * S, N * S)); k = ImageDraw.Draw(core)
k.ellipse([c - 9 * S, c - 9 * S, c + 9 * S, c + 9 * S], fill=255)
core = core.filter(ImageFilter.GaussianBlur(4 * S))
a = Image.new("L", (N * S, N * S))
pa, pg, pr, pc = a.load(), glow.load(), rays.load(), core.load()
for y in range(N * S):
    for x in range(N * S):
        pa[x, y] = min(255, pg[x, y] + pr[x, y] + pc[x, y])
a = a.resize((N, N), Image.LANCZOS)
white = Image.new("L", (N, N), 255)
Image.merge("RGBA", (white, white, white, a)).save(os.path.join(out, "spark.tga"))

# --- ember -------------------------------------------------------------------
E = 32
dot = Image.new("L", (E * S, E * S)); d_ = ImageDraw.Draw(dot)
d_.ellipse([E * S / 2 - 6 * S, E * S / 2 - 6 * S, E * S / 2 + 6 * S, E * S / 2 + 6 * S], fill=255)
dot = dot.filter(ImageFilter.GaussianBlur(3.5 * S)).resize((E, E), Image.LANCZOS)
w32 = Image.new("L", (E, E), 255)
Image.merge("RGBA", (w32, w32, w32, dot)).save(os.path.join(out, "ember.tga"))
print("fx saved to", out)
