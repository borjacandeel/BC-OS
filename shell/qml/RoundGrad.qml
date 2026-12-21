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
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    function hex(c) { return c.toString().slice(1) }
    sourceSize: Qt.size(Math.max(1, Math.ceil(width * dpr)), Math.max(1, Math.ceil(height * dpr)))
    source: width > 0 && height > 0 ? "image://redonda/degradado/" + (radius * dpr).toFixed(1) + "/" + hex(from) + "/" + hex(to) + (horizontal ? "/h" : "/v") : ""
}
