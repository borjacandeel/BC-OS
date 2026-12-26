import QtQuick
import BCShell

// Panel Abrir / Guardar de BC OS (como NSOpenPanel y NSSavePanel de macOS 27). Lo abre el portal de archivos
// («bc-shell --portal») para cualquier app: GTK, Qt, Firefox, Flatpak… La petición llega en --open como JSON
// { mode: open|save, title, accept, multiple, directory, name, folder, filters: [{ name, globs }], current }.
// Al aceptar escribe una URI file:// por línea (y «filter:<nombre>») en la salida estándar.
AppWindow {
    id: win
    dialog: true
    width: 860
    height: 540
    sidebarWidth: sideW
    titlebarHeight: 52
    readonly property var req: { try { return JSON.parse(AppConfig.openArg || "{}") } catch (e) { return ({}) } }
    readonly property bool save: req.mode === "save"
    readonly property bool multiple: !!req.multiple && !save
    readonly property bool dirMode: !!req.directory && !save
    readonly property var filters: req.filters && req.filters.length ? req.filters : []
    property int filterIdx: Math.min(req.current || 0, Math.max(0, filters.length - 1))
    title: req.title || (save ? qsTr("Guardar") : qsTr("Abrir"))
    readonly property string acceptText: req.accept || (save ? qsTr("Guardar") : dirMode ? qsTr("Elegir") : qsTr("Abrir"))
    readonly property real sideW: 190
    property string view: "icons"
    property var sel: []                 // rutas elegidas
    property bool askReplace: false
    property bool filterMenu: false
    property bool pathMenu: false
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
        AppConfig.finish(out, true)
    }
    function cancel() { AppConfig.finish([], false) }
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
    function newFolder() {
        let n = qsTr("carpeta sin título"), i = 2
        while (Files.exists(join(Files.path, n))) n = qsTr("carpeta sin título %1").arg(i++)
        if (Files.newFolder(n)) { const p = join(Files.path, n); go(() => Files.open(p), 1, p) }
    }

    Connections { target: Files; function onPathChanged() { win.sel = []; win.pathMenu = false; win.dest = Files.path } }
    Component.onCompleted: {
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
    // Menú desplegable de vidrio (Formato, ruta)
    component PopList: Rectangle {
        id: pop
        property bool up: false
        property var list: []
        property int mark: -1
        // Al cerrarse conserva lo que enseñaba, aunque la carpeta o el formato ya hayan cambiado
        property var items: []
        property int current: -1
        Binding on items { when: pop.up; value: pop.list; restoreMode: Binding.RestoreNone }
        Binding on current { when: pop.up; value: pop.mark; restoreMode: Binding.RestoreNone }
        visible: opacity > 0; opacity: up ? 1 : 0
        Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
        signal picked(int i)
        FontMetrics { id: popFm; font.family: Theme.fontFamily; font.pixelSize: 13 }
        readonly property real natural: { let w = 0; for (const it of items) w = Math.max(w, popFm.advanceWidth(it.text)); return w }
        width: Math.max(180, natural + 66); height: Math.ceil(popCol.height) + 10; radius: 10
        color: Theme.tone(Qt.rgba(0.17, 0.17, 0.19, 1), Qt.rgba(0.98, 0.98, 0.99, 1))
        border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.11), Qt.rgba(0, 0, 0, 0.1))
        z: 50
        // La misma sombra en dos capas que los demás menús de las apps (una sola, más oscura, parecía un borde doble abajo)
        Rectangle { z: -2; x: -5; y: 2; width: parent.width + 10; height: parent.height + 8; radius: parent.radius + 4; color: Qt.rgba(0, 0, 0, Theme.mix(0.16, 0.05)) }
        Rectangle { z: -1; x: -1; y: 1; width: parent.width + 2; height: parent.height + 3; radius: parent.radius + 1; color: Qt.rgba(0, 0, 0, Theme.mix(0.28, 0.09)) }
        scale: up ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        Column {
            id: popCol
            x: 5; y: 5; width: pop.width - 10
            Repeater {
                model: pop.items
                Rectangle {
                    required property int index
                    required property var modelData
                    width: popCol.width; height: 24; radius: 6
                    color: pm.containsMouse ? Theme.accent : Theme.off(Theme.accent); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                    Text { x: 8; width: 14; anchors.verticalCenter: parent.verticalCenter; text: index === pop.current ? "✓" : ""; font.pixelSize: 12
                           color: pm.containsMouse ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    Icon { visible: !!modelData.icon; x: 24; anchors.verticalCenter: parent.verticalCenter; name: modelData.icon || ""; size: 15
                           color: pm.containsMouse ? "white" : Theme.accent; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    Text { x: modelData.icon ? 46 : 26; anchors.verticalCenter: parent.verticalCenter; text: modelData.text; font.family: Theme.fontFamily; font.pixelSize: 13
                           color: pm.containsMouse ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    MouseArea { id: pm; anchors.fill: parent; enabled: pop.up; hoverEnabled: true; onClicked: pop.picked(index) }
                }
            }
        }
    }

    // ---- Barra de herramientas ---------------------------------------------------------------
    titlebarContent: [
        Row {
            x: win.sideW + 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            Rectangle {
                width: 73; height: Theme.toolH; radius: height / 2; color: Theme.toolFill
                border.width: 1; border.color: Theme.toolRim
                Line { vertical: true; x: 36; y: 9; height: 18 }
                Repeater {
                    model: [ { name: Icons.chevronLeft, on: Files.canBack, act: 0 }, { name: Icons.chevronRight, on: Files.canForward, act: 1 } ]
                    Item {
                        x: index * 36; width: 37; height: 36
                        required property var modelData; required property int index
                        Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 15; color: nm2.pressed ? Theme.fillPressed : nm2.containsMouse && modelData.on ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                        Icon { anchors.centerIn: parent; name: modelData.name; size: 16; color: Theme.textPrimary; opacity: modelData.on ? 1 : 0.38; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        MouseArea { id: nm2; anchors.fill: parent; enabled: modelData.on; hoverEnabled: true; onClicked: { const a = modelData.act; win.go(() => a === 0 ? Files.back() : Files.forward(), a === 0 ? -1 : 1) } }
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
                       text: Files.crumbs.length ? (Files.crumbs[Files.crumbs.length - 1].name || qsTr("Inicio")) : "/"
                       color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold }
                Text { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "⌄"; color: Theme.textSecondary; font.pixelSize: 12 }
                MouseArea { id: pathMa; anchors.fill: parent; hoverEnabled: true; onClicked: { win.filterMenu = false; win.pathMenu = !win.pathMenu } }
            }
        },
        Row {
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
        Keys.onEscapePressed: win.askReplace ? (win.askReplace = false) : win.cancel()
        Keys.onPressed: (e) => {
            if ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_Up) { Files.up(); e.accepted = true }
            else if ((e.modifiers & Qt.ControlModifier) && e.modifiers & Qt.ShiftModifier && e.key === Qt.Key_N) { win.newFolder(); e.accepted = true }
            else if ((e.modifiers & Qt.ControlModifier) && (e.key === Qt.Key_Period || e.key === Qt.Key_Colon)) { Files.showHidden = !Files.showHidden; e.accepted = true }
        }

        // ---- Barra lateral ---------------------------------------------------------------------
        Rectangle {
            id: side
            y: -win.titlebarHeight; width: win.sideW; height: parent.height + win.titlebarHeight
            color: Theme.gg ? "transparent" : Theme.sidebarFill
            SidebarGlass { anchors.fill: parent; active: win.awake; z: -1 }
            Flickable {
                id: sideFlick
                OverlayScroll { flick: sideFlick }
                y: win.titlebarHeight + 4; width: parent.width; height: parent.height - y - Theme.radiusWindow * 0.6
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
            }
            }
        }

        // ---- Contenido -------------------------------------------------------------------------
        Item {
            id: main
            x: win.sideW; width: parent.width - win.sideW; height: parent.height
            // Guardar como (panel de guardar)
            Item {
                id: saveRow
                visible: win.save
                width: parent.width; height: visible ? 46 : 0
                Row {
                    anchors.centerIn: parent; spacing: 10
                    Text { anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(implicitWidth); text: qsTr("Guardar como:"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    Rectangle {
                        width: Math.min(320, main.width - 160); height: 26; radius: 6; color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), "white")
                        border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.11), Qt.rgba(0, 0, 0, 0.12))
                        FieldInset { radius: parent.radius; focused: nameField.activeFocus }
                        TextInput {
                            id: nameField
                            cursorDelegate: TextCursor {}
                            x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; clip: true
                            color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; selectedTextColor: color
                            Keys.onReturnPressed: win.accept()
                            Keys.onEnterPressed: win.accept()
                            Keys.onEscapePressed: win.cancel()
                        }
                    }
                }
                Line { y: parent.height - 1; width: parent.width }
            }

            Item {
                id: area
                y: saveRow.height; width: parent.width; height: parent.height - y - foot.height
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

            // ---- Pie: formato, nueva carpeta, Cancelar y Abrir/Guardar ------------------------------
            Item {
                id: foot
                anchors.bottom: parent.bottom; width: parent.width; height: 52
                Line { width: parent.width }
                Row {
                    x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Btn { visible: win.save || win.dirMode; text: qsTr("Nueva carpeta"); onClicked: win.newFolder() }
                    Text { visible: win.filters.length > 0; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Formato:"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    Rectangle {
                        id: fmtBtn
                        visible: win.filters.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(240, fmtT.implicitWidth + 40); height: 26; radius: 7
                        color: Theme.tone(Qt.rgba(1, 1, 1, 0.12), "white"); border.width: Theme.lightUi ? 1 : 0; border.color: Qt.rgba(0, 0, 0, 0.1)
                        Text { id: fmtT; x: 10; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 190); elide: Text.ElideRight
                               text: win.filters.length ? win.filters[win.filterIdx].name : ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                        Rectangle { anchors.right: parent.right; anchors.rightMargin: 3; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; radius: 5; color: Theme.accent
                            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 0; text: "⌃"; color: "white"; font.pixelSize: 10; font.bold: true }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 6; text: "⌄"; color: "white"; font.pixelSize: 10; font.bold: true } }
                        MouseArea { anchors.fill: parent; enabled: win.filters.length > 1; onClicked: { win.pathMenu = false; win.filterMenu = !win.filterMenu } }
                    }
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Btn { text: qsTr("Cancelar"); onClicked: win.cancel() }
                    Btn { primary: true; text: win.acceptText; enabled: win.canAccept; onClicked: win.accept() }
                }
            }
        }

        // Cerrar los menús al pulsar fuera
        MouseArea { anchors.fill: parent; z: 40; visible: win.filterMenu || win.pathMenu; onClicked: { win.filterMenu = false; win.pathMenu = false } }
        PopList {
            up: win.filterMenu
            x: main.x + fmtBtn.x + 14 + (fmtBtn.width - width) / 2
            y: parent.height - foot.height + 6 - height
            transformOrigin: Item.Bottom
            list: win.filters.map(f => ({ text: f.name }))
            mark: win.filterIdx
            onPicked: (i) => { win.filterIdx = i; win.filterMenu = false; win.sel = [] }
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
                   text: qsTr("Ya existe un archivo con el mismo nombre en «%1». Si lo reemplazas, se sobrescribirá su contenido.").arg(Files.crumbs.length ? (Files.crumbs[Files.crumbs.length - 1].name || qsTr("Inicio")) : "/")
                   color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        }
    }
}
