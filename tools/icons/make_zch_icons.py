"""Textures of the Zachistka mode (ui_zch_icons.dds), built from GAMMA's ui_tisk_repair.dds.

sewing_kit_b: GAMMA's icon says ">85" (repair threshold), the mode lowers it to 40% (mod_system_zch.ltx),
so the icon gets ">40".
Map spots of encounters: 48x48 cells, the spot with difficulty stars under it. Squads - diamond: red "!" (not
cleared), orange target (active), green check (cleared). Mutant lairs - circle: red / orange paw, green check.
Rows from y=64: squad states, then lair states; x = (stars-1)*48. The script also writes the texture ids
(configs/ui/textures_descr/ui_zch.xml) and the spot types (configs/ui/map_spots_zch.xml):
zch_enc_[lair_][active_|cleared_]<stars>_location.
Run: python3 tools/icons/make_zch_icons.py <ui_tisk_repair.dds> <mod/gamedata>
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
ICON = 40                         # drawing grid of one diamond, px before supersampling


def S(v):
    return int(round(v * SS))


def state_mark(d, state, kind):
    """Symbol inside the spot: squad ! / target / check, lair paw / paw / check."""
    if state == "cleared":
        pts = [(S(12), S(20)), (S(18), S(26)), (S(29), S(13))]
        d.line(pts, fill=OUTLINE, width=S(5.5), joint="curve")
        d.line(pts, fill=WHITE, width=S(3.5), joint="curve")
    elif kind == "lair":
        d.ellipse([S(13.5), S(18), S(26.5), S(29)], fill=WHITE, outline=OUTLINE, width=SS)
        for cx, cy in ((12.5, 15), (17.5, 11.5), (22.5, 11.5), (27.5, 15)):
            d.ellipse([S(cx - 2.4), S(cy - 2.8), S(cx + 2.4), S(cy + 2.8)], fill=WHITE, outline=OUTLINE, width=SS)
    elif state == "not_cleared":
        d.rectangle([S(18), S(10), S(22), S(23)], fill=WHITE, outline=OUTLINE, width=SS)
        d.ellipse([S(17.5), S(26), S(22.5), S(31)], fill=WHITE, outline=OUTLINE, width=SS)
    else:
        d.ellipse([S(12), S(12), S(28), S(28)], outline=OUTLINE, width=S(4))
        d.ellipse([S(13), S(13), S(27), S(27)], outline=WHITE, width=S(2))
        d.ellipse([S(18), S(18), S(22), S(22)], fill=WHITE, outline=OUTLINE, width=SS)


def spot_icon(state, kind):
    """Squad - diamond (author's pick 2026-12-19, variant A), lair - circle; colour = state."""
    img = Image.new("RGBA", (S(ICON), S(ICON)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    fill = STATE_FILL[state]
    if kind == "lair":
        d.ellipse([S(3), S(3), S(37), S(37)], fill=OUTLINE)
        d.ellipse([S(6), S(6), S(34), S(34)], fill=fill)
    else:
        d.polygon([(S(20), S(2)), (S(38), S(20)), (S(20), S(38)), (S(2), S(20))], fill=OUTLINE)
        d.polygon([(S(20), S(5)), (S(35), S(20)), (S(20), S(35)), (S(5), S(20))], fill=fill)
    state_mark(d, state, kind)
    return img


STARS = 5
ICON_CELL = 48
ICON_TOP = 64                     # first spot row; rows: squad states, then lair states (STATES order)
KINDS = ("squad", "lair")
KIND_PREFIX = {"squad": "", "lair": "lair_"}
STATE_PREFIX = {"not_cleared": "", "active": "active_", "cleared": "cleared_"}
SPOT_SIZE = 44
STAR_R = 4.6                      # outer radius of a star, px
GOLD = (255, 205, 40, 255)


def spot_row(state, kind):
    return ICON_TOP + (KINDS.index(kind) * len(STATES) + STATES.index(state)) * ICON_CELL


def spot_name(state, kind, stars):
    return KIND_PREFIX[kind] + STATE_PREFIX[state] + str(stars)


def star_points(cx, cy, r):
    import math
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def spot_with_stars(state, kind, stars):
    n = ICON_CELL * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    icon = spot_icon(state, kind).resize((S(34), S(34)), Image.LANCZOS)
    img.alpha_composite(icon, ((n - icon.width) // 2, 0))
    d = ImageDraw.Draw(img)
    step = 9.4 * SS
    x0 = n / 2 - step * (stars - 1) / 2
    for i in range(stars):
        d.polygon(star_points(x0 + i * step, 41 * SS, STAR_R * SS), fill=GOLD, outline=OUTLINE, width=SS)
    return img.resize((ICON_CELL, ICON_CELL), Image.LANCZOS)


def cells():
    for kind in KINDS:
        for state in STATES:
            for stars in range(1, STARS + 1):
                yield kind, state, stars


def write_texture_ids(path):
    lines = ['<w>', '\t<!-- Zachistka (zch): own UI icons (textures\\ui\\ui_zch_icons.dds). Generated by',
             '\t     tools/icons/make_zch_icons.py - do not edit by hand. -->', '\t<file name="ui\\ui_zch_icons">']
    for kind, state, stars in cells():
        lines.append('\t\t<texture id="ui_zch_enc_%s" x="%d" y="%d" width="%d" height="%d" />'
                     % (spot_name(state, kind, stars), (stars - 1) * ICON_CELL, spot_row(state, kind),
                        ICON_CELL, ICON_CELL))
    lines += ['\t</file>', '</w>', '']
    open(path, "w", encoding="utf-8", newline="\n").write("\n".join(lines))


def write_spots(path):
    lines = ['<!-- Zachistka (zch): PDA map spots of encounters. Generated by tools/icons/make_zch_icons.py - do not',
             '     edit by hand. Included into ui\\map_spots*.xml by modxml_zch.script (DXML). Squads - diamond, lairs -',
             '     circle; red - not cleared, orange - active (portal open / fight), green - cleared; difficulty stars',
             '     under the icon. location_level 10 - above the campfires of mod 226. -->']
    for kind, state, stars in cells():
        name = spot_name(state, kind, stars)
        lines += ['<zch_enc_%s_location>' % name, '\t<level_map spot="zch_enc_%s_spot"/>' % name,
                  '</zch_enc_%s_location>' % name,
                  '<zch_enc_%s_spot width="%d" height="%d" stretch="1" alignment="c" location_level="10">'
                  % (name, SPOT_SIZE, SPOT_SIZE),
                  '\t<texture>ui_zch_enc_%s</texture>' % name, '</zch_enc_%s_spot>' % name]
    lines.append('')
    open(path, "w", encoding="utf-8", newline="\n").write("\n".join(lines))


def main(src, gamedata):
    atlas = Image.open(src).convert("RGBA")
    x, y = SEWING_B
    cell = atlas.crop((x * CELL, y * CELL, (x + 1) * CELL, (y + 1) * CELL))
    for slot, ch in zip(DIGIT_SLOTS, "40"):
        draw_digit(cell, slot, DIGIT_Y, ch)
    tex = Image.new("RGBA", (256, 512), (0, 0, 0, 0))
    tex.paste(cell, (0, 0))
    for kind, state, stars in cells():
        tex.alpha_composite(spot_with_stars(state, kind, stars), ((stars - 1) * ICON_CELL, spot_row(state, kind)))
    tex.save(gamedata + "/textures/ui/ui_zch_icons.dds", format="DDS")
    write_texture_ids(gamedata + "/configs/ui/textures_descr/ui_zch.xml")
    write_spots(gamedata + "/configs/ui/map_spots_zch.xml")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
