import QtQuick
import BCShell

// Hoja «Imprimir» de macOS 27: a la izquierda la vista previa con sus páginas y a la derecha la impresora y las opciones.
//   PrintSheet { id: ps }  …  ps.files([rutas])   |   ps.text(título, texto)
FileSheet {
    id: ps
    title: qsTr("Imprimir")
    okText: qsTr("Imprimir")
    sheetW: 640
    anchors.fill: parent; z: 60
    extraText: qsTr("Guardar como PDF…")
    extraEnabled: ready
    okEnabled: ready && !!printer && !sending
    readonly property bool ready: (Printers.doc.pages || 0) > 0
    property string chosen: ""                       // la última usada, si no, la predeterminada
    readonly property var printer: Printers.list.find(p => p.name === chosen) || Printers.list.find(p => p.isDefault) || Printers.list[0] || null
    property int copies: 1
    property string range: ""
    property bool mono: false
    property bool duplex: false
    property bool sending: false
    property string problem: ""
    // Tamaños de papel corrientes, con su nombre en IPP
    readonly property var papers: [["iso_a4_210x297mm", "A4"], ["iso_a5_148x210mm", "A5"], ["iso_a3_297x420mm", "A3"], ["na_letter_8.5x11in", qsTr("Carta")], ["na_legal_8.5x14in", qsTr("Legal")],
                                   ["iso_a6_105x148mm", "A6"], ["na_index-4x6_4x6in", "10 × 15 cm"], ["oe_photo-l_3.5x5in", "9 × 13 cm"]].filter(p => !printer || !printer.papers.length || printer.papers.indexOf(p[0]) >= 0)
    property string paper: ""
    readonly property string paperNow: papers.some(p => p[0] === paper) ? paper : (printer && papers.some(p => p[0] === printer.paper) ? printer.paper : papers.length ? papers[0][0] : "")
    function begin() { bye.stop(); copies = 1; range = ""; duplex = false; problem = ""; sending = false; Printers.refresh(); open = true; forceActiveFocus() }
    function files(paths) { const l = paths.filter(p => Printers.canPrint(p)); if (!l.length) return; Printers.openFiles(l); begin() }
    function text(title, body) { Printers.openText(title, body); begin() }
    signal closed()
    function hide() { open = false; bye.start(); closed() }
    Timer { id: bye; interval: Math.max(1, Theme.d(Theme.durSheet)); onTriggered: Printers.closeDoc() }     // cuando la hoja ya no se ve
    onRejected: hide()
    onExtraClicked: Printers.savePdf(qsTr("Guardar como PDF"))
    onAccepted: { sending = true; problem = ""; Printers.print(printer.name, { copies: copies, pages: range, mono: mono && printer.color, duplex: duplex && printer.duplex, paper: paperNow }) }
    Keys.onReturnPressed: if (okEnabled) accepted()
    Keys.onEscapePressed: hide()
    Connections {
        target: Printers
        enabled: ps.open
        function onPrinted(ok, message) { ps.sending = false; if (ok) ps.hide(); else ps.problem = message }
        function onSaved(path) { ps.hide() }
    }
    PopMenu { id: menu }

    component Lbl: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    component Entry: Item {
        id: ln
        property string label
        default property alias content: slot.data
        property bool rule: y > 0
        width: parent ? parent.width : 0; height: 34
        Lbl { x: 12; anchors.verticalCenter: parent.verticalCenter; text: ln.label; width: Math.min(implicitWidth, ln.width * 0.5); elide: Text.ElideRight }
        Row { id: slot; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8 }
        Line { visible: ln.rule; x: 12; width: parent.width - 24 }
    }
    // Valor con ⌃⌄ que abre un menú
    component Choice: Item {
        id: ch
        property var options: []             // [[clave, texto]]
        property string current: ""
        property string empty: "—"
        signal picked(string k)
        readonly property string shown: { const o = options.find(x => x[0] === current); return o ? o[1] : empty }
        function pop() { if (options.length) menu.drop(ch, options.map(o => ({ label: o[1], cmd: o[0], checked: o[0] === current })), (c) => ch.picked(c), true) }
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: ct.width + 26; height: 24
        Lbl { id: ct; anchors.verticalCenter: parent.verticalCenter; text: ch.shown; width: Math.min(implicitWidth, 190); elide: Text.ElideMiddle }
        Rectangle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; radius: 10; color: chm.pressed ? Theme.fillPressed : chm.containsMouse ? Theme.fillHover : Theme.tileFill; Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                    Icon { anchors.centerIn: parent; name: "pan-up-down-symbolic"; size: 14; color: Theme.textPrimary } }
        MouseArea { id: chm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: ch.pop() }
        KeyFocus { radius: 8; role: Accessible.ComboBox; name: ch.shown; onPress: ch.pop() }
    }
    component Tog: Rectangle {
        id: tg
        property bool on: false
        property string name
        signal toggled(bool v)
        width: 38; height: 22; radius: 11; anchors.verticalCenter: parent ? parent.verticalCenter : undefined; opacity: enabled ? 1 : 0.38; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        color: on ? Theme.accent : Theme.tone(Qt.rgba(1, 1, 1, 0.22), Qt.rgba(0, 0, 0, 0.12))
        Behavior on color { ColorAnimation { duration: Theme.tFast } }
        Rectangle { y: 2; x: tg.on ? tg.width - width - 2 : 2; width: 18; height: 18; radius: 9; color: "white"; Behavior on x { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
        MouseArea { anchors.fill: parent; enabled: tg.enabled; onClicked: tg.toggled(!tg.on) }
        KeyFocus { role: Accessible.CheckBox; on: tg.on; name: tg.name; onPress: tg.toggled(!tg.on) }
    }

    Item {
        width: parent.width; height: Math.max(paperBox.height + 40, right.height)
        // Vista previa
        Rectangle {
            id: paperBox
            width: 236; height: Math.max(130, Math.min(318, Math.max(ps.looseH - 40, right.height - 40))); radius: 10      // en una ventana baja, la página se hace más pequeña
             color: Theme.tone(Qt.rgba(0, 0, 0, 0.28), Qt.rgba(0, 0, 0, 0.07))
            // Dos hojas: la de ahora se queda hasta que la otra está lista, y entonces se cruzan (antes se quedaba en blanco)
            property bool second: false
            property real mix: 1                 // la nueva aparece encima de la de antes, que se va cuando ya no se ve
            onSecondChanged: mixGo.restart()
            NumberAnimation { id: mixGo; target: paperBox; property: "mix"; from: 0; to: 1; duration: Theme.tBase; easing.type: Easing.OutQuad }
            readonly property string now: Printers.doc.image || ""
            onNowChanged: load()
            Component.onCompleted: load()
            function load() { if (now === "") { sheetA.source = sheetB.source = ""; return } const b = second ? sheetA : sheetB; b.source = ""; b.source = now }
            readonly property Image sheet: second ? sheetB : sheetA
            component Sheet: Image {
                id: sh
                property bool on: false
                anchors.fill: parent; anchors.margins: 14; fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false; mipmap: true
                z: on ? 1 : 0; opacity: status !== Image.Ready ? 0 : on ? paperBox.mix : paperBox.mix < 1 ? 1 : 0; visible: opacity > 0
                // Sombra de la hoja en tres capas: una sola se veía como un filo gris a la derecha y abajo
                Repeater { model: 3
                           Rectangle { required property int index; z: -1; anchors.centerIn: parent; anchors.verticalCenterOffset: 1 + index; width: parent.paintedWidth + 1 + index * 4; height: parent.paintedHeight + 1 + index * 4; radius: 1 + index * 2; color: Qt.rgba(0, 0, 0, 0.09 - index * 0.02) } }
            }
            Sheet { id: sheetA; on: !paperBox.second; onStatusChanged: if (status === Image.Ready && paperBox.second) paperBox.second = false }
            Sheet { id: sheetB; on: paperBox.second; onStatusChanged: if (status === Image.Ready && !paperBox.second) paperBox.second = true }
            Spinner { anchors.centerIn: parent; opacity: ps.open && !Printers.doc.error && paperBox.sheet.status !== Image.Ready ? 1 : 0; visible: opacity > 0; running: visible; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
            Lbl { anchors.centerIn: parent; width: parent.width - 30; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; color: Theme.textSecondary; text: Printers.doc.error || "" }
        }
        Row {
            anchors.horizontalCenter: paperBox.horizontalCenter; y: paperBox.height + 8; spacing: 10; opacity: ps.ready ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
            component Arrow: Rectangle {
                id: ar
                property string icon; property bool can; property string name; signal go()
                width: 24; height: 24; radius: 12; color: arm.pressed && can ? Theme.fillPressed : arm.containsMouse && can ? Theme.fillHover : Theme.off(Theme.fillHover); opacity: can ? 1 : 0.35
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } } Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                Icon { anchors.centerIn: parent; name: ar.icon; size: 16; color: Theme.textPrimary }
                MouseArea { id: arm; anchors.fill: parent; hoverEnabled: true; onClicked: if (ar.can) ar.go() }
                KeyFocus { name: ar.name; onPress: if (ar.can) ar.go() }
            }
            Arrow { icon: "pan-start-symbolic"; name: qsTr("Página anterior"); can: Printers.doc.page > 1; onGo: Printers.showPage(Printers.doc.page - 1) }
            Lbl { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; color: Theme.textSecondary; text: qsTr("%1 de %2").arg(Printers.doc.page || 0).arg(Printers.doc.pages || 0) }
            Arrow { icon: "pan-end-symbolic"; name: qsTr("Página siguiente"); can: Printers.doc.page < Printers.doc.pages; onGo: Printers.showPage(Printers.doc.page + 1) }
        }
        Column {
            id: right
            x: paperBox.width + 18; width: parent.width - x; spacing: 12
            Rectangle {
                width: parent.width; height: c1.height; radius: 10; color: Theme.gg ? Theme.cardBg : Theme.tileFill
                Column {
                    id: c1; width: parent.width
                    Entry { label: qsTr("Impresora")
                           Choice { options: Printers.list.map(p => [p.name, p.title]).concat([["+", qsTr("Añadir impresora…")]]); current: ps.printer ? ps.printer.name : ""; empty: qsTr("Ninguna")
                                    onPicked: (k) => { if (k === "+") Launcher.run("bc-shell", ["--app", "settings", "--open", "impresoras"]); else ps.chosen = k } } }
                    Desplegable { open: ps.printer !== null && ps.printer.state === "parada" || (ps.printer !== null && ps.printer.note !== qsTr("Lista")); Entry { rule: true; label: qsTr("Estado"); Lbl { color: Theme.textSecondary; text: ps.printer ? ps.printer.note : "" } } }
                    Entry { label: qsTr("Copias"); Stepper { from: 1; to: 999; value: ps.copies; onEdited: (v) => ps.copies = v } }
                }
            }
            Rectangle {
                width: parent.width; height: c2.height; radius: 10; color: Theme.gg ? Theme.cardBg : Theme.tileFill
                Column {
                    id: c2; width: parent.width
                    Entry { label: qsTr("Páginas")
                           Segmented { scale: 0.86; transformOrigin: Item.Right; options: [{ k: "todas", t: qsTr("Todas") }, { k: "algunas", t: qsTr("Algunas") }]; current: ps.range === "" && !rangeIn.forced ? "todas" : "algunas"
                                       onPicked: (k) => { if (k === "todas") { rangeIn.forced = false; ps.range = ""; rangeIn.text = "" } else { rangeIn.forced = true; rangeIn.input.forceActiveFocus() } } } }
                    Desplegable { open: rangeIn.forced; Entry { rule: true; label: qsTr("Cuáles")
                           SheetField { id: rangeIn; property bool forced: false; width: 150; hint: "1-3, 5"; onEdited: ps.range = text; onAccepted: if (ps.okEnabled) ps.accepted(); onRejected: ps.hide() } } }
                    Desplegable { open: ps.printer !== null && ps.printer.color; Entry { rule: true; label: qsTr("Blanco y negro"); Tog { name: qsTr("Blanco y negro"); on: ps.mono; onToggled: (v) => ps.mono = v } } }
                    Desplegable { open: ps.printer !== null && ps.printer.duplex; Entry { rule: true; label: qsTr("Doble cara"); Tog { name: qsTr("Doble cara"); on: ps.duplex; onToggled: (v) => ps.duplex = v } } }
                    Desplegable { open: ps.papers.length > 0; Entry { rule: true; label: qsTr("Tamaño del papel"); Choice { options: ps.papers; current: ps.paperNow; onPicked: (k) => ps.paper = k } } }
                }
            }
            Desplegable { id: tail; open: now !== ""
            Lbl { width: parent.width; leftPadding: 12; rightPadding: 12; wrapMode: Text.WordWrap; font.pixelSize: 12; color: ps.problem !== "" ? Theme.red : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.tPress } }
                  Binding on text { when: tail.now !== ""; value: tail.now; restoreMode: Binding.RestoreNone } }
            readonly property string now: ps.problem !== "" ? ps.problem : ps.sending ? qsTr("Enviando a la impresora…") : !Printers.list.length ? qsTr("No hay ninguna impresora. Puedes guardarlo como PDF o añadir una en Ajustes ▸ Impresoras.") : "" }
        }
    }
}
