# Myles's SW:D skull (dev/art/source/swd_skull.png, 1024 square, his drawing)
# into the addon's textures:
#   python dev/art/make_skull.py <repo root>
# Media/Procs/swd_skull.tga  512x512, the skull
# Media/Procs/swd_eyes.tga   512x512, just the glowing eyes (white, soft), laid
#                            over the skull with ADD blending to make them flare
import sys, os
from PIL import Image, ImageFilter
root = sys.argv[1]
im = Image.open(os.path.join(root, "dev", "art", "source", "swd_skull.png")).convert("RGBA").resize((512, 512), Image.LANCZOS)
media = os.path.join(root, "Media", "Procs")
im.save(os.path.join(media, "swd_skull.tga"))
# eyes: the brightest parts of the eye band, softened
w, h = im.size; px = im.load()
eyes = Image.new("L", (w, h), 0); ep = eyes.load()
for y in range(int(h * 0.22), int(h * 0.46)):
    for x in range(w):
        r, g, b, a = px[x, y]
        lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
        if a > 100 and lum > 0.62:
            ep[x, y] = int(min(1, (lum - 0.62) / 0.3) * 255)
eyes = eyes.filter(ImageFilter.GaussianBlur(6))
eyes = eyes.point(lambda v: min(255, int(v * 1.6)))
warm = Image.new("RGB", (w, h), (255, 226, 160))
out = Image.merge("RGBA", (*warm.split(), eyes))
out.save(os.path.join(media, "swd_eyes.tga"))
print("skull + eyes written; eye pixels:", sum(1 for v in eyes.getdata() if v > 40))
