# Warlock health and mana globes from Myles's drawing (dev/art/source/globe.png,
# 1024x1024, silver, transparent; the ball is 311px round the middle).
#
#   python -P dev/art/make_globes.py <repo root> [preview.png]
#
# Writes Media/Vitals/*.tga. Sizes are small on purpose: the globes are about
# 56px on screen and the game doesn't smooth big textures drawn small.
#   health, mana        the ball, recoloured (fills its texture edge to edge)
#   health/mana_crest   one screenful of waves, tiles sideways, sits on the level
#   glow                soft white halo (tinted in code)
#   empty, glass        dark ball behind; shading, shine and gold rim in front
#   mask                the ball's shape
#   bubble
# glow, empty and glass are drawn on a 256-unit square: rim 218 wide, ball 208.
import sys, os
import numpy as np
from PIL import Image

root = sys.argv[1]
out = os.path.join(root, "Media", "Vitals")
os.makedirs(out, exist_ok=True)
hx = lambda s: np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], float)
img = {}

def save(rgb, al, name, size):
    """rgb, al (0-1) at high resolution; shrunk with the edges kept clean."""
    al = np.clip(al, 0, 1)[..., None]
    a = np.concatenate([np.broadcast_to(rgb, al.shape[:2] + (3,)) * al, al * 255], -1)
    ch = [np.asarray(Image.fromarray(a[..., i].astype("float32")).resize(size, Image.BOX)) for i in range(4)]
    al2 = np.clip(ch[3], 0, 255)
    rgb2 = np.stack([c / np.maximum(al2 / 255, 1e-4) for c in ch[:3]], -1)
    rgb2[al2 < 1] = np.mean(np.asarray(rgb).reshape(-1, 3), 0)
    im = Image.fromarray(np.dstack([np.clip(rgb2, 0, 255), al2]).round().astype("uint8"), "RGBA")
    im.save(os.path.join(out, name + ".tga"))
    img[name] = im
    print("wrote", name, im.size)

# the ball
src = np.asarray(Image.open(os.path.join(root, "dev", "art", "source", "globe.png")).convert("RGBA")).astype(float)
yy, xx = np.mgrid[:1024, :1024]
ball = np.clip(310.5 - np.hypot(xx - 512, yy - 512), 0, 1)
lum = np.clip((src[..., :3].mean(-1) - 62) / (228 - 62), 0, 1)
KINDS = {"health": ("#4A0810", "#E0303C", "#FFE0DA", "#FFC9C2"), "mana": ("#0A1650", "#3D6BFF", "#E2EBFF", "#CFDDFF")}
for k, st in KINDS.items():
    rgb = np.stack([np.interp(lum, [0, .5, 1], [hx(c)[i] for c in st[:3]]) for i in range(3)], -1)
    save(rgb[201:823, 201:823], ball[201:823, 201:823], k, (128, 128))
    # waves: two across, 16 units tall on the ball's 208
    h, w = 128, 1024
    y, x = np.mgrid[:h, :w]
    top = h * (0.40 - 0.24 * np.cos(2 * np.pi * 2 * x / w))
    d = y - top
    line = np.clip(1 - np.abs(d - 14) / 18, 0, 1)
    # solid down to the level (6 units up from the bottom), then melts into the drawing
    body = np.clip(d / 6, 0, 1) * np.clip((h - y) / 48, 0, 1)
    save(hx(st[1]) * (1 - line[..., None]) + hx(st[3]) * line[..., None], np.maximum(body, line), k + "_crest", (128, 16))

# everything drawn on the 256-unit square
N = 1024
yy, xx = (np.mgrid[:N, :N] + 0.5) / N * 256
r = np.hypot(xx - 128, yy - 128)
disc = lambda R: np.clip((R - r) * 4 + .5, 0, 1)
ring = lambda a, b: disc(b) - disc(a)
save(np.array([255., 255, 255]), np.where(r < 105, 0.45, np.clip(1 - (r - 105) / 22, 0, 1) ** 1.6), "glow", (128, 128))
save(hx("#0B0E13"), disc(106), "empty", (128, 128))
# glass: back to front, shading, shine, dark band, gold rim
rgb, al = np.zeros((N, N, 3)), np.zeros((N, N))
def over(c, a):
    global rgb, al
    na = a + al * (1 - a)
    rgb = (c * a[..., None] + rgb * (al * (1 - a))[..., None]) / np.maximum(na, 1e-6)[..., None]
    al = na
over(np.zeros(3), np.clip((r / 104 - .6) / .4, 0, 1) * .55 * disc(104))
t = np.radians(-32); dx, dy = xx - 96, yy - 68
e = np.hypot((dx * np.cos(t) + dy * np.sin(t)) / 44, (-dx * np.sin(t) + dy * np.cos(t)) / 25)
over(np.array([255., 255, 255]), np.clip(1 - e, 0, 1) * .5)
over(hx("#0E1116"), ring(102.5, 111))
over(hx("#B8924A"), ring(106.5, 111))
save(rgb, al, "glass", (128, 128))

yy, xx = (np.mgrid[:512, :512] + .5) / 512 * 2 - 1
r = np.hypot(xx, yy)
save(np.array([255., 255, 255]), np.clip((1 - r) * 256, 0, 1), "mask", (128, 128))
save(np.array([255., 255, 255]), np.where(r < .7, .25, 0) + np.clip(1 - np.abs(r - .78) / .16, 0, 1) * .9, "bubble", (32, 32))

# a still of how the pieces stack, the way Vitals.lua does it
if len(sys.argv) > 2:
    sheet = Image.new("RGBA", (900, 330), "#1d2633")
    def globe(kind, fill, x, y, d):
        u = d / 218
        big, b = round(256 * u), round(208 * u)
        c = Image.new("RGBA", (big, big))
        o = (big - b) // 2
        g = img["glow"].resize((big, big), Image.BILINEAR)
        g = Image.composite(Image.new("RGBA", g.size, {"health": "#FF4A4A", "mana": "#4F7DFF"}[kind]), Image.new("RGBA", g.size), g.getchannel("A").point(lambda v: int(v * .4)))
        c.alpha_composite(g)
        c.alpha_composite(img["empty"].resize((big, big), Image.BILINEAR))
        art = img[kind].resize((b, b), Image.BILINEAR)
        cut = round(b * (1 - fill))
        c.alpha_composite(art.crop((0, cut, b, b)), (o, o + cut))
        ch = max(2, round(16 * u))
        layer = Image.new("RGBA", (b, b + ch))
        layer.alpha_composite(img[kind + "_crest"].resize((b, ch), Image.BILINEAR), (0, max(0, cut - ch + round(6 * u))))
        layer = layer.crop((0, 0, b, b))
        m = img["mask"].resize((b, b), Image.BILINEAR).getchannel("A")
        layer.putalpha(Image.fromarray((np.asarray(layer.getchannel("A")).astype(float) * np.asarray(m) / 255).astype("uint8")))
        c.alpha_composite(layer, (o, o))
        c.alpha_composite(img["glass"].resize((big, big), Image.BILINEAR))
        sheet.alpha_composite(c, (x, y))
    for i, (k, f) in enumerate((("health", .84), ("mana", .46), ("health", .22), ("mana", .14))):
        globe(k, f, 10 + i * 220, 10, 180)
        globe(k, f, 70 + i * 220, 240, 56)
    sheet.save(sys.argv[2])
