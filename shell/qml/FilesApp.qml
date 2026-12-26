import QtQuick
import BCShell

// BC Archivos (equivalente a Finder, Golden Gate): barra lateral de borde a borde (Favoritos, Ubicaciones, Etiquetas),
// barra de herramientas unificada, vistas Iconos · Lista · Columnas · Galería, barra de ruta, pestañas, búsqueda
// (en la carpeta o en toda la carpeta personal), etiquetas de color y Vista rápida (Espacio).
AppWindow {
    id: win
    sidebarWidth: sideW
    width: 980
    height: 560
    titlebarHeight: 52
    // La ventana se llama como su carpeta: así se distinguen en el menú del Dock, «Ventana» y Mission Control
    title: folderName || qsTr("Archivos")
    readonly property string folderName: searchAll ? qsTr("Buscando en Inicio") : recents ? qsTr("Recientes") : Files.inTrash ? qsTr("Papelera") : (Files.crumbs.length ? Files.crumbs[Files.crumbs.length - 1].name || qsTr("Inicio") : "")
    property int current: -1
    property string view: "icons"          // icons | list | columns | gallery
    property bool pathBar: true
    property bool statusBar: true
    property bool tabStrip: false        // barra de pestañas a la vista aunque solo haya una
    // Panel de vista previa a la derecha (Iconos y Lista; Columnas y Galería ya la llevan), con los datos de la foto
    property bool previewPane: false
    // Lista: carpetas desplegadas (ruta → true) y elemento elegido dentro de una (por ruta)
    property var expanded: ({})
    property string subSel: ""
    onCurrentChanged: { curPath = current >= 0 ? Files.infoAt(current).path : ""; if (current >= 0) subSel = ""; if (!multi) { const p = current >= 0 ? Files.infoAt(current).path : ""; picks = p ? ({ [p]: true }) : ({}); anchorRow = current } reveal() }
    // Selección múltiple (⌘ o Ctrl+clic suma o quita, ⇧+clic extiende, ⌘A todo): rutas elegidas; «current» es la última
    property var picks: ({})
    property bool multi: false
    property int anchorRow: -1
    readonly property bool hours24: Settings.clock24
    onHours24Changed: Files.hoursChanged()
    readonly property int nPicked: subSel !== "" ? 1 : Object.keys(picks).length
    function selPaths() { return subSel !== "" ? [subSel] : Object.keys(picks) }
    function pick(i, mods) {
        const m = Object.assign({}, picks), path = Files.infoAt(i).path
        multi = true
        if (mods & Qt.ShiftModifier && anchorRow >= 0) {
            const n = {}; for (let k = Math.min(anchorRow, i); k <= Math.max(anchorRow, i); ++k) n[Files.infoAt(k).path] = true
            picks = n; current = i
        } else if (mods & (Qt.ControlModifier | Qt.MetaModifier)) {
            if (m[path]) delete m[path]; else m[path] = true
            picks = m; current = m[path] ? i : Object.keys(m).length ? Files.rowOf(Object.keys(m)[0]) : -1; anchorRow = i
        } else { picks = ({ [path]: true }); current = i; anchorRow = i }
        multi = false
        fx.forceActiveFocus()
    }
    // Recientes y resultados de buscar no son una carpeta: se elige por ruta (con ⌘ y ⇧ también) y lo quitado se va al momento
    property var taken: ({})
    readonly property var hits: Quick.fileResults.filter(f => !taken[f.path])
    readonly property var lately: recentList.filter(f => !taken[f.path])
    readonly property var flat: searchAll ? hits : recents ? lately : null
    onSearchAllChanged: unpick()
    onRecentsChanged: unpick()
    function unpick() { current = -1; picks = ({}); subSel = ""; flatAt = "" }
    property string flatAt: ""           // desde dónde extiende ⇧
    function flatRow(p) { return flat ? flat.findIndex(f => f.path === p) : -1 }
    function setFlat(paths) { multi = true; current = -1; multi = false; const n = {}; for (const p of paths) n[p] = true; subSel = paths.length === 1 ? paths[0] : ""; picks = paths.length > 1 ? n : ({}) }
    function pickFlat(p, mods) {
        const a = flatRow(flatAt), b = flatRow(p)
        if (mods & Qt.ShiftModifier && a >= 0) setFlat(flat.slice(Math.min(a, b), Math.max(a, b) + 1).map(f => f.path))
        else { const l = selPaths(); setFlat(!(mods & (Qt.ControlModifier | Qt.MetaModifier)) ? [p] : l.includes(p) ? l.filter(x => x !== p) : l.concat(p)); flatAt = p }
        fx.forceActiveFocus()
    }
    function stepFlat(d) {
        if (!flat.length) return
        const at = flatRow(subSel), i = Math.max(0, Math.min(flat.length - 1, at < 0 ? 0 : searchAll ? at + d : recentView.beside(at, d)))
        setFlat([flat[i].path]); flatAt = flat[i].path
        if (searchAll) found.reveal(i); else recentView.reveal(flatAt)
    }
    function openPath(p) { if (Files.infoForPath(p).isDir) go(() => Files.open(p)); else Quick.open(p) }
    // Tras cambiar algo en el disco, se vuelve a mirar
    Timer { id: relook; interval: 160; onTriggered: { win.taken = ({}); if (win.searchAll) Quick.searchFiles(Files.filter, true); else if (win.recents) win.recentList = Quick.recentFiles() } }
    // Lo mismo que hace cada fila de una carpeta: elegir, abrir, menú y arrastrar
    component FlatArea: MouseArea {
        id: fa
        property var file: ({})
        readonly property bool on: win.subSel === file.path || win.picks[file.path] === true
        property point press
        property bool finger: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: !finger || win.drag !== null
        onPressed: (m) => { finger = m.source === Qt.MouseEventSynthesizedByQt; press = Qt.point(m.x, m.y) }
        onPositionChanged: (m) => {
            if (!(m.buttons & Qt.LeftButton)) return
            if (!win.drag && Math.hypot(m.x - press.x, m.y - press.y) > 6) { if (!on) win.pickFlat(file.path, 0); win.beginDrag(file.path, file.name, file.kind, fa, press.x, press.y) }
            if (win.drag) win.moveDrag(fa, m.x, m.y, m.modifiers)
        }
        onReleased: (m) => { if (win.drag) win.dragCopy = (m.modifiers & (Qt.AltModifier | Qt.ControlModifier)) !== 0; win.endDrag() }
        onCanceled: win.endDrag()
        onClicked: (m) => { if (m.button !== Qt.RightButton || !on) win.pickFlat(file.path, m.modifiers); if (m.button === Qt.RightButton) { const p = mapToItem(fx, m.x, m.y); fx.showMenu(p.x, p.y, true) } }
        onDoubleClicked: win.openPath(file.path)
    }
    function pickAll() { if (flat) { setFlat(flat.map(f => f.path)); return }
                         const n = {}; for (let k = 0; k < Files.count; ++k) n[Files.infoAt(k).path] = true; multi = true; picks = n; if (current < 0 && Files.count) current = 0; multi = false }
    // Con las flechas, la vista se desliza hasta lo elegido; al crear o cambiar el nombre, va directa (el campo sale en su sitio)
    Glide { id: glide }
    property bool walking: false
    function reveal() { if (current >= 0 && (view === "list" || view === "icons")) glide.row(view === "list" ? list : grid, current, !walking) }
    function trashSel() { const ok = Files.trash(selPaths()) > 0; if (ok) Sounds.play("trash")
                         if (flat && ok) { const g = Object.assign({}, taken); for (const p of selPaths()) g[p] = true; taken = g; unpick() }
                         current = -1; picks = ({}); subSel = "" }
    // Orden: cambiarlo rehace la lista, pero no lo elegido
    // En iconos cada uno vuela a su sitio; en lista, donde se cruzarían todas las filas, un fundido
    function sortBy(k) {
        if (live !== "list" || Theme.reduced) { sortNow(k); return }
        go(() => { calm = true; sortNow(k); list.forceLayout(); calm = false })
    }
    property bool calm: false
    function sortNow(k) { const keep = Object.assign({}, picks), cur = sel ? sel.path : ""; if (k === "grupos") Files.groups = !Files.groups; else Files.sortBy(k); multi = true; current = cur !== "" ? Files.rowOf(cur) : -1; picks = keep; multi = false }
    readonly property var sorts: [["nombre", qsTr("Nombre")], ["clase", qsTr("Clase")], ["fecha", qsTr("Fecha de modificación")], ["tamano", qsTr("Tamaño")], ["etiquetas", qsTr("Etiquetas")]]
    readonly property var sortItems: [{ label: qsTr("Usar grupos"), cmd: "grupos", checked: Files.groups }, { sep: true }]
        .concat(sorts.map(x => ({ label: x[1], cmd: x[0], checked: Files.sortKey === x[0] })))
    function toggleExpand(p) { const e = Object.assign({}, expanded); if (e[p]) delete e[p]; else e[p] = true; expanded = e }
    function selectSub(p) { current = -1; picks = ({}); subSel = p; fx.forceActiveFocus() }
    // Filas de las carpetas desplegadas, por ruta (para renombrar en su sitio)
    property var subRows: ({})
    function subRow(p) { return subRows[p] || null }
    readonly property string renamingPath: rename.path
    function subMenu(it, x, y) { const p = it.mapToItem(fx, x, y); fx.showMenu(p.x, p.y, true) }
    // Columnas de la lista: se redimensionan arrastrando su separador; en ventanas estrechas se van Clase y Tamaño
    property real wDate: 181
    property real wSize: 97
    property real wClass: 122
    readonly property var colW: { const c = hdrW > 520 ? wClass : 0, z = hdrW > 420 ? wSize : 0, d = Math.min(wDate, hdrW * 0.4); return [hdrW - d - z - c, d, z, c] }
    property real hdrW: 600
    // La vista a la vista: las demás no cargan nada (antes las cuatro creaban sus elementos con cada carpeta)
    readonly property string mode: searchAll ? "search" : recents ? "recents" : view
    property string drawn: "icons"           // la que se ve: cambia cuando la anterior ya se ha apagado
    property bool ready: false
    onModeChanged: if (!ready) drawn = mode; else if (area.opacity < 0.1) modeSw.now(0); else modeSw.run(0)      // al cambiar de carpeta ya no se ve lo de antes
    readonly property string live: drawn === "search" || drawn === "recents" ? "" : drawn
    Swap { id: modeSw; target: views; onSwap: win.drawn = win.mode }
    // Ir a otra carpeta: lo que hay se apaga un instante, se abre y lo nuevo llega con su acercamiento
    function go(to) { const f = () => { to(); if (Files.filter !== "") Files.filter = "" }                   // ir a un sitio deja de buscar
                      if (Theme.reduced || !visible || live === "columns" || Files.inTrash && Files.working) { f(); return } if (areaOut.running) areaOut.complete(); areaOut.f = f; areaOut.start() }
    function activate(i) { if (Files.infoAt(i).isDir) go(() => Files.activate(i)); else Files.activate(i) }
    onLiveChanged: if (live !== "") Qt.callLater(reveal)
    readonly property bool showPane: previewPane && (view === "icons" || view === "list") && !searchAll && !recents
    property real paneT: showPane ? 1 : 0        // el panel entra y sale deslizándose
    Behavior on paneT { enabled: win.ready; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    property bool sidebar: true
    property var tabs: [Files.path]
    property int tab: 0
    property bool searchAll: false
    // Buscar: en Recientes se busca en todo Inicio, y sin nada escrito se vuelve a lo que había
    // Como el Finder, de entrada se busca en todo (Inicio); en un disco externo, la papelera o una etiqueta, en lo que se ve
    function sift(t) {
        const first = Files.filter === ""
        Files.filter = t
        if (first && t !== "") searchAll = recents || (!Files.inTrash && tagFilter === "" && (Files.path + "/").startsWith(Files.placePath("home") + "/"))
        if (searchAll) Quick.searchFiles(t)
    }
    Connections { target: Files; function onFilterChanged() { if (Files.filter === "") win.searchAll = false } }
    property bool recents: false
    property var recentList: []
    // Barra lateral: ancho ajustable arrastrando su borde (160–320; por debajo de 110 se pliega, como el Finder) y
    // ocultar/mostrar deslizándose (sideT 0–1) mientras el contenido se ensancha a la vez
    property real userSideW: 194
    property real sideT: sidebar ? 1 : 0
    Behavior on sideT { enabled: !Theme.reduced; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    readonly property real sideW: Math.round(userSideW * sideT)
    readonly property var places: [
        { key: "home", name: qsTr("Inicio"), icon: Icons.home },
        { key: "desktop", name: qsTr("Escritorio"), icon: Icons.desktop },
        { key: "documents", name: qsTr("Documentos"), icon: Icons.document },
        { key: "downloads", name: qsTr("Descargas"), icon: Icons.download },
        { key: "pictures", name: qsTr("Imágenes"), icon: Icons.image },
        { key: "music", name: qsTr("Música"), icon: Icons.music }
    ]
    function tagLabel(t) { const n = ({ rojo: qsTr("Rojo"), naranja: qsTr("Naranja"), amarillo: qsTr("Amarillo"), verde: qsTr("Verde"), azul: qsTr("Azul"), morado: qsTr("Morado"), gris: qsTr("Gris") })[t]; return n || t.charAt(0).toUpperCase() + t.slice(1) }
    readonly property var tagColors: ({ rojo: Theme.red, naranja: Theme.orange, amarillo: Theme.yellow, verde: Theme.green, azul: Theme.blue, morado: Theme.purple, gris: Theme.gray })
    property string tagFilter: ""
    // La misma carpeta que cambia por debajo (alguien crea, borra o renombra algo): se quedan lo elegido y lo desplegado
    property string seenPath: ""
    property string curPath: ""
    function keepPlace() {
        if (flat) return
        const n = {}; for (const p of Object.keys(picks)) if (Files.rowOf(p) >= 0) n[p] = true
        const i = curPath !== "" ? Files.rowOf(curPath) : -1
        multi = true; current = i; picks = n; multi = false
    }
    Connections { target: Files; function onPathChanged() { if (Files.path === win.seenPath) { win.keepPlace(); return } win.seenPath = Files.path; win.recents = false; win.current = -1; win.picks = ({}); win.subSel = ""; win.expanded = ({}); const t = win.tabs.slice(); t[win.tab] = Files.path; win.tabs = t } }
    // --open [vista:]destino — vista: icons | list | columns | gallery (p. ej. «columns:/home/ana/Documentos»)
    Component.onCompleted: {
        seenPath = Files.path       // si no, el primer cambio en la carpeta parecía «otra carpeta» y sacaba de Recientes
        Files.restoreSort()
        let a = AppConfig.openArg
        const m = /^(icons|list|columns|gallery):(.*)$/.exec(a)
        if (m) { view = m[1]; a = m[2] }
        if (a === "trash") Files.openTrash(); else if (a === "recientes") { recents = true; recentList = Quick.recentFiles() } else if (a.startsWith("disco:")) Volumes.open(a.substring(6)); else if (a !== "") seek(a, false)
        drawn = mode; ready = true
        if (AppConfig.demo === "vista-rapida" || AppConfig.demo === "seleccion") qlDemo.start()
    }
    // Ir a una carpeta, o a la de unos archivos con ellos elegidos: «mostrar:<ruta>» (varias, una por línea; Firefox ▸ «Mostrar
    // en la carpeta», Fotos, el escritorio) e «info:<ruta>». La ruta de un archivo a secas también lo enseña elegido
    function seek(what, slide) {
        const m = /^(mostrar|info):([^]*)$/.exec(what), l = (m ? m[2] : what).split("\n")
        if (!m && (!Files.exists(what) || Files.infoForPath(what).isDir)) { if (slide) go(() => Files.open(what)); else Files.open(what); return }
        const dir = l[0].substring(0, l[0].lastIndexOf("/")) || "/"
        const f = () => {
            if (Files.path !== dir) Files.open(dir)
            if (l.some(p => p.substring(p.lastIndexOf("/") + 1).startsWith("."))) Files.showHidden = true
            const n = {}; for (const p of l) if (Files.rowOf(p) >= 0) n[p] = true
            const k = Object.keys(n); if (!k.length) return
            multi = true; picks = n; current = Files.rowOf(k[0]); anchorRow = current; multi = false
            Qt.callLater(reveal); fx.forceActiveFocus(); if (m && m[1] === "info") fx.act("info")
        }
        if (slide && (Files.path !== dir || recents || searchAll)) go(() => { recents = false; f() }); else f()
    }
    // Lo que enseña esta ventana: si se pide otra vez (un disco del escritorio, la Papelera…), se trae esta en vez de abrir otra
    Binding { target: AppActions; property: "showing"; value: win.recents ? "recientes" : Files.inTrash ? "trash" : Files.path }
    Timer { id: qlDemo; interval: 700; onTriggered: { win.current = Math.min(AppConfig.demo === "seleccion" ? 1 : 4, Files.count - 1); if (AppConfig.demo === "vista-rapida") ql.show(false) } }

    // Unidades externas: al expulsar (o quitar) la que se está viendo, la ventana vuelve a la carpeta de inicio
    property string onVolume: ""
    function leaveVolume(path) {
        if (path === "") return
        const home = Files.placePath("home"), inside = (p) => p === path || p.startsWith(path + "/")
        tabs = tabs.map(p => inside(p) ? home : p)
        if (inside(Files.path)) go(() => Files.open(home))
    }
    function volumeIcon(kind) { return kind === "red" ? "folder-remote-symbolic" : kind === "cd" ? "drive-removable-media-symbolic" : "drive-removable-media-usb-symbolic" }
    function ejectVolume(v) { leaveVolume(v.path); areaOut.after(() => Volumes.eject(v.id)) }       // primero se sale de él
    Connections {
        target: Volumes
        function onOpened(id, path) { win.go(() => Files.open(path)) }
        function onPasswordNeeded(id, name, wrong) { diskLoader.active = true; diskLoader.item.ask(id, name, wrong) }
        function onDenied(id) { if (diskLoader.item) diskLoader.item.denied(id) }
        function onUnlocked(id) { if (diskLoader.item) diskLoader.item.done(id) }
        function onGone(id) { if (diskLoader.item) diskLoader.item.done(id) }
        function onChanged() { if (win.onVolume !== "" && !Volumes.list.some(v => v.path === win.onVolume)) { const p = win.onVolume; win.onVolume = ""; win.leaveVolume(p) } else win.findVolume() }
    }
    function findVolume() { const v = Volumes.list.find(v => v.path !== "" && (Files.path === v.path || Files.path.startsWith(v.path + "/"))); win.onVolume = v ? v.path : "" }
    Connections { target: Files; function onPathChanged() { win.findVolume() } }

    function newTab() { const t = tabs.slice(); t.push(Files.path); tabs = t; tab = t.length - 1 }
    function closeTab(i) { if (tabs.length < 2) { win.closeRequested(); return } const t = tabs.slice(), was = tab; t.splice(i, 1); tabCap.close(i, was); tabs = t; tab = Math.min(i < was ? was - 1 : was, t.length - 1); if (tabs[tab] !== Files.path) go(() => Files.open(tabs[tab])) }
    function goTab(i) { tab = i; if (tabs[i] !== Files.path) go(() => Files.open(tabs[i])) }
    readonly property var sel: current >= 0 ? Files.infoAt(current) : subSel !== "" ? Files.infoForPath(subSel) : null

    // ---- Arrastrar y soltar (como el Finder) -----------------------------------------------
    // Se arrastra un elemento de Iconos o Lista hasta una carpeta, un lugar de la barra lateral, la barra de ruta
    // o la Papelera. Con ⌥ (Alt) o Ctrl se copia: el icono lleva la insignia verde «+». Al soltar, el icono vuela
    // encogiendo hasta el destino y este rebota; si no hay destino, vuelve a su sitio.
    property var drag: null              // { path, name, kind, from: punto de origen en fx }
    property point dragPos: Qt.point(0, 0)
    property bool dragCopy: false
    function sendNearby(paths) { if (paths.length) Notifications.sendNearby(paths) }
    property Item dropItem: null
    property string dropPath: ""
    property bool dropTrash: false
    property string movedPath: ""        // ya soltado: oculto mientras el destino rebota y se mueve de verdad
    function beginDrag(path, name, kind, src, mx, my) {
        if (Files.inTrash) return
        const o = src.mapToItem(fx, mx, my)
        drag = { path: path, name: name, kind: kind, from: o, home: Files.path, paths: selPaths() }
        dragPos = o; handoff = false
    }
    function moveDrag(src, mx, my, mods) { if (!handoff) dragTo(src.mapToItem(fx, mx, my), mods) }
    function dragTo(p, mods) {
        dragPos = p
        dragCopy = (mods & (Qt.AltModifier | Qt.ControlModifier)) !== 0
        const t = fx.dropTargetAt(p.x, p.y)
        dropPath = t ? t.path : ""; dropTrash = !!t && !!t.trash; dropHere = !!t && !!t.here
        nearEdge(p)
        dropItem = t ? t.item : null          // la última: al cambiar decide si la carpeta se abrirá
    }
    // Carpetas con resorte: al mantener lo arrastrado sobre una carpeta (o un lugar de la barra lateral) parpadea dos
    // veces y se abre, para soltarlo dentro; si al final no se suelta en ningún sitio, se vuelve a la carpeta de partida.
    property bool handoff: false       // el elemento arrastrado ya no existe: el puntero lo sigue DragTracker
    property bool dropHere: false      // el destino es el fondo de la carpeta que se ve
    property bool blink: false
    onDropItemChanged: { spring.stop(); blink = false; if (drag && dropItem && dropPath !== "" && !dropTrash && !dropHere && dropPath !== Files.path) spring.restart() }
    SequentialAnimation {
        id: spring
        PauseAnimation { duration: 620 }
        PropertyAction { target: win; property: "blink"; value: true } PauseAnimation { duration: 70 }
        PropertyAction { target: win; property: "blink"; value: false } PauseAnimation { duration: 70 }
        PropertyAction { target: win; property: "blink"; value: true } PauseAnimation { duration: 70 }
        PropertyAction { target: win; property: "blink"; value: false } PauseAnimation { duration: 70 }
        ScriptAction { script: win.springOpen() }
    }
    function springOpen() {
        if (!drag || dropPath === "") return
        const p = dropPath
        handoff = true
        DragTracker.follow(win)
        dropItem = null; dropPath = ""
        go(() => { if (!win.drag) return; Files.open(p); Qt.callLater(() => { if (win.drag) win.dragTo(win.dragPos, win.dragCopy ? Qt.AltModifier : 0) }) })
    }
    Connections {
        target: Quick
        function onPasteReady(dir, from) { Files.bring(from, dir, true) }
        function onMeasured(path, text) { if (fx.info && fx.info.file === path) fx.info = Object.assign({}, fx.info, { size: text }) }
    }
    // Lo pegado o soltado en esta carpeta queda elegido, como en el Finder
    Connections {
        target: Files
        function onLanded(dir, made) {
            if (dir !== Files.path) return
            const n = {}; let first = -1
            for (let i = 0; i < Files.count; ++i) { const p = Files.infoAt(i).path; if (made.indexOf(p) >= 0) { n[p] = true; if (first < 0) first = i } }
            if (first >= 0) { win.multi = true; win.picks = n; win.current = first; win.multi = false }
        }
    }
    Connections {
        target: DragTracker
        enabled: win.handoff
        function onMoved(x, y, m) { if (win.drag) win.dragTo(fx.mapFromItem(null, x, y), m) }
        function onDropped(x, y, m) { if (win.drag) win.dragTo(fx.mapFromItem(null, x, y), m); win.handoff = false; win.endDrag() }
        function onCancelled() { win.handoff = false; win.dropItem = null; win.endDrag() }
    }
    // Al llevar lo arrastrado junto al borde de arriba o de abajo, el contenido sigue pasando (como en el Finder), más
    // deprisa cuanto más cerca. Al salir de la vista el icono de origen desaparece: el puntero lo sigue DragTracker.
    property Item edgeView: null
    property real edgeStep: 0
    function edgeLimits(f) { const top = f.originY - f.topMargin; return [top, Math.max(top, f.originY + f.contentHeight + f.bottomMargin - f.height)] }
    function nearEdge(p) {
        const f = fx.scrollerAt(p.x, p.y), zone = 40
        let v = 0
        if (f) {
            const y = f.mapFromItem(fx, p.x, p.y).y, lim = edgeLimits(f)
            if (y < zone && f.contentY > lim[0]) v = -(zone - Math.max(0, y)) / zone
            else if (y > f.height - zone && f.contentY < lim[1]) v = (zone - Math.max(0, f.height - y)) / zone
        }
        edgeView = v !== 0 ? f : null; edgeStep = v
    }
    Timer {
        // Un instante de espera: al pasar de largo por el borde no se mueve nada
        id: edgeWait; interval: 220; running: win.drag !== null && win.edgeStep !== 0 && !fly.running && !back.running
    }
    Timer {
        interval: 16; repeat: true; running: win.drag !== null && win.edgeStep !== 0 && !edgeWait.running && !fly.running && !back.running
        onTriggered: {
            const f = win.edgeView, lim = win.edgeLimits(f), y = Math.max(lim[0], Math.min(lim[1], f.contentY + win.edgeStep * 14))
            if (y === f.contentY) { win.edgeStep = 0; return }
            if (!win.handoff) { win.handoff = true; DragTracker.follow(win) }
            f.contentY = y
            win.dragTo(win.dragPos, win.dragCopy ? Qt.AltModifier : 0)
        }
    }
    function endDrag() {
        if (!drag || handoff) return
        edgeStep = 0
        spring.stop(); blink = false
        if (dropItem && dropHere) fx.dropInside()
        else if (dropItem) fx.flyTo(dropItem); else fx.flyBack()
    }

            component Head: Text { x: 18; opacity: Theme.edge(sideFlick, y, height); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold; height: 30; verticalAlignment: Text.AlignBottom; bottomPadding: 5 }
            // Fila de 32 con símbolo de 18 en el color de énfasis; la elegida, gris neutro (medido en macOS 27)
            component Place: Rectangle {
                id: pl
                opacity: Theme.edge(sideFlick, y, height)
                property string icon
                property string label
                property bool on: false
                property color tint: Theme.accentText
                property string dropPath: ""
                property bool isTrash: false
                property bool ejectable: false    // unidad externa: botón de expulsar a la derecha
                signal ejected()
                property string dot: ""           // etiqueta de color en lugar de símbolo
                signal hit()
                x: 10; width: side.width - 20; radius: 8
                // Una unidad que se conecta o se expulsa: la fila se despliega o se pliega
                property bool out: false
                property bool arrive: false
                property bool born: false
                property real t: !out && (born || !arrive) ? 1 : 0
                Behavior on t { enabled: pl.live; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                property bool live: false
                Component.onCompleted: { live = true; born = true }
                height: Math.round(32 * t); clip: t < 1
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                color: win.dropItem === pl && !win.blink ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                     : on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : phov.pressed ? Qt.rgba(0.5, 0.5, 0.5, 0.14) : Theme.clear
                border.width: win.dropItem === pl ? 1.5 : 0; border.color: Theme.accent
                Icon { visible: pl.dot === ""; x: 10; anchors.verticalCenter: parent.verticalCenter; name: pl.icon; size: 18; color: win.awake ? pl.tint : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                Rectangle { visible: pl.dot !== ""; x: 13; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: pl.dot || "transparent" }
                Text { x: 36; width: parent.width - 42 - (pl.ejectable ? 26 : 0); elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: pl.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
                MouseArea { id: phov; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (m) => { if (m.button === Qt.LeftButton) pl.hit(); else if (pl.ejectable) pl.ejected() } }
                Rectangle {
                    visible: pl.ejectable; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 22; radius: 6; color: ejM.pressed ? Theme.fill : ejM.containsMouse ? Qt.rgba(0.5, 0.5, 0.5, 0.16) : Theme.clear
                    Behavior on color { ColorAnimation { duration: Theme.cPress } }
                    EjectGlyph { anchors.centerIn: parent; width: 11; height: 11; color: Theme.textSecondary }
                    MouseArea { id: ejM; anchors.fill: parent; hoverEnabled: true; onClicked: pl.ejected() }
                }
            }
        // ---- Vista previa (columnas, galería y Vista rápida) ----------------------------------
        component Preview: Item {
            id: pv
            property var info: null
            property bool big: false
            // Datos de la foto (tamaño en píxeles y EXIF) como «Más información» del Finder
            readonly property var meta: pv.info && pv.info.kind === "imagen" ? Files.imageInfo(pv.info.path) : ({})
            readonly property var rows: !pv.info ? [] : [
                [qsTr("Dimensiones"), pv.meta.dimensions], [qsTr("Cámara"), pv.meta.camera], [qsTr("Objetivo"), pv.meta.lens],
                [qsTr("Exposición"), pv.meta.exposure], [qsTr("Fecha de la foto"), pv.meta.taken], [qsTr("Modificado"), pv.info.modified]
            ].filter(r => !!r[1])
            readonly property real infoH: pv.big ? 30 : infoCol.height + 8
            readonly property real roomH: Math.max(0, height - infoH - 8)        // en una ventana baja, el dibujo encoge o se quita: quedaba debajo del texto
            property string was: ""
            onInfoChanged: { const p = pv.info ? pv.info.path || "" : ""; if (p === was) return; was = p; if (!pv.big && !Theme.reduced) prevIn.restart() }
            NumberAnimation { id: prevIn; target: pv; property: "opacity"; from: 0.2; to: 1; duration: Theme.tBase; easing.type: Easing.OutQuad }
            Text { visible: !pv.info; anchors.centerIn: parent; text: qsTr("Selecciona un elemento"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
            Image { id: pim; visible: !!pv.info && pv.info.kind === "imagen" && pv.roomH > 30; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width; height: pv.roomH; fillMode: Image.PreserveAspectFit; asynchronous: true
                    source: visible ? "file://" + pv.info.path : ""; sourceSize: Qt.size(1200, 1200) }
            Rectangle { visible: !!pv.info && (pv.info.kind === "texto" || pv.info.kind === "codigo") && pv.roomH > 30; width: parent.width; height: pv.roomH; radius: 8; color: Theme.tileFill; clip: true
                        Text { anchors.fill: parent; anchors.margins: 10; text: visible && pv.info ? Files.textPreview(pv.info.path, 6000) : ""; color: Theme.textPrimary
                               font.family: Theme.fontMono; font.pixelSize: 11; wrapMode: Text.Wrap; elide: Text.ElideRight } }
            FileGlyph { visible: !!pv.info && pv.info.kind !== "imagen" && pv.info.kind !== "texto" && pv.info.kind !== "codigo" && pv.roomH > 30; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round(Math.min(parent.height * 0.2, (pv.roomH - height) / 2))
                        kind: pv.info ? pv.info.kind : "archivo"; path: pv.info ? pv.info.path || "" : ""; height: Math.round(Math.min(108, pv.roomH)); width: Math.round(height * 128 / 108) }
            Column {
                id: infoCol
                visible: !!pv.info && !pv.big; anchors.bottom: parent.bottom; width: parent.width; spacing: 2
                Text { text: pv.info ? pv.info.name : ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold; width: parent.width; elide: Text.ElideMiddle }
                Text { text: pv.info ? pv.info.mime + (pv.info.isDir ? "" : " · " + pv.info.size) : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                Item { width: 1; height: 6 }
                Text { text: qsTr("Información"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                Repeater {
                    model: pv.rows
                    Row {
                        required property var modelData
                        width: parent.width; spacing: 8
                        Text { id: rk; width: Math.min(100, parent.width * 0.42); text: modelData[0]; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; elide: Text.ElideRight }
                        Text { width: parent.width - rk.width - 8; text: modelData[1]; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11
                               horizontalAlignment: Text.AlignRight; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight }
                    }
                }
            }
        }

    // ---- Barra de herramientas unificada ----------------------------------------------------
    titlebarContent: [
        Row {
            x: win.sideW + 10; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            // Cápsula ‹ › como en el Finder de macOS 27
            Rectangle {
                width: 73; height: Theme.toolH; radius: height / 2; color: Theme.toolFill
                border.width: 1; border.color: Theme.toolRim
                Line { vertical: true; x: 36; y: 9; height: 18 }
                Repeater {
                    model: 2                 // fijo: con el estado dentro de la lista, los botones se rehacían en cada carpeta
                    Item {
                        id: nvB
                        required property int index
                        readonly property bool on: index ? Files.canForward : Files.canBack
                        x: index * 36; width: 36; height: 34
                        Icon { anchors.centerIn: parent; name: nvB.index ? Icons.chevronRight : Icons.chevronLeft; size: 16; color: Theme.textPrimary; opacity: nvB.on ? 1 : 0.38; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        Rectangle { z: -1; anchors.fill: parent; anchors.margins: 3; radius: height / 2; color: nvM.pressed ? Theme.fillPressed : Theme.fillHover; Behavior on color { ColorAnimation { duration: Theme.cPress } } opacity: nvM.containsMouse && nvB.on ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        MouseArea { id: nvM; anchors.fill: parent; hoverEnabled: true; enabled: nvB.on; onClicked: { const fwd = nvB.index === 1; win.go(() => fwd ? Files.forward() : Files.back()) } }
                        Tip { text: nvB.index ? qsTr("Adelante") : qsTr("Atrás") }
                    }
                }
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter; height: ttl.height; width: ttl.width + 8
                TextFade { id: ttl; x: 8; align: Text.AlignLeft; elide: Text.ElideRight; height: implicitHeight
                           text: win.folderName
                           font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold
                           width: Math.max(32, Math.min(implicitWidth, win.width - 2 * win.sh - win.sideW - 81 - 30 - (win.width > 700 ? 280 : 225) - (searchBox.wide ? searchBox.width - 36 : 0))) }
            }
        },
        Row {
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            // Vista (símbolo + ⌃⌄), orden y grupos (símbolo + ⌄), cápsula compartir · etiquetar · ··· y lupa, como el Finder
            component CapBtn: Item {
                id: cb
                property string icon
                property string tip
                property bool on: true
                signal hit()
                width: 37; height: Theme.toolH
                Rectangle { anchors.centerIn: parent; width: 31; height: 28; radius: 14; color: cbm.pressed ? Theme.fillPressed : cbm.containsMouse && cb.on ? Theme.fillHover : Theme.off(Theme.fillHover)
                            Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                Icon { anchors.centerIn: parent; name: cb.icon; size: 17; color: Theme.textPrimary; opacity: cb.on ? 1 : 0.38; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                MouseArea { id: cbm; anchors.fill: parent; hoverEnabled: true; enabled: cb.on; onClicked: cb.hit() }
                Tip { text: cb.tip }
            }
            component MenuBtn: Rectangle {
                id: mb
                property string icon
                property string tip
                property string arrow: "pan-down-symbolic"
                signal hit()
                width: 47; height: Theme.toolH; radius: height / 2; color: mbm.pressed ? Theme.fillPressed : mbm.containsMouse ? Theme.fillHover : Theme.toolFill
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                border.width: 1; border.color: Theme.toolRim
                IconFade { x: 8; anchors.verticalCenter: parent.verticalCenter; name: mb.icon; size: 17; color: Theme.textPrimary }
                Icon { x: 28; anchors.verticalCenter: parent.verticalCenter; name: mb.arrow; size: 12; color: Theme.textPrimary }
                MouseArea { id: mbm; anchors.fill: parent; hoverEnabled: true; onPressed: mb.hit() }
                Tip { text: mb.tip }
            }
            MenuBtn { id: viewBtn
                icon: ({ icons: "view-grid-symbolic", list: "view-list-symbolic", columns: "view-sidebar-symbolic", gallery: "view-gallery-symbolic" })[win.view]
                arrow: "pan-up-down-symbolic"; tip: qsTr("Cambiar la visualización")
                onHit: menu.drop(viewBtn, [{ label: qsTr("Como iconos"), cmd: "icons", checked: win.view === "icons" }, { label: qsTr("Como lista"), cmd: "list", checked: win.view === "list" },
                                           { label: qsTr("Como columnas"), cmd: "columns", checked: win.view === "columns" }, { label: qsTr("Como galería"), cmd: "gallery", checked: win.view === "gallery" }], (c) => win.view = c) }
            MenuBtn { id: groupBtn; visible: win.width > 700; icon: "view-group-symbolic"; tip: qsTr("Agrupar y ordenar"); onHit: menu.drop(groupBtn, win.sortItems, win.sortBy) }
            Rectangle {
                width: capRow.width + 6; height: Theme.toolH; radius: height / 2; color: Theme.toolFill; border.width: 1; border.color: Theme.toolRim
                Row {
                    id: capRow; x: 3
                    CapBtn { id: shareBtn; icon: "share-symbolic"; tip: qsTr("Compartir"); on: !!win.sel; onHit: menu.drop(shareBtn, fx.shareItems(), fx.act, true) }
                    CapBtn { id: tagBtn; icon: "tag-symbolic"; tip: qsTr("Editar etiquetas"); on: win.nPicked > 0; onHit: tagMenu.toggle(tagBtn) }
                    CapBtn { id: moreBtn; icon: "view-more-symbolic"; tip: qsTr("Acciones"); onHit: menu.drop(moreBtn, fx.ctxItems(win.nPicked > 0), fx.act, true) }
                }
            }
            // Búsqueda: lupa redonda que se despliega al pulsarla y se recoge al salir sin texto
            Rectangle {
                id: searchBox
                property bool wide: search.activeFocus || search.text !== ""
                width: wide ? Math.max(120, Math.min(220, win.width - 2 * win.sh - win.sideW - 430)) : Theme.toolH; height: Theme.toolH; radius: height / 2
                color: slupa.containsMouse && !wide ? Theme.fillHover : Theme.toolFill; border.width: 1; border.color: Theme.toolRim; clip: true
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                Behavior on width { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 16; color: searchBox.wide ? Theme.textSecondary : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                FieldInset { on: searchBox.wide; radius: parent.radius; focused: search.activeFocus }   // hundido y anillo de foco, como macOS
                TextInput {
                    cursorDelegate: TextCursor {}
                    id: search
                    x: 32; width: Math.max(0, parent.width - 60); anchors.verticalCenter: parent.verticalCenter
                    text: Files.filter
                    onTextEdited: win.sift(text)
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13
                    selectionColor: Theme.textSelection; selectedTextColor: color; clip: true
                    Keys.onEscapePressed: { Files.filter = ""; fx.forceActiveFocus() }
                    Keys.onDownPressed: { fx.forceActiveFocus(); fx.step(0) }
                    FieldHint { x: 2; opacity: searchBox.wide ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } text: qsTr("Buscar"); color: Theme.textSecondary; font: search.font }
                }
                MouseArea { id: slupa; anchors.fill: parent; hoverEnabled: true; visible: !searchBox.wide; onClicked: search.forceActiveFocus() }
                Item {
                    visible: opacity > 0; opacity: search.text !== "" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    x: parent.width - 27; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter
                    Icon { anchors.centerIn: parent; name: Icons.closeX; size: 11; color: Theme.textSecondary }
                    MouseArea { anchors.fill: parent; onClicked: { Files.filter = ""; fx.forceActiveFocus() } }
                }
            }
        }
    ]

    Item {
        id: fx
        anchors.fill: parent
        focus: true

        // ---- Barra lateral --------------------------------------------------------------------
        Rectangle {
            id: side
            visible: win.sideT > 0.001
            x: win.sideW - win.userSideW
            opacity: Math.min(1, win.sideT * 1.6)
            y: -win.titlebarHeight; width: win.userSideW; height: parent.height + win.titlebarHeight
            // Borde arrastrable (zona de 8 px sobre la línea de 1 px): cambia el ancho; muy estrecho, se pliega
            MouseArea {
                z: 20; anchors.right: parent.right; anchors.rightMargin: -4; width: 8; height: parent.height
                cursorShape: Qt.SplitHCursor; hoverEnabled: true
                property real x0: 0
                property real w0: 0
                onPressed: (m) => { x0 = mapToItem(null, m.x, 0).x; w0 = win.userSideW }
                onPositionChanged: (m) => {
                    if (!pressed) return
                    const w = w0 + mapToItem(null, m.x, 0).x - x0
                    if (w < 110) { win.sidebar = false; win.userSideW = Math.max(160, w0) }
                    else win.userSideW = Math.max(160, Math.min(320, w))
                }
            }
            color: Theme.gg ? "transparent" : Theme.sidebarFill
            SidebarGlass { anchors.fill: parent; active: win.awake; z: -1 }
            Rectangle { visible: !Theme.gg; anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }   // Golden Gate: barra flotante, sin línea
            // Desplazable y recortada por encima de la esquina inferior: nada asoma por la esquina redondeada
            Flickable {
                id: sideFlick
                OverlayScroll { flick: sideFlick }
                y: win.titlebarHeight + 4; width: parent.width; height: parent.height - y - Theme.radiusWindow * 0.6
                clip: true; contentHeight: sideCol.height + 8; boundsBehavior: Flickable.DragAndOvershootBounds
            Column {
                id: sideCol
                width: parent.width
                Place { icon: "document-open-recent-symbolic"; label: qsTr("Recientes"); on: win.recents
                        onHit: { Files.filter = ""; win.recents = true; win.recentList = Quick.recentFiles() } }
                Head { text: qsTr("Favoritos") }
                Repeater {
                    model: win.places
                    Place { icon: modelData.icon; label: modelData.name; on: Files.path === Files.placePath(modelData.key) && !Files.inTrash && !win.recents && win.tagFilter === ""
                            dropPath: Files.placePath(modelData.key)
                            onHit: { win.tagFilter = ""; Files.setTagFilter(""); win.recents = false; win.go(() => Files.place(modelData.key)) } }
                }
                Head { text: qsTr("Ubicaciones") }
                Place { icon: "computer-symbolic"; label: qsTr("BC OS"); on: Files.path === "/" && !win.recents; onHit: { win.recents = false; win.go(() => Files.open("/")) } }
                Keyed { id: kVol; list: Volumes.list; linger: Theme.tSlow }
                Repeater {
                    model: kVol.model
                    Place { required property string k; required out
                            readonly property var modelData: kVol.map[k]
                            arrive: !kVol.quiet
                            icon: modelData.locked ? Icons.lock : win.volumeIcon(modelData.kind)      // cifrado y sin abrir: un candado
                            label: modelData.name; ejectable: modelData.canEject; dropPath: modelData.path
                            on: modelData.path !== "" && !win.recents && !Files.inTrash && (Files.path === modelData.path || Files.path.startsWith(modelData.path + "/"))
                            onHit: { win.recents = false; win.tagFilter = ""; Files.setTagFilter(""); Volumes.open(modelData.id) }
                            onEjected: win.ejectVolume(modelData) }
                }
                Place { icon: Icons.trash; label: qsTr("Papelera"); on: Files.inTrash && !win.recents; onHit: { win.recents = false; win.go(() => Files.openTrash()) } isTrash: true }
                Head { text: qsTr("Etiquetas") }
                Repeater {
                    model: ["rojo", "naranja", "amarillo", "verde", "azul", "morado", "gris"]
                    Place { required property string modelData
                            dot: win.tagColors[modelData]; label: win.tagLabel(modelData); on: win.tagFilter === modelData
                            onHit: { win.recents = false; win.tagFilter = win.tagFilter === modelData ? "" : modelData; Files.setTagFilter(win.tagFilter) } }
                }
            }
            }
        }

        // ---- Contenido ----------------------------------------------------------------------
        Item {
            id: body
            x: win.sideW; width: parent.width - win.sideW; height: parent.height
            // Pestañas (macOS 27): cápsula de 28 a todo el ancho con la activa resaltada y «+» redondo; entra deslizándose
            Item {
                id: tabBar
                readonly property bool on: win.tabs.length > 1 || win.tabStrip
                property real t: on ? 1 : 0
                Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                visible: t > 0.01; clip: t < 1; opacity: t
                width: parent.width; height: Math.round(36 * t)
                Rectangle {
                    id: tabCap
                    x: 8; y: 2; width: parent.width - 8 - 8 - 28 - 5; height: 28; radius: 14; color: Theme.toolFill; border.width: 1; border.color: Theme.toolRim
                    property real n: Math.max(1, win.tabs.length)      // la pestaña nueva entra por la derecha y las demás le hacen sitio
                    Behavior on n { enabled: tabBar.t === 1; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                    readonly property real each: (width - 4) / n
                    // La que se cierra deja un hueco que se va cerrando: las de su derecha llegan desde donde estaban
                    property int gapAt: 0
                    property real gap: 0
                    property bool lead: false          // la elegida estaba a la derecha de la que se cierra
                    function close(i, was) { gapAt = i; lead = i < was; pill.hop = !lead; if (!Theme.reduced) gapOut.restart() }
                    NumberAnimation { id: gapOut; target: tabCap; property: "gap"; from: 1; to: 0; duration: Theme.tSlow; easing: Theme.springSmooth; onFinished: pill.hop = true }
                    clip: true
                    Rectangle { id: pill; visible: opacity > 0; opacity: win.tabs.length > 1 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                property bool hop: true; property real at: win.tab; x: 2 + (at + (tabCap.lead ? tabCap.gap : 0)) * tabCap.each; y: 2; width: tabCap.each; height: 24; radius: 12
                                color: Theme.tone(Qt.rgba(1, 1, 1, 0.13), "white"); border.width: Theme.dark ? 0 : 1; border.color: Qt.rgba(0, 0, 0, 0.06)
                                Behavior on at { enabled: pill.hop; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
                    Repeater {
                        model: win.tabs.length
                        Item {
                            required property int index
                            readonly property string modelData: win.tabs[index] || ""
                            x: 2 + (index + (index >= tabCap.gapAt ? tabCap.gap : 0)) * tabCap.each; y: 2; width: tabCap.each; height: 24
                            Text { anchors.centerIn: parent; text: win.recents && index === win.tab ? qsTr("Recientes") : modelData === Files.placePath("home") ? qsTr("Inicio") : modelData.split("/").pop() || "BC OS"
                                   color: index === win.tab ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                                   width: Math.min(implicitWidth, parent.width - 52); elide: Text.ElideMiddle }
                            MouseArea { id: tabHov; anchors.fill: parent; hoverEnabled: true; onClicked: win.goTab(index) }
                            Rectangle { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; visible: opacity > 0; opacity: win.tabs.length > 1 && (tabHov.containsMouse || txm.containsMouse) ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                        color: txm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                                        Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                        Icon { anchors.centerIn: parent; name: Icons.closeX; size: 9; color: Theme.textSecondary }
                                        MouseArea { id: txm; anchors.fill: parent; hoverEnabled: true; onClicked: win.closeTab(index) } }
                        }
                    }
                }
                Rectangle {
                    x: parent.width - 36; y: 2; width: 28; height: 28; radius: 14; color: addTab.pressed ? Theme.fillPressed : addTab.containsMouse ? Theme.fillHover : Theme.toolFill
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    border.width: 1; border.color: Theme.toolRim
                    Icon { anchors.centerIn: parent; name: "list-add-symbolic"; size: 14; color: Theme.textPrimary }
                    MouseArea { id: addTab; anchors.fill: parent; hoverEnabled: true; onClicked: win.newTab() }
                }
            }
            // Ámbito de búsqueda
            Row {
                id: scope
                // Accesorio de la barra: baja al empezar a buscar y se recoge al vaciar el campo
                property real t: Files.filter !== "" ? 1 : 0
                Behavior on t { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                visible: t > 0.01; opacity: t; clip: t < 1
                y: tabBar.height; x: 12; height: Math.round(32 * t); spacing: 8
                Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar en:"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Repeater {
                    model: [ { all: true }, { all: false } ]
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.ceil(st.implicitWidth) + 16; height: 22; radius: 11; color: win.searchAll === modelData.all ? Theme.accent : Theme.tileFill
                        Behavior on color { ColorAnimation { duration: Theme.cFast } }
                        Text { id: st; anchors.centerIn: parent; text: modelData.all ? qsTr("Todo Inicio") : qsTr("«%1»").arg(Files.path === Files.placePath("home") ? qsTr("Inicio") : Files.path.split("/").pop() || "/"); color: win.searchAll === modelData.all ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 12 }
                        MouseArea { anchors.fill: parent; onClicked: { if (modelData.all) Quick.searchFiles(Files.filter); else win.recents = false; win.searchAll = modelData.all } }
                    }
                }
            }
            Item {
                id: area
                y: tabBar.height + scope.height; width: parent.width - Math.round(pane.width * win.paneT); height: parent.height - y - bottomBars.height
                clip: true
                // Al entrar en una carpeta el contenido nuevo llega con un zoom de acercamiento; al volver atrás o subir,
                // con uno de alejamiento (como el Finder). Solo opacidad y escala: barato también sin GPU.
                property string lastPath: Files.path
                Connections {
                    target: Files
                    function onPathChanged() {
                        if (Files.path === area.lastPath) return      // la misma carpeta, que ha cambiado: sin zoom
                        const deeper = Files.path.indexOf(area.lastPath + "/") === 0
                        area.lastPath = Files.path
                        if (Theme.reduced) return
                        back0.stop()
                        if (win.live === "columns" && deeper) { colIn.restart(); return }        // en columnas no hay zoom: llega una columna más
                        areaZoom.scaled = win.live !== "columns"
                        areaZoom.from = !areaZoom.scaled ? 1 : deeper ? 0.955 : 1.035; areaZoom.restart()
                    }
                }
                property real z0: 1
                ParallelAnimation {
                    id: areaZoom
                    property real from: 0.955
                    property bool scaled: true
                    NumberAnimation { target: area; property: "z0"; from: areaZoom.from; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth }
                    NumberAnimation { target: area; property: "opacity"; from: 0; to: 1; duration: Theme.tBase; easing.type: Easing.OutQuad }
                }
                transform: Scale { origin.x: area.width / 2; origin.y: area.height / 3; xScale: area.z0; yScale: area.z0 }
                SequentialAnimation {
                    id: areaOut
                    property var f: null
                    function after(g) { if (!running) { g(); return } const was = f; f = () => { if (was) was(); g() } }       // en cuanto se haya cambiado de carpeta
                    NumberAnimation { target: area; property: "opacity"; to: 0; duration: Theme.tPress * 0.8 }
                    ScriptAction { script: { const f = areaOut.f; areaOut.f = null; if (f) f(); if (!areaZoom.running) back0.restart() } }     // no se pudo abrir: vuelve lo de antes
                }
                NumberAnimation { id: back0; target: area; property: "opacity"; to: 1; duration: Theme.tBase }
                Item {
                id: views
                anchors.fill: parent

                // Iconos
                GridView {
                    id: grid
                    OverlayScroll { flick: grid }
                    EdgeFade { flick: grid; visible: grid.visible }
                    visible: win.drawn === "icons"
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; topMargin: 10; bottomMargin: 10
                    cellWidth: Math.max(104, Math.floor(width / Math.max(1, Math.floor(width / 112)))); cellHeight: 118
                    model: win.live === "icons" ? Files : null; boundsBehavior: Flickable.DragAndOvershootBounds; reuseItems: true
                    // Algo creado, borrado u ordenado de otra manera: entra, se apaga o se desliza a su sitio
                    add: Transition { NumberAnimation { property: "fade"; from: 0; to: 1; duration: Theme.tSlow; easing.type: Easing.OutQuad } }
                    remove: Transition { NumberAnimation { property: "fade"; to: 0; duration: Theme.tPress } }
                    move: Transition { NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "fade"; to: 1; duration: Theme.tFast } }
                    displaced: Transition { NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "fade"; to: 1; duration: Theme.tFast } }
                    delegate: Item {
                        id: cell
                        required property int index
                        required property string name
                        required property string kind
                        required property var tags
                        required property string filePath
                        width: grid.cellWidth; height: grid.cellHeight
                        readonly property bool isFolder: cell.kind === "carpeta"
                        readonly property bool on: win.picks[cell.filePath] === true
                        readonly property string dropPath: isFolder ? cell.filePath : ""
                        // El elemento que se arrastra se queda atenuado en su sitio (como en el Finder)
                        property real fade: 1
                        GridView.onReused: fade = 1
                        property real held: win.movedPath === cell.filePath ? 0 : win.drag && win.drag.path === cell.filePath ? 0.45 : 1
                        Behavior on held { NumberAnimation { duration: Theme.tFast } }
                        opacity: fade * held * (cell.name[0] === "." ? 0.55 : 1)
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 76; height: 72; radius: 8
                                    color: win.dropItem === cell && !win.blink ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) : cell.on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : Theme.clear
                                    Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                    border.width: win.dropItem === cell && !win.blink ? 1.5 : 0; border.color: Theme.accent }
                        FileGlyph { visible: cell.kind !== "imagen" || thumb.opacity < 1; opacity: cell.kind !== "imagen" ? 1 : 1 - thumb.opacity; kind: cell.kind; path: cell.filePath; anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 64; height: 64 }
                        // Miniatura de las imágenes (como Finder), con borde blanco fino y sombra
                        Rectangle { visible: opacity > 0; opacity: thumb.opacity; anchors.centerIn: thumb; width: thumb.paintedWidth + 4; height: thumb.paintedHeight + 4; color: "white"; radius: 2
                                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.15) }
                        Image { id: thumb; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.horizontalCenter: parent.horizontalCenter; y: 9; width: 64; height: 58
                                fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize: Qt.size(64, 58)
                                source: cell.kind === "imagen" ? Quick.mini(cell.filePath, "encaja") : "" }
                        DeskLabel { id: nm; anchors.horizontalCenter: parent.horizontalCenter; y: 78; maxW: grid.cellWidth - 8; pixelSize: 12; text: cell.name; selected: cell.on; plain: true; fill: Theme.accent; visible: rename.path !== cell.filePath || rename.opacity < 1 }
                        Row { visible: cell.tags.length > 0; anchors.horizontalCenter: parent.horizontalCenter; y: 68; spacing: -3
                              Repeater { model: cell.tags; Rectangle { required property string modelData; width: 9; height: 9; radius: 4.5; color: win.tagColors[modelData] || "gray"; border.width: 1; border.color: Theme.windowBg } } }
                        MouseArea {
                            id: cma
                            anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                            property point press
                            property bool finger: false      // con ratón, mover un elemento lo arrastra a él (deprisa, la vista se lo quedaba y se desplazaba)
                            preventStealing: !finger || win.drag !== null
                            onPressed: (m) => { finger = m.source === Qt.MouseEventSynthesizedByQt; press = Qt.point(m.x, m.y) }
                            onPositionChanged: (m) => {
                                if (!(m.buttons & Qt.LeftButton)) return
                                if (!win.drag && Math.hypot(m.x - press.x, m.y - press.y) > 6) { if (!cell.on) win.pick(cell.index, 0); win.beginDrag(cell.filePath, cell.name, cell.kind, cma, press.x, press.y) }
                                if (win.drag) win.moveDrag(cma, m.x, m.y, m.modifiers)
                            }
                            onReleased: (m) => { if (win.drag) win.dragCopy = (m.modifiers & (Qt.AltModifier | Qt.ControlModifier)) !== 0; win.endDrag() }
                            onCanceled: win.endDrag()
                            onClicked: (m) => { if (m.button !== Qt.RightButton || !cell.on) win.pick(cell.index, m.modifiers); if (m.button === Qt.RightButton) { const p = mapToItem(fx, m.x, m.y); fx.showMenu(p.x, p.y, true) } }
                            onDoubleClicked: win.activate(cell.index)
                        }
                    }
                }
                // Lista: cabecera de 28 con columnas que ordenan y se redimensionan; filas de 20 alternas metidas 10
                Item {
                    visible: win.drawn === "list"
                    anchors.fill: parent
                    Item {
                        id: hdr; x: 10; width: parent.width - 20; height: 28
                        onWidthChanged: win.hdrW = width
                        Repeater {
                            model: [ { t: qsTr("Nombre"), k: "nombre" }, { t: qsTr("Fecha de modificación"), k: "fecha" }, { t: qsTr("Tamaño"), k: "tamano" }, { t: qsTr("Clase"), k: "clase" } ]
                            Item {
                                id: hc
                                required property var modelData; required property int index
                                readonly property bool on: Files.sortKey === modelData.k
                                x: { let s = 0; for (let i = 0; i < index; ++i) s += win.colW[i]; return s }
                                width: win.colW[index]; height: 28; visible: width > 0; clip: true
                                TextFade { align: Text.AlignLeft; x: hc.index ? 7 : 45; width: parent.width - x - (hc.on ? 20 : 4); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                                       text: hc.modelData.t; color: hc.on ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: hc.on ? Font.Bold : Font.Medium }
                                Icon { visible: opacity > 0; opacity: hc.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } Behavior on rotation { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                                       anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; name: "pan-down-symbolic"; size: 12; color: Theme.textPrimary
                                       rotation: Files.sortDesc ? 0 : 180 }
                                MouseArea { anchors.fill: parent; onClicked: win.sortBy(hc.modelData.k) }
                                Line { visible: hc.index > 0; vertical: true; y: 6; height: 16 }
                                MouseArea {      // separador: cambia el ancho de su columna
                                    visible: hc.index > 0; x: -4; width: 9; height: parent.height; cursorShape: Qt.SplitHCursor; hoverEnabled: true; preventStealing: true
                                    property real x0; property real w0
                                    readonly property string prop: ["", "wDate", "wSize", "wClass"][hc.index]
                                    onPressed: (m) => { x0 = mapToItem(hdr, m.x, 0).x; w0 = win[prop] }
                                    onPositionChanged: (m) => { if (pressed) win[prop] = Math.max(64, Math.min(320, w0 - (mapToItem(hdr, m.x, 0).x - x0))) }
                                }
                            }
                        }
                    }
                    Line { y: 28; width: parent.width }
                    ListView {
                        id: list
                        OverlayScroll { flick: list }
                        EdgeFade { flick: list }
                        y: 29; x: 10; width: parent.width - 20; height: parent.height - 29; clip: true; topMargin: 5; bottomMargin: 5
                        model: win.live === "list" ? Files : null; boundsBehavior: Flickable.DragAndOvershootBounds; reuseItems: true
                        add: Transition { enabled: !win.calm; NumberAnimation { property: "fade"; from: 0; to: 1; duration: Theme.tSlow; easing.type: Easing.OutQuad } }
                        remove: Transition { enabled: !win.calm; NumberAnimation { property: "fade"; to: 0; duration: Theme.tPress } }
                        move: Transition { enabled: !win.calm; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "fade"; to: 1; duration: Theme.tFast } }
                        displaced: Transition { enabled: !win.calm; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "fade"; to: 1; duration: Theme.tFast } }
                        // Filas alternas fijas, como el Finder: al borrar u ordenar se deslizan los archivos, no las franjas
                        Item {
                            parent: list.contentItem; z: -2; visible: !Files.groups; width: list.width
                            y: Math.floor(list.contentY / 40) * 40
                            Repeater {
                                model: Files.groups ? 0 : Math.max(0, Math.ceil(list.height / 40) + 2)
                                Rectangle { required property int index
                                            y: 20 + index * 40; width: list.width; height: 20; radius: 6; color: Theme.tone(Qt.rgba(1, 1, 1, 0.055), Qt.rgba(0, 0, 0, 0.04))
                                            visible: parent.y + y >= list.originY && parent.y + y < list.originY + list.contentHeight - 10 }
                            }
                        }
                        section.property: Files.groups ? "section" : ""
                        section.delegate: Item { required property string section; width: list.width; height: 30
                                                 Text { x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; text: parent.section; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold } }
                        delegate: Column {
                            id: lr
                            readonly property Item row: frow
                            required property int index
                            required property string name
                            required property string kind
                            required property string sizeText
                            required property string modifiedText
                            required property string mime
                            required property var tags
                            required property string filePath
                            readonly property string dropPath: kind === "carpeta" ? filePath : ""
                            readonly property bool open: kind === "carpeta" && win.expanded[filePath] === true
                            readonly property bool on: win.picks[filePath] === true
                            width: list.width
                            property real fade: 1
                            ListView.onReused: fade = 1
                            opacity: fade * (win.movedPath === lr.filePath ? 0 : win.drag && win.drag.path === lr.filePath ? 0.45 : lr.name[0] === "." ? 0.55 : 1)
                            FileRow {
                                id: frow
                                host: win; width: list.width; name: lr.name; kind: lr.kind; path: lr.filePath; when: lr.modifiedText; size: lr.sizeText; mime: lr.mime; tags: lr.tags
                                selected: lr.on; open: lr.open; dropHere: win.dropItem === lr && !win.blink; odd: Files.groups && Math.round(lr.y / 20) % 2 === 1
                                onToggle: win.toggleExpand(lr.filePath)
                                MouseArea { id: lma; anchors.fill: parent; z: -1; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            property point press
                                            property bool finger: false      // con ratón, mover un elemento lo arrastra a él (deprisa, la vista se lo quedaba y se desplazaba)
                            preventStealing: !finger || win.drag !== null
                                            onPressed: (m) => { finger = m.source === Qt.MouseEventSynthesizedByQt; press = Qt.point(m.x, m.y) }
                                            onPositionChanged: (m) => {
                                                if (!(m.buttons & Qt.LeftButton)) return
                                                if (!win.drag && Math.hypot(m.x - press.x, m.y - press.y) > 6) { if (!lr.on) win.pick(lr.index, 0); win.beginDrag(lr.filePath, lr.name, lr.kind, lma, press.x, press.y) }
                                                if (win.drag) win.moveDrag(lma, m.x, m.y, m.modifiers)
                                            }
                                            onReleased: (m) => { if (win.drag) win.dragCopy = (m.modifiers & (Qt.AltModifier | Qt.ControlModifier)) !== 0; win.endDrag() }
                                            onCanceled: win.endDrag()
                                            onClicked: (m) => { if (m.button !== Qt.RightButton || !lr.on) win.pick(lr.index, m.modifiers); if (m.button === Qt.RightButton) { const p = mapToItem(fx, m.x, m.y); fx.showMenu(p.x, p.y, true) } }
                                            onDoubleClicked: win.activate(lr.index) }
                            }
                            Item {        // las filas de dentro se despliegan y se pliegan
                                id: kids
                                property real t: lr.open ? 1 : 0
                                Behavior on t { enabled: frow.seen === lr.filePath; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                                width: list.width; height: Math.round(kidsL.height * t); visible: t > 0; opacity: t; clip: t < 1
                            Loader {
                                id: kidsL
                                active: lr.open || kids.t > 0
                                sourceComponent: Component { FilesTreeRows { host: win; path: lr.filePath; rowWidth: list.width; base: lr.y + 20 } }
                            }
                            }
                        }
                    }
                }
                // Columnas como el Finder: todas las carpetas de la ruta + la actual + vista previa; al entrar en una
                // carpeta la vista se desliza suavemente hasta la columna nueva (antes, como mucho 3 y de golpe)
                Flickable {
                    id: colFlick
                    visible: win.drawn === "columns"
                    anchors.fill: parent
                    clip: true
                    contentWidth: colRow.width; contentHeight: height
                    flickableDirection: Flickable.HorizontalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    function toEnd() { colScroll.to = Math.max(0, contentWidth - width); colScroll.restart() }
                    onContentWidthChanged: toEnd()
                    onWidthChanged: contentX = Math.max(0, contentWidth - width)
                    NumberAnimation { id: colScroll; target: colFlick; property: "contentX"; duration: Theme.tSlow; easing: Theme.springSmooth }
                Row {
                    id: colRow
                    height: colFlick.height
                    readonly property var anc: win.live !== "columns" ? [] : Files.crumbs.slice(Math.max(0, Files.crumbs.length - 12), Files.crumbs.length - 1)
                    Keyed { id: kCol; list: colRow.anc; key: "path" }        // las columnas que ya estaban se quedan como están
                    Repeater {
                        model: kCol.model
                        Rectangle {
                            id: colItem
                            required property string k
                            readonly property var modelData: kCol.map[k]
                            width: 230; height: parent.height; color: "transparent"
                            Line { vertical: true; x: parent.width - 1; height: parent.height }
                            FileModel { id: cm; showHidden: Files.showHidden; Component.onCompleted: open(colItem.modelData.path) }
                            ListView {
                                id: colList
                                EdgeFade { flick: colList }
                                anchors.fill: parent; anchors.margins: 4; clip: true; model: cm; reuseItems: true
                                delegate: Rectangle {
                                    required property string name
                                    required property string filePath
                                    required property string kind
                                    required property bool isDir
                                    readonly property bool onPath: (Files.path + "/").indexOf(filePath + "/") === 0
                                    width: ListView.view.width; height: 22; radius: 6; color: onPath ? Theme.tileFill : Theme.clear
                                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                    FileGlyph { x: 4; anchors.verticalCenter: parent.verticalCenter; kind: parent.kind; path: parent.filePath; width: 16; height: 14 }
                                    Text { x: 26; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 44; text: parent.name; elide: Text.ElideMiddle; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                    Text { visible: parent.isDir; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "›"; color: Theme.textSecondary; font.pixelSize: 14 }
                                    MouseArea { anchors.fill: parent; onClicked: parent.isDir ? Files.open(parent.filePath) : Quick.open(parent.filePath) }
                                }
                            }
                        }
                    }
                    Rectangle {
                        width: 230; height: parent.height; color: "transparent"
                        Line { vertical: true; x: parent.width - 1; height: parent.height }
                        NumberAnimation { id: colIn; target: colNow; property: "opacity"; from: 0; to: 1; duration: Theme.tSlow; easing.type: Easing.OutQuad }
                        ListView {
                            id: colNow
                            EdgeFade { flick: colNow }
                            anchors.fill: parent; anchors.margins: 4; clip: true; model: win.live === "columns" ? Files : null; reuseItems: true
                            delegate: Rectangle {
                                required property int index
                                required property string filePath
                                readonly property bool editing: rename.path === filePath
                                required property string name
                                required property string kind
                                required property bool isDir
                                width: ListView.view.width; height: 22; radius: 6; color: win.current !== index ? Theme.off(Theme.accent) : editing ? Theme.tileFill : Theme.accent
                                Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                FileGlyph { x: 4; anchors.verticalCenter: parent.verticalCenter; kind: parent.kind; path: parent.name; width: 16; height: 14 }
                                Text { x: 26; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 44; visible: !parent.editing; text: parent.name; elide: Text.ElideMiddle; color: win.current === parent.index ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                Text { visible: parent.isDir; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "›"; color: win.current === parent.index ? "white" : Theme.textSecondary; font.pixelSize: 14 }
                                MouseArea { anchors.fill: parent; onClicked: (m) => win.pick(parent.index, 0); onDoubleClicked: Files.activate(parent.index) }
                            }
                        }
                    }
                    Item {
                        width: Math.max(Math.min(260, Math.max(200, colFlick.width - 230)), colFlick.width - 230 - colRow.anc.length * 230); height: parent.height
                        Preview { anchors.fill: parent; anchors.margins: 16; info: win.live === "columns" ? win.sel : null }
                    }
                }
                }
                // Galería: vista previa grande y tira de miniaturas
                Item {
                    visible: win.drawn === "gallery"
                    anchors.fill: parent
                    // Al cambiar de archivo, la vista previa entra con un fundido y un leve desplazamiento en el sentido del avance
                    Preview {
                        id: galPrev
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: strip.top; anchors.margins: 16; info: win.live === "gallery" ? win.sel : null; big: true
                        property int last: -1
                        property real dx: 0
                        transform: Translate { x: galPrev.dx }
                        Connections {
                            target: win
                            function onCurrentChanged() {
                                if (win.live !== "gallery" || Theme.reduced) return
                                galPrev.dx = (win.current >= galPrev.last ? 18 : -18); galPrev.last = win.current
                                galIn.restart()
                            }
                        }
                        ParallelAnimation {
                            id: galIn
                            NumberAnimation { target: galPrev; property: "opacity"; from: 0.35; to: 1; duration: Theme.tBase; easing: Theme.springSmooth }
                            NumberAnimation { target: galPrev; property: "dx"; to: 0; duration: Theme.tSlow; easing: Theme.springSmooth }
                        }
                    }
                    // Tira de miniaturas: la seleccionada se centra deslizándose y crece un poco, con anillo de resalte
                    ListView {
                        id: strip
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 8; width: parent.width; height: 88; leftMargin: 10; rightMargin: 10
                        orientation: ListView.Horizontal; spacing: 8; clip: true; model: win.live === "gallery" ? Files : null; reuseItems: true
                        currentIndex: win.current
                        preferredHighlightBegin: width / 2 - 38; preferredHighlightEnd: width / 2 + 38
                        highlightRangeMode: ListView.ApplyRange; highlightMoveDuration: Theme.tSlow; highlightFollowsCurrentItem: true
                        delegate: Rectangle {
                            required property int index
                            required property string kind
                            required property string filePath
                            readonly property bool on: win.current === index
                            y: 8; width: 72; height: 72; radius: 8; color: Theme.tileFill
                            scale: on ? 1.1 : 1
                            Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                            border.width: 2.5; border.color: on ? Theme.accent : Theme.off(Theme.accent)
                            Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
                            Image { opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                    anchors.fill: parent; anchors.margins: 4; visible: parent.kind === "imagen"; source: visible ? Quick.mini(parent.filePath) : ""
                                    sourceSize: Qt.size(72, 72); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                            FileGlyph { anchors.centerIn: parent; visible: parent.kind !== "imagen"; kind: parent.kind; path: parent.filePath; width: 48; height: 40 }
                            MouseArea { anchors.fill: parent; onClicked: { win.current = parent.index; fx.forceActiveFocus() } onDoubleClicked: win.activate(parent.index) }
                        }
                    }
                }
                // Recientes como en macOS: iconos agrupados por fecha (Hoy, Ayer, Últimos 7 días…)
                Flickable {
                    id: recentView
                    OverlayScroll { flick: recentView }
                    EdgeFade { flick: recentView; visible: recentView.visible }
                    visible: win.drawn === "recents"
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; topMargin: 14; bottomMargin: 14; clip: true
                    contentHeight: recentCol.height; boundsBehavior: Flickable.DragAndOvershootBounds
                    readonly property int cellW: Math.max(104, Math.floor(width / Math.max(1, Math.floor(width / 112))))
                    readonly property int perRow: Math.max(1, Math.floor(width / cellW))
                    readonly property var groups: {
                        const g = []
                        for (const r of win.lately) { if (!g.length || g[g.length - 1].t !== r.group) g.push({ t: r.group, items: [] }); g[g.length - 1].items.push(r) }
                        return g
                    }
                    // El de al lado (±1) o el de la fila de arriba o de abajo (±perRow), aunque sea de otro grupo
                    function beside(at, d) {
                        if (Math.abs(d) < 2) return at + d
                        const rows = []; let n = 0
                        for (const g of groups) { for (let i = 0; i < g.items.length; i += perRow) rows.push([n + i, Math.min(perRow, g.items.length - i)]); n += g.items.length }
                        const r = rows.findIndex(x => at >= x[0] && at < x[0] + x[1]), to = rows[Math.max(0, Math.min(rows.length - 1, r + (d > 0 ? 1 : -1)))]
                        return to[0] + Math.min(at - rows[r][0], to[1] - 1)
                    }
                    property var cells: ({})
                    function reveal(p) {
                        const it = cells[p]; if (!it) return
                        const y = it.mapToItem(recentCol, 0, 0).y, m = 24
                        if (y < contentY + m) glide.goTo(recentView, Math.max(-topMargin, y - m)); else if (y + it.height > contentY + height - m) glide.goTo(recentView, Math.min(contentHeight + bottomMargin - height, y + it.height - height + m))
                    }
                    Column {
                        id: recentCol; width: recentView.width
                        Item { visible: win.lately.length === 0; width: parent.width; height: Math.max(200, recentView.height - 40)
                               EmptyState { anchors.centerIn: parent; shown: win.lately.length === 0; icon: "document-open-recent-symbolic"; title: qsTr("No hay archivos recientes"); note: qsTr("Aquí aparecerá lo último que abras o cambies.") } }
                        Keyed { id: kGr; list: recentView.groups; key: "t"; linger: Theme.tSlow }
                        Repeater {
                            model: kGr.model
                            Item {        // un grupo que se queda vacío se pliega
                                id: gr
                                required property string k
                                required property bool out
                                property bool born: kGr.quiet
                                Component.onCompleted: born = true
                                property real t: born && !out ? 1 : 0
                                Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                                width: recentCol.width; height: Math.round(grp.height * t); opacity: t; clip: t < 1
                                Column {
                                    id: grp; width: parent.width; spacing: 4
                                    Text { text: gr.k; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold; topPadding: 6 }
                                    Line { width: parent.width; color: Theme.separator }
                                    Keyed { id: kIt; list: kGr.map[gr.k].items; key: "path"; linger: Theme.tSlow }
                                    Flow {
                                        width: parent.width; bottomPadding: 6
                                        Repeater {
                                            model: kIt.model
                                            // Como en la vista de iconos; el que se quita se encoge y los demás ocupan su sitio
                                            Item {
                                                id: rc
                                                required property string k
                                                required property bool out
                                                readonly property var md: kIt.map[k]
                                                readonly property bool pic: md.kind === "imagen"
                                                property bool born: kIt.quiet
                                                Component.onCompleted: { born = true; recentView.cells[k] = rc }
                                                Component.onDestruction: if (recentView.cells[k] === rc) delete recentView.cells[k]
                                                property real t: born && !out ? 1 : 0
                                                Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                                                property real held: win.drag && win.drag.path === k ? 0.45 : 1
                                                Behavior on held { NumberAnimation { duration: Theme.tFast } }
                                                width: Math.round(recentView.cellW * t); height: 118; opacity: Math.max(0, 2 * t - 1) * held
                                                Item {
                                                    width: recentView.cellW; height: parent.height; scale: 0.8 + 0.2 * rc.t
                                                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 76; height: 72; radius: 8
                                                                color: rma.on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : Theme.clear; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                                                    FileGlyph { visible: !rc.pic || thumb.opacity < 1; opacity: rc.pic ? 1 - thumb.opacity : 1; kind: rc.md.kind; path: rc.md.path; anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 64; height: 64 }
                                                    Rectangle { visible: opacity > 0; opacity: thumb.opacity; anchors.centerIn: thumb; width: thumb.paintedWidth + 4; height: thumb.paintedHeight + 4; color: "white"; radius: 2
                                                                border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.15) }
                                                    Image { id: thumb; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.horizontalCenter: parent.horizontalCenter; y: 9; width: 64; height: 58
                                                            fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize: Qt.size(64, 58); source: rc.pic ? Quick.mini(rc.k, "encaja") : "" }
                                                    DeskLabel { anchors.horizontalCenter: parent.horizontalCenter; y: 78; maxW: recentView.cellW - 8; pixelSize: 12; text: rc.md.name; selected: rma.on; plain: true; fill: Theme.accent }
                                                }
                                                FlatArea { id: rma; anchors.fill: parent; file: rc.md }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                // Resultados de búsqueda en toda la carpeta personal
                FluidList {
                    id: found
                    EdgeFade { flick: found; visible: found.visible }
                    visible: win.drawn === "search"
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; topMargin: 10; bottomMargin: 10; clip: true
                    list: win.hits; key: "path"
                    delegate: Rectangle {
                        id: fr
                        required property string k
                        readonly property var md: ListView.view.map[k]
                        readonly property color ink: frm.on ? "white" : Theme.textPrimary
                        width: ListView.view.width; height: 28; radius: 6
                        color: frm.on ? Theme.accent : Theme.off(Theme.accent)
                        Behavior on color { ColorAnimation { duration: Theme.cPress } }
                        FileGlyph { x: 8; anchors.verticalCenter: parent.verticalCenter; kind: fr.md.kind; path: fr.md.path; width: 18; height: 18 }
                        Text { x: 34; anchors.verticalCenter: parent.verticalCenter; text: fr.md.name; color: fr.ink; font.family: Theme.fontFamily; font.pixelSize: 13; width: parent.width * 0.58 - 34; elide: Text.ElideMiddle }
                        Text { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: fr.md.parent; color: frm.on ? Qt.rgba(1, 1, 1, 0.85) : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; width: parent.width * 0.4; horizontalAlignment: Text.AlignRight; elide: Text.ElideMiddle }
                        FlatArea { id: frm; anchors.fill: parent; file: fr.md }
                    }
                }
                EmptyState {
                    id: hollow
                    readonly property bool sifted: Files.filter !== "" || win.tagFilter !== ""
                    readonly property string dir: Files.path
                    // Buscando en todo Inicio: solo cuando ya se ha mirado (Quick.fileQuery), para que no asome entre letra y letra
                    readonly property bool wide: win.drawn === "search"
                    readonly property string asked: Files.filter.trim()
                    shown: wide ? win.searchAll && win.hits.length === 0 && (asked.length < 2 || Quick.fileQuery === asked) : Files.count === 0 && win.live !== ""
                    anchors.centerIn: parent
                    icon: wide ? Icons.search : !Files.available ? "dialog-warning-symbolic" : win.tagFilter !== "" ? "tag-symbolic" : hollow.sifted ? Icons.search : Files.inTrash ? "user-trash-symbolic"
                        : hollow.dir === Files.placePath("downloads") ? "folder-download-symbolic" : hollow.dir === Files.placePath("music") ? "folder-music-symbolic"
                        : hollow.dir === Files.placePath("videos") ? "folder-videos-symbolic" : hollow.dir === Files.placePath("pictures") ? "folder-pictures-symbolic" : "folder-symbolic"
                    title: wide ? (asked.length < 2 ? qsTr("Escribe dos letras o más") : qsTr("Sin resultados")) : !Files.available ? qsTr("La carpeta no existe o no se puede leer") : hollow.sifted ? qsTr("Sin resultados") : Files.inTrash ? qsTr("La papelera está vacía") : qsTr("Carpeta vacía")
                    note: wide ? qsTr("Se busca en los nombres de todo lo que hay en Inicio.") : !Files.available || hollow.sifted || Files.inTrash ? "" : qsTr("Arrastra archivos aquí para guardarlos.")
                }
                }
                MouseArea {
                    z: -1; anchors.fill: parent; acceptedButtons: Qt.RightButton | Qt.LeftButton
                    onClicked: (m) => { win.current = -1; win.picks = ({}); win.subSel = ""; fx.forceActiveFocus(); if (m.button === Qt.RightButton) { const p = mapToItem(fx, m.x, m.y); fx.showMenu(p.x, p.y, false) } }
                }
            }
            Rectangle {
                id: pane
                visible: win.paneT > 0; opacity: win.paneT
                x: area.width; y: area.y; width: Math.round(Math.min(300, Math.max(220, body.width * 0.3))); height: area.height
                color: "transparent"
                Line { vertical: true; height: parent.height }
                Preview { anchors.fill: parent; anchors.margins: 16; anchors.leftMargin: 17; info: win.sel }
            }
            // Abajo, dos franjas como en macOS 27: ruta (28) y estado centrado (28)
            Column {
                id: bottomBars
                anchors.bottom: parent.bottom; width: parent.width
                Item {
                    id: pathRow
                    property real t: win.pathBar ? 1 : 0
                    Behavior on t { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                    visible: t > 0; opacity: t; width: parent.width; height: Math.round(28 * t); clip: true
                    Line { width: parent.width }
                    // Ruta entera desde el disco; si no cabe, se ve el final
                    readonly property var parts: {
                        // De un resultado o un reciente, dónde está; sin nada elegido, de dónde sale la lista
                        const picked = win.flat !== null && win.nPicked === 1 && win.sel
                        if (win.searchAll && !picked) return [{ name: qsTr("Inicio"), path: Files.placePath("home"), icon: Icons.home }]
                        if (win.recents && !picked) return [{ name: qsTr("Recientes"), path: "", icon: "document-open-recent-symbolic" }]
                        const dir = picked ? win.sel.path.substring(0, win.sel.path.lastIndexOf("/")) : Files.path
                        if (Files.inTrash && !picked) return [{ name: qsTr("Papelera"), path: "", icon: Icons.trash }]
                        // Dentro de una unidad externa, la ruta empieza en ella (como en el Finder)
                        const v = win.onVolume !== "" && !picked ? Volumes.list.find(x => x.path === win.onVolume) : undefined
                        const out = v ? [{ name: v.name, path: v.path, icon: win.volumeIcon(v.kind) }] : [{ name: "BC OS", path: "/", icon: "drive-harddisk-symbolic" }]
                        let acc = v ? v.path : ""
                        for (const p of dir.substring(acc.length).split("/")) if (p !== "") { acc += "/" + p; out.push({ name: p === "home" && acc === "/home" ? qsTr("Usuarios") : p, path: acc, icon: "" }) }
                        if (win.nPicked === 1 && win.sel) out.push({ name: win.sel.name, path: "", icon: "", kind: win.sel.kind, file: win.sel.path })
                        return out
                    }
                    // Lo que no cabe se funde con el fondo por la izquierda, en vez de quedar una palabra partida
                    Rectangle { z: 1; y: 1; width: 34; height: parent.height - 1; opacity: Math.max(0, Math.min(1, -crumbRow.x / 12)); visible: opacity > 0
                                readonly property color c: win.awake ? Theme.windowBg : Theme.windowBgInactive
                                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(pathFade.c.r, pathFade.c.g, pathFade.c.b, 1) } GradientStop { position: 0.3; color: Qt.rgba(pathFade.c.r, pathFade.c.g, pathFade.c.b, 0.85) } GradientStop { position: 1; color: Qt.rgba(pathFade.c.r, pathFade.c.g, pathFade.c.b, 0) } }
                                id: pathFade }
                    Row {
                        id: crumbRow
                        x: Math.min(12, parent.width - width - 7); height: 28
                        Behavior on x { enabled: win.ready && !win.resizing; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                        // Cada tramo se despliega al entrar y se pliega al salir; los que siguen no se tocan
                        Keyed { id: kCr; key: "k"; list: pathRow.parts.map((p, i) => Object.assign({ k: i + ":" + (p.path || p.file || p.name) }, p)); linger: Theme.tBase }
                        Repeater {
                            model: kCr.model
                            Item {
                                id: crumb
                                required property string k
                                required property int index
                                required property bool out
                                readonly property var modelData: kCr.map[k]
                                readonly property string dropPath: modelData.path
                                property bool born: false; property bool warm: false
                                property real t: !out && (born || kCr.quiet) ? 1 : 0
                                Behavior on t { enabled: crumb.warm; NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
                                Component.onCompleted: { warm = true; born = true }
                                width: (crumbIn.width + 5) * t; height: parent.height; opacity: t; clip: t < 1
                                Row { id: crumbIn; spacing: 5; height: parent.height
                                Icon { visible: parseInt(crumb.k) > 0; name: Icons.chevronRight; size: 10; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                Icon { visible: crumb.modelData.icon !== ""; name: crumb.modelData.icon; size: 13; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                FileGlyph { visible: crumb.modelData.icon === ""; width: 15; height: 15; kind: crumb.modelData.kind || "carpeta"; path: crumb.modelData.file || crumb.modelData.path; anchors.verticalCenter: parent.verticalCenter }
                                Text { text: crumb.modelData.name; width: Math.min(implicitWidth, 180); elide: Text.ElideMiddle; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter
                                       Rectangle { z: -1; anchors.fill: parent; anchors.margins: -3; anchors.leftMargin: -22; radius: 4
                                                   visible: win.dropItem === crumb; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) }
                                       MouseArea { anchors.fill: parent; enabled: crumb.modelData.path !== ""; onDoubleClicked: { win.recents = false; win.go(() => Files.open(crumb.modelData.path)) } } } }
                            }
                        }
                    }
                }
                Item {
                    property real t: win.statusBar ? 1 : 0
                    Behavior on t { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                    visible: t > 0; opacity: t; width: parent.width; height: Math.round(28 * t); clip: true
                    Line { width: parent.width }
                    TextFade {
                        anchors.centerIn: parent
                        readonly property int n: win.flat ? win.flat.length : Files.count
                        readonly property string free: n >= 0 && !win.searchAll && Files.path !== "" ? Files.freeSpace() : ""
                        text: (win.nPicked > 0 ? win.nPicked === 1 ? qsTr("1 de %1 seleccionado").arg(n) : qsTr("%1 de %2 seleccionados").arg(win.nPicked).arg(n) : n === 1 ? qsTr("1 ítem") : qsTr("%1 ítems").arg(n))
                              + (free !== "" ? qsTr(", %1 disponibles").arg(free) : "")
                        color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                    }
                }
            }
        }


        // ---- Arrastrar: destino bajo el puntero, icono que sigue al puntero y vuelo al soltar ----------
        function scrollerAt(x, y) {
            if (side.visible && x < side.width) return sideFlick
            const f = grid.visible ? grid : list.visible ? list : null
            return f && area.contains(area.mapFromItem(fx, x, y)) ? f : null
        }
        function dropTargetAt(x, y) {
            const d = win.drag
            const ok = (it) => it && it.dropPath !== undefined && (it.dropPath !== "" || it.isTrash)
                       && it.dropPath !== d.path && !(it.dropPath + "/").startsWith(d.path + "/")
            const under = (item, child) => { const p = item.mapFromItem(fx, x, y); return item.childAt(p.x, p.y) }
            let it = null
            if (side.visible && x < side.width) {
                it = under(sideCol)
                if (it && it.isTrash) return { item: it, path: "", trash: true }
            } else if (pathRow.visible && pathRow.contains(pathRow.mapFromItem(fx, x, y))) {
                it = under(crumbRow)
            } else if (grid.visible) {
                const p = grid.contentItem.mapFromItem(fx, x, y)
                it = grid.itemAtIndex(grid.indexAt(p.x, p.y))
            } else if (list.visible) {
                const p = list.contentItem.mapFromItem(fx, x, y)
                it = list.itemAtIndex(list.indexAt(p.x, p.y))
            }
            if (ok(it)) return { item: it, path: it.dropPath, trash: false }
            // Fondo de una carpeta abierta durante el arrastre: se suelta en ella
            return Files.path !== d.home && !Files.inTrash && x > (side.visible ? side.width : 0) && area.contains(area.mapFromItem(fx, x, y)) ? { item: area, path: Files.path, here: true } : null
        }
        function flyTo(t) {
            const c = t.mapToItem(fx, t.width / 2, t.dropPath === undefined || t.height > 60 ? 36 : t.height / 2)
            fly.tx = c.x; fly.ty = c.y; fly.target = t
            fly.start()
        }
        function flyBack() { back.start() }
        // Soltado en el fondo de la carpeta: se mueve ya y queda elegido
        function dropInside() {
            const d = win.drag, dir = win.dropPath, copy = win.dragCopy
            win.dropItem = null; win.drag = null; win.dragCopy = false
            Files.bring([d.path].concat(d.paths.filter(p => p !== d.path)), dir, copy)
        }
        function finishDrop() {
            const d = win.drag
            bump.src = d.path; bump.dir = win.dropPath; bump.copy = win.dragCopy; bump.trash = win.dropTrash
            bump.others = d.paths.filter(p => p !== d.path)
            if (!bump.copy) win.movedPath = d.path
            if (bump.trash) Sounds.play("trash")
            bump.target = fly.target
            win.dropItem = null; win.drag = null; win.dragCopy = false; proxy.scale = 1; proxy.opacity = 0.85
            bump.start()
        }
        Item {
            id: proxy
            z: 90
            visible: win.drag !== null
            x: win.dragPos.x - 32; y: win.dragPos.y - 30
            width: 64; height: 56
            FileGlyph { anchors.fill: parent; visible: opacity > 0; opacity: 1 - pthumb.opacity
                        kind: win.drag ? win.drag.kind : ""; path: win.drag ? win.drag.path : "" }
            FadeImage { id: pthumb; anchors.fill: parent; anchors.margins: 3; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(128, 112)
                    source: win.drag && win.drag.kind === "imagen" ? Quick.mini(win.drag.path) : "" }
            opacity: 0.85
            Rectangle {   // nombre bajo el icono, como en el Finder
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height + 2
                width: Math.min(150, pn.implicitWidth + 10); height: Math.ceil(pn.implicitHeight) + 2; radius: 4; color: Theme.accent
                Text { id: pn; anchors.centerIn: parent; width: Math.min(implicitWidth, 140); elide: Text.ElideMiddle; text: !win.drag ? "" : win.nPicked > 1 ? qsTr("%1 ítems").arg(win.nPicked) : win.drag.name
                       color: "white"; font.family: Theme.fontFamily; font.pixelSize: 11 }
            }
            // Insignia de copia (⌥): círculo verde con «+» arriba a la derecha
            Rectangle {
                x: parent.width - 14; y: -6; width: 20; height: 20; radius: 10
                color: Theme.green; border.width: 1.5; border.color: "white"
                scale: win.dragCopy && !win.dropTrash ? 1 : 0; visible: scale > 0
                Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSnappy } }
                Rectangle { anchors.centerIn: parent; width: 10; height: 2; radius: 1; color: "white" }
                Rectangle { anchors.centerIn: parent; width: 2; height: 10; radius: 1; color: "white" }
            }
        }
        ParallelAnimation {
            id: fly
            property real tx; property real ty; property Item target
            NumberAnimation { target: proxy; property: "x"; to: fly.tx - 32; duration: Theme.tBase; easing.type: Easing.InOutCubic }
            NumberAnimation { target: proxy; property: "y"; to: fly.ty - 30; duration: Theme.tBase; easing.type: Easing.InOutCubic }
            NumberAnimation { target: proxy; property: "scale"; to: 0.2; duration: Theme.tBase; easing.type: Easing.InCubic }
            NumberAnimation { target: proxy; property: "opacity"; to: 0; duration: Theme.tBase; easing.type: Easing.InQuad }
            onFinished: { fx.finishDrop(); proxy.x = Qt.binding(() => win.dragPos.x - 32); proxy.y = Qt.binding(() => win.dragPos.y - 30) }
        }
        ParallelAnimation {
            id: back
            NumberAnimation { target: proxy; property: "x"; to: win.drag ? win.drag.from.x - 32 : 0; duration: Theme.tSlow; easing: Theme.springSmooth }
            NumberAnimation { target: proxy; property: "y"; to: win.drag ? win.drag.from.y - 30 : 0; duration: Theme.tSlow; easing: Theme.springSmooth }
            NumberAnimation { target: proxy; property: "opacity"; to: 0.2; duration: Theme.tSlow }
            onFinished: { const home = win.drag ? win.drag.home : ""; win.drag = null; win.dropItem = null; win.dragCopy = false; if (home !== "" && home !== Files.path) win.go(() => Files.open(home)); proxy.opacity = 0.85
                          proxy.x = Qt.binding(() => win.dragPos.x - 32); proxy.y = Qt.binding(() => win.dragPos.y - 30) }
        }
        // El destino rebota al recibir el archivo
        // (el archivo se mueve al terminar: al recargar la carpeta se rehacen las celdas y se cortaría el rebote)
        SequentialAnimation {
            id: bump
            property Item target
            property string src; property string dir; property bool copy; property bool trash; property var others: []
            onFinished: {
                const all = [bump.src].concat(bump.others)
                if (bump.trash) Files.trash(all); else Files.bring(all, bump.dir, bump.copy)
                win.current = -1; win.picks = ({})
                win.movedPath = ""
            }
            NumberAnimation { target: bump.target; property: "scale"; to: 1.12; duration: Theme.tFast; easing: Theme.springSmooth }
            NumberAnimation { target: bump.target; property: "scale"; to: 1; duration: Theme.tSlow; easing: Theme.springSnappy }
        }

        // ---- Vista rápida (Espacio) -----------------------------------------------------------
        // La dibuja el panel, por encima de todas las ventanas; sin panel (bspwm, pruebas), dentro de esta ventana
        QtObject {
            id: ql
            property bool open: false
            property bool here: false
            readonly property var chosen: win.nPicked > 1 && win.subSel === "" ? Object.keys(win.picks) : win.sel ? [win.sel.path] : []
            // Icono del archivo elegido, en coordenadas de la ventana (vacío si no está a la vista)
            function origin() {
                let it = null, r = null
                if (win.current >= 0 && win.view === "icons") { it = grid.itemAtIndex(win.current); if (it) r = it.mapToItem(null, (it.width - 58) / 2, 8, 58, 58) }
                else if (win.current >= 0 && win.view === "list") { it = list.itemAtIndex(win.current); if (it) r = it.mapToItem(null, 22, 0, 20, 20) }
                else if (win.current >= 0 && win.view === "gallery") { it = strip.itemAtIndex(win.current); if (it) r = it.mapToItem(null, 0, 0, it.width, it.height) }
                return r ? Qt.rect(r.x, r.y, r.width, r.height) : Qt.rect(0, 0, 0, 0)
            }
            function show(full) {
                if (!chosen.length) return
                const i = Math.max(0, win.sel ? chosen.indexOf(win.sel.path) : 0)
                here = !Notifications.quickLook(chosen, i, origin(), full === true)
                if (here) { innerL.active = true; const o = origin(), p = fx.mapToItem(null, 0, 0); inner.from = o.width > 0 ? Qt.rect(o.x - p.x, o.y - p.y, o.width, o.height) : Qt.rect(fx.width / 2 - 24, fx.height / 2 - 24, 48, 48)
                            inner.paths = chosen; inner.index = i }
                open = true
                if (here && full) inner.full = true
            }
            readonly property Item inner: innerL.item
            function hide() { if (open && !here) Notifications.quickLookKey("cerrar"); else open = false }
            function toggle() { if (open) hide(); else show(false) }
            function key(k) { if (here) { if (k === "siguiente") inner.step(1); else inner.step(-1) } else Notifications.quickLookKey(k) }
            onChosenChanged: if (open && chosen.length === 1) show(false); else if (open && !chosen.length) hide()
        }
        // La enseña el panel; esta es para cuando no lo hay, y no se carga hasta entonces
        Loader { id: innerL; anchors.fill: parent; z: 70; active: false; source: "QuickLookCard.qml"
                 onLoaded: { item.topInset = Qt.binding(() => win.titlebarHeight); item.visible = Qt.binding(() => item.busy); item.open = Qt.binding(() => ql.open && ql.here)
                             item.closeRequested.connect(() => ql.open = false); item.opened.connect(p => { ql.open = false; Quick.open(p) }) } }

        // ---- Etiquetas: popover con flecha hacia el botón de la barra (como el del Finder) ------------
        Popover {
            id: tagMenu; margin: win.sh + 6
            source: tagBtn
            property string hover: ""
            Column {
                spacing: 8
                Row {
                    spacing: 8
                    Repeater {
                        model: ["rojo", "naranja", "amarillo", "verde", "azul", "morado", "gris"]
                        Rectangle {
                            required property string modelData
                            width: 22; height: 22; radius: 11; color: win.tagColors[modelData]
                            scale: tgm.containsMouse ? 1.18 : 1
                            Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                            MouseArea { id: tgm; anchors.fill: parent; hoverEnabled: true
                                        onContainsMouseChanged: tagMenu.hover = containsMouse ? parent.modelData : (tagMenu.hover === parent.modelData ? "" : tagMenu.hover)
                                        onClicked: { fx.tagSel(parent.modelData); tagMenu.hide() } }
                        }
                    }
                    // Quitar etiquetas
                    Rectangle {
                        width: 22; height: 22; radius: 11; color: "transparent"; border.width: 1.5; border.color: Theme.textSecondary
                        Icon { anchors.centerIn: parent; name: Icons.closeX; size: 10; color: Theme.textSecondary }
                        MouseArea { anchors.fill: parent; hoverEnabled: true
                                    onContainsMouseChanged: tagMenu.hover = containsMouse ? "-" : ""
                                    onClicked: { fx.tagSel(""); tagMenu.hide() } }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tagMenu.hover === "" ? qsTr("Etiquetar") : tagMenu.hover === "-" ? qsTr("Quitar etiquetas") : qsTr("Añadir la etiqueta «%1»").arg(win.tagLabel(tagMenu.hover))
                    color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
                }
            }
        }

        // ---- Operaciones: menú contextual, nombre y teclado -----------------------------------
        function undo() { if (Files.undo()) { win.unpick(); if (win.flat) relook.restart() } }
        Connections {
            target: AppActions
            function onOpenAsked(what) { win.seek(what, true) }
            function onActionInvoked(a) {
                if (a === "newFolder") fx.newFolder()
                else if (a === "open") win.activate(win.current)
                else if (a === "rename") fx.startRename()
                else if (a === "undo") fx.undo()
                else if (a === "goTo") fx.goToFolder()
                else if (a === "toggleHidden") Files.showHidden = !Files.showHidden
                else if (a === "trash" && !Files.inTrash) win.trashSel()
                else if (a === "copy" || a === "duplicate" && win.nPicked) fx.act(a === "copy" ? "copy" : "dup")
                else if (a === "paste") fx.act("paste")
                else if (a === "selectAll") win.pickAll()
                else if (a === "toggleStatus") win.statusBar = !win.statusBar
                else if (a === "toggleTabs") win.tabStrip = !win.tabStrip
                else if (a.indexOf("sort-") === 0) win.sortBy(a.substring(5))
                else if (a === "emptyTrash") { if (Files.emptyTrash()) Sounds.play("trash") }
                else if (a === "newTab") win.newTab()
                else if (a === "quickLook") ql.toggle()
                else if (a === "quickLookClosed") ql.open = false
                else if (a === "print") fx.act("print")
                else if (a === "back") win.go(() => Files.back())
                else if (a === "forward") win.go(() => Files.forward())
                else if (a === "up") win.go(() => Files.up())
                else if (a === "togglePath") win.pathBar = !win.pathBar
                else if (a === "togglePreview") win.previewPane = !win.previewPane
                else if (a === "toggleSidebar") win.sidebar = !win.sidebar
                else if (a.indexOf("view-") === 0) win.view = a.substring(5)
                else if (a.indexOf("tag:") === 0) fx.tagSel(a.substring(4))
                else if (a.indexOf("go-") === 0) { const k = a.substring(3); win.go(() => k === "trash" ? Files.openTrash() : Files.place(k)) }
            }
        }
        Shortcut { sequence: "Ctrl+Shift+N"; onActivated: fx.newFolder() }
        Shortcut { sequence: "Ctrl+T"; onActivated: win.newTab() }
        Shortcut { sequence: "Ctrl+1"; onActivated: win.view = "icons" }
        Shortcut { sequence: "Ctrl+2"; onActivated: win.view = "list" }
        Shortcut { sequence: "Ctrl+3"; onActivated: win.view = "columns" }
        Shortcut { sequence: "Ctrl+4"; onActivated: win.view = "gallery" }
        Shortcut { sequence: "Ctrl+Shift+P"; onActivated: win.previewPane = !win.previewPane }
        Shortcut { sequence: "Ctrl+F"; onActivated: search.forceActiveFocus() }
        Shortcut { sequence: "Ctrl+Up"; onActivated: win.go(() => Files.up()) }
        Shortcut { sequence: "Ctrl+A"; enabled: fx.activeFocus; onActivated: win.pickAll() }
        Shortcut { sequence: "Ctrl+C"; enabled: fx.activeFocus; onActivated: fx.act("copy") }
        Shortcut { sequence: "Ctrl+V"; enabled: fx.activeFocus; onActivated: fx.act("paste") }
        Shortcut { sequence: "Ctrl+D"; enabled: fx.activeFocus; onActivated: fx.act("dup") }
        Shortcut { sequence: "Ctrl+Y"; enabled: fx.activeFocus; onActivated: ql.toggle() }
        Shortcut { sequence: "Ctrl+P"; enabled: fx.activeFocus && win.nPicked > 0; onActivated: fx.act("print") }
        Shortcut { sequence: "Ctrl+I"; enabled: fx.activeFocus; onActivated: fx.act("info") }
        Keys.onDeletePressed: if (!Files.inTrash) win.trashSel()
        Keys.onSpacePressed: (e) => { if (e.modifiers & Qt.AltModifier) ql.show(true); else ql.toggle() }
        Keys.onEscapePressed: { ql.hide(); tagMenu.open = false; info = null }
        // Intro cambia el nombre y ⌘O o ⌘↓ abren, como en el Finder (en la Papelera no hay nada que renombrar)
        Keys.onReturnPressed: startRename()
        Keys.onEnterPressed: startRename()
        Shortcut { sequences: ["Ctrl+O", "Ctrl+Down"]; enabled: fx.activeFocus; onActivated: fx.act("open") }
        Shortcut { sequence: "Ctrl+Backspace"; enabled: fx.activeFocus && !Files.inTrash; onActivated: win.trashSel() }
        Shortcut { sequence: "Ctrl+Z"; enabled: fx.activeFocus; onActivated: fx.undo() }
        Shortcut { sequence: "Ctrl+Shift+G"; onActivated: fx.goToFolder() }
        Shortcut { sequences: ["Ctrl+Shift+.", "Ctrl+Shift+:", "Ctrl+:"]; onActivated: Files.showHidden = !Files.showHidden }
        // Flechas: en la lista ⌃⌄ mueven y ‹ › pliegan y despliegan; en iconos, por filas y columnas
        function step(d) { win.walking = true; if (win.flat) win.stepFlat(d); else if (Files.count) win.current = Math.max(0, Math.min(Files.count - 1, win.current < 0 ? 0 : win.current + d)); win.walking = false }
        readonly property int perRow: win.view === "icons" ? Math.max(1, Math.floor(grid.width / grid.cellWidth)) : 1
        Keys.onRightPressed: { if (ql.open && ql.chosen.length > 1) ql.key("siguiente"); else if (win.flat) { if (!win.searchAll) step(1) } else if (win.view === "list" && win.sel && win.sel.isDir) { if (!win.expanded[win.sel.path]) win.toggleExpand(win.sel.path) } else if (win.view !== "list") step(1) }
        Keys.onLeftPressed: { if (ql.open && ql.chosen.length > 1) ql.key("anterior"); else if (win.flat) { if (!win.searchAll) step(-1) } else if (win.view === "list" && win.sel && win.expanded[win.sel.path]) win.toggleExpand(win.sel.path); else if (win.view !== "list") step(-1) }
        Keys.onDownPressed: step(win.recents && !win.searchAll ? recentView.perRow : win.searchAll ? 1 : perRow)
        Keys.onUpPressed: step(win.recents && !win.searchAll ? -recentView.perRow : win.searchAll ? -1 : -perRow)
        // Escribir las primeras letras elige el elemento (como el Finder)
        property string typed: ""
        Timer { id: typeEnd; interval: 900; onTriggered: fx.typed = "" }
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_F2) { startRename(); e.accepted = true; return }
            if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier) || !/^[^\s\x00-\x1f\x7f]$/.test(e.text)) return
            typed += e.text.toLowerCase(); typeEnd.restart()
            if (win.flat) { const f = win.flat.find(x => x.name.toLowerCase().indexOf(typed) === 0); if (f) { win.setFlat([f.path]); win.stepFlat(0) } }
            else for (let i = 0; i < Files.count; ++i) if (Files.nameAt(i).toLowerCase().indexOf(typed) === 0) { win.current = i; break }
            e.accepted = true
        }
        Connections { target: Files; function onOperationFailed(m) { Notifications.push(qsTr("Archivos"), qsTr("No se pudo completar la operación"), m, "", 4000) } }

        PopMenu { id: menu; edge: win.sh }
        function showMenu(x, y, onItem) { menu.at(fx, x, y, ctxItems(onItem), act) }
        function tagSel(color) { for (const p of win.selPaths()) { const i = Files.rowOf(p); if (i >= 0) Files.setTag(i, color); else Files.tagFile(p, color) } }
        function shareItems() {
            return [{ label: qsTr("Enviar a un equipo cercano…"), cmd: "nearby", disabled: !win.nPicked }, { sep: true },
                    { label: qsTr("Copiar"), cmd: "copy" }, { label: qsTr("Copiar la ruta"), cmd: "copyPath" }, { label: qsTr("Comprimir"), cmd: "zip" }]
        }
        function ctxItems(onItem) {
            const n = win.nPicked, name = win.sel ? win.sel.name : "", one = n <= 1
            if (Files.inTrash) return onItem
                ? [{ label: qsTr("Restaurar"), cmd: "restore" }, { label: qsTr("Eliminar inmediatamente…"), cmd: "delete" }, { sep: true }, { label: qsTr("Vaciar papelera"), cmd: "empty" }]
                : [{ label: qsTr("Vaciar papelera"), cmd: "empty" }]
            const paste = { label: qsTr("Pegar"), cmd: "paste" }, order = { label: qsTr("Ordenar por"), items: win.sortItems.map(o => o.sep ? o : Object.assign({}, o, { cmd: "sort-" + o.cmd })) }
            if (onItem) return [{ label: qsTr("Abrir"), cmd: "open" }].concat(one && win.sel && win.sel.isDir ? [{ label: qsTr("Abrir en una pestaña nueva"), cmd: "tab" }] : [], [
                { sep: true }, { label: qsTr("Mover a la papelera"), cmd: "trash" }, { sep: true },
                { label: qsTr("Obtener información"), cmd: "info", disabled: !one }, { label: one ? qsTr("Renombrar") : qsTr("Renombrar %1 ítems…").arg(n), cmd: "rename" },
                { label: one ? qsTr("Comprimir «%1»").arg(name) : qsTr("Comprimir %1 ítems").arg(n), cmd: "zip" }],
                one && /\.(zip|tar|tgz|gz|xz|zst|bz2|7z|rar)$/i.test(name) ? [{ label: qsTr("Descomprimir"), cmd: "unzip" }] : [], [
                { label: qsTr("Duplicar"), cmd: "dup" }, { label: qsTr("Vista rápida"), cmd: "ql", disabled: !one }].concat(win.selPaths().some(p => Printers.canPrint(p)) ? [{ label: qsTr("Imprimir…"), cmd: "print" }] : [], [{ sep: true },
                { label: qsTr("Copiar"), cmd: "copy" }, paste, { label: qsTr("Compartir"), items: shareItems().slice(0, 1).concat([{ label: qsTr("Copiar la ruta"), cmd: "copyPath" }]) }, { sep: true },
                { label: qsTr("Etiquetas…"), cmd: "tags" }], one && backed() ? [{ label: qsTr("Versiones anteriores…"), cmd: "older" }] : []))
            return [{ label: qsTr("Nueva carpeta"), cmd: "new" }, paste, { sep: true }, order, { label: qsTr("Usar grupos"), cmd: "sort-grupos", checked: Files.groups }, { sep: true },
                    ...(backed() ? [{ label: qsTr("Versiones anteriores…"), cmd: "olderDir" }] : []),
                    { label: qsTr("Visualización"), items: [["icons", qsTr("Como iconos")], ["list", qsTr("Como lista")], ["columns", qsTr("Como columnas")], ["gallery", qsTr("Como galería")]].map(v => ({ label: v[1], cmd: "view-" + v[0], checked: win.view === v[0] })) },
                    { label: win.previewPane ? qsTr("Ocultar vista previa") : qsTr("Mostrar vista previa"), cmd: "preview" },
                    { label: Files.showHidden ? qsTr("Ocultar archivos ocultos") : qsTr("Mostrar archivos ocultos"), cmd: "hidden" },
                    { label: win.pathBar ? qsTr("Ocultar barra de ruta") : qsTr("Mostrar barra de ruta"), cmd: "path" },
                    { label: win.statusBar ? qsTr("Ocultar barra de estado") : qsTr("Mostrar barra de estado"), cmd: "status" }]
        }
        // Hay copias de seguridad de lo que se está viendo
        function backed() { return Backup.configured && Files.path.indexOf(Files.placePath("home")) === 0 }
        property var info: null
        function act(a) {
            const paths = win.selPaths()
            if (a === "open") { if (win.subSel !== "") win.openPath(win.subSel); else if (win.flat) paths.forEach(p => Quick.open(p)); else win.activate(win.current) }
            else if (a === "ql") ql.show(false)
            else if (a === "rename") startRename()
            else if (a === "tab") { const i = win.sel; win.newTab(); if (i && i.isDir) Files.open(i.path) }
            else if (a === "tags") tagMenu.show(tagBtn)
            else if (a === "trash") win.trashSel()
            else if (a === "new") fx.newFolder()
            else if (a === "copy") { if (paths.length) Quick.copyFiles(paths) }
            else if (a === "copyPath") Quick.copyText(paths.join("\n"))
            else if (a === "paste") { if (!Files.inTrash) Quick.pasteFilesInto(Files.path) }
            else if (a === "dup") { const by = {}; for (const p of paths) { const d = p.substring(0, p.lastIndexOf("/")) || "/"; (by[d] = by[d] || []).push(p) } for (const d in by) Files.bring(by[d], d, true) }
            else if (a === "undo") fx.undo()
            else if (a === "hidden") Files.showHidden = !Files.showHidden
            else if (a === "zip") Files.compress(paths)
            else if (a === "unzip") Files.extract(paths[0])
            else if (a === "info") { if (paths.length === 1) { const i = Quick.fileInfo(paths[0]); i.file = paths[0]; info = i; if (i.dir) Quick.measure(paths[0]) } }
            else if (a === "older") Launcher.run("bc-shell", ["--app", "backup", "--open", paths[0]])
            else if (a === "olderDir") Launcher.run("bc-shell", ["--app", "backup", "--open", Files.path])
            else if (a === "nearby") win.sendNearby(paths)
            else if (a === "print") printSheet.files(paths)
            else if (a === "restore") Files.restoreAt(win.current)
            else if (a === "delete") Files.deleteAt(win.current)
            else if (a === "empty") { if (Files.emptyTrash()) Sounds.play("trash") }
            else if (a === "preview") win.previewPane = !win.previewPane
            else if (a === "path") win.pathBar = !win.pathBar
            else if (a === "status") win.statusBar = !win.statusBar
            else if (a.indexOf("view-") === 0) win.view = a.substring(5)
            else if (a.indexOf("sort-") === 0) win.sortBy(a.substring(5))
            if (win.flat && ["dup", "zip", "unzip", "undo"].includes(a)) relook.restart()
        }
        // «Obtener información» (⌘I)
        // Copiar, mover a otro disco, comprimir…: cuánto va, abajo, sin tapar lo que se hace mientras
        WorkProgress {
            id: work
            readonly property real x0: side.visible ? side.width : 0
            plain: true; z: 64; width: Math.min(380, fx.width - x0 - 40); x: Math.round(x0 + (fx.width - x0 - width) / 2)
            y: fx.height - height - (win.pathBar ? 28 : 0) - (win.statusBar ? 28 : 0) - 14
            transform: Translate { y: (1 - work.opacity) * 14 }
        }
        Item {
            id: infoBox
            readonly property bool on: fx.info !== null && fx.info.name !== undefined
            property var inf: null                                  // se apaga con lo que decía
            Binding on inf { when: infoBox.on; value: fx.info; restoreMode: Binding.RestoreNone }
            opacity: on ? 1 : 0; visible: opacity > 0; enabled: on
            Behavior on opacity { id: bh1; NumberAnimation { duration: bh1.targetValue === 1 ? Theme.tFast : Theme.tPress } }
            transform: Translate { y: (1 - infoBox.opacity) * -6 }
            z: 65; width: 300; height: Math.ceil(infoC.height) + 32; x: Math.round((parent.width - width) / 2); y: Math.max(6, Math.round((parent.height - height) / 2))
            ShadowFrame { anchors.fill: parent; anchors.margins: -32; opacity: 0.7 }
            Rectangle { anchors.fill: parent; radius: Theme.sheetRadius; color: Qt.rgba(Theme.popupFill.r, Theme.popupFill.g, Theme.popupFill.b, 1); border.width: 1; border.color: Theme.hairline }     // opaca: los iconos de detrás se traslucían
            MouseArea { anchors.fill: parent }
            Column {
                id: infoC; x: 16; y: 16; width: parent.width - 32; spacing: 7
                Row { spacing: 10
                      FileGlyph { width: 32; height: 32; kind: infoBox.inf ? Files.infoForPath(infoBox.inf.file).kind || "" : ""; path: infoBox.inf ? infoBox.inf.file : "" }
                      Column { Text { width: infoC.width - 66; elide: Text.ElideMiddle; text: infoBox.inf ? infoBox.inf.name : ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
                               Text { text: infoBox.inf ? infoBox.inf.size : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 } } }
                Line { width: parent.width }
                Repeater {
                    model: infoBox.inf ? [[qsTr("Clase"), infoBox.inf.kind], [qsTr("Ubicación"), infoBox.inf.path], [qsTr("Creado"), infoBox.inf.created], [qsTr("Modificado"), infoBox.inf.modified]] : []
                    Row { required property var modelData; spacing: 8
                          Text { width: 76; text: modelData[0]; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; horizontalAlignment: Text.AlignRight }
                          Text { width: infoC.width - 84; text: modelData[1] || ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; wrapMode: Text.Wrap } }
                }
            }
            Rectangle { x: parent.width - 28; y: 10; width: 18; height: 18; radius: 9; color: ixm.pressed ? Theme.fillPressed : ixm.containsMouse ? Theme.fillHover : Theme.tileFill
                        Behavior on color { ColorAnimation { duration: Theme.cHover } }
                        Icon { anchors.centerIn: parent; name: Icons.closeX; size: 9; color: Theme.textSecondary }
                        MouseArea { id: ixm; anchors.fill: parent; hoverEnabled: true; onClicked: fx.info = null } }
        }
        // Nombre: se cambia en su sitio (iconos, lista y columnas); en Galería no hay sitio y baja una hoja
        RenameField {
            id: rename
            parent: null
            find: (p) => {
                const i = Files.rowOf(p)
                if (win.live === "icons" && i >= 0) { const it = grid.itemAtIndex(i); if (it) return { item: it, x: it.width / 2, y: 75, w: it.width - 2, center: true } }
                else if (win.live === "list") {
                    const li = i >= 0 ? list.itemAtIndex(i) : null, it = li ? li.row : win.subRow(p)
                    if (it) return { item: it, x: 31 + (it.depth || 0) * 16, y: -1, w: Math.max(80, win.colW[0] - 37 - (it.depth || 0) * 16) }
                }
                else if (win.live === "columns" && i >= 0) { const it = colNow.itemAtIndex(i); if (it) return { item: it, x: 20, y: 0, w: it.width - 24 } }
                return null
            }
            onFinished: (p) => { const i = Files.rowOf(p); if (i >= 0) { win.current = -1; win.current = i } else if (win.subSel !== "") win.subSel = p; Qt.callLater(win.reveal) }
            onClosed: fx.forceActiveFocus()
        }
        function startRename() {
            const paths = win.selPaths()
            if (Files.inTrash || !paths.length) return
            if (paths.length > 1) { manyLoader.active = true; manyLoader.item.begin(paths.slice().sort((a, b) => win.flat ? win.flatRow(a) - win.flatRow(b) : Files.rowOf(a) - Files.rowOf(b))); return }
            win.reveal()
            if (rename.find(paths[0])) rename.begin(paths[0])
            else { nameInput.text = paths[0].substring(paths[0].lastIndexOf("/") + 1); nameDialog.path = paths[0]; nameDialog.open = true
                   nameInput.input.forceActiveFocus(); const d = nameInput.text.lastIndexOf("."); nameInput.input.select(0, d > 0 ? d : nameInput.text.length) }
        }
        // Carpeta nueva: aparece ya hecha y con el nombre listo para escribirlo
        function newFolder() {
            if (Files.inTrash || win.searchAll || win.recents) return
            const p = Files.createFolder(qsTr("carpeta sin título"))
            if (p === "") return
            win.current = -1; win.current = Files.rowOf(p)
            Qt.callLater(() => { win.reveal(); fx.startRename() })
        }
        FileSheet {
            id: nameDialog
            property string path: ""
            function close() { open = false; fx.forceActiveFocus() }
            anchors.fill: parent; z: 60; topInset: win.titlebarHeight
            title: qsTr("Cambiar nombre")
            onRejected: close()
            onAccepted: { const p = path, n = nameInput.text.trim(); close(); if (!Files.renamePath(p, n)) return; const to = p.substring(0, p.lastIndexOf("/") + 1) + n; if (win.flat) { win.setFlat([to]); relook.restart() } else win.current = Files.rowOf(to) }
            SheetField { id: nameInput; onAccepted: nameDialog.accepted(); onRejected: nameDialog.rejected() }
        }
        PrintLater { id: printSheet; topInset: win.titlebarHeight; onClosed: fx.forceActiveFocus() }
        Loader {
            id: manyLoader; anchors.fill: parent; z: 60; active: false
            source: "RenameSheet.qml"; onLoaded: item.topInset = Qt.binding(() => win.titlebarHeight)
            Connections {
                target: manyLoader.item
                function onRejected() { target.open = false; fx.forceActiveFocus() }
                function onDone(names) {
                    const old = target.paths
                    if (!Files.renameMany(old, names)) return
                    target.open = false; fx.forceActiveFocus()
                    if (win.flat) { win.setFlat(names.map((x, i) => old[i].substring(0, old[i].lastIndexOf("/") + 1) + x)); relook.restart(); return }
                    const n = {}; names.forEach((x, i) => n[old[i].substring(0, old[i].lastIndexOf("/") + 1) + x] = true)
                    win.multi = true; win.picks = n; win.current = Files.rowOf(Object.keys(n)[0]); win.multi = false
                }
            }
        }
        Loader { id: gotoLoader; anchors.fill: parent; z: 60; active: false
                 source: "GoToSheet.qml"; onLoaded: { item.topInset = Qt.binding(() => win.titlebarHeight); item.rejected.connect(() => { item.open = false; fx.forceActiveFocus() }) } }
        Loader { id: diskLoader; anchors.fill: parent; z: 60; active: false
                 source: "DiskSheet.qml"; onLoaded: { item.topInset = Qt.binding(() => win.titlebarHeight); item.rejected.connect(() => { item.open = false; fx.forceActiveFocus() }) } }
        function goToFolder() { gotoLoader.active = true; gotoLoader.item.begin() }
    }
}
