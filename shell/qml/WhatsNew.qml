import QtQuick
import BCShell

// «Novedades» de la versión: sale una vez tras actualizar (y desde Ajustes ▸ General ▸ Actualización de software)
Item {
    id: wn
    property bool open: true
    signal closeRequested()
    readonly property var items: [
        { i: "appearance-symbolic", c: Theme.blue, t: qsTr("Liquid Glass"), d: qsTr("Diez fondos nuevos con el logo de BC en cristal, y paneles que se leen mejor sobre cualquier imagen.") },
        { i: "power-profile-performance-symbolic", c: Theme.orange, t: qsTr("Más rápido y fluido"), d: qsTr("Las apps se abren entre 2 y 6 veces antes y las animaciones siguen los Hz de tu pantalla.") },
        { i: "drive-removable-media-symbolic", c: "#34C759", t: qsTr("Discos USB"), d: qsTr("Salen solos en el escritorio y en Archivos, con botón de expulsar.") },
        { i: "view-reveal-symbolic", c: Theme.purple, t: qsTr("Vista rápida"), d: qsTr("Elige un archivo y pulsa Espacio: imágenes, PDF, vídeo, audio, texto y carpetas.") },
        { i: "window-duplicate-symbolic", c: "#30B0C7", t: qsTr("Ventanas redondeadas en todas las apps"), d: qsTr("También Mousepad y las de Qt, que ya se minimizan y amplían como las de BC OS.") },
        { i: "live-text-symbolic", c: Theme.pink, t: qsTr("Nada cortado"), d: qsTr("Textos completos en Ajustes, Spotlight y Aplicaciones, y bordes de ventana más fáciles de coger.") }]
    Component.onCompleted: { card.t = 1; forceActiveFocus() }
    onOpenChanged: if (!open) card.t = 0
    Keys.onEscapePressed: closeRequested()
    Keys.onReturnPressed: closeRequested()
    Keys.onEnterPressed: closeRequested()
    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.2 * card.t }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    Item {
        id: card
        property real t: 0
        Behavior on t { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 340 : 200); easing: bh1.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
        width: 560; height: body.height + 48; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round((parent.height - height) * 0.45 + (1 - t) * 18); opacity: t
        ShadowFrame { anchors.fill: parent; anchors.margins: -32 }
        Rectangle { anchors.fill: parent; anchors.margins: -1; radius: Theme.dialogRadius + 1; color: Qt.rgba(0, 0, 0, Theme.mix(0.5, 0.14)) }
        Rectangle { anchors.fill: parent; radius: Theme.dialogRadius; color: Theme.popupFill; border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(1, 1, 1, 0.6)) }
        Column {
            id: body
            y: 30; width: parent.width; spacing: 0
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("Novedades de BC OS"); color: Theme.textPrimary; font.family: Theme.displayFor(28); font.pixelSize: 26; font.weight: Font.Bold; font.letterSpacing: Theme.track(28) }
            Text { width: parent.width; topPadding: 4; bottomPadding: 20; horizontalAlignment: Text.AlignHCenter; text: qsTr("Versión %1").arg(Quick.systemVersion()); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
            Repeater {
                model: wn.items
                Item {
                    required property var modelData
                    required property int index
                    width: body.width; height: desc.y + desc.height + 14   // mismo hueco entre todas, tengan una línea o dos
                    // Entran escalonadas
                    opacity: Math.max(0, Math.min(1, inT * 1.0)); property real inT: 0
                    transform: Translate { y: (1 - inT) * 10 }
                    SequentialAnimation on inT { PauseAnimation { duration: Theme.d(140 + index * 60) } NumberAnimation { to: 1; duration: Theme.tSlow; easing: Theme.springSmooth } }
                    Icon { x: 48; y: Math.round((desc.y + desc.height + 5 - height) / 2); name: modelData.i; size: 32; color: modelData.c }
                    Text { x: 100; y: 5; width: parent.width - 140; elide: Text.ElideRight; text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text { id: desc; x: 100; y: 23; width: parent.width - 140; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: modelData.d; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                }
            }
            Item { width: 1; height: 16 }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; width: 220; height: 34; radius: 17; color: cm.pressed ? Theme.accentSelected : cm.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                Text { anchors.centerIn: parent; text: qsTr("Continuar"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Medium }
                MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: wn.closeRequested() }
            }
        }
    }
}
