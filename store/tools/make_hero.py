"""Imagem de destaque da loja Connect IQ: store/hero-1440x720.png (texto em português,
como a app; o lema fica em inglês, como no logótipo).

Usa as capturas reais de store/screenshots (correr antes store/tools/capture.sh):
três relógios (Alertas, Visão Geral, Mar & Tempo) sobre um fundo de instrumento.

Uso: python store/tools/make_hero.py   (a partir da pasta do projeto)
"""
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STORE = os.path.join(ROOT, "store")
W, H = 1440, 720
ORANGE = (255, 92, 26)
WHITE = (242, 245, 247)
GREY = (150, 166, 178)


def font(size, bold):
    """Bahnschrift (Windows, estilo DIN técnico); DejaVu do projeto se não existir."""
    try:
        f = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", size)
        f.set_variation_by_name("Bold" if bold else "SemiLight")
        return f
    except (OSError, ValueError):
        return ImageFont.truetype(os.path.join(ROOT, "tools", "DejaVuSansCondensed-Bold.ttf"), size)


def background():
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    top, bottom = (18, 31, 42), (5, 8, 11)
    for y in range(H):
        t = y / H
        d.line([0, y, W, y], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    # Grelha discreta de instrumento.
    grid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    g = ImageDraw.Draw(grid)
    for x in range(0, W, 48):
        g.line([x, 0, x, H], fill=(255, 255, 255, 10))
    for y in range(0, H, 48):
        g.line([0, y, W, y], fill=(255, 255, 255, 10))
    # Curva de "timeline" ao fundo, a laranja muito suave, e cursor tracejado.
    pts = [(0, 600), (160, 560), (320, 585), (480, 520), (640, 545), (800, 470), (960, 500),
           (1120, 430), (1280, 455), (1440, 400)]
    g.line(pts, fill=ORANGE + (60,), width=4, joint="curve")
    for y in range(40, H - 40, 22):
        g.line([1040, y, 1040, y + 10], fill=ORANGE + (45,), width=2)
    img.paste(grid, (0, 0), grid)
    return img


def watch(name, height):
    """Captura sem o fundo branco (preenchimento a partir das margens), à altura pedida."""
    im = Image.open(os.path.join(STORE, "screenshots", name)).convert("RGB")
    key = (255, 0, 255)
    for xy in [(0, 0), (im.width - 1, 0), (0, im.height - 1), (im.width - 1, im.height - 1),
               (im.width // 2, 0), (im.width // 2, im.height - 1), (0, im.height // 2),
               (im.width - 1, im.height // 2)]:
        ImageDraw.floodfill(im, xy, key, thresh=70)
    rgba = im.convert("RGBA")
    px = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            if px[x, y][:3] == key:
                px[x, y] = (0, 0, 0, 0)
    # Tira 1 px à volta: a orla clara que o fundo branco deixa no contorno.
    rgba.putalpha(rgba.split()[3].filter(ImageFilter.MinFilter(3)))
    rgba = rgba.crop(rgba.getbbox())
    return rgba.resize((round(rgba.width * height / rgba.height), height), Image.LANCZOS)


def place(img, w, x, y):
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    alpha = w.split()[3].point(lambda a: 150 if a else 0)
    shadow.paste((0, 0, 0, 255), (0, 0), alpha)
    shadow = shadow.filter(ImageFilter.GaussianBlur(18))
    img.paste(shadow, (x + 14, y + 22), shadow)
    img.paste(w, (x, y), w)


def text(img):
    d = ImageDraw.Draw(img)
    x = 84
    d.text((x, 128), "CONNECT IQ  ·  INSTINCT 3 SOLAR", font=font(22, True), fill=ORANGE)
    d.text((x - 4, 158), "ATMOS IQ", font=font(112, True), fill=WHITE)
    d.text((x, 290), "Observe. Understand. Anticipate.", font=font(32, False), fill=GREY)
    features = ["Visão Geral e decisão rápida",
                "Alertas com recomendação",
                "Linha do Tempo e janela ideal",
                "Mar: maré, ondas e água"]
    for k, line in enumerate(features):
        y = 372 + k * 52
        d.rectangle([x, y + 14, x + 22, y + 19], fill=ORANGE)
        d.text((x + 40, y), line, font=font(29, False), fill=WHITE)
    d.text((x, 612), "Previsões Open-Meteo  ·  sem app no telemóvel", font=font(20, False), fill=GREY)


if __name__ == "__main__":
    hero = background().convert("RGBA")
    left = watch("02-alertas.png", 350)
    right = watch("04-mar.png", 350)
    centre = watch("01-visao-geral.png", 440)
    place(hero, left, 600, 205)
    place(hero, right, W - right.width - 4, 205)
    place(hero, centre, 600 + left.width - 34, 140)
    text(hero)
    path = os.path.join(STORE, "hero-1440x720.png")
    hero.convert("RGB").save(path, optimize=True)
    print(path, hero.size, os.path.getsize(path) // 1024, "KB")
