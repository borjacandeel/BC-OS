import QtQuick
import BCShell

// Foto del usuario en un círculo o, sin foto, su inicial. La misma en inicio de sesión, bloqueo, menús y Ajustes.
Item {
    id: av
    property string user
    property string display: user
    property color from: "#8E9BB2"
    property color to: "#5A6478"
    property color ink: "white"
    property real rim: 0                 // borde claro (inicio de sesión)
    property color rimColor: Qt.rgba(1, 1, 1, 0.28)
    property string photo: user !== "" ? Settings.userPhoto(user) : ""
    Connections { target: Settings; function onPhotoChanged() { av.photo = av.user !== "" ? Settings.userPhoto(av.user) : "" } }
    width: 38; height: width
    RoundGrad { visible: pic.cover < 1 && av.from.a > 0; anchors.fill: parent; radius: width / 2; from: av.from; to: av.to }
    Text { visible: pic.cover < 1; anchors.centerIn: parent; text: av.display ? av.display.charAt(0).toUpperCase() : "?"
           color: av.ink; font.family: Theme.fontFamily; font.pixelSize: Math.round(av.width * 0.45); font.weight: Font.DemiBold }
    // Ya guardada en círculo (Settings.setUserPhoto): sin recortes al dibujar. Al cambiarla o quitarla se funde
    PicFade { id: pic; anchors.fill: parent; source: av.photo; px: Qt.size(Math.ceil(width), Math.ceil(height)); instant: true; sync: true }
    Rectangle { visible: av.rim > 0; anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: av.rim; border.color: av.rimColor }
}
