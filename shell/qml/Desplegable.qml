import QtQuick
import QtQuick.Window
import BCShell

// Enseña u oculta lo que lleva dentro desplegándolo o plegándolo con suavidad, y arrastra consigo a lo que hay debajo.
//   Desplegable { open: Firewall.on; Section { … } Group { … } }
// Dentro de una Column absorbe también su `spacing`, así que cerrado no deja hueco ni da un salto al desaparecer.
// En un Repeater con Keyed (altas y bajas):   Desplegable { open: !out; arrive: !lista.quiet; … }
Item {
    id: d
    default property alias content: col.data
    property alias spacing: col.spacing
    property bool open: true
    property bool arrive: false         // nace plegado y se abre
    property bool still: false          // cambia sin moverse (mientras se cambia de ficha: still: ficha.running)
    property bool cut: true             // recortar mientras se mueve (no, con piezas sueltas de vidrio: se apagan antes de solaparse)
    property real gap: parent && parent.spacing !== undefined ? parent.spacing : 0
    readonly property bool moving: t > 0 && t < 1
    property bool born: false
    property bool live: false
    property real t: open && (born || !arrive) ? 1 : 0
    Behavior on t { enabled: d.live && !d.still && d.parent !== null && d.parent.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    Component.onCompleted: { live = true; born = true }
    width: parent ? parent.width : 0
    height: Math.round(t * (col.height + gap) - gap)
    visible: t > 0.001
    opacity: cut ? Math.min(1, t * 1.15) : Math.max(0, 1.6 * t - 0.6)
    clip: moving && cut
    enabled: open
    Column { id: col; objectName: "plegable"; width: parent.width; spacing: d.gap }
}
