import QtQuick
import BCShell

// Cambiar el nombre en su sitio, como en el Finder: una sola caja por ventana, que se coloca sobre el nombre del
// elemento (así las celdas no llevan un campo de texto cada una). `find()` devuelve { item, x, y, w, center }.
Rectangle {
    id: r
    property string path: ""
    property var find: null
    property real minW: 0
    property real maxW: 0
    property bool center: false
    property bool moving: false
    signal finished(string newPath)
    signal closed()
    visible: path !== "" && parent !== null
    z: 5
    width: Math.max(Math.min(60, maxW), minW, Math.min(maxW, input.contentWidth + 14)); height: 21; radius: 4
    color: Theme.dark ? "#1E1E1E" : "white"; border.width: 2; border.color: Theme.accent
    property real cx: 0
    x: center ? Math.round(cx - width / 2) : cx
    function begin(p) {
        moving = true; path = p
        const n = p.substring(p.lastIndexOf("/") + 1), d = n.lastIndexOf(".")
        input.text = n
        place()
        input.select(d > 0 && !Files.infoForPath(p).isDir ? d : n.length, 0)
    }
    // También tras rehacerse la lista (cambia la carpeta por debajo): la caja vuelve a su elemento con lo escrito
    function place() {
        if (path === "") return
        const t = find(path)
        if (!t) { path = ""; parent = null; closed(); return }
        moving = true
        parent = t.item; cx = t.x; y = t.y; maxW = t.w; center = !!t.center
        input.forceActiveFocus()
        Qt.callLater(() => r.moving = false)
    }
    function end(keep) {
        if (path === "") return
        const p = path, n = input.text.trim()
        path = ""; parent = null
        const to = p.substring(0, p.lastIndexOf("/") + 1) + n
        finished(keep && n !== "" && Files.renamePath(p, n) ? to : p)
        closed()
    }
    Connections { target: Files; enabled: r.path !== ""; function onCountChanged() { r.moving = true; Qt.callLater(r.place) } }
    TextInput {
        id: input
        cursorDelegate: TextCursor {}
        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6; verticalAlignment: TextInput.AlignVCenter; clip: true
        horizontalAlignment: r.center ? TextInput.AlignHCenter : TextInput.AlignLeft
        color: Theme.textPrimary; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
        font.family: Theme.fontFamily; font.pixelSize: r.center ? 12 : 13
        onAccepted: r.end(true)
        Keys.onEscapePressed: r.end(false)
        Keys.onTabPressed: r.end(true)
        onActiveFocusChanged: if (!activeFocus && !r.moving && r.parent) r.end(true)
    }
}
