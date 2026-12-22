import QtQuick

// Rectángulo redondeado con degradado y bordes suaves. El renderizador por software de Qt dibuja dentados los Rectangle con
// «radius» y «gradient» a la vez (máquinas virtuales): aquí lo pinta RoundProvider una vez y se guarda en la caché de imágenes.
Image {
    id: rg
    property real radius: 0
    property color from: "#888"
    property color to: "#444"
    property bool horizontal: false
    function hex(c) { return c.toString().slice(1) }
    sourceSize: Qt.size(Math.max(1, Math.ceil(width)), Math.max(1, Math.ceil(height)))   // Qt lo multiplica por la escala de la pantalla
    source: width > 0 && height > 0 ? "image://redonda/degradado/" + radius.toFixed(1) + "@" + Math.max(1, Math.ceil(width)) + "/" + hex(from) + "/" + hex(to) + (horizontal ? "/h" : "/v") : ""
}
