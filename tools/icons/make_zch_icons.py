"""Textures of the Zachistka mode (ui_zch_icons.dds), built from GAMMA's ui_tisk_repair.dds.

sewing_kit_b: GAMMA's icon says ">85" (repair threshold), the mode lowers it to 40% (mod_system_zch.ltx),
so the icon gets ">40".
Map spots of encounters: 48x48 cells, the spot with difficulty stars under it (author's pick 2026-12-19, drafts in
tools/icons/drafts): squads - rounded square with a pistol (variant H), mutant lairs - hexagon with a paw (variant E).
Colour - state: red not cleared, orange active (+ white dashed ring), green cleared (+ check badge in the corner; the
type symbol stays visible).
Rows from y=64: squad states, then lair states; x = (stars-1)*48. The script also writes the texture ids
(configs/ui/textures_descr/ui_zch.xml) and the spot types (configs/ui/map_spots_zch.xml):
zch_enc_[lair_|free_][active_|cleared_]<stars>_location. Free encounters: the squad icon with a crossed gold coin.
Run: python3 tools/icons/make_zch_icons.py <ui_tisk_repair.dds | mod/gamedata/textures/ui/ui_zch_icons.dds> <mod/gamedata>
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
# Muted red and green (author 2026-12-20: the bright ones looked unnatural); orange stays.
STATE_FILL = {"not_cleared": (168, 72, 62, 255), "active": (255, 150, 20, 255), "cleared": (98, 142, 92, 255)}
ICON = 40                         # drawing grid of one diamond, px before supersampling


def S(v):
    return int(round(v * SS))


import math


def pistol(d, cx=19, cy=19, k=0.85):
    """Pistol side view, muzzle to the left: long slide, raked grip, trigger guard."""
    def P(pts):
        return [(S(cx + x * k), S(cy + y * k)) for x, y in pts]
    d.polygon(P([(3.5, -2), (11, -2), (13.5, 11), (6, 11)]), fill=WHITE, outline=OUTLINE, width=SS)
    d.polygon(P([(-13, -8), (11, -8), (11, -1.5), (-13, -1.5)]), fill=WHITE, outline=OUTLINE, width=SS)
    d.line(P([(-0.5, -1.5), (-0.5, 3.5), (4.5, 3.5)]), fill=OUTLINE, width=S(1.8 * k + 0.6))
    d.line(P([(-10, -5), (8, -5)]), fill=OUTLINE, width=S(0.9))


def paw(d, cx=20, cy=21):
    d.ellipse([S(cx - 6.5), S(cy - 2), S(cx + 6.5), S(cy + 8.5)], fill=WHITE, outline=OUTLINE, width=SS)
    for dx, dy in ((-7.5, -6), (-2.5, -9.5), (2.5, -9.5), (7.5, -6)):
        x, y = cx + dx, cy + dy
        d.ellipse([S(x - 2.4), S(y - 2.8), S(x + 2.4), S(y + 2.8)], fill=WHITE, outline=OUTLINE, width=SS)


def hexagon(d, fill):
    def pts(r):
        return [(S(20 + r * math.cos(math.pi / 6 + i * math.pi / 3)), S(20 + r * math.sin(math.pi / 6 + i * math.pi / 3)))
                for i in range(6)]
    d.polygon(pts(18), fill=OUTLINE)
    d.polygon(pts(15.1), fill=fill)


def active_ring(d):
    for i in range(12):
        d.arc([S(0.5), S(0.5), S(39.5), S(39.5)], i * 30, i * 30 + 18, fill=WHITE, width=S(2))


def check_badge(d):
    d.ellipse([S(25), S(25), S(39), S(39)], fill=OUTLINE)
    d.ellipse([S(26.5), S(26.5), S(37.5), S(37.5)], fill=WHITE)
    d.line([(S(28.5), S(32)), (S(31), S(34.5)), (S(35.5), S(29))], fill=(70, 115, 65, 255), width=S(2), joint="curve")


def free_badge(d):
    """Free encounter (stage 7, author 2026-12-20): a gold coin crossed out in red, top-left corner."""
    d.ellipse([S(0.5), S(0.5), S(15.5), S(15.5)], fill=OUTLINE)
    d.ellipse([S(2), S(2), S(14), S(14)], fill=(255, 205, 40, 255))
    d.ellipse([S(4.5), S(4.5), S(11.5), S(11.5)], outline=(150, 105, 10, 255), width=S(1.2))
    d.line([(S(2.5), S(13.5)), (S(13.5), S(2.5))], fill=OUTLINE, width=S(3.6))
    d.line([(S(2.5), S(13.5)), (S(13.5), S(2.5))], fill=(230, 30, 30, 255), width=S(2))


def spot_icon(state, kind):
    """Squad - rounded square with a pistol, lair - hexagon with a paw, free - squad with a crossed coin;
    colour = state."""
    img = Image.new("RGBA", (S(ICON), S(ICON)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    fill = STATE_FILL[state]
    if kind == "lair":
        hexagon(d, fill)
        paw(d)
    else:
        d.rounded_rectangle([S(4), S(4), S(36), S(36)], S(6), fill=OUTLINE)
        d.rounded_rectangle([S(7), S(7), S(33), S(33)], S(4), fill=fill)
        pistol(d)
        if kind == "free":
            free_badge(d)
    if state == "active":
        active_ring(d)
    elif state == "cleared":
        check_badge(d)
    return img


RELOCATE_FILL = (40, 120, 230, 255)


def relocate_icon():
    """Zone exit at the hideout (step 4.2): blue rounded square with a white arrow to the right."""
    img = Image.new("RGBA", (S(ICON), S(ICON)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([S(4), S(4), S(36), S(36)], S(6), fill=OUTLINE)
    d.rounded_rectangle([S(7), S(7), S(33), S(33)], S(4), fill=RELOCATE_FILL)
    d.polygon([(S(10), S(16.5)), (S(20), S(16.5)), (S(20), S(11)), (S(30), S(20)), (S(20), S(29)),
               (S(20), S(23.5)), (S(10), S(23.5))], fill=WHITE, outline=OUTLINE, width=SS)
    return img


STARS = 5
ICON_CELL = 48
ICON_TOP = 64                     # first spot row; rows: squad states, then lair states (STATES order)
KINDS = ("squad", "lair", "free")
KIND_PREFIX = {"squad": "", "lair": "lair_", "free": "free_"}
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
    lines.append('\t\t<texture id="ui_zch_relocate" x="0" y="%d" width="%d" height="%d" />'
                 % (RELOCATE_TOP, ICON_CELL, ICON_CELL))
    lines += ['\t</file>', '</w>', '']
    open(path, "w", encoding="utf-8", newline="\n").write("\n".join(lines))


RELOCATE_TOP = ICON_TOP + len(KINDS) * len(STATES) * ICON_CELL


def write_spots(path):
    lines = ['<!-- Zachistka (zch): PDA map spots of encounters. Generated by tools/icons/make_zch_icons.py - do not',
             '     edit by hand. Included into ui\\map_spots*.xml by modxml_zch.script (DXML). Squads - square with a pistol,',
             '     lairs - hexagon with a paw; red - not cleared, orange - active (portal open / fight), green - cleared; stars',
             '     under the icon. location_level 10 - above the campfires of mod 226. -->']
    for kind, state, stars in cells():
        name = spot_name(state, kind, stars)
        lines += ['<zch_enc_%s_location>' % name, '\t<level_map spot="zch_enc_%s_spot"/>' % name,
                  '</zch_enc_%s_location>' % name,
                  '<zch_enc_%s_spot width="%d" height="%d" stretch="1" alignment="c" location_level="10">'
                  % (name, SPOT_SIZE, SPOT_SIZE),
                  '\t<texture>ui_zch_enc_%s</texture>' % name, '</zch_enc_%s_spot>' % name]
    # Lair stash backpack (zch_lair): a plain spot on the PDA map and the minimap, no pointer arrow.
    lines += ['<zch_lair_stash_location hint="st_zch_lair_stash_hint">',
              '\t<level_map spot="zch_lair_stash_spot"/>', '\t<mini_map spot="zch_lair_stash_spot_mini"/>',
              '</zch_lair_stash_location>',
              '<zch_lair_stash_spot width="16" height="16" stretch="1" alignment="c" location_level="10">',
              '\t<texture>ui_inGame2_PDA_icon_secret</texture>', '</zch_lair_stash_spot>',
              '<zch_lair_stash_spot_mini width="10" height="10" stretch="1" alignment="c">',
              '\t<texture>ui_inGame2_PDA_icon_secret</texture>', '</zch_lair_stash_spot_mini>']
    # Zone exit at the hideout (zch_relocate, step 4.2): right click - move to the next zone.
    lines += ['<zch_relocate_location hint="st_zch_relocate_hint">',
              '\t<level_map spot="zch_relocate_spot"/>', '\t<mini_map spot="zch_relocate_spot_mini"/>',
              '</zch_relocate_location>',
              '<zch_relocate_spot width="%d" height="%d" stretch="1" alignment="c" location_level="10">'
              % (SPOT_SIZE, SPOT_SIZE),
              '\t<texture>ui_zch_relocate</texture>', '</zch_relocate_spot>',
              '<zch_relocate_spot_mini width="14" height="14" stretch="1" alignment="c">',
              '\t<texture>ui_zch_relocate</texture>', '</zch_relocate_spot_mini>', '']
    open(path, "w", encoding="utf-8", newline="\n").write("\n".join(lines))


def main(src, gamedata):
    atlas = Image.open(src).convert("RGBA")
    if src.endswith("ui_zch_icons.dds"):
        cell = atlas.crop((0, 0, CELL, CELL))   # rebuild from our own texture: the sewing kit cell is ready
    else:
        x, y = SEWING_B
        cell = atlas.crop((x * CELL, y * CELL, (x + 1) * CELL, (y + 1) * CELL))
        for slot, ch in zip(DIGIT_SLOTS, "40"):
            draw_digit(cell, slot, DIGIT_Y, ch)
    tex = Image.new("RGBA", (256, 1024), (0, 0, 0, 0))
    tex.paste(cell, (0, 0))
    for kind, state, stars in cells():
        tex.alpha_composite(spot_with_stars(state, kind, stars), ((stars - 1) * ICON_CELL, spot_row(state, kind)))
    tex.alpha_composite(relocate_icon().resize((ICON_CELL, ICON_CELL), Image.LANCZOS), (0, RELOCATE_TOP))
    tex.save(gamedata + "/textures/ui/ui_zch_icons.dds", format="DDS")
    write_texture_ids(gamedata + "/configs/ui/textures_descr/ui_zch.xml")
    write_spots(gamedata + "/configs/ui/map_spots_zch.xml")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
