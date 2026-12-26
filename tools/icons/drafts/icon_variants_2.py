"""Second round of encounter icon drafts (author 2026-12-26: muted, fitting the map palette): 10 variants.
Run: python3 icon_variants_2.py <map.png> <out.png>   (needs rsvg-convert and Pillow)"""
import io, math, random, subprocess, sys
from PIL import Image, ImageDraw, ImageFont

BONE, RUST, OCHRE, OLIVE, DARK = "#d3c9ab", "#b0553a", "#d2a044", "#8b9a63", "#191813"
STATE = {"new": RUST, "active": OCHRE, "done": OLIVE}


def poly(p, f, extra=""):
    return f'<polygon points="{" ".join(f"{x},{y}" for x, y in p)}" fill="{f}" {extra}/>'


# ---- symbols: centre 0,0, about 24 px wide; c - colour, k - colour of the holes
def rifle(c, k):
    return (f'<g fill="{c}"><path d="M-13-2.6h4.5v-1.2h2v1.2h3.2l1-1.5h6.5l1 1.7 7.8 1v4.6l-6.6-2.2-1.6.2 1.2 4.6h-3l-1.9-4.6h-1.7'
            f'c.2 2.8-.8 5.4-2.6 7.4l-3-1.4c1.4-1.9 2-3.8 1.8-6h-3.4v-1.4H-13z"/></g>')
def crossed(c, k):
    r = f'<path d="M-1-14h2v8h1.2v7h1l1 9-2 3h-3.4l-1-3 .2-9H-2.2v-7H-1z" fill="{c}" stroke="{k}" stroke-width=".9"/>'
    return f'<g transform="rotate(45)">{r}</g><g transform="rotate(-45)">{r}</g>'
def skull(c, k):
    return (f'<path d="M0-11c6.6 0 10 4.3 10 9.3 0 3-1.300 5-3.600 6.300V9.500H-6.400V4.600C-8.700 3.300-10 1.300-10-1.700-10-6.700-6.600-11 0-11z" fill="{c}"/>'
            f'<circle cx="-4.200" cy="-1.300" r="2.700" fill="{k}"/><circle cx="4.200" cy="-1.300" r="2.700" fill="{k}"/>'
            f'<path d="M0 2l1.500 3h-3z" fill="{k}"/><path d="M-2.200 6.500v3M0 6.500v3M2.200 6.500v3" stroke="{k}" stroke-width="1"/>')
def mask(c, k):
    return (f'<path d="M0-11.500c6.500 0 9.500 4.500 9.500 9.500 0 5-2 8-5 9.500h-9c-3-1.500-5-4.500-5-9.500 0-5 3-9.500 9.500-9.500z" fill="{c}"/>'
            f'<circle cx="-4.300" cy="-2.500" r="3.200" fill="{k}"/><circle cx="4.300" cy="-2.500" r="3.200" fill="{k}"/>'
            f'<circle cx="0" cy="6.500" r="5.200" fill="{k}"/><circle cx="0" cy="6.500" r="4" fill="{c}"/>'
            f'<path d="M-2.200 5.300h4.400M-2.200 7.700h4.400" stroke="{k}" stroke-width="1.100"/>')
def bullets(c, k):
    one = lambda x: f'<path d="M{x-2.500}-4c0-3.500 1-5.500 2.500-7.500 1.500 2 2.500 4 2.500 7.500z M{x-2.500}-3h5v11h-5z M{x-3} 9h6v2h-6z" fill="{c}"/>'
    return one(-7.5) + one(0) + one(7.5)
def paw(c, k):
    s = f'<path d="M0-1c4 0 7.500 4 7.500 7.300 0 2.700-2 3.700-4 3.200-2.200-.600-4.800-.600-7 0-2 .500-4-.500-4-3.200C-7.500 3-4-1 0-1z" fill="{c}"/>'
    for x, y, a in ((-8.6, -2.6, -25), (-3.4, -7.4, -8), (3.4, -7.4, 8), (8.6, -2.6, 25)):
        s += f'<path d="M{x-2.300} {y+1}c0-2 1-4.500 2.300-6 1.300 1.500 2.300 4 2.300 6s-1 2.800-2.300 2.800-2.300-.800-2.300-2.800z" fill="{c}" transform="rotate({a} {x} {y})"/>'
    return s
def claws(c, k):
    return "".join(f'<path d="M{x+4}-12c-.500 8-3 16-8 23 1.500-8 2.500-16 4.500-23z" fill="{c}"/>' for x in (-7.5, 0, 7.5))
def beast(c, k):
    return (f'<path d="M-11-10l5 3.500c4-1.700 8-1.700 12 0L11-10 9.500-1c-.500 3-2.500 5-4.500 6L3.500 11h-7L-5 5c-2-1-4-3-4.500-6z" fill="{c}"/>'
            f'<path d="M-7-2.500l5 2.200-1.300 2c-1.800 0-3.400-1.500-3.700-4.200zM7-2.500l-5 2.200 1.300 2c1.800 0 3.400-1.500 3.700-4.200z" fill="{k}"/>'
            f'<path d="M-3 11l1.200-4L0 9.500 1.800 7 3 11z" fill="{k}"/>')
def fangs(c, k):
    return (f'<path d="M-12-8h24l-1 4-2.500 9-2.500-8-2 4.500L2-2 0 3-2-2l-2 3.500L-6-3l-2.500 8L-11-4z" fill="{c}"/>'
            f'<path d="M-9 10l3-5 2.500 3.500L0 5l3.500 3.500L6 5l3 5z" fill="{c}"/>')
SYM = {f.__name__: f for f in (rifle, crossed, skull, mask, bullets, paw, claws, beast, fangs)}


def sym(name, c, k=DARK, x=24, y=19, s=.8, shadow=0):
    g = f'<g transform="translate({x} {y}) scale({s})">{SYM[name](c, k)}</g>'
    if shadow:
        g = f'<g transform="translate({x} {y}) scale({s})" stroke="{DARK}" stroke-width="{shadow}" stroke-linejoin="round">{SYM[name](DARK, DARK)}</g>' + g
    return g


def pips(n, kind, c, y=43.5, step=6.4):
    x0, s = 24 - step * (n - 1) / 2, ""
    for i in range(n):
        x = x0 + i * step
        if kind == "star":
            p = [(round(x + math.cos(-math.pi/2 + j*math.pi/5) * (3.6 if j % 2 == 0 else 1.6), 2),
                  round(y + math.sin(-math.pi/2 + j*math.pi/5) * (3.6 if j % 2 == 0 else 1.6), 2)) for j in range(10)]
        elif kind == "bar":
            p = [(x-1.9, y-2.6), (x+1.9, y-2.6), (x+1.9, y+2.6), (x-1.9, y+2.6)]
        elif kind == "slash":
            p = [(x-.4, y-3), (x+2.4, y-3), (x+.4, y+3), (x-2.4, y+3)]
        elif kind == "chev":
            p = [(x-2.8, y+1), (x, y-2.4), (x+2.8, y+1), (x+2.8, y+3), (x, y-.2), (x-2.8, y+3)]
        else:
            s += f'<circle cx="{x}" cy="{y}" r="2.100" fill="{c}" stroke="{DARK}" stroke-width="1.600" paint-order="stroke"/>'
            continue
        s += poly(p, c, f'stroke="{DARK}" stroke-width="1.800" stroke-linejoin="round" paint-order="stroke"')
    return s


def check(x=36.5, y=31, c=OLIVE):
    return (f'<circle cx="{x}" cy="{y}" r="6" fill="{DARK}" stroke="{c}" stroke-width="1.300"/>'
            f'<path d="M{x-2.800} {y}l2 2.300 3.600-4.300" fill="none" stroke="{BONE}" stroke-width="1.800"/>')
def free(x=10.5, y=8):
    return (f'<circle cx="{x}" cy="{y}" r="5.600" fill="{DARK}"/><circle cx="{x}" cy="{y}" r="4" fill="none" stroke="{BONE}" stroke-width="1.400"/>'
            f'<path d="M{x-4.500} {y+4.500}l9-9" stroke="{DARK}" stroke-width="3.400"/><path d="M{x-4.500} {y+4.500}l9-9" stroke="{RUST}" stroke-width="1.700"/>')
def badges(kind, st):
    return (check() if st == "done" else "") + (free() if kind == "free" else "")
def ring(r, c, dash="5 3.200", w=1.5):
    return f'<circle cx="24" cy="19" r="{r}" fill="none" stroke="{c}" stroke-width="{w}" stroke-dasharray="{dash}"/>'
def pick(kind, a, b):
    return b if kind == "lair" else a


def v1(kind, st, n):   # token: dark disc, coloured rim
    c = STATE[st]
    return (f'<circle cx="24" cy="19" r="17" fill="{DARK}"/><circle cx="24" cy="19" r="14.800" fill="#26251e" stroke="{c}" stroke-width="2"/>'
            + sym(pick(kind, "skull", "paw"), BONE, "#26251e", s=.76, y=19)
            + (ring(18.2, OCHRE) if st == "active" else "") + badges(kind, st) + pips(n, "dot", OCHRE))
def v2(kind, st, n):   # tactical plate with corner brackets
    c = STATE[st]
    b = "".join(f'<path d="M-15.500-8.500v-7h7" transform="translate(24 19) rotate({a})" fill="none" stroke="{c}" stroke-width="2.200"/>' for a in (0, 90, 180, 270))
    return (f'<path d="M12 3h24l4 4v24l-4 4H12l-4-4V7z" fill="{DARK}" fill-opacity=".82"/>' + b + sym(pick(kind, "rifle", "claws"), c if st != "new" else BONE, s=pick(kind, .92, .78))
            + badges(kind, st) + pips(n, "bar", c, step=5.6))
def v3(kind, st, n):   # pencil on the paper map
    c, rnd = {"new": "#c9604a", "active": OCHRE, "done": "#a3ab82"}[st], random.Random(5 if kind == "lair" else 2)
    s = ""
    for t in range(2):
        p = [(24 + (16 + t*1.3 + rnd.uniform(-1.1, 1.1)) * math.cos(a/14*math.tau + t), 19 + (14.5 + t + rnd.uniform(-1.1, 1.1)) * math.sin(a/14*math.tau + t)) for a in range(16 - t*2)]
        d = f"M{p[0][0]:.1f} {p[0][1]:.1f}" + "".join(f"Q{p[i][0]:.1f} {p[i][1]:.1f} {(p[i][0]+p[i+1][0])/2:.1f} {(p[i][1]+p[i+1][1])/2:.1f}" for i in range(1, len(p)-1))
        s += f'<path d="{d}" fill="none" stroke="{DARK}" stroke-width="4" stroke-opacity=".6"/><path d="{d}" fill="none" stroke="{c}" stroke-width="{1.900-t*.700}"/>'
    s += sym(pick(kind, "crossed", "claws"), c, DARK, s=.68, shadow=2.5)
    if st == "done":
        s += f'<path d="M9 33C18 25 30 14 40 4" stroke="{DARK}" stroke-width="5" stroke-opacity=".7"/><path d="M9 33C18 25 30 14 40 4" stroke="{BONE}" stroke-width="2.200" fill="none"/>'
    return s + (free() if kind == "free" else "") + pips(n, "slash", c, step=5)
def v4(kind, st, n):   # stencil, no plate
    c = STATE[st]
    return sym(pick(kind, "mask", "beast"), c if st != "new" else "#c4664a", DARK, s=1.32, y=19, shadow=3) + (ring(18.5, OCHRE) if st == "active" else "") + badges(kind, st) + pips(n, "bar", BONE, step=5.6)
def v5(kind, st, n):   # staff map signs: diamond / circle
    c = STATE[st]
    sh = (f'<circle cx="24" cy="19" r="15.500" ' if kind == "lair" else '<path d="M24 0l19 19-19 19L5 19z" ') + f'fill="{DARK}"/>'
    i = (f'<circle cx="24" cy="19" r="13" ' if kind == "lair" else '<path d="M24 3.700L39.300 19 24 34.300 8.700 19z" ') + f'fill="{c}" fill-opacity=".5" stroke="{c}" stroke-width="1.800"/>'
    return sh + i + sym(pick(kind, "crossed", "paw"), BONE, DARK, s=.68) + badges(kind, st) + pips(n, "star", BONE)
def v6(kind, st, n):   # dog tag
    c = STATE[st]
    return (f'<rect x="10" y="1" width="28" height="36" rx="9" fill="{DARK}"/><rect x="11.800" y="2.800" width="24.400" height="32.400" rx="7.500" fill="#8d897a" stroke="{c}" stroke-width="2.200"/>'
            f'<circle cx="24" cy="6.900" r="1.900" fill="{DARK}"/>' + sym(pick(kind, "skull", "beast"), "#23221c", "#8d897a", y=21.5, s=.84) + badges(kind, st) + pips(n, "dot", c))
def v7(kind, st, n):   # shoulder patch
    c = STATE[st]
    d = "M24 1c5 2.500 10 3.500 15 3.500V19c0 8.500-6 14.500-15 18.500C15 33.500 9 27.500 9 19V4.500C14 4.500 19 3.500 24 1z"
    return (f'<path d="{d}" fill="{DARK}"/><path d="{d}" fill="#3b3d2c" stroke="{c}" stroke-width="2" transform="translate(24 19) scale(.86) translate(-24 -19)"/>'
            f'<path d="{d}" fill="none" stroke="{BONE}" stroke-opacity=".45" stroke-width="1" stroke-dasharray="2 1.600" transform="translate(24 19) scale(.7) translate(-24 -19)"/>'
            + sym(pick(kind, "bullets", "fangs"), BONE, "#3b3d2c", y=18, s=.72) + badges(kind, st) + pips(n, "chev", OCHRE, step=6.6))
def v8(kind, st, n):   # worn ink stamp
    c, rnd = {"new": "#b85f47", "active": OCHRE, "done": OLIVE}[st], random.Random(3)
    holes = "".join(f'<circle cx="{rnd.uniform(6,42):.1f}" cy="{rnd.uniform(1,37):.1f}" r="{rnd.uniform(.4,1.300):.1f}" fill="#000"/>' for _ in range(46))
    return (f'<defs><mask id="w"><rect width="48" height="48" fill="#fff"/>{holes}</mask></defs><circle cx="24" cy="19" r="18" fill="{DARK}" fill-opacity=".6"/>'
            f'<g mask="url(#w)"><circle cx="24" cy="19" r="16.500" fill="none" stroke="{c}" stroke-width="2.200"/><circle cx="24" cy="19" r="13.300" fill="none" stroke="{c}" stroke-width=".9"/>'
            + sym(pick(kind, "rifle", "fangs"), c, DARK, s=.8) + "</g>" + badges(kind, st) + pips(n, "star", c))
def v9(kind, st, n):   # rusty warning sign
    c = {"new": "#a8583b", "active": "#c9993f", "done": "#7b8858"}[st]
    j = 'stroke-linejoin="round"'
    return (poly([(24, 3), (43, 35), (5, 35)], DARK, f'stroke="{DARK}" stroke-width="5" {j}') + poly([(24, 4), (42, 34.5), (6, 34.5)], c, f'stroke="{c}" stroke-width="1.500" {j}')
            + poly([(24, 9.5), (37.5, 32), (10.5, 32)], "#24231c") + sym(pick(kind, "skull", "paw"), BONE, "#24231c", y=24.3, s=.62) + badges(kind, st) + pips(n, "dot", BONE))
def v10(kind, st, n):  # GAMMA's own thin sight ring
    c = STATE[st]
    t = "".join(f'<path d="M0-18.500v5.500" transform="translate(24 19) rotate({a})" stroke="{c}" stroke-width="2.200"/>' for a in (0, 90, 180, 270))
    return (f'<circle cx="24" cy="19" r="18" fill="{DARK}" fill-opacity=".72"/><circle cx="24" cy="19" r="15.500" fill="none" stroke="{c}" stroke-width="1.800" stroke-dasharray="{"18.350 6" if st != "active" else "4 2.500"}" stroke-dashoffset="-3"/>'
            + t + sym(pick(kind, "mask", "beast"), c if st != "new" else "#c9674c", DARK, s=.72) + badges(kind, st) + pips(n, "chev", c, step=6.6))


VARIANTS = [(v1, "Жетон"), (v2, "Тактическая рамка"), (v3, "Карандаш на карте"), (v4, "Трафарет"), (v5, "Штабная карта"),
            (v6, "Армейский жетон"), (v7, "Нашивка"), (v8, "Печать"), (v9, "Ржавый знак"), (v10, "Прицел GAMMA")]
SHOW = [("squad", "new", 4), ("squad", "active", 3), ("squad", "done", 2), ("lair", "new", 5), ("lair", "done", 3), ("free", "new", 1)]


def render(fn, kind, st, n, px):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="{px}" height="{px}">{fn(kind, st, n)}</svg>'
    return Image.open(io.BytesIO(subprocess.run(["rsvg-convert"], input=svg.encode(), capture_output=True, check=True).stdout)).convert("RGBA")


def main(map_png, out):
    m = Image.open(map_png).convert("RGB")
    W, H, big, small = 760, 176, 88, 44
    sheet = Image.new("RGB", (W * 2 + 12, (H + 8) * 5 + 34), (18, 18, 15))
    f = ImageFont.truetype(subprocess.run(["fc-match", "-f", "%{file}", "DejaVu Sans:bold"], capture_output=True, text=True).stdout, 17)
    d = ImageDraw.Draw(sheet)
    for c in (0, 1):
        for i, t in enumerate(("отряд", "идёт бой", "зачищен", "логово", "зачищено", "бесплатно")):
            d.text((c * (W + 12) + 70 + i * 122, 16), t, font=f, fill=(190, 184, 160), anchor="mm")
    for i, (fn, name) in enumerate(VARIANTS):
        x, y = (i % 2) * (W + 12), 32 + (i // 2) * (H + 8)
        sx, sy = 170 + (i % 2) * 100, 200 + i * 45
        p = m.crop((sx, sy, sx + W, sy + H)).convert("RGBA")
        for j, a in enumerate(SHOW):
            cx = 70 + j * 122
            p.alpha_composite(render(fn, *a, big), (cx - big // 2, 30))
            p.alpha_composite(render(fn, *a, small), (cx - small // 2, 126))
        sheet.paste(p.convert("RGB"), (x, y))
        d.rectangle([x, y, x + 34 + int(d.textlength(name, font=f)) + (8 if i > 8 else 0), y + 24], fill=(18, 18, 15))
        d.text((x + 8, y + 12), f"{i+1}. {name}", font=f, fill=(225, 215, 185), anchor="lm")
    sheet.save(out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
