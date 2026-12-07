"""Gera os ícones do ATMOS IQ como fontes de 1 bit (BMFont), para se desenharem com
drawText na cor do momento: branco no ecrã, preto dentro das cápsulas brancas.

  ib   ícones grandes: tempo (Visão Geral), aviso (Alertas) e janela circular (anel)
  is   ícones pequenos das linhas de valores e das cápsulas

Cada ícone é desenhado a 8× com formas vetoriais e reduzido com um limiar fixo.
Cada glifo fica centrado na linha: TEXT_JUSTIFY_CENTER | VCENTER centra o ícone.

Uso:  python tools/gen_icons.py     (a partir da pasta do projeto)
Requer: Pillow e numpy.
"""
import math

import numpy as np
from PIL import Image, ImageDraw

from gen_fonts import write

S = 8  # sobreamostragem


class Icon:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.img = Image.new("L", (w * S, h * S), 0)
        self.d = ImageDraw.Draw(self.img)

    @staticmethod
    def p(*xy):
        return [v * S for v in xy]

    def circle(self, cx, cy, r, fill=255):
        self.d.ellipse(self.p(cx - r, cy - r, cx + r, cy + r), fill=fill)

    def ring(self, cx, cy, r, width, fill=255):
        self.circle(cx, cy, r, fill)
        self.circle(cx, cy, r - width, 255 - fill)

    def line(self, pts, width, fill=255, round_caps=True):
        flat = [v * S for xy in pts for v in xy]
        self.d.line(flat, fill=fill, width=int(width * S), joint="curve")
        if round_caps:
            for x, y in (pts[0], pts[-1]):
                self.circle(x, y, width / 2, fill)

    def poly(self, pts, fill=255):
        self.d.polygon([(x * S, y * S) for x, y in pts], fill=fill)

    def rect(self, x0, y0, x1, y1, r=0, fill=255):
        self.d.rounded_rectangle(self.p(x0, y0, x1, y1), radius=r * S, fill=fill)

    def arc(self, cx, cy, r, a0, a1, width, fill=255):
        pts = [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a)))
               for a in np.linspace(a0, a1, 40)]
        self.line(pts, width, fill)

    def mask(self):
        small = self.img.resize((self.w, self.h), Image.BOX)
        return np.asarray(small) >= 128


# MARK: formas compostas

def cloud_shape(ic, x, y, w, fill=255, grow=0.0):
    """Nuvem com base plana: (x, y) canto inferior esquerdo, largura w."""
    g = grow
    h = w * 0.62
    ic.rect(x - g, y - h * 0.42 - g, x + w + g, y + g, r=h * 0.21 + g, fill=fill)
    ic.circle(x + w * 0.30, y - h * 0.45, w * 0.20 + g, fill)
    ic.circle(x + w * 0.58, y - h * 0.58, w * 0.27 + g, fill)
    ic.circle(x + w * 0.80, y - h * 0.38, w * 0.17 + g, fill)


def cloud(ic, x, y, w, gap=2.0):
    cloud_shape(ic, x, y, w, 0, gap)
    cloud_shape(ic, x, y, w, 255)


def sun(ic, cx, cy, r, rays=True, ray_w=2.4):
    ic.circle(cx, cy, r)
    if rays:
        for k in range(8):
            a = math.radians(k * 45)
            ic.line([(cx + (r + 3) * math.cos(a), cy + (r + 3) * math.sin(a)),
                     (cx + (r + 7) * math.cos(a), cy + (r + 7) * math.sin(a))], ray_w)


def moon(ic, cx, cy, r):
    ic.circle(cx, cy, r)
    ic.circle(cx + r * 0.55, cy - r * 0.35, r * 0.85, 0)


def drops(ic, x0, y0, n, dx, length, width=2.2):
    for k in range(n):
        x = x0 + k * dx
        ic.line([(x + 1.5, y0), (x - 1.5, y0 + length)], width)


def bolt(ic, x, y, s, fill=255):
    ic.poly([(x + 0.55 * s, y), (x + 0.05 * s, y + 0.55 * s), (x + 0.42 * s, y + 0.55 * s),
             (x + 0.15 * s, y + 1.05 * s), (x + 0.85 * s, y + 0.40 * s), (x + 0.48 * s, y + 0.40 * s),
             (x + 0.80 * s, y)], fill)


def snowflake(ic, cx, cy, r, w=1.6):
    for k in range(3):
        a = math.radians(k * 60 + 90)
        ic.line([(cx - r * math.cos(a), cy - r * math.sin(a)), (cx + r * math.cos(a), cy + r * math.sin(a))], w)


def wave_lines(ic, x0, x1, ys, amp, period, width):
    for y in ys:
        pts = [(x, y + amp * math.sin((x - x0) / period * 2 * math.pi)) for x in np.linspace(x0, x1, 40)]
        ic.line(pts, width)


def wind_lines(ic, x, y, w, s=1.0, width=2.0):
    """Três traços de vento com caracol na ponta (y = traço de cima)."""
    h = 4.2 * s
    ic.line([(x, y + h), (x + w * 0.72, y + h)], width)
    ic.arc(x + w * 0.72, y + h * 0.5, h * 0.5, 90, -180, width)
    ic.line([(x + w * 0.12, y + 2 * h), (x + w * 0.95, y + 2 * h)], width)
    ic.line([(x, y + 3 * h), (x + w * 0.62, y + 3 * h)], width)
    ic.arc(x + w * 0.62, y + 3.5 * h, h * 0.5, -90, 180, width)


def drop(ic, cx, top, h, fill=255):
    r = h * 0.36
    cy = top + h - r
    ic.circle(cx, cy, r, fill)
    ic.poly([(cx, top), (cx - r * 0.97, cy - r * 0.25), (cx + r * 0.97, cy - r * 0.25)], fill)


def check(ic, pts, width, fill=255):
    ic.line(pts, width, fill)


def exclamation(ic, cx, top, h, width, fill=255):
    ic.line([(cx, top + width / 2), (cx, top + h * 0.62)], width, fill)
    ic.circle(cx, top + h - width * 0.55, width * 0.58, fill)


# MARK: ícones grandes

def weather(kind):
    ic = Icon(56, 42)
    if kind == "clear_day":
        sun(ic, 28, 21, 10)
    elif kind == "clear_night":
        moon(ic, 28, 21, 15)
    elif kind in ("partly_day", "partly_night"):
        if kind == "partly_day":
            sun(ic, 21, 16, 8.5)
        else:
            moon(ic, 21, 16, 12)
        cloud(ic, 17, 39, 37)
    elif kind == "fog":
        cloud(ic, 9, 27, 38)
        for k, (a, b) in enumerate([(6, 50), (12, 44)]):
            ic.line([(a, 33 + k * 6), (b, 33 + k * 6)], 2.6)
    else:
        cloud(ic, 8, 30, 40)
        if kind == "drizzle":
            for k in range(4):
                ic.circle(15 + k * 8, 35 + (k % 2) * 3, 1.5)
        elif kind == "rain":
            drops(ic, 15, 33, 4, 8, 6)
        elif kind == "heavy_rain":
            drops(ic, 12, 32, 5, 7, 8, 2.6)
        elif kind == "snow":
            for k in range(3):
                snowflake(ic, 16 + k * 11, 36.5, 4)
        elif kind == "thunder":
            bolt(ic, 18, 15, 26, 0)  # recorte
            bolt(ic, 20.5, 18, 22)
    return ic


def warning_big():
    ic = Icon(48, 42)
    pts = [(24, 2), (46, 40), (2, 40)]
    ic.line(pts + [pts[0]], 4)
    ic.poly(pts)
    exclamation(ic, 24, 14, 21, 4.6, 0)
    return ic


def ok_big():
    ic = Icon(42, 42)
    ic.ring(21, 21, 20, 3)
    check(ic, [(11, 21.5), (18, 28.5), (31, 14.5)], 4.2)
    return ic


def in_ring(draw):
    """Ícone da janela circular: anel de 46 px (como nas imagens) e o símbolo dentro."""
    ic = Icon(46, 46)
    ic.ring(23, 23, 22.5, 2.6)
    draw(ic)
    return ic


SUB = {
    "check": lambda ic: check(ic, [(12, 23.5), (19.5, 31), (34, 15.5)], 4.2),
    "attention": lambda ic: exclamation(ic, 23, 9, 27, 5),
    "adverse": lambda ic: (ic.line([(14, 14), (32, 32)], 4.2), ic.line([(32, 14), (14, 32)], 4.2)),
    "rain": lambda ic: (cloud(ic, 9, 25, 28, 0), drops(ic, 15, 29, 3, 7, 6)),
    "wind": lambda ic: wind_lines(ic, 10, 9.5, 26, 1.55, 2.6),
    "thunder": lambda ic: (cloud(ic, 9, 24, 28, 0), bolt(ic, 18, 22, 15, 0), bolt(ic, 19.5, 24, 12)),
    "pressure": lambda ic: (ic.line([(10, 15), (19, 24), (24, 19), (33, 30)], 3),
                            ic.poly([(36, 34), (26, 33), (35, 24)])),
    "sea": lambda ic: (ic.line([(8, 29), (13, 24), (19, 15), (27, 11), (34, 13), (36, 18)], 3),
                       ic.arc(30, 19, 4.5, -60, 150, 3),
                       wave_lines(ic, 8, 38, [33], 1.6, 10, 2.6)),
    "calm": lambda ic: wave_lines(ic, 9, 37, [16, 23, 30], 2, 9.3, 2.6),
    "bars_up": lambda ic: [ic.rect(11 + k * 7, 33 - 5 - k * 5, 16 + k * 7, 33) for k in range(4)],
    "bars_down": lambda ic: [ic.rect(11 + k * 7, 33 - 20 + k * 5, 16 + k * 7, 33) for k in range(4)],
    "bars_flat": lambda ic: [ic.rect(11 + k * 7, 21, 16 + k * 7, 33) for k in range(4)],
}

# MARK: ícones pequenos


def small(w, h, draw):
    ic = Icon(w, h)
    draw(ic)
    return ic


SMALL = {
    "w": (17, 14, lambda ic: wind_lines(ic, 1, -0.2, 14, 0.8, 1.8)),
    "d": (10, 14, lambda ic: drop(ic, 5, 0.5, 13)),
    "D": (15, 14, lambda ic: (drop(ic, 4.5, 0.5, 10), drop(ic, 11, 3.5, 10))),
    "t": (9, 16, lambda ic: (ic.rect(2.6, 0.4, 6.4, 11, r=1.9), ic.circle(4.5, 12.2, 3.6))),
    "c": (15, 15, lambda ic: (ic.ring(7.5, 7.5, 7.3, 1.8), ic.line([(7.5, 3.5), (7.5, 7.5), (10.5, 9.5)], 1.7))),
    "k": (15, 15, lambda ic: (ic.circle(7.5, 7.5, 7.4), check(ic, [(4, 7.8), (6.6, 10.4), (11.2, 5.2)], 2.1, 0))),
    "x": (15, 15, lambda ic: (ic.circle(7.5, 7.5, 7.4), ic.line([(4.8, 4.8), (10.2, 10.2)], 2, 0),
                              ic.line([(10.2, 4.8), (4.8, 10.2)], 2, 0))),
    "!": (16, 14, lambda ic: (ic.line([(8, 1.2), (15, 13), (1, 13), (8, 1.2)], 1.6), ic.poly([(8, 1.2), (15, 13), (1, 13)]),
                              exclamation(ic, 8, 4.6, 7.4, 1.9, 0))),
    "m": (16, 15, lambda ic: (ic.poly([(0, 14.5), (6, 4), (9, 9), (11, 6.5), (16, 14.5)]),
                              ic.line([(6, 4), (6, 0.5)], 1.2, round_caps=False),
                              ic.poly([(6.4, 0.3), (10.5, 1.6), (6.4, 3)]))),
    "v": (17, 12, lambda ic: wave_lines(ic, 1.2, 15.8, [2.2, 6, 9.8], 1.3, 5.4, 1.7)),
    "u": (10, 13, lambda ic: (ic.line([(5, 2.5), (5, 12.3)], 2.2), ic.line([(1.3, 5.6), (5, 1.6), (8.7, 5.6)], 2.2))),
    "n": (10, 13, lambda ic: (ic.line([(5, 0.7), (5, 10.5)], 2.2), ic.line([(1.3, 7.4), (5, 11.4), (8.7, 7.4)], 2.2))),
    "e": (10, 13, lambda ic: (ic.line([(1.3, 4.8), (8.7, 4.8)], 2.2), ic.line([(1.3, 8.6), (8.7, 8.6)], 2.2))),
    "a": (16, 15, lambda ic: (ic.d.pieslice(Icon.p(0.5, 1, 15.5, 15), 180, 360, fill=255),
                              ic.line([(8, 7.5), (8, 12.5)], 1.6), ic.arc(10, 12.5, 2, 0, 180, 1.6),
                              ic.line([(8, 0.3), (8, 1.8)], 1.6))),
    "h": (15, 14, lambda ic: (ic.poly([(7.5, 0.5), (15, 7), (0, 7)]), ic.rect(2.5, 6, 12.5, 13.5),
                              ic.rect(6, 9, 9, 13.5, fill=0))),
}

# Caracter de cada ícone grande (ver Ui.mc).
BIG = [
    ("a", lambda: weather("clear_day")), ("b", lambda: weather("clear_night")),
    ("c", lambda: weather("partly_day")), ("d", lambda: weather("partly_night")),
    ("e", lambda: weather("cloud")), ("f", lambda: weather("fog")),
    ("g", lambda: weather("drizzle")), ("h", lambda: weather("rain")),
    ("i", lambda: weather("heavy_rain")), ("j", lambda: weather("snow")),
    ("k", lambda: weather("thunder")),
    ("W", warning_big), ("O", ok_big),
    ("C", lambda: in_ring(SUB["check"])), ("A", lambda: in_ring(SUB["attention"])),
    ("X", lambda: in_ring(SUB["adverse"])), ("R", lambda: in_ring(SUB["rain"])),
    ("V", lambda: in_ring(SUB["wind"])), ("T", lambda: in_ring(SUB["thunder"])),
    ("P", lambda: in_ring(SUB["pressure"])), ("S", lambda: in_ring(SUB["sea"])),
    ("M", lambda: in_ring(SUB["calm"])), ("U", lambda: in_ring(SUB["bars_up"])),
    ("D", lambda: in_ring(SUB["bars_down"])), ("F", lambda: in_ring(SUB["bars_flat"])),
]


def centred(items, line_height):
    glyphs = []
    for ch, ic in items:
        m = ic.mask()
        h, w = m.shape
        glyphs.append((ord(ch), m, 0, (line_height - h) // 2, w))
    return glyphs


def preview(path, items, scale=4):
    """Folha de pré-visualização (branco sobre preto) para rever os ícones."""
    masks = [ic.mask() for _, ic in items]
    w = sum(m.shape[1] + 4 for m in masks)
    h = max(m.shape[0] for m in masks)
    sheet = np.zeros((h, w), np.uint8)
    x = 0
    for m in masks:
        sheet[:m.shape[0], x:x + m.shape[1]] = m * 255
        x += m.shape[1] + 4
    Image.fromarray(sheet).resize((w * scale, h * scale), Image.NEAREST).save(path)


if __name__ == "__main__":
    import sys
    big = [(ch, make()) for ch, make in BIG]
    sm = [(ch, small(*spec)) for ch, spec in SMALL.items()]
    write("ib", 46, 46, centred(big, 46))
    write("is", 16, 16, centred(sm, 16))
    if len(sys.argv) > 1:
        preview(sys.argv[1] + "-big.png", big)
        preview(sys.argv[1] + "-small.png", sm, 8)
