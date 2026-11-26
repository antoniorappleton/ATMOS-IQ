import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;

// Definições da app (app Connect IQ do telemóvel → ATMOS IQ → Definições).
// Usadas pelo serviço em segundo plano, pelo glance e pela app.
(:background, :glance)
module Settings {

    // Segundos entre atualizações automáticas (2, 4 ou 6 h; 4 h por omissão = modo ECO).
    function intervalSeconds() as Number {
        var h = Application.Properties.getValue("Interval");
        if (!(h instanceof Number) || (h != 2 && h != 4 && h != 6)) {
            h = 4;
        }
        return h * 3600;
    }

    // true: vento em nós; false: km/h.
    function knots() as Boolean {
        return Application.Properties.getValue("SpeedUnit") == 1;
    }

    // Posição fixa [lat, lon] das definições, ou null se vazia ou inválida.
    // Aceita vírgula ou ponto decimal ("38,72" ou "38.72").
    function fixedPosition() as Array or Null {
        var lat = coord(Application.Properties.getValue("Lat"));
        var lon = coord(Application.Properties.getValue("Lon"));
        if (lat != null && lon != null && lat.abs() <= 90 && lon.abs() <= 180) {
            return [lat, lon];
        }
        return null;
    }

    // Ponto marítimo [lat, lon] (MarineLat/MarineLon), ou null se o perfil marítimo
    // estiver desligado ou o ponto for inválido. Independente da posição terrestre.
    function marinePosition() as Array or Null {
        if (Application.Properties.getValue("Marine") == false) {
            return null;
        }
        var lat = coord(Application.Properties.getValue("MarineLat"));
        var lon = coord(Application.Properties.getValue("MarineLon"));
        if (lat != null && lon != null && lat.abs() <= 90 && lon.abs() <= 180) {
            return [lat, lon];
        }
        return null;
    }

    function coord(s) as Float or Null {
        if (!(s instanceof String) || s.length() == 0) {
            return null;
        }
        var chars = s.toCharArray();
        var clean = "";
        for (var i = 0; i < chars.size(); i++) {
            if (chars[i] != ' ') {
                clean += chars[i] == ',' ? "." : chars[i].toString();
            }
        }
        return clean.toFloat();
    }
}

// Agendamento do serviço em segundo plano. Chamado pela app e pelo glance
// (não pelo serviço), por isso o serviço continua mesmo sem abrir a app.
(:glance)
module Schedule {

    function ensure(force as Boolean) as Void {
        var every = Settings.intervalSeconds();
        var current = Background.getTemporalEventRegisteredTime();
        if (force || !(current instanceof Time.Duration) || current.value() != every) {
            Background.registerForTemporalEvent(new Time.Duration(every));
        }
    }
}
