"""Ícone da loja Connect IQ: store/store-icon-1024.png e store/store-icon-500.png.

O anel da janela circular do Instinct 3 (com os dois arcos laranja do aro) e, dentro, os
três temas da app: tempo (sol e nuvem), montanha (alertas) e mar (onda). Desenhado a 4x.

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


def cloud(d, x, y, w, fill):
    """Nuvem de base plana; (x, y) canto inferior esquerdo, largura w (unidades de 1024)."""
    h = w * 0.62
    d.rounded_rectangle([v(x), v(y - h * 0.42), v(x + w), v(y)], radius=v(h * 0.21), fill=fill)
    for cx, cy, r in ((0.30, 0.45, 0.20), (0.58, 0.58, 0.27), (0.80, 0.38, 0.17)):
        d.ellipse([v(x + w * cx - w * r), v(y - h * cy - w * r), v(x + w * cx + w * r), v(y - h * cy + w * r)],
                  fill=fill)


def draw_icon():
    img = background()
    d = ImageDraw.Draw(img)
    cx, cy, r = 512, 512, 400
    # Mostrador preto e anel branco (como nas janelas dos ecrãs).
    d.ellipse([v(cx - r), v(cy - r), v(cx + r), v(cy + r)], fill=(0, 0, 0, 255))
    d.ellipse([v(cx - r + 34), v(cy - r + 34), v(cx + r - 34), v(cy + r - 34)], outline=WHITE, width=v(26))
    # Aro laranja em dois arcos, com cortes em cima e em baixo.
    box = [v(cx - r), v(cy - r), v(cx + r), v(cy + r)]
    d.arc(box, -84, 84, fill=ORANGE, width=v(22))
    d.arc(box, 96, 264, fill=ORANGE, width=v(22))

    # Sol (raios) atrás de uma nuvem, com um contorno preto a separá-los.
    sx, sy, sr = 420, 360, 70
    d.ellipse([v(sx - sr), v(sy - sr), v(sx + sr), v(sy + sr)], fill=WHITE)
    for k in range(8):
        a = math.radians(k * 45)
        d.line([v(sx + (sr + 30) * math.cos(a)), v(sy + (sr + 30) * math.sin(a)),
                v(sx + (sr + 70) * math.cos(a)), v(sy + (sr + 70) * math.sin(a))], fill=WHITE, width=v(26))
    cloud(d, 420, 520, 300, (0, 0, 0, 255))
    d2 = ImageDraw.Draw(img)
    d2.rounded_rectangle([v(400), v(400), v(740), v(540)], radius=v(60), fill=(0, 0, 0, 255))
    cloud(d, 440, 500, 270, WHITE)

    # Montanhas (picos brancos), com recorte preto entre elas.
    d.polygon([(v(230), v(700)), (v(380), v(520)), (v(450), v(600)), (v(530), v(500)), (v(700), v(700))],
              fill=WHITE)

    # Ondas do mar em baixo.
    for k, y in enumerate((735, 790)):
        pts = [(v(x), v(y + 20 * math.sin((x - 250) / 90 * math.pi))) for x in range(250, 776, 6)]
        d.line(pts, fill=WHITE if k == 0 else DIM, width=v(30), joint="curve")
    # Nada sai do mostrador: o que passa do anel volta a preto, e o anel é redesenhado.
    outside = Image.new("L", (S, S), 255)
    ImageDraw.Draw(outside).ellipse([v(cx - r + 60), v(cy - r + 60), v(cx + r - 60), v(cy + r - 60)], fill=0)
    ring = Image.new("L", (S, S), 0)
    ImageDraw.Draw(ring).ellipse([v(cx - r + 2), v(cy - r + 2), v(cx + r - 2), v(cy + r - 2)], fill=255)
    black = Image.new("RGBA", (S, S), (0, 0, 0, 255))
    img.paste(black, (0, 0), Image.composite(ring, Image.new("L", (S, S), 0), outside))
    d = ImageDraw.Draw(img)
    d.ellipse([v(cx - r + 34), v(cy - r + 34), v(cx + r - 34), v(cy + r - 34)], outline=WHITE, width=v(26))
    d.arc(box, -84, 84, fill=ORANGE, width=v(22))
    d.arc(box, 96, 264, fill=ORANGE, width=v(22))
    return img


if __name__ == "__main__":
    icon = draw_icon()
    for size in (1024, 500):
        out = icon.resize((size, size), Image.LANCZOS)
        path = os.path.join(OUT, f"store-icon-{size}.png")
        out.save(path, optimize=True)
        print(path, out.size, os.path.getsize(path) // 1024, "KB")
