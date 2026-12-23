"""Puts the demo in a phone, in front of the portfolio hero's background.

The background is the hero of hamza-ali-portfolio-xi.vercel.app, the orange
orb behind ribbed glass, captured live by tool/hero/render.mjs with the photo
and text removed, then blurred. A title and the handles go on top, set in the
site's Host Grotesk with its icons. This script writes the layers
tool/social.sh needs: background (with the phone body, title and handles),
screen mask, and the status bar over the screen. Needs Pillow, node and
Google Chrome.

    python tool/social.py out_dir
"""
import json
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
HERO = ROOT / 'tool' / 'hero'

TITLE = 'Darkroom'
SUBTITLE = 'A photo app you develop by hand, built in Flutter'
HANDLES = [('GitHub', 'hamzaali265'), ('LinkedIn', 'hamzadev265'), ('Upwork', 'hamzaalidev')]
BLUR = 26  # px, on the captured glass
SS = 3  # drawn this many times larger, then reduced, for clean edges

INK = (23, 26, 33)  # the site's --ink, #171A21

# Screen in points, and the phone around it.
SW, SH, SR = 402, 874, 55
BLACK, METAL = 4.5, 4.0

# Each network: the site viewport and scale that give the output size (so the
# orb is drawn the way the site draws it at that shape), where the title and
# handles sit (px from the top), and the phone's top and height.
# The Reel keeps everything out of the bottom, where Instagram puts the
# caption; the 4:5 posts put the handles there instead.
LAYOUTS = {
    'instagram': dict(view=(648, 1152, 5 / 3), title=(205, 124, 38), handles=(452, 64, 32),
                      phone=(560, 1110)),
    'x': dict(view=(864, 1080, 1.25), title=(46, 96, 30), handles=(1272, 50, 26),
              phone=(226, 1018)),
    'linkedin': dict(view=(864, 1080, 1.25), title=(46, 96, 30), handles=(1272, 50, 26),
                     phone=(226, 1018)),
}


def status_font(px):
    for path in ('/System/Library/Fonts/SFNS.ttf',
                 '/System/Library/Fonts/Helvetica.ttc'):
        try:
            return ImageFont.truetype(path, int(px), index=0)
        except OSError:
            pass
    return ImageFont.load_default()


def rrect(draw, box, r, **kw):
    draw.rounded_rectangle([round(v) for v in box], radius=round(r), **kw)


def hero(name, cfg, out):
    w, h, dsf = cfg['view']
    subprocess.run(['node', str(ROOT / 'tool' / 'hero' / 'render.mjs'), str(out), name,
                    str(w), str(h), str(dsf)], check=True, stdout=subprocess.DEVNULL)
    return Image.open(out / f'{name}_bg.png').convert('RGBA')


def overlay(name, cfg, size, out):
    """Title and handles, in the site's own type, rendered by Chrome."""
    W, H = size
    icons = json.loads((HERO / 'icons.json').read_text())
    ty, tpx, spx = cfg['title']
    hy, circle, hpx = cfg['handles']
    fonts = ''.join(
        f"@font-face{{font-family:'Host Grotesk';font-weight:300 800;src:url('{(HERO / 'fonts' / f).as_uri()}')}}"
        for f in ('HostGrotesk-latin.woff2', 'HostGrotesk-latin-ext.woff2'))
    handles = ''.join(
        f'<span class="h"><i><svg viewBox="0 0 24 24" fill="currentColor">{icons[net]}</svg></i>{at}</span>'
        for net, at in HANDLES)
    page = f"""<!doctype html><meta charset="utf-8"><style>{fonts}
      html,body{{margin:0;background:transparent;color:#171a21;font-family:'Host Grotesk';}}
      body{{width:{W}px;height:{H}px;position:relative}}
      h1{{position:absolute;top:{ty}px;left:0;right:0;margin:0;text-align:center;
          font-size:{tpx}px;font-weight:600;letter-spacing:-.06em;line-height:.92}}
      p{{position:absolute;top:{ty + tpx * 1.04}px;left:0;right:0;margin:0;text-align:center;
         font-size:{spx}px;font-weight:500;letter-spacing:-.01em;color:#4a505c}}
      .row{{position:absolute;top:{hy}px;left:0;right:0;display:flex;justify-content:center;
            gap:{circle * 0.62}px}}
      .h{{display:inline-flex;align-items:center;gap:{circle * 0.22}px;font-size:{hpx}px;font-weight:550;
          letter-spacing:-.02em}}
      i{{display:grid;place-items:center;width:{circle}px;height:{circle}px;border-radius:50%;
         background:#171a21;color:#fff}}
      svg{{width:{circle * 0.45}px;height:{circle * 0.45}px}}
    </style><h1>{TITLE}</h1><p>{SUBTITLE}</p><div class="row">{handles}</div>"""
    html = out / f'{name}_overlay.html'
    html.write_text(page)
    subprocess.run(['node', str(HERO / 'render.mjs'), str(out), name, str(W), str(H), '1', html.as_uri()],
                   check=True, stdout=subprocess.DEVNULL)
    return Image.open(out / f'{name}_overlay.png').convert('RGBA')


def phone(k):
    """The phone body, with the screen left transparent."""
    pad = (BLACK + METAL + 4) * k
    W, H = (SW * k + 2 * pad), (SH * k + 2 * pad)
    img = Image.new('RGBA', (int(W * SS), int(H * SS)))
    d = ImageDraw.Draw(img)
    s = lambda v: v * SS
    ox, oy = pad, pad

    def box(inflate):
        return [s(ox - inflate * k), s(oy - inflate * k),
                s(ox + (SW + inflate) * k), s(oy + (SH + inflate) * k)]

    # Buttons first, so the frame overlaps their roots.
    btn = (122, 125, 130)
    for y0, y1 in ((150, 182), (210, 268), (284, 342)):
        rrect(d, [s(ox - (BLACK + METAL + 3.2) * k), s(oy + y0 * k),
                  s(ox - (BLACK + METAL - 1) * k), s(oy + y1 * k)], s(1.6 * k), fill=btn)
    rrect(d, [s(ox + (SW + BLACK + METAL - 1) * k), s(oy + 236 * k),
              s(ox + (SW + BLACK + METAL + 3.2) * k), s(oy + 330 * k)], s(1.6 * k), fill=btn)

    # Metal band, shaded across and lit along its outer edge.
    band = Image.new('L', img.size)
    rrect(ImageDraw.Draw(band), box(BLACK + METAL), s((SR + BLACK + METAL) * k), fill=255)
    metal = Image.new('RGBA', img.size)
    md = ImageDraw.Draw(metal)
    for x in range(img.size[0]):
        t = min(1.0, abs(x / img.size[0] - 0.35) * 1.4)
        c = tuple(round(a + (b - a) * t) for a, b in zip((168, 172, 176), (92, 96, 101)))
        md.line([(x, 0), (x, img.size[1])], fill=c + (255,))
    metal.putalpha(band)
    img.alpha_composite(metal)
    rrect(d, box(BLACK + METAL - 0.4), s((SR + BLACK + METAL) * k),
          outline=(214, 218, 221, 255), width=max(1, round(s(0.7 * k))))
    rrect(d, box(BLACK + 0.6), s((SR + BLACK) * k), fill=(6, 6, 8, 255))
    # Clear the screen; the video goes underneath and shows through.
    rrect(d, box(0), s(SR * k), fill=(0, 0, 0, 0))
    return img.resize((round(W), round(H)), Image.LANCZOS), pad


def screen_mask(k):
    w, h = round(SW * k), round(SH * k)
    m = Image.new('L', (w * SS, h * SS))
    rrect(ImageDraw.Draw(m), [0, 0, w * SS, h * SS], SR * k * SS, fill=255)
    return m.resize((w, h), Image.LANCZOS)


def status_bar(k):
    """Island, clock, signal, wi-fi and battery, over the top of the screen."""
    w, h = round(SW * k), round(60 * k)
    img = Image.new('RGBA', (w * SS, h * SS))
    d = ImageDraw.Draw(img)
    s = lambda v: v * k * SS
    white = (255, 255, 255, 255)
    rrect(d, [s(SW / 2 - 62.5), s(11), s(SW / 2 + 62.5), s(48)], s(18.5), fill=(0, 0, 0, 255))
    d.text((s(64), s(30)), '9:41', font=status_font(s(17)), fill=white, anchor='mm')
    for i in range(4):  # signal
        x = 296 + i * 4.6
        rrect(d, [s(x), s(35.5 - 3.4 - i * 2.4), s(x + 3.1), s(35.5)], s(0.9), fill=white)
    cx, cy = 333, 36  # wi-fi
    for r, width in ((12.5, 2.6), (8.2, 2.6)):
        d.arc([s(cx - r), s(cy - r), s(cx + r), s(cy + r)], 225, 315, fill=white, width=round(s(width)))
    d.pieslice([s(cx - 4.2), s(cy - 4.2), s(cx + 4.2), s(cy + 4.2)], 225, 315, fill=white)
    rrect(d, [s(348), s(24.5), s(374), s(36.5)], s(3.6), outline=(255, 255, 255, 150), width=round(s(1.1)))
    rrect(d, [s(350), s(26.5), s(372), s(34.5)], s(2.2), fill=white)
    rrect(d, [s(375.3), s(28.3), s(376.8), s(32.7)], s(0.7), fill=(255, 255, 255, 150))
    return img.resize((w, h), Image.LANCZOS)


def build(name, cfg, out):
    bg = hero(name, cfg, out)
    W, H = bg.size
    # Soften the glass; a margin stops the blur pulling in dark edges.
    m = BLUR * 3
    big = Image.new('RGBA', (W + 2 * m, H + 2 * m))
    big.paste(bg.resize((W + 2 * m, H + 2 * m), Image.LANCZOS))
    big.paste(bg, (m, m))
    bg = big.filter(ImageFilter.GaussianBlur(BLUR)).crop((m, m, m + W, m + H))

    top, height = cfg['phone']
    k = height / (SH + 2 * (BLACK + METAL + 4))
    body, pad = phone(k)
    px0, py0 = round(W / 2 - body.width / 2), round(top)

    # Two shadows in the site's ink: a wide soft one and a close one.
    for grow, drop, blur, alpha in ((0, 46, 46, 70), (-6, 14, 12, 60)):
        sh = Image.new('RGBA', (W, H))
        rrect(ImageDraw.Draw(sh),
              [px0 + 12 - grow, py0 + drop, px0 + body.width - 12 + grow, py0 + body.height + drop * 0.4],
              (SR + 12) * k, fill=INK + (alpha,))
        bg.alpha_composite(sh.filter(ImageFilter.GaussianBlur(blur)))
    bg.alpha_composite(body, (px0, py0))
    bg.alpha_composite(overlay(name, cfg, (W, H), out))

    sx, sy = px0 + round(pad), py0 + round(pad)
    mask = screen_mask(k)
    bg.convert('RGB').save(out / f'{name}_bg.png')
    mask.save(out / f'{name}_mask.png')
    fg = Image.new('RGBA', (W, H))
    fg.alpha_composite(status_bar(k), (sx, sy))
    fg.save(out / f'{name}_fg.png')
    return dict(w=W, h=H, sx=sx, sy=sy, sw=mask.width, sh=mask.height)


if __name__ == '__main__':
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    geo = {n: build(n, c, out) for n, c in LAYOUTS.items()}
    (out / 'layout.json').write_text(json.dumps(geo, indent=1))
    print(json.dumps(geo))
