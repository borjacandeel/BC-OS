import QtQuick
import BCShell

// Texto que cambia sin golpe (Iniciar ↔ Detener, Pausa ↔ Reanudar): el de antes se apaga mientras entra el nuevo, los dos centrados.
Item {
    id: f
    property string text
    property color color: Theme.textPrimary
    property font font
    property real fit: 0                // ancho máximo: la letra encoge para caber (0 = la que toque)
    implicitWidth: Math.max(ta.opacity > 0 ? ta.implicitWidth : 0, tb.opacity > 0 ? tb.implicitWidth : 0); implicitHeight: ta.implicitHeight
    property bool second: false
    property string a: ""
    property string b: ""
    property bool ready: false
    onTextChanged: { if (!ready) return; if (second) { a = text; second = false } else { b = text; second = true } }
    Component.onCompleted: { a = text; ready = true }
    component Side: Text {
        anchors.centerIn: parent; width: f.fit > 0 ? f.fit : implicitWidth; horizontalAlignment: Text.AlignHCenter
        fontSizeMode: f.fit > 0 ? Text.HorizontalFit : Text.FixedSize; minimumPixelSize: 10
        color: f.color; font: f.font; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
    }
    Side { id: ta; text: f.a; opacity: f.second ? 0 : 1 }
    Side { id: tb; text: f.b; opacity: f.second ? 1 : 0 }
}
