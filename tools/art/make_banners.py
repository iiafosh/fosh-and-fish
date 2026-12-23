"""The three pictures a game page or launcher asks for: a cover, a wide banner and a round icon.

    python tools/art/make_banners.py

Writes to store/banners/ (Godot ignores store/):
  cover_1200x1400.png    the painted bay, the fisher at the bottom left, the logo over the sky
  banner_1950x600.png    the bay as a wide strip, the logo over the open sea
  icon_round_512.png     the app icon's jumping fish in a circle (transparent corners)
"""
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_brand as MB  # noqa: E402

OUT = os.path.join(MB.ROOT, "store", "banners")


def round_icon(size):
    big = size * 4                      # the circle drawn 4x and scaled down: a smooth edge
    m = Image.new("L", (big, big), 0)
    ImageDraw.Draw(m).ellipse((0, 0, big - 1, big - 1), fill=255)
    art = Image.open(MB.ICON_SRC).convert("RGB").crop(MB.ICON_CROP).resize((size, size), Image.LANCZOS).convert("RGBA")
    art.putalpha(m.resize((size, size), Image.LANCZOS))
    return art


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    # (cover() joins its name to assets/brand: an absolute path lands here instead)
    MB.cover(1200, 1400, 700, (0.6, 0.25), os.path.join(OUT, "cover_1200x1400.png"), tagline=False, crop_focus=(0.35, 0.5))
    MB.cover(1950, 600, 640, (0.7, 0.5), os.path.join(OUT, "banner_1950x600.png"), tagline=False, crop_focus=(0.5, 0.46))
    round_icon(512).save(os.path.join(OUT, "icon_round_512.png"), optimize=True)
    for n in sorted(os.listdir(OUT)):
        print(n, Image.open(os.path.join(OUT, n)).size, os.path.getsize(os.path.join(OUT, n)) // 1024, "KB")
