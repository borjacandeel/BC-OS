import QtQuick
import BCShell

// Interruptor de macOS (Ajustes, hojas de cuentas, Recordatorios…)
Rectangle {
    id: sw
    opacity: dim ? 0.38 : 1       // deshabilitado: atenuado, como macOS
    // Una espera breve (se guarda el cambio) no llega a atenuarlo: evita un parpadeo
    property bool dim: false
    Component.onCompleted: dim = !enabled
    onEnabledChanged: if (enabled) { dimT.stop(); dim = false } else dimT.restart()
    Timer { id: dimT; interval: Theme.tBase; onTriggered: sw.dim = true }
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    property bool on: false
    signal toggled(bool v)
    width: Theme.gg ? 38 : 46; height: Theme.gg ? 22 : 28; radius: height / 2
    color: on ? (Theme.gg ? Theme.accent : "#34C759") : Theme.tone(Qt.rgba(1, 1, 1, 0.22), Qt.rgba(0, 0, 0, 0.12))
    Behavior on color { ColorAnimation { duration: Theme.cFast } }
    // Tirador: al pulsar se estira hacia el centro, como el de macOS
    Rectangle { y: 2; x: sw.on ? sw.width - width - 2 : 2; width: (sw.height - 4) * (swM.pressed ? 1.3 : 1); height: sw.height - 4; radius: height / 2; color: "white"
                Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 1; border.color: Theme.tone(Qt.rgba(0, 0, 0, 0), Qt.rgba(0, 0, 0, 0.15)); visible: border.color.a > 0 }      // encima: con borde propio, el tirador menguaba 1 px al pasar a claro
                Behavior on x { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                Behavior on width { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
    // Brillo breve al activarse (como las casillas y conmutadores de macOS)
    Rectangle { anchors.fill: parent; anchors.margins: -3; radius: height / 2; color: "transparent"; border.width: 3
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45); opacity: 0
                SequentialAnimation on opacity { id: glow; running: false
                    NumberAnimation { to: 1; duration: Theme.tPress } NumberAnimation { to: 0; duration: Theme.tBase; easing: Theme.springSmooth } } }
    onOnChanged: if (on) glow.restart()
    MouseArea { id: swM; anchors.fill: parent; enabled: sw.enabled; onClicked: sw.toggled(!sw.on) }
    // Nombre: el texto de su fila
    readonly property string rowName: { for (let p = parent, i = 0; p && i < 3; p = p.parent, i++) if (typeof p.label === "string" && p.label) return p.label; return "" }
    KeyFocus { role: Accessible.CheckBox; on: sw.on; name: sw.rowName; onPress: sw.toggled(!sw.on) }
}
