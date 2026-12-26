import QtQuick
import BCShell

// Selector de color de macOS (panel Colores, rueda): rueda de tono y saturación, deslizador de brillo, colores
// rápidos y el código hexadecimal. Va dentro de un Popover (ColorWell) o donde haga falta.
Column {
    id: cp
    property color value: Theme.blue
    signal picked(color value)
    spacing: 10
    width: 212
    // Colores rápidos (fila de abajo del panel de macOS)
    property var swatches: [Theme.red, Theme.orange, Theme.yellow, Theme.green, Theme.cyan, Theme.blue, "#5E5CE6", Theme.purple, Theme.pink, "#AC8E68", Theme.gray, "#FFFFFF"]

    // Tono, saturación y brillo actuales (el brillo se conserva aunque el color se vuelva gris)
    property real h: 0.6
    property real s: 0.9
    property real v: 1
    property bool _sync: false
    function fromValue() {
        if (_sync) return
        const c = Qt.color(value)
        if (c.hsvSaturation > 0.001 && c.hsvHue >= 0) h = c.hsvHue
        s = c.hsvSaturation; v = c.hsvValue
    }
    function emit() { _sync = true; value = Qt.hsva(h, s, v, 1); _sync = false; picked(value) }
    onValueChanged: fromValue()
    Component.onCompleted: fromValue()
    function hex(c) { const q = Qt.color(c); const f = x => ("0" + Math.round(x * 255).toString(16)).slice(-2); return ("#" + f(q.r) + f(q.g) + f(q.b)).toUpperCase() }

    Item {
        width: parent.width; height: 150
        Canvas {
            id: wheel
            anchors.horizontalCenter: parent.horizontalCenter
            width: 150; height: 150
            renderStrategy: Canvas.Cooperative
            onPaint: {
                const c = getContext("2d"), r = width / 2
                c.reset()
                // Tono alrededor (0° = rojo a la derecha, como macOS, en sentido antihorario)
                const g = c.createConicalGradient(r, r, 0)
                for (let i = 0; i <= 12; ++i) g.addColorStop(i / 12, Qt.hsva((i / 12) % 1, 1, 1, 1))
                c.fillStyle = g
                c.beginPath(); c.arc(r, r, r - 1, 0, 2 * Math.PI); c.fill()
                // Saturación: blanco en el centro
                const w = c.createRadialGradient(r, r, 0, r, r, r - 1)
                w.addColorStop(0, "white"); w.addColorStop(1, Qt.rgba(1, 1, 1, 0))
                c.fillStyle = w
                c.beginPath(); c.arc(r, r, r - 1, 0, 2 * Math.PI); c.fill()
            }
            // Oscurecido según el brillo
            Rectangle { anchors.fill: parent; radius: width / 2; color: "black"; opacity: 1 - cp.v }
            Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.14) }
            // Tirador
            Rectangle {
                readonly property real a: cp.h * 2 * Math.PI
                x: Math.round(wheel.width / 2 + Math.cos(a) * cp.s * (wheel.width / 2 - 2) - width / 2)
                y: Math.round(wheel.height / 2 - Math.sin(a) * cp.s * (wheel.height / 2 - 2) - height / 2)
                width: 16; height: 16; radius: 8; color: cp.value
                border.width: 2.5; border.color: "white"
                Rectangle { anchors.fill: parent; anchors.margins: -1; radius: width / 2; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.24) }
            }
            MouseArea {
                anchors.fill: parent
                preventStealing: true
                function pick(m) {
                    const dx = m.x - wheel.width / 2, dy = wheel.height / 2 - m.y, r = wheel.width / 2 - 2
                    let a = Math.atan2(dy, dx) / (2 * Math.PI); if (a < 0) a += 1
                    cp.h = a; cp.s = Math.min(1, Math.hypot(dx, dy) / r)
                    if (cp.v < 0.05) cp.v = 1
                    cp.emit()
                }
                onPressed: (m) => pick(m)
                onPositionChanged: (m) => pick(m)
            }
        }
    }
    // Brillo
    Item {
        width: parent.width; height: 16
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 8; radius: 4
            gradient: Gradient { orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "black" }
                GradientStop { position: 1; color: Qt.hsva(cp.h, cp.s, 1, 1) } }
            border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.14)
        }
        Rectangle {
            x: Math.round(cp.v * (parent.width - width)); anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16; radius: 8; color: "white"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.2)
        }
        MouseArea {
            anchors.fill: parent; preventStealing: true
            function pick(m) { cp.v = Math.max(0, Math.min(1, (m.x - 8) / (width - 16))); cp.emit() }
            onPressed: (m) => pick(m)
            onPositionChanged: (m) => pick(m)
        }
    }
    // Colores rápidos
    Grid {
        columns: 6; spacing: 6
        anchors.horizontalCenter: parent.horizontalCenter
        Repeater {
            model: cp.swatches
            Rectangle {
                required property string modelData
                width: 30; height: 18; radius: 6; color: modelData
                border.width: cp.hex(cp.value) === modelData.toUpperCase() ? 2 : 1
                border.color: cp.hex(cp.value) === modelData.toUpperCase() ? Theme.textPrimary : Qt.rgba(0, 0, 0, 0.2); Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
                MouseArea { anchors.fill: parent; onClicked: { cp.value = parent.modelData; cp.picked(cp.value) } }
            }
        }
    }
    // Muestra y código
    Row {
        spacing: 8
        Rectangle { width: 44; height: 24; radius: 6; color: cp.value; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.14) }
        Text { anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(implicitWidth); text: qsTr("Hex"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        Rectangle {
            width: cp.width - 44 - 8 - 8 - 26 - 8 - 26; height: 24; radius: 6
            color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), "white")
            border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.11), Qt.rgba(0, 0, 0, 0.12))
            FieldInset { radius: parent.radius; focused: hexIn.activeFocus }
            TextInput {
                id: hexIn
                cursorDelegate: TextCursor {}
                anchors.fill: parent; anchors.leftMargin: 8; verticalAlignment: TextInput.AlignVCenter
                text: cp.hex(cp.value); color: Theme.textPrimary; font.family: Theme.fontMono; font.pixelSize: 12
                selectionColor: Theme.textSelection; selectedTextColor: color; selectByMouse: true
                validator: RegularExpressionValidator { regularExpression: /#?[0-9A-Fa-f]{0,6}/ }
                onEditingFinished: { const t = text.startsWith("#") ? text : "#" + text; if (/^#[0-9A-Fa-f]{6}$/.test(t)) { cp.value = t; cp.picked(cp.value) } else text = cp.hex(cp.value) }
            }
        }
        // Cuentagotas: congela la pantalla y abre la lupa de píxeles
        Rectangle {
            width: 26; height: 24; radius: 6; anchors.verticalCenter: parent.verticalCenter
            color: dropMa.containsMouse ? Theme.tileFill : Theme.off(Theme.tileFill); Behavior on color { ColorAnimation { duration: Theme.cPress } }
            Icon { anchors.centerIn: parent; name: "color-select-symbolic"; size: 15; color: Theme.textPrimary }
            MouseArea { id: dropMa; anchors.fill: parent; hoverEnabled: true; onClicked: Quick.capture("cuentagotas", "") }
            Tip { text: qsTr("Cuentagotas") }
        }
    }
    Connections {
        target: Quick
        function onCaptured(tag, path, ok) { if (tag === "cuentagotas" && ok) { dropper.shot = ""; dropper.active = true; dropper.path = path } }
    }
    Loader {
        id: dropper
        property string path: ""
        property string shot: ""
        active: false
        sourceComponent: EyeDropper {
            shot: dropper.path
            onPicked: (c) => { cp.value = c; cp.picked(cp.value); dropper.active = false }
            onCancelled: dropper.active = false
            onClosing: dropper.active = false
        }
    }
}
