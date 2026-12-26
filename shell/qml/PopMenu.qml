import QtQuick
import QtQuick.Window
import BCShell

// Menú emergente dentro de la ventana de una app (botones con ⌄, menús contextuales): cubre la ventana, se cierra al
// pulsar fuera o con Esc y no se sale nunca del marco. items: como en MenuPopup ({label, checked, disabled, cmd, items}).
//   PopMenu { id: menu }  …  menu.drop(boton, items, (cmd) => …)   |   menu.at(x, y, items, (cmd) => …)
Item {
    id: pm
    property bool up: false
    property var cb: null
    property point anchor: Qt.point(0, 0)
    property bool alignRight: false
    property int edge: Window.window ? Window.window.sh || 0 : 0      // sombra de la ventana: el menú no sale del marco
    parent: Window.window ? Window.window.contentItem : null
    anchors.fill: parent; z: 900
    visible: menu.opacity > 0.01
    // A mano y no con un enlace: al cerrarse uno puede abrirse otro en el mismo instante, y el enlace se quedaría con lo viejo
    onUpChanged: menu.opacity = up ? 1 : 0
    function open(p, items, f, right) { cb = f; menu.active = true; menu.item.items = items; alignRight = right === true; anchor = p; up = true; menu.item.forceActiveFocus() }
    function drop(src, items, f, right) { open(src.mapToItem(pm, right ? src.width : 0, src.height + 5), items, f, right) }
    function at(src, x, y, items, f) { open(src.mapToItem(pm, x, y), items, f, false) }
    function close() { up = false; if (menu.item) menu.item.openSub = -1 }
    MouseArea { anchors.fill: parent; enabled: pm.up; acceptedButtons: Qt.AllButtons; onPressed: pm.close(); onWheel: (w) => w.accepted = true }
    // El menú se carga la primera vez que se abre: abrir la app no paga por él
    Loader {
        id: menu; active: false; source: "MenuPopup.qml"
        opacity: 0
        Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
        x: Math.max(pm.edge + 6, Math.min(pm.width - pm.edge - 6 - width, pm.anchor.x - (pm.alignRight ? width : 0)))
        y: Math.max(pm.edge + 6, Math.min(pm.height - pm.edge - 6 - height, pm.anchor.y))
        onLoaded: { item.solid = true; item.activated.connect(c => { const f = pm.cb; pm.close(); if (f) f(c) }) }
        Keys.onEscapePressed: pm.close()
    }
}
