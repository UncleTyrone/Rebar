"""Rebar's README art (Rebar's own; README.md is not taken from larp, see sync/larp-sync.py DROP).

    python -I scripts/build/readme-art.py <repo> [<screenshots dir>]

Writes into <repo>/docs/images/readme/:
  banner-<slug>.png  one section banner per README section: the title in the wordmark's colours
                     (violet into pink into orange, dark outline) on the launcher's night surface,
                     with the intro's setting sun and a palm, over the cards' sunset band;
  hero.jpg           the dusk intro (from <screenshots dir>/Launcher_Intro.png, its skip line and
                     music panel cut off);
  launcher-*.png     the launcher pages from <screenshots dir>, with the owner's paths and
                     hardware line blurred (the originals are never committed: docs/images/.gitignore).
Without <screenshots dir> only the banners are made. Needs Pillow and Windows' Segoe UI Black.
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

BANNERS = {
    "release": "Releases: One File",
    "launcher": "The Launcher",
    "docs": "Documentation Hub",
    "stock": "Original Source vs. Rebar",
    "quick-start": "5-Step Quick Start",
    "diagnosis": "Fast Self-Diagnosis",
    "bugs": "Reporting Bugs",
    "added": "What's Added in Rebar",
    "sync": "The Sync Program",
    "history": "Release History",
    "building": "Building from Source",
    "credits": "Credits & License",
}

# The launcher's Theme.xaml and the wordmark.
NIGHT = (17, 13, 28)
SURFACE2 = (35, 26, 56)
LINE = (58, 43, 82)
PINK = (255, 79, 163)
ORANGE = (255, 184, 92)
VIOLET = (123, 63, 242)
LILAC = (190, 150, 255)
TEAL = (92, 235, 255)
OUTLINE = (42, 14, 66)
PALM = (52, 18, 84)
SUN_TOP = (255, 236, 190)
SUN_LOW = (255, 150, 110)

FONT = os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts", "seguibl.ttf")

W, H = 1600, 150


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def ramp(stops, t):
    t = min(max(t, 0.0), 1.0)
    for i in range(len(stops) - 1):
        (p0, c0), (p1, c1) = stops[i], stops[i + 1]
        if t <= p1:
            return lerp(c0, c1, (t - p0) / (p1 - p0) if p1 > p0 else 0.0)
    return stops[-1][1]


def gradient(size, stops, vertical):
    w, h = size
    im = Image.new("RGB", size)
    px = im.load()
    n = h if vertical else w
    line = [ramp(stops, i / max(n - 1, 1)) for i in range(n)]
    for y in range(h):
        for x in range(w):
            px[x, y] = line[y] if vertical else line[x]
    return im


def palm(draw, x, base, height, scale, color):
    # A leaning trunk and seven fronds, as in the wordmark's palms.
    top = (x + 26 * scale, base - height)
    steps = 14
    for i in range(steps):
        t0, t1 = i / steps, (i + 1) / steps
        def at(t):
            return (x + 26 * scale * (t ** 1.6), base - height * t)
        w = (9 - 5 * t0) * scale
        (ax, ay), (bx, by) = at(t0), at(t1)
        draw.polygon([(ax - w, ay), (ax + w, ay), (bx + w * 0.9, by), (bx - w * 0.9, by)], fill=color)
    for ang, ln in ((-170, 70), (-140, 78), (-105, 60), (-70, 64), (-35, 80), (-8, 72), (25, 58)):
        a = math.radians(ang)
        pts_up, pts_dn = [], []
        for k in range(11):
            t = k / 10
            droop = 26 * scale * t * t
            px_ = top[0] + math.cos(a) * ln * scale * t
            py_ = top[1] + math.sin(a) * ln * scale * t + droop
            half = 9 * scale * math.sin(math.pi * min(t * 1.1, 1.0)) * (1 - 0.25 * t)
            nx, ny = -math.sin(a), math.cos(a)
            pts_up.append((px_ + nx * half, py_ + ny * half))
            pts_dn.append((px_ - nx * half, py_ - ny * half))
        draw.polygon(pts_up + pts_dn[::-1], fill=color)
    draw.ellipse([top[0] - 7 * scale, top[1] - 6 * scale, top[0] + 7 * scale, top[1] + 6 * scale], fill=color)


def banner(title):
    ss = 2  # drawn at twice the size, then reduced, for smooth edges
    w, h = W * ss, H * ss
    im = gradient((w, h), [(0.0, NIGHT), (0.55, SURFACE2), (1.0, NIGHT)], vertical=False).convert("RGBA")
    d = ImageDraw.Draw(im)

    # The setting sun on its horizon, left: glow, banded disc, reflection lines.
    cx, horizon, r = 120 * ss, 112 * ss, 62 * ss
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([cx - r * 1.7, horizon - r * 1.7, cx + r * 1.7, horizon + r * 1.7], fill=PINK + (90,))
    glow = glow.filter(ImageFilter.GaussianBlur(26 * ss))
    im.alpha_composite(glow)
    sun = gradient((2 * r, r), [(0.0, SUN_TOP), (0.65, ORANGE), (1.0, SUN_LOW)], vertical=True).convert("RGBA")
    mask = Image.new("L", (2 * r, r), 0)
    md = ImageDraw.Draw(mask)
    md.ellipse([0, 0, 2 * r, 2 * r], fill=255)
    for i, y in enumerate(range(int(r * 0.55), r, int(9 * ss))):  # the retro cut lines
        md.rectangle([0, y, 2 * r, y + int((1.5 + i) * ss)], fill=0)
    im.paste(sun, (cx - r, horizon - r), mask)
    d.line([(0, horizon), (w, horizon)], fill=lerp(PINK, NIGHT, 0.35) + (255,), width=2 * ss)
    for i, (half, dy) in enumerate(((48, 9), (36, 17), (26, 25), (16, 32))):
        col = lerp(ORANGE, NIGHT, 0.25 + 0.17 * i)
        d.line([(cx - half * ss, horizon + dy * ss), (cx + half * ss, horizon + dy * ss)], fill=col + (255,), width=2 * ss)

    palm(d, 214 * ss, horizon, 62 * ss, 0.72 * ss, PALM + (255,))
    palm(d, w - 120 * ss, horizon + 2 * ss, 66 * ss, 0.8 * ss, PALM + (255,))
    palm(d, w - 176 * ss, horizon + 2 * ss, 46 * ss, 0.58 * ss, lerp(PALM, SURFACE2, 0.35) + (255,))

    # The title: the wordmark's fill (violet, pink, orange downwards) with a dark outline and a soft glow.
    size = 74 * ss
    font = ImageFont.truetype(FONT, size)
    x0, y0 = 300 * ss, 0
    box = d.textbbox((0, 0), title, font=font, stroke_width=5 * ss)
    th = box[3] - box[1]
    y0 = (h - th) // 2 - box[1] - 6 * ss
    tmask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(tmask).text((x0, y0), title, font=font, fill=255)
    omask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(omask).text((x0, y0), title, font=font, fill=255, stroke_width=5 * ss, stroke_fill=255)
    halo = Image.new("RGBA", (w, h), PINK + (0,))
    halo.putalpha(omask.filter(ImageFilter.GaussianBlur(14 * ss)).point(lambda v: v * 0.55))
    im.alpha_composite(halo)
    im.paste(Image.new("RGBA", (w, h), OUTLINE + (255,)), (0, 0), omask)
    tb = (y0 + box[1] + 5 * ss, y0 + box[3] - 5 * ss)
    fill = Image.new("RGB", (w, h))
    col = gradient((1, tb[1] - tb[0]), [(0.0, VIOLET), (0.48, PINK), (0.78, (255, 128, 120)), (1.0, ORANGE)], vertical=True)
    fill.paste(col.resize((w, tb[1] - tb[0])), (0, tb[0]))
    fill.paste(col.getpixel((0, 0)), (0, 0, w, tb[0]))
    fill.paste(col.getpixel((0, col.height - 1)), (0, tb[1], w, h))
    im.paste(fill.convert("RGBA"), (0, 0), tmask)

    # The cards' band along the bottom: pink, lilac, teal.
    band = gradient((w, 5 * ss), [(0.0, PINK), (0.5, LILAC), (1.0, TEAL)], vertical=False).convert("RGBA")
    im.alpha_composite(band, (0, h - 5 * ss))
    d.line([(0, 0), (w, 0)], fill=LINE + (255,), width=ss)
    return im.resize((W, H), Image.LANCZOS).convert("RGB")


def blurred(im, boxes, radius=9):
    im = im.copy()
    for box in boxes:
        part = im.crop(box)
        small = part.resize((max(1, part.width // 10), max(1, part.height // 10)), Image.BILINEAR)
        part = small.resize(part.size, Image.BILINEAR).filter(ImageFilter.GaussianBlur(radius))
        im.paste(part, box)
    return im


def main():
    if len(sys.argv) not in (2, 3):
        print(__doc__)
        return 2
    repo = sys.argv[1]
    out = os.path.join(repo, "docs", "images", "readme")
    os.makedirs(out, exist_ok=True)
    for slug, title in BANNERS.items():
        banner(title).save(os.path.join(out, "banner-%s.png" % slug), optimize=True)
    if len(sys.argv) == 3 and not os.path.isfile(os.path.join(sys.argv[2], "Launcher_Intro.png")):
        print("no Launcher_*.png in %s: the screenshots in readme/ are left as they are" % sys.argv[2])
    elif len(sys.argv) == 3:
        src = sys.argv[2]
        intro = Image.open(os.path.join(src, "Launcher_Intro.png")).convert("RGB")
        intro.crop((0, 70, intro.width, 760)).save(os.path.join(out, "hero.jpg"), quality=88, optimize=True, progressive=True)
        play = Image.open(os.path.join(src, "Launcher_Play.png")).convert("RGB")
        # The build's folder, the Game and Branch folders, and the hardware line.
        play = blurred(play, [(500, 577, 792, 598), (424, 670, 619, 702), (424, 718, 619, 750), (326, 804, 800, 840)])
        play.save(os.path.join(out, "launcher-play.png"), optimize=True)
        gs = Image.open(os.path.join(src, "Launcher_GameSettings.png")).convert("RGB")
        gs.save(os.path.join(out, "launcher-game-settings.png"), optimize=True)
    for f in sorted(os.listdir(out)):
        print("%-32s %7d bytes" % (f, os.path.getsize(os.path.join(out, f))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
