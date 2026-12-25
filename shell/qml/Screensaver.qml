import QtQuick
import BCShell

// Salvapantallas (como macOS): el fondo de pantalla en movimiento con la hora y la fecha. Lo inicia bc-idle tras los
// minutos de inactividad elegidos en Ajustes ▸ Fondo de pantalla; cualquier tecla o movimiento del ratón lo quita.
Item {
    id: ss
    anchors.fill: parent
    property bool active: false
    signal dismissed()
    opacity: active ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 1200 : 350); easing.type: Easing.InOutQuad } }
    focus: active
    Keys.onPressed: (e) => { ss.dismissed(); e.accepted = true }
    Rectangle { anchors.fill: parent; color: "black" }
    AnimatedWallpaper {
        anchors.fill: parent
        running: ss.active
        source: Settings.wallpaper !== "" ? "file://" + Settings.wallpaper : "file:///usr/share/bc/wallpapers/liquid-abismo.jpg"
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.28) }
            GradientStop { position: 0.4; color: Qt.rgba(0, 0, 0, 0) }
        }
    }
    BigClock {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(ss.height * 0.07)
        scale: Math.min(1, ss.height / 800)
        transformOrigin: Item.Top
    }
    // El movimiento del ratón al aparecer (o un temblor de pocos píxeles) no lo quita
    MouseArea {
        id: sma
        anchors.fill: parent
        hoverEnabled: true
        property point first: Qt.point(-1, -1)
        onPositionChanged: (m) => {
            if (!ss.active) return
            if (first.x < 0) { first = Qt.point(m.x, m.y); return }
            if (Math.hypot(m.x - first.x, m.y - first.y) > 12) ss.dismissed()
        }
        onPressed: ss.dismissed()
        Connections { target: ss; function onActiveChanged() { sma.first = Qt.point(-1, -1) } }
    }
}
