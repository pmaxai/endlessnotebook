import math, sys
from PIL import Image, ImageDraw

S = 4  # supersample factor
N = 1024 * S
img = Image.new("RGB", (N, N), (246, 241, 231))  # warm paper
d = ImageDraw.Draw(img)

# faint ruled lines
for i in range(1, 9):
    y = int(N * i / 9)
    d.line([(0, y), (N, y)], fill=(226, 218, 203), width=3 * S)

def brush(points, r, color):
    for (x, y) in points:
        d.ellipse([x - r, y - r, x + r, y + r], fill=color)

# infinity loop (lemniscate of Bernoulli) painted with a round brush
cx, cy, a = N / 2, N * 0.44, N * 0.36
pts = []
for k in range(0, 3000):
    t = 2 * math.pi * k / 3000
    den = 1 + math.sin(t) ** 2
    pts.append((cx + a * math.cos(t) / den, cy + a * math.sin(t) * math.cos(t) / den))
brush(pts, N * 0.028, (31, 58, 95))

# dashed cut line in accent orange, evenly fitted, round caps
accent = (228, 87, 46)
y = N * 0.78
x0, x1 = N * 0.14, N * 0.86
count = 8
gap_ratio = 0.55
dash = (x1 - x0) / (count + (count - 1) * gap_ratio)
r = N * 0.012
for i in range(count):
    sx = x0 + i * dash * (1 + gap_ratio)
    seg = [(sx + r + (dash - 2 * r) * j / 50, y) for j in range(51)]
    brush(seg, r, accent)

img = img.resize((1024, 1024), Image.LANCZOS)
img.save(sys.argv[1])
