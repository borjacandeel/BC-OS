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
    property bool now: false            // desde el primer fotograma (encima de algo que ya se ve, como el corazón de una foto)
    width: size
    height: size

    function hex(c) { return ((1 << 24) + (Math.round(c.r * 255) << 16) + (Math.round(c.g * 255) << 8) + Math.round(c.b * 255)).toString(16).slice(1) }
    readonly property bool symbolic: name.endsWith("-symbolic")
    // Si no existe la variante rellena, se usa la normal
    property bool noFill: false
    onNameChanged: noFill = false
    readonly property string resolved: filled && !noFill && symbolic && name.indexOf("-fill-") < 0 ? name.replace("-symbolic", "-fill-symbolic") : name

    Image {
        anchors.fill: parent
        // Qt multiplica por la escala de la pantalla lo que viene de un .svg, pero no los simbólicos (image:): exacto en ambos
        readonly property int px: Math.ceil(root.size * (root.symbolic && Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1))
        sourceSize: Qt.size(px, px)
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: root.symbolic ? root.color.a : 1
        // La primera vez, en segundo plano (abrir rápido); después, en el momento: cambiar de color o de dibujo no lo hace parpadear
        property bool shown: false
        asynchronous: root.symbolic && !shown && !root.now
        onStatusChanged: if (status === Image.Ready) shown = true; else if (status === Image.Error && root.filled && !root.noFill) root.noFill = true
        // Solo de «resolved»: al vaciarse el nombre, «name» y «symbolic» cambian antes y se pedía un dibujo sin nombre
        source: { const n = root.resolved; return n === "" ? "" : n.endsWith("-symbolic") ? "image://icono/" + n + "/" + root.hex(root.color) : "qrc:/BCShell/icons/" + n + ".svg" }
    }
}
