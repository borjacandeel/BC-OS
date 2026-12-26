import QtQuick
import BCShell

// Aviso de macOS con varias salidas, una debajo de otra (la primera, la destacada). Esc o «Cancelar» lo cierran sin hacer nada.
//   AskSheet { id: ask; anchors.fill: parent }   …   ask.ask(título, texto, [{ k, t, danger }], (k) => …)
Item {
    id: s
    property bool open: false
    property real topInset: 0
    property string title: ""
    property string text: ""
    property var options: []
    property var cb: null
    property var no: null
    function ask(t, x, o, f, cancelled) { title = t; text = x; options = o; cb = f; no = cancelled || null; open = true; forceActiveFocus() }
    function pick(k) { if (!open) return; const f = k === "" ? no : cb; open = false; if (f) f(k) }
    anchors.fill: parent; z: 950
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
    Keys.onPressed: (e) => { if (e.isAutoRepeat) {} else if (e.key === Qt.Key_Escape) pick(""); else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) pick(options[0].k); e.accepted = true }
    SheetScrim { anchors.fill: parent; anchors.topMargin: -s.topInset; level: 0.35 }
    MouseArea { anchors.fill: parent; hoverEnabled: true; enabled: s.open; onWheel: (w) => w.accepted = true }
    Rectangle {
        width: 270; height: Math.ceil(col.height) + 36; radius: Theme.sheetRadius; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round((parent.height - s.topInset - height) * 0.38)
        color: Qt.rgba(Theme.windowBg.r, Theme.windowBg.g, Theme.windowBg.b, 1); border.width: 1; border.color: Theme.hairline
        scale: s.open ? 1 : 0.94
        Behavior on scale { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 260 : 140); easing: bh1.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
        Column {
            id: col
            x: 18; y: 18; width: parent.width - 36; spacing: 8
            Text { width: parent.width; wrapMode: Text.WordWrap; text: s.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
            Text { visible: s.text !== ""; width: parent.width; wrapMode: Text.WordWrap; text: s.text; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; bottomPadding: 4 }
            Repeater {
                model: s.options.length && s.options[0].k === "ok" ? s.options : s.options.concat([{ k: "", t: qsTr("Cancelar") }])     // «ok»: solo informa
                Rectangle {
                    id: b
                    required property var modelData
                    required property int index
                    readonly property bool main: index === 0 && !modelData.danger
                    width: col.width; height: 28; radius: 14
                    color: main ? (bm.pressed ? Theme.accentSelected : Theme.accent) : bm.pressed ? Theme.fillPressed : bm.containsMouse ? Theme.fillHover : Theme.tone(Qt.rgba(1, 1, 1, 0.12), Qt.rgba(0, 0, 0, 0.06))
                    Behavior on color { ColorAnimation { duration: Theme.cPress } }
                    Text { anchors.centerIn: parent; text: b.modelData.t; color: b.main ? "white" : b.modelData.danger ? Theme.red : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: b.main ? Font.DemiBold : Font.Normal }
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: s.pick(b.modelData.k) }
                    KeyFocus { name: b.modelData.t; onPress: s.pick(b.modelData.k) }
                }
            }
        }
    }
    SheetGuard { sheet: s }
}
