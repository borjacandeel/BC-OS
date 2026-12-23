import QtQuick
import BCShell

// Confeti de celebración (como los efectos de Mensajes): papelitos de colores que saltan desde abajo y caen girando.
// Solo existe mientras cae; con «Reducir movimiento» no sale. Uso: Confetti { id: c; anchors.fill: parent }  c.fire()
Item {
    id: cf
    property int pieces: 90
    property real t: 0            // segundos
    property int seed: 0
    readonly property bool running: go.running
    function fire() { if (Theme.reduced) return; seed = Math.floor(Math.random() * 1e6); go.restart() }
    visible: go.running
    NumberAnimation { id: go; target: cf; property: "t"; from: 0; to: 3.4; duration: 3400 }
    function rnd(i, k) { const x = Math.sin((i + 1) * 127.1 + k * 311.7 + cf.seed) * 43758.5453; return x - Math.floor(x) }
    Repeater {
        model: go.running ? cf.pieces : 0
        Rectangle {
            required property int index
            readonly property real side: index % 2 ? 1 : 0
            readonly property real vx: (side ? -1 : 1) * cf.width * (0.08 + 0.62 * cf.rnd(index, 1))
            readonly property real vy: -cf.height * (1.15 + 0.85 * cf.rnd(index, 2))
            readonly property real late: 0.18 * cf.rnd(index, 3)
            readonly property real w: Math.max(0, cf.t - late)
            readonly property real drag: 1 - Math.exp(-1.9 * w)           // el aire frena el papel
            readonly property real spin: 2 + 6 * cf.rnd(index, 4)
            readonly property real s: 6 + 6 * cf.rnd(index, 5)
            width: s; height: Math.max(1.5, s * (index % 3 ? 1.6 : 1) * Math.abs(Math.cos(w * spin)))   // se ve de canto al voltear
            radius: index % 5 === 0 ? s / 2 : 1.5
            x: (side ? cf.width : 0) + vx * drag / 1.1 + 14 * Math.sin(w * 3 + index); y: cf.height + (vy * drag / 1.9 * 1.55) + cf.height * 0.30 * w * w * 0.9
            color: [Theme.red, Theme.orange, Theme.yellow, Theme.green, Theme.blue, Theme.purple, "#FF6FB5"][index % 7]
            rotation: (Math.floor(cf.rnd(index, 6) * 4) - 2) * 18 + w * 60 * (index % 2 ? 1 : -1)
            opacity: Math.min(1, Math.max(0, (3.3 - cf.t) * 1.6)); antialiasing: true
        }
    }
}
