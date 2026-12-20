"""Run: python3 tools/ornaments.py  (writes site/ornaments/*.svg)

Original хээ угалз ornaments for Naadam Chaos (own geometry, not traced from any book).

frame.svg : 120x120 tile for CSS border-image (slice 40). Double-line "ribbon" frame whose
            corners roll into a horn spiral (эвэр угалз). Corners are mirrored, so the frame is symmetric.
waves.svg : 40x24 repeat-x band of breaking waves (усан хээ) on a base line.
Ribbon look: a wide stroke with a thin transparent line cut down its middle (SVG mask),
so it works on any background, like the outlined ribbons of traditional хээ.
"""
import math, os, sys

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "site", "ornaments")
os.makedirs(OUT, exist_ok=True)
W, CUT = 5.0, 1.7          # ribbon width and the clear line inside it


def spiral(cx, cy, r0, th0, dth, k, steps=140):
    """log spiral around (cx,cy): radius r0 at angle th0 (deg), shrinking as it turns by dth (deg)."""
    pts = []
    for i in range(steps + 1):
        t = dth * i / steps
        r = r0 * math.exp(-k * math.radians(abs(t)))
        a = math.radians(th0 + t)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def d_of(pts):
    return "M" + " L".join(f"{x:.2f} {y:.2f}" for x, y in pts)


def trim(pts, start, end):
    """drop `start` units of length at the start and `end` at the end (closes the ribbon ends)."""
    def cut(p, n):
        acc, i = 0.0, 0
        while i < len(p) - 1 and acc < n:
            acc += math.dist(p[i], p[i + 1]); i += 1
        return p[i:]
    p = cut(pts, start)
    return cut(p[::-1], end)[::-1]


def line(x0, y0, x1, y1, n=8):
    return [(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n) for i in range(n + 1)]


def ribbon_svg(w, h, paths, color, extra="", open_ends=()):
    """paths: list of point lists. open_ends: indexes of paths whose ends should stay open (they continue in the next tile)."""
    white = "".join(f'<path d="{d_of(p)}"/>' for p in paths)
    black = "".join(f'<path d="{d_of(p if i in open_ends else trim(p, 0, 2.6))}"/>' for i, p in enumerate(paths))
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">'
            f'<defs><mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="{w}" height="{h}">'
            f'<g fill="none" stroke="#fff" stroke-width="{W}" stroke-linecap="round" stroke-linejoin="round">{white}</g>'
            f'<g fill="none" stroke="#000" stroke-width="{CUT}" stroke-linecap="round" stroke-linejoin="round">{black}</g>'
            f'</mask></defs><rect width="{w}" height="{h}" fill="{color}" mask="url(#m)"/>{extra}</svg>')


# ---------------------------------------------------------------- frame (border-image tile)
def corner_paths():
    """top-left corner in a 40x40 box. Top line y=7 rolls into a horn spiral; the left line x=7 joins it."""
    E, R0, k = 7.0, 14.0, 0.2
    r_left = R0 * math.exp(-k * math.pi / 2)
    cx, cy = E + r_left, E + R0
    top = line(40, E, cx, E)                                  # top edge, from the slice border to the spiral
    sp = spiral(cx, cy, R0, -90, -470, k)                     # counter-clockwise inward, ~1.3 turns
    left = line(E, 40, E, cy)                                 # left edge up into the spiral's outer turn
    # a small horn that sprouts from the top line and curls down (second, smaller угалз)
    bx = 31.0
    horn = [(bx, E)] + spiral(bx - 0.0, E + 6.2, 6.2, -90, 300, 0.33, 80)[1:]
    return [top + sp[1:], left, horn]


def mirror(paths, mx, my, size=120):
    return [[(size - x if mx else x, size - y if my else y) for x, y in p] for p in paths]


tl = corner_paths()
edges = [line(40, 7, 80, 7), line(7, 40, 7, 80), line(113, 40, 113, 80), line(40, 113, 80, 113)]
frame_paths = tl + mirror(tl, 1, 0) + mirror(tl, 0, 1) + mirror(tl, 1, 1) + edges
# a small solid lozenge in each outer corner
loz = ""
open(f"{OUT}/frame.svg", "w").write(ribbon_svg(120, 120, frame_paths, "#ffb400", loz, open_ends={1, 4, 7, 10, 12, 13, 14, 15}))

# ---------------------------------------------------------------- waves (repeat-x band)
def wave_paths():
    base = 20.0
    cx, cy, r0, k = 25.0, 9.5, 7.0, 0.19
    top = (cx, cy - r0)
    # rising line from the base (x=0) to the top of the curl, as a cubic sampled into points
    p0, p1, p2, p3 = (0.0, base), (9.0, base), (11.0, top[1]), top
    rise = []
    for i in range(41):
        t = i / 40
        x = (1-t)**3*p0[0] + 3*(1-t)**2*t*p1[0] + 3*(1-t)*t**2*p2[0] + t**3*p3[0]
        y = (1-t)**3*p0[1] + 3*(1-t)**2*t*p1[1] + 3*(1-t)*t**2*p2[1] + t**3*p3[1]
        rise.append((x, y))
    curl = spiral(cx, cy, r0, -90, 430, k)                     # clockwise: forward, down, back, in
    baseline = line(-2, base, 42, base)
    return [rise + curl[1:], baseline]


wp = wave_paths()
open(f"{OUT}/waves.svg", "w").write(ribbon_svg(40, 24, wp, "#e0303b", open_ends=(1,)))
print("written", os.listdir(OUT))
