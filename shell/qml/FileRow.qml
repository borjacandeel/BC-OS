import QtQuick
import BCShell

// Fila de 20 de la vista Lista de Archivos (carpeta principal y desplegadas): triángulo, icono de 16, nombre de 13 y
// las columnas fecha · tamaño (a la derecha) · clase. Fondo redondeado alterno, como el Finder de macOS 27.
Rectangle {
    id: f
    property var host
    property string name
    property string kind
    property string path
    property string when
    property string size
    property string mime
    property var tags: []
    property int depth: 0
    property bool selected: false
    property bool open: false
    property bool dropHere: false
    property bool odd: false
    signal toggle()
    // La lista reutiliza las filas: al pasar a otro archivo el triángulo no gira, ya sale como toca
    property string seen
    Component.onCompleted: f.seen = f.path
    onPathChanged: Qt.callLater(() => f.seen = f.path)
    readonly property bool editing: host.renamingPath === path      // cambiando el nombre: selección gris, como el Finder
    readonly property bool lit: selected && !editing
    readonly property color ink: lit ? "white" : Theme.textPrimary
    readonly property color ink2: lit ? Qt.rgba(1, 1, 1, 0.85) : Theme.textSecondary
    readonly property real ind: depth * 16
    height: 20; radius: 6
    color: dropHere ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) : editing ? Theme.tileFill : selected ? Theme.accent : odd ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(0, 0, 0, 0.04)) : Theme.off(Theme.accent)
    Behavior on color { enabled: f.seen === f.path; ColorAnimation { duration: Theme.tPress } }
    border.width: dropHere ? 1.5 : 0; border.color: Theme.accent
    Icon { visible: f.kind === "carpeta"; x: f.ind + 4; anchors.verticalCenter: parent.verticalCenter; name: "pan-end-symbolic"; size: 11; color: f.ink2; rotation: f.open ? 90 : 0
           Behavior on rotation { enabled: f.seen === f.path; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
           MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: f.toggle() } }
    FileGlyph { x: f.ind + 17; anchors.verticalCenter: parent.verticalCenter; kind: f.kind; path: f.path; width: 16; height: 16 }
    Text { x: f.ind + 37; anchors.verticalCenter: parent.verticalCenter; width: f.host.colW[0] - x - 8 - (f.tags.length ? 8 + f.tags.length * 6 : 0); visible: !f.editing; text: f.name; elide: Text.ElideMiddle; color: f.ink; font.family: Theme.fontFamily; font.pixelSize: 13 }
    Row { x: f.host.colW[0] - width - 7; anchors.verticalCenter: parent.verticalCenter; spacing: -3
          Repeater { model: f.tags; Rectangle { required property string modelData; width: 9; height: 9; radius: 4.5; color: f.host.tagColors[modelData] || "gray"; border.width: 1; border.color: f.selected ? "white" : Theme.windowBg } } }
    Text { x: f.host.colW[0] + 7; width: f.host.colW[1] - 14; anchors.verticalCenter: parent.verticalCenter; text: f.when; color: f.ink2; font.family: Theme.fontFamily; font.pixelSize: 13; elide: Text.ElideRight }
    Text { visible: f.host.colW[2] > 0; x: f.host.colW[0] + f.host.colW[1]; width: f.host.colW[2] - 7; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: f.size; color: f.ink2; font.family: Theme.fontFamily; font.pixelSize: 13 }
    Text { visible: f.host.colW[3] > 0; x: f.host.colW[0] + f.host.colW[1] + f.host.colW[2] + 7; width: f.host.colW[3] - 14; anchors.verticalCenter: parent.verticalCenter; text: f.mime; color: f.ink2; font.family: Theme.fontFamily; font.pixelSize: 13; elide: Text.ElideRight }
}
