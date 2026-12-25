import QtQuick
import BCShell

// Imagen que se prepara aparte y entra fundiéndose cuando llega; si ya estaba lista al crearse, sale puesta.
// (Para una imagen que cambia por otra, PicFade: aquí la de antes no se queda debajo.)
Image {
    id: f
    property real level: 1        // opacidad una vez puesta
    readonly property bool on: status === Image.Ready
    asynchronous: true
    opacity: on ? level : 0
    Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
}
