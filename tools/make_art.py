#!/usr/bin/env python3
"""Build the Visual Sound tracker art in the Remaster's HUD style (worn copper, dark glass).

Sources, read at build time (nothing from either game is stored in this folder):
  - Thief: Deadly Shadows HUD_new.utx: the STMgoodnessA_D metal grain for the copper
    (same as the TDS HUD mod, so both HUD pieces match)
  - the Remaster's base.kpf: Marcellus SC font for the compass letters (as TDS HUD)

Writes into src/intrface/:
  vs_face_hr.png      tracker face, HR times its base size (drawn scaled, stays sharp)
  vs_blip_hostile_hr.png  glow for hostile AI (guards...): white
  vs_blip_folk_hr.png     glow for common folk: green glass, like the light gem
  vs_n_hr.png .. vs_w_hr.png  compass letters for the bezel (N cyan, as TDS HUD)
and build/preview*.png. Sizes must match the constants in sq_scripts/visualsound.nut.
"""
import math
import os
import sys
import zipfile

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(__file__))
from utx import Package  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STEAM = os.path.expanduser('~/.local/share/Steam/steamapps/common')
TDS = os.environ.get('TDS_DIR', f'{STEAM}/Thief Deadly Shadows')
GAME = os.environ.get('THIEF_DIR', f'{STEAM}/Thief The Dark Project Remastered')

D = 100          # face size in canvas px at scale 1 (VS_FACE in the script)
HR = 6           # the _hr images are HR times larger (VS_HR): sharp up to 4K at scale 1.33
SS = 2           # extra supersampling while drawing
BLIP = 14        # blip glow size in canvas px at scale 1 (VS_BLIP)
U = HR * SS      # drawing pixels per canvas px

R_OUT = 50.0     # bezel outer radius (canvas px)
R_IN = 42.5      # bezel inner radius = edge of the glass face
# blips are placed out to R_TRACK (VS_TRACK = R_TRACK / R_OUT in the script)
BLIP_FAR = 0.7   # blips shrink to this at the edge of the range (VS_BLIP_FAR); 1.5x next to you
R_TRACK = R_IN - BLIP * BLIP_FAR / 2   # 37.6: a whole blip at the range's edge stays on the glass
LETTER = 8       # compass letter image size in canvas px at scale 1 (VS_LETTER)
R_LETTER = (R_OUT + R_IN) / 2           # letters sit on the bezel's groove (VS_LETTER_R = R_LETTER / R_OUT)
NORTH_COL = (90, 225, 255)              # cyan N, same as TDS HUD
LETTER_COL = (226, 206, 160)            # pale brass E, S, W, same as TDS HUD

COPPER = [(0.0, (22, 14, 10)), (0.25, (41, 27, 19)), (0.5, (76, 48, 32)), (0.8, (159, 102, 57)),
          (1.0, (226, 158, 96))]
OUTLINE = (20, 12, 8, 255)


def ramp(lum):
    t = lum / 255.0
    for (t0, c0), (t1, c1) in zip(COPPER, COPPER[1:]):
        if t <= t1:
            f = (t - t0) / (t1 - t0)
            return tuple(int(a + (b - a) * f) for a, b in zip(c0, c1))
    return COPPER[-1][1]


def copper_texture(grain, w, h, contrast=1.0, bias=0):
    g = grain.convert('L').resize((grain.width * U // 4, grain.height * U // 4), Image.LANCZOS)
    tiled = Image.new('L', (w, h))
    for y in range(0, h, g.height):
        for x in range(0, w, g.width):
            tiled.paste(g, (x, y))
    tiled = tiled.point(lambda v: max(0, min(255, int((v - 128) * contrast + 128 + bias))))
    lut = [ramp(i) for i in range(256)]
    chans = [tiled.point([c[k] for c in lut]) for k in range(3)]
    return Image.merge('RGBA', chans + [Image.new('L', (w, h), 255)])


def mask(w, h, fn):
    m = Image.new('L', (w, h), 0)
    fn(ImageDraw.Draw(m))
    return m


def bevel(img, m, light, dark, width):
    w, h = img.size
    alpha = img.split()[3]
    bl = m.filter(ImageFilter.GaussianBlur(width))
    up = ImageChops.subtract(m, ImageChops.offset(bl, 0, int(width)))
    dn = ImageChops.subtract(m, ImageChops.offset(bl, 0, -int(width)))
    for edge, col in ((up, light), (dn, dark)):
        layer = Image.new('RGBA', (w, h), col[:3] + (0,))
        layer.putalpha(edge.point(lambda v, a=col[3]: v * a // 255))
        img = Image.alpha_composite(img, layer)
    img.putalpha(alpha)
    return img


def outline(img, m, px, col=OUTLINE):
    edge = ImageChops.subtract(m, m.filter(ImageFilter.MinFilter(int(px) | 1)))
    layer = Image.new('RGBA', img.size, col)
    layer.putalpha(ImageChops.multiply(edge, img.split()[3]))
    return Image.alpha_composite(img, layer)


def layer_draw(img, fn):
    lay = Image.new('RGBA', img.size, (0, 0, 0, 0))
    fn(ImageDraw.Draw(lay))
    return Image.alpha_composite(img, lay)


def stud(d, x, y, r):
    d.ellipse((x - r * 1.2, y - r * 1.0, x + r * 1.2, y + r * 1.5), fill=(15, 9, 6, 170))
    d.ellipse((x - r, y - r, x + r, y + r), fill=ramp(150) + (255,))
    d.ellipse((x - r * 0.7, y - r * 0.75, x + r * 0.4, y + r * 0.35), fill=ramp(215) + (255,))
    d.ellipse((x - r * 0.4, y - r * 0.5, x - r * 0.05, y - r * 0.15), fill=(255, 220, 170, 255))


def make_face(grain):
    w = h = D * U
    c = w / 2

    def p(v):
        return v * U

    def disc(r):
        return lambda d: d.ellipse((c - p(r), c - p(r), c + p(r), c + p(r)), fill=255)

    outer = mask(w, h, disc(R_OUT - 0.6))
    glass = mask(w, h, disc(R_IN))
    band = ImageChops.subtract(outer, glass)

    img = Image.new('RGBA', (w, h), (0, 0, 0, 0))

    # dark glass face: greenish black, a little lighter toward the middle
    yy, xx = None, None
    face = Image.radial_gradient('L').resize((w, h))          # 0 in the middle, 255 at the corners
    face = face.point(lambda v: max(0, min(255, int(v * 1.4))))
    fr = face.point(lambda v: int(30 - v * 0.08))
    fg = face.point(lambda v: int(40 - v * 0.10))
    fb = face.point(lambda v: int(31 - v * 0.08))
    face_img = Image.merge('RGBA', (fr, fg, fb, Image.new('L', (w, h), 235)))
    img.paste(face_img, (0, 0), glass)

    # engraved marks on the glass: range rings at 1/3 and 2/3, spokes every 45 degrees,
    # small ticks every 15 degrees around the edge
    marks = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    md = ImageDraw.Draw(marks)
    line = ramp(170) + (120,)
    faint = ramp(150) + (70,)
    for f in (1 / 3, 2 / 3):
        r = p(R_TRACK * f)
        md.ellipse((c - r, c - r, c + r, c + r), outline=line, width=max(1, int(p(0.7))))
    for deg in range(0, 360, 45):
        a = math.radians(deg)
        r0, r1 = p(4.5), p(R_TRACK)
        md.line([(c + r0 * math.sin(a), c - r0 * math.cos(a)), (c + r1 * math.sin(a), c - r1 * math.cos(a))],
                fill=faint, width=max(1, int(p(0.5))))
    for deg in range(0, 360, 15):
        a = math.radians(deg)
        r0, r1 = p(R_IN - (3.2 if deg % 45 == 0 else 1.8)), p(R_IN - 0.3)
        md.line([(c + r0 * math.sin(a), c - r0 * math.cos(a)), (c + r1 * math.sin(a), c - r1 * math.cos(a))],
                fill=line, width=max(1, int(p(0.8))))
    marks.putalpha(ImageChops.multiply(marks.getchannel('A'), glass))
    img.alpha_composite(marks)

    # glass sheen: a soft highlight across the upper left
    sheen = mask(w, h, lambda d: d.ellipse((c - p(36), c - p(40), c + p(18), c - p(8)), fill=255))
    sheen = ImageChops.multiply(sheen.filter(ImageFilter.GaussianBlur(p(5))), glass)
    lay = Image.new('RGBA', (w, h), (200, 230, 200, 0))
    lay.putalpha(sheen.point(lambda v: v * 22 // 255))
    img.alpha_composite(lay)
    # inner shadow under the bezel
    shadow = ImageChops.subtract(glass, glass.filter(ImageFilter.GaussianBlur(p(2.5))).point(lambda v: 255 if v > 250 else v))
    lay = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    lay.putalpha(ImageChops.multiply(shadow, glass).point(lambda v: min(255, v * 2)))
    img.alpha_composite(lay)

    # soft drop shadow under the whole tracker so it reads on bright walls
    sh = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    sh.paste(Image.new('RGBA', (w, h), (0, 0, 0, 150)), (0, 0), outer)
    sh = sh.filter(ImageFilter.GaussianBlur(p(1.2)))
    base = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    base.alpha_composite(sh, (0, int(p(1))))
    base.alpha_composite(img)
    img = base

    # copper bezel, lit from above
    metal = copper_texture(grain, w, h, 1.3, 40)
    light = Image.linear_gradient('L').resize((w, h)).point(lambda v: int(255 - v * 0.35))
    metal = ImageChops.multiply(metal, Image.merge('RGBA', (light, light, light, Image.new('L', (w, h), 255))))
    img.paste(metal, (0, 0), band)
    img = bevel(img, band, (255, 214, 160, 190), (0, 0, 0, 170), p(1.2))
    # engraved groove around the middle of the bezel
    groove = ImageChops.subtract(mask(w, h, disc((R_OUT + R_IN) / 2 + 0.5)),
                                 mask(w, h, disc((R_OUT + R_IN) / 2 - 0.5)))
    img.paste(Image.new('RGBA', (w, h), (22, 14, 10, 200)), (0, 0), groove)
    img = outline(img, outer, p(0.9))
    img = outline(img, mask(w, h, disc(R_IN + 0.6)), p(0.6))   # dark lip where glass meets metal
    # rivets on the bezel
    for deg in (45, 135, 225, 315):
        a = math.radians(deg)
        rr = p((R_OUT + R_IN) / 2)
        img = layer_draw(img, lambda d, a=a, rr=rr: stud(d, c + rr * math.sin(a), c - rr * math.cos(a), p(1.5)))

    # pointer at the top: a copper jewel pointing down into the glass (the way you face)
    top = c - p(R_OUT)
    jew = [(c, top + p(8.0)), (c - p(4.4), top + p(0.4)), (c + p(4.4), top + p(0.4))]
    img = layer_draw(img, lambda d: d.polygon(jew, fill=ramp(215) + (255,), outline=OUTLINE))
    img = layer_draw(img, lambda d: d.polygon([(c, top + p(6.8)), (c - p(3.2), top + p(1.2)), (c, top + p(1.2))],
                                              fill=ramp(250) + (110,)))
    # you: a small copper stud in the middle
    img = layer_draw(img, lambda d: stud(d, c, c, p(2.0)))
    return img


def make_blip(rgb):
    n = BLIP * U
    c = n / 2
    img = Image.new('RGBA', (n, n), rgb + (0,))
    a = Image.radial_gradient('L').resize((n, n))       # 0 middle .. 255 corners
    # bright core, soft halo
    def f(v):
        r = v / 181.0                                   # ~0 middle, 1 at the edge midpoints
        core = max(0.0, 1.0 - r / 0.32)
        halo = max(0.0, 1.0 - r) ** 2
        return int(255 * min(1.0, core + 0.75 * halo))
    img.putalpha(a.point(f))
    # white-hot centre
    hot = Image.new('RGBA', (n, n), (255, 255, 235, 0))
    hot.putalpha(a.point(lambda v: int(255 * max(0.0, 1.0 - v / 181.0 / 0.16))))
    img.alpha_composite(hot)
    return img


def make_letter(ch, col, font_path):
    """A compass letter, LETTER canvas px square at HR (x SS while drawing), with a dark rim so it
    reads on the copper."""
    n = LETTER * U
    img = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    fnt = ImageFont.truetype(font_path, int(6.4 * U))
    d = ImageDraw.Draw(img)
    stroke = max(1, int(0.55 * U))
    bb = d.textbbox((0, 0), ch, font=fnt, stroke_width=stroke)
    x = (n - (bb[2] - bb[0])) / 2 - bb[0]
    y = (n - (bb[3] - bb[1])) / 2 - bb[1]
    # soft shadow, then the letter with a dark copper rim
    sh = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    ImageDraw.Draw(sh).text((x, y + 0.4 * U), ch, font=fnt, fill=(0, 0, 0, 170), stroke_width=stroke,
                            stroke_fill=(0, 0, 0, 170))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(0.4 * U)))
    d.text((x, y), ch, font=fnt, fill=col + (255,), stroke_width=stroke, stroke_fill=OUTLINE)
    return img


def down(img, f):
    return img.resize((img.width // f, img.height // f), Image.LANCZOS)


def main():
    grain = Package(f'{TDS}/Content/T3/UTX/HUD_new.utx').texture('STMgoodnessA_D').crop((0, 90, 256, 256))
    os.makedirs(f'{ROOT}/build', exist_ok=True)
    os.makedirs(f'{ROOT}/src/intrface', exist_ok=True)
    face = make_face(grain)
    face_hr = down(face, SS)
    face_hr.save(f'{ROOT}/src/intrface/vs_face_hr.png')
    move = down(make_blip((235, 238, 230)), SS)     # hostile: white
    talk = down(make_blip((120, 255, 140)), SS)     # common folk: green
    move.save(f'{ROOT}/src/intrface/vs_blip_hostile_hr.png')
    talk.save(f'{ROOT}/src/intrface/vs_blip_folk_hr.png')
    font_path = f'{ROOT}/build/MarcellusSC-Regular.ttf'
    with zipfile.ZipFile(f'{GAME}/base.kpf') as z, open(font_path, 'wb') as f:
        f.write(z.read('fonts/MarcellusSC-Regular.ttf'))
    letters = {}
    for ch in 'NESW':
        letters[ch] = down(make_letter(ch, NORTH_COL if ch == 'N' else LETTER_COL, font_path), SS)
        letters[ch].save(f'{ROOT}/src/intrface/vs_{ch.lower()}_hr.png')
    for old in ('vs_blip_move_hr.png', 'vs_blip_talk_hr.png'):
        if os.path.exists(f'{ROOT}/src/intrface/{old}'):
            os.remove(f'{ROOT}/src/intrface/{old}')

    # preview: face with a few blips, at 1080p size (canvas x2.25) and HR size
    def with_blips(img, scale, heading=30.0):
        """heading: compass bearing you face, degrees clockwise from north."""
        out = img.copy()
        c = out.width / 2
        for k, ch in enumerate('NESW'):
            a = math.radians(90 * k - heading)            # clockwise from the top of the face
            ls = int(LETTER * scale)
            lb = letters[ch].resize((ls, ls), Image.LANCZOS)
            r = R_LETTER * scale
            out.alpha_composite(lb, (int(c + r * math.sin(a) - ls / 2), int(c - r * math.cos(a) - ls / 2)))
        for deg, dist, b, k in ((-20, 0.35, move, 1.0), (60, 0.8, move, 0.5), (200, 0.6, talk, 1.0)):
            a = math.radians(deg)
            r = dist * R_TRACK * scale
            bb = b.resize((int(BLIP * scale), int(BLIP * scale)), Image.LANCZOS)
            al = bb.getchannel('A').point(lambda v, k=k: int(v * k))
            bb.putalpha(al)
            out.alpha_composite(bb, (int(c + r * math.sin(a) - bb.width / 2), int(c - r * math.cos(a) - bb.height / 2)))
        return out
    with_blips(face_hr, HR).save(f'{ROOT}/build/preview_hr.png')
    s = 2.25
    small = face_hr.resize((int(D * s), int(D * s)), Image.LANCZOS)
    with_blips(small, s).save(f'{ROOT}/build/preview_1080.png')
    for hd in (0, 45, 100):
        with_blips(small, s, hd).save(f'{ROOT}/build/preview_1080_h{hd}.png')
    shot = os.environ.get('VS_SHOT')
    if shot and os.path.exists(shot):
        bg = Image.open(shot).convert('RGBA')
        sc = bg.height / 480.0
        for k, mult in ((0, 1.0), (1, 1.4)):
            dd = int(D * mult * sc)
            ov = with_blips(face_hr.resize((dd, dd), Image.LANCZOS), mult * sc)
            b2 = bg.copy()
            b2.alpha_composite(ov, (int(b2.width - (12 + D * mult) * sc), int(12 * sc)))
            b2.save(f'{ROOT}/build/preview_shot_{mult}.png')
    print('art written')


if __name__ == '__main__':
    main()
