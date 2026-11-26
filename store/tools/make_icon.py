"""Ícone da loja Connect IQ: store/store-icon-1024.png e store/store-icon-500.png.

Mostrador de instrumento com a Weather Timeline: escala graduada, curva, barras de chuva
e cursor tracejado laranja (a cor dos acentos do Instinct 3). Desenhado a 4x e reduzido.

Uso: python store/tools/make_icon.py   (a partir da pasta do projeto)
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "store")
S = 4096                     # desenho a 4x de 1024
ORANGE = (255, 92, 26)
WHITE = (240, 244, 246)
DIM = (120, 138, 150)


def v(x):
    return int(x * S / 1024)


def background():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    grad = Image.new("RGBA", (S, S))
    top, bottom = (24, 38, 50), (6, 10, 14)
    for y in range(0, S, 4):
        t = y / S
        c = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        ImageDraw.Draw(grad).rectangle([0, y, S, y + 3], fill=c)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=v(200), fill=255)
    img.paste(grad, (0, 0), mask)
    return img


def draw_icon():
    img = background()
    d = ImageDraw.Draw(img)
    cx, cy, r = v(512), v(512), v(388)

    # Anel e escala graduada (60 marcas, maiores de 5 em 5).
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=WHITE, width=v(22))
    for k in range(60):
        a = math.radians(k * 6)
        long = k % 5 == 0
        r0 = r - v(44 if long else 30)
        r1 = r - v(16)
        d.line([cx + r0 * math.sin(a), cy - r0 * math.cos(a), cx + r1 * math.sin(a), cy - r1 * math.cos(a)],
               fill=WHITE if long else DIM, width=v(14 if long else 7))

    # Barras de chuva (vazia = fraca, cheias = moderada), base comum.
    base = v(700)
    bars = [(300, 40, False), (360, 70, False), (420, 120, True), (480, 160, True), (540, 90, True),
            (600, 40, False)]
    for x, h, full in bars:
        box = [v(x), base - v(h), v(x + 44), base]
        if full:
            d.rectangle(box, fill=WHITE)
        else:
            d.rectangle(box, outline=WHITE, width=v(10))

    # Curva da Timeline (pressão/temperatura) com ponto no cursor.
    pts = [(250, 520), (330, 470), (410, 488), (490, 410), (570, 440), (650, 360), (740, 380)]
    d.line([(v(x), v(y)) for x, y in pts], fill=WHITE, width=v(30), joint="curve")
    for x, y in pts[1:-1]:
        d.ellipse([v(x) - v(15), v(y) - v(15), v(x) + v(15), v(y) + v(15)], fill=WHITE)

    # Cursor temporal tracejado laranja, com marcador e triângulo no eixo.
    xc = v(650)
    for y in range(v(250), v(760), v(56)):
        d.rectangle([xc - v(9), y, xc + v(9), y + v(32)], fill=ORANGE)
    d.ellipse([xc - v(34), v(360) - v(34), xc + v(34), v(360) + v(34)], fill=ORANGE)
    d.polygon([(xc, v(772)), (xc - v(38), v(830)), (xc + v(38), v(830))], fill=ORANGE)
    # Eixo.
    d.line([v(250), v(745), v(774), v(745)], fill=DIM, width=v(8))
    return img


if __name__ == "__main__":
    icon = draw_icon()
    for size in (1024, 500):
        out = icon.resize((size, size), Image.LANCZOS)
        path = os.path.join(OUT, f"store-icon-{size}.png")
        out.save(path, optimize=True)
        print(path, out.size, os.path.getsize(path) // 1024, "KB")
