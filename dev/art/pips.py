# Stack counter pips (Media/Procs/pip.tga, pip_empty.tga), 64x64.
# White so the addon can tint them per spell with SetVertexColor.
#   pip:       a lit diamond, white-hot middle and a soft glow
#   pip_empty: a thin diamond outline, for stacks not built yet
import sys, os
from PIL import Image, ImageDraw, ImageFilter

out = sys.argv[1]
S, N = 4, 64
def diamond(r, c=N * S / 2): return [(c, c - r), (c + r * 0.72, c), (c, c + r), (c - r * 0.72, c)]

def lit():
    glow = Image.new("RGBA", (N * S, N * S)); g = ImageDraw.Draw(glow)
    g.polygon(diamond(20 * S), fill=(255, 255, 255, 200))
    glow = glow.filter(ImageFilter.GaussianBlur(7 * S))
    body = Image.new("RGBA", (N * S, N * S)); b = ImageDraw.Draw(body)
    b.polygon(diamond(17 * S), fill=(40, 40, 40, 255))           # dark rim (tints dark)
    b.polygon(diamond(15 * S), fill=(200, 200, 200, 255))
    b.polygon(diamond(9 * S), fill=(255, 255, 255, 255))
    core = Image.new("RGBA", (N * S, N * S)); k = ImageDraw.Draw(core)
    k.polygon(diamond(6 * S), fill=(255, 255, 255, 255))
    core = core.filter(ImageFilter.GaussianBlur(2 * S))
    img = Image.alpha_composite(Image.alpha_composite(glow, body), core)
    return img.resize((N, N), Image.LANCZOS)

def empty():
    img = Image.new("RGBA", (N * S, N * S)); d = ImageDraw.Draw(img)
    d.polygon(diamond(16 * S), fill=(30, 30, 30, 150))
    d.line(diamond(16 * S) + [diamond(16 * S)[0]], fill=(200, 200, 200, 210), width=2 * S)
    return img.resize((N, N), Image.LANCZOS)

os.makedirs(out, exist_ok=True)
lit().save(os.path.join(out, "pip.tga")); empty().save(os.path.join(out, "pip_empty.tga"))
print("saved pips to", out)
