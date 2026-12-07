import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;
import Toybox.WatchUi;

// Instinct 3 Solar 45 mm: 176×176, 1 bit, branco sobre preto (como o sistema), janela
// circular no canto superior direito (x 113–174, y 1–63; o aro tapa o ecrã até y ≈ 76).
//
// Páginas principais (UP/DOWN, em ciclo):
//   0 Visão Geral    estado atual e decisão rápida
//   1 Alertas        risco calculado nas próximas 6 h e recomendação
//   2 Linha do Tempo evolução nas próximas 6 h e janela ideal
//   3 Mar & Tempo    onda, período, maré, água e estado do mar
//   4 API Monitor    estado das fontes
// Páginas de detalhe (GPS nas páginas 0–3; BACK volta à página de onde se veio):
//   5 Weather Timeline, 6 Marine Timeline: 12 h com cursor (UP/DOWN mudam a hora),
//     GPS abre/fecha os valores exatos, MENU (UP premido) troca terra ↔ mar sem perder a hora.
// Mudar de página nunca faz pedidos: só abrir a app (se o segundo plano falhou) ou GPS no Monitor.
class AtmosView extends WatchUi.View {

    const PAGES = 5;
    const PAGE_OVERVIEW = 0;
    const PAGE_ALERTS = 1;
    const PAGE_TREND = 2;
    const PAGE_SEA = 3;
    const PAGE_MONITOR = 4;
    const PAGE_TIMELINE = 5;
    const PAGE_MARINE = 6;

    // Timelines: 13 pontos horários (12 h) entre GX0 e GX0 + 12 × DX.
    const POINTS = 13;
    const GX0 = 48;
    const DX = 10;
    const ROW_TOP = 66;
    const ROW_H = 20;

    // Tipos de faixa.
    const LINE = 0;        // linha, escala pelo mínimo e máximo da janela
    const BARS = 1;        // histograma de chuva por classe
    const LINE_ZERO = 2;   // linha com escala a partir de 0 (+ série pontilhada opcional)

    const MANUAL_MIN_S = 60;    // intervalo mínimo entre atualizações manuais
    const AUTO_MIN_S = 300;     // ao abrir: não insiste numa tentativa recente

    // Linha do Tempo: 7 pontos (agora … +6 h), centrados no ecrã.
    const TX0 = 31;
    const TDX = 19;

    var page as Number = PAGE_OVERVIEW;
    var detail as Boolean = false;
    var cursorT as Number = 0;   // hora selecionada (epoch, hora certa), comum às Timelines

    private var _parent as Number = PAGE_OVERVIEW;
    private var _f as Dictionary or Null = null;   // atmosférico
    private var _m as Dictionary or Null = null;   // marítimo
    private var _now as Number = 0;
    private var _loc as Array or Null = null;
    private var _fetch as Fetch or Null = null;
    private var _locating as Boolean = false;

    // Fontes pixelizadas: f9/f13 (DejaVu) nas páginas de detalhe; r13…r38 (Roboto Condensed)
    // e ícones ib/is nas páginas principais.
    private var _small as Graphics.FontType;
    private var _text as Graphics.FontType;
    private var _r13 as Graphics.FontType;
    private var _r16 as Graphics.FontType;
    private var _r20 as Graphics.FontType;
    private var _r38 as Graphics.FontType;
    private var _ib as Graphics.FontType;
    private var _is as Graphics.FontType;

    private const C = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
    private const L = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;

    function initialize() {
        View.initialize();
        _small = WatchUi.loadResource(Rez.Fonts.F9) as Graphics.FontType;
        _text = WatchUi.loadResource(Rez.Fonts.F13) as Graphics.FontType;
        _r13 = WatchUi.loadResource(Rez.Fonts.R13) as Graphics.FontType;
        _r16 = WatchUi.loadResource(Rez.Fonts.R16) as Graphics.FontType;
        _r20 = WatchUi.loadResource(Rez.Fonts.R20) as Graphics.FontType;
        _r38 = WatchUi.loadResource(Rez.Fonts.R38) as Graphics.FontType;
        _ib = WatchUi.loadResource(Rez.Fonts.IB) as Graphics.FontType;
        _is = WatchUi.loadResource(Rez.Fonts.IS) as Graphics.FontType;
    }

    function onShow() as Void {
        reload();
        cursorT = nowHour();
        clampCursor();
        autoUpdate();
    }

    function onHide() as Void {
        if (_locating) {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, null);
            _locating = false;
        }
    }

    function reload() as Void {
        _now = Time.now().value();
        _f = Store.forecast(Store.ATM);
        _m = Store.forecast(Store.MAR);
        _loc = Locator.resolve();
        clampCursor();
    }

    private function nowHour() as Number {
        return (_now + 1800) / 3600 * 3600;
    }

    // Previsão que manda na janela da página (marítima na Marine, atmosférica nas outras).
    private function primary() as Dictionary or Null {
        return page == PAGE_MARINE ? _m : _f;
    }

    private function clampCursor() as Void {
        var p = primary();
        if (p == null) {
            return;
        }
        var t0 = p["t"] as Number;
        var last = Wx.last(p);
        if (cursorT < t0) {
            cursorT = t0;
        } else if (cursorT > last) {
            cursorT = last;
        }
    }

    // MARK: Atualização

    // Ao abrir: só pede as fontes que o segundo plano não atualizou, e não insiste
    // numa fonte tentada há menos de 5 min.
    private function autoUpdate() as Void {
        if (Store.position(Store.ATM) == null) {
            update(false);
            return;
        }
        var queue = Store.due(_now, Settings.intervalSeconds());
        var fresh = [];
        for (var k = 0; k < queue.size(); k++) {
            var st = Store.status((queue[k] as Array)[0] as Number);
            if (!(st[0] instanceof Number) || _now - (st[0] as Number) >= AUTO_MIN_S) {
                fresh.add(queue[k]);
            }
        }
        start(fresh);
    }

    // force: todas as fontes ativas (GPS no Monitor); senão só as que precisam.
    function update(force as Boolean) as Void {
        if (_fetch != null || _locating) {
            return;
        }
        if (Store.position(Store.ATM) == null) {
            // Sem posição nenhuma: uma única leitura do GPS (desliga-se sozinha).
            _locating = true;
            Position.enableLocationEvents(Position.LOCATION_ONE_SHOT, method(:onPosition));
            WatchUi.requestUpdate();
            return;
        }
        start(Store.due(Time.now().value(), force ? 0 : Settings.intervalSeconds()));
    }

    private function start(queue as Array) as Void {
        if (queue.size() == 0 || _fetch != null) {
            return;
        }
        var fetch = new Fetch(queue, method(:onFetched));
        _fetch = fetch;
        WatchUi.requestUpdate();
        fetch.start();
    }

    function onPosition(info as Position.Info) as Void {
        _locating = false;
        reload();
        if (Store.position(Store.ATM) != null) {
            update(false);
        } else {
            WatchUi.requestUpdate();
        }
    }

    function onFetched(requests as Number) as Void {
        _fetch = null;
        reload();
        WatchUi.requestUpdate();
    }

    // MARK: Navegação

    private function onTimeline() as Boolean {
        return page == PAGE_TIMELINE || page == PAGE_MARINE;
    }

    // Páginas principais: muda de página. Timelines: muda a hora do cursor.
    function move(step as Number) as Boolean {
        if (onTimeline()) {
            if (primary() != null) {
                cursorT += step * 3600;
                clampCursor();
            }
        } else {
            page = (page + step + PAGES) % PAGES;
        }
        WatchUi.requestUpdate();
        return true;
    }

    function select() as Boolean {
        if (onTimeline()) {
            if (primary() != null) {
                detail = !detail;
            }
        } else if (page == PAGE_MONITOR) {
            var latest = 0;
            for (var src = Store.ATM; src <= Store.MAR; src++) {
                var st = Store.status(src);
                if (st[0] instanceof Number && (st[0] as Number) > latest) {
                    latest = st[0] as Number;
                }
            }
            if (Time.now().value() - latest >= MANUAL_MIN_S) {
                update(true);
            }
        } else {
            // Detalhe: Timeline da terra, ou do mar a partir de Mar & Tempo, na hora atual.
            _parent = page;
            page = page == PAGE_SEA ? PAGE_MARINE : PAGE_TIMELINE;
            detail = false;
            _now = Time.now().value();
            cursorT = nowHour();
            clampCursor();
        }
        WatchUi.requestUpdate();
        return true;
    }

    // Troca de camada (Timeline ↔ Marine) mantendo a hora e o detalhe.
    function switchLayer() as Boolean {
        if (!onTimeline()) {
            return false;
        }
        page = page == PAGE_TIMELINE ? PAGE_MARINE : PAGE_TIMELINE;
        if (primary() == null) {
            detail = false;
        }
        clampCursor();
        WatchUi.requestUpdate();
        return true;
    }

    function back() as Boolean {
        if (detail) {
            detail = false;
        } else if (onTimeline()) {
            page = _parent;
        } else {
            return false;
        }
        WatchUi.requestUpdate();
        return true;
    }

    // MARK: Desenho

    function onUpdate(dc as Graphics.Dc) as Void {
        _now = Time.now().value();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        // Texto sem fundo: as linhas juntas não se apagam umas às outras.
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        if (page == PAGE_OVERVIEW) {
            drawOverview(dc);
        } else if (page == PAGE_ALERTS) {
            drawAlerts(dc);
        } else if (page == PAGE_TREND) {
            drawTrend(dc);
        } else if (page == PAGE_SEA) {
            drawSea(dc);
        } else if (page == PAGE_TIMELINE) {
            if (detail && _f != null) {
                drawDetail(dc);
            } else {
                drawTimeline(dc);
            }
        } else if (page == PAGE_MARINE) {
            if (detail && _m != null) {
                drawMarineDetail(dc);
            } else {
                drawMarine(dc);
            }
        } else {
            drawMonitor(dc);
        }
    }

    // Índice da hora atual na previsão terrestre (-1 sem previsão válida).
    private function current() as Number {
        return _f != null ? Wx.indexAt(_f as Dictionary, _now) : -1;
    }

    // 1. Visão Geral: data, ícone do tempo, temperatura e sensação, vento e rajada,
    // probabilidade de chuva (máxima nas próximas 3 h) e veredicto (janela e cápsula).
    private function drawOverview(dc as Graphics.Dc) as Void {
        drawTopLine(dc, 60, 27, null);
        var i = current();
        if (i < 0) {
            drawNoData(dc);
            return;
        }
        var f = _f as Dictionary;
        var list = Insight.hazards(f, _m, _now);
        drawSubIcon(dc, ["C", "A", "X"][Insight.verdict(list)] as String);

        dc.drawText(43, 77, _ib, Insight.weatherGlyph(Wx.value(f, "WC", i), Insight.isDay(f, i)), C);
        dc.drawLine(85, 56, 85, 111);
        dc.drawText(129, 89, _r38, Insight.degrees(Wx.value(f, "T", i)), C);
        dc.drawText(129, 106, _r16, "Sens. " + Insight.degrees(Wx.value(f, "A", i)), C);

        dc.drawLine(4, 116, 172, 116);
        dc.drawText(15, 125, _is, "w", C);
        dc.drawText(27, 124, _r16, Wx.speed(Wx.value(f, "W", i)) + " " + Insight.unit(), L);
        dc.drawText(27, 137, _r13, "Raj. " + Wx.speed(Wx.value(f, "G", i)), L);
        dc.drawLine(99, 120, 99, 142);
        var p = Insight.span(f, "P", i + 1, i + 3);
        iconText(dc, 136, 130, "d", p == null ? Wx.NO_DATA : (p[1] as Number) + "%", _r16);

        pill(dc, Insight.verdictPill(list), 146, 171);
    }

    // 2. Alertas: risco principal nas próximas 6 h, quando começa, rajada máxima,
    // chuva máxima e recomendação. São indicadores calculados, não avisos oficiais.
    private function drawAlerts(dc as Graphics.Dc) as Void {
        var i = current();
        if (i < 0) {
            drawTopLine(dc, 60, 27, null);
            drawNoData(dc);
            return;
        }
        var f = _f as Dictionary;
        var list = Insight.hazards(f, _m, _now);
        var p = Insight.primary(list);
        // Sem risco: o ícone grande é o tempo atual (o ✓ fica na janela).
        dc.drawText(50, 36, _ib, p == null ? Insight.weatherGlyph(Wx.value(f, "WC", i), Insight.isDay(f, i)) : "W", C);
        drawSubIcon(dc, Insight.hazardGlyph(p));

        var title = Insight.title(list, f);
        if ((title[1] as String).equals("")) {
            dc.drawText(88, 86, _r20, title[0] as String, C);
        } else {
            dc.drawText(88, 77, _r20, title[0] as String, C);
            dc.drawText(88, 96, _r20, title[1] as String, C);
        }
        var when = "Nas próx. " + Insight.AHEAD + " h";
        var t = Insight.onset(list);
        if (t != null) {
            var s = (t as Number) - _now;
            when = s <= 0 ? "Agora" : s < 3600 ? "Próx. " + (s / 60) + " min" : "Próx. " + ((s + 3599) / 3600) + " h";
        }
        dc.drawText(88, 114, _r16, when, C);

        dc.drawLine(4, 123, 172, 123);
        var g = Insight.span(f, "G", i, i + Insight.AHEAD);
        iconText(dc, 50, 134, "w", (g == null ? Wx.NO_DATA : Wx.speed(g[1] as Number)) + " " + Insight.unit(), _r16);
        dc.drawLine(96, 127, 96, 142);
        var r = Insight.span(f, "R", i, i + Insight.AHEAD);
        var c = r == null ? -1 : Wx.rainClass(r[1] as Number);
        iconText(dc, 134, 134, "D", c < 0 ? Wx.NO_DATA : Insight.RAIN_NAMES[c] as String, _r16);

        pill(dc, Insight.advice(p), 146, 171);
    }

    // 3. Linha do Tempo: temperatura (linha com pontos) e chuva (barras) nas próximas 6 h,
    // amplitude térmica, vento máximo e janela ideal (próximas 24 h).
    private function drawTrend(dc as Graphics.Dc) as Void {
        dc.drawText(60, 24, _r16, "Próx. " + Insight.AHEAD + " h", C);
        dc.drawLine(22, 35, 100, 35);
        var i = current();
        if (i < 0) {
            drawNoData(dc);
            return;
        }
        var f = _f as Dictionary;
        var n = Insight.AHEAD;
        var sp = Insight.span(f, "T", i, i + n);
        var t0 = Wx.value(f, "T", i);
        var t6 = Wx.value(f, "T", i + n);
        drawSubIcon(dc, t0 == null || t6 == null ? "F" : t6 - t0 >= 10 ? "U" : t6 - t0 <= -10 ? "D" : "F");

        // Escala pelo mínimo e máximo, pelo menos 3 °C. Cada ponto tem o valor por cima e a
        // hora por baixo; as barras de chuva são da hora anterior a cada ponto.
        var yTop = 90;
        var yBot = 106;
        var base = 118;
        var lo = sp == null ? 0 : sp[0] as Number;
        var hi = sp == null ? 30 : sp[1] as Number;
        if (hi - lo < 30) {
            lo = (hi + lo) / 2 - 15;
            hi = lo + 30;
        }
        dc.drawLine(TX0 - 8, base, TX0 + n * TDX + 8, base);
        for (var k = 0; k <= n; k++) {
            var x = TX0 + k * TDX;
            dc.drawText(x, base + 7, _small, Wx.hour((f["t"] as Number) + (i + k) * 3600).format("%02d"), C);
        }
        for (var k = 1; k <= n; k++) {
            var cl = Wx.rainClass(Wx.value(f, "R", i + k));
            if (cl > 0) {
                var bh = [0, 3, 6, 10, 14][cl] as Number;
                dc.fillRectangle(TX0 + (k - 1) * TDX + 3, base - bh, TDX - 5, bh);
            }
        }
        var px = -1;
        var py = 0;
        dc.setPenWidth(2);
        for (var k = 0; k <= n; k++) {
            var v = Wx.value(f, "T", i + k);
            if (v == null) {
                px = -1;
                continue;
            }
            var x = TX0 + k * TDX;
            var y = yBot - (v - lo) * (yBot - yTop) / (hi - lo);
            if (px >= 0) {
                dc.drawLine(px, py, x, y);
            }
            px = x;
            py = y;
        }
        dc.setPenWidth(1);
        for (var k = 0; k <= n; k++) {
            var v = Wx.value(f, "T", i + k);
            if (v != null) {
                var x = TX0 + k * TDX;
                var y = yBot - (v - lo) * (yBot - yTop) / (hi - lo);
                for (var yy = y + 5; yy < base; yy += 3) {
                    dc.drawPoint(x, yy);
                }
                dc.fillCircle(x, y, 3);
                dc.drawText(x + 1, y - 9, _small, Wx.whole(v) + "°", C);
            }
        }

        var range = Wx.NO_DATA;
        if (sp != null) {
            var a = Wx.whole(sp[0] as Number);
            var b = Wx.whole(sp[1] as Number);
            range = (a.equals(b) ? a : a + "–" + b) + "°C";
        }
        iconText(dc, 52, 138, "t", range, _r16);
        dc.drawLine(96, 131, 96, 145);
        var w = Insight.span(f, "W", i, i + n);
        iconText(dc, 134, 138, "w", (w == null ? Wx.NO_DATA : Wx.speed(w[1] as Number)) + " " + Insight.unit(), _r16);

        var win = Insight.windowText(Insight.idealWindow(f, _now), _now);
        pill(dc, win == null ? ["!", "Sem janela", "ideal 24 h"] : ["c", "Janela ideal", win], 149, 172);
    }

    // 4. Mar & Tempo: perfil das próximas 12 h (maré em linha, onda cheia), onda, período
    // de pico, maré (seta: enche / vaza / estofo), água e estado do mar (escala de Douglas).
    private function drawSea(dc as Graphics.Dc) as Void {
        dc.drawText(60, 24, _r16, "Mar", C);
        dc.drawLine(22, 35, 100, 35);
        if (_m == null) {
            drawSubIcon(dc, "M");
            if (Settings.marinePosition() == null) {
                dc.drawText(88, 92, _r20, "MAR DESLIGADO", C);
                dc.drawText(88, 114, _r13, "Definir o ponto marítimo", C);
                dc.drawText(88, 128, _r13, "nas definições da app", C);
            } else {
                drawNoData(dc);
            }
            return;
        }
        var m = _m as Dictionary;
        var j = Wx.indexAt(m, _now);
        if (j < 0) {
            drawSubIcon(dc, "M");
            drawNoData(dc);
            return;
        }
        var h = Wx.value(m, "H", j);
        var sc = Insight.seaClass(h);
        drawSubIcon(dc, sc >= 3 ? "S" : "M");
        seaProfile(dc, m, j);

        var labels = ["Onda", "Per. Pico", "Maré"];
        var values = [Wx.metres(h) + " m", Wx.whole(Wx.value(m, "SP", j)) + " s", Wx.metres(Wx.value(m, "L", j)) + " m"];
        for (var k = 0; k < 3; k++) {
            var y = 84 + k * 14;
            dc.drawText(28, y, _r16, labels[k] as String, L);
            dc.drawText(112, y, _r16, values[k] as String, L);
        }
        var state = Wx.tideState(m, j);
        dc.drawText(104, 112, _is, state.equals("ENCHE") ? "u" : state.equals("VAZA") ? "n" : "e", C);

        dc.drawLine(4, 121, 172, 121);
        iconText(dc, 88, 132, "t", "Água  " + Wx.deci(Wx.value(m, "TW", j)) + "°C", _r16);
        var name = sc < 0 ? Wx.NO_DATA : Insight.SEA_NAMES[sc] as String;
        pill(dc, ["v", name, ""], 146, 171);
    }

    // Perfil à esquerda da janela, 12 h a partir de agora: ondas desenhadas cuja amplitude
    // segue a altura significativa prevista (escala até ≥ 3 m) e, por cima, a maré em linha.
    private function seaProfile(dc as Graphics.Dc, m as Dictionary, j as Number) as Void {
        var x0 = 10;
        var x1 = 106;
        var n = 12;
        var base = 70;
        for (var x = x0; x <= x1; x++) {
            // Hora fracionária deste x e altura interpolada.
            var pos = (x - x0) * n * 100 / (x1 - x0);
            var k = pos / 100;
            var a = Wx.value(m, "H", j + k);
            var b = Wx.value(m, "H", j + k + 1);
            if (a == null) {
                continue;
            }
            var hgt = b == null ? a : a + (b - a) * (pos % 100) / 100;
            hgt = hgt > 300 ? 300 : hgt;
            var amp = 1 + hgt * 3 / 300;          // semi-amplitude 1–4 px
            var phase = Math.sin((x - x0) * 2 * Math.PI / 24);
            var y = base - 3 - amp - (phase * amp).toNumber();
            dc.drawLine(x, y, x, base);
        }
        var tide = Insight.span(m, "L", j, j + n);
        if (tide != null) {
            var lo = tide[0] as Number;
            var amp = (tide[1] as Number) - lo;
            amp = amp < 40 ? 40 : amp;
            dc.setPenWidth(2);
            for (var k = 0; k < n; k++) {
                var a = Wx.value(m, "L", j + k);
                var b = Wx.value(m, "L", j + k + 1);
                if (a != null && b != null) {
                    dc.drawLine(x0 + k * 8, 56 - (a - lo) * 14 / amp, x0 + (k + 1) * 8, 56 - (b - lo) * 14 / amp);
                }
            }
            dc.setPenWidth(1);
        }
    }

    // MARK: Elementos comuns das páginas principais

    // Linha do topo: data; "A atualizar" durante um pedido; caixa invertida se os dados
    // estiverem velhos ou expirados.
    private function drawTopLine(dc as Graphics.Dc, x as Number, y as Number, text as String or Null) as Void {
        if (_fetch != null || _locating) {
            dc.drawText(x, y, _r16, _locating ? "A obter posição" : "A atualizar", C);
            return;
        }
        if (_f != null) {
            var age = _now - ((_f as Dictionary)["f"] as Number);
            if (Wx.indexAt(_f as Dictionary, _now) < 0 || age > 2 * Settings.intervalSeconds()) {
                Graph.inverted(dc, x, y, _r16, "Dados " + Wx.age(age).toLower() + " !");
                return;
            }
        }
        dc.drawText(x, y, _r16, text == null ? Insight.dateText(_now) : text, C);
    }

    private function drawNoData(dc as Graphics.Dc) as Void {
        drawSubIcon(dc, "A");
        dc.drawText(88, 96, _r20, "SEM DADOS", C);
        drawState(dc, 88, 122);
    }

    // Ícone com texto, centrados os dois em cx.
    private function iconText(dc as Graphics.Dc, cx as Number, y as Number, icon as String, text as String,
            font as Graphics.FontType) as Void {
        var iw = dc.getTextWidthInPixels(icon, _is);
        var tw = dc.getTextWidthInPixels(text, font);
        if (iw + 4 + tw > 76 && font == _r16) {
            font = _r13;
            tw = dc.getTextWidthInPixels(text, font);
        }
        var x = cx - (iw + 4 + tw) / 2;
        dc.drawText(x + iw / 2, y, _is, icon, C);
        dc.drawText(x + iw + 4, y, font, text, L);
    }

    // Cápsula branca em baixo: [ícone, linha 1, linha 2] a preto. Uma linha se a 2.ª for "".
    // Uma linha longa demais divide-se no espaço mais perto do meio.
    private function pill(dc as Graphics.Dc, spec as Array, yTop as Number, yBottom as Number) as Void {
        var icon = spec[0] as String;
        var l1 = spec[1] as String;
        var l2 = spec[2] as String;
        if (l2.equals("") && dc.getTextWidthInPixels(l1, _r16) > 92) {
            var cut = splitAt(l1);
            if (cut > 0) {
                l2 = l1.substring(cut + 1, l1.length()) as String;
                l1 = l1.substring(0, cut) as String;
            }
        }
        var font = l2.equals("") ? _r16 : _r13;
        var tw = dc.getTextWidthInPixels(l1, font);
        var tw2 = dc.getTextWidthInPixels(l2, font);
        tw = tw2 > tw ? tw2 : tw;
        var iw = dc.getTextWidthInPixels(icon, _is);
        var w = iw + 5 + tw + 20;
        var h = yBottom - yTop;
        var x = 88 - w / 2;
        dc.fillRoundedRectangle(x, yTop, w, h, 9);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        var cy = yTop + h / 2;
        dc.drawText(x + 10 + iw / 2, cy, _is, icon, C);
        var tx = x + 10 + iw + 5 + tw / 2;
        if (l2.equals("")) {
            dc.drawText(tx, cy - 1, font, l1, C);
        } else {
            dc.drawText(tx, cy - 6, font, l1, C);
            dc.drawText(tx, cy + 6, font, l2, C);
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
    }

    // Posição do espaço mais perto do meio do texto (-1 se não houver).
    private function splitAt(s as String) as Number {
        var chars = s.toCharArray();
        var best = -1;
        for (var k = 0; k < chars.size(); k++) {
            if (chars[k] == ' ' && (best < 0 || (k - chars.size() / 2).abs() < (best - chars.size() / 2).abs())) {
                best = k;
            }
        }
        return best;
    }

    // Ícone da fonte IB centrado na janela circular.
    private function drawSubIcon(dc as Graphics.Dc, icon as String) as Void {
        var c = subCentre(dc);
        dc.drawText(c[0], c[1], _ib, icon, C);
    }

    private function subCentre(dc as Graphics.Dc) as Array<Number> {
        var box = (WatchUi has :getSubscreen) ? WatchUi.getSubscreen() : null;
        if (box != null) {
            return [(box.x as Number) + (box.width as Number) / 2, (box.y as Number) + (box.height as Number) / 2];
        }
        return [dc.getWidth() - 33, 33];
    }

    // Weather Timeline terrestre.
    private function drawTimeline(dc as Graphics.Dc) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.drawText(64, 16, _text, "TIMELINE", center);
        if (_f == null) {
            drawEmpty(dc);
            return;
        }
        var f = _f as Dictionary;
        var ci = (cursorT - (f["t"] as Number)) / 3600;
        dc.drawText(64, 38, Graphics.FONT_MEDIUM, Wx.deci(Wx.value(f, "T", ci)) + "C", center);
        var c = Wx.rainClass(Wx.value(f, "R", ci));
        dc.drawText(64, 58, _text, c < 0 ? "CHUVA " + Wx.NO_DATA : Wx.RAIN_NAMES[c], center);
        drawCursorWindow(dc, f);
        drawRows(dc, f, [
            ["TEMP", f, "T", LINE, 30, null],
            ["CHUVA", f, "R", BARS, 0, null],
            ["VENTO", f, "W", LINE_ZERO, 10, "G"],
            ["PRESS", f, "B", LINE, 40, null]]);
    }

    // Marine Timeline: ondas (total cheia, ondulação principal pontilhada), período de pico,
    // maré e vento. O vento é o da previsão terrestre (outro ponto): rótulo "VENTO T".
    private function drawMarine(dc as Graphics.Dc) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.drawText(64, 16, _text, "MARINE", center);
        if (_m == null) {
            if (Settings.marinePosition() == null) {
                dc.drawText(88, 96, _text, "MAR DESLIGADO", center);
                dc.drawText(88, 116, _small, "DEFINIR PONTO MARÍTIMO", center);
                drawSubWindow(dc, "HORA", Wx.NO_DATA);
            } else {
                drawEmpty(dc);
            }
            return;
        }
        var m = _m as Dictionary;
        var ci = (cursorT - (m["t"] as Number)) / 3600;
        dc.drawText(64, 38, Graphics.FONT_MEDIUM, Wx.metres(Wx.value(m, "H", ci)) + "M", center);
        dc.drawText(64, 58, _text, Wx.tideText(m, cursorT), center);
        drawCursorWindow(dc, m);
        drawRows(dc, m, [
            ["ONDAS", m, "H", LINE_ZERO, 50, "S"],
            ["PER.", m, "SP", LINE, 20, null],
            ["MARÉ", m, "L", LINE, 100, null],
            ["VENTO T", _f, "W", LINE_ZERO, 10, "G"]]);
    }

    private function drawEmpty(dc as Graphics.Dc) as Void {
        dc.drawText(88, 100, Graphics.FONT_SMALL, "SEM DADOS", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        drawState(dc, 88, 130);
        drawSubWindow(dc, "HORA", Wx.NO_DATA);
    }

    // Janela circular das Timelines: distância à hora atual e hora selecionada.
    private function drawCursorWindow(dc as Graphics.Dc, p as Dictionary) as Void {
        var offset = (cursorT - nowHour()) / 3600;
        var label = Wx.indexAt(p, _now) < 0 ? "EXPIRADA" : offset == 0 ? "AGORA" : (offset > 0 ? "+" : "") + offset + "H";
        drawSubWindow(dc, label, Wx.hourLabel(cursorT));
    }

    // 4 faixas com eixo temporal e cursor comuns. A janela de 12 h segue a previsão
    // principal p; cada faixa [rótulo, previsão, chave, tipo, amplitude mínima, chave
    // pontilhada] pode vir de outra fonte e é alinhada pela hora.
    private function drawRows(dc as Graphics.Dc, p as Dictionary, rows as Array) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var n = p["n"] as Number;
        var t0 = p["t"] as Number;
        var count = n < POINTS ? n : POINTS;
        var wsT = cursorT - (POINTS / 2) * 3600;
        var maxStart = Wx.last(p) - (count - 1) * 3600;
        wsT = wsT > maxStart ? maxStart : wsT;
        wsT = wsT < t0 ? t0 : wsT;
        var xCursor = GX0 + (cursorT - wsT) / 3600 * DX;

        for (var row = 0; row < rows.size(); row++) {
            var spec = rows[row] as Array;
            var top = ROW_TOP + row * ROW_H;
            dc.drawLine(4, top + ROW_H, 172, top + ROW_H);
            var d = spec[1];
            var a = d instanceof Dictionary ? d[spec[2]] : null;
            if (!(a instanceof Array)) {
                dc.drawText(6, top + ROW_H / 2, _small, spec[0] as String, left);
                dc.drawText(GX0 + 60, top + ROW_H / 2, _small, Wx.NO_DATA, center);
                continue;
            }
            var ws = (wsT - ((d as Dictionary)["t"] as Number)) / 3600;
            // Rótulo e, por baixo, o valor na hora do cursor (referência para o gráfico).
            dc.drawText(6, top + 5, _small, spec[0] as String, left);
            dc.drawText(6, top + 14, _small, rowValue(spec[2] as String, Graph.at(a, ws + (cursorT - wsT) / 3600)), left);
            var yTop = top + 3;
            var h = ROW_H - 6;
            var kind = spec[3] as Number;
            var span = spec[4] as Number;
            if (kind == BARS) {
                Graph.rainBars(dc, a, ws, count, GX0, DX, yTop, h + 2);
                continue;
            }
            var dotted = spec[5] != null ? (d as Dictionary)[spec[5]] : null;
            var r = Graph.range(a, ws, count, span, kind == LINE_ZERO);
            if (dotted instanceof Array) {
                // Escala comum às duas séries.
                var rd = Graph.range(dotted, ws, count, span, kind == LINE_ZERO);
                if (r == null || (rd != null && (rd[1] as Number) > (r[1] as Number))) {
                    r = rd;
                }
            }
            if (r == null) {
                dc.drawText(GX0 + 60, top + ROW_H / 2, _small, Wx.NO_DATA, center);
                continue;
            }
            if (dotted instanceof Array) {
                Graph.line(dc, dotted, ws, count, GX0, DX, yTop, h, r, true);
            }
            dc.setPenWidth(2);
            Graph.line(dc, a, ws, count, GX0, DX, yTop, h, r, false);
            dc.setPenWidth(1);
            var v = Graph.at(a, ws + (cursorT - wsT) / 3600);
            if (v != null) {
                dc.fillCircle(xCursor, Graph.y(v, r, yTop, h), 3);
            }
        }

        // Eixo: passado pontilhado, futuro cheio; marca da hora atual; horas múltiplas de 6.
        var yAxis = ROW_TOP + rows.size() * ROW_H;
        var xEnd = GX0 + (count - 1) * DX;
        var xNow = GX0 + (_now - wsT) * DX / 3600;
        if (xNow > GX0) {
            Graph.dots(dc, GX0, yAxis + 1, xNow < xEnd ? xNow : xEnd, yAxis + 1);
        }
        if (xNow < xEnd) {
            dc.drawLine(xNow > GX0 ? xNow : GX0, yAxis + 1, xEnd, yAxis + 1);
        }
        if (xNow >= GX0 && xNow <= xEnd) {
            dc.fillPolygon([[xNow, yAxis + 2], [xNow - 4, yAxis + 7], [xNow + 4, yAxis + 7]]);
        }
        for (var k = 0; k < count; k++) {
            var t = wsT + k * 3600;
            if (Wx.hour(t) % 6 == 0) {
                var x = GX0 + k * DX;
                dc.drawLine(x, yAxis - 2, x, yAxis + 3);
                if (x > 40 && x < 150) {
                    dc.drawText(x, yAxis + 14, _small, Wx.hourLabel(t), center);
                }
            }
        }
        Graph.cursor(dc, xCursor, ROW_TOP - 2, yAxis);
    }

    // Valor curto de uma faixa para a coluna dos rótulos: "13°", "2.1MM", "25", "1006",
    // "1.4M", "11S".
    private function rowValue(key as String, v as Number or Null) as String {
        if (v == null) {
            return Wx.NO_DATA;
        }
        if (key.equals("T")) {
            return Wx.whole(v) + "°";
        }
        if (key.equals("R")) {
            return Wx.deci(v) + "MM";
        }
        if (key.equals("W") || key.equals("G")) {
            return Wx.speed(v);
        }
        if (key.equals("B")) {
            return Wx.whole(v);
        }
        if (key.equals("SP")) {
            return Wx.whole(v) + "S";
        }
        return Wx.metres(v) + "M";
    }

    // Valores exatos da hora do cursor (terra).
    private function drawDetail(dc as Graphics.Dc) as Void {
        var f = _f as Dictionary;
        var i = (cursorT - (f["t"] as Number)) / 3600;
        var r = Wx.value(f, "R", i);
        var p = Wx.value(f, "P", i);
        drawValues(dc, "VALORES", null, [
            ["TEMP", Wx.deci(Wx.value(f, "T", i)) + " °C"],
            ["CHUVA", Wx.deci(r) + " MM " + (p == null ? "" : p + "%")],
            ["VENTO", Wx.cardinal(Wx.value(f, "D", i)) + " " + Wx.speed(Wx.value(f, "W", i)) + " " + Wx.speedUnit()],
            ["RAJADA", Wx.speed(Wx.value(f, "G", i)) + " " + Wx.speedUnit()],
            ["PRESSÃO", Wx.deci(Wx.value(f, "B", i)) + " HPA"],
            ["3H", Wx.trendName(Wx.pressureTrend(f, i))]], 15);
    }

    // Valores exatos da hora do cursor (mar). Corrente: direção para onde corre.
    private function drawMarineDetail(dc as Graphics.Dc) as Void {
        var m = _m as Dictionary;
        var i = (cursorT - (m["t"] as Number)) / 3600;
        // Temperatura da água no cabeçalho: 6 linhas cabem acima da moldura inferior.
        drawValues(dc, "MAR", "ÁGUA " + Wx.deci(Wx.value(m, "TW", i)) + "°C", [
            ["ONDAS", Wx.metres(Wx.value(m, "H", i)) + "M " + Wx.whole(Wx.value(m, "HP", i)) + "S "
                + Wx.cardinal(Wx.value(m, "HD", i))],
            ["ONDULAÇÃO", Wx.metres(Wx.value(m, "S", i)) + "M " + Wx.whole(Wx.value(m, "SP", i)) + "S "
                + Wx.cardinal(Wx.value(m, "SD", i))],
            ["2ª ONDUL.", Wx.metres(Wx.value(m, "S2", i)) + "M " + Wx.whole(Wx.value(m, "S2P", i)) + "S "
                + Wx.cardinal(Wx.value(m, "S2D", i))],
            ["VAGA", Wx.metres(Wx.value(m, "V", i)) + "M"],
            ["MARÉ", Wx.metres(Wx.value(m, "L", i)) + "M " + Wx.tideState(m, i)],
            ["CORRENTE", Wx.deci(Wx.value(m, "C", i)) + " KM/H " + Wx.cardinal(Wx.value(m, "CD", i))]], 14);
    }

    // Cabeçalho: título e data (ou título + data e uma linha extra, se sub não for null).
    private function drawValues(dc as Graphics.Dc, title as String, sub as String or Null, rows as Array,
            step as Number) as Void {
        var info = Gregorian.info(new Time.Moment(cursorT), Time.FORMAT_SHORT);
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var right = Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER;
        var date = info.day.format("%02d") + "/" + (info.month as Number).format("%02d");
        if (sub == null) {
            dc.drawText(58, 30, _text, title, center);
            dc.drawText(58, 48, _text, date, center);
        } else {
            dc.drawText(58, 30, _text, title + " " + date, center);
            dc.drawText(58, 48, _text, sub, center);
        }
        drawSubWindow(dc, "HORA", Wx.hourLabel(cursorT));
        // Primeira linha abaixo do aro da janela circular (~70 px).
        var y0 = step < 15 ? 77 : 79;
        for (var k = 0; k < rows.size(); k++) {
            var y = y0 + k * step;
            var inset = k == rows.size() - 1 ? 22 : 10;
            dc.drawText(inset, y, _small, (rows[k] as Array)[0] as String, left);
            dc.drawText(176 - inset, y, _text, (rows[k] as Array)[1] as String, right);
        }
    }

    // API Monitor: uma linha por fonte, posição e memória.
    private function drawMonitor(dc as Graphics.Dc) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var right = Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.drawText(58, 20, _text, "API MON", center);
        var pos = "SEM POSIÇÃO";
        if (_locating) {
            pos = "GPS...";
        } else if (_loc != null) {
            var loc = _loc as Array;
            pos = "POS " + Locator.sourceName(loc[3]) + (loc[2] instanceof Number ? " " + Wx.age(_now - (loc[2] as Number)) : "");
        }
        dc.drawText(60, 40, _text, pos, center);
        dc.drawText(60, 56, _text, "AUTO " + (Settings.intervalSeconds() / 3600) + "H", center);
        var stats = System.getSystemStats();
        drawSubWindow(dc, "MEM", (stats.usedMemory / 1024) + "K");

        var garmin = "OFF";
        if (Toybox has :Weather && Weather.getCurrentConditions() != null) {
            garmin = "OK";
        }
        var marine = Settings.marinePosition() == null ? "OFF" : sourceState(Store.MAR);
        var rows = [["GARMIN", garmin], ["OPEN-METEO", sourceState(Store.ATM)], ["MARINE", marine],
            ["STORMGLASS", "OFF"], ["IPMA", "OFF"]];
        for (var k = 0; k < rows.size(); k++) {
            var y = 76 + k * 17;
            var inset = k == rows.size() - 1 ? 24 : 10;
            dc.drawText(inset, y, _small, rows[k][0], left);
            dc.drawText(176 - inset, y, _text, rows[k][1], right);
        }
        dc.drawText(88, 161, _small, "GPS: ATUALIZAR", center);
    }

    // OK 35M / CACHE 9H / ERRO -104 / A PEDIR / A AGUARDAR
    private function sourceState(src as Number) as String {
        if (_fetch != null && (_fetch as Fetch).current() == src) {
            return "A PEDIR";
        }
        var st = Store.status(src);
        var code = st[2];
        if (code == null) {
            return "A AGUARDAR";
        }
        if (code != 200) {
            return "ERRO " + code;
        }
        var age = _now - (st[1] as Number);
        if (age < 60) {
            return "OK";
        }
        return (age > 2 * Settings.intervalSeconds() ? "CACHE " : "OK ") + Wx.age(age);
    }

    // Linha de estado: idade dos dados; invertida quando exige atenção.
    private function drawState(dc as Graphics.Dc, x as Number, y as Number) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        if (_fetch != null || _locating) {
            dc.drawText(x, y, _text, _locating ? "A OBTER POSIÇÃO" : "A ATUALIZAR", center);
            return;
        }
        if (_f == null) {
            var st = Store.status(Store.ATM);
            var text = Store.position(Store.ATM) == null ? "DEFINIR POSIÇÃO"
                : st[2] != null && st[2] != 200 ? "ERRO " + st[2] : "SEM LIGAÇÃO?";
            Graph.inverted(dc, x, y, _text, text);
            return;
        }
        var age = _now - ((_f as Dictionary)["f"] as Number);
        if (Wx.indexAt(_f as Dictionary, _now) < 0 || age > 2 * Settings.intervalSeconds()) {
            Graph.inverted(dc, x, y, _text, "DADOS " + Wx.age(age) + " !");
        } else {
            dc.drawText(x, y, _text, "OPEN-METEO " + Wx.age(age), center);
        }
    }

    private function drawSubWindow(dc as Graphics.Dc, label as String, value as String) as Void {
        var box = (WatchUi has :getSubscreen) ? WatchUi.getSubscreen() : null;
        var x = dc.getWidth() - 34;
        var y = 32;
        if (box != null) {
            var bx = box.x as Number;
            var by = box.y as Number;
            var bw = box.width as Number;
            var bh = box.height as Number;
            x = bx + bw / 2;
            y = by + bh / 2;
        }
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.drawText(x, y - 12, Graphics.FONT_XTINY, label, center);
        dc.drawText(x, y + 7, Graphics.FONT_SMALL, value, center);
    }
}

class AtmosDelegate extends WatchUi.BehaviorDelegate {

    private var _view as AtmosView;

    function initialize(view as AtmosView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        return _view.move(1);
    }

    function onPreviousPage() as Boolean {
        return _view.move(-1);
    }

    function onSelect() as Boolean {
        return _view.select();
    }

    function onBack() as Boolean {
        return _view.back();
    }

    // UP premido (MENU): troca de camada nas Timelines; noutras páginas fica o comportamento do sistema.
    function onMenu() as Boolean {
        return _view.switchLayer();
    }
}
