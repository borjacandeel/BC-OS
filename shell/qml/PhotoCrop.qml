import QtQuick
import BCShell

// Marco de recorte sobre la foto (del tamaño exacto de la foto en pantalla): esquinas y bordes para cambiarlo, dentro para
// moverlo, con la regla de los tercios mientras se arrastra.
Item {
    id: cb
    property var crop: ({ x: 0, y: 0, w: 1, h: 1 })
    property real lock: 0                  // proporción fija (ancho / alto en píxeles); 0 = libre
    signal moved(var c)
    signal released()
    readonly property real k: lock > 0 && height > 0 ? lock * height / width : 0      // la misma, en fracciones de la foto
    readonly property real cx: crop.x * width
    readonly property real cy: crop.y * height
    readonly property real cw: crop.w * width
    readonly property real ch: crop.h * height
    property bool busy: false
    component Shade: Rectangle { color: Qt.rgba(0, 0, 0, cb.busy ? 0.45 : 0.68); Behavior on color { ColorAnimation { duration: Theme.cBase } } }
    Shade { width: parent.width; height: cb.cy }
    Shade { y: cb.cy + cb.ch; width: parent.width; height: parent.height - y }
    Shade { y: cb.cy; width: cb.cx; height: cb.ch }
    Shade { x: cb.cx + cb.cw; y: cb.cy; width: parent.width - x; height: cb.ch }
    Item {
        x: cb.cx; y: cb.cy; width: cb.cw; height: cb.ch
        Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.9) }
        Item { anchors.fill: parent; opacity: cb.busy ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
               Repeater { model: 2; Rectangle { required property int index; x: parent.width * (index + 1) / 3; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, 0.45) } }
               Repeater { model: 2; Rectangle { required property int index; y: parent.height * (index + 1) / 3; height: 1; width: parent.width; color: Qt.rgba(1, 1, 1, 0.45) } } }
        Repeater {      // esquinas gruesas
            model: 4
            Item { required property int index; readonly property bool r: index % 2; readonly property bool b: index > 1
                   x: r ? parent.width : 0; y: b ? parent.height : 0
                   Rectangle { x: parent.r ? -17 : -3; y: parent.b ? 0 : -3; width: 20; height: 3; color: "white" }
                   Rectangle { x: parent.r ? 0 : -3; y: parent.b ? -17 : -3; width: 3; height: 20; color: "white" } }
        }
    }
    function drag(hx, hy, c0, dx, dy) {
        let l = c0.x, t = c0.y, r = c0.x + c0.w, b = c0.y + c0.h; const m = 0.05
        if (!hx && !hy) { l = Math.max(0, Math.min(1 - c0.w, l + dx)); t = Math.max(0, Math.min(1 - c0.h, t + dy)); return { x: l, y: t, w: c0.w, h: c0.h } }
        if (hx < 0) l = Math.max(0, Math.min(r - m, l + dx)); if (hx > 0) r = Math.min(1, Math.max(l + m, r + dx))
        if (hy < 0) t = Math.max(0, Math.min(b - m, t + dy)); if (hy > 0) b = Math.min(1, Math.max(t + m, b + dy))
        if (k > 0) {     // proporción fija: manda el lado que más se mueve, anclado en la esquina o el lado contrario
            let w = r - l, h = b - t
            if (!hy) h = w / k; else if (!hx) w = h * k; else if (w / k > h) h = w / k; else w = h * k
            const mw = !hx ? 2 * Math.min(l + (r - l) / 2, 1 - (l + (r - l) / 2)) : hx < 0 ? r : 1 - l, mh = !hy ? 2 * Math.min(t + (b - t) / 2, 1 - (t + (b - t) / 2)) : hy < 0 ? b : 1 - t
            const f = Math.min(1, mw / w, mh / h); w *= f; h *= f
            const mx = (l + r) / 2, my = (t + b) / 2
            if (!hx) { l = mx - w / 2 } else if (hx < 0) l = r - w; if (!hy) { t = my - h / 2 } else if (hy < 0) t = b - h
            return { x: Math.max(0, l), y: Math.max(0, t), w: w, h: h }
        }
        return { x: l, y: t, w: r - l, h: b - t }
    }
    MouseArea {
        id: ma
        anchors.fill: parent; anchors.margins: -14; hoverEnabled: true; preventStealing: true
        property int hx: 0; property int hy: 0; property point at0; property var c0: null
        function hit(x, y) { const px = x - 14, py = y - 14, g = 16; hx = Math.abs(px - cb.cx) < g ? -1 : Math.abs(px - cb.cx - cb.cw) < g ? 1 : 0; hy = Math.abs(py - cb.cy) < g ? -1 : Math.abs(py - cb.cy - cb.ch) < g ? 1 : 0
                             return px > cb.cx - g && px < cb.cx + cb.cw + g && py > cb.cy - g && py < cb.cy + cb.ch + g }
        property bool over: false
        cursorShape: !over ? Qt.ArrowCursor : hx * hy > 0 ? Qt.SizeFDiagCursor : hx * hy < 0 ? Qt.SizeBDiagCursor : hx ? Qt.SizeHorCursor : hy ? Qt.SizeVerCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPositionChanged: (e) => { if (!pressed) { over = hit(e.x, e.y); return } if (c0) cb.moved(cb.drag(hx, hy, c0, (e.x - at0.x) / cb.width, (e.y - at0.y) / cb.height)) }
        onPressed: (e) => { over = hit(e.x, e.y); if (!over) { e.accepted = false; return } at0 = Qt.point(e.x, e.y); c0 = { x: cb.crop.x, y: cb.crop.y, w: cb.crop.w, h: cb.crop.h }; cb.busy = true }
        onReleased: { c0 = null; cb.busy = false; cb.released() }
        onCanceled: { c0 = null; cb.busy = false }
    }
}
