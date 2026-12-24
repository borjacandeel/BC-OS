import QtQuick
import BCShell

// Panel Abrir / Guardar de BC OS (como NSOpenPanel y NSSavePanel de macOS 27). Lo abre el portal de archivos
// («bc-shell --portal») para cualquier app: GTK, Qt, Firefox, Flatpak… La petición llega en --open como JSON
// { mode: open|save, title, accept, multiple, directory, name, folder, filters: [{ name, globs }], current }.
// Al aceptar escribe una URI file:// por línea (y «filter:<nombre>») en la salida estándar.
AppWindow {
    id: win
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
        if (kind === "carpeta") { Files.open(path); return }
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
        if (selIsFolder) { Files.open(sel[0]); return }
        finishWith(sel.filter(p => !Files.infoForPath(p).kind || Files.infoForPath(p).kind !== "carpeta"))
    }
    property string pendingSave: ""
    function newFolder() {
        let n = qsTr("carpeta sin título"), i = 2
        while (Files.exists(join(Files.path, n))) n = qsTr("carpeta sin título %1").arg(i++)
        if (Files.newFolder(n)) Files.open(join(Files.path, n))
    }

    Connections { target: Files; function onPathChanged() { win.sel = []; win.pathMenu = false } }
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

    component Head: Text { x: 18; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold; height: 26; verticalAlignment: Text.AlignBottom; bottomPadding: 4 }
    component Place: Rectangle {
        id: pl
        property string icon
        property string label
        property string target
        x: 10; width: win.sideW - 20; height: 32; radius: 8
        readonly property bool on: Files.path === target
        color: on ? Theme.tileFill : (ph.containsMouse ? Qt.rgba(0.5, 0.5, 0.5, 0.08) : "transparent")
        Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: pl.icon; size: 16; color: win.active ? Theme.accentText : Theme.textSecondary; filled: pl.on }
        Text { x: 34; anchors.verticalCenter: parent.verticalCenter; text: pl.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        MouseArea { id: ph; anchors.fill: parent; hoverEnabled: true; onClicked: Files.open(pl.target) }
    }
    // Botón de macOS: cápsula gris o azul (el predeterminado, que se activa con Intro)
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        width: Math.max(84, bt.implicitWidth + 28); height: 28; radius: 14
        color: primary && enabled ? (bm.pressed ? Theme.accentSelected : Theme.accent)
             : bm.pressed ? Theme.fillHover : (Theme.lightUi ? "white" : Qt.rgba(1, 1, 1, 0.12))
        border.width: !primary && Theme.lightUi ? 0.5 : 0; border.color: Qt.rgba(0, 0, 0, 0.15)
        opacity: enabled ? 1 : 0.45
        Text { id: bt; anchors.centerIn: parent; text: b.text; color: b.primary && b.enabled ? "white" : Theme.textPrimary
               font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: b.primary ? Font.DemiBold : Font.Normal }
        MouseArea { id: bm; anchors.fill: parent; enabled: b.enabled; onClicked: b.clicked() }
        KeyFocus { name: b.text; onPress: b.clicked() }
    }
    // Menú desplegable de vidrio (Formato, ruta)
    component PopList: Rectangle {
        id: pop
        property var items: []
        property int current: -1
        signal picked(int i)
        FontMetrics { id: popFm; font.family: Theme.fontFamily; font.pixelSize: 13 }
        readonly property real natural: { let w = 0; for (const it of items) w = Math.max(w, popFm.advanceWidth(it.text)); return w }
        width: Math.max(180, natural + 66); height: popCol.height + 10; radius: 10
        color: Theme.dark ? Qt.rgba(0.17, 0.17, 0.19, 0.97) : Qt.rgba(0.98, 0.98, 0.99, 0.97)
        border.width: 0.5; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
        z: 50
        Rectangle { z: -1; anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 3; radius: parent.radius + 1; color: Qt.rgba(0, 0, 0, 0.18) }
        scale: visible ? 1 : 0.96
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
                    color: pm.containsMouse ? Theme.accent : "transparent"
                    Text { x: 8; width: 14; anchors.verticalCenter: parent.verticalCenter; text: index === pop.current ? "✓" : ""; font.pixelSize: 12
                           color: pm.containsMouse ? "white" : Theme.textPrimary }
                    Icon { visible: !!modelData.icon; x: 24; anchors.verticalCenter: parent.verticalCenter; name: modelData.icon || ""; size: 15
                           color: pm.containsMouse ? "white" : Theme.accent }
                    Text { x: modelData.icon ? 46 : 26; anchors.verticalCenter: parent.verticalCenter; text: modelData.text; font.family: Theme.fontFamily; font.pixelSize: 13
                           color: pm.containsMouse ? "white" : Theme.textPrimary }
                    MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: pop.picked(index) }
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
                Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: Theme.hairline }
                Repeater {
                    model: [ { name: Icons.chevronLeft, on: Files.canBack, act: 0 }, { name: Icons.chevronRight, on: Files.canForward, act: 1 } ]
                    Item {
                        x: index * 36; width: 36; height: 34
                        required property var modelData; required property int index
                        Icon { anchors.centerIn: parent; name: modelData.name; size: 16; color: Theme.textPrimary; opacity: modelData.on ? 1 : 0.3 }
                        MouseArea { anchors.fill: parent; enabled: modelData.on; onClicked: modelData.act === 0 ? Files.back() : Files.forward() }
                    }
                }
            }
            // Carpeta actual como menú desplegable con las carpetas que la contienen (como el panel de macOS)
            Rectangle {
                id: pathBtn
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(254, ptT.implicitWidth + 54); height: 28; radius: 8
                color: pathMa.containsMouse || win.pathMenu ? Theme.tileFill : "transparent"
                Icon { id: ptI; x: 8; anchors.verticalCenter: parent.verticalCenter; name: "folder"; size: 16; color: Theme.accent }
                Text { id: ptT; x: 30; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 190); elide: Text.ElideMiddle
                       text: Files.crumbs.length ? (Files.crumbs[Files.crumbs.length - 1].name || qsTr("Inicio")) : "/"
                       color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold }
                Text { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "⌄"; color: Theme.textSecondary; font.pixelSize: 12 }
                MouseArea { id: pathMa; anchors.fill: parent; hoverEnabled: true; onClicked: { win.filterMenu = false; win.pathMenu = !win.pathMenu } }
            }
        },
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            Rectangle {
                width: 2 * 38 + 8; height: Theme.toolH; radius: height / 2; color: Theme.toolFill
                border.width: 1; border.color: Theme.toolRim
                Row {
                    x: 4; anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: [ { v: "icons", i: "view-grid-symbolic" }, { v: "list", i: "view-list-symbolic" } ]
                        Rectangle {
                            required property var modelData
                            width: 38; height: 26; radius: 13; color: win.view === modelData.v ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.08)) : "transparent"
                            Icon { anchors.centerIn: parent; name: modelData.i; size: 16; color: Theme.textPrimary }
                            MouseArea { anchors.fill: parent; onClicked: win.view = modelData.v }
                        }
                    }
                }
            }
            Rectangle {
                width: Math.max(30, Math.min(200, win.width - 2 * win.sh - win.sideW - 470)); height: Theme.toolH; radius: height / 2; color: Theme.toolFill
                anchors.verticalCenter: parent.verticalCenter
                Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                FieldInset { radius: parent.radius; focused: search.activeFocus }
                TextInput {
                    id: search
                    cursorDelegate: TextCursor {}
                    x: 32; width: Math.max(0, parent.width - 44); anchors.verticalCenter: parent.verticalCenter
                    onTextEdited: Files.filter = text
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection; clip: true
                    Keys.onEscapePressed: { text = ""; Files.filter = ""; body.forceActiveFocus() }
                    Text { x: 2; visible: !search.text && !search.activeFocus; text: qsTr("Buscar"); color: Theme.textSecondary; font: search.font }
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
            SidebarGlass { anchors.fill: parent; active: win.active; z: -1 }
            Column {
                y: win.titlebarHeight + 4; width: parent.width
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
                    Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Guardar como:"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    Rectangle {
                        width: Math.min(320, main.width - 160); height: 26; radius: 6; color: Theme.lightUi ? "white" : Qt.rgba(1, 1, 1, 0.08)
                        border.width: 0.5; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.18)
                        FieldInset { radius: parent.radius; focused: nameField.activeFocus }
                        TextInput {
                            id: nameField
                            cursorDelegate: TextCursor {}
                            x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; clip: true
                            color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectionColor: Theme.textSelection
                            Keys.onReturnPressed: win.accept()
                            Keys.onEnterPressed: win.accept()
                            Keys.onEscapePressed: win.cancel()
                        }
                    }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.hairline }
            }

            Item {
                id: area
                y: saveRow.height; width: parent.width; height: parent.height - y - foot.height
                clip: true
                EmptyState { visible: Files.count === 0; anchors.centerIn: parent; k: 0.8; icon: Files.filter ? Icons.search : "folder-symbolic"; title: Files.filter ? qsTr("Sin resultados") : qsTr("Carpeta vacía") }
                MouseArea { anchors.fill: parent; z: -1; onClicked: { win.sel = []; body.forceActiveFocus() } }
                GridView {
                    id: grid
                    OverlayScroll { flick: grid }
                    EdgeFade { flick: grid; visible: grid.visible }
                    visible: win.view === "icons"
                    anchors.fill: parent; anchors.margins: 10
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
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 70; height: 62; radius: 8; color: cell.on ? Theme.tileFill : "transparent" }
                        FileGlyph { visible: cell.kind !== "imagen" || thumb.status !== Image.Ready; kind: cell.kind; path: cell.filePath; anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 66; height: 54 }
                        Rectangle { visible: thumb.status === Image.Ready; anchors.centerIn: thumb; width: thumb.paintedWidth + 4; height: thumb.paintedHeight + 4; color: "white"; radius: 2
                                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.15) }
                        Image { id: thumb; visible: status === Image.Ready; anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 62; height: 52
                                fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize: Qt.size(62, 52)
                                source: cell.kind === "imagen" ? Quick.mini(cell.filePath, "encaja") : "" }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 68
                            width: Math.min(parent.width - 8, nm.implicitWidth + 8); height: nm.height + 2; radius: 4
                            color: cell.on ? Theme.accent : "transparent"
                            Text { id: nm; x: 4; width: Math.min(implicitWidth, grid.cellWidth - 16); text: cell.name; elide: Text.ElideMiddle
                                   color: cell.on ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: (m) => { win.select(cell.filePath, cell.kind, cell.name, m.modifiers); body.forceActiveFocus() }
                            onDoubleClicked: win.activate(cell.filePath, cell.kind, cell.name)
                        }
                    }
                }
                Item {
                    visible: win.view === "list"
                    anchors.fill: parent
                    Row {
                        id: hdr; x: 10; width: parent.width - 20; height: 26
                        Repeater {
                            model: [ { t: qsTr("Nombre"), w: 0.5 }, { t: qsTr("Fecha de modificación"), w: 0.3 }, { t: qsTr("Tamaño"), w: 0.2 } ]
                            Text { required property var modelData; width: hdr.width * modelData.w; height: 26; verticalAlignment: Text.AlignVCenter; leftPadding: 8
                                   text: modelData.t; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                        }
                    }
                    Rectangle { y: 26; width: parent.width; height: 1; color: Theme.hairline }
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
                            color: on ? Theme.accent : index % 2 ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(0, 0, 0, 0.025)) : "transparent"
                            readonly property color ink: on ? "white" : Theme.textPrimary
                            Row {
                                anchors.fill: parent; opacity: row.ok ? 1 : 0.4
                                Item {
                                    width: hdr.width * 0.5; height: parent.height
                                    FileGlyph { x: 8; anchors.verticalCenter: parent.verticalCenter; kind: row.kind; path: row.filePath; width: 20; height: 17 }
                                    Text { x: 34; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; text: row.name; elide: Text.ElideMiddle
                                           color: row.ink; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                }
                                Text { width: hdr.width * 0.3; leftPadding: 8; anchors.verticalCenter: parent.verticalCenter; text: row.modifiedText; elide: Text.ElideRight
                                       color: row.on ? "white" : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                Text { width: hdr.width * 0.2; leftPadding: 8; anchors.verticalCenter: parent.verticalCenter; text: row.kind === "carpeta" ? "—" : row.sizeText
                                       color: row.on ? "white" : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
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

            // ---- Pie: formato, nueva carpeta, Cancelar y Abrir/Guardar ------------------------------
            Item {
                id: foot
                anchors.bottom: parent.bottom; width: parent.width; height: 52
                Rectangle { width: parent.width; height: 1; color: Theme.hairline }
                Row {
                    x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Btn { visible: win.save || win.dirMode; text: qsTr("Nueva carpeta"); onClicked: win.newFolder() }
                    Text { visible: win.filters.length > 0; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Formato:"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    Rectangle {
                        id: fmtBtn
                        visible: win.filters.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(240, fmtT.implicitWidth + 40); height: 24; radius: 6
                        color: Theme.lightUi ? "white" : Qt.rgba(1, 1, 1, 0.12); border.width: Theme.lightUi ? 0.5 : 0; border.color: Qt.rgba(0, 0, 0, 0.15)
                        Text { id: fmtT; x: 10; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 190); elide: Text.ElideRight
                               text: win.filters.length ? win.filters[win.filterIdx].name : ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                        Rectangle { anchors.right: parent.right; anchors.rightMargin: 3; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; radius: 6; color: Theme.accent
                            Text { anchors.horizontalCenter: parent.horizontalCenter; y: -1; text: "⌃"; color: "white"; font.pixelSize: 10; font.bold: true }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 5; text: "⌄"; color: "white"; font.pixelSize: 10; font.bold: true } }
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
            visible: win.filterMenu
            x: main.x + fmtBtn.x + 14 + (fmtBtn.width - width) / 2
            y: parent.height - foot.height + 6 - height
            transformOrigin: Item.Bottom
            items: win.filters.map(f => ({ text: f.name }))
            current: win.filterIdx
            onPicked: (i) => { win.filterIdx = i; win.filterMenu = false; win.sel = [] }
        }
        PopList {
            visible: win.pathMenu
            x: main.x + 92; y: -6
            transformOrigin: Item.Top
            // De la carpeta actual hacia la raíz, como el menú de ruta del panel de macOS
            items: Files.crumbs.slice().reverse().map(c => ({ text: c.name || (c.home ? qsTr("Inicio") : "/"), icon: c.home ? Icons.home : "folder", path: c.path }))
            current: 0
            onPicked: (i) => { const c = Files.crumbs.slice().reverse()[i]; win.pathMenu = false; Files.open(c.path) }
        }

        // ---- Hoja «¿Reemplazar?» (baja desde la barra de título) ----------------------------------
        Rectangle {
            anchors.fill: parent; anchors.topMargin: -win.titlebarHeight; z: 60
            visible: sheet.y > -sheet.height
            color: Qt.rgba(0, 0, 0, win.askReplace ? 0.18 : 0)
            Behavior on color { ColorAnimation { duration: Theme.tBase } }
            MouseArea { anchors.fill: parent }
            Rectangle {
                id: sheet
                anchors.horizontalCenter: parent.horizontalCenter
                width: 380; height: sCol.height + 36; radius: 14
                y: win.askReplace ? win.titlebarHeight - 6 : -height - 10
                Behavior on y { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                color: Theme.dark ? Qt.rgba(0.17, 0.17, 0.19, 0.98) : Qt.rgba(0.97, 0.97, 0.98, 0.98)
                border.width: 0.5; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
                Column {
                    id: sCol
                    x: 20; y: 18; width: parent.width - 40; spacing: 10
                    FileGlyph { anchors.horizontalCenter: parent.horizontalCenter; kind: "documento"; width: 56; height: 48 }
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                           text: qsTr("«%1» ya existe. ¿Quieres reemplazarlo?").arg(win.pendingSave.split("/").pop())
                           color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                           text: qsTr("Ya existe un archivo con el mismo nombre en «%1». Si lo reemplazas, se sobrescribirá su contenido.").arg(Files.crumbs.length ? (Files.crumbs[Files.crumbs.length - 1].name || qsTr("Inicio")) : "/")
                           color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Item { width: 1; height: 2 }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
                        Btn { width: 150; text: qsTr("Cancelar"); onClicked: { win.askReplace = false; nameField.forceActiveFocus() } }
                        Btn { width: 150; primary: true; text: qsTr("Reemplazar"); onClicked: win.finishWith([win.pendingSave]) }
                    }
                }
            }
        }
    }
}
