import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Time;
import Toybox.Weather;

// Posição para as previsões, só em primeiro plano (sem GPS contínuo):
//   1. posição fixa das definições;
//   2. última posição conhecida do relógio (Position.getInfo, não liga o GPS);
//   3. a última guardada em Storage "loc";
//   4. a estação do Garmin Weather (vem do telemóvel).
// Não há posição por omissão: sem nenhuma, a app pede uma leitura única do GPS.
// A posição usada é guardada em "loc" para o serviço em segundo plano.
module Locator {

    // [lat, lon, quando (epoch ou null), origem Store.SRC_*] ou null.
    function resolve() as Array or Null {
        var fixed = Settings.fixedPosition();
        if (fixed != null) {
            return [fixed[0], fixed[1], null, Store.SRC_FIXED];
        }
        var now = Time.now().value();
        var info = Position.getInfo();
        if (info != null && info.position != null && info.accuracy != Position.QUALITY_NOT_AVAILABLE) {
            var d = (info.position as Position.Location).toDegrees();
            if (valid(d)) {
                var when = info.when != null ? (info.when as Time.Moment).value() : now;
                return remember(d[0].toFloat(), d[1].toFloat(), when, Store.SRC_GPS);
            }
        }
        var stored = Application.Storage.getValue("loc");
        if (stored instanceof Array && stored.size() == 4) {
            return stored;
        }
        if (Toybox has :Weather) {
            var c = Weather.getCurrentConditions();
            if (c != null && c.observationLocationPosition != null) {
                var d = (c.observationLocationPosition as Position.Location).toDegrees();
                if (valid(d)) {
                    var when = c.observationTime != null ? (c.observationTime as Time.Moment).value() : now;
                    return remember(d[0].toFloat(), d[1].toFloat(), when, Store.SRC_WEATHER);
                }
            }
        }
        return null;
    }

    function valid(d as Array) as Boolean {
        return d.size() == 2 && d[0] != null && d[1] != null && d[0].abs() <= 90 && d[1].abs() <= 180
            && !(d[0] == 0 && d[1] == 0);
    }

    // Grava só quando muda (>~1 km), muda de origem, ou passou 1 h: poucas escritas.
    function remember(lat as Float, lon as Float, when as Number, src as Number) as Array {
        var loc = [lat, lon, when, src];
        var old = Application.Storage.getValue("loc");
        if (!(old instanceof Array) || old.size() != 4 || old[3] != src || Store.moved(old, loc, 0.01)
                || !(old[2] instanceof Number) || when - (old[2] as Number) > 3600) {
            Application.Storage.setValue("loc", loc);
        }
        return loc;
    }

    function sourceName(src) as String {
        return src == Store.SRC_FIXED ? "FIXA" : src == Store.SRC_GPS ? "GPS" : src == Store.SRC_WEATHER ? "METEO" : "--";
    }
}
