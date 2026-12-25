import QtQuick
import BCShell

// Imagen que cambia fundiéndose: la de antes se queda hasta que está lista la nueva (sin hueco ni golpe). Aparece igual.
// La segunda capa no existe hasta el primer cambio, y la que sobra suelta su imagen.
Item {
    id: f
    property string source
    property size px: Qt.size(0, 0)            // tamaño al que se genera (0 = el suyo)
    property int fillMode: Image.Stretch
    property int time: Theme.tBase
    property bool instant: false               // la primera, sin fundido
    readonly property bool ready: a.on || b.on
    property int turn: 0                       // 0 = manda la primera capa; 1 = la segunda
    property string sa: ""
    property string sb: ""
    property size pa
    property size pb
    readonly property Item b: ld.item || none
    QtObject { id: none; property bool on: false }
    onSourceChanged: put()
    onPxChanged: put()
    Component.onCompleted: { pa = px; sa = source }
    function put() {
        if (source === (turn ? sb : sa) && px === (turn ? pb : pa)) return
        const same = !a.on && !(ld.item && ld.item.on)          // aún no se ve nada: se cambia y ya está
        if (same ? turn : !turn) { ld.active = true; pb = px; sb = source; turn = 1 } else { pa = px; sa = source; turn = 0 }
    }
    component Layer: Image {
        id: l
        property bool mine: false              // es la capa que manda
        readonly property bool on: status === Image.Ready && source != ""
        anchors.fill: parent; asynchronous: true; smooth: true; fillMode: f.fillMode
    }
    readonly property bool swapped: turn ? !!ld.item && ld.item.on : a.on      // la nueva ya está: empieza el fundido
    // Debajo se queda la de antes, entera, hasta que la nueva la tapa: así no se transparenta el fondo a mitad
    Layer { id: a; source: f.sa; sourceSize: f.pa; z: f.turn ? 0 : 1; opacity: f.turn ? (gone.running || !f.swapped ? 1 : 0) : on ? 1 : 0
            Behavior on opacity { enabled: !f.instant || ld.active; NumberAnimation { duration: f.time; easing.type: Easing.OutQuad } } }
    Loader { id: ld; anchors.fill: parent; z: f.turn ? 1 : 0; active: false
             sourceComponent: Layer { source: f.sb; sourceSize: f.pb; opacity: f.turn ? (on ? 1 : 0) : (gone.running || !f.swapped ? 1 : 0)
                                      Behavior on opacity { NumberAnimation { duration: f.time; easing.type: Easing.OutQuad } } } }
    onSwappedChanged: if (swapped) gone.restart()
    Timer { id: gone; interval: f.time + 40 }
}
