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
    property bool sync: false                  // la primera, al momento (pequeñas: la foto del usuario)
    readonly property real cover: Math.max(a.opacity, ld.item ? ld.item.opacity : 0)      // lo que tapa a lo de debajo
    readonly property string cur: turn ? sb : sa
    readonly property bool hold: cur !== "" && (gone.running || !swapped)                 // la de antes sigue debajo
    readonly property bool ready: a.on || (!!ld.item && ld.item.on)
    property int turn: 0                       // 0 = manda la primera capa; 1 = la segunda
    property string sa: ""
    property string sb: ""
    property size pa
    property size pb
    onSourceChanged: put()
    onPxChanged: put()
    Component.onCompleted: { pa = px; sa = source }
    function put() {
        if (source === (turn ? sb : sa) && px === (turn ? pb : pa)) return
        // La que manda aún no ha llegado: se cambia en ella. Si ya está puesta, entra por la otra capa, cuando esa se haya apagado
        // del todo (cambiarle la imagen a medio fundir era un golpe)
        let next = turn
        if (swapped) { const o = turn ? a : ld.item; if (gone.running || (o && o.opacity > 0)) return; next = 1 - turn }
        if (next) { ld.active = true; pb = px; sb = source } else { pa = px; sa = source }
        turn = next
    }
    component Layer: Image {
        id: l
        property bool mine: false              // es la capa que manda
        readonly property bool on: status === Image.Ready && source != ""
        onOpacityChanged: if (opacity === 0) Qt.callLater(f.put)
        anchors.fill: parent; asynchronous: !f.sync || ld.active; smooth: true; fillMode: f.fillMode
    }
    readonly property bool swapped: turn ? !!ld.item && ld.item.on : a.on      // la nueva ya está: empieza el fundido
    // Debajo se queda la de antes, entera, hasta que la nueva la tapa: así no se transparenta el fondo a mitad
    Layer { id: a; source: f.sa; sourceSize: f.pa; z: f.turn ? 0 : 1; opacity: f.turn ? (f.hold ? 1 : 0) : on ? 1 : 0
            Behavior on opacity { enabled: !f.instant || ld.active; NumberAnimation { duration: f.time; easing.type: Easing.OutQuad } } }
    Loader { id: ld; anchors.fill: parent; z: f.turn ? 1 : 0; active: false
             sourceComponent: Layer { source: f.sb; sourceSize: f.pb; opacity: f.turn ? (on ? 1 : 0) : (f.hold ? 1 : 0)
                                      Behavior on opacity { NumberAnimation { duration: f.time; easing.type: Easing.OutQuad } } } }
    onSwappedChanged: if (swapped) gone.restart()
    Timer { id: gone; interval: f.time + 40; onTriggered: f.put() }
}
