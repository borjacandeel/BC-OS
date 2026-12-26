import QtQuick
import BCShell

// Escribir un mensaje, en su propia ventana como en macOS: destinatarios, asunto, texto con formato, adjuntos y, debajo, el
// mensaje al que se responde tal como llegó. Se guarda solo en Borradores.
AppWindow {
    id: win
    width: 700 + 2 * sh; height: 600 + 2 * sh
    minimumWidth: 520 + 2 * sh; minimumHeight: 380 + 2 * sh
    titlebarHeight: 52; edgeFade: false; quits: false
    title: subject.text.trim() || qsTr("Mensaje nuevo")
    property var d: ({})                        // con qué empieza: {account, to, cc, bcc, subject, html, quote, files, answers…}
    property var files: []
    property string account
    property bool more: false                   // Cc y CCO a la vista
    property bool dirty: false
    property bool ready: false
    property double draft: 0
    property bool keepQuote: true
    property string token: "" + Math.random()
    property var after: null                    // al acabar de guardar
    readonly property var acc: { for (const a of Mail.accounts) if (a.id === account) return a; return Mail.accounts[0] || ({}) }
    readonly property bool canSend: to.list.length + cc.list.length + bcc.list.length > 0 || to.input.text !== ""
    signal delivered(var m)
    function set(m) {
        d = m; account = m.account || (Mail.accounts[0] || {}).id || ""; to.list = m.to || []; cc.list = m.cc || []; bcc.list = m.bcc || []; more = cc.list.length + bcc.list.length > 0; subject.text = m.subject || ""; files = m.files || []; draft = m.draft || 0
        const sg = m.signed || m.draft ? "" : sign(account); body.text = (m.html || "") + (sg !== "" ? (m.html ? "" : "<p><br></p>") + "<p><br></p>" + sg : ""); body.cursorPosition = 0
        for (const f of files) if (!f.path && f.id) { const p = Mail.file(f.id, f.s, f.name); if (p !== "") f.path = p }
        files = files.slice(); dirty = false; ready = true; first.restart()
    }
    function sign(id) { for (const a of Mail.accounts) if (a.id === id && a.signature) return a.signature.split("\n").map(l => "<p>" + l.replace(/&/g, "&amp;").replace(/</g, "&lt;") + "</p>").join(""); return "" }
    Timer { id: first; interval: 30; onTriggered: { if (to.list.length === 0) to.input.forceActiveFocus(); else if (subject.text === "") subject.forceActiveFocus(); else body.forceActiveFocus() } }
    function touch() { if (!ready) return; dirty = true; autosave.restart() }
    Timer { id: autosave; interval: 12000; onTriggered: win.save(null) }
    function pack() { return { account: acc.id || "", to: to.list, cc: cc.list, bcc: bcc.list, subject: subject.text, html: Mail.rich(body.textDocument), quote: keepQuote ? d.quote || "" : "", quoteOf: d.quoteOf || 0, files: files.filter(f => f.path), answers: d.answers || 0, forwards: d.forwards || 0, references: d.references || "", parent: d.parent || "", draft: draft, signed: true, token: token } }
    readonly property bool blank: to.list.length + cc.list.length + bcc.list.length === 0 && subject.text.trim() === "" && files.length === 0 && body.getText(0, body.length).trim() === ""
    function save(then) { after = then; if (!dirty || blank) { if (then) then(); return } dirty = false; Mail.saveDraft(pack()) }
    Connections {
        target: Mail
        function onDraftSaved(id, token) { if (token !== win.token) return; if (id > 0) win.draft = id; const f = win.after; win.after = null; if (f) f() }
        function onFileReady(id, s, path, ok) { let hit = false; for (const f of win.files) if (f.id === id && f.s === s) { hit = true; if (ok) f.path = path; else f.failed = true } if (hit) win.files = win.files.slice() }
        function onChosen(token, paths) { if (token === win.token) win.attach(paths); else if (token === win.token + "i") for (const p of paths) rich.insertImage(p, body.width - 40) }
    }
    function attach(paths) { const l = []; for (const p of paths) { const i = Mail.fileInfo("" + p); if (i.name !== undefined && !files.some(f => f.path === i.path)) l.push(i) } if (l.length) { files = files.concat(l); touch() } }
    readonly property double weight: files.reduce((s, f) => s + (f.size || 0), 0)
    // Cerrar con algo escrito: guardar, descartar o seguir
    function quit() { if (!dirty && draft === 0 || blank || sent) { if (blank && draft > 0) Mail.dropDraft(draft); finish(); return }
                      if (!dirty) { finish(); return }
                      ask.ask(qsTr("¿Guardar este mensaje como borrador?"), qsTr("Lo encontrarás en Borradores y podrás terminarlo después."), [{ k: "si", t: qsTr("Guardar") }, { k: "no", t: qsTr("Descartar"), danger: true }], (k) => { if (k === "si") win.save(() => win.finish()); else { if (win.draft > 0) Mail.dropDraft(win.draft); win.finish() } }) }
    property bool sent: false
    beforeClose: () => { quit(); return false }
    function finish() { beforeClose = null; closeRequested() }
    function send(opts) {
        for (const f of [to, cc, bcc]) if (!f.take()) { ask.ask(qsTr("Hay una dirección que no está completa"), qsTr("Revisa «%1».").arg(f.input.text.trim()), [{ k: "si", t: qsTr("Aceptar") }], () => f.input.forceActiveFocus()); return }
        if (to.list.length + cc.list.length + bcc.list.length === 0) { to.input.forceActiveFocus(); nudge.restart(); return }
        if (files.some(f => !f.path && !f.failed)) { hud.say(qsTr("Aún se está descargando un adjunto")); return }
        const words = body.getText(0, body.length), says = /\b(adjunt|adjuncion|attach|enclosed)/i.test(words)
        const steps = []; if (subject.text.trim() === "") steps.push([qsTr("¿Enviar sin asunto?"), qsTr("Con un asunto es más fácil encontrar el mensaje después.")]); if (says && files.length === 0 && !d.answers) steps.push([qsTr("¿Falta el adjunto?"), qsTr("En el texto hablas de un archivo adjunto, pero no hay ninguno.")])
        if (weight > 20e6) steps.push([qsTr("Los adjuntos pesan mucho"), qsTr("Son %1 MB. Muchos servidores no aceptan más de 25 MB.").arg(Math.round(weight / 1e6))])
        const go = () => { if (steps.length) { const s = steps.shift(); ask.ask(s[0], s[1], [{ k: "si", t: qsTr("Enviar") }], go); return } sent = true; autosave.stop(); Mail.send(Object.assign(pack(), opts || {})); fly.start() }
        go()
    }
    // Al enviar, la hoja sale hacia arriba con un fundido
    SequentialAnimation { id: fly
        ParallelAnimation { NumberAnimation { target: page; property: "y"; to: -46; duration: Theme.d(240); easing.type: Easing.InCubic } NumberAnimation { target: page; property: "opacity"; to: 0; duration: Theme.d(220) } }
        ScriptAction { script: win.finish() } }
    SequentialAnimation { id: nudge; NumberAnimation { target: to; property: "x"; to: 8; duration: 50 } NumberAnimation { target: to; property: "x"; to: -6; duration: 70 } NumberAnimation { target: to; property: "x"; to: 0; duration: 90; easing: Theme.springSnappy } }

    RichEdit { id: rich; document: body.textDocument; cursor: body.cursorPosition; from: body.selectionStart; to: body.selectionEnd }
    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }

    titlebarContent: [
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8; enabled: !ask.open && !win.sent
            ToolBtn { icon: "format-text-symbolic"; on: fmt.shown; onClicked: { fmt.shown = !fmt.shown; body.forceActiveFocus() } Tip { text: qsTr("Formato") } }
            ToolBtn { icon: "folder-pictures-symbolic"; onClicked: Mail.choose(win.token + "i", true); Tip { text: qsTr("Insertar una imagen") } }
            ToolBtn { icon: "mail-attachment-symbolic"; onClicked: Mail.choose(win.token, false); Tip { text: qsTr("Adjuntar archivos") } }
            Rectangle {
                id: snd
                width: 62; height: Theme.toolH; radius: height / 2; color: win.canSend ? (sm.pressed || lm.pressed ? Theme.accentSelected : Theme.accent) : Theme.toolFill; Behavior on color { ColorAnimation { duration: Theme.cBase } }
                Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: "mail-sent-symbolic"; size: 16; color: win.canSend ? "white" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                Icon { anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; name: "pan-down-symbolic"; size: 11; color: win.canSend ? "white" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                MouseArea { id: sm; anchors.fill: parent; anchors.rightMargin: 24; hoverEnabled: true; onClicked: win.send() }
                MouseArea { id: lm; anchors.right: parent.right; width: 24; height: parent.height; onClicked: menu.drop(snd, win.laterItems(), (c) => win.send({ at: Number(c), delay: 0 }), true) }
                Tip { text: qsTr("Enviar") }
                KeyFocus { name: qsTr("Enviar"); onPress: win.send() }
            }
        },
        T { x: 92; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 92 - 250; elide: Text.ElideRight; text: win.title; font.pixelSize: 15; font.weight: Font.Bold; font.letterSpacing: Theme.track(15) }
    ]
    // Enviar más tarde: esta noche a las 21, mañana a las 8 y el lunes
    function laterItems() {
        const n = new Date(), at = (days, h) => { const x = new Date(n.getFullYear(), n.getMonth(), n.getDate() + days, h, 0, 0); return x }, l = [], fmt = (x) => Theme.hour(x.toLocaleTimeString(Qt.locale(AppConfig.language), "HH:mm")); if (n.getHours() < 20) l.push([qsTr("Esta noche, a las %1").arg(fmt(at(0, 21))), at(0, 21)]); l.push([qsTr("Mañana, a las %1").arg(fmt(at(1, 8))), at(1, 8)]); const mon = (8 - n.getDay()) % 7 || 7; if (mon > 1) l.push([qsTr("El lunes, a las %1").arg(fmt(at(mon, 8))), at(mon, 8)])
        return [{ label: qsTr("Enviar más tarde"), disabled: true }].concat(l.map(x => ({ label: x[0], cmd: "" + x[1].getTime() }))).concat([{ sep: true }, { label: qsTr("Sale con Correo abierto o al volver a abrirlo"), disabled: true }])
    }

    Item {
        id: page
        width: parent.width; height: parent.height
        Column {
            id: top
            width: parent.width; z: 5
            AddressField { id: to; z: 4; label: qsTr("Para:"); onEdited: win.touch(); onNext: (b) => { if (win.more) cc.input.forceActiveFocus(); else subject.forceActiveFocus() }
                           extra: T { visible: !win.more; y: 4; text: qsTr("Cc/CCO"); color: ccm.containsMouse ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.pixelSize: 12; MouseArea { id: ccm; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; onClicked: { win.more = true; cc.input.forceActiveFocus() } } } }
            Item { width: parent.width; z: 3; height: win.more ? ccs.height : 0; opacity: win.more ? 1 : 0; visible: height > 0; clip: hA.running
                   Behavior on height { enabled: win.ready; NumberAnimation { id: hA; duration: Theme.tSlow; easing: Theme.springSmooth } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                   Column { id: ccs; width: parent.width
                            AddressField { id: cc; z: 2; label: qsTr("Cc:"); onEdited: win.touch(); onNext: (b) => (b ? to : bcc).input.forceActiveFocus() }
                            AddressField { id: bcc; z: 1; label: qsTr("CCO:"); onEdited: win.touch(); onNext: (b) => { if (b) cc.input.forceActiveFocus(); else subject.forceActiveFocus() } } } }
            Item {
                width: parent.width; height: 38
                T { id: sl; x: 18; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Asunto:"); color: Theme.textSecondary }
                TextInput { id: subject; x: sl.x + sl.implicitWidth + 7; width: parent.width - x - 18; anchors.verticalCenter: parent.verticalCenter; clip: true; cursorDelegate: TextCursor {} color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; selectByMouse: true
                            onTextEdited: win.touch(); Keys.onReturnPressed: body.forceActiveFocus(); Keys.onTabPressed: body.forceActiveFocus(); Keys.onBacktabPressed: (win.more ? bcc : to).input.forceActiveFocus() }
                Line { x: 18; width: parent.width - 18; anchors.bottom: parent.bottom }
            }
            Item {
                visible: Mail.accounts.length > 1 || !!win.acc.sender; width: parent.width; height: 38
                T { id: fl; x: 18; anchors.verticalCenter: parent.verticalCenter; text: qsTr("De:"); color: Theme.textSecondary }
                Rectangle { id: from; x: fl.x + fl.implicitWidth + 3; anchors.verticalCenter: parent.verticalCenter; width: Math.min(parent.width - x - 18, ft.implicitWidth + 28); height: 26; radius: 8; color: fm.containsMouse && many ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            readonly property bool many: Mail.accounts.length > 1
                            T { id: ft; x: 5; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, from.width - 24); elide: Text.ElideRight; text: win.acc.sender ? win.acc.sender + " — " + win.acc.address : win.acc.address || "" }
                            Icon { visible: from.many; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; name: "pan-up-down-symbolic"; size: 11; color: Theme.textSecondary }
                            MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; enabled: from.many; onClicked: menu.drop(from, Mail.accounts.map(a => ({ label: (a.sender ? a.sender + " — " : "") + a.address, cmd: a.id, checked: a.id === win.account })), (c) => { win.account = c; win.touch() }) } }
                Line { x: 18; width: parent.width - 18; anchors.bottom: parent.bottom }
            }
            // ---- Formato ----
            Item {
                id: fmt
                property bool shown: false
                width: parent.width; height: shown ? 42 : 0; opacity: shown ? 1 : 0; visible: height > 0; clip: true
                Behavior on height { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                Row {
                    x: 14; y: 8; spacing: 3
                    Rectangle { id: fam; width: 118; height: 26; radius: 8; color: fmM.containsMouse ? Theme.fillHover : Theme.toolFill; Behavior on color { ColorAnimation { duration: Theme.cFast } } T { x: 9; anchors.verticalCenter: parent.verticalCenter; width: 88; elide: Text.ElideRight; font.pixelSize: 12; text: rich.family === Theme.fontFamily ? qsTr("Normal") : rich.family } Icon { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; name: "pan-down-symbolic"; size: 10; color: Theme.textSecondary }
                                MouseArea { id: fmM; anchors.fill: parent; hoverEnabled: true; onClicked: menu.drop(fam, [[Theme.fontFamily, qsTr("Normal")], ["Georgia", "Georgia"], ["Times New Roman", "Times New Roman"], ["Arial", "Arial"], ["Verdana", "Verdana"], ["Courier New", "Courier New"]].map(f => ({ label: f[1], cmd: f[0], checked: rich.family === f[0] })), (c) => { rich.family = c; body.forceActiveFocus() }) } }
                    Rectangle { id: siz; width: 48; height: 26; radius: 8; color: szM.containsMouse ? Theme.fillHover : Theme.toolFill; Behavior on color { ColorAnimation { duration: Theme.cFast } } T { x: 9; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; text: rich.size } Icon { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; name: "pan-down-symbolic"; size: 10; color: Theme.textSecondary }
                                MouseArea { id: szM; anchors.fill: parent; hoverEnabled: true; onClicked: menu.drop(siz, [11, 12, 14, 16, 18, 24, 32, 48].map(n => ({ label: "" + n, cmd: "" + n, checked: rich.size === n })), (c) => { rich.size = Number(c); body.forceActiveFocus() }) } }
                    Item { width: 5; height: 1 }
                    Repeater {
                        model: [["bold", "format-text-bold-symbolic", qsTr("Negrita")], ["italic", "format-text-italic-symbolic", qsTr("Cursiva")], ["underline", "format-text-underline-symbolic", qsTr("Subrayado")], ["strike", "format-text-strikethrough-symbolic", qsTr("Tachado")]]
                        FBtn { required property var modelData; icon: modelData[1]; tip: modelData[2]; on: rich[modelData[0]]; onClicked: rich[modelData[0]] = !rich[modelData[0]] }
                    }
                    Item { width: 30; height: 26; ColorWell { anchors.centerIn: parent; width: 24; height: 20; value: rich.color.a > 0 ? rich.color : Theme.textPrimary; onPicked: (c) => rich.color = c } }
                    Item { width: 5; height: 1 }
                    Repeater { model: [["puntos", "view-list-bullet-symbolic", qsTr("Lista con puntos")], ["numeros", "view-list-ordered-symbolic", qsTr("Lista numerada")]]
                               FBtn { required property var modelData; icon: modelData[1]; tip: modelData[2]; on: rich.list === modelData[0]; onClicked: rich.list = rich.list === modelData[0] ? "" : modelData[0] } }
                    Repeater { model: [["izquierda", "format-justify-left-symbolic", qsTr("A la izquierda")], ["centro", "format-justify-center-symbolic", qsTr("Centrado")], ["derecha", "format-justify-right-symbolic", qsTr("A la derecha")]]
                               FBtn { required property var modelData; icon: modelData[1]; tip: modelData[2]; on: rich.align === modelData[0]; onClicked: rich.align = modelData[0] } }
                    FBtn { id: lnk; icon: "insert-link-symbolic"; tip: qsTr("Enlace"); on: rich.link !== ""; onClicked: win.askLink() }
                }
                Line { x: 18; width: parent.width - 18; anchors.bottom: parent.bottom }
            }
        }
        Flickable {
            id: fk
            y: top.height; width: parent.width; height: parent.height - y; contentHeight: Math.max(height, sheet.height + 30); clip: true; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: fk }
            function follow(r) { const y = r.y + 14; if (y < contentY + 6) contentY = Math.max(0, y - 10); else if (y + r.height > contentY + height - 14) contentY = Math.min(contentHeight - height, y + r.height - height + 18) }
            MouseArea { width: fk.width; height: fk.contentHeight; cursorShape: Qt.IBeamCursor; onClicked: { body.forceActiveFocus(); body.cursorPosition = body.length } }
            Column {
                id: sheet
                x: 18; y: 14; width: parent.width - 36; spacing: 14
                TextEdit {
                    id: body
                    width: parent.width; height: Math.max(contentHeight, win.d.quote ? 90 : 160); wrapMode: TextEdit.Wrap; textFormat: TextEdit.RichText; selectByMouse: true; persistentSelection: true; cursorDelegate: TextCursor {}
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary
                    onTextChanged: win.touch()
                    onCursorRectangleChanged: if (activeFocus) fk.follow(cursorRectangle)
                    onLinkActivated: {}
                    Keys.onPressed: (e) => {
                        const ctrl = e.modifiers & Qt.ControlModifier, sh = e.modifiers & Qt.ShiftModifier
                        if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !ctrl && body.selectedText === "" && win.emptyLine() && rich.leaveList()) {} else if (e.key === Qt.Key_Backspace && body.selectedText === "" && rich.leaveList()) {}
                        else if (e.key === Qt.Key_Tab && rich.list !== "") rich.indent(1); else if (e.key === Qt.Key_Backtab) { if (rich.list !== "") rich.indent(-1); else subject.forceActiveFocus() }
                        else if (ctrl && e.key === Qt.Key_B) rich.bold = !rich.bold; else if (ctrl && e.key === Qt.Key_I) rich.italic = !rich.italic; else if (ctrl && e.key === Qt.Key_U) rich.underline = !rich.underline; else if (ctrl && e.key === Qt.Key_K) win.askLink()
                        else if (ctrl && sh && e.key === Qt.Key_V) win.pastePlain(); else if (ctrl && e.key === Qt.Key_V) { if (!rich.pasteImage(Mail.scratch(), body.width - 40)) { const f = Mail.clipboardFiles(); if (f.length) win.attach(f); else body.paste() } }
                        else if (ctrl && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) win.send(); else return
                        e.accepted = true
                    }
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; cursorShape: Qt.IBeamCursor; onClicked: (m) => menu.at(body, m.x, m.y, win.bodyMenu(), (c) => win.bodyDo(c)) }
                }
                // Lo que se envía con el mensaje
                Flow {
                    visible: win.files.length > 0; width: parent.width; spacing: 12
                    Repeater { model: win.files
                               MailFile { required property var modelData; required property int index; f: modelData; removable: true; done: !modelData.path && !modelData.failed ? 0.1 : -1; label: modelData.failed ? qsTr("No se ha podido descargar") : win.size(modelData.size); onOpened: if (modelData.path) Quick.open(modelData.path); onRemoved: { const l = win.files.slice(); l.splice(index, 1); win.files = l; win.touch() } } }
                }
                // El mensaje original, tal cual
                Item {
                    visible: !!win.d.quote && win.keepQuote; width: parent.width; height: qv.height
                    HoverHandler { id: qh }
                    HtmlView { id: qv; width: parent.width; family: Theme.fontFamily; px: 14; dark: Theme.dark; accent: Theme.accent; html: win.d.quote || ""; message: win.d.quoteOf || 0; quotes: true; viewHeight: fk.height; viewTop: fk.contentY - parent.y - sheet.y }
                    Rectangle { anchors.right: parent.right; width: 24; height: 24; radius: 12; color: qx.pressed ? Theme.fillPressed : Theme.tone("#3A3A3E", "#ECECEE"); Behavior on color { ColorAnimation { duration: Theme.cPress } } opacity: qh.hovered ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } Icon { anchors.centerIn: parent; name: "window-close-symbolic"; size: 11; color: Theme.textSecondary }
                                MouseArea { id: qx; anchors.fill: parent; hoverEnabled: true; onClicked: { win.keepQuote = false; win.touch() } } Tip { text: qsTr("Quitar el mensaje original") } }
                }
            }
        }
    }
    DropArea {
        id: drop
        anchors.fill: parent; keys: ["text/uri-list"]; onDropped: (e) => { win.attach(e.urls); e.accept() }
        Rectangle { anchors.fill: parent; anchors.margins: 8; radius: 12; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.10); border.width: 2; border.color: Theme.accent; opacity: drop.containsDrag ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    T { anchors.centerIn: parent; text: qsTr("Suelta aquí para adjuntar"); color: Theme.accentText; font.pixelSize: 15; font.weight: Font.DemiBold } }
    }
    component FBtn: Rectangle {
        id: fb
        property string icon
        property string tip
        property bool on: false
        signal clicked()
        width: 28; height: 26; radius: 8; color: on ? Theme.fillPressed : fbm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } }
        Icon { anchors.centerIn: parent; name: fb.icon; size: 15; color: fb.on ? Theme.accentText : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        MouseArea { id: fbm; anchors.fill: parent; hoverEnabled: true; onClicked: { fb.clicked(); body.forceActiveFocus() } }
        Tip { text: fb.tip }
        KeyFocus { name: fb.tip; onPress: fb.clicked() }
    }
    function size(b) { return b < 1000 ? qsTr("%1 bytes").arg(b) : b < 1e6 ? Math.round(b / 1000) + " kB" : (b / 1e6).toLocaleString(Qt.locale(AppConfig.language), "f", 1) + " MB" }
    function emptyLine() { const t = body.getText(0, body.length).replace(/\u2029/g, "\n"), p = body.cursorPosition; return (p === 0 || t[p - 1] === "\n") && (p >= t.length || t[p] === "\n") }
    function pastePlain() { const t = Mail.clipboardText(); if (t === "") return; if (body.selectedText !== "") body.remove(body.selectionStart, body.selectionEnd); body.cursorPosition = rich.insertPlain(t) }
    function askLink() { linkField.text = rich.link; linkSheet.open = true; linkFocus.restart() }
    function bodyMenu() { const s = body.selectedText !== ""; return [{ label: qsTr("Cortar"), key: "Ctrl+X", cmd: "cut", disabled: !s }, { label: qsTr("Copiar"), key: "Ctrl+C", cmd: "copy", disabled: !s }, { label: qsTr("Pegar"), key: "Ctrl+V", cmd: "paste" }, { label: qsTr("Pegar sin formato"), key: "Ctrl+Mayús+V", cmd: "plain" }, { sep: true }, { label: qsTr("Enlace…"), key: "Ctrl+K", cmd: "link" }, { label: qsTr("Quitar el formato"), cmd: "clear", disabled: !s }, { sep: true }, { label: qsTr("Seleccionar todo"), key: "Ctrl+A", cmd: "all" }] }
    function bodyDo(c) { body.forceActiveFocus(); if (c === "cut") body.cut(); else if (c === "copy") body.copy(); else if (c === "paste") body.paste(); else if (c === "plain") pastePlain(); else if (c === "link") askLink(); else if (c === "clear") rich.plain(); else if (c === "all") body.selectAll() }
    SheetCard { id: linkSheet; anchors.fill: parent; topInset: win.titlebarHeight; sheetWidth: 380; onEscaped: body.forceActiveFocus()
                Column { width: linkSheet.inner; spacing: 14
                         T { text: qsTr("Dirección del enlace"); font.weight: Font.Bold }
                         SheetField { id: linkField; width: parent.width; hint: "https://ejemplo.com"; onAccepted: okL.clicked(); onRejected: linkSheet.open = false }
                         Row { anchors.right: parent.right; spacing: 8; PushBtn { text: qsTr("Cancelar"); onClicked: { linkSheet.open = false; body.forceActiveFocus() } } PushBtn { id: okL; primary: true; text: qsTr("Aceptar"); onClicked: { rich.link = linkField.text; linkSheet.open = false; body.forceActiveFocus() } } } } }
    Timer { id: linkFocus; interval: 60; onTriggered: linkField.input.forceActiveFocus() }
    PopMenu { id: menu; edge: win.sh }
    AskSheet { id: ask; anchors.fill: parent; topInset: win.titlebarHeight }
    Rectangle { id: hud; property bool up: false; function say(t) { hudT.text = t; up = true; hudO.restart() } Timer { id: hudO; interval: 1900; onTriggered: hud.up = false }
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 24; z: 800; width: Math.ceil(hudT.implicitWidth) + 36; height: 36; radius: 18; color: Theme.tone("#3A3A3E", "#2C2C2E"); opacity: up ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } T { id: hudT; anchors.centerIn: parent; color: "white"; font.weight: Font.Medium } }
    Shortcut { sequence: "Ctrl+Shift+D"; onActivated: win.send() }
    Shortcut { sequence: "Ctrl+S"; onActivated: win.save(() => hud.say(qsTr("Guardado en Borradores"))) }
    Shortcut { sequence: "Ctrl+Shift+A"; onActivated: Mail.choose(win.token, false) }
    Shortcut { sequence: "Ctrl+T"; onActivated: fmt.shown = !fmt.shown }
    function act(a) { if (a === "send") send(); else if (a === "attach") Mail.choose(token, false); else if (a === "save") save(() => hud.say(qsTr("Guardado en Borradores"))); else if (a === "format") fmt.shown = !fmt.shown; else return false; return true }
    Component.onCompleted: Quick.refreshWindowPos()
}
