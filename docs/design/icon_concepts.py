
import sys, math
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
import numpy as np

REPO, OUT = sys.argv[1], sys.argv[2]
S = 2048  # supersampled canvas; saved at 1024

def vgrad(size, top, bottom):
    w, h = size
    t = np.linspace(0, 1, h)[:, None, None]
    a = np.array(top, dtype=float)[None, None, :]
    b = np.array(bottom, dtype=float)[None, None, :]
    arr = np.repeat(a + (b - a) * t, w, axis=1)
    return Image.fromarray(arr.astype('uint8'), 'RGBA')

def rrect_mask(size, box, r):
    m = Image.new('L', size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box, r, fill=255)
    return m

def bolden(art, px):
    """Thicken coloured line art: grow alpha, bleed colour under it."""
    a = np.asarray(art).astype(float) / 255
    alpha = a[..., 3]
    pre = a[..., :3] * alpha[..., None]
    blur = lambda x, r: np.asarray(Image.fromarray((x * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(r))).astype(float) / 255
    ba = blur(alpha, px)
    rgb = np.dstack([blur(pre[..., i], px) for i in range(3)]) / np.maximum(ba[..., None], 1e-3)
    grown = np.asarray(Image.fromarray((alpha * 255).astype('uint8')).filter(ImageFilter.MaxFilter(px * 2 + 1)).filter(ImageFilter.GaussianBlur(0.8))).astype(float) / 255
    out = np.dstack([np.clip(rgb, 0, 1), grown])
    return Image.fromarray((out * 255).astype('uint8'), 'RGBA')

def fit(art, width):
    h = round(art.height * width / art.width)
    return art.resize((width, h), Image.LANCZOS)

def aura(art, canvas, width, blur, gain):
    big = fit(art, width)
    layer = Image.new('RGBA', canvas, (0, 0, 0, 0))
    layer.alpha_composite(big, ((canvas[0] - big.width) // 2, (canvas[1] - big.height) // 2))
    # solid colour columns first, so the glow is rich rather than line-thin
    layer = bolden(layer, 14).filter(ImageFilter.GaussianBlur(blur))
    a = np.asarray(layer).astype(float)
    a[..., 3] = np.clip(a[..., 3] * gain, 0, 255)
    return Image.fromarray(a.astype('uint8'), 'RGBA')

def shadow(mask, color, blur, dy, alpha):
    sh = Image.new('RGBA', mask.size, color + (0,))
    m = ImageChops.offset(mask, 0, dy).filter(ImageFilter.GaussianBlur(blur))
    sh.putalpha(m.point(lambda v: int(v * alpha)))
    return sh

def glass_plate(canvas, box, r, fill_alpha, rim_top, rim_bottom, shadow_rgb, shadow_alpha):
    out = Image.new('RGBA', canvas, (0, 0, 0, 0))
    m = rrect_mask(canvas, box, r)
    out.alpha_composite(shadow(m, shadow_rgb, 60, 36, shadow_alpha))
    body = vgrad(canvas, (255, 255, 255, int(255 * fill_alpha * 1.25)), (255, 255, 255, int(255 * fill_alpha * 0.7)))
    body.putalpha(ImageChops.multiply(body.getchannel('A'), m))
    out.alpha_composite(body)
    # specular sheen across the top third
    sheen = Image.new('L', canvas, 0)
    x0, y0, x1, y1 = box
    ImageDraw.Draw(sheen).ellipse((x0 - 200, y0 - (y1 - y0) * 0.55, x1 + 200, y0 + (y1 - y0) * 0.34), fill=110)
    sheen = ImageChops.multiply(sheen.filter(ImageFilter.GaussianBlur(40)), m)
    white = Image.new('RGBA', canvas, (255, 255, 255, 0)); white.putalpha(sheen)
    out.alpha_composite(white)
    # rim light: bright at the top edge, faint at the bottom
    inner = rrect_mask(canvas, (x0 + 6, y0 + 6, x1 - 6, y1 - 6), r - 6)
    rim = ImageChops.subtract(m, inner)
    g = vgrad(canvas, (255, 255, 255, int(255 * rim_top)), (255, 255, 255, int(255 * rim_bottom)))
    g.putalpha(ImageChops.multiply(g.getchannel('A'), rim))
    out.alpha_composite(g)
    return out

def place(canvas_img, art, width, dy=0):
    a = fit(art, width)
    canvas_img.alpha_composite(a, ((canvas_img.width - a.width) // 2, (canvas_img.height - a.height) // 2 + dy))

light_art = Image.open(REPO + '/docs/design/old_logo/pillars.png').convert('RGBA')
dark_art = Image.open(REPO + '/docs/design/old_logo/pillars_dark.png').convert('RGBA')

# ---- A: the drawn pillars, bolder, on frosted paper glass -------------
def concept_a():
    im = vgrad((S, S), (253, 251, 247, 255), (236, 229, 218, 255))
    im.alpha_composite(aura(light_art, (S, S), 1250, 190, 0.55))
    im.alpha_composite(glass_plate((S, S), (150, 150, S - 150, S - 150), 380, 0.50, 0.95, 0.40, (26, 34, 56), 0.09))
    art = bolden(fit(light_art, 1380), 3)
    lift = Image.new('RGBA', (S, S), (0, 0, 0, 0)); place(lift, art, 1380)
    im.alpha_composite(shadow(lift.getchannel('A'), (26, 34, 56), 10, 10, 0.22))
    im.alpha_composite(lift)
    return im

# ---- B: the same drawing on deep navy glass ---------------------------
def concept_b():
    im = vgrad((S, S), (16, 44, 92, 255), (0, 20, 48, 255))
    im.alpha_composite(aura(dark_art, (S, S), 1250, 190, 0.45))
    im.alpha_composite(glass_plate((S, S), (150, 150, S - 150, S - 150), 380, 0.08, 0.60, 0.10, (0, 0, 0), 0.25))
    art = bolden(fit(dark_art, 1380), 3)
    lift = Image.new('RGBA', (S, S), (0, 0, 0, 0)); place(lift, art, 1380)
    im.alpha_composite(shadow(lift.getchannel('A'), (0, 0, 0), 12, 10, 0.35))
    im.alpha_composite(lift)
    return im

# ---- C: four pillars redrawn as solid glass columns -------------------
def column(w, h, rgb):
    pad = 80
    size = (w + pad * 2, h + pad * 2)
    m = Image.new('L', size, 0); d = ImageDraw.Draw(m)
    X = lambda f: pad + f * w
    Y = lambda f: pad + f * h
    R = lambda box, r: d.rounded_rectangle(box, r, fill=255)
    R((X(0.02), Y(0.0), X(0.98), Y(0.045)), 14)                    # abacus
    R((X(0.10), Y(0.04), X(0.90), Y(0.135)), 18)                   # scroll band
    vr = 0.135 * w
    for cx in (0.115, 0.885):                                      # volutes
        d.ellipse((X(cx) - vr, Y(0.095) - vr, X(cx) + vr, Y(0.095) + vr), fill=255)
    R((X(0.15), Y(0.150), X(0.85), Y(0.180)), 16)                  # neck ring
    R((X(0.19), Y(0.185), X(0.81), Y(0.850)), 22)                  # shaft
    R((X(0.13), Y(0.855), X(0.87), Y(0.895)), 20)                  # base rings
    R((X(0.06), Y(0.900), X(0.94), Y(0.945)), 24)
    R((X(0.00), Y(0.950), X(1.00), Y(1.000)), 12)                  # plinth
    lighter = tuple(int(c + (255 - c) * 0.34) for c in rgb)
    body = vgrad(size, lighter + (236,), tuple(rgb) + (236,))
    body.putalpha(ImageChops.multiply(body.getchannel('A'), m))
    out = Image.new('RGBA', size, (0, 0, 0, 0))
    out.alpha_composite(shadow(m, tuple(rgb), 26, 22, 0.42))
    out.alpha_composite(body)
    # flutes: three ribs of lighter glass down the shaft
    fl = Image.new('L', size, 0); fd = ImageDraw.Draw(fl)
    for cx in (0.335, 0.5, 0.665):
        fd.rounded_rectangle((X(cx - 0.052), Y(0.215), X(cx + 0.052), Y(0.82)), X(0.052) - pad, fill=74)
    # volute eyes
    for cx in (0.115, 0.885):
        r2 = vr * 0.42
        fd.ellipse((X(cx) - r2, Y(0.095) - r2, X(cx) + r2, Y(0.095) + r2), fill=110)
    white = Image.new('RGBA', size, (255, 255, 255, 0)); white.putalpha(ImageChops.multiply(fl, m)); out.alpha_composite(white)
    # a soft streak of light down the left of everything
    streak = Image.new('L', size, 0)
    ImageDraw.Draw(streak).rectangle((X(0.0), Y(0.0), X(0.30), Y(1.0)), fill=70)
    streak = ImageChops.multiply(streak.filter(ImageFilter.GaussianBlur(30)), m)
    white = Image.new('RGBA', size, (255, 255, 255, 0)); white.putalpha(streak); out.alpha_composite(white)
    # rim light
    inner = m.filter(ImageFilter.MinFilter(9))
    rim = ImageChops.subtract(m, inner)
    g = vgrad(size, (255, 255, 255, 200), (255, 255, 255, 60)); g.putalpha(ImageChops.multiply(g.getchannel('A'), rim))
    out.alpha_composite(g)
    return out, pad

def concept_c(dark=False):
    if dark:
        im = vgrad((S, S), (18, 46, 96, 255), (0, 20, 48, 255))
        colours = [(232, 62, 50), (72, 118, 226), (238, 241, 246), (250, 184, 30)]
    else:
        im = vgrad((S, S), (254, 252, 249, 255), (234, 227, 215, 255))
        colours = [(225, 45, 35), (55, 100, 205), (26, 34, 56), (250, 180, 20)]
    cw, ch, pitch = 420, 1290, 372
    total = cw + pitch * 3
    x0 = (S - total) // 2
    y0 = (S - ch) // 2
    # glow under the row
    glow = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    for i, rgb in enumerate(colours):
        ImageDraw.Draw(glow).ellipse((x0 + pitch * i - 60, y0 + 200, x0 + pitch * i + cw + 60, y0 + ch + 60), fill=rgb + (90 if not dark else 110,))
    im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(150)))
    for i, rgb in enumerate(colours):
        col, pad = column(cw, ch, rgb)
        im.alpha_composite(col, (x0 + pitch * i - pad, y0 - pad))
    # one sheet of gloss over the whole icon, like a glass face
    gl = Image.new('L', (S, S), 0)
    ImageDraw.Draw(gl).ellipse((-500, -1300, S + 500, 720), fill=30 if not dark else 22)
    white = Image.new('RGBA', (S, S), (255, 255, 255, 0)); white.putalpha(gl.filter(ImageFilter.GaussianBlur(30))); im.alpha_composite(white)
    return im

icons = {'A_drawn_on_frosted_glass': concept_a(), 'B_drawn_on_navy_glass': concept_b(),
         'C_glass_columns_light': concept_c(False), 'D_glass_columns_navy': concept_c(True)}
final = {}
for name, im in icons.items():
    out = im.resize((1024, 1024), Image.LANCZOS).convert('RGB')
    out.save(f'{OUT}/icon_{name}.png')
    final[name] = out

# contact sheet: each concept large, then at home-screen sizes
def rounded(im, size):
    im = im.resize((size, size), Image.LANCZOS).convert('RGBA')
    m = rrect_mask((size * 4, size * 4), (0, 0, size * 4 - 1, size * 4 - 1), int(size * 4 * 0.225)).resize((size, size), Image.LANCZOS)
    im.putalpha(m); return im
try:
    font = ImageFont.truetype(REPO + '/assets/fonts/Poppins-SemiBold.ttf', 30)
    small = ImageFont.truetype(REPO + '/assets/fonts/Poppins-Regular.ttf', 22)
except Exception:
    font = small = ImageFont.load_default()
cell = 460
sheet = Image.new('RGBA', (cell * 4 + 60, 800), (222, 224, 230, 255))
d = ImageDraw.Draw(sheet)
labels = ['A  Drawn pillars, frosted glass', 'B  Drawn pillars, navy glass', 'C  Glass columns, light', 'D  Glass columns, navy']
for i, (name, im) in enumerate(final.items()):
    x = 30 + i * cell
    sheet.alpha_composite(rounded(im, 400), (x + 30, 40))
    d.text((x + 30, 462), labels[i], font=small, fill=(26, 34, 56))
    sheet.alpha_composite(rounded(im, 120), (x + 30, 530))
    sheet.alpha_composite(rounded(im, 76), (x + 180, 552))
    sheet.alpha_composite(rounded(im, 48), (x + 286, 566))
    d.text((x + 30, 668), 'at home-screen sizes', font=small, fill=(94, 101, 118))
sheet.convert('RGB').save(OUT + '/icon_concepts.png')
print('ok')
