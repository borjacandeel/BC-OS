import QtQuick
import QtQuick.Window

// Rectángulo redondeado con degradado y bordes suaves. El renderizador por software de Qt dibuja dentados los Rectangle con
// «radius» y «gradient» a la vez (máquinas virtuales): aquí lo pinta RoundProvider una vez y se guarda en la caché de imágenes.
Image {
    id: rg
    property real radius: 0
    property color from: "#888"
    property color to: "#444"
    property bool horizontal: false
    function hex(c) { return c.toString().slice(1) }
    // Al arrastrar el borde de la ventana se estira; se regenera al parar
    readonly property bool hold: Window.window !== null && Window.window.resizing === true
    property size px: Qt.size(0, 0)
    function fit() { if (width > 0 && height > 0 && (!hold || px.width === 0)) px = Qt.size(Math.max(1, Math.ceil(width)), Math.max(1, Math.ceil(height))) }
    // (después de este suceso: así ya se sabe si la ventana está cambiando de tamaño, y no se rehace al empezar a arrastrar)
    onWidthChanged: Qt.callLater(fit)
    onHeightChanged: Qt.callLater(fit)
    onHoldChanged: fit()
    Component.onCompleted: fit()
    smooth: !hold
    sourceSize: Qt.size(Math.max(1, px.width), Math.max(1, px.height))   // Qt lo multiplica por la escala de la pantalla
    source: px.width > 0 ? "image://redonda/degradado/" + radius.toFixed(1) + "@" + px.width + "/" + hex(from) + "/" + hex(to) + (horizontal ? "/h" : "/v") : ""
}
