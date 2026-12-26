import QtQuick
import QtQuick.Window
import BCShell

// Fotos (como la app de macOS 27): toda la biblioteca por fecha —años, meses o todas—, favoritas, recuerdos, álbumes y
// tarjetas o cámaras conectadas. Doble clic (o Espacio) abre la foto creciendo desde su sitio; ahí se edita sin perder
// el original. Los archivos no se mueven de Imágenes y Vídeos.
AppWindow {
    id: win
    width: 1180; height: 760
    sidebarWidth: 208
    minimumWidth: 820 + 2 * sh; minimumHeight: 460 + 2 * sh
    title: qsTr("Fotos")
    edgeFade: false
    darkTop: Theme.dark || viewer.editing

    // ———— Estado ————
    property string mode: "todas"               // todas | meses | anios (solo en Biblioteca)
    property bool recuerdos: false
    property bool fit: false                    // miniaturas cuadradas o con su proporción
    property real target: 150                   // lado de celda que se busca; el real reparte el ancho entero
    property var sel: ({})
    property int nSel: 0
    property int anchorRow: -1
    property int cur: -1
    property string toast: ""
    property bool toastUndo: false
    readonly property bool device: Photos.section.startsWith("disp:")
    readonly property bool library: Photos.section === "todas" && !recuerdos
    readonly property string live: library && Photos.query === "" ? mode : "todas"
    readonly property string albumId: Photos.section.startsWith("album:") ? Photos.section.slice(6) : ""
    readonly property var names: ({ todas: qsTr("Biblioteca"), favoritas: qsTr("Favoritas"), videos: qsTr("Vídeos"), capturas: qsTr("Capturas de pantalla") })
    readonly property string heading: recuerdos ? qsTr("Recuerdos") : albumId !== "" ? (Photos.albums.find(a => a.id === albumId) || { name: "" }).name
                                      : device ? (Photos.devices.find(d => d.id === Photos.section) || { name: "" }).name : names[Photos.section] || ""

    // El sitio elegido se marca ya; la cuadrícula se apaga, cambia y vuelve
    property string place: "todas"
    property string drawn: "todas"               // lo que se ve: todas | meses | anios
    property var after: null
    onLiveChanged: if (drawn !== live) viewSw.run(0)
    function go(section, now) {
        const to = () => { recuerdos = section === "recuerdos"; clear(); if (recuerdos) memories.open(Files.placePath("pictures")); else { memories.up = false; memories.now = null; Photos.section = section } }
        fx.forceActiveFocus()
        if (now || section === "recuerdos" || recuerdos || section === Photos.section) { to(); place = section; return }
        place = section; after = to; viewSw.run(0)
    }
    function settle() { const f = after; after = null; drawn = live; if (f) f(); drawn = live }
    Swap { id: viewSw; target: views; onSwap: win.settle() }
    Connections { target: Photos; property string was: Photos.section
                  function onSectionChanged() { if (Photos.section === was) return; was = Photos.section; if (!win.recuerdos) win.place = was; if (!viewSw.running) viewSw.now(0) } }
    function clear() { sel = ({}); nSel = 0; anchorRow = -1; cur = -1 }
    function paths() { return Object.keys(sel) }
    function setSel(o) { sel = o; nSel = Object.keys(o).length }
    function pick(row, mods) {
        const p = Photos.at(row).path; if (!p) return
        if ((mods & Qt.ShiftModifier) && anchorRow >= 0) { const o = {}; for (let i = Math.min(row, anchorRow); i <= Math.max(row, anchorRow); ++i) o[Photos.at(i).path] = true; setSel(o) }
        else if (mods & (Qt.ControlModifier | Qt.MetaModifier)) { const o = Object.assign({}, sel); if (o[p]) delete o[p]; else o[p] = true; setSel(o); anchorRow = row }
        else { setSel({ [p]: true }); anchorRow = row }
        cur = row
    }
    function selectAll() { const o = {}; for (let i = 0; i < Photos.count; ++i) o[Photos.at(i).path] = true; setSel(o) }
    function favToggle() { const l = paths(); if (l.length) Photos.setFavorite(l, !l.every(p => Photos.isFavorite(p))) }
    function say(t, undo) { toast = t; toastUndo = !!undo; toastT.restart() }
    function trash(l) {
        if (!l.length) return
        const gone = Files.trash(l) > 0 ? l.filter(p => !Files.exists(p) || Files.working) : [], n = gone.length
        if (!n) return
        Sounds.play("trash"); clear(); Photos.forget(gone)
        say(n === 1 ? qsTr("Movida a la papelera") : qsTr("%1 elementos movidos a la papelera").arg(n), true)
    }
    function undo() { if (Files.undo()) { toast = ""; Photos.scan() } }
    function openAt(row) { if (row < 0 || row >= Photos.count) return; setSel({ [Photos.at(row).path]: true }); cur = row; anchorRow = row; viewer.show(row, grid.cellRect(row)) }
    function newAlbum(l) { const id = Photos.newAlbum("", l || []); go("album:" + id); renaming = id }
    function flipFit() { after = () => fit = !fit; viewSw.run(0) }
    function dropAlbum(id) { if (place === "album:" + id) { place = "todas"; after = () => { clear(); Photos.deleteAlbum(id) }; viewSw.run(0) } else { clear(); Photos.deleteAlbum(id) } }
    property string renaming: ""
    function slides(l) { const f = l.filter(p => !/\.(mp4|mov|m4v|mkv|webm|avi)$/i.test(p)); if (f.length) memories.play({ title: heading, subtitle: Photos.range(0, Photos.count - 1), paths: f.slice(0, 200), count: f.length }) }

    // ———— Menú contextual ————
    function items(l, inViewer) {
        const one = l.length === 1, all = l.length > 0 && l.every(p => Photos.isFavorite(p)), video = one && Photos.at(Photos.rowOf(l[0])).video
        if (device) return [{ label: one ? qsTr("Importar") : qsTr("Importar %1 elementos").arg(l.length), cmd: "import" }]
        return [].concat(inViewer ? [] : [{ label: qsTr("Abrir"), cmd: "open", disabled: !one }],
            [{ label: qsTr("Editar"), cmd: "edit", disabled: !one || video }, { sep: true },
             { label: all ? qsTr("Quitar de Favoritas") : qsTr("Añadir a Favoritas"), cmd: "fav" },
             { label: qsTr("Añadir al álbum"), items: [{ label: qsTr("Nuevo álbum…"), cmd: "album+" }].concat(Photos.albums.length ? [{ sep: true }] : [], Photos.albums.map(a => ({ label: a.name, cmd: "album:" + a.id }))) }],
            albumId !== "" ? [{ label: qsTr("Quitar del álbum"), cmd: "album-" }] : [],
            [{ sep: true }, { label: qsTr("Compartir"), items: [{ label: qsTr("Enviar a un equipo cercano…"), cmd: "nearby" }, { sep: true }, { label: qsTr("Copiar"), cmd: "copy" }, { label: qsTr("Copiar la ruta"), cmd: "copyPath" }] },
             { label: qsTr("Mostrar en Archivos"), cmd: "show", disabled: !one }, { label: qsTr("Imprimir…"), cmd: "print", disabled: !l.some(p => Printers.canPrint(p)) },
             { label: qsTr("Usar como fondo de pantalla"), cmd: "wall", disabled: !one || video }, { sep: true }, { label: qsTr("Eliminar"), cmd: "trash" }])
    }
    // La respuesta es de la ventana, no de la celda: si la lista se rehace con el menú abierto, la celda ya no está para oírla
    function cellMenu(src, x, y) { const l = paths(); menu.at(src, x, y, items(l, false), (k) => act(k, l)) }
    function act(c, l) {
        if (c === "open") openAt(Photos.rowOf(l[0]))
        else if (c === "edit") { if (!viewer.open) openAt(Photos.rowOf(l[0])); viewer.startEdit() }
        else if (c === "fav") Photos.setFavorite(l, !l.every(p => Photos.isFavorite(p)))
        else if (c === "album+") { if (viewer.open) viewer.close(); newAlbum(l) }
        else if (c === "album-") { Photos.removeFrom(albumId, l); clear() }
        else if (c.startsWith("album:")) { Photos.addTo(c.slice(6), l); say(qsTr("Añadido a «%1»").arg((Photos.albums.find(a => a.id === c.slice(6)) || { name: "" }).name)) }
        else if (c === "nearby") Notifications.sendNearby(l)
        else if (c === "copy") Quick.copyFiles(l)
        else if (c === "copyPath") Quick.copyText(l.join("\n"))
        else if (c === "show") Launcher.run("bc-shell", ["--app", "files", "--open", "mostrar:" + l[0]])
        else if (c === "print") printSheet.files(l)
        else if (c === "wall") { Settings.wallpaper = l[0]; say(qsTr("Fondo de pantalla cambiado")) }
        else if (c === "trash") trash(l)
        else if (c === "import") { Photos.importFiles(l) }
    }
    PopMenu { id: menu; edge: win.sh }
    PrintLater { id: printSheet; topInset: win.titlebarHeight; onClosed: fx.forceActiveFocus() }

    Component.onCompleted: {
        try { const o = JSON.parse(Quick.readData("fotos-vista") || "{}"); if (o.target) target = Math.max(80, Math.min(360, o.target)); if (o.fit) fit = true } catch (e) {}
        Photos.scan(); Photos.findDevices()
        openThis(AppConfig.openArg); fx.forceActiveFocus()
    }
    // Una foto o una sección; también con la app ya abierta
    function openThis(a) {
        if (a.startsWith("/")) { if (viewer.open) viewer.close(); if (Photos.rowOf(a) < 0 && Photos.section !== "todas") go("todas", true); Photos.scan(); opening = a }
        else if (["favoritas", "videos", "capturas", "recuerdos"].indexOf(a) >= 0) go(a); else if (["meses", "anios"].indexOf(a) >= 0) mode = a
        tryOpen()
    }
    property string opening: ""
    function tryOpen() { if (opening === "") return; const r = Photos.rowOf(opening); if (r >= 0) { opening = ""; Qt.callLater(() => { grid.positionViewAtIndex(r, GridView.Center); win.openAt(r) }) } }
    function keep() { Quick.writeData("fotos-vista", JSON.stringify({ target: Math.round(target), fit: fit })) }
    Timer { id: keepT; interval: 600; onTriggered: win.keep() }
    onTargetChanged: keepT.restart(); onFitChanged: keepT.restart()
    Timer { id: toastT; interval: 6000; onTriggered: win.toast = "" }
    Connections { target: Volumes; function onChanged() { Photos.findDevices() } }
    Connections { target: Photos
        function onListChanged() { win.tryOpen(); if (win.nSel) { const o = {}; for (const p of win.paths()) if (Photos.rowOf(p) >= 0) o[p] = true; win.setSel(o) } }
        function onImported(n, skipped) { win.say(n ? (n === 1 ? qsTr("1 elemento importado") : qsTr("%1 elementos importados").arg(n)) + (skipped ? " · " + qsTr("%1 ya estaban").arg(skipped) : "") : skipped ? qsTr("Ya estaba todo en la biblioteca") : qsTr("No se pudo importar nada")) } }
    Connections { target: AppActions; function onOpenAsked(o) { win.openThis(o) } function onActionInvoked(a) {
        const l = viewer.open ? [viewer.it.path] : win.paths()
        if (a === "import") Photos.choose(qsTr("Importar")); else if (a === "newAlbum") win.newAlbum(l); else if (a === "undo") { if (viewer.editing) viewer.editor.undo(); else win.undo() } else if (a === "selectAll") win.selectAll()
        else if (a.startsWith("mode-")) { win.go("todas"); win.mode = a.slice(5) } else if (a === "zoomIn") grid.zoom(1.25); else if (a === "zoomOut") grid.zoom(0.8); else if (a === "aspect") win.flipFit()
        else if (a === "slides") win.slides(l.length > 1 ? l : Array.from({ length: Math.min(200, Photos.count) }, (_, i) => Photos.at(i).path))
        else if (a === "rotate") { if (viewer.open) viewer.turn(); else for (const p of l) turner.rotateFile(p) }
        else if (l.length && ["edit", "fav", "nearby", "copy", "show", "print", "wall", "trash"].indexOf(a) >= 0) win.act(a, l)
    } }
    PhotoEdit { id: turner; onSaved: (a, b) => { Photos.replaced(a, b); Photos.scan() } onFailed: (m) => win.say(m) }

    // ———— Barra de herramientas ————
    titlebarContent: [
        Item {
            id: tools
            anchors.fill: parent; opacity: 1 - viewer.t; visible: opacity > 0.01
            Column {
                x: win.sidebarWidth + 18; anchors.verticalCenter: parent.verticalCenter; width: Math.max(60, (seg.visible ? seg.x : rightRow.x) - x - 12)
                TextFade { width: parent.width; height: implicitHeight; align: Text.AlignLeft; elide: Text.ElideRight; text: win.live !== "todas" || win.recuerdos || !dateT.text ? win.heading : dateT.text; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold; font.letterSpacing: Theme.track(15) }
                TextFade { width: parent.width; align: Text.AlignLeft; elide: Text.ElideRight; fold: true; text: win.recuerdos ? "" : Photos.loading && Photos.total === 0 ? qsTr("Leyendo la biblioteca…") : Photos.importing ? qsTr("Importando… quedan %1").arg(Photos.importing) : win.nSel > 1 ? qsTr("%1 seleccionadas").arg(win.nSel) : (win.library ? "" : win.heading + " · ") + Photos.summary; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                QtObject { id: dateT; property string text: "" }
            }
            Segmented {
                id: seg
                    opacity: win.library && Photos.query === "" && Photos.total > 0 ? 1 : 0; visible: opacity > 0; enabled: opacity === 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    x: Math.round(win.sidebarWidth + (parent.width - win.sidebarWidth - width) / 2) - 20; anchors.verticalCenter: parent.verticalCenter
                options: [{ k: "anios", t: qsTr("Años") }, { k: "meses", t: qsTr("Meses") }, { k: "todas", t: qsTr("Todas") }]; current: win.mode; onPicked: (k) => { win.mode = k; fx.forceActiveFocus() }
            }
            Row {
                id: rightRow
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                // Tamaño de las miniaturas
                Item {
                    opacity: win.live === "todas" && !win.recuerdos && win.width > 1000 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    width: 96; height: Theme.toolH
                    property real v: (win.target - 80) / 280; Behavior on v { enabled: !sizeM.drag; NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Theme.toolFill; Rectangle { width: 9 + parent.parent.v * (parent.width - 18); height: 4; radius: 2; color: Theme.accent } }
                    Rectangle { x: Math.round(parent.v * (parent.width - width)); anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; radius: 9; color: "white"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.18) }
                    MouseArea { id: sizeM; property bool drag: false; property real x0: 0; anchors.fill: parent; preventStealing: true; function put(x) { grid.resize(80 + 280 * Math.max(0, Math.min(1, (x - 9) / (width - 18)))) } onPressed: (m) => { x0 = m.x; put(m.x) } onPositionChanged: (m) => { if (Math.abs(m.x - x0) > 2) drag = true; put(m.x) } onReleased: drag = false; onCanceled: drag = false }
                    KeyFocus { name: qsTr("Tamaño de las miniaturas"); onPress: {} Keys.onLeftPressed: grid.zoom(0.85); Keys.onRightPressed: grid.zoom(1.18) }
                }
                ToolBtn { opacity: win.live === "todas" && !win.recuerdos ? 1 : 0; visible: opacity > 0; icon: win.fit ? "view-restore-symbolic" : "view-fullscreen-symbolic"; onClicked: win.flipFit(); Tip { text: win.fit ? qsTr("Miniaturas cuadradas") : qsTr("Miniaturas con su proporción") } }
                ToolBtn { id: addBtn; icon: "list-add-symbolic"; Tip { text: qsTr("Añadir") }
                          onClicked: menu.drop(addBtn, [{ label: qsTr("Importar…"), cmd: "i" }, { sep: true }, { label: qsTr("Nuevo álbum"), cmd: "n" }, { label: qsTr("Nuevo álbum con la selección"), cmd: "s", disabled: win.nSel === 0 }], (c) => { if (c === "i") Photos.choose(qsTr("Importar")); else win.newAlbum(c === "s" ? win.paths() : []) }, true) }
                Rectangle {
                    id: searchBox
                    property bool wide: search.activeFocus || search.text !== ""
                    property real t: win.recuerdos ? 0 : 1; Behavior on t { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                    visible: t > 0; opacity: t; width: (wide ? 190 : Theme.toolH) * t; height: Theme.toolH; radius: height / 2; clip: true
                    color: lupa.containsMouse && !wide ? Theme.fillHover : Theme.toolFill; border.width: 1; border.color: Theme.toolRim
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    Behavior on width { enabled: searchBox.t === 1; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                    Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 16; color: searchBox.wide ? Theme.textSecondary : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    FieldInset { on: searchBox.wide; radius: parent.radius; focused: search.activeFocus }
                    TextInput {
                        id: search
                        cursorDelegate: TextCursor {}
                        x: 32; width: Math.max(0, parent.width - 60); anchors.verticalCenter: parent.verticalCenter; clip: true; selectByMouse: true
                        color: Theme.textPrimary; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13
                        onTextEdited: Photos.query = text
                        Keys.onEscapePressed: { text = ""; Photos.query = ""; fx.forceActiveFocus() }
                        FieldHint { x: 2; opacity: searchBox.wide ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } text: qsTr("Fecha, nombre o carpeta"); color: Theme.textSecondary; font: search.font }
                    }
                    MouseArea { id: lupa; anchors.fill: parent; hoverEnabled: true; visible: !searchBox.wide; onClicked: search.forceActiveFocus() }
                    Item { opacity: search.text !== "" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                           x: parent.width - 27; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter
                           Icon { anchors.centerIn: parent; name: Icons.closeX; size: 11; color: Theme.textSecondary }
                           MouseArea { anchors.fill: parent; onClicked: { search.text = ""; Photos.query = ""; fx.forceActiveFocus() } } }
                }
            }
        },
        Item { id: viewerBar; anchors.fill: parent }
    ]
    cover: PhotoViewer {
        id: viewer
        anchors.fill: parent; barHost: viewerBar
        cell: (row) => { grid.positionViewAtIndex(row, GridView.Contain); win.pick(row, 0); return grid.cellRect(row) }
        onClosed: fx.forceActiveFocus()
        onTrash: (p) => win.trash([p])
        onMessage: (t) => win.say(t)
        onMenu: (src) => { if (src.containsMouse !== undefined) menu.at(src, src.mouseX, src.mouseY, win.items([it.path], true), (c) => win.act(c, [it.path])); else menu.drop(src, win.items([it.path], true), (c) => win.act(c, [it.path]), true) }
    }

    // ———— Barra lateral ————
    component Head: Item {
        id: hd
        property string text; property string add: ""
        signal hit()
        width: side.width; height: 30
        Text { x: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 5; text: hd.text; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
        Item { visible: hd.add !== ""; anchors.right: parent.right; anchors.rightMargin: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 1; width: 22; height: 22
               Icon { anchors.centerIn: parent; name: "list-add-symbolic"; size: 14; color: adM.containsMouse ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
               MouseArea { id: adM; anchors.fill: parent; hoverEnabled: true; onClicked: hd.hit() }
               KeyFocus { name: hd.add; onPress: hd.hit() } Tip { text: hd.add } }
    }
    component SRow: Rectangle {
        id: sr
        property string icon; property string label; property bool on: false; property string drop: ""        // drop: álbum o «fav», para soltar fotos encima
        property bool editing: false
        signal hit(); signal context(var m); signal renamed(string t)
        readonly property bool over: drop !== "" && win.dragOver === drop
        x: 10; width: side.width - 20; radius: 8
        // Un álbum o una cámara que llega o se va: la fila se despliega o se pliega
        property bool out: false; property bool arrive: false; property bool born: false; property bool warm: false
        property real t: !out && (born || !arrive) ? 1 : 0
        Behavior on t { enabled: sr.warm; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        Component.onCompleted: { warm = true; born = true }
        height: Math.round(32 * t); opacity: t; clip: t < 1
        color: over ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) : on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : srM.pressed ? Qt.rgba(0.5, 0.5, 0.5, 0.14) : Theme.clear
        Behavior on color { ColorAnimation { duration: Theme.cFast } }
        border.width: over ? 1.5 : 0; border.color: Theme.accent
        Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: sr.icon; size: 18; color: win.awake ? Theme.accentText : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        Text { opacity: sr.editing ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: 36; width: parent.width - 44; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: sr.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        MouseArea { id: srM; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.RightButton) sr.context(srM); else sr.hit() } onDoubleClicked: if (sr.drop !== "" && sr.drop !== "fav") win.renaming = sr.drop }
        KeyFocus { name: sr.label; onPress: sr.hit() }
        Loader {
            active: sr.editing || opacity > 0; opacity: sr.editing ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: 32; width: parent.width - 38; height: 22; anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Rectangle {
                radius: 5; color: Theme.tone("#1E1E1E", "white"); border.width: 2; border.color: Theme.accent
                TextInput { cursorDelegate: TextCursor {} anchors.fill: parent; anchors.leftMargin: 5; anchors.rightMargin: 5; verticalAlignment: TextInput.AlignVCenter; clip: true; text: sr.label; color: Theme.textPrimary; selectionColor: Theme.textSelection; selectedTextColor: Theme.textPrimary
                            font.family: Theme.fontFamily; font.pixelSize: 13; property bool done: false
                            function end(ok) { if (done) return; done = true; if (ok) sr.renamed(text); win.renaming = ""; fx.forceActiveFocus() }
                            Component.onCompleted: { forceActiveFocus(); selectAll() }
                            onAccepted: end(true); Keys.onEscapePressed: end(false); onActiveFocusChanged: if (!activeFocus) end(true) }
            }
        }
    }
    Item {
        id: side
        y: -win.titlebarHeight; width: win.sidebarWidth; height: parent.height + win.titlebarHeight
        SidebarGlass { anchors.fill: parent; active: win.awake }
        Flickable {
            id: sideFlick
            y: win.titlebarHeight; width: parent.width; height: parent.height - y - Theme.radiusWindow * 0.6; clip: true; contentHeight: sideCol.height + 8; boundsBehavior: Flickable.StopAtBounds
            OverlayScroll { flick: sideFlick }
            Column {
                id: sideCol; width: parent.width
                Head { text: qsTr("Fotos") }
                SRow { icon: "folder-pictures-symbolic"; label: qsTr("Biblioteca"); on: win.place === "todas"; onHit: win.go("todas") }
                SRow { icon: "memories-symbolic"; label: qsTr("Recuerdos"); on: win.place === "recuerdos"; onHit: win.go("recuerdos") }
                SRow { icon: "heart-symbolic"; label: qsTr("Favoritas"); drop: "fav"; on: win.place === "favoritas"; onHit: win.go("favoritas") }
                SRow { icon: "folder-videos-symbolic"; label: qsTr("Vídeos"); on: win.place === "videos"; onHit: win.go("videos") }
                SRow { icon: "screenshot-symbolic"; label: qsTr("Capturas de pantalla"); on: win.place === "capturas"; onHit: win.go("capturas") }
                Head { property real t: Photos.devices.length > 0 ? 1 : 0; Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                       visible: t > 0; opacity: t; clip: t < 1; height: Math.round(30 * t); text: qsTr("Dispositivos") }
                Keyed { id: kDev; list: Photos.devices; linger: Theme.tSlow }
                Repeater { model: kDev.model
                           SRow { required property string k; required out; arrive: !kDev.quiet; readonly property var modelData: kDev.map[k]; icon: "camera-photo-symbolic"; label: modelData.name; on: win.place === modelData.id; onHit: win.go(modelData.id) } }
                Head { text: qsTr("Álbumes"); add: qsTr("Nuevo álbum"); onHit: win.newAlbum([]) }
                Keyed { id: kAlb; list: Photos.albums; linger: Theme.tSlow }
                Repeater { model: kAlb.model
                           SRow { required property string k; required out; arrive: !kAlb.quiet; readonly property var modelData: kAlb.map[k]; icon: "photo-album-symbolic"; label: modelData.name; drop: modelData.id; editing: win.renaming === modelData.id; on: win.place === "album:" + modelData.id
                                  onHit: win.go("album:" + modelData.id); onRenamed: (t) => Photos.renameAlbum(modelData.id, t)
                                  onContext: (m) => menu.at(m, m.mouseX, m.mouseY, [{ label: qsTr("Renombrar"), cmd: "r" }, { label: qsTr("Pase de diapositivas"), cmd: "s", disabled: modelData.count === 0 }, { sep: true }, { label: qsTr("Eliminar álbum"), cmd: "d" }], (c) => {
                                      const id = modelData.id; if (c === "r") win.renaming = id; else if (c === "d") win.dropAlbum(id); else { win.go("album:" + id, true); Qt.callLater(() => win.slides(Array.from({ length: Photos.count }, (_, i) => Photos.at(i).path))) } }) } }
                Text { property real t: Photos.albums.length === 0 ? 1 : 0; Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                       visible: t > 0; opacity: t; height: Math.round(implicitHeight * t); x: 20; width: side.width - 40; topPadding: 2; wrapMode: Text.Wrap; text: qsTr("Crea un álbum con + o arrastra fotos hasta aquí"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            }
        }
    }

    // ———— Arrastrar fotos a un álbum ————
    property string dragOver: ""
    property bool dragging: false
    function dragTo(src, x, y) {
        const p = src.mapToItem(fx, x, y); ghost.x = p.x + 10; ghost.y = p.y + 8
        const q = src.mapToItem(sideCol, x, y), s = src.mapToItem(side, x, y), it = s.x < side.width ? sideCol.childAt(q.x, q.y) : null
        dragOver = it && it.drop ? it.drop : ""
    }
    function dragEnd() {
        if (!dragging) return
        dragging = false; const l = paths()
        if (dragOver === "fav") { Photos.setFavorite(l, true); say(qsTr("Añadido a Favoritas")) } else if (dragOver !== "") act("album:" + dragOver, l)
        dragOver = ""
    }

    // ———— Contenido ————
    FocusScope {
        id: fx
        anchors.fill: parent; focus: true
        Item {
            id: main
            x: win.sidebarWidth; width: parent.width - x; height: parent.height; visible: viewer.t < 1; clip: true

            Item {
            id: views
            anchors.fill: parent; enabled: !win.recuerdos
            // Todas: cuadrícula de lado a lado, lo último abajo (como macOS)
            GridView {
                id: grid
                visible: win.drawn === "todas"
                x: 1; width: parent.width - 1; height: parent.height - 1
                readonly property int cols: Math.max(2, Math.round(width / win.target))
                cellWidth: Math.max(20, Math.floor(width / cols)); cellHeight: cellWidth
                model: Photos; reuseItems: true; cacheBuffer: 400
                add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.tSlow } }
                remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Theme.tPress } }
                displaced: Transition { NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
                 boundsBehavior: Flickable.StopAtBounds; bottomMargin: win.device ? 64 : 0
                transformOrigin: Item.Center
                // Las miniaturas se piden al tamaño exacto; mientras se cambia de tamaño se estiran las que hay
                property int px: 0
                readonly property int wantPx: Math.max(16, Math.round((cellWidth - 2) * Math.max(1, Screen.devicePixelRatio)))
                onWantPxChanged: if (px === 0) px = wantPx; else pxT.restart()
                Component.onCompleted: { px = wantPx; toEnd() }
                property real nudge: 0
                Timer { id: nudgeT; interval: 60; onTriggered: grid.nudge = grid.nudge ? 0 : 0.001 }
                Timer { id: pxT; interval: 180; onTriggered: grid.px = grid.wantPx }
                function toEnd() { positionViewAtEnd(); Qt.callLater(() => { if (grid.count) grid.positionViewAtEnd(); dates.restart() }) }
                // La lista se rehace al cambiar algo en el disco: la vista se queda donde estaba
                property string shown: ""
                property real keepY: 0; property bool atEnd: true       // se apuntan ya en reposo (Timer dates), no a mitad de un cambio de tamaño
                onContentYChanged: if (!dates.running) dates.start()
                onCellHeightChanged: if (atEnd) Qt.callLater(positionViewAtEnd)
                onHeightChanged: if (atEnd) Qt.callLater(positionViewAtEnd)
                property bool busy: false
                Connections {
                    target: Photos
                    function onModelAboutToBeReset() { grid.busy = true }
                    function onRowsAboutToBeRemoved() { grid.busy = true }
                    function onRowsAboutToBeInserted() { grid.busy = true }
                    function onListChanged() {
                        const k = Photos.section + "|" + Photos.query
                        const y0 = grid.contentY
                        if (k === grid.shown && grid.atEnd && !Theme.reduced && grid.visible) {      // sigue abajo del todo, sin salto
                            grid.forceLayout(); const y1 = Math.max(grid.originY, grid.originY + grid.contentHeight + grid.bottomMargin - grid.height)
                            if (Math.abs(y1 - y0) > 1) { grid.contentY = y0; endGo.from = y0; endGo.to = y1; endGo.restart() }
                        } else if (k !== grid.shown || grid.atEnd) { grid.shown = k; grid.forceLayout(); grid.toEnd() } else { grid.forceLayout(); grid.contentY = Math.max(grid.originY, Math.min(grid.keepY, grid.originY + grid.contentHeight - grid.height)) }
                        grid.busy = endGo.running; dates.restart()
                    }
                }
                NumberAnimation { id: endGo; target: grid; property: "contentY"; duration: Theme.tSlow; easing: Theme.springSmooth; onFinished: { grid.busy = false; dates.restart() } }
                Timer { id: dates; interval: 90; onTriggered: { if (!grid.busy) { grid.keepY = grid.contentY; grid.atEnd = grid.atYEnd } const a = grid.indexAt(5, grid.contentY + 5), b = grid.indexAt(grid.cellWidth * (grid.cols - 0.5), grid.contentY + grid.height - 6); dateT.text = Photos.range(Math.max(0, a), b < 0 ? Photos.count - 1 : b) } }
                // Tamaño: cambia el reparto en columnas dejando quieta la foto del centro, con un salto suavizado
                function resize(v) {
                    const c0 = cellWidth, mid = Math.max(0, indexAt(width / 2, contentY + height / 2)), end = atYEnd
                    win.target = Math.max(80, Math.min(360, v))
                    if (cellWidth === c0) return
                    if (end) positionViewAtEnd(); else positionViewAtIndex(mid, GridView.Center)
                    pop.from = Math.max(0.6, Math.min(1.6, c0 / cellWidth)); if (Render.scaleAnimations) pop.restart(); else if (!Theme.reduced) soft.restart()
                }
                function zoom(k) { let v = win.target; const c = cols; for (let i = 0; i < 12 && Math.max(2, Math.round(width / v)) === c && v >= 80 && v <= 360; ++i) v *= k > 1 ? 1.06 : 0.94; resize(v) }
                NumberAnimation { id: soft; target: grid; property: "opacity"; from: 0.3; to: 1; duration: Theme.tSlow; easing.type: Easing.OutQuad }      // sin GPU no se amplía: un fundido
                NumberAnimation { id: pop; target: grid; property: "scale"; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth }
                function cellRect(row) {
                    const it = itemAtIndex(row); if (!it || !visible) return Qt.rect(0, 0, 0, 0)
                    const p = it.mapToItem(viewer, 1, 1); if (p.y + it.height < 40 || p.y > viewer.height) return Qt.rect(0, 0, 0, 0)
                    return Qt.rect(p.x, p.y, it.width - 2, it.height - 2)
                }
                WheelHandler { acceptedModifiers: Qt.ControlModifier; property real acc: 0; onWheel: (e) => { acc += e.angleDelta.y; if (Math.abs(acc) >= 90) { grid.zoom(acc > 0 ? 1.2 : 0.8); acc = 0 } } }
                PinchHandler { target: null; property real base: 150; onActiveChanged: if (active) base = win.target; onActiveScaleChanged: if (active) grid.resize(base * activeScale) }

                delegate: Item {
                    id: c
                    required property int index
                    required property string path
                    required property bool video
                    required property bool fav
                    required property string time
                    required property var stamp
                    readonly property bool on: win.sel[path] === true
                    property bool pooled: false
                    // La guardada para reutilizar y la de una foto borrada (que aún se apaga) no piden nada: se quedan con la imagen que tenían
                    readonly property string want: index >= 0 && !pooled && px > 0 ? (stamp, Quick.mini(path, win.fit ? "encaja" : "recorta")) : ""
                    property string shot: ""
                    onWantChanged: if (want !== "") shot = want
                    GridView.onPooled: pooled = true
                    GridView.onReused: { opacity = 1; px = grid.px; pooled = false }
                    // Al cambiar de tamaño, la nítida sustituye a la estirada cuando ya está hecha (con su mismo encaje: si no, Qt la vuelve a pedir): nada de huecos grises
                    property int px: 0
                    onPxChanged: nudgeT.restart()        // la de la esquina se vuelve a recortar
                    Component.onCompleted: px = grid.px
                    Loader { active: c.want !== "" && grid.px !== c.px
                             sourceComponent: Image { visible: false; asynchronous: true; fillMode: im.fillMode; sourceSize: Qt.size(grid.px, grid.px); source: im.source; onStatusChanged: if (status === Image.Ready || status === Image.Error) Qt.callLater(() => { if (typeof c !== "undefined" && c) c.px = grid.px }) } }
                    width: grid.cellWidth; height: grid.cellHeight
                    // La de la esquina de la ventana se recorta con su misma curva (el «clip» de Qt es rectangular)
                    readonly property bool corner: (index % grid.cols) === grid.cols - 1 && grid.contentY + grid.height - y > 0 && grid.contentY + grid.height - y < height + 16
                    Rectangle { visible: im.opacity < 1 && !c.corner; anchors.fill: parent; anchors.margins: 1; color: Theme.tileFill }
                    Loader { active: c.corner && im.status === Image.Ready
                             sourceComponent: RoundView { opacity: im.opacity; width: grid.width - c.x; height: grid.contentY + grid.height - c.y; radius: Theme.radiusWindow - 1 + grid.nudge; image: im
                                                          place: Qt.rect(im.x + (im.width - im.paintedWidth) / 2, im.y + (im.height - im.paintedHeight) / 2, im.paintedWidth, im.paintedHeight) } }
                    Item { anchors.fill: parent; opacity: c.corner ? 0 : 1        // apagada, no oculta: su textura sigue al día
                    Image {
                        id: im
                        opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        anchors.fill: parent; anchors.margins: win.fit ? 6 : 1; asynchronous: true; cache: true; smooth: c.px !== grid.wantPx || win.fit; fillMode: win.fit ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                        sourceSize: Qt.size(c.px, c.px); source: c.shot
                    } }
                    Rectangle { visible: c.video && opacity > 0; opacity: im.opacity; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 6; width: Math.ceil(tt.implicitWidth) + 24; height: 18; radius: 9; color: Qt.rgba(0, 0, 0, 0.55)
                                Icon { now: true; x: 6; anchors.verticalCenter: parent.verticalCenter; name: "media-playback-start-symbolic"; size: 9; color: "white" }
                                Text { id: tt; x: 18; anchors.verticalCenter: parent.verticalCenter; text: c.time || qsTr("Vídeo"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold } }
                    Item {
                        property real k: (c.fav || ma.containsMouse) && !win.device && grid.cellWidth > 70 ? 1 : 0; Behavior on k { enabled: !grid.moving; NumberAnimation { duration: Theme.tFast } }
                        opacity: k * im.opacity; visible: opacity > 0      // entra con su foto
                        x: 5; y: parent.height - 27; width: 22; height: 22
                        IconFade { now: true; anchors.centerIn: parent; anchors.horizontalCenterOffset: 0.5; anchors.verticalCenterOffset: 1; name: c.fav ? "heart-fill-symbolic" : "heart-symbolic"; size: 16; color: Qt.rgba(0, 0, 0, 0.45) }
                        IconFade { now: true; anchors.centerIn: parent; name: c.fav ? "heart-fill-symbolic" : "heart-symbolic"; size: 16; color: "white" }
                    }
                    Rectangle { visible: opacity > 0; opacity: c.on ? 1 : 0; Behavior on opacity { enabled: !grid.moving; NumberAnimation { duration: Theme.tPress } }
                                anchors.fill: parent; color: "transparent"; border.width: 3; border.color: win.awake ? Theme.accent : Theme.textSecondary; Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
                                Rectangle { anchors.fill: parent; anchors.margins: 3; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.75) } }
                    MouseArea {
                        id: ma
                        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: true
                        property real x0: 0; property real y0: 0; property bool held: false
                        onPressed: (m) => {
                            fx.forceActiveFocus(); x0 = m.x; y0 = m.y; held = false
                            if (m.button === Qt.RightButton) { if (!c.on) win.pick(c.index, 0); win.cellMenu(ma, m.x, m.y); return }
                            if (!win.device && m.x < 30 && m.y > height - 30 && grid.cellWidth > 70) { Photos.setFavorite([c.path], !c.fav); held = true; return }
                            if (c.on && win.nSel > 1 && !m.modifiers) held = true; else win.pick(c.index, m.modifiers)
                        }
                        onPositionChanged: (m) => { if (!pressed || !(m.buttons & Qt.LeftButton) || win.device) return; if (!win.dragging && Math.hypot(m.x - x0, m.y - y0) > 7 && win.nSel) win.dragging = true; if (win.dragging) win.dragTo(ma, m.x, m.y) }
                        onReleased: (m) => { if (win.dragging) win.dragEnd(); else if (held && c.on && m.button === Qt.LeftButton && !(m.x < 30 && m.y > height - 30)) win.pick(c.index, 0) }
                        onCanceled: { win.dragging = false; win.dragOver = "" }
                        onDoubleClicked: (m) => { if (m.button === Qt.LeftButton && !(m.x < 30 && m.y > height - 30)) win.openAt(c.index) }
                    }
                    Accessible.role: Accessible.Graphic; Accessible.name: path.slice(path.lastIndexOf("/") + 1); Accessible.selected: on
                }
                MouseArea { z: -1; parent: grid; anchors.fill: parent; onPressed: { win.clear(); fx.forceActiveFocus() } }
            }
            OverlayScroll { flick: grid; visible: grid.visible && needed }

            // Años y meses: tarjetas con su portada; al pulsar una se entra en ella
            GridView {
                id: cards
                visible: win.drawn !== "todas"
                readonly property var list: visible && Photos.count >= 0 ? Photos.groups(win.drawn === "anios" ? "anio" : "mes") : []
                readonly property int cols: Math.max(1, Math.round((width - 20) / (win.drawn === "anios" ? 420 : 300)))
                x: 18; width: parent.width - 28; height: parent.height; topMargin: 6; bottomMargin: 14
                cellWidth: Math.floor(width / cols); cellHeight: Math.round(cellWidth * 0.68); model: list; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 600
                // Lo último abajo, y ahí sigue al cambiar de tamaño hasta que se desplaza; desde un año se entra en su primer mes
                property int want: -1; property bool stick: true
                function settle() { if (!count) return; if (want >= 0) { stick = false; const n = list.findIndex(x => x.row >= want); want = -1; positionViewAtIndex(Math.max(0, n), GridView.Beginning) } else if (stick) positionViewAtEnd() }
                onListChanged: { if (want < 0) stick = true; Qt.callLater(settle) }
                onMovementStarted: stick = false
                onCellHeightChanged: Qt.callLater(settle); onHeightChanged: Qt.callLater(settle)
                delegate: Item {
                    id: card
                    required property var modelData
                    width: cards.cellWidth; height: cards.cellHeight
                    Item {
                        id: cf
                        anchors.fill: parent; anchors.rightMargin: 10; anchors.bottomMargin: 10; clip: true
                        Rectangle { anchors.fill: parent; color: Theme.tileFill }
                        Image { opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                                anchors.fill: parent; asynchronous: true; smooth: true; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(1024, 1024); source: Quick.mini(card.modelData.cover, "encaja")
                                scale: gm.containsMouse && Render.scaleAnimations ? 1.04 : 1; Behavior on scale { NumberAnimation { duration: Theme.tSlower; easing: Theme.springSmooth } } }
                        Rectangle { width: parent.width; height: 90; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.5) } GradientStop { position: 1; color: "transparent" } } }
                        Text { x: 16; y: 12; width: parent.width - 32; elide: Text.ElideRight; text: card.modelData.title; color: "white"; font.family: Theme.fontFamily; font.pixelSize: win.drawn === "anios" ? 28 : 21; font.weight: Font.Bold }
                        Text { x: 16; y: win.drawn === "anios" ? 46 : 38; text: win.drawn === "anios" ? card.modelData.sub : card.modelData.sub + " · " + card.modelData.count; color: Qt.rgba(1, 1, 1, 0.85); font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                        // Esquinas redondeadas sin máscara: marco del color del fondo
                        Rectangle { anchors.fill: parent; anchors.margins: -10; radius: 26; color: "transparent"; border.width: 10; border.color: win.awake ? Theme.windowBg : Theme.windowBgInactive }
                    }
                    MouseArea { id: gm; anchors.fill: cf; hoverEnabled: true; onClicked: win.enter(card.modelData) }
                    KeyFocus { name: card.modelData.title; radius: 16; onPress: win.enter(card.modelData) }
                }
            }
            OverlayScroll { flick: cards; visible: cards.visible && needed }
            }

            EmptyState {
                shown: Photos.count === 0 && !Photos.loading && !win.recuerdos; anchors.centerIn: parent
                icon: Photos.query !== "" ? "system-search-symbolic" : Photos.section === "favoritas" ? "heart-symbolic" : Photos.section === "videos" ? "folder-videos-symbolic" : win.albumId !== "" ? "photo-album-symbolic" : "folder-pictures-symbolic"
                title: Photos.query !== "" ? qsTr("Sin resultados") : Photos.section === "favoritas" ? qsTr("Aún no hay favoritas") : win.albumId !== "" ? qsTr("El álbum está vacío") : qsTr("Aún no hay fotos")
                note: Photos.query !== "" ? "" : Photos.section === "favoritas" ? qsTr("Pulsa el corazón de una foto para guardarla aquí") : win.albumId !== "" ? qsTr("Arrastra fotos desde la biblioteca") : qsTr("Las de Imágenes y Vídeos salen solas. También puedes conectar una cámara o arrastrar fotos hasta aquí")
            }
            Spinner { visible: Photos.loading && Photos.count === 0; anchors.centerIn: parent; running: visible }
            MemoriesView { id: memories; anchors.fill: parent; flush: true; onUpChanged: if (!up && win.recuerdos) win.go("todas") }

            // Importar desde una cámara o una tarjeta
            Rectangle {
                readonly property bool up: win.device && Photos.count > 0 && !Photos.importing
                opacity: up ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                transform: Translate { y: impR.parent.up ? 0 : 14; Behavior on y { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 14; width: impR.width + 12; height: 40; radius: 20
                color: Qt.rgba(0.1, 0.1, 0.12, 0.86); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                Row { id: impR; anchors.centerIn: parent; spacing: 6
                      HudButton { visible: win.nSel > 0; text: win.nSel === 1 ? qsTr("Importar 1 seleccionada") : qsTr("Importar %1 seleccionadas").arg(win.nSel); onClicked: Photos.importFiles(win.paths()) }
                      HudButton { primary: true; text: qsTr("Importar todo"); onClicked: Photos.importFiles(Array.from({ length: Photos.count }, (_, i) => Photos.at(i).path)) } }
            }
            // Soltar archivos desde otra app
            DropArea { id: dropIn; anchors.fill: parent; keys: ["text/uri-list"]; onDropped: (d) => { Photos.importFiles(d.urls.map(u => decodeURIComponent(("" + u).replace(/^file:\/\//, "")))); d.accept() } }
            Rectangle { opacity: dropIn.containsDrag ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        anchors.fill: parent; anchors.margins: 6; radius: 12; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12); border.width: 3; border.color: Theme.accent }
        }

        // Lo que se arrastra
        Item {
            id: ghost
            opacity: win.dragging ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
            z: 50; width: 64; height: 64
            Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; opacity: 0.9; sourceSize: Qt.size(128, 128); source: win.dragging || ghost.visible ? Quick.mini(win.paths()[0] || "", "recorta") : "" }
            Rectangle { x: 50; y: -8; width: Math.max(22, gn.implicitWidth + 12); height: 22; radius: 11; color: Theme.systemRed; Text { id: gn; anchors.centerIn: parent; text: win.nSel; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold } }
        }

        function step(d) { if (!grid.visible || !Photos.count) return; const n = win.cur < 0 ? Photos.count - 1 : Math.max(0, Math.min(Photos.count - 1, win.cur + d)); win.pick(n, 0); glide.row(grid, n) }
        Glide { id: glide }
        Keys.onPressed: (e) => {
            const ctrl = e.modifiers & Qt.ControlModifier
            e.accepted = true
            if (ctrl && e.key === Qt.Key_A) win.selectAll()
            else if (ctrl && e.key === Qt.Key_Z) win.undo()
            else if (ctrl && e.key === Qt.Key_F) search.forceActiveFocus()
            else if (ctrl && e.key === Qt.Key_C && win.nSel) win.act("copy", win.paths())
            else if (ctrl && e.key === Qt.Key_P && win.nSel) win.act("print", win.paths())
            else if (ctrl && e.key === Qt.Key_N) win.newAlbum(win.paths())
            else if (ctrl && (e.modifiers & Qt.ShiftModifier) && e.key === Qt.Key_I) Photos.choose(qsTr("Importar"))
            else if (ctrl && e.key >= Qt.Key_1 && e.key <= Qt.Key_3) { win.go("todas"); win.mode = ["anios", "meses", "todas"][e.key - Qt.Key_1] }
            else if (ctrl && e.key === Qt.Key_R) { for (const p of win.paths()) turner.rotateFile(p) }
            else if (ctrl && (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal)) grid.zoom(1.2)
            else if (ctrl && e.key === Qt.Key_Minus) grid.zoom(0.8)
            else if (ctrl && e.key === Qt.Key_W) win.closeRequested()
            else if (ctrl) e.accepted = false
            else if (e.key === Qt.Key_Left) step(-1); else if (e.key === Qt.Key_Right) step(1)
            else if (e.key === Qt.Key_Up) step(-grid.cols); else if (e.key === Qt.Key_Down) step(grid.cols)
            else if (e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (win.cur >= 0) win.openAt(win.cur) }
            else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && win.nSel && !win.device) { if (win.albumId !== "" && e.key === Qt.Key_Backspace) win.act("album-", win.paths()); else win.trash(win.paths()) }
            else if ((e.key === Qt.Key_Period || e.key === Qt.Key_F) && win.nSel) win.favToggle()
            else if (e.key === Qt.Key_Escape) win.clear()
            else if (e.key === Qt.Key_Home) grid.positionViewAtBeginning(); else if (e.key === Qt.Key_End) grid.positionViewAtEnd()
            else e.accepted = false
        }
    }
    function enter(g) {
        if (mode === "anios") { cards.want = g.row; mode = "meses" }
        else { after = () => { grid.atEnd = false; Qt.callLater(() => grid.positionViewAtIndex(g.row, GridView.Beginning)) }; mode = "todas" }
        fx.forceActiveFocus()
    }

    // Aviso breve con «Deshacer»
    Rectangle {
        parent: viewer.parent; z: 100; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: win.device ? 66 : viewer.open ? 76 : 20
        width: tRow.width + 32; height: 38; radius: 19; color: Qt.rgba(0.1, 0.1, 0.12, 0.92); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
        opacity: win.toast !== "" ? 1 : 0; visible: opacity > 0.01; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        transform: Translate { y: win.toast !== "" ? 0 : 14; Behavior on y { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
        property string last: ""; Connections { target: win; function onToastChanged() { if (win.toast !== "") tText.text = win.toast } }
        Row { id: tRow; anchors.centerIn: parent; spacing: 12
              Text { id: tText; anchors.verticalCenter: parent.verticalCenter; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13 }
              Text { visible: win.toastUndo; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Deshacer"); color: "#6FB1FF"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: win.undo() } } }
    }

    // Capturas
    Timer { running: AppConfig.demo.startsWith("fotos-"); interval: 900
            onTriggered: { const d = AppConfig.demo.slice(6)
                if (d === "seleccion") { win.pick(Photos.count - 3, 0); win.pick(Photos.count - 5, Qt.ControlModifier); win.pick(Photos.count - 8, Qt.ControlModifier); return }
                win.openAt(Math.max(0, Photos.count - 4)); if (d === "info") viewer.infoOn = true; if (d === "ver" || d === "info") return
                viewer.startEdit(); if (d !== "editar") viewer.tabs.tab = d; else demo2.start() } }
    Timer { id: demo2; interval: 700; onTriggered: viewer.editor.enhance() }
}
