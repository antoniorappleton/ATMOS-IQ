import Toybox.Graphics;
import Toybox.Lang;

// Desenho monocromático (1 bit): linhas cheias e pontilhadas, barras vazias e cheias,
// cursor tracejado. Sem cor: a distinção faz-se por forma e padrão.
module Graph {

    // [mínimo, máximo] da janela, alargado a pelo menos minSpan; null se não houver dados.
    function range(a, ws as Number, count as Number, minSpan as Number, fromZero as Boolean) as Array or Null {
        if (!(a instanceof Array)) {
            return null;
        }
        var lo = null;
        var hi = null;
        for (var k = 0; k < count; k++) {
            var v = at(a, ws + k);
            if (v != null) {
                lo = lo == null || v < lo ? v : lo;
                hi = hi == null || v > hi ? v : hi;
            }
        }
        if (lo == null) {
            return null;
        }
        if (fromZero) {
            lo = 0;
        }
        if (hi - lo < minSpan) {
            if (fromZero) {
                hi = lo + minSpan;
            } else {
                var mid = (hi + lo) / 2;
                lo = mid - minSpan / 2;
                hi = lo + minSpan;
            }
        }
        return [lo, hi];
    }

    // Valor i da série, ou null fora dela (as séries de fontes diferentes podem não
    // começar à mesma hora que a janela).
    function at(a, i as Number) as Number or Null {
        return a instanceof Array && i >= 0 && i < a.size() ? a[i] as Number or Null : null;
    }

    function y(v as Number, r as Array, yTop as Number, h as Number) as Number {
        return yTop + h - (v - (r[0] as Number)) * h / ((r[1] as Number) - (r[0] as Number));
    }

    // Linha pela janela; interrompida onde falta valor (null).
    function line(dc as Graphics.Dc, a, ws as Number, count as Number, x0 as Number, dx as Number,
            yTop as Number, h as Number, r as Array, dotted as Boolean) as Void {
        var drawn = false;
        var px = 0;
        var py = 0;
        for (var k = 0; k < count; k++) {
            var v = at(a, ws + k);
            if (v == null) {
                drawn = false;
                continue;
            }
            var x = x0 + k * dx;
            var yy = y(v as Number, r, yTop, h);
            if (drawn) {
                if (dotted) {
                    dots(dc, px, py, x, yy);
                } else {
                    dc.drawLine(px, py, x, yy);
                }
            } else {
                dc.drawPoint(x, yy);
            }
            drawn = true;
            px = x;
            py = yy;
        }
    }

    // Segmento pontilhado (um ponto a cada 2 px na horizontal).
    function dots(dc as Graphics.Dc, xa as Number, ya as Number, xb as Number, yb as Number) as Void {
        var n = (xb - xa) / 2;
        n = n < 1 ? 1 : n;
        for (var i = 0; i <= n; i++) {
            dc.drawPoint(xa + (xb - xa) * i / n, ya + (yb - ya) * i / n);
        }
    }

    // Histograma de chuva. A hora i cobre (t_i − 1 h, t_i]: a barra fica entre
    // o ponto anterior e o ponto i. Altura por classe; fraca = barra vazia,
    // moderada ou mais = barra cheia; sem chuva = traço na base; sem dados = nada.
    function rainBars(dc as Graphics.Dc, a, ws as Number, count as Number, x0 as Number, dx as Number,
            yTop as Number, h as Number) as Void {
        if (!(a instanceof Array)) {
            return;
        }
        var base = yTop + h;
        for (var k = 0; k < count; k++) {
            var c = Wx.rainClass(at(a, ws + k));
            var xr = x0 + k * dx - 1;
            var xl = xr - dx + 3;
            if (k == 0) {
                continue; // a primeira hora não tem período anterior na janela
            }
            if (c == 0) {
                dc.drawLine(xl + 1, base, xr - 1, base);
            } else if (c > 0) {
                var bh = h * c / 4;
                if (c == 1) {
                    dc.drawRectangle(xl, base - bh + 1, xr - xl, bh);
                } else {
                    dc.fillRectangle(xl, base - bh + 1, xr - xl, bh);
                }
            }
        }
    }

    // Cursor temporal: traço vertical tracejado.
    function cursor(dc as Graphics.Dc, x as Number, yTop as Number, yBottom as Number) as Void {
        for (var yy = yTop; yy < yBottom; yy += 4) {
            dc.fillRectangle(x, yy, 1, 2);
        }
    }

    // Texto a preto sobre caixa branca (estado que exige atenção). O ecrã é branco sobre preto.
    function inverted(dc as Graphics.Dc, x as Number, yy as Number, font as Graphics.FontType, text as String) as Void {
        var w = dc.getTextWidthInPixels(text, font) + 6;
        var h = dc.getFontHeight(font);
        dc.fillRectangle(x - w / 2, yy - h / 2, w, h);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, yy, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
    }
}
