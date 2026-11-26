import Toybox.Lang;

// Provider Open-Meteo Marine (https://open-meteo.com/en/docs/marine-weather-api), sem chave.
// Ponto marítimo próprio (definições), cell_selection=sea. Mesma janela que o atmosférico:
// 6 h passadas + 24 h previstas. Resposta medida com 20 variáveis: 4,5 KB; aqui 15.
//
// Fora do pedido do caderno, por medição (38.78, -9.55, 26/11/2026):
//   wave_peak_period       sempre null (unidade "undefined" na resposta)
//   wind_wave_peak_period  1 s com ondas de vento a 0: sem significado
//   wind_wave_direction/period, swell_wave_period (média): não usados no relógio
//
// sea_level_height_msl inclui maré, efeito de barómetro invertido e altura da superfície
// do mar; invert_barometer_height é guardado à parte para distinguir a parte meteorológica.
// Exatidão limitada junto à costa (documentação Open-Meteo): não é tabela de marés oficial.
(:background)
module OpenMeteoMarine {

    const URL = "https://marine-api.open-meteo.com/v1/marine";

    const NAMES = ["wave_height", "wave_direction", "wave_period",
        "swell_wave_height", "swell_wave_direction", "swell_wave_peak_period",
        "wind_wave_height",
        "secondary_swell_wave_height", "secondary_swell_wave_direction", "secondary_swell_wave_period",
        "ocean_current_velocity", "ocean_current_direction",
        "sea_level_height_msl", "invert_barometer_height", "sea_surface_temperature"];
    // Chaves na cache "fm" (ver Store.mc) e escalas: cm, °, 0,1 s, 0,1 km/h, 0,1 °C.
    const KEYS = ["H", "HD", "HP", "S", "SD", "SP", "V", "S2", "S2D", "S2P", "C", "CD", "L", "IB", "TW"];
    const SCALES = [100, 1, 10, 100, 1, 10, 100, 100, 1, 10, 10, 1, 100, 100, 10];

    function request(pos as Array, callback as Method) as Void {
        OpenMeteo.send(URL, pos, NAMES, {"length_unit" => "metric", "cell_selection" => "sea"}, callback);
    }

    function parse(data, pos as Array, now as Number) as Dictionary or Null {
        return OpenMeteo.parseWith(data, pos, now, "omm", NAMES, KEYS, SCALES);
    }
}
