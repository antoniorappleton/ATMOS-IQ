import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Glance (32 KB; área de 164 × 61 px no Instinct 3 Solar 45 mm). Só lê a cache; nunca pede.
//
//   ATMOS IQ  11M                 título e idade dos dados (9 px); "!" se velhos
//   13°  O 6 KM/H                 temperatura grande; vento e pressão (13 px), curtos para
//        1021 HPA                 caberem à esquerda da janela circular
//   [ CHUVA EM 2H ]               aviso prioritário (Wx.glanceAlert); em caixa branca se urgente
//
// As fontes do sistema têm 23–27 px de altura: três linhas não cabem em 61 px. Por isso o
// texto usa as fontes pixelizadas da app e só a temperatura usa uma fonte grande do sistema.
(:glance)
class AtmosGlance extends WatchUi.GlanceView {

    private var _small as Graphics.FontType;
    private var _text as Graphics.FontType;

    function initialize() {
        GlanceView.initialize();
        _small = WatchUi.loadResource(Rez.Fonts.F9) as Graphics.FontType;
        _text = WatchUi.loadResource(Rez.Fonts.F13) as Graphics.FontType;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var now = Time.now().value();
        var f = Store.forecast(Store.ATM);
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        var i = f != null ? Wx.indexAt(f, now) : -1;
        var title = "ATMOS IQ";
        if (f != null) {
            var age = now - (f["f"] as Number);
            title += "  " + Wx.age(age) + (i < 0 || age > 2 * Settings.intervalSeconds() ? " !" : "");
        }
        dc.drawText(2, 5, _small, title, left);

        if (f == null || i < 0) {
            dc.drawText(2, h / 2 + 6, _text, f == null ? "SEM DADOS: ABRIR A APP" : "PREVISÃO EXPIRADA", left);
            return;
        }

        // Temperatura grande e, à direita, vento e pressão.
        var temp = Wx.whole(Wx.value(f, "T", i)) + "°";
        dc.drawText(2, 27, Graphics.FONT_MEDIUM, temp, left);
        // Linhas curtas (cabem nos ~100 px à esquerda da janela circular, quando o glance está
        // no topo da lista); a tendência da pressão só aparece no aviso, quando é forte.
        var x = 2 + dc.getTextWidthInPixels(temp, Graphics.FONT_MEDIUM) + 6;
        var wind = Wx.cardinal(Wx.value(f, "D", i)) + " " + Wx.speed(Wx.value(f, "W", i));
        dc.drawText(x, 20, _text, wind, left);
        dc.drawText(x + dc.getTextWidthInPixels(wind, _text) + 3, 21, _small, Wx.speedUnit(), left);
        var p = Wx.value(f, "B", i);
        dc.drawText(x, 34, _text, (p == null ? Wx.NO_DATA : Wx.whole(p)) + " HPA", left);

        // Aviso prioritário.
        var alert = Wx.glanceAlert(f, now);
        var text = alert[0] as String;
        var y = h - 8;
        if (alert[1] == true) {
            var tw = dc.getTextWidthInPixels(text, _text) + 8;
            var th = 15;
            dc.fillRoundedRectangle(2, y - th / 2, tw < w ? tw : w, th, 3);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.drawText(6, y, _text, text, left);
        } else {
            dc.drawText(2, y, _text, text, left);
        }
    }
}
