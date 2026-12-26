import QtQuick
import BCShell

// Campo numérico con flechas ▲▼ de macOS (NSStepper): clic para sumar o restar, mantener pulsado para repetir,
// flechas del teclado o la rueda del ratón, y se puede escribir el número.
Row {
    id: st
    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property int decimals: 0
    property bool wrap: false          // horas y minutos: de 59 pasa a 0
    property int digits: 0             // ceros a la izquierda («09»)
    property string suffix: ""
    property real fieldWidth: 44
    signal edited(real value)
    spacing: 4

    function text(v) {
        let s = v.toFixed(decimals); if (!Theme.english) s = s.replace(".", ",")
        while (s.length < digits) s = "0" + s
        return s
    }
    function set(v) {
        if (wrap) { const span = to - from + stepSize; v = from + ((((v - from) % span) + span) % span) }
        v = Math.max(from, Math.min(to, Math.round(v / stepSize) * stepSize))
        v = Number(v.toFixed(decimals))
        if (v !== value) { stepping = true; value = v; stepping = false; edited(v) }
        field.text = text(value)
    }
    function step(n) { set(value + n * stepSize) }
    property bool stepping: false
    onValueChanged: if (!field.activeFocus || stepping) { const t = text(value); if (t !== field.text) { was.text = field.text; turn.restart(); field.text = t } }
    // La cifra nueva entra mientras se apaga la de antes (al escribirla, no)
    ParallelAnimation {
        id: turn
        NumberAnimation { target: was; property: "opacity"; from: 1; to: 0; duration: Theme.tFast; easing.type: Easing.OutQuad }
        NumberAnimation { target: field; property: "opacity"; from: 0; to: 1; duration: Theme.tFast; easing.type: Easing.OutQuad }
    }

    Rectangle {
        width: st.fieldWidth; height: 24; radius: 6
        color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), "white")
        border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.11), Qt.rgba(0, 0, 0, 0.12))
        FieldInset { radius: parent.radius; focused: field.activeFocus }
        Text { id: was; anchors.fill: field; opacity: 0; visible: opacity > 0; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignRight; color: field.color; font: field.font }
        TextInput {
            id: field
            cursorDelegate: TextCursor {}
            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
            verticalAlignment: TextInput.AlignVCenter; horizontalAlignment: TextInput.AlignRight
            text: st.text(st.value) + ""
            color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13
            selectionColor: Theme.textSelection; selectedTextColor: color; selectByMouse: true; clip: true
            validator: RegularExpressionValidator { regularExpression: /-?[0-9]*([.,][0-9]*)?/ }
            onEditingFinished: { const v = parseFloat(text.replace(",", ".")); if (isNaN(v)) text = st.text(st.value); else st.set(v) }
            Keys.onUpPressed: st.step(1)
            Keys.onDownPressed: st.step(-1)
            onActiveFocusChanged: if (activeFocus) selectAll()
        }
        WheelHandler { onWheel: (e) => st.step(e.angleDelta.y > 0 ? 1 : -1) }
    }
    Text { visible: st.suffix !== ""; anchors.verticalCenter: parent.verticalCenter; text: st.suffix; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    // Las dos flechas en una cápsula estrecha, como macOS
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 15; height: 22; radius: 6
        color: Theme.tone(Qt.rgba(1, 1, 1, 0.12), "white")
        Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 1; border.color: Theme.tone(Qt.rgba(0, 0, 0, 0), Qt.rgba(0, 0, 0, 0.12)); visible: border.color.a > 0 }
        Line { x: 2; y: 11; width: parent.width - 4 }
        Repeater {
            model: [1, -1]
            Item {
                required property int modelData
                required property int index
                y: index * 11; width: 15; height: 11
                Rectangle { anchors.fill: parent; anchors.margins: 1; radius: 4; color: arr.pressed ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                Canvas {
                    anchors.centerIn: parent; width: 7; height: 4
                    property color ink: Theme.textPrimary
                    onInkChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"); c.reset(); c.strokeStyle = ink; c.lineWidth = 1.3; c.lineCap = "round"; c.lineJoin = "round"
                        c.beginPath()
                        if (modelData > 0) { c.moveTo(0.8, 3.4); c.lineTo(3.5, 0.8); c.lineTo(6.2, 3.4) } else { c.moveTo(0.8, 0.6); c.lineTo(3.5, 3.2); c.lineTo(6.2, 0.6) }
                        c.stroke()
                    }
                }
                MouseArea {
                    id: arr
                    anchors.fill: parent
                    onPressed: { st.step(modelData); rep.interval = 400; rep.start() }
                    onReleased: rep.stop()
                    onCanceled: rep.stop()
                    Timer { id: rep; repeat: true; onTriggered: { interval = 70; st.step(modelData) } }
                }
            }
        }
    }
}
