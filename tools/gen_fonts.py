"""Gera as fontes de píxeis do ATMOS IQ (ecrã MIP de 1 bit, sem cinzentos).

  f9    rótulos das faixas, eixo temporal, linhas secundárias
  f13   texto corrido

Cada glifo é desenhado com a DejaVu Sans Condensed Bold (licença livre, ver
tools/DejaVu-LICENSE.txt) e convertido a 1 bit com um limiar fixo. A saída está no
formato BMFont de texto (.fnt + .png), que o compilador do Connect IQ aceita.

Uso:  python tools/gen_fonts.py     (a partir da pasta do projeto)
Requer: Pillow e numpy.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
FONT_TTF = os.path.join(TOOLS, "DejaVuSansCondensed-Bold.ttf")
OUT = os.path.join(ROOT, "resources", "fonts")
THRESHOLD = 110

# Português de Portugal em maiúsculas e minúsculas, unidades e sinais usados no ecrã.
CHARS = ("0123456789"
         "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
         "abcdefghijklmnopqrstuvwxyz"
         " .,:;%-+/!?~()<>'ªº"
         "ÁÀÂÃÉÊÍÓÔÕÚÇáàâãéêíóôõúç")


def ring(size):
    """Símbolo de grau desenhado à mão: a 9 e 13 px o da fonte fica um borrão."""
    if size == 4:
        rows = [".##.", "#..#", "#..#", ".##."]
    else:
        rows = [".###.", "#...#", "#...#", "#...#", ".###."]
    return np.array([[c == "#" for c in r] for r in rows], bool)


def glyph(font, ch):
    """(código, máscara, xoffset, yoffset, avanço) de um carácter."""
    adv = int(round(font.getlength(ch)))
    asc, desc = font.getmetrics()
    img = Image.new("L", (adv + 8, asc + desc + 8), 0)
    ImageDraw.Draw(img).text((4, 4), ch, font=font, fill=255)
    mask = np.asarray(img) >= THRESHOLD
    ys, xs = np.nonzero(mask)
    if len(ys) == 0:
        return ord(ch), np.zeros((1, 1), bool), 0, 0, adv
    return (ord(ch), mask[ys.min():ys.max() + 1, xs.min():xs.max() + 1],
            int(xs.min()) - 4, int(ys.min()) - 4, adv)


def build(name, size, degree):
    font = ImageFont.truetype(FONT_TTF, size)
    asc, desc = font.getmetrics()
    glyphs = [glyph(font, ch) for ch in CHARS]
    mask, xo, yo, adv = degree
    glyphs.append((ord("°"), mask, xo, yo, adv))
    write(name, asc + desc, asc, glyphs)


def write(name, line_height, base, glyphs):
    sheet_w = 256
    x = y = row_h = 0
    pos = []
    for _, m, _, _, _ in glyphs:
        h, w = m.shape
        if x + w + 1 > sheet_w:
            x, y, row_h = 0, y + row_h + 1, 0
        pos.append((x, y))
        x += w + 1
        row_h = max(row_h, h)
    sheet_h = 1 << (y + row_h - 1).bit_length()
    sheet = np.zeros((sheet_h, sheet_w, 4), np.uint8)
    sheet[..., :3] = 255
    lines = []
    for (code, m, xo, yo, adv), (px, py) in zip(glyphs, pos):
        h, w = m.shape
        sheet[py:py + h, px:px + w, 3] = m * 255
        lines.append(f"char id={code} x={px} y={py} width={w} height={h} "
                     f"xoffset={xo} yoffset={yo} xadvance={adv} page=0 chnl=15")
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(sheet, "RGBA").save(os.path.join(OUT, name + ".png"))
    with open(os.path.join(OUT, name + ".fnt"), "w", encoding="utf-8") as f:
        f.write(f'info face="{name}" size={line_height} bold=1 italic=0 charset="" unicode=1 '
                'stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1\n')
        f.write(f"common lineHeight={line_height} base={base} scaleW={sheet_w} scaleH={sheet_h} "
                "pages=1 packed=0\n")
        f.write(f'page id=0 file="{name}.png"\nchars count={len(lines)}\n' + "\n".join(lines) + "\n")
    print(f"{name}: {len(glyphs)} glifos, folha {sheet_w}x{sheet_h}")


if __name__ == "__main__":
    build("f9", 9, (ring(4), 0, 2, 5))
    r5 = ring(5)
    build("f13", 13, (r5[1:, 1:] | r5[:-1, :-1], 1, 3, 6))
