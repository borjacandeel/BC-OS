import QtQuick
import BCShell

// Notas (como la app de macOS): barra lateral con carpetas (Notas, Eliminadas recientemente), lista de notas con título,
// fecha y fragmento, y editor a la derecha. Guarda solo, al escribir, en ~/.local/share/bc/notas.
AppWindow {
    id: win
    sidebarWidth: 240
    width: 980
    height: 620
    minimumWidth: 770 + 2 * sh; minimumHeight: 420 + 2 * sh      // en menos no caben los botones y el buscador, ni el globo de letra
    titlebarHeight: 52
    title: qsTr("Notas")
    property string folder: "notas"           // notas | eliminadas
    property string current: ""
    property string query: ""
    readonly property var list: (folder === "notas" ? Notes.notes : Notes.deleted).filter(n => query === "" || (n.title + " " + n.snippet).toLowerCase().indexOf(query.toLowerCase()) >= 0)
    readonly property color amber: "#E5B000"
    readonly property color picked: Theme.tone("#7A6118", "#FFE08F")     // nota elegida: amarillo suave, texto con contraste de sobra

    // La primera línea se muestra como título (negrita grande), como en Notas de macOS
    function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    function toRich(t) {
        const lines = t.split("\n")
        let h = "<p style='font-size:" + (noteSize + 8) + "px; font-weight:700; margin-bottom:6px'>" + esc(lines[0] || "") + "</p>"
        for (let i = 1; i < lines.length; ++i) h += "<p style='margin:0 0 3px 0'>" + (esc(lines[i]) || "&nbsp;") + "</p>"
        return h
    }
    // `current` es la elegida en la lista; `shown`, la que está escrita en el editor (llega tras un fundido corto)
    property string shown: ""
    function open(id) { current = id; if (shown === id) saveNow(); else sw.run(0) }
    function load() {
        saveNow()
        const other = shown !== current
        shown = current; loading = true; editor.text = current !== "" ? toRich(Notes.text(current)) : ""; loading = false
        editor.cursorPosition = editor.length
        if (other) { flick.contentY = 0; if (find.open) find.update() }
    }
    Swap { id: sw; target: flick; onSwap: { win.load(); if (win.fresh) { win.fresh = false; editor.forceActiveFocus() } } }
    function pick(f) { saveNow(); if (f === folder) return; listSw.run(0); folder = f; open(list.length ? list[0].id : "") }
    property bool loading: false
    function saveNow() { if (shown !== "" && !editor.readOnly && dirty) { Notes.save(shown, editor.getText(0, editor.length).replace(/\u2029/g, "\n").replace(/\u00a0/g, "")); dirty = false } }
    property bool dirty: false
    // Tipo de letra de las notas (Formato ▸ Tipo de letra, botón «Aa»), como el predeterminado de Notas de macOS
    readonly property var letra: { try { return JSON.parse(Quick.readData("notas-letra") || "{}") } catch (e) { return ({}) } }
    property string noteFamily: letra.family || Theme.fontFamily
    property int noteSize: letra.size || 14
    function setLetra(f, z) { noteFamily = f; noteSize = z; Quick.writeData("notas-letra", JSON.stringify({ family: f, size: z })); if (current !== "") load() }
    function newNote() { if (folder !== "notas") { listSw.run(0); folder = "notas" } saveNow(); fresh = true; current = Notes.create(); sw.run(0) }
    property bool fresh: false
    function printNote() {
        if (current === "") return
        saveNow()
        const n = list.find(x => x.id === current)
        printSheet.text(n ? n.title : qsTr("Nota"), editor.getText(0, editor.length).replace(/\u2029/g, "\n").replace(/\u00a0/g, ""))
    }
    Timer { id: autosave; interval: 700; onTriggered: win.saveNow() }
    Component.onCompleted: { if (Notes.notes.length) { current = Notes.notes[0].id; load() } if (AppConfig.demo === "buscar") { find.open = true; findIn.text = "macOS" }
                             if (AppConfig.demo === "letra") Qt.callLater(() => fontPop.show(aaBtn)) }
    Component.onDestruction: saveNow()

    titlebarContent: [
        Row {
            x: win.sidebarWidth + 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            ToolBtn { icon: "user-trash-symbolic"; enabled: win.current !== ""
                      onClicked: { const id = win.current; win.dirty = false; win.current = ""; Notes.remove(id); win.open(win.list.length ? win.list[0].id : "") } }
        },
        Row {
            id: tools; x: notesList.x + notesList.width + 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            ToolBtn { icon: "document-edit-symbolic"; onClicked: win.newNote() }
            ToolBtn { icon: "printer-symbolic"; enabled: win.current !== ""; onClicked: win.printNote(); Tip { text: qsTr("Imprimir") } }
            // «Aa»: tipo de letra y tamaño en un popover
            ToolBtn { id: aaBtn; width: height; text: "Aa"; on: fontPop.open; onClicked: fontPop.toggle(aaBtn) }
        },
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            width: Math.max(100, Math.min(200, parent.width - 22 - tools.x - tools.width)); height: Theme.toolH; radius: height / 2; color: Theme.toolFill
            Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
            FieldInset { radius: parent.radius; focused: q.activeFocus }   // hundido y anillo de foco, como macOS
            TextInput {
                cursorDelegate: TextCursor {}
                id: q; x: 32; width: parent.width - 44; anchors.verticalCenter: parent.verticalCenter; color: Theme.textPrimary
                        font.family: Theme.fontFamily; font.pixelSize: 13; clip: true; onTextChanged: win.query = text
                        FieldHint { x: 2; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font } }
        }
    ]

    // ---- Barra lateral: carpetas --------------------------------------------------------------
    Rectangle {
        id: side
        y: -win.titlebarHeight; width: win.sidebarWidth; height: parent.height + win.titlebarHeight
        color: Theme.gg ? "transparent" : Theme.sidebarFill
        SidebarGlass { anchors.fill: parent; active: win.awake; z: -1 }
        Rectangle { visible: !Theme.gg; anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
        Column {
            y: win.titlebarHeight + 8; x: 10; width: parent.width - 20; spacing: 2
            Text { leftPadding: 8; bottomPadding: 4; text: qsTr("En este equipo"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
            Repeater {
                model: [ { k: "notas", t: qsTr("Notas"), i: "folder-symbolic" },
                         { k: "eliminadas", t: qsTr("Eliminadas recientemente"), i: "user-trash-symbolic" } ]
                Rectangle {
                    required property var modelData
                    width: parent.width; height: 32; radius: 8
                    color: win.folder === modelData.k ? Theme.tileFill : fm.containsMouse ? Qt.rgba(0.5, 0.5, 0.5, 0.08) : Theme.clear
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: modelData.i; size: 16; color: win.awake ? win.amber : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    Text { x: 34; anchors.verticalCenter: parent.verticalCenter; text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; width: parent.width - 34 - fc.implicitWidth - 16; elide: Text.ElideRight }
                    Text { id: fc; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: modelData.k === "notas" ? Notes.notes.length : Notes.deleted.length; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; onClicked: win.pick(modelData.k) }
                }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom; anchors.bottomMargin: 12; x: 12; width: Math.ceil(nf.implicitWidth) + 30; height: 26; radius: 8
            color: nfm.pressed ? Theme.fillHover : nfm.containsMouse ? Theme.tileFill : Theme.clear
            Behavior on color { ColorAnimation { duration: Theme.cFast } }
            Text { id: nf; anchors.centerIn: parent; text: "⊕  " + qsTr("Nota nueva"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
            MouseArea { id: nfm; anchors.fill: parent; hoverEnabled: true; onClicked: win.newNote() }
        }
    }

    // ---- Lista de notas -----------------------------------------------------------------------
    Rectangle {
        id: notesList
        x: side.width; width: 260; height: parent.height; color: "transparent"
        Line { vertical: true; x: parent.width - 1; height: parent.height }
        Swap { id: listSw; target: noteList }
        FluidList {
            id: noteList
            EdgeFade { flick: noteList }
            anchors.fill: parent; anchors.margins: 8; clip: true; spacing: 2
            list: win.list; scope: () => win.folder; hold: listSw.leaving
            delegate: Rectangle {
                required property string k
                readonly property var modelData: noteList.map[k]
                width: ListView.view.width; height: 62; radius: 8
                color: modelData.id === win.current ? (win.awake ? win.picked : Theme.tileFill) : Theme.off(win.picked)
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                readonly property color ink: modelData.id === win.current && win.awake ? Theme.tone("white", Theme.ink) : Theme.textPrimary
                Column {
                    x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 24; spacing: 2
                    TextFade { text: modelData.title; color: parent.parent.ink; font: Qt.font({ family: Theme.fontFamily, pixelSize: 13, weight: Font.Bold }); align: Text.AlignLeft; width: parent.width; elide: Text.ElideRight }
                    Row {
                        spacing: 8; width: parent.width
                        Text { text: modelData.hour ? Theme.hour(modelData.hour) : modelData.date; color: parent.parent.parent.ink; opacity: 0.8; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        TextFade { text: modelData.snippet || qsTr("Sin texto adicional"); color: parent.parent.parent.ink; opacity: 0.6; font: Qt.font({ family: Theme.fontFamily, pixelSize: 12 }); align: Text.AlignLeft; width: parent.width - 70; elide: Text.ElideRight }
                    }
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (m) => { if (m.button === Qt.RightButton && win.folder === "eliminadas") Notes.restore(modelData.id); else win.open(modelData.id) } }
            }
            EmptyState { shown: noteList.count === 0; anchors.centerIn: parent; k: 0.8; icon: noteList.keyed.was === "notas" ? "document-edit-symbolic" : "user-trash-symbolic"
                   title: noteList.keyed.was === "notas" ? qsTr("No hay notas") : qsTr("No hay notas eliminadas") }
        }
    }

    // ---- Editor -------------------------------------------------------------------------------
    Flickable {
        id: flick
        OverlayScroll { flick: flick }
        // Con la barra de búsqueda abierta, la nota baja para no quedar debajo
        property real inset: find.shown ? 38 : 0
        Behavior on inset { NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
        x: notesList.x + notesList.width + 1; width: parent.width - x; height: parent.height
        contentHeight: editor.height + 60 + inset; clip: true; boundsBehavior: Flickable.DragAndOvershootBounds
        Text { visible: win.shown !== ""; anchors.horizontalCenter: parent.horizontalCenter; y: 10 + flick.inset; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11
               text: { const n = noteList.map[win.shown]; return n ? n.modified.toLocaleDateString(Qt.locale(AppConfig.language), Theme.dfmt("d 'de' MMMM 'de' yyyy")) + ", " + Theme.hour(n.modified.toTimeString().slice(0, 5)) : "" } }
        TextEdit {
            cursorDelegate: TextCursor {}
            id: editor
            x: 28; y: 34 + flick.inset; width: flick.width - 56
            visible: win.shown !== ""
            readOnly: !Notes.notes.some(n => n.id === win.shown)
            wrapMode: TextEdit.Wrap; selectByMouse: true
            color: Theme.textPrimary; selectionColor: Qt.rgba(0.9, 0.7, 0, 0.45); selectedTextColor: Theme.textPrimary
            font.family: win.noteFamily; font.pixelSize: win.noteSize
            textFormat: TextEdit.RichText
            onTextChanged: if (!win.loading && activeFocus) { win.dirty = true; autosave.restart() }
        }
        NoteTitle { document: editor.textDocument; size: win.noteSize + 8 }
        EmptyState { shown: win.shown === ""; x: (flick.width - width) / 2; y: (flick.height - height) / 2 - 20; icon: "document-edit-symbolic"; title: qsTr("Ninguna nota seleccionada") }
        // Resaltado amarillo de las coincidencias de la búsqueda (como macOS); la actual da un pequeño salto
        Repeater {
            model: find.matches
            Rectangle {
                required property var modelData
                required property int index
                readonly property rect a: { find.matches; editor.width; editor.contentHeight; editor.text; return editor.positionToRectangle(modelData) }
                readonly property rect b: { find.matches; editor.width; editor.contentHeight; editor.text; return editor.positionToRectangle(modelData + find.query.length) }
                x: editor.x + a.x - 2; y: editor.y + a.y - 1
                width: (b.y === a.y ? b.x - a.x : editor.width - a.x) + 4; height: a.height + 2; radius: 4
                z: -1
                color: index === find.cur ? Theme.tone("#B27D00", Theme.yellow) : Qt.rgba(1, 0.84, 0.04, 0.38)     // con contraste para la letra
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                scale: 1
                SequentialAnimation on scale {
                    running: index === find.cur
                    NumberAnimation { to: 1.35; duration: Theme.tPress; easing: Theme.springSmooth }
                    NumberAnimation { to: 1.0; duration: Theme.tFast; easing: Theme.springSnappy }
                }
            }
        }
    }

    // ---- Buscar en la nota (Ctrl+F) ---------------------------------------------------------------
    Rectangle {
        id: find
        property bool open: false
        property string query: ""
        property var matches: []
        property int cur: 0
        function update() {
            const out = []
            if (query.length > 0) {
                // Posiciones del documento (no del texto plano: los saltos de párrafo del texto enriquecido no coinciden)
                const q = query.toLowerCase(), n = q.length, L = editor.length
                for (let i = 0; i + n <= L && out.length < 500; ++i)
                    if (editor.getText(i, i + n).toLowerCase() === q) { out.push(i); i += n - 1 }
            }
            matches = out; cur = 0; reveal()
        }
        function reveal() {
            if (!matches.length || flick.height <= 0) return          // aún sin tamaño: no hay nada que desplazar
            const r = editor.positionToRectangle(matches[cur])
            glide.to = Math.max(0, Math.min(flick.contentHeight - flick.height, editor.y + r.y - flick.height / 3)); glide.restart()
        }
        function step(d) { if (!matches.length) return; cur = (cur + d + matches.length) % matches.length; reveal() }
        NumberAnimation { id: glide; target: flick; property: "contentY"; duration: Theme.tSlow; easing: Theme.springSmooth }
        readonly property bool shown: open && win.current !== ""
        visible: opacity > 0; opacity: shown ? 1 : 0
        Behavior on opacity { id: bh1; NumberAnimation { duration: bh1.targetValue === 1 ? Theme.tBase : Theme.tFast } }
        x: flick.x + flick.width - width - 14; y: shown ? 10 : -6; z: 20
        Behavior on y { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        width: 250; height: 30; radius: height / 2
        color: Theme.tone(Qt.rgba(0.17, 0.17, 0.19, 0.96), Qt.rgba(1, 1, 1, 0.96))
        border.width: 1; border.color: findIn.activeFocus ? Theme.accent : Theme.separator
        Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
        TextInput {
            cursorDelegate: TextCursor {}
            id: findIn
            x: 12; width: parent.width - 80; anchors.verticalCenter: parent.verticalCenter
            color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; clip: true
            selectionColor: Theme.textSelection; selectedTextColor: color; selectByMouse: true
            onTextChanged: { find.query = text; find.update() }
            Keys.onReturnPressed: (e) => find.step((e.modifiers & Qt.ShiftModifier) ? -1 : 1)
            Keys.onEscapePressed: { find.open = false; find.query = ""; find.matches = []; editor.forceActiveFocus() }
            FieldHint { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar en la nota")
                   color: Theme.textSecondary; font: findIn.font }
        }
        Text { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
               visible: find.query.length > 0; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11
               text: find.matches.length ? (find.cur + 1) + " / " + find.matches.length : qsTr("0 resultados") }
    }
    Shortcut { sequence: "Ctrl+F"; onActivated: { find.open = true; findIn.forceActiveFocus(); findIn.selectAll() } }

    Shortcut { sequence: "Ctrl+N"; onActivated: win.newNote() }
    Shortcut { sequence: "Ctrl+P"; onActivated: win.printNote() }
    PrintLater { id: printSheet; topInset: win.titlebarHeight; onClosed: editor.forceActiveFocus() }
    // Consultar (Ctrl+Súper+D o Edición ▸ Consultar): definición flotante de la palabra, como el diccionario de macOS.
    // Palabra seleccionada o la que está bajo el cursor; definición del Wikcionario en español
    Shortcut { sequence: "Ctrl+Meta+D"; onActivated: win.lookUp() }
    Item { id: lookAnchor; parent: editor; width: 1; height: 1 }
    property string dictWord: ""
    property string dictText: ""
    property string dictState: ""      // busy · ok · none · error
    function lookUp() {
        if (editor.selectedText.trim() === "") editor.selectWord()
        const w = editor.selectedText.trim().replace(/[^\p{L}\-]/gu, "")
        if (w === "") return
        const a = editor.positionToRectangle(editor.selectionStart), b = editor.positionToRectangle(editor.selectionEnd)
        lookAnchor.x = a.x; lookAnchor.y = a.y; lookAnchor.height = a.height
        lookAnchor.width = Math.max(1, b.y === a.y ? b.x - a.x : 1)
        dictWord = w; dictText = ""; dictState = "busy"
        dictPop.show(lookAnchor)
        const x = new XMLHttpRequest()
        x.onreadystatechange = function () {
            if (x.readyState !== XMLHttpRequest.DONE || win.dictWord !== w) return
            if (x.status !== 200) { win.dictState = "error"; return }
            try {
                const pages = JSON.parse(x.responseText).query.pages
                const ex = pages[Object.keys(pages)[0]].extract || ""
                const d = win.parseDefs(ex)
                win.dictText = d; win.dictState = d ? "ok" : "none"
            } catch (e) { win.dictState = "none" }
        }
        x.open("GET", "https://es.wiktionary.org/w/api.php?action=query&prop=extracts&explaintext=1&redirects=1&format=json&titles="
               + encodeURIComponent(w.toLowerCase()))
        x.send()
    }
    // Del texto del Wikcionario: la sección «Español» y, dentro, las tres primeras acepciones (sin etimología ni
    // pronunciación), con su categoría gramatical delante
    function parseDefs(ex) {
        let i = ex.search(/==\s*Español\s*==/)
        if (i < 0) return ""
        let sec = ex.slice(i).replace(/^==\s*Español\s*==/, "")
        const end = sec.search(/\n==\s*[^=]/)
        if (end > 0) sec = sec.slice(0, end)
        const lines = sec.split("\n").map(l => l.trim())
        const pos = /^=+\s*(Sustantivo|Verbo|Adjetivo|Adverbio|Preposición|Pronombre|Conjunción|Interjección|Artículo|Locución)[^=]*=+$/
        const out = []; let cat = "", on = false
        for (let k = 0; k < lines.length && out.length < 3; ++k) {
            const l = lines[k]
            if (/^=+.*=+$/.test(l)) { const m = l.match(pos); on = !!m; if (m) cat = l.replace(/=/g, "").trim(); continue }
            if (!on || l === "" || /^(Sinónimo|Antónimo|Relacionado|Hipónimo|Hiperónimo|Ejemplo|Uso|Ámbito|Véase|Traducciones)/.test(l)) continue
            if (/^\d+$/.test(l)) continue
            out.push((out.length === 0 && cat ? cat.toLowerCase() + ". " : "") + (out.length + 1) + ". " + l.replace(/^\d+\s*/, ""))
        }
        return out.join("\n")
    }
    Popover {
        id: dictPop
        Column {
            width: 320; spacing: 6
            Text { text: win.dictWord; color: Theme.textPrimary; font.family: Theme.displayFor(20); font.pixelSize: 20; font.weight: Font.Bold }
            Row { visible: win.dictState === "busy"; spacing: 8
                  Spinner { size: 16 }
                  Text { text: qsTr("Buscando…"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 } }
            Text { visible: win.dictState !== "busy"; opacity: visible ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                   width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.15
                   color: win.dictState === "ok" ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 13
                   text: win.dictState === "ok" ? win.dictText : win.dictState === "error" ? qsTr("No se pudo consultar el diccionario (sin conexión).")
                         : qsTr("No hay ninguna definición para «%1».").arg(win.dictWord) }
            Line { width: parent.width; color: Theme.separator }
            Text { text: qsTr("Diccionario · Wikcionario"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
        }
    }
    Shortcut { sequence: "Ctrl+T"; onActivated: fontPop.toggle(aaBtn) }
    Popover {
        id: fontPop
        FontPicker { family: win.noteFamily; size: win.noteSize; onPicked: (f, z) => win.setLetra(f, z) }
    }
    Connections {
        target: AppActions
        function onActionInvoked(a) {
            if (a === "close") win.closeRequested()
            else if (a === "newNote") win.newNote()
            else if (a === "print") win.printNote()
            else if (a === "selectAll") editor.selectAll()
            else if (a === "lookUp") win.lookUp()
            else if (a === "copy") editor.copy()
            else if (a === "paste") editor.paste()
            else if (a === "cut") editor.cut()
        }
    }
}
