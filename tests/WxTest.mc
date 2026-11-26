import Toybox.Lang;
import Toybox.Test;

// Testes unitários (Toybox.Test). Só entram em compilações com --unit-test.
// Correr: tools/test.sh

const T0 = 1795680000; // hora certa UTC

// Previsão de teste com 12 horas a partir de T0.
function fixture(rain as Array) as Dictionary {
    return {"v" => 1, "src" => "om", "f" => T0, "t" => T0, "s" => 3600, "n" => 12, "l" => [38.7, -9.1],
        "T" => [170, 172, 168, 160, 150, 140, 130, 120, 110, 100, 95, 90],
        "R" => rain,
        "B" => [10200, 10190, 10180, 10170, 10150, 10120, 10080, 10040, 10000, 9980, 9970, 9970]};
}

(:test)
function testParseValid(logger as Logger) as Boolean {
    var data = {"hourly" => {
        "time" => [T0, T0 + 3600, T0 + 7200],
        "temperature_2m" => [17.44, -0.35, 16],
        "precipitation" => [0.0, 1.2, null],
        "precipitation_probability" => [0, 40, 80],
        "wind_speed_10m" => [24.6, 27.0, 30.4],
        "wind_gusts_10m" => [35.0, 40.0, 42.0],
        "wind_direction_10m" => [315, 320, 330],
        "pressure_msl" => [1011.2, 1010.0, 1008.8]}};
    var f = OpenMeteo.parse(data, [38.72, -9.14], T0) as Dictionary;
    Test.assertEqual(f["n"], 3);
    Test.assertEqual(f["t"], T0);
    var t = f["T"] as Array;
    Test.assertEqual(t[0], 174);
    Test.assertEqual(t[1], -4);   // −0,35 °C arredonda para −0,4
    Test.assertEqual(t[2], 160);  // inteiro JSON aceite
    var r = f["R"] as Array;
    Test.assertEqual(r[1], 12);
    Test.assert(r[2] == null); // em falta fica null, nunca zero
    Test.assertEqual((f["B"] as Array)[2], 10088);
    return true;
}

(:test)
function testParseCutsAtGap(logger as Logger) as Boolean {
    var data = {"hourly" => {"time" => [T0, T0 + 3600, T0 + 10800], "temperature_2m" => [1, 2, 3]}};
    var f = OpenMeteo.parse(data, [0.5, 0.5], T0) as Dictionary;
    Test.assertEqual(f["n"], 2);
    Test.assert((f["R"] as Array)[0] == null); // variável ausente na resposta
    return true;
}

(:test)
function testParseRejectsInvalid(logger as Logger) as Boolean {
    Test.assert(OpenMeteo.parse(null, [0, 0], T0) == null);
    Test.assert(OpenMeteo.parse("erro", [0, 0], T0) == null);
    Test.assert(OpenMeteo.parse({"hourly" => {"time" => [T0]}}, [0, 0], T0) == null);
    // Grelha válida mas sem nenhum valor numérico.
    Test.assert(OpenMeteo.parse({"hourly" => {"time" => [T0, T0 + 3600]}}, [0, 0], T0) == null);
    return true;
}

(:test)
function testNextRainLater(logger as Logger) as Boolean {
    var f = fixture([0, 0, 0, 0, 0, 3, 30, 120, 0, 0, 0, 0]);
    var now = T0 + 1800; // 00:30 → a hora 5 cobre 04:00–05:00
    var rain = Wx.nextRain(f, now) as Array;
    Test.assertEqual(rain[0], T0 + 4 * 3600);
    Test.assertEqual(rain[1], T0 + 7 * 3600);
    Test.assertEqual(rain[2], 120);
    Test.assertEqual(Wx.rainCountdown(f, now), "4H");
    return true;
}

(:test)
function testNextRainNow(logger as Logger) as Boolean {
    var f = fixture([0, 5, 5, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    var now = T0 + 600; // hora 1 cobre 00:00–01:00: está a chover agora
    Test.assertEqual(Wx.rainCountdown(f, now), "JÁ");
    return true;
}

(:test)
function testNoRainAndExpired(logger as Logger) as Boolean {
    var f = fixture([0, 0, null, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    Test.assert(Wx.nextRain(f, T0) == null);
    Test.assertEqual(Wx.rainCountdown(f, T0), "NÃO");
    Test.assertEqual(Wx.rainCountdown(f, T0 + 13 * 3600), "--"); // fora da previsão
    Test.assertEqual(Wx.rainCountdown(null, T0), "--");
    return true;
}

(:test)
function testIndexAt(logger as Logger) as Boolean {
    var f = fixture([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    Test.assertEqual(Wx.indexAt(f, T0 - 1801), -1);
    Test.assertEqual(Wx.indexAt(f, T0 - 1800), 0);
    Test.assertEqual(Wx.indexAt(f, T0 + 1799), 0);
    Test.assertEqual(Wx.indexAt(f, T0 + 1800), 1);
    Test.assertEqual(Wx.indexAt(f, T0 + 11 * 3600 + 1800), 11);
    Test.assertEqual(Wx.indexAt(f, T0 + 11 * 3600 + 1801), -1);
    return true;
}

(:test)
function testRainClass(logger as Logger) as Boolean {
    Test.assertEqual(Wx.rainClass(null), -1);
    Test.assertEqual(Wx.rainClass(0), 0);
    Test.assertEqual(Wx.rainClass(1), 1);
    Test.assertEqual(Wx.rainClass(24), 1);
    Test.assertEqual(Wx.rainClass(25), 2);
    Test.assertEqual(Wx.rainClass(100), 3);
    Test.assertEqual(Wx.rainClass(500), 4);
    return true;
}

(:test)
function testPressureTrend(logger as Logger) as Boolean {
    var f = fixture([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    Test.assert(Wx.pressureTrend(f, 2) == null);      // sem 3 h anteriores
    Test.assertEqual(Wx.pressureTrend(f, 3), -30);       // 1020,0 → 1017,0
    Test.assertEqual(Wx.trendName(-30), "DESCE RÁPIDO");
    Test.assertEqual(Wx.pressureTrend(f, 7), -110);
    Test.assertEqual(Wx.trendName(-110), "QUEDA FORTE");
    Test.assertEqual(Wx.trendName(9), "ESTÁVEL");
    Test.assertEqual(Wx.trendName(15), "SOBE");
    return true;
}

(:test)
function testFormatting(logger as Logger) as Boolean {
    Test.assertEqual(Wx.cardinal(0), "N");
    Test.assertEqual(Wx.cardinal(22), "N");
    Test.assertEqual(Wx.cardinal(23), "NE");
    Test.assertEqual(Wx.cardinal(315), "NO");
    Test.assertEqual(Wx.cardinal(360), "N");
    Test.assertEqual(Wx.deci(-5), "-0.5");
    Test.assertEqual(Wx.deci(174), "17.4");
    Test.assertEqual(Wx.whole(174), "17");
    Test.assertEqual(Wx.whole(175), "18");
    Test.assertEqual(Wx.whole(-15), "-2");
    Test.assertEqual(Wx.age(30), "AGORA");
    Test.assertEqual(Wx.age(2100), "35M");
    Test.assertEqual(Wx.age(3 * 3600), "3H");
    return true;
}

// MARK: Mar (V0.2)

(:test)
function testMarineParse(logger as Logger) as Boolean {
    var data = {"hourly" => {
        "time" => [T0, T0 + 3600],
        "wave_height" => [2.1, 2.06],
        "swell_wave_peak_period" => [11.15, 10.15],
        "sea_level_height_msl" => [-1.9, -0.42],
        "ocean_current_velocity" => [0.6, 0.4],
        "sea_surface_temperature" => [17.6, null],
        "wave_peak_period" => [null, null]}};
    var m = OpenMeteoMarine.parse(data, [38.78, -9.55], T0) as Dictionary;
    Test.assertEqual(m["src"], "omm");
    Test.assertEqual((m["H"] as Array)[1], 206);    // cm
    Test.assertEqual((m["SP"] as Array)[0], 112);   // 11,15 s → 0,1 s (arredonda)
    Test.assertEqual((m["L"] as Array)[0], -190);
    Test.assertEqual((m["C"] as Array)[1], 4);      // 0,1 km/h
    Test.assert((m["TW"] as Array)[1] == null);
    Test.assert((m["S2"] as Array)[0] == null);     // variável não enviada
    return true;
}

// Maré sinusoidal (período ~12 h): PM na hora 3, BM na hora 9.
function tideFixture() as Dictionary {
    return {"v" => 1, "t" => T0, "n" => 13, "f" => T0,
        "L" => [0, 100, 173, 200, 173, 100, 0, -100, -173, -200, -173, -100, 0]};
}

(:test)
function testTideExtremes(logger as Logger) as Boolean {
    var m = tideFixture();
    var tides = Wx.nextTides(m, T0);
    Test.assertEqual(tides.size(), 2);
    var pm = tides[0] as Array;
    Test.assertEqual(pm[2], 1);
    Test.assertEqual(pm[0], T0 + 3 * 3600);         // simétrico: sem desvio
    Test.assertEqual(pm[1], 200);
    var bm = tides[1] as Array;
    Test.assertEqual(bm[2], 0);
    Test.assertEqual(bm[0], T0 + 9 * 3600);
    // Depois da PM só resta a BM.
    Test.assertEqual(Wx.nextTides(m, T0 + 4 * 3600).size(), 1);
    return true;
}

(:test)
function testTideShiftAndState(logger as Logger) as Boolean {
    // Extremo assimétrico: a parábola puxa o instante para o lado do ponto mais alto.
    var m = {"v" => 1, "t" => T0, "n" => 4, "f" => T0, "L" => [100, 190, 180, 50]};
    var pm = Wx.nextTides(m, T0)[0] as Array;
    Test.assert((pm[0] as Number) > T0 + 3600 && (pm[0] as Number) < T0 + 2 * 3600);
    var s = tideFixture();
    Test.assertEqual(Wx.tideState(s, 1), "ENCHE");
    Test.assertEqual(Wx.tideState(s, 3), "ESTOFO");
    Test.assertEqual(Wx.tideState(s, 6), "VAZA");
    Test.assertEqual(Wx.metres(-112), "-1.1");
    Test.assertEqual(Wx.metres(206), "2.1");
    return true;
}

(:test)
function testGraphAtOutside(logger as Logger) as Boolean {
    var a = [1, 2, 3];
    Test.assert(Graph.at(a, -1) == null);
    Test.assert(Graph.at(a, 3) == null);
    Test.assertEqual(Graph.at(a, 2), 3);
    return true;
}

// MARK: Glance (V0.3)

(:test)
function testGlanceAlertPriorities(logger as Logger) as Boolean {
    // Chuva daqui a ~1 h: urgente.
    var a = Wx.glanceAlert(fixture([0, 0, 5, 5, 0, 0, 0, 0, 0, 0, 0, 0]), T0 + 1800);
    Test.assertEqual(a[0], "CHUVA EM 30M");
    Test.assertEqual(a[1], true);
    // Chuva só daqui a ~8 h: informativo, com a hora.
    a = Wx.glanceAlert(fixture([0, 0, 0, 0, 0, 0, 0, 0, 0, 5, 0, 0]), T0 + 1800);
    Test.assert((a[0] as String).find("CHUVA ÀS") == 0);
    Test.assertEqual(a[1], false);
    // Sem chuva e pressão a cair 3 hPa em 3 h (hora 4 da fixture: 1015,0 vs 1018,0): urgente.
    a = Wx.glanceAlert(fixture([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), T0 + 4 * 3600);
    Test.assertEqual(a[0], "PRESSÃO A DESCER");
    Test.assertEqual(a[1], true);
    // Sem chuva e pressão estável: horas de previsão que restam.
    var f = fixture([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    f["B"] = [10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200];
    a = Wx.glanceAlert(f, T0 + 3600);
    Test.assertEqual(a[0], "SEM CHUVA PRÓX. 10H");
    Test.assertEqual(a[1], false);
    return true;
}
