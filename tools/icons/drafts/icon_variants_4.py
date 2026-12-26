"""Author's pick 2026-12-26: staff map plates, gas mask / paw; the crossed coin of free encounters - gold or bronze.
Run: python3 icon_variants_4.py <map.png> <out.png>"""
import subprocess, sys
from PIL import Image, ImageDraw, ImageFont
from icon_variants_2 import DARK, check, render
from icon_variants_3 import staff

COINS = [("1. Золото", "#d9ae45", "#8a6420"), ("2. Бронза", "#b87f4a", "#6b4222")]
SLASH = "#c23a2a"


def coin(face, edge, x=10, y=8.5):
    return (f'<circle cx="{x}" cy="{y}" r="7.600" fill="{DARK}"/><circle cx="{x}" cy="{y}" r="6.200" fill="{face}"/>'
            f'<circle cx="{x}" cy="{y}" r="4.300" fill="none" stroke="{edge}" stroke-width="1.100"/>'
            f'<path d="M{x-5.300} {y+5.300}L{x+5.300} {y-5.300}" stroke="{DARK}" stroke-width="3.600" stroke-linecap="round"/>'
            f'<path d="M{x-5.300} {y+5.300}L{x+5.300} {y-5.300}" stroke="{SLASH}" stroke-width="1.900" stroke-linecap="round"/>')


def variant(face, edge):
    base = staff("paw")
    return lambda kind, st, n: base("squad" if kind == "free" else kind, st, n) + (coin(face, edge) if kind == "free" else "")


SHOW = [("free", "new", 1), ("free", "active", 2), ("free", "done", 2), ("squad", "new", 4), ("lair", "new", 3)]
NAMES = ("бесплатно", "идёт бой", "зачищено", "отряд", "логово")


def main(map_png, out):
    m = Image.open(map_png).convert("RGB").resize((1300, 1300))
    W, H = 900, 270
    sheet = Image.new("RGB", (W, (H + 8) * 2 + 32), (18, 18, 15))
    f = ImageFont.truetype(subprocess.run(["fc-match", "-f", "%{file}", "DejaVu Sans:bold"], capture_output=True, text=True).stdout, 18)
    d = ImageDraw.Draw(sheet)
    for j, t in enumerate(NAMES):
        d.text((100 + j * 172, 16), t, font=f, fill=(190, 184, 160), anchor="mm")
    for i, (name, face, edge) in enumerate(COINS):
        y, fn = 32 + i * (H + 8), variant(face, edge)
        p = m.crop((90, 320 + i * 260, 90 + W, 320 + i * 260 + H)).convert("RGBA")
        for j, a in enumerate(SHOW):
            cx = 100 + j * 172
            p.alpha_composite(render(fn, *a, 144), (cx - 72, 34))
            p.alpha_composite(render(fn, *a, 44), (cx - 22, 206))
        sheet.paste(p.convert("RGB"), (0, y))
        d.rectangle([0, y, 16 + int(d.textlength(name, font=f)), y + 26], fill=(18, 18, 15))
        d.text((8, y + 13), name, font=f, fill=(225, 215, 185), anchor="lm")
    sheet.save(out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
