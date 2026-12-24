import QtQuick
import BCShell

// Filas de una carpeta desplegada en la vista Lista de Archivos (triángulo como el Finder): sangradas un nivel más, con
// su propio triángulo para seguir bajando. `host` es la ventana de Archivos (expanded, subSel, colW…); `base`, la altura
// a la que empieza (para que las filas alternas sigan el mismo compás).
Column {
    id: tree
    property var host
    property string path
    property int depth: 1
    property real base: 0
    property real rowWidth: 400
    property bool ready: false          // el modelo arranca en Inicio: sin filas hasta abrir la carpeta (si no, se anidaría sin fin)
    FileModel { id: fm; showHidden: Files.showHidden; sortKey: Files.sortKey; sortDesc: Files.sortDesc; Component.onCompleted: { open(tree.path); tree.ready = true } }
    Repeater {
        model: tree.ready ? fm : null
        delegate: Column {
            id: tr
            required property int index
            required property string name
            required property string kind
            required property string sizeText
            required property string modifiedText
            required property string mime
            required property var tags
            required property string filePath
            readonly property bool open: tree.host.expanded[filePath] === true
            width: tree.rowWidth
            opacity: tr.name[0] === "." ? 0.55 : 1
            FileRow {
                id: trow
                Component.onCompleted: tree.host.subRows[tr.filePath] = trow
                Component.onDestruction: if (tree.host.subRows[tr.filePath] === trow) delete tree.host.subRows[tr.filePath]
                host: tree.host; width: tree.rowWidth; depth: tree.depth; name: tr.name; kind: tr.kind; path: tr.filePath; when: tr.modifiedText; size: tr.sizeText; mime: tr.mime; tags: tr.tags
                selected: tree.host.subSel === tr.filePath; open: tr.open; odd: Files.groups && Math.round((tree.base + tr.y) / 20) % 2 === 1
                onToggle: tree.host.toggleExpand(tr.filePath)
                MouseArea { anchors.fill: parent; z: -1; acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (m) => { tree.host.selectSub(tr.filePath); if (m.button === Qt.RightButton) tree.host.subMenu(this, m.x, m.y) }
                            onDoubleClicked: tr.kind === "carpeta" ? Files.open(tr.filePath) : Quick.open(tr.filePath) }
            }
            // Recursivo por archivo (un tipo QML no puede contenerse a sí mismo directamente)
            Item {
            id: kids
            property real t: tr.open ? 1 : 0
            Behavior on t { enabled: tree.ready; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
            width: tree.rowWidth; height: Math.round(kidsL.height * t); visible: t > 0; opacity: t; clip: t < 1
            Loader {
                id: kidsL
                active: tr.open || kids.t > 0
                Component.onCompleted: setSource("FilesTreeRows.qml", { host: tree.host, path: tr.filePath, depth: tree.depth + 1, rowWidth: Qt.binding(() => tree.rowWidth), base: Qt.binding(() => tree.base + tr.y + 20) })
            }
            }
        }
    }
}
