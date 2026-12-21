# -*- coding: utf-8 -*-
"""앱 클립 카드 그림 1800x1200 — 밤하늘에 뜬 달과, 겹쳐지는 소리의 물결. 제목 · 부제는 iOS 가 카드 아래에 그린다."""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

S, W, H = 2, 1800, 1200
TOP, BOTTOM = (16, 10, 34), (44, 30, 84)
column = Image.new("RGB", (1, H * S))
for y in range(H * S):
    t = y / (H * S - 1)
    column.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
card = column.resize((W * S, H * S)).convert("RGBA")


def layer():
    return Image.new("RGBA", card.size, (0, 0, 0, 0))


# 별 — 늘 같은 자리
random.seed(7)
stars = layer()
d = ImageDraw.Draw(stars)
for _ in range(170):
    x, y, r = random.uniform(0, W), random.uniform(0, H * 0.8), random.uniform(0.8, 2.6)
    d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=(255, 255, 255, random.randint(50, 190)))
card.alpha_composite(stars)

# 달빛(번짐) → 달 → 그늘(초승달이 되게 한쪽을 덮는다)
cx, cy, r = W / 2, 470, 210
glow = layer()
ImageDraw.Draw(glow).ellipse([(cx - r * 1.5) * S, (cy - r * 1.5) * S, (cx + r * 1.5) * S, (cy + r * 1.5) * S], fill=(160, 144, 245, 120))
card.alpha_composite(glow.filter(ImageFilter.GaussianBlur(90 * S)))
moon = layer()
d = ImageDraw.Draw(moon)
d.ellipse([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], fill=(238, 234, 255, 255))
d.ellipse([(cx - r * 1.32) * S, (cy - r * 1.12) * S, (cx + r * 0.52) * S, (cy + r * 0.88) * S], fill=(0, 0, 0, 0))
card.alpha_composite(moon)

# 겹쳐지는 소리 — 물결 세 줄
waves = layer()
d = ImageDraw.Draw(waves)
for i, (amp, period, alpha) in enumerate([(26, 520, 150), (18, 380, 100), (12, 290, 70)]):
    base = 870 + i * 78
    points = [(x * S, (base + amp * math.sin(x / period * 2 * math.pi + i * 1.3)) * S) for x in range(-10, W + 20, 6)]
    d.line(points, fill=(190, 178, 255, alpha), width=5 * S, joint="curve")
card.alpha_composite(waves)

card.convert("RGB").resize((W, H), Image.LANCZOS).save(Path(__file__).with_name("card.png"))
