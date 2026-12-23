import QtQuick

// Símbolo de expulsar (triángulo sobre una barra), dibujado: se ve nítido a cualquier escala
Canvas {
    id: g
    property color color: "white"
    onColorChanged: requestPaint()
    onPaint: {
        const c = getContext("2d"), w = width, h = height
        c.reset(); c.fillStyle = g.color; c.strokeStyle = g.color; c.lineJoin = "round"; c.lineWidth = w * 0.1
        c.beginPath(); c.moveTo(w * 0.5, h * 0.1); c.lineTo(w * 0.94, h * 0.6); c.lineTo(w * 0.06, h * 0.6); c.closePath(); c.fill(); c.stroke()
        c.fillRect(0, h * 0.78, w, h * 0.16)
    }
}
