import QtQuick
import BCShell

// Texto que cambia sin golpe (Iniciar ↔ Detener, un valor que se actualiza, un nombre que pasa a negrita): el de antes se
// apaga mientras entra el nuevo. Centrado si no se dice otra cosa (align).
// El segundo texto no existe hasta el primer cambio: en reposo pesa como uno normal.
Item {
    id: f
    property string text
    property color color: Theme.textPrimary
    property font font
    property real fit: 0                // ancho máximo: la letra encoge para caber (0 = la que toque)
    property int align: Text.AlignHCenter
    property int elide: Text.ElideNone  // con elide o wrap, el ancho lo pone quien lo usa
    property int wrap: Text.NoWrap
    property int lines: 1000
    property int least: 10             // con fit, lo menos que encoge
    property bool tabular: false       // cifras de ancho fijo
    property bool low: false           // pegado abajo en vez de centrado (cifras grandes que encogen)
    property int time: Theme.tFast
    property int style: Text.Normal
    property color styleColor: "black"
    property bool quiet: false          // mientras valga true, cambia sin fundir (al reutilizar una fila)
    readonly property bool bound: elide !== Text.ElideNone || wrap !== Text.NoWrap
    readonly property Item other: ld.item
    readonly property Item now: second && other ? other : ta      // el que se queda
    // El ancho es el del que se queda; el que se va puede asomar mientras se apaga
    implicitWidth: now.implicitWidth
    implicitHeight: fold ? Math.round(now.implicitHeight * part) : now.implicitHeight
    property bool fold: false           // sin texto no ocupa alto, y el alto entra y sale con él (una segunda línea que no siempre está)
    property real part: text !== "" ? 1 : 0
    Behavior on part { enabled: f.fold && f.ready; NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
    baselineOffset: now.y + now.baselineOffset
    property bool second: false
    property string a: ""
    property string b: ""
    property int wa: Font.Normal
    property int wb: Font.Normal
    property bool ready: false
    property Item last: null
    readonly property bool still: now.opacity === 1
    onStillChanged: if (still) Qt.callLater(put)       // al momento, «still» se mordería la cola
    onTextChanged: put()
    onFontChanged: put()
    function put() {
        const w = font.weight
        if (!ready || (text === (second ? b : a) && w === (second ? wb : wa))) return
        if (!visible || quiet || Theme.reduced) { if (second) { b = text; wb = w } else { a = text; wa = w } return }
        if (now.opacity < 1 && last !== null) {          // otro cambio a medio fundido: si el nuevo aún no se ve, se cambia ahí; si ya se ve, espera
            if (now.opacity < 0.25) { if (second) { b = text; wb = w } else { a = text; wa = w } }
            return
        }
        last = now; now.last = now.width; ld.active = true
        if (second) { a = text; wa = w; second = false } else { b = text; wb = w; second = true }
    }
    Component.onCompleted: { a = text; wa = font.weight; ready = true }
    component Side: Text {
        readonly property bool mine: f.now === this
        property real last: 0            // el que se va conserva su ancho: no se parte mientras se apaga
        anchors.verticalCenter: parent && !f.low ? parent.verticalCenter : undefined; anchors.bottom: parent && f.low ? parent.bottom : undefined
        Component.onCompleted: if (f.tabular) Theme.tabular(this)
        width: f.fit > 0 ? f.fit : !f.bound ? implicitWidth : mine ? f.width : last
        x: f.align === Text.AlignLeft ? 0 : f.align === Text.AlignRight ? f.width - width : (f.width - width) / 2
        horizontalAlignment: f.align; elide: f.elide; wrapMode: f.wrap; maximumLineCount: f.lines
        fontSizeMode: f.fit > 0 ? Text.HorizontalFit : Text.FixedSize; minimumPixelSize: f.least
        color: f.color; visible: opacity > 0; style: f.style; styleColor: f.styleColor
        font.family: f.font.family; font.pixelSize: f.font.pixelSize > 0 ? f.font.pixelSize : 13; font.letterSpacing: f.font.letterSpacing; font.italic: f.font.italic; font.strikeout: f.font.strikeout; font.underline: f.font.underline
        Behavior on opacity { NumberAnimation { duration: f.time; easing.type: Easing.OutQuad } }
    }
    Side { id: ta; text: f.a; font.weight: f.wa; opacity: f.second ? 0 : 1 }
    Loader { id: ld; anchors.fill: parent; active: false; sourceComponent: Side { text: f.b; font.weight: f.wb; opacity: f.second ? 1 : 0 } }
}
