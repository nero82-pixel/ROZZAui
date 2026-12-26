# The cure warning sign (Modules/Buffs/Cleanse.lua): a white triangle with a dark
# edge and "!". White so the game can tint it in the debuff's colour.
#   python dev/art/make_warning.py Media/Procs
import os, sys
from PIL import Image, ImageDraw

N, S = 64, 8


def tri(d, cx, top, bottom, half, r, fill):
    """A triangle with round corners of radius r (all in final pixels)."""
    pts = [(cx * S, top * S), ((cx + half) * S, bottom * S), ((cx - half) * S, bottom * S)]
    d.polygon(pts, fill=fill)
    d.line(pts + pts[:2], fill=fill, width=int(2 * r * S), joint="curve")
    for x, y in pts:
        d.ellipse((x - r * S, y - r * S, x + r * S, y + r * S), fill=fill)


def shape(draw):
    im = Image.new("L", (N * S, N * S))
    draw(ImageDraw.Draw(im))
    return im.resize((N, N), Image.LANCZOS)


alpha = shape(lambda d: tri(d, 32, 11, 53, 24, 7, 255))


def face(d):
    tri(d, 32, 12, 52, 23, 4, 255)
    d.polygon([(28 * S, 20 * S), (36 * S, 20 * S), (34 * S, 39 * S), (30 * S, 39 * S)], fill=0)
    d.ellipse((28 * S, 42 * S, 36 * S, 50 * S), fill=0)


light = shape(face)
Image.merge("RGBA", (light, light, light, alpha)).save(os.path.join(sys.argv[1], "warning.tga"))
