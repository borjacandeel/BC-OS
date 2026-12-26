import QtQuick
import BCShell

// Globo de ayuda de macOS: aparece bajo el control tras 0,7 s con el puntero quieto encima y se funde al salir.
// Uso: Tip { text: qsTr("Vista de iconos") } como hijo del botón (no roba clics).
Item {
    id: tip
    property string text
    property bool below: true
    anchors.fill: parent
    z: 1000
    HoverHandler { id: hh }
    property bool show: false
    Timer { id: wait; interval: 700; onTriggered: tip.show = true }
    Connections { target: hh; function onHoveredChanged() { if (hh.hovered) wait.restart(); else { wait.stop(); tip.show = false } } }
    PointHandler { onActiveChanged: if (active) { wait.stop(); tip.show = false } }   // solo mira: un TapHandler aquí se quedaba el clic del botón
    Rectangle {
        id: bub
        visible: opacity > 0
        opacity: tip.show && tip.text !== "" ? 1 : 0
        Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 140 : 90) } }
        width: Math.ceil(lbl.implicitWidth) + 14; height: Math.ceil(lbl.implicitHeight) + 6; radius: 6
        x: Math.round((tip.width - width) / 2)
        y: tip.below ? tip.height + 6 : -height - 6
        color: Theme.tone(Qt.rgba(0.17, 0.17, 0.19, 0.96), Qt.rgba(0.97, 0.97, 0.98, 0.97))
        border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(0, 0, 0, 0.12))
        Text { id: lbl; anchors.centerIn: parent; text: tip.text; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
    }
}
