"""Textures of the Zachistka mode (ui_zch_icons.dds), built from GAMMA's ui_tisk_repair.dds.

sewing_kit_b: GAMMA's icon says ">85" (repair threshold), the mode lowers it to 40% (mod_system_zch.ltx),
so the icon gets ">40".
Map spots of encounters (configs/ui/map_spots_zch.xml, ids in textures_descr/ui_zch.xml): 48x48 cells, a diamond
with difficulty stars under it - red "!" (not cleared), orange target (active), green check (cleared); rows from
y=64: the three states, then the same three brighter with a white rim (mouse over, zch_map); x = (stars-1)*48.
Run: python3 tools/icons/make_zch_icons.py <ui_tisk_repair.dds> <out.dds>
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


SS = 4                            # supersampling for smooth edges
OUTLINE = (0, 0, 0, 255)
WHITE = (245, 245, 245, 255)
GLOW = (255, 255, 255, 255)
# Encounter spot states (zch_encounters status): not cleared / active (landed, not cleared) / cleared.
STATES = ("not_cleared", "active", "cleared")
STATE_FILL = {"not_cleared": (225, 45, 35, 255), "active": (255, 150, 20, 255), "cleared": (70, 215, 70, 255)}
HOVER_FILL = {"not_cleared": (255, 95, 80, 255), "active": (255, 195, 80, 255), "cleared": (130, 255, 130, 255)}
ICON = 40                         # drawing grid of one diamond, px before supersampling


def S(v):
    return int(round(v * SS))


def diamond(state, hover):
    """Diamond spot (author's pick 2026-12-19, variant A): ! / target / check. Hover - brighter, white rim."""
    img = Image.new("RGBA", (S(ICON), S(ICON)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if hover:
        d.polygon([(S(20), S(0)), (S(40), S(20)), (S(20), S(40)), (S(0), S(20))], fill=GLOW)
    d.polygon([(S(20), S(2)), (S(38), S(20)), (S(20), S(38)), (S(2), S(20))], fill=OUTLINE)
    fill = (HOVER_FILL if hover else STATE_FILL)[state]
    d.polygon([(S(20), S(5)), (S(35), S(20)), (S(20), S(35)), (S(5), S(20))], fill=fill)
    if state == "not_cleared":
        d.rectangle([S(18), S(10), S(22), S(23)], fill=WHITE, outline=OUTLINE, width=SS)
        d.ellipse([S(17.5), S(26), S(22.5), S(31)], fill=WHITE, outline=OUTLINE, width=SS)
    elif state == "active":
        d.ellipse([S(12), S(12), S(28), S(28)], outline=OUTLINE, width=S(4))
        d.ellipse([S(13), S(13), S(27), S(27)], outline=WHITE, width=S(2))
        d.ellipse([S(18), S(18), S(22), S(22)], fill=WHITE, outline=OUTLINE, width=SS)
    else:
        pts = [(S(12), S(20)), (S(18), S(26)), (S(29), S(13))]
        d.line(pts, fill=OUTLINE, width=S(5.5), joint="curve")
        d.line(pts, fill=WHITE, width=S(3.5), joint="curve")
    return img


STARS = 5
ICON_CELL = 48
ICON_TOP = 64                     # first spot row; rows: normal states, then hover states (STATES order)
STAR_R = 4.6                      # outer radius of a star, px
GOLD = (255, 205, 40, 255)


def spot_row(state, hover):
    return ICON_TOP + ((len(STATES) if hover else 0) + STATES.index(state)) * ICON_CELL


def star_points(cx, cy, r):
    import math
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def spot_with_stars(state, hover, stars):
    n = ICON_CELL * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    icon = diamond(state, hover).resize((S(34), S(34)), Image.LANCZOS)
    img.alpha_composite(icon, ((n - icon.width) // 2, 0))
    d = ImageDraw.Draw(img)
    step = 9.4 * SS
    x0 = n / 2 - step * (stars - 1) / 2
    for i in range(stars):
        d.polygon(star_points(x0 + i * step, 41 * SS, STAR_R * SS), fill=GOLD, outline=OUTLINE, width=SS)
    return img.resize((ICON_CELL, ICON_CELL), Image.LANCZOS)


def main(src, out):
    atlas = Image.open(src).convert("RGBA")
    x, y = SEWING_B
    cell = atlas.crop((x * CELL, y * CELL, (x + 1) * CELL, (y + 1) * CELL))
    for slot, ch in zip(DIGIT_SLOTS, "40"):
        draw_digit(cell, slot, DIGIT_Y, ch)
    tex = Image.new("RGBA", (256, 512), (0, 0, 0, 0))
    tex.paste(cell, (0, 0))
    for hover in (False, True):
        for state in STATES:
            for stars in range(1, STARS + 1):
                tex.alpha_composite(spot_with_stars(state, hover, stars),
                                    ((stars - 1) * ICON_CELL, spot_row(state, hover)))
    tex.save(out, format="DDS")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
