import QtQuick
import BCShell

// Escritorio (como el de macOS): los elementos de ~/Escritorio en columnas desde arriba a la derecha.
// Clic selecciona (Ctrl: varios), arrastrar en vacío dibuja el rectángulo de selección, arrastrar un icono lo
// recoloca (posición guardada), doble clic abre y clic derecho muestra el menú contextual del escritorio o del ítem.
Item {
    id: desk
    anchors.fill: parent
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    readonly property real cellW: px(124)       // macOS 27: rejilla de 124×112, icono de 60 y nombre de 13
    readonly property real cellH: px(112)
    readonly property real iconY: px(6)
    readonly property real iconS: px(60)
    readonly property real labelY: px(71)
    readonly property bool lightWall: Quick.wallpaperTopLight(Settings.wallpaper)
    readonly property bool busyWall: Quick.wallpaperTopMixed(Settings.wallpaper)
    property var selected: ({})
    function isSel(n) { return selected[n] === true }
    function select(n, add) { const m = add ? Object.assign({}, selected) : {}; if (add && m[n]) delete m[n]; else m[n] = true; selected = m; keys.forceActiveFocus() }

    FileModel { id: fm; Component.onCompleted: place("desktop") }
    // Sin sondeo: FileModel vigila la carpeta con inotify
    Timer { interval: 5000; running: desk.visible && !fm.available; repeat: true; onTriggered: fm.reload() }

    // Al arrancar o cambiar de pantalla o de escala, los iconos se colocan sin viajar
    property bool settled: false
    readonly property string frame: width + "x" + height + "@" + s
    onFrameChanged: { settled = false; settle.restart() }
    Timer { id: settle; interval: 600; running: true; onTriggered: desk.settled = true }

    property var layout: { try { return JSON.parse(Settings.widgetLayout || "{}") } catch (e) { return {} } }
    readonly property int gridRows: Math.max(1, Math.floor((height - UiState.topInset - px(8) - px(84)) / cellH))
    readonly property int gridCols: Math.max(1, Math.floor((width - px(4) - UiState.dockRightInset) / cellW))
    function cellPos(col, row) { return Qt.point(width - px(4) - UiState.dockRightInset - (col + 1) * cellW, UiState.topInset + px(4) + row * cellH) }
    function defaultPos(i) { return cellPos(Math.floor(i / gridRows), i % gridRows) }
    // Casilla libre más cercana a un punto («Ajustar a la cuadrícula» y «Arreglar»); taken: casillas ocupadas «col,fila»
    function snapPos(x, y, taken) {
        const o = cellPos(0, 0)
        let best = null, bd = 1e12
        for (let c = 0; c < gridCols; ++c) for (let r = 0; r < gridRows; ++r) {
            if (taken[c + "," + r]) continue
            const px0 = o.x - c * cellW, py0 = o.y + r * cellH, d = (px0 - x) * (px0 - x) + (py0 - y) * (py0 - y)
            if (d < bd) { bd = d; best = { x: px0, y: py0, key: c + "," + r } }
        }
        if (best) taken[best.key] = true
        return best || { x: x, y: y, key: "" }
    }
    function takenBy(except) {
        const t = {}, o = cellPos(0, 0)
        for (let i = 0; i < icons.count; ++i) { const it = icons.itemAt(i); if (it && it !== except) t[Math.round((o.x - it.x) / cellW) + "," + Math.round((it.y - o.y) / cellH)] = true }
        return t
    }
    // Ordenar por (nombre, clase, fecha, tamaño): colocación automática; «» = libre, como las deja el usuario
    readonly property string order: layout["orden"] || ""
    readonly property bool snap: layout["cuadricula"] === true
    readonly property bool auto: stacks || order !== ""
    function setKey(k, v) { const l = Object.assign({}, layout); if (v) l[k] = v; else delete l[k]; Settings.widgetLayout = JSON.stringify(l) }
    function cleanUp() {
        const l = Object.assign({}, layout), taken = {}
        for (let i = 0; i < icons.count; ++i) { const it = icons.itemAt(i); if (!it) continue; const p = snapPos(it.x, it.y, taken); l["icono:" + it.name] = [Math.round(p.x / s), Math.round(p.y / s)] }
        delete l["orden"]; Settings.widgetLayout = JSON.stringify(l)
    }
    readonly property var sortMenu: ({ label: qsTr("Ordenar por"), items: [
        { label: qsTr("Ninguno"), cmd: "bc:desktopOrder:", checked: order === "" && !snap },
        { label: qsTr("Ajustar a la cuadrícula"), cmd: "bc:desktopSnap", checked: snap && order === "" }, { sep: true },
        { label: qsTr("Nombre"), cmd: "bc:desktopOrder:nombre", checked: order === "nombre" },
        { label: qsTr("Clase"), cmd: "bc:desktopOrder:clase", checked: order === "clase" },
        { label: qsTr("Fecha de modificación"), cmd: "bc:desktopOrder:fecha", checked: order === "fecha" },
        { label: qsTr("Tamaño"), cmd: "bc:desktopOrder:tamano", checked: order === "tamano" } ] })
    // ---- Pilas (Visualización ▸ Usar pilas, como macOS): agrupa por tipo; las carpetas y los tipos con un solo
    // archivo quedan sueltos. Clic en una pila la abre en su sitio (sus archivos ocupan las casillas siguientes) y
    // las demás se apartan con una animación; otro clic la cierra. Se guarda en el JSON de posiciones (clave «pilas»).
    readonly property bool stacks: layout["pilas"] === true
    property string openStack: ""
    readonly property var stackNames: ({ imagen: qsTr("Imágenes"), pdf: qsTr("PDF"), texto: qsTr("Documentos"), codigo: qsTr("Documentos"), archivo: qsTr("Otros") })
    function groupOf(kind) { return kind === "codigo" ? "texto" : kind }
    property int rev: 0                                   // sube al cambiar la carpeta: rehace la disposición
    Connections { target: fm; function onCountChanged() { desk.rev++ } function onPathChanged() { desk.rev++ } function onModelReset() { desk.rev++ } }
    readonly property var plan: {
        desk.rev
        const r = { slot: {}, hidden: {}, stacks: [] }
        if (!auto) return r
        const groups = {}, loose = [], all = []
        for (let i = 0; i < fm.count; ++i) all.push(fm.infoAt(i))
        const byName = (a, b) => a.name.localeCompare(b.name)
        if (order === "nombre") all.sort(byName)
        else if (order === "clase") all.sort((a, b) => a.kind.localeCompare(b.kind) || byName(a, b))
        else if (order === "fecha") all.sort((a, b) => b.mtime - a.mtime || byName(a, b))
        else if (order === "tamano") all.sort((a, b) => b.bytes - a.bytes || byName(a, b))
        if (!stacks) { all.forEach((f, i) => r.slot[f.name] = i); return r }
        for (const inf of all) {
            if (inf.kind === "carpeta") { loose.push(inf.name); continue }
            const g = groupOf(inf.kind); (groups[g] = groups[g] || []).push(inf)
        }
        let n = 0
        for (const g of ["imagen", "pdf", "texto", "archivo"]) {
            const list = groups[g]
            if (!list) continue
            if (list.length < 2) { loose.push(list[0].name); continue }
            const at = n++
            r.stacks.push({ key: g, name: stackNames[g], count: list.length, slot: at, first: list[0].path, kind: list[0].kind,
                            second: list[1].kind, third: list.length > 2 ? list[2].kind : "" })
            for (const f of list) { if (openStack === g) r.slot[f.name] = n++; else { r.slot[f.name] = at; r.hidden[f.name] = true } }
        }
        for (const nm of loose) r.slot[nm] = n++
        return r
    }
    // Unidades externas (USB, tarjetas, CD, carpetas compartidas): las primeras arriba a la derecha, como en macOS. Si
    // en esa casilla hay un icono colocado a mano, la siguiente libre
    readonly property var vols: Volumes.list
    readonly property int nv: vols.length
    readonly property var volSpots: {
        const taken = {}, o = cellPos(0, 0), out = []
        if (!auto) for (const k in layout) if (k.indexOf("icono:") === 0 && k.indexOf("icono:vol:") !== 0)
            taken[Math.round((o.x - layout[k][0] * s) / cellW) + "," + Math.round((layout[k][1] * s - o.y) / cellH)] = true
        let i = 0
        for (const v of vols) {
            const p = layout["icono:vol:" + (v.uuid || v.id)]
            if (p) { out.push(Qt.point(p[0] * s, p[1] * s)); continue }
            while (taken[Math.floor(i / gridRows) + "," + i % gridRows] && i < gridRows * gridCols) ++i
            out.push(defaultPos(i++))
        }
        return out
    }
    function setStacks(on) { const l = Object.assign({}, layout); if (on) l["pilas"] = true; else delete l["pilas"]; openStack = ""; Settings.widgetLayout = JSON.stringify(l) }
    function savePos(name, x, y) {
        const l = Object.assign({}, layout); l["icono:" + name] = [Math.round(x / s), Math.round(y / s)]
        Settings.widgetLayout = JSON.stringify(l)
    }

    // Vacío: deseleccionar, rectángulo de selección y menú contextual del escritorio
    MouseArea {
        id: bg
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point a
        property bool banding: false
        onPressed: (m) => { a = Qt.point(m.x, m.y); banding = m.button === Qt.LeftButton; if (banding) { band.width = band.height = 0 } if (!(m.modifiers & Qt.ControlModifier)) desk.selected = ({}) }
        onPositionChanged: (m) => {
            if (!banding) return
            band.x = Math.min(a.x, m.x); band.y = Math.min(a.y, m.y); band.width = Math.abs(m.x - a.x); band.height = Math.abs(m.y - a.y)
            const sel = {}
            for (let i = 0; i < icons.count; ++i) {
                const it = icons.itemAt(i)
                if (it && it.x + it.width > band.x && it.x < band.x + band.width && it.y + it.height > band.y && it.y < band.y + band.height) sel[it.name] = true
            }
            desk.selected = sel
        }
        onReleased: banding = false
        onClicked: (m) => {
            UiState.closePopups()
            if (m.button === Qt.RightButton) UiState.openContextMenu([
                { label: qsTr("Nueva carpeta"), cmd: "bc:desktopNewFolder" },
                { label: qsTr("Pegar"), cmd: "bc:desktopPaste" }, { sep: true },
                { label: qsTr("Cambiar fondo de pantalla…"), cmd: "sway:exec bc-shell --app settings --open fondo" },
                { label: qsTr("Editar widgets…"), cmd: "bc:widgetGallery" }, { sep: true },
                { label: qsTr("Usar pilas"), cmd: "bc:desktopStacks", checked: desk.stacks },
                desk.sortMenu,
                { label: qsTr("Arreglar"), cmd: "bc:desktopClean", disabled: desk.auto }, { sep: true },
                { label: qsTr("Volver a colocar los widgets"), cmd: "bc:widgetsReset" },
                { label: Settings.widgets ? qsTr("Ocultar widgets") : qsTr("Mostrar widgets"), cmd: "bc:toggleWidgets" }
            ], Qt.point(m.x, m.y))
        }
    }
    property int renaming: -1
    // Teclado con el escritorio activo, como en el Finder: Espacio, vista rápida; flechas, elegir; Intro, renombrar;
    // ⌘⌫, a la papelera; ⌘O o ⌘↓, abrir
    function chosen() { const l = []; for (let i = 0; i < icons.count; ++i) { const it = icons.itemAt(i); if (it && isSel(it.name)) l.push(it) } return l }
    function peek(full) {
        const l = chosen()
        if (!l.length) return
        const p = l[0].mapToItem(null, (l[0].width - iconS) / 2, iconY)
        UiState.quickLook(l.map(it => it.filePath), 0, Qt.rect(p.x, p.y, iconS, iconS), full)
    }
    onSelectedChanged: if (UiState.quickOpen && UiState.quickDesk) { const l = chosen(); if (l.length === 1) peek(false); else if (!l.length) UiState.quickKey("cerrar") }
    function moveSel(dx, dy) {
        const l = chosen(); let best = null, bd = 1e12
        if (!l.length) { for (let i = 0; i < icons.count; ++i) { const it = icons.itemAt(i); if (it && it.visible && (!best || it.y < best.y || (it.y === best.y && it.x > best.x))) best = it } }
        else for (let i = 0; i < icons.count; ++i) {
            const it = icons.itemAt(i)
            if (!it || it === l[0] || !it.visible) continue
            const along = (it.x - l[0].x) * dx + (it.y - l[0].y) * dy, side = Math.abs((it.x - l[0].x) * dy) + Math.abs((it.y - l[0].y) * dx)
            if (along > px(20) && along + side * 2.5 < bd) { bd = along + side * 2.5; best = it }
        }
        if (best) select(best.name, false)
    }
    Item {
        id: keys
        Keys.onPressed: (e) => {
            const cmd = e.modifiers & (Qt.MetaModifier | Qt.ControlModifier), l = desk.chosen(), many = UiState.quickOpen && l.length > 1
            e.accepted = true
            if (e.key === Qt.Key_Space) { if (UiState.quickOpen) UiState.quickKey("cerrar"); else desk.peek(!!(e.modifiers & Qt.AltModifier)) }
            else if (e.key === Qt.Key_Y && cmd) { if (UiState.quickOpen) UiState.quickKey("cerrar"); else desk.peek(false) }
            else if (e.key === Qt.Key_Escape) { if (UiState.quickOpen) UiState.quickKey("cerrar"); else desk.selected = ({}) }
            else if ((e.key === Qt.Key_Down || e.key === Qt.Key_O) && cmd) l.forEach(it => Quick.open(it.filePath))
            else if (e.key === Qt.Key_Right) { if (many) UiState.quickKey("siguiente"); else desk.moveSel(1, 0) }
            else if (e.key === Qt.Key_Left) { if (many) UiState.quickKey("anterior"); else desk.moveSel(-1, 0) }
            else if (e.key === Qt.Key_Down) desk.moveSel(0, 1)
            else if (e.key === Qt.Key_Up) desk.moveSel(0, -1)
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_F2) && l.length === 1) { desk.renaming = l[0].index; UiState.desktopKeyboard = true }
            else if (e.key === Qt.Key_Delete || (e.key === Qt.Key_Backspace && cmd)) { if (fm.trash(l.map(it => it.filePath)) > 0) Sounds.play("trash"); fm.reload() }
            else if (e.key === Qt.Key_Z && cmd) { fm.undo(); fm.reload() }
            else e.accepted = false
        }
    }
    // Arrastrar un icono sobre una carpeta del escritorio: la carpeta se resalta y, al soltar, el icono vuela dentro
    property string dropOn: ""
    // Mover, copiar o tirar a la papelera; la carpeta se recarga (y con ella los iconos: el que voló vuelve a su
    // sitio si algo falla). Se llama desde el propio icono, que se destruye al recargar: aquí no queda nada después.
    function drop(src, dir, copy, trash) {
        const ok = trash ? fm.trashFile(src) : fm.transfer(src, dir, copy)
        if (!ok) fm.reload()
    }
    function folderUnder(src) {
        const cx = src.x + src.width / 2, cy = src.y + desk.iconY + desk.iconS / 2
        for (let i = 0; i < icons.count; ++i) {
            const it = icons.itemAt(i)
            if (it && it !== src && it.dropPath !== "" && cx > it.x && cx < it.x + it.width && cy > it.y && cy < it.y + desk.labelY) return it
        }
        for (let i = 0; i < volIcons.count; ++i) {
            const it = volIcons.itemAt(i)
            if (it && it !== src && it.dropPath !== "" && cx > it.x && cx < it.x + it.width && cy > it.y && cy < it.y + desk.labelY) return it
        }
        return null
    }
    onRenamingChanged: if (renaming < 0) { UiState.desktopKeyboard = false; keys.forceActiveFocus() }
    property var info: null
    Connections {
        target: Quick
        function onPasteReady(dir, from) { fm.bring(from, dir, true) }
        function onMeasured(path, text) { if (desk.info && desk.info.file === path) desk.info = Object.assign({}, desk.info, { size: text }) }
    }
    // Panel «Obtener información» (como el del Finder): vidrio con nombre, tipo, tamaño, fechas y ubicación
    Item {
        id: infoBox
        readonly property bool on: desk.info !== null && desk.info.name !== undefined
        property var inf: null                                  // se apaga con lo que decía
        Binding on inf { when: infoBox.on; value: desk.info; restoreMode: Binding.RestoreNone }
        opacity: on ? 1 : 0; visible: opacity > 0; enabled: on
        Behavior on opacity { id: bh1; NumberAnimation { duration: bh1.targetValue === 1 ? Theme.tFast : Theme.tPress } }
        transform: Translate { y: (1 - infoBox.opacity) * -px(6) }
        z: 50; width: px(300); height: infoCol.height + px(28)
        x: (desk.width - width) / 2; y: (desk.height - height) / 3
        Glass { anchors.fill: parent; radius: px(14); tintBoost: 0.45 }
        Column {
            id: infoCol; x: px(16); y: px(14); width: parent.width - px(32); spacing: px(6)
            Text { text: infoBox.inf ? infoBox.inf.name : ""; color: Theme.label; font.family: Theme.font; font.pixelSize: px(15); font.weight: Font.Bold; width: parent.width; elide: Text.ElideMiddle }
            Text { text: infoBox.inf ? infoBox.inf.kind + " · " + infoBox.inf.size : ""; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12) }
            Line { width: parent.width; color: Theme.separator }
            Repeater {
                model: infoBox.inf ? [[qsTr("Ubicación"), infoBox.inf.path], [qsTr("Creado"), infoBox.inf.created], [qsTr("Modificado"), infoBox.inf.modified]] : []
                Row { required property var modelData; spacing: px(8)
                      Text { width: px(80); text: modelData[0]; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12); horizontalAlignment: Text.AlignRight }
                      Text { width: infoCol.width - px(88); text: modelData[1]; color: Theme.label; font.family: Theme.font; font.pixelSize: px(12); wrapMode: Text.Wrap } }
            }
        }
        Rectangle { x: parent.width - px(30); y: px(10); width: px(20); height: width; radius: width / 2; color: ixm.pressed ? Theme.fillPressed : ixm.containsMouse ? Theme.fillHover : Theme.fill
                    Behavior on color { ColorAnimation { duration: Theme.cHover } }
                    Icon { anchors.centerIn: parent; name: "window-close-symbolic"; size: px(12); color: Theme.label }
                    MouseArea { id: ixm; anchors.fill: parent; anchors.margins: -px(4); hoverEnabled: true; onClicked: desk.info = null } }
    }
    Rectangle { id: band; opacity: bg.banding ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                color: Qt.rgba(1, 1, 1, 0.12); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.5); radius: 2 }

    // Pilas: tres hojas desplazadas con el primer archivo encima y el nombre del tipo (como macOS)
    Keyed { id: kStacks; list: desk.plan.stacks; key: "key"; linger: Theme.tBase }
    Repeater {
        model: kStacks.model
        Item {
            id: st
            required property string k
            required property bool out
            readonly property var modelData: kStacks.map[k]
            property bool born: kStacks.quiet
            Component.onCompleted: born = true
            opacity: born && !out ? 1 : 0; enabled: !out
            Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            readonly property bool isOpen: desk.openStack === modelData.key
            x: desk.defaultPos(modelData.slot + desk.nv).x; y: desk.defaultPos(modelData.slot + desk.nv).y
            Behavior on x { enabled: desk.settled; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            Behavior on y { enabled: desk.settled; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            width: desk.cellW; height: desk.cellH
            Plate { t: st.isOpen ? 1 : 0 }
            FileGlyph { visible: st.modelData.third !== ""; x: (parent.width - width) / 2 + px(8); y: px(3); rotation: 8; kind: st.modelData.third; path: ""; width: px(56); height: px(56); opacity: 0.85 }
            FileGlyph { x: (parent.width - width) / 2 + px(4); y: px(5); rotation: 4; kind: st.modelData.second; path: ""; width: px(58); height: px(58); opacity: 0.92 }
            FileGlyph { visible: opacity > 0; opacity: st.modelData.kind !== "imagen" ? 1 : 1 - sthumb.opacity; anchors.horizontalCenter: parent.horizontalCenter; y: desk.iconY; kind: st.modelData.kind; path: st.modelData.first; width: desk.iconS; height: desk.iconS }
            Rectangle { visible: opacity > 0; opacity: sthumb.opacity; anchors.centerIn: sthumb; width: sthumb.paintedWidth + px(4); height: sthumb.paintedHeight + px(4); color: "white"; radius: px(2) }
            FadeImage { id: sthumb; visible: opacity > 0; anchors.horizontalCenter: parent.horizontalCenter; y: px(9); width: px(56); height: px(54)
                    fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(width, height); source: st.modelData.kind === "imagen" ? Quick.mini(st.modelData.first, "encaja") : "" }
            DeskLabel { anchors.horizontalCenter: parent.horizontalCenter; y: desk.labelY; maxW: desk.cellW - px(6); pixelSize: px(13); text: st.modelData.name; light: desk.lightWall; busy: desk.busyWall }
            MouseArea { anchors.fill: parent; onClicked: desk.openStack = st.isOpen ? "" : st.modelData.key }
        }
    }
    // Fondo de lo elegido (0–1) y de la carpeta que va a recibir (hasta 2): se funde de uno a otro
    component Plate: Rectangle {
        property real t: 0
        anchors.horizontalCenter: parent.horizontalCenter; y: px(1); width: px(70); height: px(68); radius: px(8)
        Behavior on t { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
        visible: t > 0
        color: Qt.rgba(1, 1, 1, 0.16 * Math.min(1, t) + 0.12 * Math.max(0, t - 1)); border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.3 * Math.min(1, t) + 0.4 * Math.max(0, t - 1))
    }
    Keyed { id: kVols; list: desk.vols; key: "id"; linger: Theme.tBase }
    Repeater {
        id: volIcons
        model: kVols.model
        delegate: Item {
            id: vo
            required property string k
            required property bool out
            readonly property var modelData: kVols.map[k]
            readonly property int index: desk.vols.findIndex(v => String(v.id) === k)
            readonly property string name: "vol:" + (modelData.uuid || modelData.id)
            readonly property string dropPath: out ? "" : modelData.path
            readonly property bool dropHere: desk.dropOn !== "" && desk.dropOn === name
            property point spot                       // al expulsarla se apaga donde estaba
            Binding on spot { when: vo.index >= 0; value: desk.volSpots[vo.index] || desk.defaultPos(Math.max(0, vo.index)); restoreMode: Binding.RestoreNone }
            function place() { x = Qt.binding(() => spot.x); y = Qt.binding(() => spot.y) }
            function flyTo(p, done) { done() }
            function bump(done) { done() }
            x: spot.x; y: spot.y; z: vma.drag.active ? 10 : 0
            width: desk.cellW; height: desk.cellH
            enabled: !out
            opacity: out ? 0 : modelData.mounted ? 1 : 0.55
            Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            Behavior on x { enabled: desk.settled && !vma.drag.active; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            Behavior on y { enabled: desk.settled && !vma.drag.active; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            // Aparece creciendo, como al conectar un disco en macOS
            Component.onCompleted: volIn.start()
            NumberAnimation { id: volIn; target: vo; property: "scale"; from: 0.5; to: 1; duration: Theme.tSlow; easing: Theme.springSnappy }
            Plate { t: vo.dropHere ? 2 : desk.isSel(vo.name) ? 1 : 0 }
            FadeImage { anchors.horizontalCenter: parent.horizontalCenter; y: desk.iconY; width: desk.iconS; height: desk.iconS; sourceSize: Qt.size(width * 2, height * 2)
                    source: { const k = vo.modelData.kind, n = k === "red" ? ["folder-remote", "network-server"] : k === "cd" ? ["media-optical", "drive-optical"] : k === "tarjeta" ? ["media-flash", "drive-removable-media"] : ["drive-removable-media-usb", "drive-removable-media"]
                              return Quick.mini(Quick.iconPath(n[0]) || Quick.iconPath(n[1]) || Quick.iconPath("drive-harddisk")) } }
            DeskLabel { anchors.horizontalCenter: parent.horizontalCenter; y: desk.labelY; maxW: desk.cellW - px(6); pixelSize: px(13)
                        text: vo.modelData.name; selected: desk.isSel(vo.name); light: desk.lightWall; busy: desk.busyWall }
            MouseArea {
                id: vma
                anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                drag.target: vo; drag.threshold: px(6)
                function overTrash() { const p = vo.mapToItem(null, vo.width / 2, vo.height / 2), r = UiState.trashRect
                                       return vo.modelData.canEject && r.width > 0 && p.x > r.x - 10 && p.x < r.x + r.width + 10 && p.y > r.y - 20 }
                onPressed: (m) => { if (!desk.isSel(vo.name)) desk.select(vo.name, m.modifiers & Qt.ControlModifier) }
                onPositionChanged: if (drag.active) UiState.trashHover = overTrash()
                onReleased: {
                    if (!drag.active) return
                    UiState.trashHover = false
                    // Soltarla en la Papelera la expulsa, como en macOS
                    if (overTrash()) Volumes.eject(vo.modelData.id); else desk.savePos(vo.name, vo.x, vo.y)
                    Qt.callLater(vo.place)          // ya sin arrastrar: si vuelve a su sitio, vuelve deslizándose
                }
                onDoubleClicked: Volumes.open(vo.modelData.id)
                onClicked: (m) => {
                    if (m.button !== Qt.RightButton) return
                    const l = [{ label: qsTr("Abrir"), cmd: "bc:volOpen:" + vo.modelData.id }]
                    if (vo.modelData.canEject) l.push({ sep: true }, { label: qsTr("Expulsar «%1»").arg(vo.modelData.name), cmd: "bc:volEject:" + vo.modelData.id })
                    UiState.openContextMenu(l, vo.mapToItem(null, m.x, m.y))
                }
            }
        }
    }
    Connections { target: Volumes; function onOpened(id, path) { Launcher.launch("archivos", path) } function onPasswordNeeded(id, name, wrong) { if (!wrong) Launcher.launch("archivos", "disco:" + id) } }
    Repeater {
        id: icons
        model: fm
        delegate: Item {
            id: ic
            required property int index
            required property string name
            required property string filePath
            required property string kind
            readonly property var saved: desk.layout["icono:" + name]
            readonly property bool stacked: desk.auto && desk.plan.slot[name] !== undefined
            readonly property bool tucked: stacked && desk.plan.hidden[name] === true     // dentro de una pila cerrada
            readonly property point spot: stacked ? desk.defaultPos(desk.plan.slot[name] + desk.nv) : saved ? Qt.point(saved[0] * desk.s, saved[1] * desk.s) : desk.defaultPos(index + desk.nv)
            // Arrastrar rompe el enlace de x e y: se rehace al soltar (si no, «Arreglar» u «Ordenar por» no lo movían)
            function place() { x = Qt.binding(() => spot.x); y = Qt.binding(() => spot.y) }
            x: spot.x; y: spot.y
            Behavior on x { enabled: desk.settled && !ima.drag.active && !flyAnim.running; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            Behavior on y { enabled: desk.settled && !ima.drag.active && !flyAnim.running; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            visible: opacity > 0.01
            // Lo que llega con el escritorio ya puesto entra con un fundido; lo que va a la papelera por el menú se apaga antes
            property bool born: !desk.settled
            property bool leaving: false
            Component.onCompleted: born = true
            opacity: tucked || leaving || !born ? 0 : 1
            scale: tucked || leaving ? 0.6 : 1
            Behavior on opacity { enabled: !flyAnim.running; NumberAnimation { duration: Theme.tBase } }
            Behavior on scale { enabled: !flyAnim.running && !bumpAnim.running; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            width: desk.cellW; height: desk.cellH
            readonly property string dropPath: kind === "carpeta" ? filePath : ""
            readonly property bool dropHere: desk.dropOn !== "" && desk.dropOn === name
            z: ima.drag.active || flyAnim.running ? 10 : 0
            // Vuelo al soltar (a una carpeta o a la Papelera del Dock): encoge y se desvanece camino del destino
            property var afterFly: null
            function flyTo(p, done) { flyAnim.tx = p.x - width / 2; flyAnim.ty = p.y - desk.iconY - desk.iconS / 2; afterFly = done; flyAnim.start() }
            ParallelAnimation {
                id: flyAnim
                property real tx; property real ty
                NumberAnimation { target: ic; property: "x"; to: flyAnim.tx; duration: Theme.tBase; easing.type: Easing.InOutCubic }
                NumberAnimation { target: ic; property: "y"; to: flyAnim.ty; duration: Theme.tBase; easing.type: Easing.InOutCubic }
                NumberAnimation { target: ic; property: "scale"; to: 0.2; duration: Theme.tBase; easing.type: Easing.InCubic }
                NumberAnimation { target: ic; property: "opacity"; to: 0; duration: Theme.tBase; easing.type: Easing.InQuad }
                onFinished: if (ic.afterFly) ic.afterFly()
            }
            // Rebote de la carpeta que recibe el archivo
            property var afterBump: null
            function bump(done) { afterBump = done; bumpAnim.start() }
            SequentialAnimation {
                id: bumpAnim
                NumberAnimation { target: ic; property: "scale"; to: 1.14; duration: Theme.tFast; easing: Theme.springSmooth }
                NumberAnimation { target: ic; property: "scale"; to: 1; duration: Theme.tSlow; easing: Theme.springSnappy }
                onFinished: if (ic.afterBump) ic.afterBump()
            }
            Plate { t: ic.dropHere ? 2 : desk.isSel(ic.name) ? 1 : 0 }
            FileGlyph { opacity: 1 - dthumb.opacity; visible: opacity > 0; anchors.horizontalCenter: parent.horizontalCenter; y: desk.iconY; kind: ic.kind; path: ic.filePath; width: desk.iconS; height: desk.iconS }
            Rectangle { opacity: dthumb.opacity; visible: opacity > 0; anchors.centerIn: dthumb; width: dthumb.paintedWidth + px(4); height: dthumb.paintedHeight + px(4); color: "white"; radius: px(2) }
            Image { id: dthumb; opacity: status === Image.Ready ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    anchors.horizontalCenter: parent.horizontalCenter; y: px(9); width: px(58); height: px(54)
                    fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize: Qt.size(width, height); source: ic.kind === "imagen" ? Quick.mini(ic.filePath, "encaja") : "" }
            DeskLabel { visible: desk.renaming !== ic.index; anchors.horizontalCenter: parent.horizontalCenter; y: desk.labelY; maxW: desk.cellW - px(6); pixelSize: px(13)
                        text: ic.name; selected: desk.isSel(ic.name); light: desk.lightWall; busy: desk.busyWall }
            // Renombrar: caja opaca con anillo de enfoque, como en el Finder
            Rectangle {
                visible: desk.renaming === ic.index
                onVisibleChanged: if (visible) renIn.restart()
                NumberAnimation on opacity { id: renIn; running: false; from: 0; to: 1; duration: Theme.tFast }
                anchors.horizontalCenter: parent.horizontalCenter; y: desk.labelY - px(2)
                width: Math.min(desk.cellW, Math.max(px(40), ren.contentWidth + px(14))); height: ren.contentHeight + px(5); radius: px(4)
                color: Theme.tone("#1E1E1E", "white"); border.width: Math.max(1, px(2)); border.color: Theme.selection
                TextInput {
                    cursorDelegate: TextCursor {}
                    id: ren; visible: parent.visible; anchors.centerIn: parent; width: parent.width - px(8)
                    horizontalAlignment: Text.AlignHCenter; color: Theme.label; selectionColor: Theme.textSelection; selectedTextColor: Theme.label; selectByMouse: true
                    font.family: Theme.font; font.pixelSize: px(13); clip: true
                    onVisibleChanged: if (visible) { text = ic.name; forceActiveFocus(); const d = text.lastIndexOf("."); select(d > 0 ? d : text.length, 0) }
                    onAccepted: { if (text !== "" && text !== ic.name) fm.renameAt(ic.index, text); desk.renaming = -1; fm.reload() }
                    Keys.onEscapePressed: desk.renaming = -1
                    onActiveFocusChanged: if (!activeFocus && visible) accepted()
                }
            }
            MouseArea {
                id: ima
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                drag.target: ic; drag.threshold: px(6)
                onPressed: (m) => { if (!desk.isSel(ic.name) || (m.modifiers & Qt.ControlModifier)) desk.select(ic.name, m.modifiers & Qt.ControlModifier) }
                // Soltar sobre la Papelera del Dock: a la papelera (como macOS); si no, se guarda la nueva posición
                function overTrash() { const p = ic.mapToItem(null, ic.width / 2, ic.height / 2); const r = UiState.trashRect
                                       return r.width > 0 && p.x > r.x - 10 && p.x < r.x + r.width + 10 && p.y > r.y - 20 }
                onPositionChanged: if (drag.active) {
                    UiState.trashHover = overTrash()
                    const f = UiState.trashHover ? null : desk.folderUnder(ic)
                    desk.dropOn = f ? f.name : ""
                }
                onReleased: (m) => {
                    if (!drag.active) return
                    const t = overTrash(), f = desk.folderUnder(ic), src = ic.filePath
                    const copy = (m.modifiers & (Qt.AltModifier | Qt.ControlModifier)) !== 0
                    UiState.trashHover = false; desk.dropOn = ""
                    if (t) {
                        const r = UiState.trashRect, p = desk.mapFromItem(null, r.x + r.width / 2, r.y + r.height / 2)
                        Sounds.play("trash")
                        ic.flyTo(p, () => desk.drop(src, "", false, true))
                    } else if (f) {
                        const dir = f.dropPath
                        ic.flyTo(Qt.point(f.x + f.width / 2, f.y + desk.iconY + desk.iconS / 2), () => f.bump(() => desk.drop(src, dir, copy, false)))
                    } else {          // con pilas u orden automático vuelve a su casilla; si no, se queda donde se suelta
                        if (!ic.stacked) { const p = desk.snap ? desk.snapPos(ic.x, ic.y, desk.takenBy(ic)) : ic; desk.savePos(ic.name, p.x, p.y) }
                        Qt.callLater(ic.place)      // ya sin arrastrar: si vuelve a su casilla, vuelve deslizándose
                    }
                }
                onDoubleClicked: Quick.open(ic.filePath)
                onClicked: (m) => {
                    if (m.button !== Qt.RightButton) return
                    UiState.openContextMenu([
                        { label: qsTr("Abrir"), cmd: "bc:open:" + ic.filePath }, { label: qsTr("Vista rápida"), cmd: "bc:desktopPeek" },
                        { label: qsTr("Mover a la papelera"), cmd: "bc:desktopTrash:" + ic.index }, { sep: true },
                        { label: qsTr("Obtener información"), cmd: "bc:desktopInfo:" + ic.filePath },
                        { label: qsTr("Renombrar"), cmd: "bc:desktopRename:" + ic.index },
                        { label: qsTr("Copiar «%1»").arg(ic.name), cmd: "bc:desktopCopy:" + ic.filePath },
                        { label: qsTr("Pegar"), cmd: "bc:desktopPaste" }, { sep: true },
                        { label: qsTr("Mostrar en Archivos"), cmd: "bc:desktopShow:" + ic.filePath }
                    ], ic.mapToItem(null, m.x, m.y))
                }
            }
        }
    }
    Timer { id: away; interval: Theme.tBase; property string path
            onTriggered: { if (fm.trashFile(path)) Sounds.play("trash"); else for (let i = 0; i < icons.count; ++i) icons.itemAt(i).leaving = false; fm.reload() } }
    Connections {
        target: UiState
        function onCommand(kind, arg) {
            if (kind !== "bc") return
            if (arg === "desktopNewFolder") { let n = qsTr("carpeta sin título"), i = 2; while (!fm.newFolder(n) && i < 50) n = qsTr("carpeta sin título %1").arg(i++); fm.reload() }
            else if (arg === "desktopPeek") desk.peek(false)
            else if (arg.indexOf("volOpen:") === 0) Volumes.open(arg.substring(8))
            else if (arg.indexOf("volEject:") === 0) Volumes.eject(arg.substring(9))
            else if (arg === "desktopStacks") desk.setStacks(!desk.stacks)
            else if (arg.indexOf("desktopOrder:") === 0) { desk.setKey("orden", arg.substring(13)); if (arg.length === 13) desk.setKey("cuadricula", false) }
            else if (arg === "desktopSnap") { const on = !desk.snap; desk.setKey("orden", ""); desk.setKey("cuadricula", on); if (on) desk.cleanUp() }
            else if (arg === "desktopClean") desk.cleanUp()
            else if (arg === "desktopSort") { const l = Object.assign({}, desk.layout); for (const k in l) if (k.indexOf("icono:") === 0) delete l[k]; Settings.widgetLayout = JSON.stringify(l) }
            else if (arg.indexOf("desktopTrash:") === 0) {
                const it = icons.itemAt(parseInt(arg.substring(13))), f = it ? it.filePath : ""
                if (f === "") return
                it.leaving = true
                away.path = f; away.restart()
            }
            else if (arg.indexOf("open:") === 0) Quick.open(arg.substring(5))
            else if (arg.indexOf("desktopCopy:") === 0) Quick.copyFiles([arg.substring(12)])
            else if (arg === "desktopPaste") Quick.pasteFilesInto(fm.path)
            else if (arg.indexOf("desktopRename:") === 0) { desk.renaming = parseInt(arg.substring(14)); UiState.desktopKeyboard = true }
            else if (arg.indexOf("desktopShow:") === 0) Launcher.launch("archivos", "mostrar:" + arg.substring(12))
            else if (arg.indexOf("desktopInfo:") === 0) { const p = arg.substring(12), i = Quick.fileInfo(p); i.file = p; desk.info = i; if (i.dir) Quick.measure(p) }
            else if (arg === "toggleWidgets") Settings.widgets = !Settings.widgets
        }
    }
}
