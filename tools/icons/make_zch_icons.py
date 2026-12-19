"""Textures of the Zachistka mode (ui_zch_icons.dds), built from GAMMA's ui_tisk_repair.dds.

sewing_kit_b: GAMMA's icon says ">85" (repair threshold), the mode lowers it to 40% (mod_system_zch.ltx),
so the icon gets ">40".
Map spots of encounters (configs/ui/map_spots_zch.xml, ids in textures_descr/ui_zch.xml): 48x48 cells, a target
(red - not cleared) or a check (green - cleared) with difficulty stars under it: row y=64 - not cleared,
row y=112 - cleared, x = (stars - 1) * 48. Run: python3 tools/icons/make_zch_icons.py <ui_tisk_repair.dds> <out.dds>
"""
import sys
from PIL import Image, ImageDraw

CELL = 50
SEWING_B = (4, 2)                 # inv_grid_x/y of sewing_kit_b in ui_tisk_repair
DIGIT_SLOTS = (35, 43)            # x of the two digit glyphs inside the cell (5x9 white + 1px black outline)
DIGIT_Y = 26
GLYPHS = {
    "4": ["#...#", "#...#", "#...#", "#...#", "#####", "....#", "....#", "....#", "....#"],
    "0": ["#####", "#...#", "#...#", "#...#", "#...#", "#...#", "#...#", "#...#", "#####"],
}
WHITE, BLACK = (255, 255, 255, 255), (0, 0, 0, 255)


def draw_digit(img, x0, y0, glyph):
    rows = GLYPHS[glyph]
    on = {(x0 + c, y0 + r) for r, row in enumerate(rows) for c, ch in enumerate(row) if ch == "#"}
    for y in range(y0 - 1, y0 + len(rows) + 1):
        for x in range(x0 - 1, x0 + 6):
            if (x, y) in on:
                img.putpixel((x, y), WHITE)
            else:
                img.putpixel((x, y), BLACK)


SPOT = 32
SS = 4                            # supersampling for smooth edges
RED, GREEN, OUTLINE = (235, 45, 35, 255), (70, 220, 70, 255), (0, 0, 0, 255)


def spot(color, cleared):
    n = SPOT * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pad = 2 * SS
    d.ellipse((pad, pad, n - pad, n - pad), fill=(0, 0, 0, 110), outline=OUTLINE, width=6 * SS)
    d.ellipse((pad + SS, pad + SS, n - pad - SS, n - pad - SS), outline=color, width=4 * SS)
    c = n // 2
    if cleared:
        pts = [(c - 7 * SS, c), (c - 2 * SS, c + 5 * SS), (c + 8 * SS, c - 6 * SS)]
        d.line(pts, fill=OUTLINE, width=6 * SS, joint="curve")
        d.line(pts, fill=color, width=3 * SS, joint="curve")
    else:
        for a, b in (((c, pad + 3 * SS), (c, c - 3 * SS)), ((c, c + 3 * SS), (c, n - pad - 3 * SS)),
                     ((pad + 3 * SS, c), (c - 3 * SS, c)), ((c + 3 * SS, c), (n - pad - 3 * SS, c))):
            d.line((a, b), fill=OUTLINE, width=5 * SS)
            d.line((a, b), fill=color, width=3 * SS)
        d.ellipse((c - 3 * SS, c - 3 * SS, c + 3 * SS, c + 3 * SS), fill=color, outline=OUTLINE, width=SS)
    return img.resize((SPOT, SPOT), Image.LANCZOS)


STARS = 5
ICON_CELL = 48
ICON_ROWS = (64, 112)             # y of the not cleared / cleared rows
STAR_R = 4.6                      # outer radius of a star, px
GOLD = (255, 205, 40, 255)


def star_points(cx, cy, r):
    import math
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def spot_with_stars(color, cleared, stars):
    n = ICON_CELL * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    icon = spot(color, cleared).resize((34 * SS, 34 * SS), Image.LANCZOS)
    img.alpha_composite(icon, ((n - icon.width) // 2, 0))
    d = ImageDraw.Draw(img)
    step = 9.4 * SS
    x0 = n / 2 - step * (stars - 1) / 2
    for i in range(stars):
        pts = star_points(x0 + i * step, 41 * SS, STAR_R * SS)
        d.polygon(pts, fill=GOLD, outline=OUTLINE, width=SS)
    return img.resize((ICON_CELL, ICON_CELL), Image.LANCZOS)


def main(src, out):
    atlas = Image.open(src).convert("RGBA")
    x, y = SEWING_B
    cell = atlas.crop((x * CELL, y * CELL, (x + 1) * CELL, (y + 1) * CELL))
    for slot, ch in zip(DIGIT_SLOTS, "40"):
        draw_digit(cell, slot, DIGIT_Y, ch)
    tex = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    tex.paste(cell, (0, 0))
    for row, (color, cleared) in zip(ICON_ROWS, ((RED, False), (GREEN, True))):
        for stars in range(1, STARS + 1):
            tex.alpha_composite(spot_with_stars(color, cleared, stars), ((stars - 1) * ICON_CELL, row))
    tex.save(out, format="DDS")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
