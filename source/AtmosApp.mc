import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Ponto de entrada. Também é carregada pelo serviço em segundo plano e pelo glance,
// por isso tem (:background, :glance); as vistas só existem em primeiro plano.
(:background, :glance)
class AtmosApp extends Application.AppBase {

    private var _view = null;

    function initialize() {
        AppBase.initialize();
    }

    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        Schedule.ensure(false);
        var view = new AtmosView();
        _view = view;
        return [view, new AtmosDelegate(view)];
    }

    // Na lista de glances: também mantém o serviço agendado, sem abrir a app.
    (:glance, :typecheck(disableBackgroundCheck))
    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        Schedule.ensure(false);
        return [new AtmosGlance()];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new AtmosService()];
    }

    // O serviço já gravou a cache em Storage; aqui só se volta a desenhar.
    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function onBackgroundData(data as Application.PersistableType) as Void {
        if (_view != null) {
            (_view as AtmosView).reload();
        }
        WatchUi.requestUpdate();
    }

    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function onSettingsChanged() as Void {
        Schedule.ensure(true);
        if (_view != null) {
            (_view as AtmosView).reload();
        }
        WatchUi.requestUpdate();
    }
}

// Serviço em segundo plano (32 KB): só as fontes cuja cache precisa (sem dados, velha,
// de outro local ou a acabar), uma de cada vez; cada resposta é largada antes da seguinte.
(:background)
class AtmosService extends System.ServiceDelegate {

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        // 10 min de margem, para um evento de 4 h não falhar por segundos.
        var queue = Store.due(Time.now().value(), Settings.intervalSeconds() - 600);
        if (queue.size() == 0) {
            Background.exit(null);
            return;
        }
        new Fetch(queue, method(:onDone)).start();
    }

    function onDone(requests as Number) as Void {
        Background.exit(requests);
    }
}
