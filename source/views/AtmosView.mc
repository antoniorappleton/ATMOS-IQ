import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;
import Toybox.WatchUi;

// Páginas: 0 Overview, 1 Weather Timeline, 2 Marine Timeline, 3 API Monitor.
// Instinct 3 Solar 45 mm: 176×176, 1 bit, janela circular no canto superior direito.
//
// Navegação (BehaviorDelegate):
//   páginas  UP/DOWN mudam de página; GPS: Overview → Timeline, Timeline/Marine → modo cursor,
//            Monitor → atualizar agora; BACK sai da app.
//   cursor   UP hora anterior, DOWN hora seguinte; GPS abre/fecha os valores exatos;
//            MENU (UP premido) troca Timeline ↔ Marine sem perder a hora;
//            BACK volta às páginas, mantendo a hora selecionada até sair da app.
// Mudar de página nunca faz pedidos: só abrir a app (se o segundo plano falhou) ou GPS no Monitor.
class AtmosView extends WatchUi.View {

    const PAGES = 4;
    const PAGE_OVERVIEW = 0;
    const PAGE_TIMELINE = 1;
    const PAGE_MARINE = 2;
    const PAGE_MONITOR = 3;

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

    var page as Number = PAGE_OVERVIEW;
    var timeMode as Boolean = false;
    var detail as Boolean = false;
    var cursorT as Number = 0;   // hora selecionada (epoch, hora certa), comum às Timelines

    private var _f as Dictionary or Null = null;   // atmosférico
    private var _m as Dictionary or Null = null;   // marítimo
    private var _now as Number = 0;
    private var _loc as Array or Null = null;
    private var _fetch as Fetch or Null = null;
    private var _locating as Boolean = false;

    // Fontes pixelizadas (tools/gen_fonts.py): 9 px (rótulos, eixo) e 13 px (texto).
    private var _small as Graphics.FontType;
    private var _text as Graphics.FontType;

    function initialize() {
        View.initialize();
        _small = WatchUi.loadResource(Rez.Fonts.F9) as Graphics.FontType;
        _text = WatchUi.loadResource(Rez.Fonts.F13) as Graphics.FontType;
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

    function move(step as Number) as Boolean {
        if (timeMode && onTimeline() && primary() != null) {
            cursorT += step * 3600;
            clampCursor();
        } else {
            page = (page + step + PAGES) % PAGES;
            timeMode = false;
            detail = false;
            clampCursor();
        }
        WatchUi.requestUpdate();
        return true;
    }

    function select() as Boolean {
        if (page == PAGE_OVERVIEW) {
            page = PAGE_TIMELINE;
            clampCursor();
        } else if (onTimeline()) {
            if (primary() == null) {
                return true;
            }
            if (!timeMode) {
                timeMode = true;
            } else {
                detail = !detail;
            }
        } else {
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
        }
        WatchUi.requestUpdate();
        return true;
    }

    // Troca de camada (Timeline ↔ Marine) mantendo a hora, o modo e o detalhe.
    function switchLayer() as Boolean {
        if (!onTimeline()) {
            return false;
        }
        page = page == PAGE_TIMELINE ? PAGE_MARINE : PAGE_TIMELINE;
        if (primary() == null) {
            timeMode = false;
            detail = false;
        }
        clampCursor();
        WatchUi.requestUpdate();
        return true;
    }

    function back() as Boolean {
        if (detail) {
            detail = false;
        } else if (timeMode) {
            timeMode = false;
        } else {
            return false;
        }
        WatchUi.requestUpdate();
        return true;
    }

    // MARK: Desenho

    function onUpdate(dc as Graphics.Dc) as Void {
        _now = Time.now().value();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_WHITE);
        dc.clear();
        if (page == PAGE_OVERVIEW) {
            drawOverview(dc);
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

    // Overview: temperatura em destaque, vento, pressão, próximo evento, mar, estado.
    private function drawOverview(dc as Graphics.Dc) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var cx = dc.getWidth() / 2;
        dc.drawText(60, 20, _text, "ATMOS IQ", center);

        var i = _f != null ? Wx.indexAt(_f, _now) : -1;
        dc.drawText(64, 44, Graphics.FONT_MEDIUM, i < 0 ? Wx.NO_DATA : Wx.deci(Wx.value(_f, "T", i)) + "C", center);

        // Janela: próximo evento de chuva em contagem decrescente.
        drawSubWindow(dc, "CHUVA", Wx.rainCountdown(_f, _now));

        if (i >= 0) {
            dc.drawText(cx, 76, _text, "VENTO " + Wx.cardinal(Wx.value(_f, "D", i)) + " "
                + Wx.speed(Wx.value(_f, "W", i)) + " R" + Wx.speed(Wx.value(_f, "G", i)) + " " + Wx.speedUnit(), center);
            var p = Wx.value(_f, "B", i);
            dc.drawText(cx, 94, _text, (p == null ? Wx.NO_DATA : Wx.whole(p)) + " HPA "
                + Wx.trendName(Wx.pressureTrend(_f, i)), center);
        }
        dc.drawText(cx, 112, _text, Wx.rainText(_f, _now), center);
        var j = _m != null ? Wx.indexAt(_m, _now) : -1;
        if (j >= 0) {
            dc.drawText(cx, 130, _text, "MAR " + Wx.metres(Wx.value(_m, "H", j)) + "M "
                + Wx.whole(Wx.value(_m, "SP", j)) + "S " + Wx.tideText(_m, _now), center);
        }
        drawState(dc, cx, 150);
    }

    // Weather Timeline terrestre.
    private function drawTimeline(dc as Graphics.Dc) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.drawText(64, 16, _text, timeMode ? "CURSOR" : "TIMELINE", center);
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
        dc.drawText(64, 16, _text, timeMode ? "CURSOR" : "MARINE", center);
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
            dc.drawText(6, top + ROW_H / 2, _small, spec[0] as String, left);
            var d = spec[1];
            var a = d instanceof Dictionary ? d[spec[2]] : null;
            if (!(a instanceof Array)) {
                dc.drawText(GX0 + 60, top + ROW_H / 2, _small, Wx.NO_DATA, center);
                continue;
            }
            var ws = (wsT - ((d as Dictionary)["t"] as Number)) / 3600;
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
