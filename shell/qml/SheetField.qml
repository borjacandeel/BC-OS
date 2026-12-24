import QtQuick
import BCShell

// Campo de texto de las hojas de Archivos, con su rótulo opcional a la izquierda
Item {
    id: f
    property string label: ""
    property real labelW: 0
    property string hint: ""
    property alias text: input.text
    property alias input: input
    property bool caps: false           // aviso de Bloq Mayús (contraseñas)
    signal accepted()
    signal rejected()
    signal edited()
    width: parent ? parent.width : 300; height: 30
    Text { width: f.labelW - 8; anchors.verticalCenter: parent.verticalCenter; visible: f.labelW > 0; text: f.label; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
           color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    Rectangle {
        id: box
        x: f.labelW; width: parent.width - x; height: 30; radius: 8; color: Theme.tileFill; border.width: 1; border.color: Theme.hairline
        FieldInset { radius: parent.radius; focused: input.activeFocus }
        Text { visible: input.text === "" && f.hint !== ""; x: 9; width: parent.width - 18; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: f.hint; color: Theme.textSecondary; font: input.font }
        TextInput {
            id: input
            cursorDelegate: TextCursor {}
            anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9; verticalAlignment: TextInput.AlignVCenter; clip: true
            color: Theme.textPrimary; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true; activeFocusOnTab: true
            font.family: Theme.fontFamily; font.pixelSize: 13
            onTextEdited: f.edited()
            onAccepted: f.accepted()
            Keys.forwardTo: [f]                 // quien usa el campo puede quedarse con Tab o las flechas
            Keys.onEscapePressed: f.rejected()
        }
        Loader { active: f.caps; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; sourceComponent: CapsMark { input: f.input } }
    }
}
