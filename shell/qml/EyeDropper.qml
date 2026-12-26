import QtQuick
import QtQuick.Window
import BCShell

// Cuentagotas del panel Colores de macOS: la pantalla se congela (captura con grim), el puntero se convierte en una
// lupa circular con la cuadrícula de píxeles ampliada y el píxel central marcado; clic elige el color, Esc cancela.
// La lupa son 9×9 rectángulos (solo los que caen dentro del círculo): sin máscaras ni shaders, va igual sin GPU.
Window {
    id: ed
    property string shot: ""
    signal picked(color value)
    signal cancelled()
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    visibility: Window.FullScreen
    color: "black"
    title: qsTr("Cuentagotas")
    readonly property int n: 9
    readonly property int cell: 14
    readonly property real r: n * cell / 2
    property point pos: Qt.point(width / 2, height / 2)
    property var cells: []
    readonly property string centerHex: cells.length ? cells[Math.floor(n * n / 2)] : "#000000"
    // La captura es a escala 1: coordenadas lógicas de la pantalla
    function refresh() { if (shot !== "") cells = Quick.pixelGrid(shot, Math.round(pos.x), Math.round(pos.y), n) }
    onShotChanged: refresh()

    Image { anchors.fill: parent; source: ed.shot !== "" ? "file://" + ed.shot : ""; cache: false; smooth: false }
    MouseArea {
        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.BlankCursor
        onPositionChanged: (m) => { ed.pos = Qt.point(m.x, m.y); ed.refresh() }
        onClicked: { ed.picked(ed.centerHex); ed.close() }
    }
    Item {
        focus: true
        Keys.onEscapePressed: { ed.cancelled(); ed.close() }
    }
    // Lupa
    Item {
        id: loupe
        width: ed.n * ed.cell; height: width
        x: ed.pos.x - width / 2; y: ed.pos.y - height / 2
        // Sombra
        Rectangle { anchors.fill: parent; anchors.margins: -6; radius: width / 2; color: Qt.rgba(0, 0, 0, 0.25) }
        Repeater {
            model: ed.n * ed.n
            Rectangle {
                readonly property int cx: index % ed.n
                readonly property int cy: Math.floor(index / ed.n)
                readonly property real dx: (cx + 0.5) * ed.cell - ed.r
                readonly property real dy: (cy + 0.5) * ed.cell - ed.r
                visible: dx * dx + dy * dy <= (ed.r - 2) * (ed.r - 2)
                x: cx * ed.cell; y: cy * ed.cell; width: ed.cell; height: ed.cell
                color: ed.cells[index] || "black"
                border.width: 0.5; border.color: Qt.rgba(0.5, 0.5, 0.5, 0.35)      // cuadrícula de píxeles
            }
        }
        // Píxel central
        Rectangle { x: Math.floor(ed.n / 2) * ed.cell - 1; y: x; width: ed.cell + 2; height: width; color: "transparent"; border.width: 2; border.color: "white" }
        // Aro
        Rectangle { anchors.fill: parent; anchors.margins: -2; radius: width / 2; color: "transparent"; border.width: 4; border.color: Qt.rgba(1, 1, 1, 0.95) }
        Rectangle { anchors.fill: parent; anchors.margins: -3; radius: width / 2; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.35) }
        // Código del color
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; y: parent.height + 12
            width: Math.ceil(hx.implicitWidth) + 16; height: 22; radius: 11; color: Qt.rgba(0.1, 0.1, 0.12, 0.85)
            Text { id: hx; anchors.centerIn: parent; text: ed.centerHex; color: "white"; font.family: Theme.fontMono; font.pixelSize: 12 }
        }
    }
}
