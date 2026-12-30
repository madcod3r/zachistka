"""Textures of the Zachistka mode (ui_zch_icons.dds), built from GAMMA's ui_tisk_repair.dds.

sewing_kit_b: GAMMA's icon says ">85" (repair threshold), the mode lowers it to 40% (mod_system_zch.ltx),
so the icon gets ">40".
Map spots of encounters: 48x48 cells, the spot with difficulty stars under it ("staff map" style, author's pick
2026-12-26, drafts in tools/icons/drafts): squads to clear - diamond with a knife, positions to hold - a shield (author
2026-12-30: "sword and shield, to see which is which"), mutant lairs - disc with a paw. Muted colours
of the PDA map. Colour - state: rust red not cleared, ochre active, olive cleared (+ check badge in the corner).
Rows from y=64: KINDS x STATES; x = (stars-1)*48. The script also writes the texture ids
(configs/ui/textures_descr/ui_zch.xml), the frames of the aim around the spot under the cursor (ui_zch_aim.dds, author's
pick 2026-12-29, drafts/hover_10.html, variant 1) and the spot types (configs/ui/map_spots_zch.xml):
zch_enc_[lair_|free_|defense_][active_|cleared_]<stars>_location. Free encounters: the squad icon with a crossed gold coin. Needs rsvg-convert.
Run: python3 tools/icons/make_zch_icons.py <ui_tisk_repair.dds | mod/gamedata/textures/ui/ui_zch_icons.dds> <mod/gamedata>
"""
import io
import math
import subprocess
import sys
from PIL import Image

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


# ---- map spots: SVG on a 48x48 grid, rendered by rsvg-convert ("staff map", author's pick 2026-12-26)
BONE, DARK = "#d3c9ab", "#191813"
# Encounter spot states (zch_encounters status): not cleared / active (landed, not cleared) / cleared.
STATES = ("not_cleared", "active", "cleared")
STATE_FILL = {"not_cleared": "#b0553a", "active": "#d2a044", "cleared": "#8b9a63"}
RELOCATE_FILL = "#5f8794"

def knife():
    """Combat knife, point up."""
    return (f'<g stroke="{DARK}" stroke-width="1.5" stroke-linejoin="round" paint-order="stroke">'
            f'<path d="M0-16.500L3.700-9.500V4H-3.700V-9.500z" fill="{BONE}"/>'
            f'<path d="M-2 5.500h4V13h-4z" fill="{BONE}"/><path d="M-7.500 3.200h15v3.300h-15z" fill="{BONE}"/></g>'
            f'<path d="M0-11V1.500" stroke="{DARK}" stroke-width="1.3" opacity=".75"/>')


def paw():
    s = f'<path d="M0-1c4 0 7.5 4 7.5 7.3 0 2.7-2 3.7-4 3.2-2.2-.6-4.8-.6-7 0-2 .5-4-.5-4-3.2C-7.5 3-4-1 0-1z" fill="{BONE}"/>'
    for x, y, a in ((-8.6, -2.6, -25), (-3.4, -7.4, -8), (3.4, -7.4, 8), (8.6, -2.6, 25)):
        s += (f'<path d="M{x-2.3} {y+1}c0-2 1-4.5 2.3-6 1.3 1.5 2.3 4 2.3 6s-1 2.8-2.3 2.8-2.3-.8-2.3-2.8z" '
              f'fill="{BONE}" transform="rotate({a} {x} {y})"/>')
    return s


def symbol(body, y=19, scale=0.8):
    return f'<g transform="translate(24 {y}) scale({scale})">{body}</g>'


def diamond(fill):
    return (f'<path d="M24-1l20 20-20 20L4 19z" fill="{DARK}"/><path d="M24 .8l18.2 18.2L24 37.2 5.8 19z" fill="{DARK}"/>'
            f'<path d="M24 2.7L40.3 19 24 35.3 7.7 19z" fill="{fill}" fill-opacity=".5" stroke="{fill}" stroke-width="1.8"/>')


# One outline for every layer, so the border is even all round; with the border it is 33x34, like the lair disc.
SHIELD = "M0-14.500C4-12.300 8.500-11.200 13.500-11V-1C13.500 7 8 12 0 14.500C-8 12-13.500 7-13.500-1V-11C-8.500-11.200-4-12.300 0-14.500z"
SHIELD_HALF = "M0-14.500C4-12.300 8.500-11.200 13.500-11V-1C13.500 7 8 12 0 14.500z"


def shield(fill):
    """Position to hold: the plate itself is a shield, with a bone half as an emblem."""
    def line(colour, width, inside):
        return f'<path d="{SHIELD}" fill="{inside}" stroke="{colour}" stroke-width="{width}" stroke-linejoin="round"/>'
    return (f'<g transform="translate(24 19)">{line(DARK, 5.6, DARK)}<g fill-opacity=".5">{line(fill, 1.8, fill)}</g>'
            f'<g transform="translate(0 -.3) scale(.56)">{line(BONE, 3, DARK)}<path d="{SHIELD_HALF}" fill="{BONE}"/></g></g>')


def disc(fill):
    return (f'<circle cx="24" cy="19" r="17" fill="{DARK}"/><circle cx="24" cy="19" r="15.7" fill="{DARK}"/>'
            f'<circle cx="24" cy="19" r="14" fill="{fill}" fill-opacity=".5" stroke="{fill}" stroke-width="1.8"/>')


def check_badge(x=36.5, y=31):
    return (f'<circle cx="{x}" cy="{y}" r="6" fill="{DARK}" stroke="{STATE_FILL["cleared"]}" stroke-width="1.3"/>'
            f'<path d="M{x-2.8} {y}l2 2.3 3.6-4.3" fill="none" stroke="{BONE}" stroke-width="1.8"/>')


def free_badge(x=10, y=8.5):
    """Free encounter: a gold coin crossed out in red, top-left corner."""
    line = f'<path d="M{x-5.3} {y+5.3}L{x+5.3} {y-5.3}" stroke="%s" stroke-width="%s" stroke-linecap="round"/>'
    return (f'<circle cx="{x}" cy="{y}" r="7.6" fill="{DARK}"/><circle cx="{x}" cy="{y}" r="6.2" fill="#d9ae45"/>'
            f'<circle cx="{x}" cy="{y}" r="4.3" fill="none" stroke="#8a6420" stroke-width="1.1"/>'
            + line % (DARK, 3.6) + line % ("#c23a2a", 1.9))


def star_row(n, y=43.5, step=6.4):
    s = ""
    for i in range(n):
        x = 24 + step * (i - (n - 1) / 2)
        pts = " ".join("%.2f,%.2f" % (x + math.cos(-math.pi / 2 + j * math.pi / 5) * r, y + math.sin(-math.pi / 2 + j * math.pi / 5) * r)
                       for j in range(10) for r in (3.6 if j % 2 == 0 else 1.6,))
        s += f'<polygon points="{pts}" fill="{BONE}" stroke="{DARK}" stroke-width="1.8" stroke-linejoin="round" paint-order="stroke"/>'
    return s


def render(body):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="{ICON_CELL}" height="{ICON_CELL}">{body}</svg>'
    png = subprocess.run(["rsvg-convert"], input=svg.encode(), capture_output=True, check=True).stdout
    return Image.open(io.BytesIO(png)).convert("RGBA")


def relocate_icon():
    """Zone exit at the hideout (step 4.2): the same diamond, muted blue, with an arrow to the right."""
    return render(diamond(RELOCATE_FILL) + f'<path d="M13.5 16h10v-5.5l11 8.5-11 8.500V22h-10z" fill="{BONE}" stroke="{DARK}" '
                  'stroke-width="1.6" stroke-linejoin="round" paint-order="stroke"/>')


STARS = 5
ICON_CELL = 48
ICON_TOP = 64                     # first spot row; rows: squad states, then lair states (STATES order)
KINDS = ("squad", "lair", "free", "defense")
KIND_PREFIX = {"squad": "", "lair": "lair_", "free": "free_", "defense": "defense_"}
STATE_PREFIX = {"not_cleared": "", "active": "active_", "cleared": "cleared_"}
SPOT_SIZE = 44


def spot_row(state, kind):
    return ICON_TOP + (KINDS.index(kind) * len(STATES) + STATES.index(state)) * ICON_CELL


def spot_name(state, kind, stars):
    return KIND_PREFIX[kind] + STATE_PREFIX[state] + str(stars)


def spot_with_stars(state, kind, stars):
    """Squad - diamond with a knife, defence - shield, lair - disc with a paw, free - squad with a crossed coin; colour = state."""
    fill = STATE_FILL[state]
    if kind == "lair":
        body = disc(fill) + symbol(paw())
    elif kind == "defense":
        body = shield(fill)
    else:
        body = diamond(fill) + symbol(knife(), 20.5, 0.82)
    if state == "cleared":
        body += check_badge()
    if kind == "free":
        body += free_badge()
    body += star_row(stars)
    return render(body)


def cells():
    for kind in KINDS:
        for state in STATES:
            for stars in range(1, STARS + 1):
                yield kind, state, stars


RELOCATE_TOP = ICON_TOP + len(KINDS) * len(STATES) * ICON_CELL

# ---- the aim around the spot under the cursor: a flipbook, two rows of 16 frames per colour (zch_map.script reads
# the same numbers). A cell covers 96x96 units of the 48x48 spot grid, centred on the plate (24, 20).
AIM_CELL, AIM_COLS = 128, 16
AIM_ENTRY, AIM_LOOP = 8, 24       # frames: the corners appear / breathe
AIM_ENTRY_SEC, AIM_LOOP_SEC = 0.16, 1.6
AIM_COLOURS = ("#ff8a5c", "#ffcf5e", "#c3e07a", "#9fd6ea")   # not cleared, active, cleared, zone exit


def aim_svg(t, colour):
    """Four corners and nothing else (author 2026-12-29): fade in while closing a little, then breathe."""
    k = min(1.0, t / AIM_ENTRY_SEC)
    d = 23 + 5 * (1 - k) ** 2 + (1 - math.cos((t - AIM_ENTRY_SEC) * 2 * math.pi / AIM_LOOP_SEC)) * 1.1 * (t > AIM_ENTRY_SEC)
    body = ""
    for stroke, width in ((DARK, 4.6), (colour, 2.2)):
        for a in (0, 90, 180, 270):
            body += (f'<path transform="rotate({a})" d="M{-d:.3f} {-d + 8:.3f}V{-d:.3f}H{-d + 8:.3f}" stroke="{stroke}" '
                     f'stroke-width="{width}" fill="none"/>')
    return f'<g opacity="{k:.2f}">{body}</g>'


def aim_sheet():
    rows = len(AIM_COLOURS) * 2
    svg = ""
    for c, colour in enumerate(AIM_COLOURS):
        for i in range(AIM_ENTRY + AIM_LOOP):
            t = (i + 1) * AIM_ENTRY_SEC / AIM_ENTRY if i < AIM_ENTRY else \
                AIM_ENTRY_SEC + (i - AIM_ENTRY + 1) * AIM_LOOP_SEC / AIM_LOOP
            x, y = i % AIM_COLS * 96, (c * 2 + i // AIM_COLS) * 96
            svg += f'<svg x="{x}" y="{y}" width="96" height="96" viewBox="-48 -48 96 96">{aim_svg(t, colour)}</svg>'
    w, h = AIM_COLS * AIM_CELL, rows * AIM_CELL
    doc = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {AIM_COLS * 96} {rows * 96}" width="{w}" height="{h}">{svg}</svg>'
    png = subprocess.run(["rsvg-convert"], input=doc.encode(), capture_output=True, check=True).stdout
    return Image.open(io.BytesIO(png)).convert("RGBA")


def write_texture_ids(path):
    lines = ['<w>', '\t<!-- Zachistka (zch): own UI icons (textures\\ui\\ui_zch_icons.dds). Generated by',
             '\t     tools/icons/make_zch_icons.py - do not edit by hand. -->',
             '\t<file name="ui\\ui_zch_icons">']
    row = '\t\t<texture id="ui_zch_%s" x="%d" y="%d" width="%d" height="%d" />'
    for kind, state, stars in cells():
        lines.append(row % ("enc_" + spot_name(state, kind, stars), (stars - 1) * ICON_CELL, spot_row(state, kind),
                            ICON_CELL, ICON_CELL))
    lines.append(row % ("relocate", 0, RELOCATE_TOP, ICON_CELL, ICON_CELL))
    lines += ['\t</file>', '\t<file name="ui\\ui_zch_aim">', row % ("aim", 0, 0, AIM_CELL, AIM_CELL)]
    lines += ['\t</file>', '</w>', '']
    open(path, "w", encoding="utf-8", newline="\n").write("\n".join(lines))


def write_spots(path):
    lines = ['<!-- Zachistka (zch): PDA map spots of encounters. Generated by tools/icons/make_zch_icons.py - do not',
             '     edit by hand. Included into ui\\map_spots*.xml by modxml_zch.script (DXML). Squads - diamond with a knife,',
             '     positions to hold - shield, lairs - disc with a paw; red - not cleared, ochre - active (portal open / fight), olive - cleared; stars',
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
    tex.alpha_composite(relocate_icon(), (0, RELOCATE_TOP))
    tex.save(gamedata + "/textures/ui/ui_zch_icons.dds", format="DDS")
    aim_sheet().save(gamedata + "/textures/ui/ui_zch_aim.dds", format="DDS", pixel_format="DXT5")
    write_texture_ids(gamedata + "/configs/ui/textures_descr/ui_zch.xml")
    write_spots(gamedata + "/configs/ui/map_spots_zch.xml")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
