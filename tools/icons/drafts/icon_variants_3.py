"""Author's pick 2026-12-26: "staff map" plates (variant 5) with the gas mask of variant 10; the lair symbol - paw or beast.
Run: python3 icon_variants_3.py <map.png> <out.png>"""
import subprocess, sys
from PIL import Image, ImageDraw, ImageFont
from icon_variants_2 import BONE, DARK, STATE, badges, pips, render, sym


def staff(lair_symbol):
    def f(kind, st, n):
        c, lair = STATE[st], kind == "lair"
        plate = ('<circle cx="24" cy="19" r="16.500" ' if lair else '<path d="M24-1l20 20-20 20L4 19z" ') + f'fill="{DARK}"/>'
        inner = ('<circle cx="24" cy="19" r="14" ' if lair else '<path d="M24 2.700L40.300 19 24 35.300 7.700 19z" ') + f'fill="{c}" fill-opacity=".5" stroke="{c}" stroke-width="1.800"/>'
        symbol = sym(lair_symbol, BONE, DARK, s=.8) if lair else sym("mask", BONE, DARK, s=.78, y=19.5)
        return plate + inner + symbol + badges(kind, st) + pips(n, "star", BONE)
    return f


ROWS = [("А. Логово - лапа", staff("paw")), ("Б. Логово - морда мутанта", staff("beast"))]
SHOW = [("squad", "new", 4), ("squad", "active", 3), ("squad", "done", 2), ("lair", "new", 5), ("lair", "active", 4), ("lair", "done", 3), ("free", "new", 1)]
NAMES = ("отряд", "идёт бой", "зачищен", "логово", "идёт бой", "зачищено", "бесплатно")


def main(map_png, out):
    m = Image.open(map_png).convert("RGB")
    W, H = 1120, 270
    sheet = Image.new("RGB", (W, (H + 8) * 2 + 32), (18, 18, 15))
    f = ImageFont.truetype(subprocess.run(["fc-match", "-f", "%{file}", "DejaVu Sans:bold"], capture_output=True, text=True).stdout, 18)
    d = ImageDraw.Draw(sheet)
    for j, t in enumerate(NAMES):
        d.text((90 + j * 156, 16), t, font=f, fill=(190, 184, 160), anchor="mm")
    m = m.resize((1300, 1300))
    for i, (name, fn) in enumerate(ROWS):
        y = 32 + i * (H + 8)
        p = m.crop((90, 320 + i * 260, 90 + W, 320 + i * 260 + H)).convert("RGBA")
        for j, a in enumerate(SHOW):
            cx = 90 + j * 156
            p.alpha_composite(render(fn, *a, 144), (cx - 72, 34))
            p.alpha_composite(render(fn, *a, 44), (cx - 22, 206))
        sheet.paste(p.convert("RGB"), (0, y))
        d.rectangle([0, y, 16 + int(d.textlength(name, font=f)), y + 26], fill=(18, 18, 15))
        d.text((8, y + 13), name, font=f, fill=(225, 215, 185), anchor="lm")
    sheet.save(out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
