"""Draw a 512x512 Workshop preview for Health Interface Second Slot."""
import sys

from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
W = 512
img = Image.new("RGB", (W, W))
px = img.load()
top, bottom = (14, 38, 46), (4, 11, 16)
for y in range(W):
    t = y / (W - 1)
    row = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    for x in range(W):
        px[x, y] = row
d = ImageDraw.Draw(img)
try:
    big = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 46)
    small = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 26)
    plus = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 120)
except OSError:
    big = small = plus = ImageFont.load_default()

# two inventory-style slots, the second one highlighted
S, gap = 150, 40
x0 = (W - (2 * S + gap)) // 2
y0 = 150
for i in range(2):
    x = x0 + i * (S + gap)
    fill = (30, 62, 70) if i == 0 else (40, 96, 84)
    edge = (110, 160, 160) if i == 0 else (130, 240, 190)
    d.rounded_rectangle([x, y0, x + S, y0 + S], radius=14, fill=fill, outline=edge, width=5)
    cx, cy = x + S // 2, y0 + S // 2
    # a heart-rate style cross: the health interface mark
    col = (200, 230, 220) if i == 0 else (150, 255, 200)
    d.rectangle([cx - 14, cy - 46, cx + 14, cy + 46], fill=col)
    d.rectangle([cx - 46, cy - 14, cx + 46, cy + 14], fill=col)
w = d.textlength("+", font=plus)
d.text((x0 + S + gap / 2 - w / 2, y0 - 120), "+", font=plus, fill=(150, 255, 200))

for text, font, y, col in (("HEALTH INTERFACE", big, 345, (236, 226, 200)),
                           ("SECOND SLOT", big, 397, (150, 255, 200)),
                           ("wear two implants at once", small, 460, (170, 190, 185))):
    w = d.textlength(text, font=font)
    d.text(((W - w) / 2, y), text, font=font, fill=col)
img.save(out, optimize=True)
print(out, img.size)
