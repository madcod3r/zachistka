"""Textures of the Zachistka mode (ui_zch_icons.dds), built from GAMMA's ui_tisk_repair.dds.

sewing_kit_b: GAMMA's icon says ">85" (repair threshold), the mode lowers it to 40% (mod_system_zch.ltx),
so the icon gets ">40".
Map spots of encounters (configs/ui/map_spots_zch.xml, ids in textures_descr/ui_zch.xml): red target - not
cleared (x=64), green check - cleared (x=96), 32x32. Run: python3 tools/icons/make_zch_icons.py <ui_tisk_repair.dds> <out.dds>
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


def main(src, out):
    atlas = Image.open(src).convert("RGBA")
    x, y = SEWING_B
    cell = atlas.crop((x * CELL, y * CELL, (x + 1) * CELL, (y + 1) * CELL))
    for slot, ch in zip(DIGIT_SLOTS, "40"):
        draw_digit(cell, slot, DIGIT_Y, ch)
    tex = Image.new("RGBA", (128, 64), (0, 0, 0, 0))
    tex.paste(cell, (0, 0))
    tex.alpha_composite(spot(RED, False), (64, 0))
    tex.alpha_composite(spot(GREEN, True), (96, 0))
    tex.save(out, format="DDS")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
