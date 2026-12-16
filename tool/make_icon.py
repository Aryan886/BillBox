"""Draws the BillBox launcher icon: a white receipt on black.

Usage: python tool/make_icon.py assets/icon  (needs Pillow)
Writes icon.png (black background) and icon_foreground.png (transparent
background, text lines cut out), which is also the Android 13 themed-icon layer.
"""
import os
import sys

from PIL import Image, ImageDraw

SIZE = 1024
SUPERSAMPLE = 4  # draw 4x larger, then shrink, for smooth edges
BLACK = (0, 0, 0, 255)
WHITE = (255, 255, 255, 255)
TRANSPARENT = (0, 0, 0, 0)


def receipt(draw, cx, cy, w, h, line_colour):
    """Receipt with a zigzag tear along the bottom and three text lines."""
    left, right = cx - w / 2, cx + w / 2
    top, bottom = cy - h / 2, cy + h / 2
    teeth = 6
    tooth_w = w / teeth
    tooth_h = tooth_w * 0.55
    points = [(left, top), (right, top), (right, bottom)]
    for i in range(teeth):
        x = right - i * tooth_w
        points.append((x - tooth_w / 2, bottom - tooth_h))
        points.append((x - tooth_w, bottom))
    draw.polygon(points, fill=WHITE)

    bar_h = h * 0.07
    pad = w * 0.18
    rows = [(0.22, 1.0), (0.40, 1.0), (0.58, 0.6)]
    for frac, length in rows:
        y = top + h * frac
        x1 = left + pad
        x2 = x1 + (w - 2 * pad) * length
        draw.rounded_rectangle([x1, y, x2, y + bar_h], radius=bar_h / 2, fill=line_colour)


def render(background):
    """The text lines use the background colour, so on a transparent
    background they are holes (themed icons only read the alpha channel)."""
    big = SIZE * SUPERSAMPLE
    img = Image.new("RGBA", (big, big), background)
    draw = ImageDraw.Draw(img)
    receipt(draw, big / 2, big / 2, big * 0.46, big * 0.60, background)
    return img.resize((SIZE, SIZE), Image.LANCZOS)


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    render(BLACK).save(os.path.join(out, "icon.png"))
    # flutter_launcher_icons insets the foreground by 16%, which keeps it in the safe zone.
    render(TRANSPARENT).save(os.path.join(out, "icon_foreground.png"))
