#!/usr/bin/env python3
"""Generate Humanity OS boot-loader images (RGBA PNG, like the GhostBSD ones).

Usage: python3 make_images.py <output-dir>
Writes humanity-brand.png (text banner) and humanity-logo.png (round emblem).
"""
import math
import sys

from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
TEAL = (0, 168, 150, 255)
ORANGE = (255, 140, 66, 255)
WHITE = (255, 255, 255, 255)


def brand(path):
    img = Image.new("RGBA", (380, 100), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    big = ImageFont.truetype(FONT, 46)
    small = ImageFont.truetype(FONT, 18)
    d.text((8, 8), "Humanity", font=big, fill=WHITE)
    w = d.textlength("Humanity ", font=big)
    d.text((8 + w, 8), "OS", font=big, fill=ORANGE)
    d.text((10, 68), "open source · BSD powered", font=small, fill=TEAL)
    img.save(path)


def logo(path):
    s = 220
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = s / 2
    d.ellipse((6, 6, s - 6, s - 6), outline=TEAL, width=10)
    # Five people holding hands in a circle: heads + arms ring.
    n, r_head, r_ring = 5, 15, 62
    pts = []
    for i in range(n):
        a = -math.pi / 2 + i * 2 * math.pi / n
        x, y = c + r_ring * math.cos(a), c + r_ring * math.sin(a)
        pts.append((x, y))
        d.ellipse((x - r_head, y - r_head, x + r_head, y + r_head),
                  fill=ORANGE if i == 0 else WHITE)
    inner = [(c + 38 * math.cos(-math.pi / 2 + (i + 0.5) * 2 * math.pi / n),
              c + 38 * math.sin(-math.pi / 2 + (i + 0.5) * 2 * math.pi / n))
             for i in range(n)]
    for i in range(n):
        d.line([pts[i], inner[i], pts[(i + 1) % n]], fill=WHITE, width=7)
    # Heart in the middle.
    h = 14
    d.ellipse((c - h, c - h, c, c), fill=ORANGE)
    d.ellipse((c, c - h, c + h, c), fill=ORANGE)
    d.polygon([(c - h, c - h / 2), (c + h, c - h / 2), (c, c + h + 4)], fill=ORANGE)
    img.save(path)


if __name__ == "__main__":
    out = sys.argv[1]
    brand(f"{out}/humanity-brand.png")
    logo(f"{out}/humanity-logo.png")
