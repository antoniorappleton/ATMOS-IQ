import Toybox.Communications;
import Toybox.Lang;

// Provider Open-Meteo Forecast (https://open-meteo.com/en/docs), sem chave,
// uso não comercial. Um pedido = 6 h passadas + 24 h previstas, hora a hora,
// 7 variáveis, horas em epoch UTC. Resposta medida: ~1,8 KB.
//
// Semântica (documentação Open-Meteo):
//   temperature_2m, wind_speed_10m, wind_direction_10m, pressure_msl: valor no instante
//   precipitation: soma da hora ANTERIOR ao instante
//   precipitation_probability: probabilidade na hora anterior
//   wind_gusts_10m: máximo da hora anterior
//   weather_code: código OMM (o mais severo da hora), apparent_temperature: sensação térmica,
//   is_day: 1 de dia, 0 de noite (ícone do tempo e janela ideal)
(:background)
module OpenMeteo {

    const URL = "https://api.open-meteo.com/v1/forecast";
    const PAST_HOURS = 6;
    const AHEAD_HOURS = 24;

    // Nome Open-Meteo, chave na cache, fator de escala.
    const NAMES = ["temperature_2m", "precipitation", "precipitation_probability",
        "wind_speed_10m", "wind_gusts_10m", "wind_direction_10m", "pressure_msl",
        "weather_code", "apparent_temperature", "is_day"];
    const KEYS = ["T", "R", "P", "W", "G", "D", "B", "WC", "A", "N"];
    const SCALES = [10, 10, 1, 1, 1, 1, 10, 1, 10, 1];

    function request(pos as Array, callback as Method) as Void {
        send(URL, pos, NAMES, {"wind_speed_unit" => "kmh"}, callback);
    }

    function parse(data, pos as Array, now as Number) as Dictionary or Null {
        return parseWith(data, pos, now, "om", NAMES, KEYS, SCALES);
    }

    // Pedido horário comum aos dois endpoints Open-Meteo.
    function send(url as String, pos as Array, names as Array, extra as Dictionary, callback as Method) as Void {
        var hourly = names[0] as String;
        for (var i = 1; i < names.size(); i++) {
            hourly += "," + names[i];
        }
        // 3 casas decimais (~100 m): chega para a grelha do modelo e não expõe mais do que isso.
        var params = {
            "latitude" => (pos[0] as Float).format("%.3f"),
            "longitude" => (pos[1] as Float).format("%.3f"),
            "hourly" => hourly,
            "past_hours" => PAST_HOURS,
            "forecast_hours" => AHEAD_HOURS,
            "timeformat" => "unixtime",
            "timezone" => "GMT"
        };
        var keys = extra.keys();
        for (var i = 0; i < keys.size(); i++) {
            params[keys[i]] = extra[keys[i]];
        }
        Communications.makeWebRequest(url, params, {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            }, callback);
    }

    // Resposta horária → previsão normalizada (ver Store.mc), ou null se inválida.
    // Larga cada série bruta logo que é convertida, para poupar memória.
    function parseWith(data, pos as Array, now as Number, src as String, names as Array, keys as Array,
            scales as Array) as Dictionary or Null {
        if (!(data instanceof Dictionary)) {
            return null;
        }
        var hourly = data["hourly"];
        if (!(hourly instanceof Dictionary)) {
            return null;
        }
        var time = hourly["time"];
        if (!(time instanceof Array) || time.size() < 2 || !(time[0] instanceof Number)) {
            return null;
        }
        // Só horas consecutivas: corta na primeira falha da grelha horária.
        var t0 = time[0] as Number;
        var n = 1;
        while (n < time.size() && time[n] instanceof Number && time[n] == t0 + n * 3600) {
            n++;
        }
        if (n < 2) {
            return null;
        }
        hourly["time"] = null;
        var out = {"v" => Store.SCHEMA, "src" => src, "f" => now, "t" => t0, "s" => 3600,
            "n" => n, "l" => [pos[0], pos[1]]};
        var valid = 0;
        for (var k = 0; k < names.size(); k++) {
            var raw = hourly[names[k]];
            hourly[names[k]] = null;
            var series = new [n];
            if (raw instanceof Array) {
                for (var i = 0; i < n && i < raw.size(); i++) {
                    var v = raw[i];
                    if (v instanceof Number || v instanceof Float || v instanceof Double) {
                        series[i] = round(v.toFloat() * (scales[k] as Number));
                        valid++;
                    }
                }
            }
            out[keys[k]] = series;
        }
        // Sem nenhum valor numérico não é uma previsão.
        return valid > 0 ? out : null;
    }

    function round(f as Float) as Number {
        return f >= 0 ? (f + 0.5).toNumber() : (f - 0.5).toNumber();
    }
}
