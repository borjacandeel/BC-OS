import QtQuick
import BCShell

// Control segmentado de macOS 27: cápsula con la pastilla elegida, que se desliza con muelle al cambiar.
// options: [{k: "clave", t: "Texto"}] o [{k: "clave", icon: "nombre-symbolic"}]
Rectangle {
    id: s
    property var options: []
    property var current
    property int minSeg: 0             // ancho mínimo de cada segmento
    property bool dark: Theme.dark     // sobre un fondo oscuro aunque el aspecto sea claro
    readonly property color ink: dark === Theme.dark ? Theme.textPrimary : "white"
    property bool equal: false         // todos los segmentos igual de anchos
    signal picked(var k)
    readonly property int idx: { for (let i = 0; i < options.length; i++) if (options[i].k === current) return i; return -1 }
    readonly property real widest: { let w = 0; for (let i = 0; i < rep.count; i++) { const it = rep.itemAt(i); if (it) w = Math.max(w, it.natural) } return w }
    width: row.width + 6; height: Theme.toolH; radius: height / 2
    color: dark === Theme.dark ? Theme.toolFill : Qt.rgba(1, 1, 1, 0.08); border.width: 1; border.color: dark === Theme.dark ? Theme.toolRim : Qt.rgba(1, 1, 1, 0.10)
    Rectangle {
        id: pill
        readonly property Item seg: s.idx >= 0 && rep.count > s.idx ? rep.itemAt(s.idx) : null
        visible: !!seg
        x: seg ? row.x + seg.x : 0; width: seg ? seg.width : 0; y: 3; height: parent.height - 6; radius: height / 2
        color: s.dark === Theme.dark ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), "white") : s.dark ? Qt.rgba(1, 1, 1, 0.13) : "white"
        border.width: s.dark ? 0 : 1; border.color: Qt.rgba(0, 0, 0, 0.06)
        Behavior on x { enabled: s.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        Behavior on width { enabled: s.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    }
    // Un solo alto con Tab; las flechas cambian de segmento
    KeyFocus { role: Accessible.PageTabList; onPress: {}
               Keys.onLeftPressed: if (s.idx > 0) s.picked(s.options[s.idx - 1].k)
               Keys.onRightPressed: if (s.idx < s.options.length - 1) s.picked(s.options[s.idx + 1].k) }
    Row {
        id: row; x: 3; height: parent.height
        Repeater {
            id: rep
            model: s.options
            Item {
                id: seg
                required property var modelData
                required property int index
                readonly property real natural: Math.max(s.minSeg, modelData.icon ? 38 : t.implicitWidth + 28)
                width: s.equal ? s.widest : natural; height: row.height
                Text { id: t; visible: !seg.modelData.icon; anchors.centerIn: parent; text: seg.modelData.t || ""; color: s.ink
                       font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; opacity: ma.pressed ? 0.6 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                Icon { visible: !!seg.modelData.icon; anchors.centerIn: parent; name: seg.modelData.icon || ""; size: 16; color: s.ink; opacity: ma.pressed ? 0.6 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                MouseArea { id: ma; anchors.fill: parent; onClicked: s.picked(seg.modelData.k) }
                KeyFocus { tab: false; role: Accessible.RadioButton; on: s.idx === seg.index; name: seg.modelData.t || ""; onPress: s.picked(seg.modelData.k) }
            }
        }
    }
}
