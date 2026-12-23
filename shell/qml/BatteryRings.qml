import QtQuick
import QtQuick.Shapes
import BCShell

// Baterías de macOS 27 (widget mediano 344×164): hasta cuatro aros de 64 con el símbolo del dispositivo y el porcentaje debajo.
Item {
    id: br
    property real u: 1
    readonly property bool small: width < px(220)      // pequeño: dos filas de dos, sin porcentaje
    function px(v) { return Math.round(v * u) }
    readonly property var devs: Batteries.devices.filter(d => d.percent >= 0).slice(0, 4)
    Repeater {
        model: 4
        Item {
            id: it
            required property int index
            readonly property var dev: index < br.devs.length ? br.devs[index] : null
            readonly property real pct: dev ? dev.percent : 0
            property real shown: pct
            Behavior on shown { NumberAnimation { duration: Theme.d(500); easing: Theme.springSmooth } }
            x: br.small ? br.width / 2 + (index % 2 ? 1 : -1) * br.px(35) - width / 2 : br.px(51) + index * (br.width - br.px(102)) / 3 - width / 2
            y: br.small ? br.height / 2 + (index > 1 ? 1 : -1) * br.px(35) - br.px(67) : 0
            width: br.px(76); height: br.height; scale: br.small ? 0.86 : 1; transformOrigin: Item.Top
            transform: Translate { y: br.small ? br.px(67) * 0.14 : 0 }
            Shape {
                x: (parent.width - width) / 2; y: br.px(67) - height / 2; width: br.px(66); height: width
                ShapePath { strokeColor: Theme.dark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.10); strokeWidth: br.px(6); fillColor: "transparent"
                            PathAngleArc { centerX: br.px(33); centerY: br.px(33); radiusX: br.px(29); radiusY: br.px(29); startAngle: 0; sweepAngle: 360 } }
                ShapePath { strokeColor: !it.dev ? "transparent" : it.pct <= 20 && !it.dev.charging ? Theme.systemRed : Theme.dark ? Theme.green : "#34C759"; strokeWidth: br.px(6); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: br.px(33); centerY: br.px(33); radiusX: br.px(29); radiusY: br.px(29); startAngle: -90; sweepAngle: Math.max(0.5, 3.6 * it.shown) } }
            }
            // Rayo sobre el aro mientras carga
            Rectangle { visible: !!it.dev && it.dev.charging; x: (parent.width - width) / 2; y: br.px(38) - height / 2; width: br.px(14); height: width; radius: width / 2; color: Theme.dark ? "#1E1E1F" : "#F2F2F4"
                        Icon { anchors.centerIn: parent; name: "preferences-system-power-symbolic"; size: br.px(13); color: Theme.dark ? Theme.green : "#34C759" } }
            Icon { visible: !!it.dev; x: (parent.width - width) / 2; y: br.px(67) - height / 2; size: br.px(30); color: Theme.label
                   name: !it.dev ? "laptop-fill-symbolic" : ({ laptop: "laptop-fill-symbolic", mouse: "input-mouse-fill-symbolic", keyboard: "input-keyboard-fill-symbolic", headphones: "audio-headphones-fill-symbolic",
                                                               phone: "phone-fill-symbolic", gamepad: "input-gaming-fill-symbolic" })[it.dev.kind] || "battery-level-80-symbolic" }
            Text { visible: !!it.dev && !br.small; anchors.horizontalCenter: parent.horizontalCenter; y: br.px(122) - height / 2; text: it.pct + " %"; color: Theme.label; font.family: Theme.font; font.pixelSize: br.px(16); font.weight: Font.Medium }
        }
    }
    Text { visible: br.devs.length === 0; anchors.centerIn: parent; text: qsTr("Ningún dispositivo con batería"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: br.px(13) }
}
