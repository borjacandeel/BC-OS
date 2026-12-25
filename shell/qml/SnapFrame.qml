import QtQuick
import BCShell

// Mosaico al arrastrar (como macOS Sequoia): con el puntero en un borde de la pantalla mientras se arrastra una
// ventana, un marco translúcido muestra dónde quedará (mitad, cuarto o pantalla entera) y se desliza de una zona a
// otra; al soltar, Hyprland coloca la ventana ahí. `origin`: posición de esta pantalla en el escritorio global.
Item {
    id: sf
    anchors.fill: parent
    property point origin: Qt.point(0, 0)
    readonly property rect r: Sway.snapRect
    readonly property bool on: r.width > 0 && r.x + r.width / 2 >= origin.x && r.x + r.width / 2 < origin.x + width
                               && r.y + r.height / 2 >= origin.y && r.y + r.height / 2 < origin.y + height
    // Última zona: se conserva mientras el marco se desvanece
    property rect last: Qt.rect(0, 0, 0, 0)
    onRChanged: if (on) last = Qt.rect(r.x - origin.x, r.y - origin.y, r.width, r.height)
    readonly property bool busy: frame.opacity > 0
    Rectangle {
        id: frame
        x: sf.last.x; y: sf.last.y; width: sf.last.width; height: sf.last.height
        radius: Theme.px(12)
        color: Qt.rgba(1, 1, 1, Theme.mix(0.14, 0.22))
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.55)
        // Al aparecer crece un poco desde su centro; entre zonas se desliza
        opacity: sf.on ? 1 : 0
        scale: sf.on ? 1 : 0.94
        Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 140 : 200); easing: Theme.springSmooth } }
        Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        Behavior on x { enabled: frame.opacity > 0.05; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        Behavior on y { enabled: frame.opacity > 0.05; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        Behavior on width { enabled: frame.opacity > 0.05; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        Behavior on height { enabled: frame.opacity > 0.05; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        // Brillo interior fino, como el resto del cristal
        Rectangle { anchors.fill: parent; anchors.margins: 1; radius: parent.radius - 1; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12) }
    }
}
