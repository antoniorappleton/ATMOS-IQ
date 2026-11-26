import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Cálculos e formatação partilhados pela app e pelo glance.
// Todos trabalham sobre a previsão normalizada (Store.mc) e a hora atual,
// por isso as contagens decrescentes andam sem novo pedido.
(:glance)
module Wx {

    const NO_DATA = "--";

    // Limites de intensidade da precipitação, em 0,1 mm por hora (critérios OMM;
    // a calibrar): <0,1 sem chuva, <2,5 fraca, <10 moderada, <50 forte, ≥50 muito forte.
    const RAIN_LIMITS = [1, 25, 100, 500];
    const RAIN_NAMES = ["SEM CHUVA", "FRACA", "MODERADA", "FORTE", "MUITO FORTE"];

    // Tendência da pressão em 3 h, em 0,1 hPa (a calibrar): <1 estável, <3, <6, ≥6.
    const TREND_LIMITS = [10, 30, 60];

    const CARDINALS = ["N", "NE", "E", "SE", "S", "SO", "O", "NO"];

    function last(f as Dictionary) as Number {
        return (f["t"] as Number) + ((f["n"] as Number) - 1) * 3600;
    }

    // Índice da hora mais próxima de t, ou -1 se a previsão não cobre t (±30 min).
    function indexAt(f as Dictionary, t as Number) as Number {
        var t0 = f["t"] as Number;
        if (t < t0 - 1800 || t > last(f) + 1800) {
            return -1;
        }
        var i = (t - t0 + 1800) / 3600;
        var n = f["n"] as Number;
        return i < n ? i : n - 1;
    }

    function value(f as Dictionary, key as String, i as Number) as Number or Null {
        var a = f[key];
        if (i < 0 || !(a instanceof Array) || i >= a.size()) {
            return null;
        }
        return a[i] as Number or Null;
    }

    // Próximo período de chuva (≥0,1 mm numa hora), a partir da hora em curso:
    // [início, fim, máximo em 0,1 mm/h], ou null se não houver na previsão.
    // A hora i cobre (t_i − 1 h, t_i], por isso o início é t_i − 1 h.
    function nextRain(f as Dictionary, now as Number) as Array or Null {
        var r = f["R"];
        if (!(r instanceof Array)) {
            return null;
        }
        var t0 = f["t"] as Number;
        var n = f["n"] as Number;
        var i = now < t0 ? 0 : (now - t0) / 3600 + 1;
        while (i < n && (r[i] == null || (r[i] as Number) < RAIN_LIMITS[0])) {
            i++;
        }
        if (i >= n) {
            return null;
        }
        var peak = 0;
        var j = i;
        while (j < n && r[j] != null && (r[j] as Number) >= RAIN_LIMITS[0]) {
            peak = (r[j] as Number) > peak ? r[j] as Number : peak;
            j++;
        }
        return [t0 + (i - 1) * 3600, t0 + (j - 1) * 3600, peak];
    }

    // Texto do próximo evento de chuva, para o glance e o Overview.
    function rainText(f as Dictionary or Null, now as Number) as String {
        if (f == null) {
            return "SEM DADOS";
        }
        if (indexAt(f, now) < 0) {
            return "PREVISÃO EXPIRADA";
        }
        var rain = nextRain(f, now);
        if (rain == null) {
            return noRainText(f, now);
        }
        if ((rain[0] as Number) <= now) {
            return "CHUVA ATÉ " + hourLabel(rain[1] as Number);
        }
        // Resolução: 1 h.
        var s = (rain[0] as Number) - now;
        if (s < 3600) {
            return "CHUVA EM " + (s / 60) + "M";
        }
        return "CHUVA " + hourLabel(rain[0] as Number) + " EM " + ((s + 1800) / 3600) + "H";
    }

    // "SEM CHUVA PRÓX. 23H": horas de previsão que restam (não confundir com uma hora do dia).
    function noRainText(f as Dictionary, now as Number) as String {
        return "SEM CHUVA PRÓX. " + ((last(f) - now) / 3600) + "H";
    }

    // Linha de prioridade do glance: [texto, urgente]. Urgente = desenhar em caixa branca.
    // Ordem: chuva agora ou em <3 h, chuva mais tarde, pressão a cair depressa, sem chuva.
    function glanceAlert(f as Dictionary, now as Number) as Array {
        var rain = nextRain(f, now);
        if (rain != null) {
            var s = (rain[0] as Number) - now;
            if (s <= 0) {
                return ["CHUVA ATÉ " + hourLabel(rain[1] as Number), true];
            }
            if (s < 3 * 3600) {
                return ["CHUVA EM " + rainCountdown(f, now), true];
            }
            return ["CHUVA ÀS " + hourLabel(rain[0] as Number), false];
        }
        var d = pressureTrend(f, indexAt(f, now));
        if (d != null && d <= -TREND_LIMITS[1]) {
            return ["PRESSÃO A DESCER", true];
        }
        if (d != null && d >= TREND_LIMITS[1]) {
            return ["PRESSÃO A SUBIR", false];
        }
        return [noRainText(f, now), false];
    }

    // Contagem curta até à chuva: "3H", "40M", "JÁ" (prevista nesta hora), "NÃO" (não há
    // na previsão) ou "--" (sem previsão válida). Para a janela circular e o glance.
    function rainCountdown(f as Dictionary or Null, now as Number) as String {
        if (f == null || indexAt(f, now) < 0) {
            return NO_DATA;
        }
        var rain = nextRain(f, now);
        if (rain == null) {
            return "NÃO";
        }
        var s = (rain[0] as Number) - now;
        if (s <= 0) {
            return "JÁ";
        }
        return s < 3600 ? (s / 60) + "M" : ((s + 1800) / 3600) + "H";
    }

    // 0 sem chuva … 4 muito forte; -1 sem dados.
    function rainClass(deciMm as Number or Null) as Number {
        if (deciMm == null) {
            return -1;
        }
        var c = 0;
        while (c < RAIN_LIMITS.size() && deciMm >= RAIN_LIMITS[c]) {
            c++;
        }
        return c;
    }

    // Variação da pressão nas 3 h até à hora i, em 0,1 hPa (null se faltar).
    function pressureTrend(f as Dictionary, i as Number) as Number or Null {
        var now = value(f, "B", i);
        var before = value(f, "B", i - 3);
        return now == null || before == null ? null : now - before;
    }

    function trendName(d as Number or Null) as String {
        if (d == null) {
            return NO_DATA;
        }
        var a = d.abs();
        if (a < TREND_LIMITS[0]) {
            return "ESTÁVEL";
        }
        var up = d > 0;
        if (a < TREND_LIMITS[1]) {
            return up ? "SOBE" : "DESCE";
        }
        if (a < TREND_LIMITS[2]) {
            return up ? "SOBE RÁPIDO" : "DESCE RÁPIDO";
        }
        return up ? "SUBIDA FORTE" : "QUEDA FORTE";
    }

    // MARK: Mar

    // Abaixo deste declive (cm entre a hora anterior e a seguinte) a maré está no estofo.
    const SLACK_CM = 6;

    // Estado da maré na hora i pelo declive do nível do mar: "ENCHE", "VAZA" ou "ESTOFO".
    function tideState(f as Dictionary, i as Number) as String {
        var a = value(f, "L", i - 1);
        var b = value(f, "L", i + 1);
        if (a == null || b == null) {
            a = value(f, "L", i);
            b = value(f, "L", i + 1);
            if (a == null || b == null) {
                a = value(f, "L", i - 1);
                b = value(f, "L", i);
            }
        }
        if (a == null || b == null) {
            return NO_DATA;
        }
        var d = b - a;
        return d.abs() < SLACK_CM ? "ESTOFO" : d > 0 ? "ENCHE" : "VAZA";
    }

    // Próximas preia-mar e baixa-mar depois de t: [[instante, cm, 1 PM / 0 BM], …] (até 2).
    // Extremos locais da série horária; o instante é afinado pela parábola que passa
    // pelos três pontos à volta do extremo (a resolução da série é 1 h).
    function nextTides(f as Dictionary, t as Number) as Array {
        var out = [];
        var l = f["L"];
        if (!(l instanceof Array)) {
            return out;
        }
        var t0 = f["t"] as Number;
        for (var i = 1; i < l.size() - 1 && out.size() < 2; i++) {
            var a = l[i - 1];
            var b = l[i];
            var c = l[i + 1];
            if (a == null || b == null || c == null) {
                continue;
            }
            var high = b >= a && b > c;
            var low = b <= a && b < c;
            if (!high && !low) {
                continue;
            }
            var curv = (a as Number) - 2 * (b as Number) + (c as Number);
            var shift = curv == 0 ? 0 : 1800 * ((a as Number) - (c as Number)) / curv;
            var when = t0 + i * 3600 + shift;
            if (when > t) {
                out.add([when, b, high ? 1 : 0]);
            }
        }
        return out;
    }

    // Texto da próxima maré: "PM 18:40" / "BM 12:05" / "--".
    function tideText(f as Dictionary, t as Number) as String {
        var tides = nextTides(f, t);
        if (tides.size() == 0) {
            return NO_DATA;
        }
        var e = tides[0] as Array;
        return ((e[2] as Number) == 1 ? "PM " : "BM ") + clock(e[0] as Number);
    }

    // cm → metros com uma casa: 187 → "1.9", -112 → "-1.1".
    function metres(cm as Number or Null) as String {
        if (cm == null) {
            return NO_DATA;
        }
        return deci(cm >= 0 ? (cm + 5) / 10 : -((-cm + 5) / 10));
    }

    function clock(t as Number) as String {
        var info = Gregorian.info(new Time.Moment(t), Time.FORMAT_SHORT);
        return (info.hour as Number).format("%02d") + ":" + (info.min as Number).format("%02d");
    }

    function cardinal(deg as Number or Null) as String {
        if (deg == null) {
            return NO_DATA;
        }
        return CARDINALS[((deg % 360) * 10 + 225) / 450 % 8];
    }

    // km/h → unidade escolhida.
    function speed(kmh as Number or Null) as String {
        if (kmh == null) {
            return NO_DATA;
        }
        return (Settings.knots() ? (kmh * 1000 + 926) / 1852 : kmh).toString();
    }

    function speedUnit() as String {
        return Settings.knots() ? "KT" : "KM/H";
    }

    // 0,1 → "13.4" / "-0.5"
    function deci(v as Number or Null) as String {
        if (v == null) {
            return NO_DATA;
        }
        var a = v.abs();
        return (v < 0 ? "-" : "") + (a / 10) + "." + (a % 10);
    }

    // 0,1 → inteiro arredondado, "13"
    function whole(v as Number or Null) as String {
        if (v == null) {
            return NO_DATA;
        }
        return (v >= 0 ? (v + 5) / 10 : -((-v + 5) / 10)).toString();
    }

    function hour(t as Number) as Number {
        return Gregorian.info(new Time.Moment(t), Time.FORMAT_SHORT).hour as Number;
    }

    function hourLabel(t as Number) as String {
        return hour(t).format("%02d") + "H";
    }

    // Idade: "AGORA", "35M", "3H", "2D".
    function age(seconds as Number) as String {
        if (seconds < 60) {
            return "AGORA";
        }
        if (seconds < 3600) {
            return (seconds / 60) + "M";
        }
        if (seconds < 172800) {
            return (seconds / 3600) + "H";
        }
        return (seconds / 86400) + "D";
    }
}
