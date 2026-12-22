import QtQuick
import BCShell

// «Novedades» de la versión: sale una vez tras actualizar (y desde Ajustes ▸ General ▸ Actualización de software)
Item {
    id: wn
    property bool open: true
    signal closeRequested()
    readonly property var items: [
        { i: "power-profile-performance-symbolic", c: "#FF9F0A", t: qsTr("Más ligero y fluido"), d: qsTr("Dibuja casi tres veces más rápido sin gráfica. Sonido con prioridad y memoria y discos mejor ajustados.") },
        { i: "assistant-symbolic", c: "#0A84FF", t: qsTr("Asistente"), d: qsTr("Pide recordatorios, temporizadores, cuentas, ajustes o archivos. Súper+Alt+Espacio.") },
        { i: "nearby-share-symbolic", c: "#30B0C7", t: qsTr("Envío cercano"), d: qsTr("Manda archivos a otros equipos de tu red y al móvil con LocalSend. Cifrado y sin internet.") },
        { i: "subject-lift-symbolic", c: "#BF5AF2", t: qsTr("Fotos más listas"), d: qsTr("Copia el texto de una imagen, recorta a quien sale en ella, borra lo que sobra y revive recuerdos.") },
        { i: "fingerprint-symbolic", c: "#FF375F", t: qsTr("Huella"), d: qsTr("Autoriza con el dedo si tu equipo tiene lector, con una ventana propia de BC OS.") },
        { i: "folder-fill-symbolic", c: "#0A84FF", t: qsTr("Archivos, Calendario y Ajustes rehechos"), d: qsTr("Pestañas, varias vistas, calendarios propios y muchos ajustes nuevos.") }]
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
        Behavior on t { NumberAnimation { duration: Theme.d(wn.open ? 340 : 200); easing: wn.open ? Theme.springSnappy : Theme.springSmooth } }
        width: 560; height: body.height + 48; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round((parent.height - height) * 0.45 + (1 - t) * 18); opacity: t
        BorderImage { anchors.fill: parent; anchors.margins: -32; source: "qrc:/BCShell/assets/window-shadow.png"; border { left: 72; top: 72; right: 72; bottom: 72 } }
        Rectangle { anchors.fill: parent; anchors.margins: -1; radius: Theme.dialogRadius + 1; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.5 : 0.14) }
        Rectangle { anchors.fill: parent; radius: Theme.dialogRadius; color: Theme.popupFill; border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.6) }
        Column {
            id: body
            y: 30; width: parent.width; spacing: 0
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("Novedades de BC OS"); color: Theme.textPrimary; font.family: Theme.displayFor(28); font.pixelSize: 28; font.weight: Font.Bold; font.letterSpacing: Theme.track(28) }
            Text { width: parent.width; topPadding: 4; bottomPadding: 20; horizontalAlignment: Text.AlignHCenter; text: qsTr("Versión %1").arg(Quick.systemVersion()); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
            Repeater {
                model: wn.items
                Item {
                    required property var modelData
                    required property int index
                    width: body.width; height: 60
                    // Entran escalonadas
                    opacity: Math.max(0, Math.min(1, inT * 1.0)); property real inT: 0
                    transform: Translate { y: (1 - inT) * 10 }
                    SequentialAnimation on inT { PauseAnimation { duration: Theme.d(140 + index * 60) } NumberAnimation { to: 1; duration: Theme.d(320); easing: Theme.springSmooth } }
                    Icon { x: 48; y: 9; name: modelData.i; size: 32; color: modelData.c }
                    Text { x: 100; y: 5; width: parent.width - 140; elide: Text.ElideRight; text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text { x: 100; y: 23; width: parent.width - 140; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: modelData.d; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                }
            }
            Item { width: 1; height: 16 }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; width: 220; height: 34; radius: 17; color: cm.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent
                Text { anchors.centerIn: parent; text: qsTr("Continuar"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Medium }
                MouseArea { id: cm; anchors.fill: parent; onClicked: wn.closeRequested() }
            }
        }
    }
}
