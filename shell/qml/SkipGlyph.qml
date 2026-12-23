import QtQuick
import BCShell

// Siguiente y anterior de macOS 27: dos triángulos seguidos
Item {
    id: sk
    property real u: 1
    property bool back: false
    width: Math.round(23 * u); height: Math.round(16 * u)
    transform: Scale { origin.x: sk.width / 2; xScale: sk.back ? -1 : 1 }
    Repeater { model: 2; Icon { required property int index; x: index * Math.round(9.5 * sk.u); size: Math.round(16 * sk.u); name: "media-playback-start-symbolic"; color: Theme.label } }
}
