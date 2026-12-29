import QtQuick
import BCShell

// Panel Abrir / Guardar de BC OS (como NSOpenPanel y NSSavePanel de macOS 27). Lo abre el portal de archivos
// («bc-shell --portal») para cualquier app: GTK, Qt, Firefox, Flatpak… La petición llega en --open como JSON
// { mode: open|save, title, accept, multiple, directory, name, folder, filters: [{ name, globs }], current,
//   choices: [{ id, label, options: [{ id, label }], value }] } (casillas y listas que añade la app).
// Al aceptar escribe una URI file:// por línea (y «filter:<nombre>», «tags:<colores>» y «choice:<id>\t<valor>») en la salida estándar.
// Guardar sale en pequeño (nombre, etiquetas, ubicación y formato), como en macOS; con ⌄ se abre entero, con sus carpetas,
// y se acuerda. Antes salía siempre entero y parecía que se abría Archivos en vez de guardar.
AppWindow {
    id: win
    dialog: true
    lights: false                        // un panel, no una app: se cierra con Cancelar o Esc
    width: big ? 860 : 480 + 2 * sh
    height: big ? 540 : smallH + 2 * sh
    minimumWidth: (big && wantBig ? 640 : 480) + 2 * sh       // al ampliar, después: Qt daría un tirón hasta el mínimo nuevo
    minimumHeight: (big && wantBig ? 320 : smallH) + 2 * sh
    sidebarWidth: big ? sideW : 0
    titlebarHeight: big ? 52 : 0
    edgeFade: big
    // Entero o en pequeño. `wantBig` es lo pedido y `big` lo que se ve: cambia cuando a la ventana le llega su tamaño nuevo
    property bool wantBig: !save || Settings.savePanelFull
    property bool big: true
    readonly property int smallH: 22 + 26 + 12 + 22 + 12 + 26 + (filters.length ? 12 + 26 : 0) + (choices.length ? 10 + 26 * choices.length : 0) + 20 + 28 + 18
    function expand(on) {
        if (on === wantBig) return
        const w = (on ? 860 : 480 + 2 * sh), h = (on ? 540 : smallH + 2 * sh), p = Quick.windowPos, s = Quick.windowArea
        placeMenu = filterMenu = pathMenu = false; asking = null
        wantBig = on
        Settings.savePanelFull = on
        // Crece y encoge por los lados y hacia abajo, sin salirse del sitio que hay entre la barra de menús y el Dock
        let x = Math.round(p.x + (width - w) / 2), y = p.y
        if (s.width > 0) { x = Math.max(s.x - sh, Math.min(x, s.x + s.width + sh - w)); y = Math.max(s.y - sh, Math.min(y, s.y + s.height + sh - h)) }
        if (WindowControl.canPlace) WindowControl.setGeometry(x, y, w, h); else { width = w; height = h }
        grown.restart()
    }
    function settle() { if (big !== wantBig) { big = wantBig; if (save) nameField.forceActiveFocus() } }
    Connections { target: win; function onWidthChanged() { if (win.big !== win.wantBig && Math.abs(win.width - (win.wantBig ? 860 : 480 + 2 * win.sh)) < 40) win.settle() } }
    Timer { id: grown; interval: 260; onTriggered: win.settle() }
    readonly property var req: { try { return JSON.parse(AppConfig.openArg || "{}") } catch (e) { return ({}) } }
    readonly property bool save: req.mode === "save"
    readonly property bool multiple: !!req.multiple && !save
    readonly property bool dirMode: !!req.directory && !save
    readonly property var filters: req.filters && req.filters.length ? req.filters : []
    // Lo que añade la app (en LibreOffice, guardar con contraseña): casillas y listas
    readonly property var choices: req.choices || []
    property var picks: { const o = {}; for (const c of choices) o[c.id] = c.value; return o }
    property var asking: null            // la lista abierta: { c, x, y, w }
    function pick(id, v) { const o = Object.assign({}, picks); o[id] = v; picks = o }
    property int filterIdx: Math.min(req.current || 0, Math.max(0, filters.length - 1))
    title: req.title || (save ? qsTr("Guardar") : qsTr("Abrir"))
    readonly property string acceptText: req.accept || (save ? qsTr("Guardar") : dirMode ? qsTr("Elegir") : qsTr("Abrir"))
    readonly property real sideW: 190
    property string view: "icons"
    property var sel: []                 // rutas elegidas
    property bool askReplace: false
    property bool filterMenu: false
    property bool pathMenu: false
    property bool placeMenu: false
    property var tags: []                // colores elegidos: los pone el portal cuando la app ha escrito el archivo
    readonly property string folderName: { const c = Files.crumbs; return c.length ? (c[c.length - 1].name || (c[c.length - 1].home ? qsTr("Inicio") : "/")) : "/" }
    // Cambiar de carpeta o de vista: lo de antes se apaga y entra lo nuevo
    property string drawn: "icons"
    property var todo: null
    property string dest: Files.path        // a dónde se va (la barra lateral lo marca ya)
    function go(f, d, target) { todo = f; if (target) dest = target; if (Files.path === target) { todo = null; return } areaSw.run(d || 0) }
    Swap { id: areaSw; target: views; shift: 16; onSwap: { const f = win.todo; win.todo = null; if (f) f(); win.drawn = win.view; win.dest = Files.path } }
    onViewChanged: areaSw.run(0)

    // Patrones del formato actual → expresiones regulares («*.png» → /^.*\.png$/i)
    readonly property var globs: {
        const f = filters[filterIdx]
        if (!f || !f.globs || f.globs.indexOf("*") >= 0) return []
        return f.globs.map(g => new RegExp("^" + g.replace(/[.+^${}()|\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".")
                                                 .replace(/\[!/g, "[^") + "$", "i"))
    }
    // Lo que no se puede elegir sale atenuado (como en macOS): archivos al guardar o al elegir carpeta, y los que no
    // casan con el formato
    function allowed(kind, name) {
        if (kind === "carpeta") return true
        if (save || dirMode) return false
        if (!globs.length) return true
        for (const re of globs) if (re.test(name)) return true
        return false
    }
    function uri(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
    function join(dir, n) { return (dir === "/" ? "" : dir) + "/" + n }
    function select(path, kind, name, mods) {
        if (!allowed(kind, name) || (save && kind !== "carpeta")) return
        if (multiple && (mods & Qt.ControlModifier)) {
            const s = sel.slice(), i = s.indexOf(path)
            if (i >= 0) s.splice(i, 1); else s.push(path)
            sel = s
        } else sel = [path]
    }
    function activate(path, kind, name) {
        if (kind === "carpeta") { go(() => Files.open(path), 1, path); return }
        if (allowed(kind, name)) { sel = [path]; accept() }
    }
    readonly property bool selIsFolder: sel.length === 1 && Files.exists(sel[0]) && Files.infoForPath(sel[0]).kind === "carpeta"
    readonly property bool canAccept: save ? nameField.text.trim() !== "" && nameField.text.indexOf("/") < 0
                                     : dirMode ? true : sel.length > 0
    function finishWith(paths) {
        const out = paths.map(uri)
        if (filters.length) out.push("filter:" + filters[filterIdx].name)
        if (save && tags.length) out.push("tags:" + tags.join(","))
        for (const c of choices) out.push("choice:" + c.id + "\t" + picks[c.id])
        AppConfig.finish(out, true)
    }
    function cancel() { AppConfig.finish([], false) }
    // Esc: cierra lo último que se ha abierto; sin nada abierto, cancela
    function back() { if (askReplace) askReplace = false; else if (placeMenu || filterMenu || pathMenu || asking) { placeMenu = filterMenu = pathMenu = false; asking = null } else cancel() }
    function accept() {
        if (!canAccept) { Sounds.play("error"); return }
        if (save) {
            let n = nameField.text.trim()
            // Como macOS: añade la extensión del formato si falta
            const f = filters[filterIdx]
            const ext = f && f.globs ? f.globs.find(g => /^\*\.[A-Za-z0-9]+$/.test(g)) : undefined
            if (ext && globs.length && !globs.some(re => re.test(n))) n += ext.slice(1)
            const p = join(Files.path, n)
            if (Files.exists(p) && !askReplace) { pendingSave = p; askReplace = true; return }
            finishWith([p]); return
        }
        if (dirMode) { finishWith([sel.length === 1 && selIsFolder ? sel[0] : Files.path]); return }
        // Abrir con una carpeta elegida: entra en ella (como macOS)
        if (selIsFolder) { const p = sel[0]; go(() => Files.open(p), 1, p); return }
        finishWith(sel.filter(p => !Files.infoForPath(p).kind || Files.infoForPath(p).kind !== "carpeta"))
    }
    property string pendingSave: ""
    function volumeIcon(kind) { return kind === "red" ? "folder-remote-symbolic" : kind === "cd" ? "drive-removable-media-symbolic" : "drive-removable-media-usb-symbolic" }
    function newFolder() {
        let n = qsTr("carpeta sin título"), i = 2
        while (Files.exists(join(Files.path, n))) n = qsTr("carpeta sin título %1").arg(i++)
        if (Files.newFolder(n)) { const p = join(Files.path, n); go(() => Files.open(p), 1, p) }
    }

    Connections { target: Files; function onPathChanged() { win.sel = []; win.pathMenu = false; win.dest = Files.path } }
    Component.onCompleted: {
        big = wantBig = !save || Settings.savePanelFull       // sin enlace: otro panel que se amplía no cambia este
        if (req.folder && Files.exists(req.folder)) Files.open(req.folder)
        else if (save) Files.place("documents")
        nameField.text = req.name || (save ? qsTr("Sin título") : "")
        if (save) {
            nameField.forceActiveFocus()
            const dot = nameField.text.lastIndexOf(".")
            nameField.select(0, dot > 0 ? dot : nameField.text.length)   // nombre sin la extensión, como macOS
        } else body.forceActiveFocus()
    }
    onCloseRequested: cancel()

    component Head: Text { x: 18; opacity: Theme.edge(sideFlick, y, height); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold; height: 26; verticalAlignment: Text.AlignBottom; bottomPadding: 4 }
    component Place: Rectangle {
        id: pl
        property string icon
        property string label
        property string target
        x: 10; width: win.sideW - 20; height: 32; radius: 8
        opacity: Theme.edge(sideFlick, y, height)
        readonly property bool on: win.dest === target
        color: on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : ph.pressed ? Qt.rgba(0.5, 0.5, 0.5, 0.14) : Theme.clear
        Behavior on color { ColorAnimation { duration: Theme.cFast } }
        Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: pl.icon; size: 18; color: win.awake ? Theme.accentText : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        Text { x: 36; width: parent.width - 44; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: pl.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        MouseArea { id: ph; anchors.fill: parent; onClicked: win.go(() => Files.open(pl.target), 0, pl.target) }
        KeyFocus { name: pl.label; onPress: win.go(() => Files.open(pl.target), 0, pl.target) }
    }
    component Btn: PushBtn {}
    // ⌄ enseña el panel entero, con sus carpetas; ⌃ lo vuelve a dejar en pequeño
    component ExpandBtn: Rectangle {
        width: 26; height: 26; radius: 7
        color: exM.pressed ? Theme.fillPressed : exM.containsMouse ? Theme.fillHover : Theme.tone(Qt.rgba(1, 1, 1, 0.12), "white"); border.width: Theme.lightUi ? 1 : 0; border.color: Qt.rgba(0, 0, 0, 0.1)
        Behavior on color { ColorAnimation { duration: Theme.cPress } }
        Icon { anchors.centerIn: parent; name: Icons.chevronDown; size: 13; color: Theme.textPrimary; rotation: win.wantBig ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } }
        MouseArea { id: exM; anchors.fill: parent; hoverEnabled: true; onClicked: win.expand(!win.wantBig) }
        KeyFocus { name: win.wantBig ? qsTr("Mostrar menos") : qsTr("Mostrar las carpetas"); onPress: win.expand(!win.wantBig) }
    }
    component Label: Text { width: 116; height: 26; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    // Botón con lo elegido y las dos flechas, como los desplegables de macOS
    component Drop: Rectangle {
        id: drop
        property string text
        property string icon: ""
        property bool several: true
        readonly property real natural: dropT.implicitWidth + (icon ? 62 : 40)
        signal hit()
        height: 26; radius: 7
        color: dropM.pressed ? Theme.fillPressed : Theme.tone(Qt.rgba(1, 1, 1, 0.12), "white"); border.width: Theme.lightUi ? 1 : 0; border.color: Qt.rgba(0, 0, 0, 0.1)
        Behavior on color { ColorAnimation { duration: Theme.cPress } }
        Icon { visible: drop.icon !== ""; x: 9; anchors.verticalCenter: parent.verticalCenter; name: drop.icon; size: 15; color: Theme.accent }
        Text { id: dropT; x: drop.icon ? 32 : 10; anchors.verticalCenter: parent.verticalCenter; width: Math.min(Math.ceil(implicitWidth), drop.width - x - 28); elide: Text.ElideMiddle
               text: drop.text; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        Rectangle { anchors.right: parent.right; anchors.rightMargin: 3; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; radius: 5; color: Theme.accent
            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 0; text: "⌃"; color: "white"; font.pixelSize: 10; font.bold: true }
            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 6; text: "⌄"; color: "white"; font.pixelSize: 10; font.bold: true } }
        MouseArea { id: dropM; anchors.fill: parent; enabled: drop.several; onClicked: drop.hit() }
        KeyFocus { name: drop.text; onPress: if (drop.several) drop.hit() }
    }
    // Una opción de la app: casilla con su texto, o lista con su nombre delante. `at`: dónde empieza el control en el panel pequeño
    component Extra: Item {
        id: ex
        property var c
        property real at: 0
        readonly property bool several: c.options.length > 0
        readonly property bool on: win.picks[c.id] === "true"
        readonly property string name: several && !/[:：]$/.test(c.label) && c.label !== "" ? c.label + ":" : c.label
        function flip() { win.pick(c.id, on ? "false" : "true") }
        height: 26; width: at ? parent.width : several ? exD.x + exD.width : exT.x + exT.width
        Label { id: exL; visible: ex.several; x: ex.at ? 10 : 0; width: ex.at ? 116 : Math.min(200, Math.ceil(implicitWidth)); text: ex.name }
        Drop {
            id: exD
            visible: ex.several; x: ex.at || (ex.c.label !== "" ? exL.width + 8 : 0); width: ex.at ? ex.width - x - 34 : Math.min(260, natural)
            text: { const o = ex.c.options.find(o => o.id === win.picks[ex.c.id]); return o ? o.label : "" }
            onHit: { const p = exD.mapToItem(body, 0, 0); win.placeMenu = win.filterMenu = win.pathMenu = false; win.asking = win.asking ? null : { c: ex.c, x: p.x, y: p.y, w: exD.width } }
        }
        Rectangle {
            visible: !ex.several; x: ex.at + 1; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 5
            color: ex.on ? Theme.accent : exM.pressed ? Theme.fillPressed : Theme.tone(Qt.rgba(1, 1, 1, 0.12), "white"); border.width: 1; border.color: ex.on ? Theme.accent : Theme.tone(Qt.rgba(1, 1, 1, 0.18), Qt.rgba(0, 0, 0, 0.2))
            Behavior on color { ColorAnimation { duration: Theme.cFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
            Icon { anchors.centerIn: parent; name: "object-select-symbolic"; size: 12; color: "white"; opacity: ex.on ? 1 : 0; scale: ex.on ? 1 : 0.5
                   Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                   Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } } }
            KeyFocus { role: Accessible.CheckBox; on: ex.on; name: ex.c.label; onPress: ex.flip() }
        }
        Text { id: exT; visible: !ex.several; x: ex.at + 24; width: Math.min(Math.ceil(implicitWidth), ex.at ? ex.width - x - 34 : 420); height: 26; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; text: ex.c.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        MouseArea { id: exM; visible: !ex.several; x: ex.at; width: exT.x + exT.width - x; height: 26; onClicked: ex.flip() }
    }
    // Menú desplegable de vidrio (Formato, ruta)
    component PopList: Rectangle {
        id: pop
        property bool up: false
        property var list: []
        property int mark: -1
        property real room: body.height - 16      // lo que cabe
        // Al cerrarse conserva lo que enseñaba, aunque la carpeta o el formato ya hayan cambiado
        property var items: []
        property int current: -1
        Binding on items { when: pop.up; value: pop.list; restoreMode: Binding.RestoreNone }
        Binding on current { when: pop.up; value: pop.mark; restoreMode: Binding.RestoreNone }
        visible: opacity > 0; opacity: up ? 1 : 0
        Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
        signal picked(int i)
        FontMetrics { id: popFm; font.family: Theme.fontFamily; font.pixelSize: 13 }
        readonly property real natural: { let w = 0; for (const it of items) w = Math.max(w, popFm.advanceWidth(it.text || "")); return w }
        width: Math.max(180, natural + 66); height: Math.min(Math.ceil(popCol.height) + 10, room); radius: 10
        color: Theme.tone(Qt.rgba(0.17, 0.17, 0.19, 1), Qt.rgba(0.98, 0.98, 0.99, 1))
        border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.11), Qt.rgba(0, 0, 0, 0.1))
        z: 50
        // La misma sombra en dos capas que los demás menús de las apps (una sola, más oscura, parecía un borde doble abajo)
        Rectangle { z: -2; x: -5; y: 2; width: parent.width + 10; height: parent.height + 8; radius: parent.radius + 4; color: Qt.rgba(0, 0, 0, Theme.mix(0.16, 0.05)) }
        Rectangle { z: -1; x: -1; y: 1; width: parent.width + 2; height: parent.height + 3; radius: parent.radius + 1; color: Qt.rgba(0, 0, 0, Theme.mix(0.28, 0.09)) }
        scale: up ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        // LibreOffice trae dos docenas de formatos: los que no caben se alcanzan con la rueda, y se abre por el elegido
        Flickable {
            id: popFlick
            x: 5; y: 5; width: pop.width - 10; height: pop.height - 10; contentHeight: popCol.height; clip: contentHeight > height + 1; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: popCol
                width: popFlick.width
                Repeater {
                    model: pop.items
                    Rectangle {
                        required property int index
                        required property var modelData
                        width: popCol.width; height: modelData.sep ? 9 : 22; radius: 6
                        Line { visible: !!modelData.sep; x: 6; y: 4; width: parent.width - 12 }
                        color: pm.containsMouse ? Theme.accent : Theme.off(Theme.accent); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                        Text { x: 8; width: 14; anchors.verticalCenter: parent.verticalCenter; text: index === pop.current ? "✓" : ""; font.pixelSize: 12
                               color: pm.containsMouse ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        Icon { visible: !!modelData.icon; x: 24; anchors.verticalCenter: parent.verticalCenter; name: modelData.icon || ""; size: 15
                               color: pm.containsMouse ? "white" : Theme.accent; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        Text { x: modelData.icon ? 46 : 26; anchors.verticalCenter: parent.verticalCenter; text: modelData.text || ""; font.family: Theme.fontFamily; font.pixelSize: 13
                               color: pm.containsMouse ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        MouseArea { id: pm; anchors.fill: parent; enabled: pop.up && !modelData.sep; hoverEnabled: true; onClicked: pop.picked(index) }
                    }
                }
            }
        }
        OverlayScroll { flick: popFlick }
        onUpChanged: if (up) Qt.callLater(showMark)
        function showMark() { popCol.forceLayout(); popFlick.contentY = Math.max(0, Math.min(popCol.height - popFlick.height, 22 * (mark + 0.5) - popFlick.height / 2)) }
    }

    // ---- Barra de herramientas ---------------------------------------------------------------
    titlebarContent: [
        Row {
            visible: win.big
            x: win.sideW + 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            Rectangle {
                width: 73; height: Theme.toolH; radius: height / 2; color: Theme.toolFill
                border.width: 1; border.color: Theme.toolRim
                Line { vertical: true; x: 36; y: 9; height: 18 }
                Repeater {
                    model: 2
                    Item {
                        id: nvB
                        required property int index
                        readonly property bool on: index ? Files.canForward : Files.canBack
                        x: index * 36; width: 37; height: 36
                        Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 15; color: nm2.pressed ? Theme.fillPressed : nm2.containsMouse && nvB.on ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                        Icon { anchors.centerIn: parent; name: nvB.index ? Icons.chevronRight : Icons.chevronLeft; size: 16; color: Theme.textPrimary; opacity: nvB.on ? 1 : 0.38; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        MouseArea { id: nm2; anchors.fill: parent; enabled: nvB.on; hoverEnabled: true; onClicked: { const a = nvB.index; win.go(() => a === 0 ? Files.back() : Files.forward(), a === 0 ? -1 : 1) } }
                    }
                }
            }
            // Carpeta actual como menú desplegable con las carpetas que la contienen (como el panel de macOS)
            Rectangle {
                id: pathBtn
                anchors.verticalCenter: parent.verticalCenter
                width: ptT.width + 54; height: 28; radius: 8
                color: pathMa.containsMouse || win.pathMenu ? Theme.tileFill : Theme.off(Theme.tileFill)
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                Icon { id: ptI; x: 8; anchors.verticalCenter: parent.verticalCenter; name: "folder"; size: 16; color: Theme.accent }
                Text { id: ptT; x: 30; anchors.verticalCenter: parent.verticalCenter; width: Math.min(Math.ceil(implicitWidth), 190, Math.max(60, win.width - 2 * win.sh - win.sideW - 384)); elide: Text.ElideMiddle      // en ventanas estrechas cede sitio al buscador
                       text: win.folderName
                       color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold }
                Text { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "⌄"; color: Theme.textSecondary; font.pixelSize: 12 }
                MouseArea { id: pathMa; anchors.fill: parent; hoverEnabled: true; onClicked: { win.filterMenu = false; win.pathMenu = !win.pathMenu } }
            }
        },
        Row {
            visible: win.big
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            Segmented { anchors.verticalCenter: parent.verticalCenter; current: win.view; onPicked: (k) => win.view = k
                        options: [ { k: "icons", icon: "view-grid-symbolic" }, { k: "list", icon: "view-list-symbolic" } ] }
            Rectangle {
                width: Math.max(110, Math.min(200, win.width - 2 * win.sh - win.sideW - 220 - pathBtn.width)); height: Theme.toolH; radius: height / 2; color: Theme.toolFill; border.width: 1; border.color: Theme.toolRim
                anchors.verticalCenter: parent.verticalCenter
                Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                FieldInset { radius: parent.radius; focused: search.activeFocus }
                TextInput {
                    id: search
                    cursorDelegate: TextCursor {}
                    x: 32; width: Math.max(0, parent.width - 44); anchors.verticalCenter: parent.verticalCenter
                    onTextEdited: Files.filter = text
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: color; clip: true
                    Keys.onEscapePressed: { text = ""; Files.filter = ""; body.forceActiveFocus() }
                    FieldHint { x: 2; when: !search.activeFocus; text: qsTr("Buscar"); color: Theme.textSecondary; font: search.font }
                }
            }
        }
    ]

    Item {
        id: body
        anchors.fill: parent
        focus: true
        Keys.onReturnPressed: win.accept()
        Keys.onEnterPressed: win.accept()
        Keys.onEscapePressed: win.back()
        Keys.onPressed: (e) => {
            if ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_Up) { Files.up(); e.accepted = true }
            else if ((e.modifiers & Qt.ControlModifier) && e.modifiers & Qt.ShiftModifier && e.key === Qt.Key_N) { win.newFolder(); e.accepted = true }
            else if ((e.modifiers & Qt.ControlModifier) && (e.key === Qt.Key_Period || e.key === Qt.Key_Colon)) { Files.showHidden = !Files.showHidden; e.accepted = true }
        }

        // ---- Barra lateral ---------------------------------------------------------------------
        Rectangle {
            id: side
            visible: win.big
            y: -win.titlebarHeight; width: win.sideW; height: parent.height + win.titlebarHeight
            color: Theme.gg ? "transparent" : Theme.sidebarFill
            SidebarGlass { anchors.fill: parent; active: win.awake; z: -1 }
            Flickable {
                id: sideFlick
                OverlayScroll { flick: sideFlick }
                y: 8; width: parent.width; height: parent.height - y - Theme.radiusWindow * 0.6      // sin semáforo: empieza arriba
                contentHeight: sideCol.height; clip: true; boundsBehavior: contentHeight > height ? Flickable.DragAndOvershootBounds : Flickable.StopAtBounds
            Column {
                id: sideCol
                width: parent.width
                Head { text: qsTr("Favoritos") }
                Place { icon: Icons.home; label: qsTr("Inicio"); target: Files.placePath("home") }
                Place { icon: Icons.desktop; label: qsTr("Escritorio"); target: Files.placePath("desktop") }
                Place { icon: Icons.document; label: qsTr("Documentos"); target: Files.placePath("documents") }
                Place { icon: Icons.download; label: qsTr("Descargas"); target: Files.placePath("downloads") }
                Place { icon: Icons.image; label: qsTr("Imágenes"); target: Files.placePath("pictures") }
                Place { icon: Icons.music; label: qsTr("Música"); target: Files.placePath("music") }
                Head { text: qsTr("Ubicaciones") }
                Place { icon: "computer-symbolic"; label: qsTr("Este equipo"); target: "/" }
                // Memorias y discos conectados, como en Archivos: se puede guardar en ellos
                Repeater {
                    model: Volumes.list.filter(v => v.path !== "")
                    Place { required property var modelData; icon: win.volumeIcon(modelData.kind); label: modelData.name; target: modelData.path }
                }
            }
            }
        }

        // ---- Contenido -------------------------------------------------------------------------
        Item {
            id: main
            visible: win.big
            x: win.sideW; width: parent.width - win.sideW; height: parent.height
            // Guardar como (panel de guardar)
            Item {
                id: saveRow
                visible: win.save
                width: parent.width; height: visible ? 46 : 0
                Row {
                    anchors.centerIn: parent; spacing: 10
                    Text { anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(implicitWidth); text: qsTr("Guardar como:"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    Item { id: bigName; width: Math.min(320, main.width - 200); height: 26 }
                    ExpandBtn {}
                }
                Line { y: parent.height - 1; width: parent.width }
            }

            Item {
                id: area
                y: saveRow.height; width: parent.width; height: parent.height - y - foot.height - extras.height
                clip: true
                MouseArea { anchors.fill: parent; z: -1; onClicked: { win.sel = []; body.forceActiveFocus() } }
                Item {
                id: views; anchors.fill: parent
                EmptyState { shown: Files.count === 0; anchors.centerIn: parent; k: 0.8; icon: Files.filter ? Icons.search : "folder-symbolic"; title: Files.filter ? qsTr("Sin resultados") : qsTr("Carpeta vacía") }
                GridView {
                    id: grid
                    OverlayScroll { flick: grid }
                    EdgeFade { flick: grid; visible: grid.visible }
                    visible: win.drawn === "icons"
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; topMargin: 10; bottomMargin: 10
                    cellWidth: Math.max(100, Math.floor(width / Math.max(1, Math.floor(width / 108)))); cellHeight: 104
                    model: Files; boundsBehavior: Flickable.DragAndOvershootBounds
                    delegate: Item {
                        id: cell
                        required property string name
                        required property string kind
                        required property string filePath
                        width: grid.cellWidth; height: grid.cellHeight
                        readonly property bool ok: win.allowed(kind, name)
                        readonly property bool on: win.sel.indexOf(filePath) >= 0
                        opacity: ok ? 1 : 0.4
                        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 74; height: 64; radius: 8; color: cell.on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : Theme.clear
                                    Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        FileGlyph { visible: cell.kind !== "imagen" || thumb.opacity < 1; opacity: cell.kind !== "imagen" ? 1 : 1 - thumb.opacity; kind: cell.kind; path: cell.filePath; anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 66; height: 54 }
                        Rectangle { visible: opacity > 0; opacity: thumb.opacity; anchors.centerIn: thumb; width: thumb.paintedWidth + 4; height: thumb.paintedHeight + 4; color: "white"; radius: 2
                                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.15) }
                        Image { id: thumb; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 62; height: 52
                                fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize: Qt.size(62, 52)
                                source: cell.kind === "imagen" ? Quick.mini(cell.filePath, "encaja") : "" }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 68
                            width: Math.min(parent.width - 8, nm.implicitWidth + 8); height: Math.ceil(nm.height) + 2; radius: 4
                            color: cell.on ? Theme.accent : Theme.off(Theme.accent)
                            Behavior on color { ColorAnimation { duration: Theme.cPress } }
                            Text { id: nm; x: 4; width: Math.min(implicitWidth, grid.cellWidth - 16); text: cell.name; elide: Text.ElideMiddle
                                   color: cell.on ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 12 }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: (m) => { win.select(cell.filePath, cell.kind, cell.name, m.modifiers); body.forceActiveFocus() }
                            onDoubleClicked: win.activate(cell.filePath, cell.kind, cell.name)
                        }
                    }
                }
                Item {
                    visible: win.drawn === "list"
                    anchors.fill: parent
                    Row {
                        id: hdr; x: 10; width: parent.width - 20; height: 26
                        Repeater {
                            model: [ { t: qsTr("Nombre"), w: 0.5 }, { t: qsTr("Fecha de modificación"), w: 0.3 }, { t: qsTr("Tamaño"), w: 0.2 } ]
                            Text { required property var modelData; width: hdr.width * modelData.w; height: 26; verticalAlignment: Text.AlignVCenter; leftPadding: 8
                                   text: modelData.t; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                        }
                    }
                    Line { y: 26; width: parent.width }
                    ListView {
                        id: list
                        OverlayScroll { flick: list }
                        EdgeFade { flick: list }
                        y: 28; x: 10; width: parent.width - 20; height: parent.height - 28; clip: true
                        model: Files; boundsBehavior: Flickable.DragAndOvershootBounds
                        delegate: Rectangle {
                            id: row
                            required property int index
                            required property string name
                            required property string kind
                            required property string filePath
                            required property string sizeText
                            required property string modifiedText
                            readonly property bool ok: win.allowed(kind, name)
                            readonly property bool on: win.sel.indexOf(filePath) >= 0
                            width: list.width; height: 26; radius: 6
                            color: on ? Theme.accent : index % 2 ? Theme.tone(Qt.rgba(1, 1, 1, 0.03), Qt.rgba(0, 0, 0, 0.025)) : Theme.clear
                            Behavior on color { ColorAnimation { duration: Theme.cPress } }
                            readonly property color ink: on ? "white" : Theme.textPrimary
                            Row {
                                anchors.fill: parent; opacity: row.ok ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                Item {
                                    width: hdr.width * 0.5; height: parent.height
                                    FileGlyph { x: 8; anchors.verticalCenter: parent.verticalCenter; kind: row.kind; path: row.filePath; width: 20; height: 17 }
                                    Text { x: 34; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; text: row.name; elide: Text.ElideMiddle
                                           color: row.ink; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                }
                                Text { width: hdr.width * 0.3; leftPadding: 8; anchors.verticalCenter: parent.verticalCenter; text: row.modifiedText; elide: Text.ElideRight
                                       color: row.on ? "white" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 12 }
                                Text { width: hdr.width * 0.2; leftPadding: 8; anchors.verticalCenter: parent.verticalCenter; text: row.kind === "carpeta" ? "—" : row.sizeText
                                       color: row.on ? "white" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 12 }
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: (m) => { win.select(row.filePath, row.kind, row.name, m.modifiers); body.forceActiveFocus() }
                                onDoubleClicked: win.activate(row.filePath, row.kind, row.name)
                            }
                        }
                    }
                }
                }
            }

            // ---- Lo que añade la app ----------------------------------------------------------------
            Item {
                id: extras
                visible: win.choices.length > 0
                anchors.bottom: foot.top; width: parent.width; height: visible ? exFlow.height + 18 : 0
                Line { width: parent.width }
                Flow { id: exFlow; x: 18; y: 9; width: parent.width - 18; spacing: 2; Repeater { model: win.big ? win.choices : []; Item { required property var modelData; width: exI.width + 18; height: 26; Extra { id: exI; c: modelData } } } }
            }

            // ---- Pie: formato, nueva carpeta, Cancelar y Abrir/Guardar ------------------------------
            Item {
                id: foot
                anchors.bottom: parent.bottom; width: parent.width; height: 52
                Line { width: parent.width }
                Row {
                    x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Btn { visible: win.save || win.dirMode; text: qsTr("Nueva carpeta"); onClicked: win.newFolder() }
                    Text { visible: win.filters.length > 0; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Formato:"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    Drop { id: fmtBtn; visible: win.filters.length > 0; anchors.verticalCenter: parent.verticalCenter; width: Math.min(natural, Math.max(90, foot.width - 28 - x - goRow.width - 14)); several: win.filters.length > 1
                           text: win.filters.length ? win.filters[win.filterIdx].name : ""; onHit: { win.pathMenu = false; win.filterMenu = !win.filterMenu } }
                }
                Row {
                    id: goRow
                    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Btn { text: qsTr("Cancelar"); onClicked: win.cancel() }
                    Btn { primary: true; text: win.acceptText; enabled: win.canAccept; onClicked: win.accept() }
                }
            }
        }

        // ---- En pequeño --------------------------------------------------------------------------
        Item {
            id: small
            visible: !win.big; anchors.fill: parent
            MouseArea { anchors.fill: parent; onPressed: { win.startSystemMove(); Quick.followWindowMove() } }      // se mueve desde cualquier sitio vacío
            readonly property real fx: 134
            readonly property real fw: width - fx - 34
            Label { x: 10; y: 22; text: qsTr("Guardar como:") }
            Item { id: smallName; x: small.fx; y: 22; width: small.fw; height: 26 }
            Label { x: 10; y: 58; text: qsTr("Etiquetas:") }
            Row {
                x: small.fx; y: 60; height: 22; spacing: 8
                Repeater {
                    model: [ { k: "rojo", c: Theme.red, n: qsTr("Rojo") }, { k: "naranja", c: Theme.orange, n: qsTr("Naranja") }, { k: "amarillo", c: Theme.yellow, n: qsTr("Amarillo") }, { k: "verde", c: Theme.green, n: qsTr("Verde") },
                             { k: "azul", c: Theme.blue, n: qsTr("Azul") }, { k: "morado", c: Theme.purple, n: qsTr("Morado") }, { k: "gris", c: Theme.gray, n: qsTr("Gris") } ]
                    Item {
                        id: dot
                        required property var modelData
                        readonly property bool on: win.tags.indexOf(modelData.k) >= 0
                        function flip() { win.tags = on ? win.tags.filter(t => t !== modelData.k) : win.tags.concat([modelData.k]) }
                        width: 22; height: 22
                        Rectangle { anchors.centerIn: parent; width: 18; height: 18; radius: 9; color: dot.modelData.c; opacity: dotM.pressed ? 0.7 : dotM.containsMouse || dot.on ? 1 : 0.85; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        Rectangle { anchors.centerIn: parent; width: 22; height: 22; radius: 11; color: "transparent"; border.width: 1.5; border.color: Theme.textPrimary; opacity: dot.on ? 0.85 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        MouseArea { id: dotM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; onClicked: dot.flip() }
                        KeyFocus { name: dot.modelData.n; onPress: dot.flip() }
                    }
                }
            }
            Label { x: 10; y: 94; text: qsTr("Ubicación:") }
            Drop { id: placeBtn; x: small.fx; y: 94; width: small.fw - 34; icon: "folder"; text: placePop.mark >= 0 && !placePop.list[placePop.mark].other ? placePop.list[placePop.mark].text : win.folderName; onHit: { win.filterMenu = false; win.placeMenu = !win.placeMenu } }
            ExpandBtn { x: small.fx + small.fw - 26; y: 94 }
            Label { visible: win.filters.length > 0; x: 10; y: 132; text: qsTr("Formato:") }
            Drop { id: smallFmt; visible: win.filters.length > 0; x: small.fx; y: 132; width: small.fw; several: win.filters.length > 1
                   text: win.filters.length ? win.filters[win.filterIdx].name : ""; onHit: { win.placeMenu = false; win.filterMenu = !win.filterMenu } }
            Column { y: win.filters.length ? 168 : 130; width: parent.width; Repeater { model: win.choices; Extra { required property var modelData; c: modelData; at: small.fx } } }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 34; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; spacing: 10
                Btn { text: qsTr("Cancelar"); onClicked: win.cancel() }
                Btn { primary: true; text: win.acceptText; enabled: win.canAccept; onClicked: win.accept() }
            }
        }
        // El nombre: un solo campo, que va de un sitio al otro sin perder lo escrito
        Rectangle {
            parent: win.big ? bigName : smallName
            visible: win.save
            anchors.fill: parent; radius: 6; color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), "white")
            border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.11), Qt.rgba(0, 0, 0, 0.12))
            FieldInset { radius: parent.radius; focused: nameField.activeFocus }
            TextInput {
                id: nameField
                cursorDelegate: TextCursor {}
                x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; clip: true
                color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: color
                Keys.onReturnPressed: win.accept()
                Keys.onEnterPressed: win.accept()
                Keys.onEscapePressed: win.back()
            }
        }

        // Cerrar los menús al pulsar fuera
        MouseArea { anchors.fill: parent; anchors.topMargin: -win.titlebarHeight; z: 40; visible: win.filterMenu || win.pathMenu || win.placeMenu || !!win.asking; onClicked: { win.filterMenu = win.pathMenu = win.placeMenu = false; win.asking = null } }
        // Dónde se guarda: la carpeta actual y las de siempre; «Otra ubicación…» abre el panel entero
        PopList {
            id: placePop
            up: win.placeMenu
            x: placeBtn.x; y: Math.max(8, Math.min(body.height - height - 8, placeBtn.y + 13 - height / 2)); width: Math.max(natural + 66, placeBtn.width)
            list: {
                const l = [ { k: "desktop", text: qsTr("Escritorio"), icon: Icons.desktop }, { k: "documents", text: qsTr("Documentos"), icon: Icons.document }, { k: "downloads", text: qsTr("Descargas"), icon: Icons.download },
                            { k: "pictures", text: qsTr("Imágenes"), icon: Icons.image }, { k: "home", text: qsTr("Inicio"), icon: Icons.home } ].map(p => ({ text: p.text, icon: p.icon, path: Files.placePath(p.k) }))
                for (const v of Volumes.list) if (v.path !== "" && l.length < 7) l.push({ text: v.name, icon: volumeIcon(v.kind), path: v.path })
                if (!l.some(p => p.path === Files.path)) l.unshift({ text: win.folderName, icon: "folder", path: Files.path })
                return l.concat([ { sep: true }, { text: qsTr("Otra ubicación…"), other: true } ])
            }
            mark: placePop.list.findIndex(p => p.path === Files.path)
            onPicked: (i) => { const p = items[i]; win.placeMenu = false; if (p.other) win.expand(true); else Files.open(p.path) }
        }
        PopList {
            up: win.filterMenu
            x: win.big ? main.x + fmtBtn.x + 14 + (fmtBtn.width - width) / 2 : smallFmt.x
            y: win.big ? parent.height - foot.height + 6 - height : Math.max(8, Math.min(body.height - height - 8, smallFmt.y + 13 - height / 2))
            width: win.big ? Math.max(180, natural + 66) : Math.max(natural + 66, smallFmt.width)
            room: body.height - (win.big ? foot.height + 2 : 16)      // entero sale hacia arriba desde el pie: sin meterse bajo la barra
            transformOrigin: win.big ? Item.Bottom : Item.Center
            list: win.filters.map(f => ({ text: f.name }))
            mark: win.filterIdx
            onPicked: (i) => { win.filterIdx = i; win.filterMenu = false; win.sel = [] }
        }
        PopList {
            id: exPop
            property var of: ({ c: { id: "", options: [] }, x: 0, y: 0, w: 0 })      // se queda con la última mientras se cierra
            Connections { target: win; function onAskingChanged() { if (win.asking) exPop.of = win.asking } }
            up: !!win.asking
            x: Math.max(8, Math.min(body.width - width - 8, of.x)); y: Math.max(8, Math.min(body.height - height - 8, of.y + 13 - height / 2)); width: Math.max(natural + 66, of.w)
            list: of.c.options.map(o => ({ text: o.label }))
            mark: of.c.options.findIndex(o => o.id === win.picks[of.c.id])
            onPicked: (i) => { win.pick(of.c.id, of.c.options[i].id); win.asking = null }
        }
        PopList {
            up: win.pathMenu
            x: main.x + 91; y: 2
            transformOrigin: Item.Top
            // De la carpeta actual hacia la raíz, como el menú de ruta del panel de macOS
            list: Files.crumbs.slice().reverse().map(c => ({ text: c.name || (c.home ? qsTr("Inicio") : "/"), icon: c.home ? Icons.home : "folder", path: c.path }))
            mark: 0
            onPicked: (i) => { const c = Files.crumbs.slice().reverse()[i]; win.pathMenu = false; win.go(() => Files.open(c.path), -1, c.path) }
        }

        // ---- Hoja «¿Reemplazar?» (baja desde la barra de título) ----------------------------------
        FileSheet {
            anchors.fill: parent; z: 60; topInset: win.titlebarHeight; sheetW: 400
            open: win.askReplace
            title: qsTr("«%1» ya existe. ¿Quieres reemplazarlo?").arg(win.pendingSave.split("/").pop())
            okText: qsTr("Reemplazar")
            onRejected: { win.askReplace = false; nameField.forceActiveFocus() }
            onAccepted: win.finishWith([win.pendingSave])
            Text { width: parent.width; wrapMode: Text.Wrap
                   text: qsTr("Ya existe un archivo con el mismo nombre en «%1». Si lo reemplazas, se sobrescribirá su contenido.").arg(win.folderName)
                   color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        }
    }
}
