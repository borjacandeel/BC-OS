import QtQuick
import QtQuick.Window
import BCShell

// Portada de una canción o de un disco: la suya si la lleva; si no, un degradado propio de su nombre con una nota.
Item {
    id: ca
    property string path: ""
    property string name: ""
    property real radius: 8
    property bool artist: false
    readonly property real hue: { let h = 0; for (let i = 0; i < name.length; ++i) h = (h * 31 + name.charCodeAt(i)) % 360; return h / 360 }
    // Tamaño al que se genera: espera a que la ventana deje de cambiar de tamaño
    readonly property bool hold: Window.window !== null && Window.window.resizing === true
    property int px: 0
    property int next: 0
    function fit() { if (hold && px > 0) return; const w = Math.ceil(width); if (art.status === Image.Ready && px > 0 && w > 0 && w !== px) next = w; else { px = w; next = 0 } }
    function url(n) { return path === "" || n < 1 ? "" : "image://caratula/" + (artist ? n / 2 : radius).toFixed(1) + "@" + n + "/" + encodeURIComponent(path) }
    Loader { active: ca.next > 0; sourceComponent: Image { visible: false; asynchronous: true; sourceSize: Qt.size(ca.next, ca.next); source: ca.url(ca.next)
                                                           onStatusChanged: if (status === Image.Ready || status === Image.Error) Qt.callLater(ca.swap) } }
    function swap() { if (next > 0) { px = next; next = 0 } }
    onWidthChanged: fit()
    onHoldChanged: fit()
    Component.onCompleted: fit()
    readonly property bool real: art.status === Image.Ready && art.implicitWidth > 1
    // Con `turn`, al cambiar de canción la portada de antes se queda hasta que está la nueva, y se funden
    property bool turn: false
    property string last: ""
    onPathChanged: if (turn && last !== "" && visible && !Theme.reduced) { away.stop(); ghost.source = last; ghost.opacity = 1; if (path === "") away.start() }
    NumberAnimation { id: away; target: ghost; property: "opacity"; to: 0; duration: Theme.tSlow; onFinished: ghost.source = "" }
    RoundGrad { anchors.fill: parent; radius: ca.radius; visible: art.opacity < 1
                from: Qt.hsla(ca.hue, 0.55, 0.55, 1); to: Qt.hsla(ca.hue, 0.6, 0.32, 1)
                Text { anchors.centerIn: parent; text: ca.artist ? ca.name.charAt(0).toUpperCase() : "♪"; color: "white"
                       font.family: Theme.fontFamily; font.pixelSize: Math.max(10, (ca.hold && ca.px > 0 ? ca.px : ca.width) * 0.36); font.weight: Font.Bold } }
    Image { id: art; anchors.fill: parent; asynchronous: true; smooth: !ca.hold; opacity: ca.real ? 1 : 0; visible: opacity > 0
            Behavior on opacity { enabled: ca.real; NumberAnimation { duration: ghost.opacity > 0 ? 0 : Theme.tFast } }
            onStatusChanged: { if (status === Image.Ready) ca.last = source; if ((status === Image.Ready || status === Image.Error) && ghost.opacity > 0) away.start() }
            sourceSize: Qt.size(ca.px, ca.px)
            source: ca.url(ca.px) }
    Image { id: ghost; anchors.fill: parent; opacity: 0; visible: opacity > 0; sourceSize: Qt.size(ca.px, ca.px) }
}
