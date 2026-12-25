import QtQuick
import BCShell

// Selector de tipografías de macOS (panel Tipos de letra): búsqueda, familias escritas con su propia letra, tamaño con
// flechas y una vista previa. Va dentro de un Popover.
Column {
    id: fp
    property string family: Theme.fontFamily
    property int size: 14
    signal picked(string family, int size)
    spacing: 8
    width: 260
    readonly property var all: Qt.fontFamilies().filter(f => !/^(Noto Color Emoji|Symbol|Cursor|D050000L|Standard Symbols)/.test(f))
    property string query: ""
    readonly property var shown: query === "" ? all : all.filter(f => f.toLowerCase().indexOf(query.toLowerCase()) >= 0)

    Rectangle {
        width: parent.width; height: 26; radius: 7; color: Theme.tileFill
        Icon { x: 7; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 13; color: Theme.textSecondary }
        FieldInset { radius: parent.radius; focused: q.activeFocus }
        TextInput {
            id: q
            cursorDelegate: TextCursor {}
            x: 26; width: parent.width - 32; anchors.verticalCenter: parent.verticalCenter; clip: true
            color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: color
            onTextEdited: fp.query = text
            Text { visible: !q.text; text: qsTr("Buscar tipo de letra"); color: Theme.textSecondary; font: q.font }
        }
    }
    Rectangle {
        width: parent.width; height: 188; radius: 8; color: Theme.tone(Qt.rgba(1, 1, 1, 0.04), Qt.rgba(0, 0, 0, 0.03))
        border.width: 1; border.color: Theme.hairline
        ListView {
            id: lv
            OverlayScroll { flick: lv }
            anchors.fill: parent; anchors.margins: 4; clip: true
            model: fp.shown; reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            Component.onCompleted: positionViewAtIndex(Math.max(0, fp.shown.indexOf(fp.family)), ListView.Center)
            delegate: Rectangle {
                required property string modelData
                width: lv.width; height: 26; radius: 6
                readonly property bool on: modelData === fp.family
                color: on ? Theme.accent : fh.containsMouse ? Theme.tileFill : Theme.off(Theme.tileFill); Behavior on color { ColorAnimation { duration: Theme.tPress } }
                Text { x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                       text: modelData; font.family: modelData; font.pixelSize: 14; color: parent.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.tPress } } }
                MouseArea { id: fh; anchors.fill: parent; hoverEnabled: true; onClicked: { fp.family = modelData; fp.picked(fp.family, fp.size) } }
            }
        }
        Text { visible: fp.shown.length === 0; anchors.centerIn: parent; text: qsTr("Sin resultados"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
    }
    Row {
        spacing: 8
        Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Tamaño"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        Stepper { value: fp.size; from: 8; to: 72; suffix: qsTr("pt"); onEdited: (v) => { fp.size = v; fp.picked(fp.family, fp.size) } }
    }
    Text {
        width: parent.width; height: 34; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
        text: qsTr("El veloz murciélago hindú"); font.family: fp.family; font.pixelSize: Math.min(26, fp.size); color: Theme.textPrimary
    }
}
