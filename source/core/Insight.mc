import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Leitura dos dados para os 4 ecrãs principais: ícone do tempo, veredicto, alertas
// calculados, janela ideal e estado do mar. Tudo sai da cache (Store.mc) e da hora atual,
// por isso os símbolos e as mensagens mudam sozinhos à medida que o tempo passa.
// Limiares explicáveis, a calibrar. Os alertas são CALCULADOS, não avisos oficiais (IPMA).
module Insight {

    // Riscos, por prioridade quando o nível é igual.
    const H_STORM = 0;
    const H_WIND = 1;
    const H_RAIN = 2;
    const H_SEA = 3;
    const H_PRESSURE = 4;
    const H_SNOW = 5;
    const H_FOG = 6;

    const AHEAD = 6;                 // horas analisadas (alertas e linha do tempo)
    const WINDOW_AHEAD = 24;         // horas procuradas para a janela ideal

    // [atenção, adverso]
    const GUST_WARN = [40, 60];      // rajada km/h
    const RAIN_WARN = [2, 3];        // classe Wx: moderada (≥2,5 mm/h), forte (≥10 mm/h)
    const FALL_WARN = [30, 60];      // queda da pressão em 3 h, 0,1 hPa
    const SEA_WARN = [250, 400];     // onda significativa cm (muito agitado, alteroso)

    // Janela ideal: hora seca, de dia, sem rajadas fortes nem nevoeiro.
    const IDEAL_PROB = 40;           // probabilidade de precipitação < 40 %
    const IDEAL_GUST = 40;           // rajada < 40 km/h

    const RAIN_NAMES = ["Sem chuva", "Fraca", "Moderada", "Forte", "Muito forte"];

    // Escala de Douglas (altura significativa, cm).
    const SEA_LIMITS = [10, 50, 125, 250, 400, 600, 900, 1400];
    const SEA_NAMES = ["Mar chão", "Mar encrespado", "Mar pouco agitado", "Mar agitado",
        "Mar muito agitado", "Mar alteroso", "Mar tempestuoso", "Mar muito tempestuoso", "Mar excecional"];

    const DAYS = ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"];
    const MONTHS = ["Jan", "Fev", "Mar", "Abr", "Mai", "Jun", "Jul", "Ago", "Set", "Out", "Nov", "Dez"];

    // "Sáb, 8 Nov"
    function dateText(t as Number) as String {
        var info = Gregorian.info(new Time.Moment(t), Time.FORMAT_SHORT);
        return DAYS[(info.day_of_week as Number) - 1] + ", " + info.day + " " + MONTHS[(info.month as Number) - 1];
    }

    // Ícone do tempo (fonte IB) pelo código OMM e dia/noite.
    function weatherGlyph(code as Number or Null, isDay as Boolean) as String {
        if (code == null) {
            return "e";
        }
        if (code >= 95) {
            return "k";
        }
        if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
            return "j";
        }
        if (code == 65 || code == 67 || code == 82) {
            return "i";
        }
        if (code >= 61) {
            return "h";
        }
        if (code >= 51) {
            return "g";
        }
        if (code == 45 || code == 48) {
            return "f";
        }
        if (code == 3) {
            return "e";
        }
        if (code >= 1) {
            return isDay ? "c" : "d";
        }
        return isDay ? "a" : "b";
    }

    function isDay(f as Dictionary, i as Number) as Boolean {
        var d = Wx.value(f, "N", i);
        return d == null || d != 0;
    }

    // MARK: Riscos

    // Riscos nas próximas AHEAD horas: [[tipo, nível 1 atenção / 2 adverso, início], …].
    // A hora i cobre (t_i − 1 h, t_i] para chuva, rajada e código do tempo.
    function hazards(f as Dictionary, m as Dictionary or Null, now as Number) as Array {
        var out = [];
        var c = Wx.indexAt(f, now);
        if (c < 0) {
            return out;
        }
        var t0 = f["t"] as Number;
        var gust = [0, 0];      // [nível, início]
        var rain = [0, 0];
        var storm = [0, 0];
        var snow = [0, 0];
        var fall = [0, 0];
        for (var i = c; i <= c + AHEAD; i++) {
            var start = t0 + (i - 1) * 3600;
            level(gust, Wx.value(f, "G", i), GUST_WARN, start);
            level(rain, Wx.rainClass(Wx.value(f, "R", i)), RAIN_WARN, start);
            var code = Wx.value(f, "WC", i);
            if (code != null) {
                if (code >= 95) {
                    level(storm, 2, [1, 2], start);
                } else if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
                    level(snow, 1, [1, 2], start);
                }
            }
            var d = Wx.pressureTrend(f, i);
            level(fall, d == null ? null : -d, FALL_WARN, t0 + i * 3600);
        }
        add(out, H_STORM, storm, now);
        add(out, H_WIND, gust, now);
        add(out, H_RAIN, rain, now);
        if (m != null) {
            var sea = [0, 0];
            var cm = Wx.indexAt(m, now);
            var tm = m["t"] as Number;
            for (var i = cm; cm >= 0 && i <= cm + AHEAD; i++) {
                level(sea, Wx.value(m, "H", i), SEA_WARN, tm + i * 3600);
            }
            add(out, H_SEA, sea, now);
        }
        add(out, H_PRESSURE, fall, now);
        add(out, H_SNOW, snow, now);
        var code = Wx.value(f, "WC", c);
        if (code == 45 || code == 48) {
            out.add([H_FOG, 1, now]);
        }
        return out;
    }

    // Atualiza [nível, início] com o valor v contra os limites [atenção, adverso].
    function level(acc as Array, v as Number or Null, limits as Array, t as Number) as Void {
        if (v == null) {
            return;
        }
        var l = v >= (limits[1] as Number) ? 2 : v >= (limits[0] as Number) ? 1 : 0;
        if (l > 0 && acc[0] == 0) {
            acc[1] = t;
        }
        if (l > (acc[0] as Number)) {
            acc[0] = l;
        }
    }

    function add(out as Array, type as Number, acc as Array, now as Number) as Void {
        if ((acc[0] as Number) > 0) {
            var t = acc[1] as Number;
            out.add([type, acc[0], t < now ? now : t]);
        }
    }

    // Risco principal: o de maior nível; com nível igual, o de maior prioridade (tipo menor).
    function primary(list as Array) as Array or Null {
        var best = null;
        for (var k = 0; k < list.size(); k++) {
            var h = list[k] as Array;
            if (best == null || (h[1] as Number) > (best[1] as Number)
                    || ((h[1] as Number) == (best[1] as Number) && (h[0] as Number) < (best[0] as Number))) {
                best = h;
            }
        }
        return best;
    }

    // 0 favorável, 1 atenção, 2 adverso.
    function verdict(list as Array) as Number {
        var p = primary(list);
        return p == null ? 0 : p[1] as Number;
    }

    // Início mais cedo entre os riscos (null se não houver).
    function onset(list as Array) as Number or Null {
        var t = null;
        for (var k = 0; k < list.size(); k++) {
            var s = (list[k] as Array)[2] as Number;
            t = t == null || s < t ? s : t;
        }
        return t;
    }

    // Título do ecrã de alertas, em duas linhas.
    function title(list as Array, f as Dictionary) as Array {
        var p = primary(list);
        if (p == null) {
            return ["SEM", "ALERTAS"];
        }
        var type = p[0] as Number;
        if (type == H_STORM) {
            return ["TROVOADA", "PREVISTA"];
        }
        // Vários riscos, ou a pressão a cair com outro risco: tempo a deteriorar.
        if (list.size() >= 2) {
            return ["TEMPO A", "DETERIORAR"];
        }
        if (type == H_WIND) {
            return ["VENTO", "FORTE"];
        }
        if (type == H_RAIN) {
            return ["CHUVA", (p[1] as Number) == 2 ? "FORTE" : "MODERADA"];
        }
        if (type == H_SEA) {
            return ["MAR", (p[1] as Number) == 2 ? "ALTEROSO" : "MUITO AGITADO"];
        }
        if (type == H_PRESSURE) {
            return ["PRESSÃO", "A DESCER"];
        }
        if (type == H_SNOW) {
            return ["NEVE", "PREVISTA"];
        }
        return ["NEVOEIRO", ""];
    }

    // Ícone da janela circular (fonte IB) do ecrã de alertas.
    function hazardGlyph(p as Array or Null) as String {
        if (p == null) {
            return "C";
        }
        return ["T", "V", "R", "S", "P", "A", "A"][p[0] as Number] as String;
    }

    // Recomendação: [ícone (fonte IS), linha 1, linha 2].
    function advice(p as Array or Null) as Array {
        if (p == null) {
            return ["k", "Sem", "restrições"];
        }
        var type = p[0] as Number;
        if (type == H_STORM) {
            return ["h", "Procurar", "abrigo"];
        }
        if (type == H_WIND || type == H_PRESSURE) {
            return ["m", "Evitar zonas", "expostas"];
        }
        if (type == H_RAIN) {
            return ["a", "Levar", "impermeável"];
        }
        if (type == H_SEA) {
            return ["v", "Evitar", "o mar"];
        }
        if (type == H_SNOW) {
            return ["!", "Piso", "escorregadio"];
        }
        return ["!", "Visibilidade", "reduzida"];
    }

    // Cápsula da Visão Geral: [ícone (fonte IS), linha 1, linha 2].
    function verdictPill(list as Array) as Array {
        var p = primary(list);
        if (p == null) {
            return ["k", "Condições", "favoráveis"];
        }
        if ((p[1] as Number) == 2) {
            return ["x", "Condições", "adversas"];
        }
        return ["!", "Atenção:", ["trovoada", "vento", "chuva", "mar", "pressão", "neve", "nevoeiro"][p[0] as Number] as String];
    }

    // MARK: Séries

    // [mínimo, máximo] de uma série nos índices [a, b]; null sem valores.
    function span(f as Dictionary, key as String, a as Number, b as Number) as Array or Null {
        var lo = null;
        var hi = null;
        for (var i = a; i <= b; i++) {
            var v = Wx.value(f, key, i);
            if (v != null) {
                lo = lo == null || v < lo ? v : lo;
                hi = hi == null || v > hi ? v : hi;
            }
        }
        return lo == null ? null : [lo, hi];
    }

    // Janela ideal: o período seguido mais longo (≥ 2 h, o primeiro em caso de empate) nas
    // próximas 24 h, com horas secas (<0,1 mm, probabilidade <40 %), de dia, rajada <40 km/h
    // e céu sem nevoeiro nem precipitação. [início, fim] (epoch), ou null.
    function idealWindow(f as Dictionary, now as Number) as Array or Null {
        var t0 = f["t"] as Number;
        var n = f["n"] as Number;
        var j0 = now < t0 ? 0 : (now - t0) / 3600;
        var jEnd = j0 + WINDOW_AHEAD < n - 1 ? j0 + WINDOW_AHEAD : n - 1;
        var bestStart = -1;
        var bestLen = 0;
        var runStart = -1;
        for (var j = j0; j <= jEnd; j++) {
            var ok = j < jEnd && goodHour(f, j);
            if (ok && runStart < 0) {
                runStart = j;
            }
            if (!ok && runStart >= 0) {
                if (j - runStart > bestLen) {
                    bestLen = j - runStart;
                    bestStart = runStart;
                }
                runStart = -1;
            }
        }
        if (bestLen < 2) {
            return null;
        }
        return [t0 + bestStart * 3600, t0 + (bestStart + bestLen) * 3600];
    }

    // A hora [t_j, t_j + 1 h]: chuva, probabilidade, rajada e código vêm do índice j + 1.
    function goodHour(f as Dictionary, j as Number) as Boolean {
        var r = Wx.value(f, "R", j + 1);
        var p = Wx.value(f, "P", j + 1);
        var g = Wx.value(f, "G", j + 1);
        var c = Wx.value(f, "WC", j + 1);
        return r != null && r < Wx.RAIN_LIMITS[0] && (p == null || p < IDEAL_PROB)
            && (g == null || g < IDEAL_GUST) && (c == null || c <= 3) && isDay(f, j);
    }

    // Texto da janela ideal: "16–19h", "Até 19h" (já começou) ou null.
    function windowText(w as Array or Null, now as Number) as String or Null {
        if (w == null) {
            return null;
        }
        var end = Wx.hour(w[1] as Number).format("%02d") + "h";
        if ((w[0] as Number) <= now) {
            return "Até " + end;
        }
        return Wx.hour(w[0] as Number).format("%02d") + "–" + end;
    }

    // MARK: Mar

    function seaClass(cm as Number or Null) as Number {
        if (cm == null) {
            return -1;
        }
        var c = 0;
        while (c < SEA_LIMITS.size() && cm >= SEA_LIMITS[c]) {
            c++;
        }
        return c;
    }

    // MARK: Formatação

    function unit() as String {
        return Settings.knots() ? "kt" : "km/h";
    }

    // 0,1 °C → "14°C" (arredondado).
    function degrees(v as Number or Null) as String {
        return v == null ? Wx.NO_DATA : Wx.whole(v) + "°C";
    }
}
