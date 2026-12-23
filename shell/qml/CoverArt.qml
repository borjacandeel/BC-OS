import QtQuick
import BCShell

// Portada de una canción o de un disco: la suya si la lleva; si no, un degradado propio de su nombre con una nota.
Item {
    id: ca
    property string path: ""
    property string name: ""
    property real radius: 8
    property bool artist: false
    readonly property real hue: { let h = 0; for (let i = 0; i < name.length; ++i) h = (h * 31 + name.charCodeAt(i)) % 360; return h / 360 }
    readonly property bool real: art.status === Image.Ready && art.implicitWidth > 1
    RoundGrad { anchors.fill: parent; radius: ca.radius; visible: !ca.real
                from: Qt.hsla(ca.hue, 0.55, 0.55, 1); to: Qt.hsla(ca.hue, 0.6, 0.32, 1)
                Text { anchors.centerIn: parent; text: ca.artist ? ca.name.charAt(0).toUpperCase() : "♪"; color: "white"
                       font.family: Theme.fontFamily; font.pixelSize: Math.max(10, ca.width * 0.36); font.weight: Font.Bold } }
    Image { id: art; anchors.fill: parent; asynchronous: true; smooth: true; visible: ca.real
            sourceSize: Qt.size(Math.ceil(ca.width), Math.ceil(ca.height))
            source: ca.path === "" || ca.width < 1 ? "" : "image://caratula/" + ca.radius.toFixed(1) + "@" + Math.ceil(ca.width) + "/" + encodeURIComponent(ca.path) }
}
