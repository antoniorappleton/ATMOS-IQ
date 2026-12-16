import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Fila sequencial de pedidos, igual em primeiro plano e em segundo plano (caderno 3.2):
// um pedido de cada vez; cada resposta é validada, gravada na cache da sua fonte (só se
// for válida) com o seu estado, e largada antes do pedido seguinte. A falha de uma fonte
// não impede as outras. No fim avisa quem pediu com o número de pedidos feitos.
//
// Códigos do Garmin Connect mais comuns: -104 sem ligação ao telemóvel,
// -2 / -300 tempo esgotado, -402 / -403 resposta grande demais / sem memória;
// -1 = resposta 200 inválida.
(:background)
class Fetch {

    private var _queue as Array;   // [[fonte, posição], …] (Store.due)
    private var _index as Number = 0;
    private var _done as Method;

    function initialize(queue as Array, done as Method) {
        _queue = queue;
        _done = done;
    }

    function start() as Void {
        next();
    }

    // Fonte do pedido em curso (ou -1 se acabou), para o API Monitor.
    function current() as Number {
        return _index < _queue.size() ? (_queue[_index] as Array)[0] as Number : -1;
    }

    private function next() as Void {
        if (_index >= _queue.size()) {
            _done.invoke(_queue.size());
            return;
        }
        var item = _queue[_index] as Array;
        if (item[0] == Store.MAR) {
            OpenMeteoMarine.request(item[1] as Array, method(:onResponse));
        } else {
            OpenMeteo.request(item[1] as Array, method(:onResponse));
        }
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        var item = _queue[_index] as Array;
        var src = item[0] as Number;
        var pos = item[1] as Array;
        var now = Time.now().value();
        var f = null;
        if (code == 200) {
            f = src == Store.MAR ? OpenMeteoMarine.parse(data, pos, now) : OpenMeteo.parse(data, pos, now);
        }
        data = null;
        if (code == 200 && f == null) {
            code = -1;
        }
        if (f != null) {
            Store.saveForecast(src, f);
        }
        Store.saveStatus(src, now, code, f != null);
        var stats = System.getSystemStats();
        System.println("ATMOS " + (src == Store.MAR ? "omm" : "om") + " code=" + code + " mem="
            + stats.usedMemory + "/" + stats.totalMemory);
        f = null;
        _index++;
        if (code == -104) {
            // Sem ligação ao telemóvel: os pedidos seguintes falhariam da mesma forma.
            // Ficam marcados com o mesmo código, sem gastar tempo nem bateria a tentar.
            while (_index < _queue.size()) {
                Store.saveStatus((_queue[_index] as Array)[0] as Number, now, code, false);
                _index++;
            }
        }
        next();
    }
}
