import QtQuick
import BCShell

// Campo de formulario con su rótulo a la izquierda: de una línea o de varias (`area`), con letra fija (`mono`), oculto
// (`secret`) y con algo al final (`extra`: un botón para crear una contraseña, por ejemplo).
Item {
    id: f
    property string label: ""
    property real labelW: 0
    property string hint: ""
    property bool mono: false
    property bool area: false
    property bool secret: false
    property alias text: input.text
    property alias input: input
    property alias extra: slot.data
    signal accepted()
    signal rejected()
    signal edited()
    width: parent ? parent.width : 300; height: area ? Math.min(120, Math.max(30, input.contentHeight + 14)) : 30
    Behavior on height { enabled: f.area; NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
    Text { width: f.labelW - 8; y: 15 - height / 2; visible: f.labelW > 0; text: f.label; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    Rectangle {
        x: f.labelW; width: parent.width - x; height: parent.height; radius: 8; color: Theme.tileFill; border.width: 1; border.color: Theme.hairline
        FieldInset { radius: parent.radius; focused: input.activeFocus }
        Text { visible: input.text === "" && input.preeditText === "" && f.hint !== ""; x: 9; y: 15 - height / 2; width: parent.width - 18 - slot.width; elide: Text.ElideRight; text: f.hint; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        Flickable {
            id: fl
            x: 9; width: parent.width - 18 - (slot.width > 0 ? slot.width + 2 : 0); height: parent.height; contentWidth: width; contentHeight: f.area ? input.contentHeight + 14 : height; clip: true; interactive: f.area && contentHeight > height; boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: input
                // Una sola línea: el texto largo se desplaza con el cursor
                x: f.area ? 0 : -Math.max(0, Math.min(contentWidth + 4 - fl.width, cursorRectangle.x - fl.width + 14))
                y: 7; width: f.area ? fl.width : Math.max(fl.width, contentWidth + 4); wrapMode: f.area ? TextEdit.Wrap : TextEdit.NoWrap; textFormat: TextEdit.PlainText
                cursorDelegate: TextCursor {}
                color: Theme.textPrimary; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true; activeFocusOnTab: true
                font.family: f.mono ? Theme.fontMono : Theme.fontFamily; font.pixelSize: 13
                property string last: ""
                onTextChanged: { if (!f.area && text.indexOf("\n") >= 0) { const c = cursorPosition; text = text.replace(/\n/g, ""); cursorPosition = Math.min(c, text.length); return } if (text !== last) { last = text; if (activeFocus) f.edited() } }
                onCursorRectangleChanged: if (f.area) { if (cursorRectangle.y < fl.contentY) fl.contentY = Math.max(0, cursorRectangle.y); else if (cursorRectangle.y + cursorRectangle.height + 14 > fl.contentY + fl.height) fl.contentY = cursorRectangle.y + cursorRectangle.height + 14 - fl.height }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Escape) f.rejected(); else if (e.key === Qt.Key_Tab) nextItemInFocusChain(true).forceActiveFocus(); else if (e.key === Qt.Key_Backtab) nextItemInFocusChain(false).forceActiveFocus()
                    else if (!f.area && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) f.accepted(); else return
                    e.accepted = true }
            }
        }
        Item { id: slot; anchors.right: parent.right; anchors.rightMargin: 3; anchors.verticalCenter: parent.verticalCenter; width: childrenRect.width; height: childrenRect.height }
    }
}
