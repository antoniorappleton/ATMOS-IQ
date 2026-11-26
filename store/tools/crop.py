"""Recorta uma captura da janela do simulador (tools/shot.ps1) ao relógio, limpa o ecrã
e grava uma captura para a loja Connect IQ (máx. 150 KB por imagem).

Deteta o relógio sozinho (funciona com qualquer escala do Windows): as linhas e colunas
com muitos píxeis escuros são o corpo do relógio; as que são escuras de ponta a ponta
são o fundo preto que o simulador às vezes deixa por baixo.

Uso: python store/tools/crop.py <captura.png> <saida.png>
"""
import os
import sys

import numpy as np
from PIL import Image

WIDTH = 680   # largura final, como nas capturas já aceites pela loja
PAD = 0.06    # margem branca à volta do relógio, em fração da largura


def run_around(profile, centre, limit):
    """Bloco contínuo de valores > limit que contém (ou fica mais perto de) centre."""
    on = np.nonzero(profile > limit)[0]
    centre = int(on[np.argmin(np.abs(on - centre))])
    a = b = centre
    while a > 0 and profile[a - 1] > limit:
        a -= 1
    while b < len(profile) - 1 and profile[b + 1] > limit:
        b += 1
    return a, b


def watch_box(rgb):
    # 1. Área de desenho do simulador: o fundo branco (fora dela há menus, barras e preto).
    #    Pelas margens laterais (o relógio nunca lá chega), porque linhas do ecrã que
    #    atravessam o relógio de lado a lado quase não deixam branco nas outras colunas.
    white = rgb.min(axis=2) >= 250
    margin = max(4, rgb.shape[1] // 25)
    side = np.concatenate([white[:, :margin * 2], white[:, -margin * 6:]], axis=1).mean(axis=1)
    ys = np.nonzero(side > 0.15)[0]
    cy0, cy1 = int(ys.min()), int(ys.max())
    xs = np.nonzero(white[cy0:cy1 + 1].mean(axis=0) > 0.3)[0]
    cx0, cx1 = int(xs.min()), int(xs.max())
    # 2. O relógio: bloco de linhas com píxeis escuros à volta do centro da área; o espaço
    #    branco antes da barra de estado separa-o dela.
    dark = rgb[cy0:cy1 + 1, cx0:cx1 + 1].max(axis=2) < 170
    y0, y1 = run_around(dark.sum(axis=1), (cy1 - cy0) // 2, 3)
    x0, x1 = run_around(dark[y0:y1 + 1].sum(axis=0), (cx1 - cx0) // 2, 3)
    return cx0 + x0, cy0 + y0, cx0 + x1, cy0 + y1


def clean_screen(img, box):
    """O ecrã é 1 bit; o simulador deixa um "fantasma" cinzento do ecrã anterior.
    Ecrã branco (app): cinzentos claros e sem cor dentro do relógio → branco.
    Ecrã preto (glance): o ecrã é preto puro (0–3) e a moldura à volta é cinzenta (≥13);
    em cada linha, entre o primeiro e o último píxel preto puro, os cinzentos → preto."""
    a = np.asarray(img).copy()
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    cy, cx = y0 + int(h * 0.5), x0 + int(w * 0.5)
    if a[cy - 20:cy + 20, cx - 20:cx + 20].max(axis=2).mean() < 30:
        def edge(row, start, step):
            # Do centro para fora, até ao anel cinzento-escuro (13–20) que rodeia o ecrã.
            x = start
            while 0 < x < len(row) - 2:
                m0, m1 = int(row[x].max()), int(row[x + step].max())
                if 10 <= m0 <= 22 and 10 <= m1 <= 22:
                    return x
                x += step
            return x
        column = a[:, cx]
        top, bottom = edge(column, cy, -1), edge(column, cy, 1)
        for y in range(top + 1, bottom):
            row = a[y]
            left, right = edge(row, cx, -1), edge(row, cx, 1)
            seg = row[left + 1:right]
            grey = (seg.max(axis=1).astype(int) - seg.min(axis=1)) < 12
            seg[grey & (seg.max(axis=1) < 200)] = 0
        return Image.fromarray(a)
    sub = a[y0:y1 + 1, x0:x1 + 1]
    grey = (sub.max(axis=2).astype(int) - sub.min(axis=2)) < 12
    sub[grey & (sub.min(axis=2) >= 205)] = 255
    a[y0:y1 + 1, x0:x1 + 1] = sub
    return Image.fromarray(a)


def main(src, out):
    img = Image.open(src).convert("RGB")
    box = watch_box(np.asarray(img))
    img = clean_screen(img, box)
    watch = img.crop((box[0], box[1], box[2] + 1, box[3] + 1))
    pad = int(watch.width * PAD)
    canvas = Image.new("RGB", (watch.width + 2 * pad, watch.height + 2 * pad), "white")
    canvas.paste(watch, (pad, pad))
    canvas = canvas.resize((WIDTH, round(canvas.height * WIDTH / canvas.width)), Image.LANCZOS)
    # Paleta reduzida até caber nos 150 KB da loja (128 cores chegam quase sempre).
    rgb = canvas
    for colours in (128, 112, 96, 80, 64):
        canvas = rgb.quantize(colours, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        canvas.save(out, optimize=True)
        if os.path.getsize(out) <= 150 * 1024:
            break
    kb = os.path.getsize(out) // 1024
    print(f"{out}: {canvas.size[0]}x{canvas.size[1]}, {kb} KB" + ("  (ACIMA DE 150 KB!)" if kb > 150 else ""))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
