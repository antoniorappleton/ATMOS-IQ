import Toybox.Lang;
import Toybox.Test;

// Testes da leitura dos 4 ecrãs principais (Insight.mc). Correr: tools/test.sh

// 12 horas calmas a partir de T0: seco, rajada 20 km/h, céu limpo, de dia, pressão estável.
function calm() as Dictionary {
    return {"v" => 2, "src" => "om", "f" => T0, "t" => T0, "s" => 3600, "n" => 12, "l" => [38.7, -9.1],
        "T" => [150, 152, 155, 158, 160, 161, 160, 158, 155, 150, 146, 142],
        "R" => [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        "P" => [0, 0, 0, 0, 0, 5, 5, 5, 5, 5, 5, 5],
        "G" => [20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20],
        "WC" => [0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 3],
        "N" => [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
        "B" => [10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200, 10200]};
}

function setAt(f as Dictionary, key as String, i as Number, v as Number) as Void {
    var a = f[key] as Array;
    a[i] = v;
}

(:test)
function testWeatherGlyph(logger as Logger) as Boolean {
    Test.assertEqual(Insight.weatherGlyph(0, true), "a");
    Test.assertEqual(Insight.weatherGlyph(0, false), "b");
    Test.assertEqual(Insight.weatherGlyph(2, true), "c");
    Test.assertEqual(Insight.weatherGlyph(3, true), "e");
    Test.assertEqual(Insight.weatherGlyph(45, true), "f");
    Test.assertEqual(Insight.weatherGlyph(53, true), "g");
    Test.assertEqual(Insight.weatherGlyph(63, true), "h");
    Test.assertEqual(Insight.weatherGlyph(65, true), "i");
    Test.assertEqual(Insight.weatherGlyph(81, true), "h");
    Test.assertEqual(Insight.weatherGlyph(73, true), "j");
    Test.assertEqual(Insight.weatherGlyph(96, true), "k");
    Test.assertEqual(Insight.weatherGlyph(null, true), "e");
    return true;
}

(:test)
function testNoHazards(logger as Logger) as Boolean {
    var list = Insight.hazards(calm(), null, T0 + 60);
    Test.assertEqual(list.size(), 0);
    Test.assertEqual(Insight.verdict(list), 0);
    Test.assertEqual((Insight.title(list, calm()) as Array)[1], "ALERTAS");
    Test.assertEqual((Insight.verdictPill(list) as Array)[2], "favoráveis");
    Test.assertEqual(Insight.hazardGlyph(null), "C");
    return true;
}

(:test)
function testWindAttention(logger as Logger) as Boolean {
    var f = calm();
    setAt(f, "G", 3, 45);   // hora (T0+2h, T0+3h]
    var list = Insight.hazards(f, null, T0 + 60);
    Test.assertEqual(list.size(), 1);
    var p = Insight.primary(list) as Array;
    Test.assertEqual(p[0], Insight.H_WIND);
    Test.assertEqual(p[1], 1);
    Test.assertEqual(p[2], T0 + 2 * 3600);
    Test.assertEqual((Insight.title(list, f) as Array)[0], "VENTO");
    Test.assertEqual((Insight.advice(p) as Array)[1], "Evitar zonas");
    Test.assertEqual((Insight.verdictPill(list) as Array)[2], "vento");
    return true;
}

(:test)
function testDeteriorating(logger as Logger) as Boolean {
    var f = calm();
    setAt(f, "G", 4, 65);    // adverso
    setAt(f, "R", 2, 120);   // 12 mm/h: forte, adverso, começa já em T0+1h
    var list = Insight.hazards(f, null, T0 + 60);
    Test.assertEqual(list.size(), 2);
    Test.assertEqual(Insight.verdict(list), 2);
    // Empate no nível: o vento tem prioridade sobre a chuva.
    Test.assertEqual((Insight.primary(list) as Array)[0], Insight.H_WIND);
    Test.assertEqual((Insight.title(list, f) as Array)[1], "DETERIORAR");
    Test.assertEqual(Insight.onset(list), T0 + 3600);
    return true;
}

(:test)
function testStormAndPressure(logger as Logger) as Boolean {
    var f = calm();
    setAt(f, "WC", 5, 95);
    var list = Insight.hazards(f, null, T0 + 60);
    var p = Insight.primary(list) as Array;
    Test.assertEqual(p[0], Insight.H_STORM);
    Test.assertEqual(Insight.hazardGlyph(p), "T");
    Test.assertEqual((Insight.title(list, f) as Array)[0], "TROVOADA");

    f = calm();
    f["B"] = [10200, 10190, 10180, 10165, 10150, 10135, 10120, 10110, 10100, 10100, 10100, 10100];
    list = Insight.hazards(f, null, T0 + 60);
    p = Insight.primary(list) as Array;
    Test.assertEqual(p[0], Insight.H_PRESSURE);   // −4 hPa em 3 h: atenção
    Test.assertEqual(p[1], 1);
    Test.assertEqual((Insight.title(list, f) as Array)[0], "PRESSÃO");
    return true;
}

(:test)
function testSeaHazard(logger as Logger) as Boolean {
    var m = {"t" => T0, "n" => 4, "H" => [180, 220, 260, 300]};
    var list = Insight.hazards(calm(), m, T0 + 60);
    var p = Insight.primary(list) as Array;
    Test.assertEqual(p[0], Insight.H_SEA);
    Test.assertEqual(p[2], T0 + 2 * 3600);
    Test.assertEqual(Insight.seaClass(0), 0);
    Test.assertEqual(Insight.seaClass(49), 1);
    Test.assertEqual(Insight.seaClass(180), 3);
    Test.assertEqual(Insight.SEA_NAMES[Insight.seaClass(300)], "Mar muito agitado");
    Test.assertEqual(Insight.seaClass(null), -1);
    return true;
}

(:test)
function testIdealWindow(logger as Logger) as Boolean {
    var f = calm();
    setAt(f, "R", 5, 5);     // chuva na hora (T0+4h, T0+5h]
    // Céu limpo a encoberto não conta como mau; noite a partir de T0+9h.
    f["N"] = [1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0];
    var w = Insight.idealWindow(f, T0 + 60) as Array;
    // Dois períodos de 4 h (T0–T0+4h e T0+5h–T0+9h): fica o primeiro.
    Test.assertEqual(w[0], T0);
    Test.assertEqual(w[1], T0 + 4 * 3600);
    Test.assertEqual(Insight.windowText(w, T0 + 60), "Até " + Wx.hour(T0 + 4 * 3600).format("%02d") + "h");
    Test.assertEqual(Insight.windowText(w, T0 - 3600),
        Wx.hour(T0).format("%02d") + "–" + Wx.hour(T0 + 4 * 3600).format("%02d") + "h");

    // Rajadas fortes o dia todo: não há janela.
    f = calm();
    f["G"] = [50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50];
    Test.assert(Insight.idealWindow(f, T0 + 60) == null);
    Test.assert(Insight.windowText(null, T0) == null);
    return true;
}

(:test)
function testSpanAndDegrees(logger as Logger) as Boolean {
    var s = Insight.span(calm(), "T", 0, 6) as Array;
    Test.assertEqual(s[0], 150);
    Test.assertEqual(s[1], 161);
    Test.assert(Insight.span(calm(), "X", 0, 6) == null);
    Test.assertEqual(Insight.degrees(146), "15°C");
    Test.assertEqual(Insight.degrees(-46), "-5°C");
    return true;
}
