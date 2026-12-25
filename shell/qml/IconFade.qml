import QtQuick
import BCShell

// Icono que cambia sin golpe (reproducir ↔ pausa, vista elegida…): el de antes se encoge y se apaga mientras entra el nuevo.
Item {
    id: f
    property string name
    property color color: Theme.paper
    property real size: 24
    property bool now: false
    width: size; height: size
    property bool second: false
    property string a: ""
    property string b: ""
    property bool ready: false
    onNameChanged: { if (!ready) return; if (second) { a = name; second = false } else { b = name; second = true } }
    Component.onCompleted: { a = name; ready = true }
    Icon { now: f.now; name: f.a; size: f.size; color: f.color; opacity: f.second ? 0 : 1; visible: opacity > 0; scale: 0.7 + 0.3 * opacity; Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } } }
    Icon { now: f.now; name: f.b; size: f.size; color: f.color; opacity: f.second ? 1 : 0; visible: opacity > 0; scale: 0.7 + 0.3 * opacity; Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } } }
}
