import QtQuick
import BCShell

// Hoja de macOS sobre la ventana: velo, tarjeta que llega con un punto de muelle y alto que se ajusta solo a lo que lleva dentro.
//   SheetCard { id: hoja; anchors.fill: parent; topInset: win.titlebarHeight; sheetWidth: 420; Column { width: hoja.inner; … } }
Item {
    id: s
    property bool open: false
    property real topInset: 0
    property real sheetWidth: 420
    property real pad: 22
    readonly property real inner: sheetWidth - 2 * pad
    default property alias content: box.data
    signal escaped()
    z: 950; visible: opacity > 0; opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durSheet * 0.6) } }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) s.escaped(); e.accepted = true }
    onEscaped: open = false
    SheetScrim { anchors.fill: parent; anchors.topMargin: -s.topInset; level: 0.4 }
    MouseArea { anchors.fill: parent; anchors.topMargin: -s.topInset; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    Rectangle {
        width: s.sheetWidth; height: Math.ceil(box.childrenRect.height) + 2 * s.pad; radius: Theme.sheetRadius; anchors.horizontalCenter: parent.horizontalCenter; y: Math.max(4, Math.round((parent.height - s.topInset - height) * 0.42))
        color: Qt.rgba(Theme.windowBg.r, Theme.windowBg.g, Theme.windowBg.b, 1); border.width: 1; border.color: Theme.hairline; clip: true
        Behavior on height { enabled: s.visible && s.opacity === 1; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        scale: s.open ? 1 : 0.95; Behavior on scale { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 280 : 150); easing: bh1.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
        Item { id: box; x: s.pad; y: s.pad; width: s.inner; height: childrenRect.height }
    }
    SheetGuard { sheet: s }
}
