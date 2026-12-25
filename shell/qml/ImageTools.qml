import QtQuick
import BCShell

// Capa de herramientas sobre la foto de Vista previa: Texto en vivo, Elevar al sujeto y Borrador.
// Mide y gira igual que la imagen; las posiciones de ImageLab van de 0 a 1.
Item {
    id: t
    property string path: ""              // imagen que se ve ahora (con los borrados aplicados)
    property string original: ""          // archivo del usuario
    property string mode: ""              // "" | text | subject | erase
    property var words: []
    property var subject: null            // { cutout, glow, x, y, w, h }
    // Lo último que hubo, para que se vaya con un fundido
    property var ws: []
    property var cut: null
    onWordsChanged: if (words.length) ws = words
    onSubjectChanged: if (subject) cut = subject
    property var steps: []                // versiones con borrados, para deshacer
    property real brush: 26               // radio del pincel en puntos de pantalla
    property bool brushHeld: false        // se arrastra el regulador: el tamaño va con el dedo; si no, llega solo
    Behavior on brush { enabled: !t.brushHeld; NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
    property string message: ""
    readonly property alias busy: lab.busy
    readonly property bool canRead: lab.canRead
    signal edited(string path)

    ImageLab {
        id: lab
        onTextReady: (p, w) => { if (p !== t.path || t.mode !== "text") return; t.words = t.level(w); if (w.length === 0) t.say(qsTr("No se ha encontrado texto en esta imagen")) }
        onSubjectReady: (p, c, g, b) => { if (p !== t.path || t.mode !== "subject") return; t.subject = { cutout: c, glow: g, x: b.x, y: b.y, w: b.width, h: b.height }; sweep.restart() }
        onErased: (p, r) => { if (p !== t.path) return; t.steps = t.steps.concat([r]); inkOut.restart(); t.edited(r) }
        onFailed: (p, m) => { inkOut.restart(); t.say(m); if (t.mode !== "erase") t.mode = "" }
    }
    function say(m) { message = m; msgT.restart() }
    Timer { id: msgT; interval: 3200; onTriggered: t.message = "" }

    function setMode(m) {
        if (mode === m) m = ""
        mode = m; words = []; subject = null; selA = selB = -1; stroke = []; ink.requestPaint()
        if (m === "text") { ws = []; lab.readText(path) }
        else if (m === "subject") { cut = null; lab.liftSubject(path) }
    }
    function reset() { mode = ""; words = []; subject = null; selA = selB = -1; stroke = []; steps = []; message = ""; ws = []; cut = null; lab.discard() }
    function undo() { if (steps.length === 0) return; const s = steps.slice(0, -1); steps = s; edited(s.length ? s[s.length - 1] : "") }
    function save(from, suffix) { say(lab.saveCopy(from, original, suffix) ? qsTr("Guardado junto al original") : qsTr("No se pudo guardar")) }
    function saveEdited() { if (steps.length) save(steps[steps.length - 1], qsTr("retocada")) }
    function saveSubject() { if (subject) save(subject.cutout, qsTr("sujeto")) }
    function copySubject() { if (!subject) return; lab.copyImage(subject.cutout); say(qsTr("Sujeto copiado")) }
    function copyImage() { lab.copyImage(path); say(qsTr("Imagen copiada")) }

    // ———— Texto en vivo ————
    property int selA: -1
    property int selB: -1
    readonly property int lo: Math.min(selA, selB)
    readonly property int hi: Math.max(selA, selB)
    // Todas las palabras de una línea comparten altura: la marca queda recta aunque unas letras suban y otras bajen
    function level(ws) {
        const l = {}
        for (const w of ws) { const e = l[w.line]; if (!e) l[w.line] = { a: w.y, b: w.y + w.h }; else { e.a = Math.min(e.a, w.y); e.b = Math.max(e.b, w.y + w.h) } }
        return ws.map((w) => ({ t: w.t, line: w.line, x: w.x, w: w.w, y: l[w.line].a, h: l[w.line].b - l[w.line].a }))
    }
    function textOf(a, b) {
        let s = ""
        for (let i = a; i <= b && i < words.length; ++i) s += (i > a ? (words[i].line !== words[i - 1].line ? "\n" : " ") : "") + words[i].t
        return s
    }
    readonly property string selected: lo >= 0 ? textOf(lo, hi) : ""
    readonly property string link: { const m = selected.match(/^\s*((https?:\/\/|www\.)\S+|\S+@\S+\.\S+)\s*$/i); return m ? (m[1].indexOf("@") > 0 && m[1].indexOf("/") < 0 ? "mailto:" + m[1] : m[1].indexOf("http") === 0 ? m[1] : "https://" + m[1]) : "" }
    function copyText() { const s = selected !== "" ? selected : textOf(0, words.length - 1); if (s === "") return; Quick.copyText(s); say(selected !== "" ? qsTr("Texto copiado") : qsTr("Todo el texto copiado")) }
    function selectAll() { if (words.length) { selA = 0; selB = words.length - 1 } }
    function wordAt(px, py, near) {
        const x = px / width, y = py / height; let best = -1, bd = near ? 1e9 : 0.0001
        for (let i = 0; i < words.length; ++i) {
            const w = words[i], dx = Math.max(w.x - x, 0, x - w.x - w.w), dy = Math.max(w.y - y, 0, y - w.y - w.h) * 2.5, d = dx * dx + dy * dy
            if (d < bd) { bd = d; best = i }
        }
        return best
    }
    Rectangle { anchors.fill: parent; color: "black"; opacity: t.mode === "text" && t.words.length > 0 ? 0.30 : t.mode === "subject" && t.subject ? 0.55 : 0; visible: opacity > 0.005
                Behavior on opacity { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
    Item {
    anchors.fill: parent
    opacity: t.mode === "text" && t.words.length ? 1 : 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
    Repeater {
        model: t.ws
        Rectangle {
            required property var modelData
            required property int index
            readonly property bool sel: index >= t.lo && index <= t.hi && t.lo >= 0
            // La marca llega hasta la palabra siguiente de la misma línea: la selección se ve continua
            readonly property var next: index + 1 < t.ws.length && t.ws[index + 1].line === modelData.line ? t.ws[index + 1] : null
            readonly property real pad: Math.min(4, modelData.h * t.height * 0.16)
            readonly property bool first: index === 0 || !t.ws[index - 1] || t.ws[index - 1].line !== modelData.line
            readonly property real x1: next && next.x > modelData.x ? next.x * t.width : (modelData.x + modelData.w) * t.width + pad
            x: Math.round(modelData.x * t.width - (first ? pad : 0)); y: modelData.y * t.height - pad
            width: Math.round(x1) - x
            height: modelData.h * t.height + 2 * pad
            radius: next ? 0 : 3
            color: sel ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : Qt.rgba(1, 1, 1, 0.20)
        }
    }
    }
    MouseArea {
        id: textMa
        enabled: t.mode === "text" && t.words.length > 0; anchors.fill: parent; hoverEnabled: enabled; preventStealing: true
        property bool over: false
        cursorShape: over ? Qt.IBeamCursor : Qt.ArrowCursor
        onPressed: (m) => { const w = t.wordAt(m.x, m.y, false); t.selA = t.selB = w }
        onPositionChanged: (m) => { if (pressed) { if (t.selA >= 0) t.selB = t.wordAt(m.x, m.y, true) } else over = t.wordAt(m.x, m.y, false) >= 0 }
        onDoubleClicked: (m) => {       // doble clic: la línea entera
            const w = t.wordAt(m.x, m.y, false); if (w < 0) return
            let a = w, b = w; const l = t.words[w].line
            while (a > 0 && t.words[a - 1].line === l) --a
            while (b + 1 < t.words.length && t.words[b + 1].line === l) ++b
            t.selA = a; t.selB = b }
    }

    // ———— Sujeto: sube un poco, con un contorno de luz que lo recorre ————
    Item {
        id: lift
        readonly property bool on: t.mode === "subject" && t.subject !== null
        visible: on || up > 0.01
        anchors.fill: parent
        property real up: on ? 1 : 0
        Behavior on up { id: bh1; NumberAnimation { duration: bh1.targetValue === 1 ? Theme.tSlower : Theme.tBase; easing: bh1.targetValue === 1 ? Theme.springBouncy : Theme.springSmooth } }
        Image { id: glow; anchors.fill: parent; source: t.cut ? "file://" + t.cut.glow : ""; smooth: true; opacity: 0.30 * lift.up; cache: false }
        Item {          // banda brillante que cruza la silueta
            id: band
            property real p: -0.4
            x: p * t.width; width: t.width * 0.4; height: t.height; clip: true; visible: sweep.running
            Image { x: -band.x; width: t.width; height: t.height; source: glow.source; smooth: true; cache: false }
        }
        SequentialAnimation { id: sweep; NumberAnimation { target: band; property: "p"; from: -0.4; to: 1.0; duration: Theme.d(900); easing.type: Easing.InOutSine } }
        Image {
            id: person
            readonly property var s: t.cut || ({ x: 0, y: 0, w: 0, h: 0, cutout: "" })
            source: s.cutout !== "" ? "file://" + s.cutout : ""; cache: false; smooth: true; mipmap: true
            x: s.x * t.width; y: s.y * t.height - 5 * lift.up; width: s.w * t.width; height: s.h * t.height
            transform: Scale { origin.x: person.s.w * t.width / 2; origin.y: person.s.h * t.height; xScale: 1 + 0.03 * lift.up; yScale: 1 + 0.03 * lift.up }
        }
        MouseArea { anchors.fill: parent; enabled: lift.on; onClicked: t.setMode("") }
    }

    // ———— Borrador: se pinta lo que sobra y se rellena al soltar ————
    property var stroke: []
    Canvas {
        id: ink
        anchors.fill: parent; visible: t.mode === "erase"
        opacity: pulse.v * pulse.k
        QtObject { id: pulse; property real v: 0.75; property real k: 1
                   SequentialAnimation on v { running: lab.busy && t.mode === "erase"; loops: Animation.Infinite; NumberAnimation { to: 0.35; duration: 420; easing.type: Easing.InOutSine } NumberAnimation { to: 0.75; duration: 420; easing.type: Easing.InOutSine } } }
        // Lo pintado se apaga mientras aparece la foto retocada
        NumberAnimation { id: inkOut; target: pulse; property: "k"; to: 0; duration: Theme.tBase; easing.type: Easing.OutQuad; onFinished: { t.stroke = []; ink.requestPaint(); fresh.start() } }
        Timer { id: fresh; interval: 50; onTriggered: { pulse.k = 1; pulse.v = 0.75 } }
        onPaint: {
            const c = getContext("2d"); c.clearRect(0, 0, width, height)
            const p = t.stroke; if (p.length < 2) return
            c.lineWidth = 2 * t.brush; c.lineCap = "round"; c.lineJoin = "round"; c.strokeStyle = Qt.rgba(1, 0.32, 0.62, 1)
            c.beginPath(); c.moveTo(p[0] * width, p[1] * height); c.lineTo(p[0] * width + 0.1, p[1] * height)
            for (let i = 2; i + 1 < p.length; i += 2) c.lineTo(p[i] * width, p[i + 1] * height)
            c.stroke()
        }
    }
    MouseArea {
        id: ema
        anchors.fill: parent; enabled: t.mode === "erase" && !lab.busy; hoverEnabled: t.mode === "erase"; preventStealing: true
        cursorShape: Qt.BlankCursor
        onPressed: (m) => { inkOut.stop(); fresh.stop(); pulse.k = 1; pulse.v = 0.75; t.stroke = [m.x / width, m.y / height]; ink.requestPaint() }
        onPositionChanged: (m) => { if (!pressed) return; t.stroke = t.stroke.concat([m.x / width, m.y / height]); ink.requestPaint() }
        onReleased: if (t.stroke.length) lab.erase(t.path, [{ r: t.brush / width, pts: t.stroke }])
        onWheel: (w) => t.brush = Math.max(6, Math.min(90, t.brush + (w.angleDelta.y > 0 ? 3 : -3)))
        Rectangle { visible: opacity > 0; opacity: ema.containsMouse && ema.enabled ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: ema.mouseX - t.brush; y: ema.mouseY - t.brush; width: 2 * t.brush; height: width; radius: t.brush; color: Qt.rgba(1, 1, 1, 0.12); border.width: 1.5; border.color: "white" }
    }
    Component.onDestruction: lab.discard()
}
