"""Renders the app icon (1024×1024, opaque) used by the iOS asset catalog.

Usage: python3 tools/make_icon.py <output.png>
"""
import math
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

S = 1024
out = sys.argv[1]
rng = random.Random(7)

img = Image.new("RGB", (S, S))
px = img.load()
for y in range(S):
    for x in range(S):
        d = math.hypot(x - S * 0.3, y - S * 0.25) / S
        t = min(1, d * 1.1)
        px[x, y] = (int(40 - 31 * t), int(22 - 14 * t), int(84 - 60 * t))

draw = ImageDraw.Draw(img)
for _ in range(220):
    x, y, r = rng.uniform(0, S), rng.uniform(0, S), rng.choice([1, 1, 1.5, 2, 3])
    a = rng.randint(120, 255)
    draw.ellipse([x - r, y - r, x + r, y + r], fill=(a, a, min(255, a + 20)))

# Glow behind the planet.
glow = Image.new("RGB", (S, S))
ImageDraw.Draw(glow).ellipse([250, 250, 774, 774], fill=(120, 80, 255))
img = Image.blend(img, glow.filter(ImageFilter.GaussianBlur(90)), 0.35)

cx, cy, R = S / 2, S / 2, 250

# Ring (back half).
ring = Image.new("RGBA", (S, S), (0, 0, 0, 0))
rd = ImageDraw.Draw(ring)
for w, col in [(30, (255, 196, 120, 255)), (12, (255, 236, 200, 255))]:
    rd.ellipse([cx - 430, cy - 110, cx + 430, cy + 110], outline=col, width=w)
back = ring.copy()
ImageDraw.Draw(back).rectangle([0, cy, S, S], fill=(0, 0, 0, 0))
front = ring.copy()
ImageDraw.Draw(front).rectangle([0, 0, S, cy - 1], fill=(0, 0, 0, 0))
back = back.rotate(-18, resample=Image.BICUBIC, center=(cx, cy))
front = front.rotate(-18, resample=Image.BICUBIC, center=(cx, cy))
img.paste(back, (0, 0), back)

# Planet with a 3×3 puzzle grid painted on it.
planet = Image.new("RGBA", (S, S), (0, 0, 0, 0))
pp = planet.load()
for y in range(int(cy - R), int(cy + R)):
    for x in range(int(cx - R), int(cx + R)):
        dx, dy = (x - cx) / R, (y - cy) / R
        if dx * dx + dy * dy <= 1:
            light = max(0.0, 1 - math.hypot(dx + 0.45, dy + 0.5) / 1.7)
            pp[x, y] = (int(70 + 150 * light), int(110 + 120 * light), int(230 + 25 * light), 255)
pd = ImageDraw.Draw(planet)
g = 2 * R / 3
for i in range(1, 3):
    pd.line([cx - R + i * g, cy - R, cx - R + i * g, cy + R], fill=(255, 255, 255, 150), width=10)
    pd.line([cx - R, cy - R + i * g, cx + R, cy - R + i * g], fill=(255, 255, 255, 150), width=10)
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).ellipse([cx - R, cy - R, cx + R, cy + R], fill=255)
img.paste(planet, (0, 0), mask)

# Ring (front half).
img.paste(front, (0, 0), front)

img.convert("RGB").save(out)
