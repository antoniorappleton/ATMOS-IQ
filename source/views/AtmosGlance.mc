import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Glance (32 KB): título e idade dos dados, temperatura e vento da hora atual,
// próximo evento de chuva. Só lê a cache; nunca faz pedidos.
(:glance)
class AtmosGlance extends WatchUi.GlanceView {

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var h = dc.getHeight();
        var now = Time.now().value();
        var f = Store.forecast(Store.ATM);
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // Idade dos dados logo a seguir ao título (a janela circular pode tapar a direita).
        // Textos curtos: no Instinct 3 o glance pode ficar à esquerda da janela circular (~100 px).
        var title = "ATMOS";
        if (f != null) {
            title += " " + Wx.age(now - (f["f"] as Number));
        }
        dc.drawText(0, h / 5, Graphics.FONT_XTINY, title, left);

        var main = "SEM DADOS";
        var i = f != null ? Wx.indexAt(f, now) : -1;
        if (f != null && i >= 0) {
            main = Wx.whole(Wx.value(f, "T", i)) + "C " + Wx.cardinal(Wx.value(f, "D", i)) + " "
                + Wx.speed(Wx.value(f, "W", i));
        } else if (f != null) {
            main = "EXPIRADA";
        }
        dc.drawText(0, h / 2, Graphics.FONT_SMALL, main, left);
        if (f != null) {
            dc.drawText(0, h * 4 / 5, Graphics.FONT_XTINY, "CHUVA " + Wx.rainCountdown(f, now), left);
        }
    }
}
