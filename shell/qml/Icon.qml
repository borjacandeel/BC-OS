import QtQuick
import QtQuick.Window
import BCShell

// Icono del tema BC por nombre Freedesktop. Los *-symbolic se tiñen con `color`.
Item {
    id: root
    property string name
    property color color: Theme.paper
    property real size: 24
    property bool filled: false
    width: size
    height: size

    readonly property bool symbolic: name.endsWith("-symbolic")
    // Si no existe la variante rellena, se usa la normal
    property bool noFill: false
    onNameChanged: noFill = false
    readonly property string resolved: filled && !noFill && symbolic && name.indexOf("-fill-") < 0 ? name.replace("-symbolic", "-fill-symbolic") : name

    Image {
        anchors.fill: parent
        // Qt multiplica por la escala de la pantalla lo que viene de un .svg, pero no los simbólicos («data:»): exacto en ambos
        readonly property int px: Math.ceil(root.size * (root.symbolic && Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1))
        sourceSize: Qt.size(px, px)
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: root.symbolic ? root.color.a : 1
        onStatusChanged: if (status === Image.Error && root.filled && !root.noFill) root.noFill = true
        source: root.name === "" ? ""
              : root.symbolic ? IconCache.uri(root.resolved, root.color)
              : "qrc:/BCShell/icons/" + root.name + ".svg"
    }
}
