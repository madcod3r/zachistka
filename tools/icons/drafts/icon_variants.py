"""Icon variants round 2: squad vs lair, 3 states each, on a Cordon map crop."""
import math, sys
from PIL import Image, ImageDraw, ImageFont

SS = 4
OUT = (0, 0, 0, 255)
WHITE = (245, 245, 245, 255)
GOLD = (255, 205, 40, 255)
FILL = [(225, 45, 35, 255), (255, 150, 20, 255), (70, 200, 70, 255)]
N = 40


def S(v):
    return int(round(v * SS))


def canvas():
    im = Image.new("RGBA", (S(N), S(N)), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def poly(d, pts, fill, inset):
    cx = sum(p[0] for p in pts) / len(pts); cy = sum(p[1] for p in pts) / len(pts)
    d.polygon([(S(x), S(y)) for x, y in pts], fill=OUT)
    k = inset
    inner = [(cx + (x - cx) * k, cy + (y - cy) * k) for x, y in pts]
    d.polygon([(S(x), S(y)) for x, y in inner], fill=fill)


def regular(n, r, rot=0, cx=20, cy=20):
    return [(cx + r * math.cos(rot + 2 * math.pi * i / n), cy + r * math.sin(rot + 2 * math.pi * i / n)) for i in range(n)]


def check_badge(d):
    """Small green check in the lower right corner: cleared, type symbol still visible."""
    d.ellipse([S(25), S(25), S(39), S(39)], fill=OUT)
    d.ellipse([S(26.5), S(26.5), S(37.5), S(37.5)], fill=WHITE)
    pts = [(S(28.5), S(32)), (S(31), S(34.5)), (S(35.5), S(29))]
    d.line(pts, fill=(40, 160, 40, 255), width=S(2), joint="curve")


def ring(d):
    """Active: white dashed ring outside."""
    for i in range(12):
        a0 = i * 30; d.arc([S(0.5), S(0.5), S(39.5), S(39.5)], a0, a0 + 18, fill=WHITE, width=S(2))


# symbols ------------------------------------------------------------------
def sym_excl(d, s=1.0, cx=20, cy=20):
    d.rectangle([S(cx - 2 * s), S(cy - 10 * s), S(cx + 2 * s), S(cy + 3 * s)], fill=WHITE, outline=OUT, width=SS)
    d.ellipse([S(cx - 2.5 * s), S(cy + 6 * s), S(cx + 2.5 * s), S(cy + 11 * s)], fill=WHITE, outline=OUT, width=SS)


def sym_paw(d, s=1.0, cx=20, cy=21):
    d.ellipse([S(cx - 6.5 * s), S(cy - 2 * s), S(cx + 6.5 * s), S(cy + 8.5 * s)], fill=WHITE, outline=OUT, width=SS)
    for dx, dy in ((-7.5, -6), (-2.5, -9.5), (2.5, -9.5), (7.5, -6)):
        x, y = cx + dx * s, cy + dy * s
        d.ellipse([S(x - 2.4 * s), S(y - 2.8 * s), S(x + 2.4 * s), S(y + 2.8 * s)], fill=WHITE, outline=OUT, width=SS)


def sym_cross(d, cx=20, cy=20, r=8):
    d.ellipse([S(cx - r), S(cy - r), S(cx + r), S(cy + r)], outline=OUT, width=S(4))
    d.ellipse([S(cx - r + 1), S(cy - r + 1), S(cx + r - 1), S(cy + r - 1)], outline=WHITE, width=S(2))
    for a, b in (((cx, cy - r - 4), (cx, cy - r + 3)), ((cx, cy + r - 3), (cx, cy + r + 4)),
                 ((cx - r - 4, cy), (cx - r + 3, cy)), ((cx + r - 3, cy), (cx + r + 4, cy))):
        d.line([(S(a[0]), S(a[1])), (S(b[0]), S(b[1]))], fill=OUT, width=S(4))
        d.line([(S(a[0]), S(a[1])), (S(b[0]), S(b[1]))], fill=WHITE, width=S(2))


def sym_claws(d, cx=20, cy=20):
    """Three diagonal claw scratches."""
    for dx in (-6.5, 0, 6.5):
        a, b = (cx + dx + 5, cy - 10), (cx + dx - 5, cy + 10)
        d.line([(S(a[0]), S(a[1])), (S(b[0]), S(b[1]))], fill=OUT, width=S(5.5))
        d.line([(S(a[0]), S(a[1])), (S(b[0]), S(b[1]))], fill=WHITE, width=S(2.8))


def sym_person(d, cx=20, cy=20):
    d.ellipse([S(cx - 4), S(cy - 11), S(cx + 4), S(cy - 3)], fill=WHITE, outline=OUT, width=SS)
    d.pieslice([S(cx - 9), S(cy - 2), S(cx + 9), S(cy + 16)], 180, 360, fill=WHITE, outline=OUT, width=SS)


def sym_fangs(d, cx=20, cy=20):
    """Open jaw: two big fangs."""
    d.chord([S(cx - 12), S(cy - 12), S(cx + 12), S(cy + 4)], 0, 180, fill=OUT)
    for x0 in (-5.5, 5.5):
        pts = [(S(cx + x0 - 4), S(cy - 5)), (S(cx + x0 + 4), S(cy - 5)), (S(cx + x0), S(cy + 11))]
        d.polygon(pts, fill=WHITE, outline=OUT, width=SS)


def sym_helmet(d, cx=20, cy=21):
    d.pieslice([S(cx - 11), S(cy - 11), S(cx + 11), S(cy + 11)], 180, 360, fill=WHITE, outline=OUT, width=SS)
    d.rectangle([S(cx - 13), S(cy - 1), S(cx + 13), S(cy + 3)], fill=WHITE, outline=OUT, width=SS)
    d.rectangle([S(cx - 6), S(cy + 3), S(cx + 6), S(cy + 6)], fill=OUT)


def sym_pistol(d, cx=20, cy=20, s=1.0):
    """Pistol side view, muzzle to the left: long slide, raked grip, trigger guard."""
    def P(pts):
        return [(S(cx + x * s), S(cy + y * s)) for x, y in pts]
    slide = [(-13, -8), (11, -8), (11, -1.5), (-13, -1.5)]
    grip = [(3.5, -2), (11, -2), (13.5, 11), (6, 11)]
    d.polygon(P(grip), fill=WHITE, outline=OUT, width=SS)
    d.polygon(P(slide), fill=WHITE, outline=OUT, width=SS)
    d.line(P([(-0.5, -1.5), (-0.5, 3.5), (4.5, 3.5)]), fill=OUT, width=S(1.8 * s + 0.6))
    d.line(P([(-10, -5), (8, -5)]), fill=OUT, width=S(0.9))       # slide serration line


def sym_dog(d, cx=20, cy=20):
    """Dog head front view: pointed ears, muzzle."""
    head = [(-9, -9), (-4, -3), (4, -3), (9, -9), (9, 2), (4, 10), (-4, 10), (-9, 2)]
    d.polygon([(S(cx + x), S(cy + y)) for x, y in head], fill=WHITE, outline=OUT, width=SS)
    for ex in (-4, 4):
        d.ellipse([S(cx + ex - 1.6), S(cy - 0.5), S(cx + ex + 1.6), S(cy + 2.7)], fill=OUT)
    d.polygon([(S(cx - 2.5), S(cy + 5)), (S(cx + 2.5), S(cy + 5)), (S(cx), S(cy + 8))], fill=OUT)


def sym_bite(d, cx=20, cy=20):
    """Bite mark: two arcs of teeth."""
    for top in (True, False):
        y = cy - 6 if top else cy + 6
        for i, x in enumerate((-9, -4.5, 0, 4.5, 9)):
            dy = 2 if i in (0, 4) else 0
            if top:
                pts = [(x - 2.2, y - 3 + dy), (x + 2.2, y - 3 + dy), (x, y + 3 + dy)]
            else:
                pts = [(x - 2.2, y + 3 - dy), (x + 2.2, y + 3 - dy), (x, y - 3 - dy)]
            d.polygon([(S(cx + px - cx + cx) if False else S(cx + px), S(py)) for px, py in pts], fill=WHITE,
                      outline=OUT, width=SS)


# variants -----------------------------------------------------------------
def make(shape_fn, symbol_fn, state):
    im, d = canvas()
    shape_fn(d, FILL[state])
    symbol_fn(d)
    if state == 1:
        ring(d)
    if state == 2:
        check_badge(d)
    return im


shield_pts = [(20, 2), (35, 7), (34, 22), (20, 37), (6, 22), (5, 7)]
tri = lambda d, f: poly(d, [(20, 2), (38, 35), (2, 35)], f, 0.82)
hexa = lambda d, f: poly(d, regular(6, 18, math.pi / 6), f, 0.84)
circ = lambda d, f: (d.ellipse([S(3), S(3), S(37), S(37)], fill=OUT), d.ellipse([S(6), S(6), S(34), S(34)], fill=f))
VARIANTS = [
    ("E  (kept)  triangle + !  /  hexagon + paw", (tri, lambda d: sym_excl(d, 0.85, 20, 23)), (hexa, sym_paw)),
    ("F  triangle + pistol  /  hexagon + paw", (tri, lambda d: sym_pistol(d, 19, 24, 0.68)), (hexa, sym_paw)),
    ("G  shield + pistol  /  hexagon + claws", (lambda d, f: poly(d, shield_pts, f, 0.84), lambda d: sym_pistol(d, 19, 17, 0.85)),
     (hexa, sym_claws)),
    ("H  square + pistol  /  hexagon + dog head", (lambda d, f: (d.rounded_rectangle([S(4), S(4), S(36), S(36)], S(6), fill=OUT),
                    d.rounded_rectangle([S(7), S(7), S(33), S(33)], S(4), fill=f)), lambda d: sym_pistol(d, 19, 19, 0.85)),
     (hexa, sym_dog)),
    ("I  triangle + pistol  /  circle + bite", (tri, lambda d: sym_pistol(d, 19, 24, 0.68)), (circ, sym_bite)),
    ("J  triangle + pistol  /  hexagon + fangs", (tri, lambda d: sym_pistol(d, 19, 24, 0.68)), (hexa, lambda d: sym_fangs(d, 20, 19))),
]


def star_points(cx, cy, r):
    return [(cx + (r if i % 2 == 0 else r * .45) * math.cos(-math.pi / 2 + i * math.pi / 5),
             cy + (r if i % 2 == 0 else r * .45) * math.sin(-math.pi / 2 + i * math.pi / 5)) for i in range(10)]


def cell(icon, stars=3):
    n = 48 * SS
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ic = icon.resize((S(34), S(34)), Image.LANCZOS)
    im.alpha_composite(ic, ((n - ic.width) // 2, 0))
    d = ImageDraw.Draw(im)
    step = 9.4 * SS; x0 = n / 2 - step * (stars - 1) / 2
    for i in range(stars):
        d.polygon(star_points(x0 + i * step, 41 * SS, 4.6 * SS), fill=GOLD, outline=OUT, width=SS)
    return im.resize((48, 48), Image.LANCZOS)


def main(map_path, out):
    src = Image.open(map_path).convert("RGBA")
    w, h = src.size
    SC = 2
    row_h, label_w = 70, 290
    W = label_w + 2 * 3 * 60 + 40
    img = Image.new("RGBA", (W * SC, (30 + row_h * len(VARIANTS)) * SC), (25, 25, 25, 255))
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("/usr/share/fonts/TTF/DejaVuSans.ttf", 13 * SC)
    except OSError:
        font = ImageFont.load_default()
    d.text((label_w * SC, 6 * SC), "squad: new / active / cleared        lair: new / active / cleared", fill=WHITE, font=font)
    tile = src.crop((int(w * .42), int(h * .48), int(w * .42) + 420, int(h * .48) + 70))
    for r, (name, sq, lr) in enumerate(VARIANTS):
        y = (30 + r * row_h) * SC
        d.text((8 * SC, y + 24 * SC), name, fill=WHITE, font=font)
        img.alpha_composite(tile.resize(((W - label_w + 10) * SC, (row_h - 6) * SC)), ((label_w - 10) * SC, y))
        for k, (shape, sym) in enumerate((sq, lr)):
            for st in range(3):
                c = cell(make(shape, sym, st)).resize((48 * SC, 48 * SC), Image.LANCZOS)
                x = (label_w + k * 190 + st * 58) * SC
                img.alpha_composite(c, (x, y + 8 * SC))
    img.save(out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
