import QtQuick
import BCShell

// Pozo de color de macOS (NSColorWell): muestra el color y, al pulsarlo, abre el selector en un popover con flecha.
//   ColorWell { value: x; onPicked: (c) => x = c }      (quien lo usa guarda el color)
Rectangle {
    id: well
    property color value: Theme.blue
    signal picked(color value)
    function openPicker() { pick.active = true; pop.show(well) }
    width: 44; height: 24; radius: 8
    color: Theme.tone(Qt.rgba(1, 1, 1, 0.12), "white")
    border.width: pop.open ? 2 : 1
    border.color: pop.open ? Theme.accent : Qt.rgba(0, 0, 0, 0.2)
    Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
    Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 4; color: well.value; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.12) }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { pick.active = true; pop.toggle(well) } }
    Popover {
        id: pop
        z: 1001   // por encima del popover que lo contiene
        // La rueda de color se carga al abrirla
        Loader { id: pick; active: false; source: "ColorPicker.qml"; onLoaded: { item.value = Qt.binding(() => well.value); item.picked.connect(c => well.picked(c)) } }
    }
}
