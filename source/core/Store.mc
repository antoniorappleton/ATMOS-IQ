import Toybox.Application;
import Toybox.Lang;

// Cache persistente (Application.Storage), uma previsão e um estado por fonte. Esquema v2
// (v1 não tinha "WC", "A" e "N": uma cache v1 é ignorada e volta a pedir-se):
//
//   "fc"  Open-Meteo atmosférico (só substituída depois de validada):
//         {"v" 1, "src" "om", "f" pedido (epoch), "t" 1.ª hora (epoch UTC), "s" 3600,
//          "n" número de horas, "l" [lat, lon],
//          "T" temperatura 0,1 °C   "R" precipitação da hora anterior 0,1 mm
//          "P" probabilidade de precipitação %   "W" vento médio km/h
//          "G" rajada km/h   "D" direção de origem do vento °   "B" pressão MSL 0,1 hPa
//          "WC" código do tempo OMM   "A" sensação térmica 0,1 °C   "N" 1 dia / 0 noite}
//   "fm"  Open-Meteo Marine, mesmo cabeçalho ("src" "omm"):
//          "H" altura significativa cm  "HD" direção °  "HP" período 0,1 s
//          "S" ondulação principal cm  "SD" direção °  "SP" período de pico 0,1 s
//          "V" vaga (ondas de vento) cm
//          "S2" ondulação secundária cm  "S2D" direção °  "S2P" período 0,1 s
//          "C" corrente 0,1 km/h  "CD" direção para onde corre °
//          "L" nível do mar (maré + meteorologia) cm  "IB" barómetro invertido cm
//          "TW" temperatura da água 0,1 °C
//   Cada série tem "n" valores; null = valor em falta (nunca zero).
//
//   "st" / "sm"  estado de cada fonte: [última tentativa, último sucesso, último código]
//   "loc" última posição conhecida do relógio: [lat, lon, epoch, origem]  (origem: SRC_*)
(:background, :glance)
module Store {

    const SCHEMA = 2;

    // Fontes.
    const ATM = 0;   // Open-Meteo atmosférico, posição do relógio ou fixa
    const MAR = 1;   // Open-Meteo Marine, ponto marítimo das definições
    const FORECAST_KEYS = ["fc", "fm"];
    const STATUS_KEYS = ["st", "sm"];

    // Origem da posição terrestre.
    const SRC_FIXED = 0;    // definições
    const SRC_GPS = 1;      // última posição do relógio
    const SRC_WEATHER = 2;  // estação do Garmin Weather (vem do telemóvel)

    function forecast(src as Number) as Dictionary or Null {
        var f = Application.Storage.getValue(FORECAST_KEYS[src]);
        if (f instanceof Dictionary && f["v"] == SCHEMA && f["t"] instanceof Number
                && f["n"] instanceof Number) {
            return f;
        }
        return null;
    }

    function saveForecast(src as Number, f as Dictionary) as Void {
        put(FORECAST_KEYS[src], f);
    }

    // Storage.setValue sem fechar a app, o glance ou o serviço: com a memória cheia
    // devolve false e fica o valor que havia (a cache anterior continua a servir).
    function put(key as String, value as Application.PropertyValueType) as Boolean {
        try {
            Application.Storage.setValue(key, value);
            return true;
        } catch (e) {
            return false;
        }
    }

    // [última tentativa, último sucesso, último código] (null se nunca houve).
    function status(src as Number) as Array {
        var s = Application.Storage.getValue(STATUS_KEYS[src]);
        return s instanceof Array && s.size() == 3 ? s : [null, null, null];
    }

    // Uma escrita por pedido: tentativa, sucesso (se houve) e código.
    function saveStatus(src as Number, now as Number, code as Number, ok as Boolean) as Void {
        var s = status(src);
        put(STATUS_KEYS[src], [now, ok ? now : s[1], code]);
    }

    // Posição de cada fonte: terrestre = fixa ou a última guardada pela app;
    // marítima = ponto das definições (null se desligada ou inválida).
    function position(src as Number) as Array or Null {
        if (src == MAR) {
            return Settings.marinePosition();
        }
        var fixed = Settings.fixedPosition();
        if (fixed != null) {
            return fixed;
        }
        var loc = Application.Storage.getValue("loc");
        if (loc instanceof Array && loc.size() >= 2 && loc[0] != null && loc[1] != null) {
            return [loc[0], loc[1]];
        }
        return null;
    }

    // Distância grosseira (soma das diferenças em graus): 0,1 ≈ 10 km.
    function moved(a, b, limit as Float) as Boolean {
        if (!(a instanceof Array) || !(b instanceof Array)) {
            return true;
        }
        return ((a[0] as Float) - (b[0] as Float)).abs() + ((a[1] as Float) - (b[1] as Float)).abs() > limit;
    }

    // É preciso pedir? Sem previsão, previsão mais velha que maxAge,
    // de outro local, ou a acabar nas próximas 6 h.
    function needsUpdate(src as Number, now as Number, pos as Array, maxAge as Number) as Boolean {
        var f = forecast(src);
        if (f == null || !(f["f"] instanceof Number)) {
            return true;
        }
        var last = (f["t"] as Number) + ((f["n"] as Number) - 1) * 3600;
        return now - (f["f"] as Number) >= maxAge || moved(f["l"], pos, 0.1) || last - now < 6 * 3600;
    }

    // Fila de pedidos: [[fonte, posição], …] das fontes ativas que precisam (maxAge 0 = todas).
    // Ordem do caderno (3.2): atmosférico primeiro, depois marítimo.
    function due(now as Number, maxAge as Number) as Array {
        var queue = [];
        for (var src = ATM; src <= MAR; src++) {
            var pos = position(src);
            if (pos != null && (maxAge == 0 || needsUpdate(src, now, pos, maxAge))) {
                queue.add([src, pos]);
            }
        }
        return queue;
    }
}
