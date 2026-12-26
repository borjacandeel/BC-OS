import QtQuick
import BCShell

// Nombre de un elemento del escritorio como en macOS: hasta dos líneas centradas (la segunda se recorta por el medio,
// para que se vea la extensión), blanco seminegrita con sombra difusa; elegido, sobre un rectángulo del color de selección.
Item {
    id: root
    property string text: ""
    property bool selected: false
    property bool light: false                 // fondo claro: tinta oscura
    property bool busy: false                  // fondo con claros y oscuros alternos: sombra más marcada
    property bool plain: false                 // dentro de una ventana (Archivos): tinta del tema, sin sombra
    property color fill: Theme.selection
    property real maxW: 120
    property real pixelSize: 13
    implicitWidth: maxW
    implicitHeight: main.height
    readonly property color ink: selected ? "white" : plain ? Theme.textPrimary : !light ? "white" : Theme.ink
    FontMetrics { id: fm; font: main.font }
    // Corte en dos líneas: por el último espacio o guion que quepa; si no hay, por la letra que ya no cabe
    readonly property string shown: {
        const w = maxW - pixelSize
        if (text === "" || fm.advanceWidth(text) <= w) return text
        let n = text.length
        while (n > 1 && fm.advanceWidth(text.substring(0, n)) > w) n--
        const head = text.substring(0, n + 1), cut = Math.max(head.lastIndexOf(" "), head.lastIndexOf("-") + 1, head.lastIndexOf("_") + 1)
        const at = cut > n * 0.35 ? Math.min(cut, n) : n
        return text.substring(0, at).trim() + "\n" + fm.elidedText(text.substring(at).trim(), Text.ElideMiddle, w)
    }
    Rectangle { id: sel; opacity: root.selected ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
                anchors.centerIn: main; width: Math.ceil(main.implicitWidth) + Math.round(root.pixelSize * 0.7); height: Math.ceil(main.height) + 2
                radius: Math.round(root.pixelSize * 0.4); color: root.fill }
    // Fondos con rayas o mucho contraste: una placa tenue detrás, que la sombra sola no basta
    Rectangle { visible: root.busy && !root.selected && !root.plain; anchors.centerIn: main; width: Math.ceil(main.implicitWidth) + Math.round(root.pixelSize * 0.9); height: Math.ceil(main.height) + 2
                radius: Math.round(root.pixelSize * 0.45); color: root.light ? Qt.rgba(1, 1, 1, 0.62) : Qt.rgba(0, 0, 0, 0.42) }
    // Sombra difusa sin capas ni desenfoque: dos copias tenues del texto con contorno
    Repeater {
        model: root.selected || root.light || root.plain ? 0 : 2
        Text { required property int index; anchors.horizontalCenter: parent.horizontalCenter; y: 1 + index; text: root.shown; font: main.font
               horizontalAlignment: Text.AlignHCenter; color: Qt.rgba(0, 0, 0, 0.28); style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, index ? 0.10 : 0.20) }
    }
    Text { id: main; anchors.horizontalCenter: parent.horizontalCenter; text: root.shown; color: root.ink; horizontalAlignment: Text.AlignHCenter
           font.family: Theme.font; font.pixelSize: root.pixelSize; font.weight: root.plain ? Font.Normal : Font.DemiBold }
}
