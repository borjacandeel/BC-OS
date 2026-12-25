import QtQuick
import BCShell

// Lista que no da golpes: lo nuevo entra con un fundido, lo que se quita se apaga y lo demás se desliza a su sitio.
//   FluidList { list: win.list; key: "id"; delegate: Item { required property string k; readonly property var md: ListView.view.map[k] … } }
// Con reuseItems, el delegado necesita «ListView.onReused: opacity = 1» (al quitarse se quedó a 0).
ListView {
    id: fl
    property alias list: kd.list
    property alias key: kd.key
    property alias scope: kd.scope
    property alias hold: kd.hold
    readonly property var map: kd.map
    property Keyed keyed: Keyed { id: kd; view: fl }
    model: kd.model
    // Enseñar una fila entera, sin que quede bajo el fundido del borde; y volver al principio (con filas de altos distintos, «originY» no es 0)
    function reveal(i) {
        positionViewAtIndex(i, ListView.Contain); const it = itemAtIndex(i), m = 24; if (!it) return
        if (it.y < contentY + m) contentY = Math.max(originY - topMargin, it.y - m); else if (it.y + it.height > contentY + height - m) contentY = Math.max(originY - topMargin, Math.min(originY + contentHeight + bottomMargin - height, it.y + it.height + m - height))
    }
    function toStart() { positionViewAtBeginning(); contentY = originY - topMargin }
    add: Transition { enabled: !kd.quiet; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.tSlow; easing.type: Easing.OutQuad } }
    remove: Transition { enabled: !kd.quiet; NumberAnimation { property: "opacity"; to: 0; duration: Theme.tPress } }
    move: Transition { enabled: !kd.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
    displaced: Transition { enabled: !kd.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
}
