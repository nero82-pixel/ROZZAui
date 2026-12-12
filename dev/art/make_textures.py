# Build ROZZAui's proc bracket textures (Media/Procs/*.tga).
# All share one 300x520 layout: the crescent's top tip at (262,34), bottom tip
# at (266,506), bowing left. Each is then cut to the same region and scaled to
# 256x512 so the bracket sits in the same place for every proc.
#   arcane      Myles's drawing (Missile Barrage)
#   clearcast   his drawing, recoloured white
#   brainfreeze his drawing, recoloured violet
#   fire        drawn in code as flames (Hot Streak)
#   frost       drawn in code as ice shards (Fingers of Frost)
import sys, os, subprocess
from PIL import Image

here = os.path.dirname(os.path.abspath(__file__))
src_arcane, outdir = sys.argv[1], sys.argv[2]
os.makedirs(outdir, exist_ok=True)
CW, CH = 300, 520

def lerp(a, b, t): return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))
def hexc(h): return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))
def recolour(im, stops):
    a, b, c = (hexc(s) for s in stops)
    im = im.copy(); px = im.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, bb, al = px[x, y]
            if al == 0: continue
            l = min(1, (0.2126 * r + 0.7152 * g + 0.0722 * bb) / 255 * 1.05)
            col = lerp(a, b, l / 0.6) if l < 0.6 else lerp(b, c, (l - 0.6) / 0.4)
            px[x, y] = col + (al,)
    return im

# his drawing onto the shared layout: his tips are at (126,5) and (128,248) in its crop
his = Image.open(src_arcane).convert("RGBA")
his = his.crop(his.getbbox())
k = (506 - 34) / (248 - 5)
his = his.resize((round(his.size[0] * k), round(his.size[1] * k)), Image.LANCZOS)
canvas = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
canvas.alpha_composite(his, (round(262 - 126 * k), round(34 - 5 * k)))
arts = {
    "arcane": canvas,
    "clearcast": recolour(canvas, ["#3A3F55", "#B8C2E8", "#FFFFFF"]),
    "brainfreeze": recolour(canvas, ["#3A1466", "#B05CFF", "#FFE2F4"]),
}
for name, script, seed in (("fire", "fire_bracket.py", "4"), ("frost", "frost_bracket.py", "9")):
    p = os.path.join(outdir, name + "_full.png")
    subprocess.run([sys.executable, os.path.join(here, script), p, seed, "full"], check=True)
    arts[name] = Image.open(p).convert("RGBA")
    os.remove(p)

# one cut for all: wide enough for the flames, same for every proc
left = min(a.getbbox()[0] for a in arts.values())
left = max(0, min(left, CW - 260))
box = (left, 0, left + 260, CH)
print("cut", box)
for name, im in arts.items():
    t = im.crop(box).resize((256, 512), Image.LANCZOS)
    t.save(os.path.join(outdir, name + ".tga"))
    t.save(os.path.join(outdir, name + ".png"))
    print(name, t.size)
