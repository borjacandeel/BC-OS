import QtQuick
import BCShell

// Liquid Glass interactivo: un brillo especular suave que sigue al puntero sobre el vidrio y se funde al salir.
// Sin shaders: un halo radial pintado una sola vez (Canvas) que solo se desplaza; recortado hacia dentro del radio
// para que no asome por las esquinas redondeadas.
Item {
    id: gl
    property real radius: 0
    property real strength: Theme.dark ? 0.14 : 0.30
    anchors.fill: parent
    HoverHandler { id: hh }
    Item {
        anchors.fill: parent; anchors.margins: Math.round(gl.radius * 0.3); clip: true
        Canvas {
            id: spot
            width: Math.round(Math.max(80, Math.min(gl.height * 2.4, 260))); height: width
            x: hh.point.position.x - parent.x - width / 2; y: hh.point.position.y - parent.y - height / 2
            opacity: hh.hovered && !Settings.reduceTransparency ? gl.strength : 0
            visible: opacity > 0.002
            Behavior on opacity { NumberAnimation { duration: Theme.d(260); easing.type: Easing.OutCubic } }
            onWidthChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"), w = width
                c.reset()
                const g = c.createRadialGradient(w / 2, w / 2, 0, w / 2, w / 2, w / 2)
                g.addColorStop(0, "rgba(255,255,255,1)"); g.addColorStop(0.4, "rgba(255,255,255,0.4)"); g.addColorStop(1, "rgba(255,255,255,0)")
                c.fillStyle = g; c.fillRect(0, 0, w, w)
            }
        }
    }
}
