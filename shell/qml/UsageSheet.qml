import QtQuick
import BCShell

// Hojas de Tiempo de uso: el código, un límite (qué apps y cuánto tiempo) y la lista de apps siempre permitidas.
//   UsageSheet { id: hoja; anchors.fill: parent; topInset: … }   …   hoja.guard(() => …)   hoja.limit({…})   hoja.pick()   hoja.newCode()
Item {
    id: u
    property real topInset: 0
    property string key: ""                 // código bueno, mientras se sigue en Tiempo de uso
    // Con código puesto, los cambios lo piden una vez
    function guard(f) { if (!Usage.hasCode || key !== "") f(); else code.start("pedir", f) }
    function newCode() { code.start("nuevo", null) }
    function limit(l) { lim.edit(l) }
    function pick() { free.start() }

    // ---- Código
    SheetCard {
        id: code
        anchors.fill: parent; topInset: u.topInset; sheetWidth: 320
        property string step: "pedir"       // pedir | nuevo | repetir
        property string drawn: "pedir"
        property string first: ""
        property var then: null
        property int wait: 0
        function start(s, f) { step = drawn = s; then = f; first = ""; cf.clear(); wait = Usage.codeWait(); open = true; focusT.restart() }
        function go(s) { step = s; codeSw.run(1) }
        Timer { id: focusT; interval: 60; onTriggered: cf.focusIt() }
        Timer { interval: 1000; repeat: true; running: code.open && code.wait > 0; onTriggered: { code.wait = Usage.codeWait(); if (code.wait === 0) focusT.restart() } }
        Swap { id: codeSw; target: codeC; shift: 18; onSwap: { code.drawn = code.step; cf.clear(); focusT.restart() } }
        Column {
            id: codeC
            width: code.inner; spacing: 12
            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "hourglass-symbolic"; size: 34; color: Theme.accent }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold
                   text: code.drawn === "pedir" ? qsTr("Escribe el código de Tiempo de uso") : code.drawn === "nuevo" ? qsTr("Elige un código de cuatro cifras") : qsTr("Vuelve a escribir el código") }
            CodeField { id: cf; anchors.horizontalCenter: parent.horizontalCenter; busy: code.wait > 0; onRejected: code.open = false
                onFilled: (c) => {
                    if (code.step === "pedir") { if (Usage.tryCode(c)) { u.key = c; code.open = false; if (code.then) code.then() } else { fail(); code.wait = Usage.codeWait() } }
                    else if (code.step === "nuevo") { code.first = c; code.go("repetir") }
                    else if (c === code.first) { Usage.setCode(u.key, c); u.key = c; code.open = false }
                    else { fail(); code.first = ""; code.go("nuevo") }
                } }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; lineHeight: 1.1; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
                   text: code.wait > 0 ? qsTr("Demasiados intentos. Prueba dentro de %1 s.").arg(code.wait) : code.drawn === "pedir" ? qsTr("Hace falta para cambiar los límites.") : qsTr("Se pedirá para cambiar los límites y para seguir usando una app cuando se acabe su tiempo.") }
            PushBtn { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Cancelar"); onClicked: code.open = false }
        }
    }

    // ---- Un límite
    SheetCard {
        id: lim
        anchors.fill: parent; topInset: u.topInset; sheetWidth: 440; pad: 20
        property string uid: ""
        property bool active: true
        property bool each: false           // cada día el suyo
        property int day: 0
        property var min: [60, 60, 60, 60, 60, 60, 60]
        readonly property int now: min[each ? day : 0]
        onNowChanged: { hh.value = Math.floor(now / 60); mm.value = now % 60 }
        function edit(l) {
            uid = l.id || ""; active = l.on === undefined || l.on; list.reset(); list.apps = l.apps || []; list.cats = l.cats || []
            const m = l.min || [60]; min = m.length === 7 ? m.slice() : Array(7).fill(m[0]); each = min.some(x => x !== min[0]); day = (new Date().getDay() + 6) % 7; open = true; forceActiveFocus()
        }
        function put(v) { v = Math.max(5, Math.min(1435, v)); min = each ? min.map((x, i) => i === day ? v : x) : Array(7).fill(v) }
        function save() { if (!ok.enabled) return; Usage.setLimit({ id: uid, on: active, apps: list.apps, cats: list.cats, min: min }); open = false }
        Column {
            width: lim.inner; spacing: 14
            Text { text: lim.uid === "" ? qsTr("Añadir límite de uso") : qsTr("Editar límite de uso"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold }
            AppChecklist { id: list; width: parent.width; height: 264; withCats: true }
            Item {
                width: parent.width; height: Theme.toolH
                Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Tiempo máximo"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                Segmented { anchors.right: parent.right; options: [{ k: false, t: qsTr("Todos los días") }, { k: true, t: qsTr("Según el día") }]; current: lim.each; onPicked: (k) => { if (!k) lim.min = Array(7).fill(lim.min[lim.day]); lim.each = k } }
            }
            Desplegable {
                open: lim.each
                Row { spacing: 0
                    Repeater { model: 7
                        Item {
                            id: dd
                            required property int index
                            readonly property bool cur: lim.day === index
                            width: lim.inner / 7; height: 52
                            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 30; height: 30; radius: 15; color: dd.cur ? Theme.accent : ddM.containsMouse ? Theme.fillHover : Theme.tileFill; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                        Text { anchors.centerIn: parent; text: Theme.dayLetter(dd.index); color: dd.cur ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium } }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 35; text: Usage.span(lim.min[dd.index] * 60).replace(" min", "′"); color: dd.cur ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 11 }
                            MouseArea { id: ddM; anchors.fill: parent; hoverEnabled: true; onClicked: lim.day = dd.index }
                            KeyFocus { role: Accessible.RadioButton; on: dd.cur; name: Theme.dayName(dd.index); onPress: lim.day = dd.index }
                        } }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 18
                Stepper { id: hh; fieldWidth: 40; from: 0; to: 23; value: 1; suffix: "h"; onEdited: (v) => lim.put(v * 60 + lim.now % 60) }
                Stepper { id: mm; fieldWidth: 40; from: 0; to: 55; stepSize: 5; wrap: true; digits: 2; suffix: "min"; onEdited: (v) => lim.put(Math.floor(lim.now / 60) * 60 + v) }
                Text { anchors.verticalCenter: parent.verticalCenter; text: lim.each ? qsTr("cada %1").arg(Theme.dayName(lim.day)) : qsTr("al día"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
            }
            Item {
                width: parent.width; height: 28
                PushBtn { visible: lim.uid !== ""; danger: true; text: qsTr("Eliminar límite"); onClicked: { Usage.removeLimit(lim.uid); lim.open = false } }
                Row { anchors.right: parent.right; spacing: 8; PushBtn { text: qsTr("Cancelar"); onClicked: lim.open = false } PushBtn { id: ok; primary: true; enabled: list.apps.length + list.cats.length > 0; text: lim.uid === "" ? qsTr("Añadir") : qsTr("Guardar"); onClicked: lim.save() } }
            }
        }
    }

    // ---- Siempre permitidas
    SheetCard {
        id: free
        anchors.fill: parent; topInset: u.topInset; sheetWidth: 400; pad: 20
        function start() { fl.reset(); fl.cats = []; fl.apps = Usage.allowed.slice(); open = true; forceActiveFocus() }
        Column {
            width: free.inner; spacing: 14
            Text { text: qsTr("Apps siempre permitidas"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold }
            AppChecklist { id: fl; width: parent.width; height: 320 }
            Row { anchors.right: parent.right; spacing: 8; PushBtn { text: qsTr("Cancelar"); onClicked: free.open = false } PushBtn { primary: true; text: qsTr("Aceptar"); onClicked: { Usage.setAllowed(fl.apps); free.open = false } } }
        }
    }
}
