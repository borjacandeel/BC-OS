import QtQuick
import BCShell

// Texto largo de solo lectura que se abre al instante: solo compone los renglones que se ven (un TextEdit con todo el texto
// retrasaba la ventana y la paraba al cambiar de tamaño). La selección es propia
// para poder cruzar renglones: arrastrar, doble clic (palabra), triple (renglón), ⇧clic, ⌘A y ⌘C.
ListView {
    id: lt
    property string text: ""
    property string family: Theme.fontMono
    property int size: 12
    property color ink: Theme.textPrimary
    property bool spacePages: true             // Espacio baja una página (en Vista rápida no: la cierra)
    readonly property var lines: text === "" ? [] : text.replace(/\r\n?/g, "\n").split("\n")
    // Selección: desde «a» hasta «b», en [renglón, columna]
    property var a: [0, 0]
    property var b: [0, 0]
    readonly property var lo: a[0] < b[0] || (a[0] === b[0] && a[1] <= b[1]) ? a : b
    readonly property var hi: lo === a ? b : a
    readonly property bool selected: lo[0] !== hi[0] || lo[1] !== hi[1]
    function clear() { a = [0, 0]; b = [0, 0] }
    function selectAll() { if (lines.length) { a = [0, 0]; b = [lines.length - 1, lines[lines.length - 1].length] } }
    function selectedText() {
        if (!selected) return ""
        if (lo[0] === hi[0]) return lines[lo[0]].slice(lo[1], hi[1])
        return [lines[lo[0]].slice(lo[1])].concat(lines.slice(lo[0] + 1, hi[0]), lines[hi[0]].slice(0, hi[1])).join("\n")
    }
    function copy() { if (selected) Quick.copyText(selectedText()) }
    // [renglón, columna] bajo un punto de la vista
    function at(x, y) {
        const cy = Math.max(0, Math.min(contentHeight + originY - 1, y + contentY))
        const i = indexAt(1, cy), it = i >= 0 ? itemAtIndex(i) : null
        return it ? [i, it.positionAt(x, cy - it.y)] : y < 0 ? [0, 0] : [Math.max(0, count - 1), lines.length ? lines[lines.length - 1].length : 0]
    }
    onTextChanged: { clear(); positionViewAtBeginning() }
    model: lines.length; reuseItems: true; clip: true; cacheBuffer: 200
    boundsBehavior: Flickable.DragAndOvershootBounds
    delegate: TextEdit {
        required property int index
        width: ListView.view.width; readOnly: true; enabled: false; textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap
        text: lt.lines[index] || ""; color: lt.ink; selectionColor: Theme.textSelection; selectedTextColor: Theme.label
        font.family: lt.family; font.pixelSize: lt.size; persistentSelection: true
        // Parte seleccionada de este renglón (un solo valor: con principio y fin por separado, uno de los dos llegaba tarde)
        readonly property point span: !lt.selected || index < lt.lo[0] || index > lt.hi[0] ? Qt.point(0, 0)
            : Qt.point(index === lt.lo[0] ? lt.lo[1] : 0, index === lt.hi[0] ? lt.hi[1] : (lt.lines[index] || "").length)
        property bool marking: false          // seleccionar también avisa de «texto cambiado»: sin esto se llamaría a sí misma
        function mark() {
            if (marking) return
            marking = true
            if (span.y > span.x) select(Math.min(span.x, length), Math.min(span.y, length)); else deselect()
            marking = false
        }
        onSpanChanged: mark(); onTextChanged: mark(); Component.onCompleted: mark()
    }
    MouseArea {
        id: ma
        parent: lt; anchors.fill: parent; cursorShape: Qt.IBeamCursor; preventStealing: true; acceptedButtons: Qt.LeftButton
        property int clicks: 0
        property real last: 0
        property point at0
        onPressed: (m) => {
            lt.forceActiveFocus()
            const now = Date.now(), near = Math.abs(m.x - at0.x) + Math.abs(m.y - at0.y) < 6
            clicks = near && now - last < Qt.styleHints.mouseDoubleClickInterval ? clicks + 1 : 1; last = now; at0 = Qt.point(m.x, m.y)
            const p = lt.at(m.x, m.y), t = lt.lines[p[0]] || ""
            if (clicks === 2) {
                let i = p[1], j = p[1]; const w = /[0-9A-Za-z_\u00aa-\uffff]/
                while (i > 0 && w.test(t[i - 1])) i--; while (j < t.length && w.test(t[j])) j++
                lt.a = [p[0], i]; lt.b = [p[0], j]
            } else if (clicks > 2) { lt.a = [p[0], 0]; lt.b = [p[0], t.length] }
            else if (m.modifiers & Qt.ShiftModifier) lt.b = p
            else { lt.a = p; lt.b = p }
        }
        onPositionChanged: (m) => { if (pressed && clicks === 1) lt.b = lt.at(m.x, m.y) }
        onWheel: (w) => w.accepted = false
        // Al arrastrar más allá del borde, el texto sigue pasando y la selección con él
        Timer {
            interval: 16; repeat: true; running: ma.pressed && ma.clicks === 1 && (ma.mouseY < 0 || ma.mouseY > ma.height)
            onTriggered: {
                const d = ma.mouseY < 0 ? ma.mouseY : ma.mouseY - ma.height, top = lt.originY, end = Math.max(top, lt.originY + lt.contentHeight - lt.height)
                lt.contentY = Math.max(top, Math.min(end, lt.contentY + Math.max(-40, Math.min(40, d / 3))))
                lt.b = lt.at(ma.mouseX, d < 0 ? 1 : lt.height - 1)
            }
        }
    }
    Keys.onPressed: (e) => {
        const page = lt.height * 0.9, end = Math.max(originY, originY + contentHeight - height)
        if (e.matches(StandardKey.Copy)) copy()
        else if (e.matches(StandardKey.SelectAll)) selectAll()
        else if (e.key === Qt.Key_PageDown || (spacePages && e.key === Qt.Key_Space)) contentY = Math.min(end, contentY + page)
        else if (e.key === Qt.Key_PageUp) contentY = Math.max(originY, contentY - page)
        else if (e.key === Qt.Key_Home) positionViewAtBeginning()
        else if (e.key === Qt.Key_End) positionViewAtEnd()
        else return
        e.accepted = true
    }
}
