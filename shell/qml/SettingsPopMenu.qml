import QtQuick
import BCShell

// Menú de las opciones de Ajustes (SettingsApp.PopSel). «win» es la ventana de Ajustes
Item {
    id: popMenu
    property bool up: false
    property var cb: null
    property point anchor: Qt.point(0, 0)
    property int cur: 0
    property alias menu: popM
    visible: popM.opacity > 0.01
    function show(src, options, current, f) {
        cb = f
        popM.items = options.map((o, i) => ({ label: o, checked: i === current, cmd: String(i) }))
        anchor = src.mapToItem(popMenu, src.width, src.height / 2); cur = Math.max(0, current)
        up = true; popM.current = cur; popM.forceActiveFocus()
    }
    // Como en macOS: se cierra al cambiar de página o de tamaño, o al pasar a otra app (se quedaba flotando, lejos de su botón)
    onWidthChanged: up = false
    onHeightChanged: up = false
    Connections { target: win; function onActiveChanged() { if (!win.active) popMenu.up = false } function onPageChanged() { popMenu.up = false } }
    MouseArea { anchors.fill: parent; enabled: popMenu.up; acceptedButtons: Qt.AllButtons; onPressed: popMenu.up = false; onWheel: (w) => w.accepted = true }
    // La opción elegida queda justo sobre el botón; sin salirse nunca de la ventana
    MenuPopup { id: popM; solid: true
                enabled: popMenu.up; opacity: popMenu.up ? 1 : 0
                Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
                x: Math.max(win.sh + 8, Math.min(popMenu.width - win.sh - 8 - width, popMenu.anchor.x + 8 - width))
                y: Math.max(win.sh + 8, Math.min(popMenu.height - win.sh - 8 - height, popMenu.anchor.y - pad - (popMenu.cur + 0.5) * itemH))
                onActivated: (c) => { popMenu.up = false; if (popMenu.cb) popMenu.cb(parseInt(c)) }
                Keys.onEscapePressed: popMenu.up = false }
}
