import QtQuick
import BCShell

// Destinatarios de un mensaje: cada dirección se convierte en una ficha al escribir coma, Intro o al salir. Propone a la gente
// de Contactos y a quien ya se ha escrito.
Item {
    id: a
    property string label
    property var list: []                       // [{n, m}]
    property int chosen: -1                     // ficha elegida con el teclado o el puntero
    property alias input: tx
    property alias extra: slot.data
    readonly property bool busy: tx.activeFocus
    signal edited()
    signal next(bool back)
    function add(l) { const had = list.map(x => x.m.toLowerCase()), n = l.filter(x => had.indexOf(x.m.toLowerCase()) < 0); if (n.length) { list = list.concat(n); edited() } }
    function take() {               // lo escrito, a fichas; si no es una dirección, se queda para corregirla
        const t = tx.text.trim(); if (t === "") return true
        const l = Mail.parse(t); if (l.length) { tx.text = ""; add(l); return true }
        if (hints.length && hints[at] && t.length > 1) { choose(at); return true } return false
    }
    function choose(i) { const h = hints[i]; if (!h) return; tx.text = ""; hints = []; add([{ n: h.n, m: h.m }]) }
    function drop(i) { if (i < 0 || i >= list.length) return; const l = list.slice(); l.splice(i, 1); chosen = -1; list = l; edited() }
    property var hints: []
    property int at: 0
    width: parent ? parent.width : 400; height: Math.max(38, flow.height + 14)
    Behavior on height { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: { a.chosen = -1; tx.forceActiveFocus() } }
    Text { id: lb; x: 18; y: 11; text: a.label; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    Item { id: slot; anchors.right: parent.right; anchors.rightMargin: 14; y: 7; width: childrenRect.width; height: 24; z: 2 }
    Flow {
        id: flow
        x: lb.x + lb.implicitWidth + 7; y: 7; width: parent.width - x - slot.width - 22; spacing: 4
        Repeater {
            id: rp
            model: a.list
            Rectangle {
                id: chip
                required property var modelData
                required property int index
                readonly property bool on: a.chosen === index
                readonly property bool ok: Mail.valid(modelData.m)
                width: Math.min(flow.width, ct.implicitWidth + 20); height: 24; radius: 12
                color: on ? (ok ? Theme.accent : Theme.red) : ok ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, cm.containsMouse ? 0.28 : Theme.mix(0.24, 0.15)) : Qt.rgba(1, 0.23, 0.19, 0.18); Behavior on color { ColorAnimation { duration: Theme.cFast } }
                Text { id: ct; anchors.centerIn: parent; width: Math.min(implicitWidth, chip.width - 18); elide: Text.ElideRight; text: chip.modelData.n || chip.modelData.m; color: chip.on ? "white" : chip.ok ? Theme.tone(Qt.lighter(Theme.accent, 1.35), Qt.darker(Theme.accent, 1.3)) : Theme.red; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 13 }
                MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: { a.chosen = chip.index; a.forceActiveFocus() } onDoubleClicked: { const t = chip.modelData.m; a.drop(chip.index); tx.text = t; tx.forceActiveFocus(); tx.selectAll() } }
                Tip { text: chip.modelData.n ? chip.modelData.m : "" }
                NumberAnimation on scale { from: 0.85; to: 1; duration: Theme.tBase; easing: Theme.springSnappy; running: !Theme.reduced && a.visible }
                Component.onCompleted: opacity = 1
            }
        }
        Item {
            width: Math.max(60, Math.min(flow.width, tx.contentWidth + 14)); height: 24
            TextInput {
                id: tx
                width: parent.width; anchors.verticalCenter: parent.verticalCenter; clip: true; cursorDelegate: TextCursor {}
                color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
                onTextEdited: {
                    a.chosen = -1; if (/[,;\n]\s*$/.test(text) || (/\s$/.test(text) && Mail.valid(text.trim()))) { a.take(); a.hints = []; return }
                    if (/[,;\n]/.test(text)) { const l = Mail.parse(text); if (l.length > 1) { text = ""; a.add(l); a.hints = []; return } }
                    a.at = 0; a.hints = Mail.suggest(text, a.list)
                }
                onActiveFocusChanged: if (!activeFocus) { if (!pop.containsMouse) { a.take(); a.hints = [] } }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Down && a.hints.length) a.at = (a.at + 1) % a.hints.length; else if (e.key === Qt.Key_Up && a.hints.length) a.at = (a.at + a.hints.length - 1) % a.hints.length
                    else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Tab) && a.hints.length) a.choose(a.at)
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (tx.text === "") a.next(false); else a.take() }
                    else if (e.key === Qt.Key_Tab) { a.take(); a.next(false) } else if (e.key === Qt.Key_Backtab) { a.take(); a.next(true) }
                    else if (e.key === Qt.Key_Escape && a.hints.length) a.hints = []
                    else if ((e.key === Qt.Key_Backspace || e.key === Qt.Key_Left) && tx.cursorPosition === 0 && tx.selectedText === "" && a.list.length) { a.chosen = a.list.length - 1; a.forceActiveFocus() } else return
                    e.accepted = true
                }
            }
        }
    }
    Keys.onPressed: (e) => {
        if (chosen < 0) return
        if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) { drop(chosen); tx.forceActiveFocus() } else if (e.key === Qt.Key_Left) chosen = Math.max(0, chosen - 1)
        else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) { if (chosen + 1 < list.length) ++chosen; else { chosen = -1; tx.forceActiveFocus() } } else if (e.text.length === 1 && e.text > " ") { chosen = -1; tx.forceActiveFocus(); tx.insert(tx.length, e.text) } else return
        e.accepted = true
    }
    Line { x: 18; width: parent.width - 18; anchors.bottom: parent.bottom }

    Rectangle {
        id: hintBox
        property var shown: []
        readonly property bool open: a.hints.length > 0
        onOpenChanged: if (open) shown = a.hints
        Connections { target: a; function onHintsChanged() { if (a.hints.length) hintBox.shown = a.hints } }
        x: flow.x - 8; y: a.height - 3; z: 50; width: Math.min(360, a.width - x - 12); height: shown.length * 42 + 10; radius: 12
        color: Theme.tone("#2C2C2F", "#FCFCFD"); border.width: 1; border.color: Theme.hairline
        visible: opacity > 0; opacity: open ? 1 : 0; scale: open ? 1 : 0.97; transformOrigin: Item.Top
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } } Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } Behavior on height { enabled: hintBox.opacity > 0.5; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        ShadowFrame { anchors.fill: parent; anchors.margins: -14; z: -1; opacity: 0.45 }
        MouseArea { id: pop; anchors.fill: parent; hoverEnabled: true }
        Rectangle { x: 5; width: parent.width - 10; height: 42; y: 5 + a.at * 42; radius: 8; color: Theme.accent; Behavior on y { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
        Column {
            x: 5; y: 5; width: parent.width - 10
            Repeater {
                model: hintBox.shown
                Item {
                    id: h
                    required property var modelData
                    required property int index
                    readonly property bool on: a.at === index
                    width: parent.width; height: 42
                    Face { x: 8; anchors.verticalCenter: parent.verticalCenter; size: 28; name: h.modelData.n; mail: h.modelData.m }
                    Text { x: 46; y: h.modelData.n ? 5 : 13; width: parent.width - 54; elide: Text.ElideRight; text: h.modelData.n || h.modelData.m; color: h.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
                    Text { x: 46; y: 22; visible: !!h.modelData.n; width: parent.width - 54; elide: Text.ElideRight; text: h.modelData.m; color: h.on ? Qt.rgba(1, 1, 1, 0.8) : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: a.at = h.index; onClicked: { a.choose(h.index); tx.forceActiveFocus() } }
                }
            }
        }
    }
}
