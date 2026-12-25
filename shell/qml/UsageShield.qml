import QtQuick
import BCShell

// Se acabó el tiempo de una app (Tiempo de uso): tapa su ventana, como en macOS, con el reloj de arena y dos salidas.
//   «Aceptar» la guarda en el Dock; «Ignorar límite…» da un minuto, quince o lo que queda de día (con código, si lo hay).
Item {
    id: s
    property var block: ({})
    property bool on: false
    property string step: "aviso"           // aviso | opciones | codigo
    property string drawn: "aviso"
    property int ask: 0                     // segundos que se piden mientras se escribe el código
    property var graced: ({})               // con código: un minuto de gracia por límite y día
    readonly property bool typing: on && step === "codigo"
    readonly property bool small: height < 300 || width < 380
    signal accepted()
    // Lo que enseña al irse es lo de antes: `block` ya está vacío
    property var held: ({})
    onBlockChanged: if (block.kind) { if (block.key !== held.key || block.app !== held.app) { step = drawn = "aviso" } held = block }
    onOnChanged: if (on) { step = drawn = "aviso" } else code.clear()
    function go(k, d) { step = k; sw.run(d) }
    function allow(secs) {
        const today = new Date().toDateString() + held.key
        if (Usage.hasCode && !(secs === 60 && !graced[today])) { ask = secs; go("codigo", 1); return }
        if (secs === 60) { const g = Object.assign({}, graced); g[today] = 1; graced = g }
        Usage.ignore(secs)
    }
    opacity: on ? 1 : 0; visible: opacity > 0
    Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 260 : 160); easing.type: Easing.OutQuad } }
    Rectangle { anchors.fill: parent; radius: Theme.radiusWindow; color: Qt.rgba(Theme.windowBg.r, Theme.windowBg.g, Theme.windowBg.b, 1); border.width: 1; border.color: Theme.hairline }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    Swap { id: sw; target: box; shift: 22; onSwap: { s.drawn = s.step; code.clear(); if (s.step === "codigo") { code.wait = Usage.codeWait(); focusT.restart() } } }
    Timer { id: focusT; interval: 120; onTriggered: code.focusIt() }
    Column {
        id: box
        anchors.centerIn: parent; width: Math.min(360, parent.width - 40); spacing: s.small ? 8 : 12
        scale: s.on ? 1 : 0.96; Behavior on scale { NumberAnimation { duration: Theme.d(320); easing: Theme.springSnappy } }
        Icon { visible: !s.small; anchors.horizontalCenter: parent.horizontalCenter; name: s.held.kind === "inactividad" ? "focus-moon-fill-symbolic" : "hourglass-symbolic"; size: 58; color: s.held.kind === "inactividad" ? Theme.violet : Theme.accent }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: s.small ? 17 : 22; font.letterSpacing: Theme.track(s.small ? 17 : 22); font.weight: Font.Bold
               text: s.drawn === "codigo" ? qsTr("Código de Tiempo de uso") : s.held.kind === "inactividad" ? qsTr("Tiempo de inactividad") : qsTr("Límite de uso") }
        Text { visible: s.drawn !== "codigo"; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; lineHeight: 1.1; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13
               text: { const n = s.held.name || qsTr("esta app"); if (s.held.kind === "inactividad") return qsTr("%1 descansa hasta las %2.").arg(n.replace(/^./, (c) => c.toUpperCase())).arg(Theme.hour(s.held.until || ""))
                       const c = s.held.cats || []; return c.length ? qsTr("Hoy ya has gastado el tiempo de %1.").arg(Usage.catName(c[0])) : qsTr("Hoy ya has gastado el tiempo de %1.").arg(n) } }
        Item { width: 1; height: s.small ? 2 : 6 }
        Column {
            visible: s.drawn === "aviso"; anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
            PushBtn { width: 220; primary: true; text: qsTr("Aceptar"); onClicked: s.accepted() }
            PushBtn { width: 220; text: qsTr("Ignorar límite…"); onClicked: s.go("opciones", 1) }
        }
        Column {
            visible: s.drawn === "opciones"; anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
            PushBtn { width: 220; text: qsTr("Un minuto más"); onClicked: s.allow(60) }
            PushBtn { width: 220; text: qsTr("Recordármelo en 15 minutos"); onClicked: s.allow(900) }
            PushBtn { width: 220; text: qsTr("Ignorar por hoy"); onClicked: s.allow(-1) }
            PushBtn { width: 220; text: qsTr("Volver"); onClicked: s.go("aviso", -1) }
        }
        CodeField { id: code; property int wait: 0; visible: s.drawn === "codigo"; anchors.horizontalCenter: parent.horizontalCenter; busy: wait > 0; onRejected: s.go("opciones", -1)
                    onFilled: (c) => { if (Usage.tryCode(c)) Usage.ignore(s.ask); else { fail(); wait = Usage.codeWait() } } }
        Timer { interval: 1000; repeat: true; running: s.typing && code.wait > 0; onTriggered: { code.wait = Usage.codeWait(); if (code.wait === 0) focusT.restart() } }
        Text { visible: s.drawn === "codigo" && code.wait > 0; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("Demasiados intentos. Prueba dentro de %1 s.").arg(code.wait); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        PushBtn { visible: s.drawn === "codigo"; anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Cancelar"); onClicked: s.go("opciones", -1) }
    }
}
