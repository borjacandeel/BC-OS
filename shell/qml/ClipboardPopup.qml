import QtQuick
import BCShell

// Historial del portapapeles (Súper+Mayús+V): elegir un elemento lo vuelve a copiar.
Rectangle {
    id: card
    signal closeRequested()
    width: Math.min(460, UiState.sw - 40)
    height: Math.min(440, UiState.sh - 120)
    radius: Theme.cardRadius
    // Golden Gate: cristal como el resto de paneles (antes, caja gris plana)
    color: Theme.gg ? "transparent" : Theme.popupFill
    border.width: Theme.gg ? 0 : 1; border.color: Theme.hairline
    Glass { visible: Theme.gg; anchors.fill: parent; radius: card.radius; tintBoost: 0.3; z: -1 }

    function reset() { Clipboard.refresh(); list.currentIndex = 0; list.forceActiveFocus() }

    Text { x: 22; y: 16; text: qsTr("Portapapeles"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.DemiBold }
    Item {
        anchors.right: parent.right; anchors.rightMargin: 16; y: 12; width: clr.width; height: 28
        opacity: Clipboard.items.length > 0 ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        PushBtn { id: clr; text: qsTr("Borrar todo"); onClicked: Clipboard.clear() }
    }
    FluidList {
        id: list
        x: 12; y: 52; width: parent.width - 24; height: parent.height - 64
        clip: true; spacing: 2
        list: Clipboard.items
        keyNavigationEnabled: true
        Keys.onEscapePressed: card.closeRequested()
        Keys.onReturnPressed: if (currentItem) { Clipboard.pick(Clipboard.items[currentIndex].id); card.closeRequested() }
        delegate: Rectangle {
            id: row
            required property string k
            required property int index
            readonly property var modelData: list.map[k]
            readonly property bool sel: ListView.isCurrentItem
            width: list.width; height: 44; radius: 10
            color: sel ? (ma.pressed ? Theme.accentSelected : Theme.accent) : Theme.off(Theme.accent)
            Behavior on color { ColorAnimation { duration: Theme.cPress } }
            Text { x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; maximumLineCount: 1
                   text: modelData.text; color: row.sel ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 14 }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true
                        onEntered: list.currentIndex = index
                        onClicked: { Clipboard.pick(modelData.id); card.closeRequested() } }
        }
        EmptyState { shown: Clipboard.items.length === 0; anchors.centerIn: parent; icon: "edit-paste-symbolic"
               title: Clipboard.available ? qsTr("Todavía no has copiado nada") : qsTr("El historial no está disponible (falta cliphist)") }
    }
}
