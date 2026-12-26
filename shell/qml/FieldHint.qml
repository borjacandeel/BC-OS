import QtQuick
import BCShell

// El texto gris de un campo vacío («Buscar»), sin golpe: se apaga al escribir la primera letra y vuelve fundido. Si el campo se
// vacía de una vez (Esc, la × o cortar), lo que había también se apaga en vez de desaparecer. Va dentro del TextInput o TextEdit.
Item {
    id: h
    property string text
    property color color: Theme.textSecondary
    property font font: field ? field.font : Qt.font({ pixelSize: 13 })
    property int align: Text.AlignLeft
    property int elide: Text.ElideNone
    property bool when: true                 // otra condición para verse (que quepa, que no tenga el foco…)
    property bool still: false               // cambia sin fundir (al abrir un panel ya vacío)
    property Item field: parent
    readonly property bool empty: !field || (field.text === "" && !field.preeditText)
    implicitWidth: t.implicitWidth; implicitHeight: t.implicitHeight
    Text {
        id: t
        x: h.align === Text.AlignLeft && h.x === 0 ? 2 : 0       // el cursor no pisa la primera letra
        width: h.width; text: h.text; color: h.color; font: h.font; elide: h.elide; horizontalAlignment: h.align
        opacity: h.empty && h.when ? 1 : 0; visible: opacity > 0
        Behavior on opacity { id: fade; enabled: !h.still; NumberAnimation { duration: fade.targetValue > 0 ? Theme.tFast : Theme.d(60) } }
    }
    property string was: ""
    Component.onCompleted: was = field ? field.text : ""
    Connections {
        target: h.field; ignoreUnknownSignals: true
        function onTextChanged() {
            const s = h.field.text, w = h.was; h.was = s
            if (s === "" && w.length > 1 && w.indexOf("\n") < 0 && !h.still && h.field.visible && h.field.activeFocus && !(h.field.echoMode > 0)) { ghost.sourceComponent = old; ghost.item.text = w }
            else if (ghost.item) ghost.sourceComponent = undefined
        }
    }
    Loader { id: ghost }
    Component {
        id: old
        Text {
            x: -h.x; y: h.field ? -h.y + (h.field.height - height) / 2 * (h.field.verticalAlignment === TextInput.AlignVCenter ? 1 : 0) : 0
            width: h.field ? h.field.width : 0; elide: Text.ElideRight; color: h.field ? h.field.color : h.color; font: h.field ? h.field.font : h.font
            horizontalAlignment: h.field ? h.field.horizontalAlignment : Text.AlignLeft
            NumberAnimation on opacity { from: 0.8; to: 0; duration: Theme.tFast; easing.type: Easing.OutQuad }
            onOpacityChanged: if (opacity === 0) Qt.callLater(() => { if (ghost.item && ghost.item.opacity === 0) ghost.sourceComponent = undefined })
        }
    }
}
