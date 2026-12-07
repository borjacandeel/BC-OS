import QtQuick
import BCShell

// Filas de una carpeta desplegada en la vista Lista de Archivos (triángulo ▸ como el Finder): sangradas un nivel
// más, con su propio triángulo para seguir bajando. `host` es la ventana de Archivos (expanded, subSel, widths…).
Column {
    id: tree
    property var host
    property string path
    property int depth: 1
    property real rowWidth: 400
    FileModel { id: fm; Component.onCompleted: open(tree.path) }
    Repeater {
        model: fm
        delegate: Column {
            id: tr
            required property int index
            required property string name
            required property string kind
            required property string sizeText
            required property string modifiedText
            required property string mime
            required property string filePath
            readonly property bool isFolder: kind === "carpeta"
            readonly property bool open: tree.host.expanded[filePath] === true
            readonly property bool sel: tree.host.subSel === filePath
            width: tree.rowWidth
            Rectangle {
                width: tree.rowWidth; height: 24; radius: 5
                color: tr.sel ? Theme.accent : "transparent"
                readonly property color ink: tr.sel ? "white" : Theme.textPrimary
                readonly property color ink2: tr.sel ? "white" : Theme.textSecondary
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    Item {
                        width: tree.host.colW[0]; height: 24
                        readonly property real indent: tree.depth * 16
                        Text { visible: tr.isFolder; x: parent.indent + 2; anchors.verticalCenter: parent.verticalCenter; text: "▸"; color: parent.parent.parent.ink2
                               font.pixelSize: 11; rotation: tr.open ? 90 : 0
                               Behavior on rotation { NumberAnimation { duration: Theme.d(160); easing.type: Easing.OutCubic } }
                               MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: tree.host.toggleExpand(tr.filePath) } }
                        FileGlyph { x: parent.indent + 16; anchors.verticalCenter: parent.verticalCenter; kind: tr.kind; path: tr.name; width: 18; height: 16 }
                        Text { x: parent.indent + 40; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 8; text: tr.name; elide: Text.ElideMiddle
                               color: parent.parent.parent.ink; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    }
                    Text { width: tree.host.colW[1]; leftPadding: 8; text: tr.modifiedText; color: parent.parent.ink2; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight }
                    Text { width: tree.host.colW[2]; leftPadding: 8; text: tr.sizeText; color: parent.parent.ink2; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Text { width: tree.host.colW[3]; leftPadding: 8; text: tr.mime; color: parent.parent.ink2; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight }
                }
                MouseArea {
                    anchors.fill: parent; z: -1
                    onClicked: tree.host.selectSub(tr.filePath)
                    onDoubleClicked: tr.isFolder ? Files.open(tr.filePath) : Quick.open(tr.filePath)
                }
            }
            // Recursivo por archivo (un tipo QML no puede contenerse a sí mismo directamente)
            Loader {
                active: tr.open
                visible: active
                Component.onCompleted: setSource("FilesTreeRows.qml", { host: tree.host, path: tr.filePath, depth: tree.depth + 1, rowWidth: Qt.binding(() => tree.rowWidth) })
            }
        }
    }
}
