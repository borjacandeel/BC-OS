import QtQuick
import BCShell

// Cambiar un contenido por otro sin golpe: lo que había se apaga, se cambia (onSwap) y lo nuevo entra, con un paso corto
// hacia donde se avanza si hay `shift`. Otra petición a mitad de camino sigue desde donde estaba.
//   Swap { id: sw; target: pagina; shift: 20; onSwap: win.drawn = win.page }   …   sw.run(1)      (−1 atrás · 0 sin moverse)
// La opacidad de `target` la lleva esta pieza: no se puede atar a otra cosa.
Item {
    id: sw
    property Item target
    property real shift: 0
    property bool vertical: false
    property bool busy: false           // lo nuevo aún se está creando (Loader asíncrono): entra cuando acabe
    property int dir: 0
    property bool waiting: false
    property bool changing: false       // mientras se cambia: lo que lleve su propia animación (Desplegable.still) va directo
    readonly property bool running: leave.running || enter.running || waiting || changing
    readonly property bool leaving: leave.running       // aún se ve lo de antes
    signal swap()
    visible: false; width: 0; height: 0
    Translate { id: tr }
    readonly property real offset: vertical ? tr.y : tr.x       // por si otra pieza se mueve a la vez
    onTargetChanged: if (target) { tr.x = tr.y = 0; target.transform = [tr] }
    function end() { leave.stop(); enter.stop(); waiting = false; tr.x = tr.y = 0; if (target) target.opacity = 1 }

    // Al crear la ventana (Qt 6.12 ya avisa del primer valor de cada propiedad) no hay nada que apagar: se pone y ya está.
    property bool ready: false
    Component.onCompleted: ready = true
    function run(d) {
        dir = d || 0
        if (!ready || Theme.reduced || !target) { change(); return }
        if (waiting) { changing = true; swap(); changing = false; return }
        enter.stop()
        if (!leave.running) { ms = Theme.tPress; leave.start() }
    }
    function now(d) { if (target) { leave.stop(); enter.stop(); dir = d || 0; target.opacity = 0; change() } }     // cambia ya; solo entra lo nuevo
    function change() { changing = true; swap(); changing = false; if (busy && target) { target.opacity = 0; waiting = true } else come() }
    function come() {
        waiting = false
        if (!ready || !target) { end(); return }
        tr.x = vertical ? 0 : shift * dir; tr.y = vertical ? shift * dir : 0
        if (Theme.reduced) { tr.x = tr.y = 0; target.opacity = 1 } else enter.start()
    }
    onBusyChanged: if (!busy && waiting) come()
    property int ms: 90                 // fija mientras dura: si cambiase a 0 a medias, en Qt 6.12 no acabaría nunca
    ParallelAnimation {
        id: leave
        onFinished: sw.change()
        NumberAnimation { target: sw.target; property: "opacity"; to: 0; duration: sw.ms }
        NumberAnimation { target: tr; property: sw.vertical ? "y" : "x"; to: -sw.shift * sw.dir * 0.6; duration: sw.ms; easing.type: Easing.InQuad }
    }
    ParallelAnimation {
        id: enter
        NumberAnimation { target: sw.target; property: "opacity"; to: 1; duration: Theme.tBase; easing.type: Easing.OutQuad }
        NumberAnimation { target: tr; properties: "x,y"; to: 0; duration: Theme.tSlow; easing: Theme.springSmooth }
    }
}
