import QtQuick
import QtQuick.Window
import BCShell

// Dock Golden Gate (captura): placa de vidrio centrada abajo, iconos uniformes, punto bajo las apps abiertas,
// separador fino y, tras él, ventanas minimizadas, pila de Descargas y Papelera.
// Ampliación por proximidad (coseno), rebote al abrir, reordenar arrastrando, menú contextual y ocultación automática.
Item {
    id: dock
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    // Si no cabe a lo largo de la pantalla (muchas apps abiertas o Dock a un lado), encoge entero, como macOS
    readonly property int cells: items.length + minimized.length + 2
    readonly property real natural: 2 * px(Theme.dockPadX) + cells * px(Theme.dockPitch) + (recents.length > 0 ? 2 : 1) * (2 * px(Theme.dockSeparatorGap) + 1)
    readonly property real fit: width > 0 ? Math.max(0.3, Math.min(1, (width - px(12)) / natural)) : 1
    readonly property real bs: Math.floor(px(Theme.dockIcon) * fit)                  // tamaño base del icono
    readonly property real gap: Math.max(1, Math.floor(px(Theme.dockPitch - Theme.dockIcon) * fit))
    readonly property real padX: Math.floor(px(Theme.dockPadX) * fit)
    readonly property real padY: Math.floor(px(Theme.dockPadY) * fit)
    readonly property real sepGap: Math.floor(px(Theme.dockSeparatorGap) * fit)
    readonly property real plateH: bs + 2 * padY
    readonly property real sepW: sepGap * 2 + px(Theme.dockSeparatorW)
    readonly property real maxIcon: bs * (1 + Theme.dockMagnify)
    // Dock a un lado (Ajustes ▸ Escritorio y Dock ▸ Posición): el Panel gira el Dock entero ±90° y aquí se enderezan
    // iconos y etiquetas; abajo, «turn» es 0
    property real turn: 0
    readonly property bool vertical: turn !== 0
    // A la derecha: además se refleja (para que el primer icono quede arriba, como macOS) y cada icono se vuelve a reflejar
    property bool mirrored: false
    transform: Scale { origin.x: dock.width / 2; origin.y: dock.height / 2; yScale: dock.mirrored ? -1 : 1 }
    signal launch(string kind, string name)
    signal launchDesktop(string id, string name)

    // ---- Modelo ------------------------------------------------------------------------------
    readonly property var defaultApps: ["archivos", "lanzador", "navegador", "correo", "app:bc-calendar", "notas", "calculadora", "vista", "fotos", "musica", "terminal", "monitor", "tienda", "ajustes"]
    readonly property var pinnedKinds: Settings.dockApps.length > 0 ? Settings.dockApps : defaultApps
    // Arrastre para reordenar (como macOS): los demás iconos se apartan al hueco; soltar muy arriba lo quita del Dock
    property int dragFrom: -1
    property int dragTo: -1
    property bool dragOut: false
    onDragOutChanged: Pointer.show(dragOut ? "desaparecer" : "")      // la nubecita junto a la flecha: al soltar, desaparece
    property point poofAt: Qt.point(0, 0)
    // Nube de humo «poof» de macOS al sacar un icono del Dock: bocanadas que crecen y se desvanecen
    Item {
        id: poof
        z: 100; width: 1; height: 1
        property real t: 1
        visible: t < 1
        function play(px, py) { x = px; y = Math.max(dock.bs * 0.6, py); anim.restart() }   // dentro de la superficie del Dock
        NumberAnimation { id: anim; target: poof; property: "t"; from: 0; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth }
        Repeater {
            model: 7
            Rectangle {
                required property int index
                readonly property real a: index / 7 * Math.PI * 2
                readonly property real r: dock.bs * (0.15 + 0.55 * poof.t)
                width: dock.bs * (0.35 + 0.45 * poof.t); height: width; radius: width / 2
                x: Math.cos(a) * r - width / 2; y: Math.sin(a) * r * 0.8 - width / 2 - dock.bs * 0.3 * poof.t
                color: Theme.tone(Qt.rgba(0.92, 0.93, 0.96, 1), Qt.rgba(0.85, 0.86, 0.9, 1))
                opacity: (1 - poof.t) * 0.85
            }
        }
    }
    readonly property var kindNames: ({ archivos: qsTr("Archivos"), lanzador: qsTr("Aplicaciones"), navegador: qsTr("Firefox"),
                                        terminal: qsTr("Terminal"), tienda: qsTr("Tienda"), ajustes: qsTr("Ajustes del Sistema"),
                                        monitor: qsTr("Monitor de Actividad"), musica: qsTr("Música"), notas: qsTr("Notas"),
                                        calculadora: qsTr("Calculadora"), vista: qsTr("Vista previa"), fotos: qsTr("Fotos"), copias: qsTr("Copias de seguridad"),
                                        contrasenas: qsTr("Contraseñas"), camara: qsTr("Cámara"), correo: qsTr("Correo"), contactos: qsTr("Contactos") })
    function appIdOf(kind) {
        if (kind.indexOf("app:") === 0) return kind.substring(4)
        if (kind === "terminal") return "bc-terminal"
        return Launcher.appIdFor(kind)
    }
    // Tienda instalando: barra de progreso indeterminada bajo su icono (solo se comprueba mientras está abierta)
    property bool storeBusy: false
    Timer { interval: 900; repeat: true; running: dock.isRunning("tienda") || dock.storeBusy; onTriggered: dock.storeBusy = Quick.storeBusy() }
    // Globo rojo de macOS: avisos pendientes de cada app en el Centro de notificaciones
    function badgeFor(name) {
        if (!name) return 0
        if (name === kindNames.correo) return MailWatch.unread
        let n = 0; const h = Notifications.history || []
        for (let i = 0; i < h.length; ++i) if (h[i].app === name) n++
        return n
    }
    function isRunning(kind, open) {
        const ids = open || Sway.appIds
        if (kind === "terminal") return AppMenus.terminals.some(t => ids.indexOf(t) >= 0)
        const id = appIdOf(kind)
        return id !== "" && ids.indexOf(id) >= 0
    }
    readonly property var items: {
        Apps.count                     // app recién instalada: su icono y su nombre, sin volver a entrar
        return entries(Sway.windows).concat(recents)
    }
    function entries(windows) {
        const out = [], seen = {}
        for (const k of pinnedKinds) {
            if (k.indexOf("app:") === 0) { const info = Apps.infoFor(k.substring(4)); out.push({ key: k, kind: "", appId: k.substring(4), icon: info.iconPath || "", name: info.name || k.substring(4), pinned: true }) }
            else out.push({ key: k, kind: k, appId: appIdOf(k), icon: "", name: kindNames[k] || k, pinned: true })
            seen[appIdOf(k)] = true
        }
        const once = id => { if (AppMenus.terminals.indexOf(id) >= 0) for (const t of AppMenus.terminals) seen[t] = true; else seen[id] = true }
        if (seen["bc-terminal"]) once("bc-terminal")
        // Apps abiertas que no están en el Dock (como en macOS: a la derecha de las fijadas)
        for (const w of windows) {
            if (seen[w.appId] || w.appId === "" || w.dialog) continue      // «Guardar como» es de su app
            once(w.appId)
            const info = Apps.infoFor(w.appId)
            out.push({ key: "app:" + w.appId, kind: "", appId: w.appId, icon: info.iconPath || "", name: info.name || AppMenus.nameFor(w.appId), pinned: false })
        }
        return out
    }
    readonly property int recentStart: items.length - recents.length
    // Apps recientes (como «Mostrar apps sugeridas y recientes en el Dock» de macOS): las 3 últimas no fijadas
    property var _seenIds: []
    Connections {
        target: Sway
        function onWindowsChanged() {
            // Uso de cada app (sugerencias de Aplicaciones): cuenta al aparecer su primera ventana, se abra desde donde se abra
            const now = [...new Set(Sway.windows.map(w => w.appId).filter(a => a))]
            for (const a of now) if (dock._seenIds.indexOf(a) < 0) { const i = Apps.infoFor(a); if (i.id) Apps.noteUse(i.id) }
            dock._seenIds = now
            if (!Settings.dockShowRecent) return
            const pinnedIds = dock.pinnedKinds.map(k => dock.appIdOf(k)).concat(AppMenus.terminals)
            let rec = Settings.dockRecent.slice(), changed = false
            for (const w of Sway.windows) {
                if (!w.appId || pinnedIds.indexOf(w.appId) >= 0 || w.appId.indexOf("bc-") === 0) continue
                if (rec[0] !== w.appId) { rec = [w.appId].concat(rec.filter(x => x !== w.appId)).slice(0, 3); changed = true }
            }
            if (changed) Settings.dockRecent = rec
        }
    }
    readonly property var recents: !Settings.dockShowRecent ? [] : Settings.dockRecent.filter(id => Sway.appIds.indexOf(id) < 0).map(id => {
        Apps.count; const info = Apps.infoFor(id)
        return { key: "app:" + id, kind: "", appId: id, icon: info.iconPath || "", name: info.name || AppMenus.nameFor(id), pinned: false, recent: true }
    }).filter(r => r.icon !== "")
    property var minimized: Sway.windows.filter(w => w.minimized && !w.hidden)     // las ocultas con ⌘H no dejan miniatura
    readonly property int nRight: minimized.length + 2            // minimizadas + Descargas + Papelera
    readonly property real sep2: recents.length > 0 ? sepW : 0      // separador de la sección de recientes
    readonly property int nMin: minimized.length
    // Las celdas se conservan entre cambios (antes se volvían a crear todas con cada ventana que se abría o cambiaba de
    // título: se cortaba el rebote y las miniaturas crecían otra vez). Al llegar o irse una, la placa se ensancha y cada
    // icono va a su sitio: `slack` es lo que le falta a la placa; `Slide`, lo que le falta a cada pieza
    Keyed { id: kApps; list: dock.items; key: "key"; linger: Theme.tSlow; view: dock }
    Keyed { id: kMin; list: dock.minimized; key: "id"; linger: Theme.tSlow; view: dock }
    function posOf(list, key, k) { for (let i = 0; i < list.length; ++i) if (String(list[i][key]) === k) return i; return -1 }
    property bool live: false
    Timer { interval: 1500; running: UiState.arrive === 1; onTriggered: dock.live = true }      // nada de esto al arrancar
    // Medidas de las que depende todo lo demás: si cambian ellas (tamaño del Dock, pantalla), nada se retrasa
    function measures() { return bs + "," + gap + "," + padX + "," + sepW + "," + width }
    component Slide: QtObject {
        id: sl
        property real at                // dónde le toca estar
        property real off: 0
        property real _at
        property string _m: "-"
        property NumberAnimation anim: NumberAnimation { target: sl; property: "off"; to: 0; duration: Theme.tSlow; easing: Theme.springSmooth }
        function go() { if (Theme.reduced) off = 0; else anim.restart() }
        onAtChanged: { const m = dock.measures(); if (m === _m && dock.live && dock.visible) { anim.stop(); off += _at - at; go() } _at = at; _m = m }
    }
    Slide { id: plateSl; at: dock.baseW }
    readonly property real slack: plateSl.off
    readonly property real baseW: 2 * padX + (items.length + nRight) * (bs + gap) - gap + sepW + sep2
    readonly property real baseLeft: (width - baseW) / 2

    // Punto del menú contextual en coordenadas de pantalla (la superficie del Dock está pegada abajo):
    // centrado sobre el icono y justo encima, como en macOS
    function menuPoint(cell) {
        const p = cell.mapToItem(null, cell.width / 2, 0)
        // Por encima del icono ya ampliado: al pulsar puede estar aún creciendo, y el menú le tapaba la mitad de arriba
        const big = hoverX >= 0 && Theme.dockMagnify > 0 ? maxIcon : cell.sz
        return Qt.point(p.x - px(110), p.y + Math.min(0, plateH - padY - big) + (UiState.sh - dock.height) - px(6))
    }

    // ---- Ampliación --------------------------------------------------------------------------
    property real hoverX: -1
    // Intensidad de la ampliación (0–1): sube rápido al entrar y baja suave al salir, como macOS
    property real mag: 0
    Behavior on mag { NumberAnimation { duration: Theme.dur(dock.mag > 0.5 ? 240 : 110); easing: Theme.springSmooth } }
    // ¿El puntero sigue sobre el Dock? (HoverHandler pasivo: no lo «roban» los iconos)
    HoverHandler { id: dockHover }
    function pointerOnDock() {
        if (!dockHover.hovered) return false
        const p = dockHover.point.position, top = plateArea.y - (maxIcon - bs) - px(10)
        return p.x >= plateArea.x - px(4) && p.x <= plateArea.x + plateArea.width + px(4) && p.y >= top
    }                                      // en coordenadas de la disposición base
    readonly property real range: px(Theme.dockMagnifyRange)
    function sizeAt(baseCenter) {
        if (hoverX < 0 || mag <= 0.001 || Theme.dockMagnify <= 0) return bs
        const t = Math.abs(hoverX - baseCenter) / range
        return t >= 1 ? bs : bs * (1 + Theme.dockMagnify * mag * Math.cos(t * Math.PI / 2))
    }
    function sepBefore(i) { return (i >= items.length ? sepW : 0) + (recents.length > 0 && i >= recentStart ? sep2 : 0) }
    function baseCenter(i) { return padX + i * (bs + gap) + bs / 2 + sepBefore(i) }
    // Anchos reales con ampliación: la placa crece hacia ambos lados manteniendo el centro bajo el puntero
    readonly property var sizes: { const a = []; const n = items.length + nRight; for (let i = 0; i < n; ++i) a.push(sizeAt(baseCenter(i))); return a }
    readonly property real realW: { let w = 2 * padX + sepW + sep2 + slack - gap; for (const v of sizes) w += v + gap; return w }
    // Sitio que le toca a una celda con el Dock en reposo, en coordenadas de la superficie
    function placeAt(i) { return baseLeft + baseCenter(i) }
    function realX(i) { let x = padX; for (let k = 0; k < i; ++k) x += sizes[k] + gap; return x + sepBefore(i) }

    // ---- Ocultación automática ---------------------------------------------------------------
    // Como macOS: aparece tras un instante con el puntero en el borde (rozarlo no lo saca) y se va poco después de salir
    readonly property bool wantReveal: hot.containsMouse || plateMa.containsMouse || UiState.dockMenuOpen
    property bool latched: false
    onWantRevealChanged: { if (wantReveal) { hideDelay.stop(); if (!latched) showDelay.restart() } else { showDelay.stop(); if (latched) hideDelay.restart() } }
    Timer { id: showDelay; interval: Theme.reduced ? 0 : 500; onTriggered: dock.latched = true }   // macOS: autohide-delay 0,5 s
    Timer { id: hideDelay; interval: 350; onTriggered: dock.latched = false }
    property bool revealed: !Settings.dockAutohide || latched || UiState.dockMenuOpen
    property real hideShift: revealed ? 0 : plateH + px(Theme.dockBottom) + px(4)
    Behavior on hideShift { NumberAnimation { duration: Theme.d(Theme.durDockHide); easing: Theme.springSmooth } }
    MouseArea { id: hot; anchors.bottom: parent.bottom; width: parent.width; height: px(3); hoverEnabled: true; visible: Settings.dockAutohide }

    // Zona que recibe el puntero (el resto deja pasar los clics a las ventanas)
    readonly property rect inputRect: Settings.dockAutohide && !revealed
        ? Qt.rect(0, height - px(3), width, px(3))
        // Con la ampliación activa, zona FIJA del tamaño del Dock ampliado del todo: antes cambiaba en cada fotograma de
        // la ampliación y el compositor tenía que procesar una región de entrada nueva 60 veces por segundo
        : mag > 0 ? Qt.rect(Math.max(0, (width - baseW) / 2 - 2 * (maxIcon - bs)), height - plateH - px(Theme.dockBottom) - (maxIcon - bs) - px(30),
                            Math.min(width, baseW + 4 * (maxIcon - bs)), plateH + px(Theme.dockBottom) + maxIcon - bs + px(30))
                  : Qt.rect((width - realW) / 2, height - plateH - px(Theme.dockBottom), realW, plateH + px(Theme.dockBottom))
    // Centro del primer hueco de minimizadas (popups)
    readonly property point minimizeTarget: Qt.point((width - baseW) / 2 + baseCenter(items.length + minimized.length), height - plateH / 2 - px(Theme.dockBottom))
    // Centro de la miniatura de una ventana. Si aún no está, donde quedará: el Dock crece un hueco y se recentra
    function targetFor(id) {
        const y = height - padY - bs / 2 - px(Theme.dockBottom), n = items.length, w0 = baseW
        const i = minimized.findIndex(w => w.id === id)
        const at = (k) => padX + k * (bs + gap) + bs / 2 + sepW + sep2
        return i >= 0 ? Qt.point((width - w0) / 2 + at(n + i), y)
                      : Qt.point((width - w0 - bs - gap) / 2 + at(n + minimized.length), y)
    }

    Item {
        id: plateArea
        width: dock.realW; height: dock.plateH
        x: (dock.width - width) / 2
        y: dock.height - height - px(Theme.dockBottom) + dock.hideShift

        Glass { anchors.fill: parent; radius: Math.round(dock.plateH * 0.3); tintBoost: Theme.dark ? 0.05 : -0.14; glint: true; bare: true }
        MouseArea {
            id: plateMa
            anchors.fill: parent; anchors.topMargin: -(dock.maxIcon - dock.bs)
            hoverEnabled: true; acceptedButtons: Qt.NoButton
            onPositionChanged: (m) => { hoverOff.stop(); dock.hoverX = m.x + plateArea.x - dock.baseLeft; dock.mag = 1 }
            // Al pasar a un icono, su MouseArea se queda el puntero y esta «sale»: solo se apaga si de verdad salió del Dock
            onExited: hoverOff.restart()
        }
        // Al salir del Dock la ampliación se desvanece (no salta); si el puntero sigue encima, se comprueba de nuevo
        Timer { id: hoverOff; interval: 60; onTriggered: if (!dock.pointerOnDock()) dock.mag = 0; else restart() }
        // Separador vertical fino
        Item {
            Slide { id: sepSl; at: dock.placeAt(dock.items.length) - dock.sepW }
            x: Math.round(dock.realX(dock.items.length) - dock.sepW + dock.sepGap - dock.gap / 2 + dock.slack / 2 + sepSl.off)
            anchors.verticalCenter: parent.verticalCenter
            width: px(Theme.dockSeparatorW); height: Math.round(dock.plateH * 0.74)
            Line { vertical: true; height: parent.height; color: Theme.tone(Qt.rgba(1, 1, 1, 0.32), Qt.rgba(0, 0, 0, 0.22)) }
            // Arrastrar el separador cambia el tamaño del Dock (cursor de redimensionar), como macOS
            MouseArea {
                anchors.centerIn: parent; width: px(14); height: parent.height
                hoverEnabled: true; preventStealing: true
                cursorShape: dock.vertical ? Qt.SizeHorCursor : Qt.SizeVerCursor
                property point p0
                property int s0
                onPressed: (m) => { p0 = mapToGlobal(m.x, m.y); s0 = Settings.dockSize }
                onPositionChanged: (m) => {
                    if (!pressed) return
                    const g = mapToGlobal(m.x, m.y), pos = Settings.dockPosition
                    const d = pos === "left" ? g.x - p0.x : (pos === "right" ? p0.x - g.x : p0.y - g.y)
                    Settings.dockSize = Math.round(s0 + d / Math.max(0.5, dock.s))
                }
            }
        }

        // Separador de recientes
        Item {
            opacity: dock.recents.length > 0 ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
            Slide { id: recSl; at: dock.placeAt(dock.recentStart) - dock.sep2 }
            x: Math.round(dock.realX(dock.recentStart) - dock.sep2 + dock.sepGap - dock.gap / 2 + dock.slack / 2 + recSl.off)
            anchors.verticalCenter: parent.verticalCenter
            width: px(Theme.dockSeparatorW); height: Math.round(dock.plateH * 0.74)
            Line { vertical: true; height: parent.height; color: Theme.tone(Qt.rgba(1, 1, 1, 0.32), Qt.rgba(0, 0, 0, 0.22)) }
        }
        // Apps
        Repeater {
            model: kApps.model
            delegate: DockCell {
                id: appCell
                required property string k
                required property bool out
                readonly property var modelData: kApps.map[k] || ({})
                readonly property int pos: dock.posOf(dock.items, "key", k)
                onPosChanged: if (pos >= 0) cellIndex = pos
                Component.onCompleted: cellIndex = Math.max(0, pos)
                gone: out
                kind: modelData.kind || ""; icon: modelData.icon || ""; name: modelData.name || ""
                appIdForAttention: modelData.appId || ""
                running: kind !== "" ? dock.isRunning(modelData.kind) : Sway.appIds.indexOf(modelData.appId) >= 0
                onActivated: {
                    if (modelData.kind === "lanzador") { UiState.toggleLaunchpad(); return }
                    if (!running) bounce()
                    if (modelData.kind !== "") dock.launch(modelData.kind, modelData.name)
                    else if (!Sway.focusApp(modelData.appId)) { const i = Apps.infoFor(modelData.appId); if (i.id) dock.launchDesktop(i.id, modelData.name) }
                }
                onContext: (p) => UiState.openContextMenu(dock.appMenu(modelData, running), p)
                dragEnabled: modelData.pinned === true
                onDropped: (dx) => dock.reorder(cellIndex, dx)
            }
        }
        // Minimizadas (miniatura = icono de la app con marca de ventana)
        Repeater {
            model: kMin.model
            delegate: DockCell {
                required property string k
                required property bool out
                readonly property var modelData: kMin.map[k] || ({ id: -1, appId: "", title: "" })
                readonly property int pos: dock.posOf(dock.minimized, "id", k)
                property int slot: 0
                onPosChanged: if (pos >= 0) slot = pos
                Component.onCompleted: slot = Math.max(0, pos)
                cellIndex: dock.items.length + slot
                gone: out
                readonly property var info: { Apps.count; return Apps.infoFor(modelData.appId) }
                kind: modelData.appId.indexOf("bc-") === 0 ? ({ "bc-files": "archivos", "bc-settings": "ajustes", "bc-monitor": "monitor", "bc-store": "tienda", "bc-notes": "notas", "bc-calculator": "calculadora", "bc-preview": "vista", "bc-music": "musica", "bc-photos": "fotos", "bc-backup": "copias", "bc-passwords": "contrasenas", "bc-camera": "camara", "bc-mail": "correo", "bc-contacts": "contactos" })[modelData.appId] || "" : ""
                icon: info.iconPath || ""; name: modelData.title; minimizedWindow: true
                thumb: UiState.minShots[modelData.id] || ""
                flying: UiState.genieId === modelData.id
                appIdForAttention: modelData.appId
                onActivated: UiState.run("bc:restore:" + modelData.id)
                onContext: (p) => UiState.openContextMenu([{ label: qsTr("Abrir"), cmd: "bc:restore:" + modelData.id }, { label: qsTr("Cerrar"), cmd: "bc:close:" + modelData.id }], p)
            }
        }
        // Pila de Descargas
        DockCell {
            cellIndex: dock.items.length + dock.minimized.length
            stack: true; name: qsTr("Descargas")
            onActivated: UiState.toggleStack()
            onContext: (p) => UiState.openContextMenu([{ label: qsTr("Abrir Descargas"), cmd: "sway:exec bc-shell --app files --open " + Files.placePath("downloads") }], p)
        }
        // Papelera
        DockCell {
            cellIndex: dock.items.length + dock.minimized.length + 1
            kind: "papelera"; name: qsTr("Papelera"); trash: true
            // Posición en pantalla para soltar archivos del escritorio encima (el Dock está abajo y centrado)
            readonly property var winRef: Window.window
            function pub() { const p = mapToItem(null, 0, 0); const w = Window.window
                             if (w) UiState.trashRect = Qt.rect(p.x + (w.originX || 0), p.y + (w.originY || 0), width, height) }
            onXChanged: pub(); onWidthChanged: pub()
            Component.onCompleted: pub()
            scale: UiState.trashHover ? 1.18 : 1
            Behavior on scale { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
            onActivated: dock.launch("papelera", qsTr("Papelera"))
            onContext: (p) => UiState.openContextMenu([{ label: qsTr("Abrir"), cmd: "bc:trash:open" }, { label: qsTr("Vaciar papelera…"), cmd: "bc:trash:empty" }], p)
        }
    }

    // ---- Celda ------------------------------------------------------------------------------
    component DockCell: Item {
        id: cell
        property int cellIndex: 0
        property string kind: ""
        property string icon: ""
        property string name: ""
        property bool running: false
        property bool stack: false
        property bool trash: false
        property bool minimizedWindow: false
        property string thumb: ""
        property bool flying: false        // en pleno genio: el hueco está, la miniatura aparece al llegar
        readonly property string iconUrl: icon !== "" ? Theme.app(icon) : Theme.app(":/BCShell/apps/application-default.svg")
        property bool dragEnabled: false
        signal activated()
        signal context(point p)
        signal dropped(real dx)
        readonly property real sz: dock.sizes[cellIndex] || dock.bs
        readonly property real shift: {
            if (dock.dragFrom < 0 || cellIndex === dock.dragFrom || !dragEnabled) return 0
            const f = dock.dragFrom, t = dock.dragTo, step = dock.bs + dock.gap
            if (f < t && cellIndex > f && cellIndex <= t) return -step
            if (f > t && cellIndex >= t && cellIndex < f) return step
            return 0
        }
        property real shiftA: shift
        Behavior on shiftA { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        Slide { id: cellSl; at: dock.placeAt(cell.cellIndex) }
        x: dock.realX(cellIndex) + dragDx + shiftA + dock.slack / 2 + cellSl.off
        // Lo que llega al Dock entra creciendo y lo que se va se encoge (no aparece ni desaparece de golpe)
        property bool gone: false
        property bool poofed: false         // se sacó arrastrando: ya se ha ido con su nubecita
        property bool born: !dock.live || flying
        readonly property bool here: born && !gone
        property real grow: here ? 1 : 0
        Behavior on grow { id: bh1; NumberAnimation { duration: Theme.tSlow; easing: bh1.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
        Timer { running: !cell.born; interval: 1; onTriggered: cell.born = true }
        enabled: !gone
        scale: 0.3 + 0.7 * grow; opacity: flying || poofed && gone ? 0 : Math.min(1, grow * 1.4); visible: opacity > 0; transformOrigin: Item.Bottom
        width: sz; height: dock.plateH
        property real jump: 0
        property real dragDx: 0
        property real dragDy: 0
        z: ma.held ? 10 : 0
        function bounce() { if (!Theme.reduced) bounceAnim.restart() }
        // macOS: la app que pide atención (mensaje nuevo, descarga terminada…) rebota su icono tres veces, más alto
        property string appIdForAttention: ""
        function attention() { if (!Theme.reduced && !bounceAnim.running) attentionAnim.restart() }
        SequentialAnimation {
            id: attentionAnim
            loops: 3
            NumberAnimation { target: cell; property: "jump"; to: dock.bs * 0.75; duration: Theme.tSlow; easing.type: Easing.OutQuad }
            NumberAnimation { target: cell; property: "jump"; to: 0; duration: Theme.tSlow; easing.type: Easing.InQuad }
        }
        Connections {
            target: Sway
            enabled: cell.appIdForAttention !== ""
            function onAttention(appId) { if (appId === cell.appIdForAttention) cell.attention() }
        }
        SequentialAnimation {
            id: bounceAnim
            loops: Theme.dockBounces
            NumberAnimation { target: cell; property: "jump"; to: dock.bs * 0.55; duration: Theme.durDockBounceUp; easing.type: Easing.OutQuad }
            NumberAnimation { target: cell; property: "jump"; to: 0; duration: Theme.durDockBounceDown * 0.6; easing.type: Easing.InQuad }
        }
        Item {
            id: art
            width: cell.sz; height: cell.sz
            rotation: -dock.turn   // con el Dock a un lado, el icono se queda derecho
            transform: Scale { origin.x: art.width / 2; origin.y: art.height / 2; xScale: dock.mirrored ? -1 : 1 }
            anchors.bottom: parent.bottom; anchors.bottomMargin: dock.padY + cell.jump - cell.dragDy
            // Pulsado se apaga un poco, como en macOS
            opacity: ma.held ? (dock.dragOut ? 0.45 : 1) : ma.pressed && ma.pressedButtons & Qt.LeftButton ? 0.65 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
            // Ventana minimizada: su miniatura real (captura) y el icono de la app pequeño en la esquina, como macOS
            Image { id: thumbImg; readonly property bool on: cell.minimizedWindow && status === Image.Ready
                    opacity: on ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    anchors.fill: parent; source: cell.minimizedWindow && cell.thumb !== "" ? "image://redonda/encaja/7/" + cell.thumb.substring(7) : ""; fillMode: Image.PreserveAspectFit
                    smooth: true; mipmap: true; asynchronous: true; cache: false      // la misma ruta se vuelve a escribir al minimizar otra vez
                    readonly property int res: Math.round(dock.maxIcon * 2 * Screen.devicePixelRatio)
                    sourceSize: Qt.size(res, res) }
            Rectangle { visible: opacity > 0; opacity: thumbImg.opacity; anchors.centerIn: parent; width: thumbImg.paintedWidth; height: thumbImg.paintedHeight; radius: Math.max(width, height) * 0.07
                        color: "transparent"; border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.18), Qt.rgba(0, 0, 0, 0.18)) }
            // Progreso de descarga sobre el icono (Tienda instalando)
            Rectangle {
                opacity: cell.kind === "tienda" && dock.storeBusy ? 1 : 0; visible: opacity > 0; z: 5
                Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: parent.height * 0.08
                width: parent.width * 0.78; height: Math.max(4, Math.round(parent.height * 0.11)); radius: height / 2
                color: Qt.rgba(0, 0, 0, 0.45); clip: true
                Rectangle { id: busyBar; width: parent.width * 0.35; height: parent.height; radius: height / 2; color: "white"
                            SequentialAnimation on x { running: dock.storeBusy; loops: Animation.Infinite
                                NumberAnimation { from: -busyBar.width; to: busyBar.parent.width; duration: 1100; easing.type: Easing.InOutQuad } } }
            }
            // Tiempo de uso: sin tiempo por hoy, el icono se apaga y lleva un reloj de arena
            Rectangle {
                readonly property string uid: { const a = cell.appIdForAttention || ""; return a === "" || cell.trash || cell.stack ? "" : a }
                readonly property bool shut: { Usage.shut; if (!Usage.on || Usage.shut === "" || uid === "") return false; const i = Apps.infoFor(uid); return Usage.isBlocked((i.id || uid).replace(/\.desktop$/, ""), i.category || "") }
                z: 4; anchors.fill: parent; anchors.margins: cell.sz * 0.05; radius: width * 0.24; color: Qt.rgba(0, 0, 0, 0.55); opacity: shut ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
                Icon { anchors.centerIn: parent; name: "hourglass-symbolic"; size: Math.round(cell.sz * 0.4); color: "white" }
            }
            // Globo rojo con el número de avisos (como macOS)
            Rectangle {
                readonly property int n: cell.minimizedWindow || cell.trash ? 0 : dock.badgeFor(cell.name)
                property int kept: 1                     // al irse conserva el número que tenía
                onNChanged: if (n > 0) kept = n
                Component.onCompleted: if (n > 0) kept = n
                scale: n > 0 ? 1 : 0; opacity: n > 0 ? 1 : 0; visible: scale > 0; z: 5
                Behavior on scale { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSnappy } }
                Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                height: Math.round(cell.sz * 0.36); width: Math.max(height, badgeTxt.implicitWidth + height * 0.5); radius: height / 2
                anchors.right: parent.right; anchors.rightMargin: -width * 0.18; y: -height * 0.18
                color: "#FF3B30"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.12)
                Text { id: badgeTxt; anchors.centerIn: parent; text: parent.kept > 99 ? "99+" : parent.kept; color: "white"
                       font.family: Theme.font; font.pixelSize: Math.round(parent.height * 0.62); font.weight: Font.DemiBold }
            }
            AppIcon { visible: cell.kind !== "" && !cell.stack && !thumbImg.on; anchors.fill: parent; kind: cell.kind; size: cell.sz }
            AppIcon { opacity: cell.trash && trashModel.count > 0 ? 1 : 0; visible: opacity > 0; anchors.fill: parent; kind: cell.trash ? "papelera" : "archivos"; size: cell.sz; full: true
                      Behavior on opacity { enabled: dock.live; NumberAnimation { duration: Theme.tSlow } } }
            Image { visible: cell.kind === "" && !cell.stack && !thumbImg.on; anchors.fill: parent; smooth: true; fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(Math.ceil(dock.maxIcon / 16) * 16, Math.ceil(dock.maxIcon / 16) * 16); mipmap: true
                    source: cell.iconUrl }
            LiveIcon { visible: live && cell.kind === "" && !cell.stack && !thumbImg.on; anchors.fill: parent; appId: cell.appIdForAttention }
            // Pila de documentos: tres hojas apiladas con el archivo más reciente arriba
            Item {
                visible: cell.stack; anchors.fill: parent
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        // Quieto, en puntos enteros (hojas nítidas); al ampliarse, sin redondear, para que no dé saltitos
                        function fit(v) { return cell.sz === dock.bs ? Math.round(v) : v }
                        width: fit(parent.width * 0.62); height: fit(parent.height * 0.78); radius: px(3)
                        x: fit(parent.width * 0.19 + (index - 1) * parent.width * 0.06); y: fit(parent.height * 0.12 - index * px(1))
                        rotation: (index - 1) * 7
                        color: index === 2 ? "#F5F6F8" : (index === 1 ? "#DADDE3" : "#BFC4CC")
                        border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.15)
                        Column { visible: index === 2; x: parent.width * 0.15; y: parent.height * 0.18; spacing: parent.height * 0.09
                                 Repeater { model: 4; Rectangle { width: (index % 2 ? 0.5 : 0.7) * art.width * 0.62 * 0.8; height: px(1.5); color: "#9AA1AD" } } }
                    }
                }
            }
            // Insignia: icono de la app abajo a la derecha de la miniatura, asomando un poco por debajo
            Item {
                visible: thumbImg.on
                width: Math.round(parent.width * 0.38); height: width
                x: Math.round((parent.width + thumbImg.paintedWidth) / 2 - width * 0.92)
                y: Math.round(Math.min(parent.height - height, (parent.height + thumbImg.paintedHeight) / 2 - height * 0.62))
                AppIcon { visible: cell.kind !== ""; anchors.fill: parent; kind: cell.kind; size: parent.width }
                Image { visible: cell.kind === "" && !badgeLive.live; anchors.fill: parent; smooth: true; mipmap: true; fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(128, 128); source: thumbImg.on ? cell.iconUrl : "" }
                LiveIcon { id: badgeLive; visible: live && cell.kind === ""; anchors.fill: parent; appId: cell.appIdForAttention }
            }
        }
        // Punto de app abierta
        Rectangle {
            readonly property bool on: cell.running && !cell.stack && !cell.trash && !cell.minimizedWindow
            opacity: on ? 0.7 : 0; scale: on ? 1 : 0.2; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
            Behavior on scale { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSnappy } }
            width: px(Theme.dockDot); height: width; radius: width / 2; color: Theme.label
            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: px(Theme.dockDotY)
        }
        // Nombre sobre el icono al pasar (vidrio)
        Item {
            opacity: ma.containsMouse && !ma.held ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
            // Con el Dock a un lado, la etiqueta queda al costado del icono y derecha (centro a medio ancho del borde)
            anchors.horizontalCenter: art.horizontalCenter; y: art.y - px(10) - (dock.vertical ? width / 2 + height / 2 : height)
            rotation: -dock.turn
            transform: Scale { origin.x: lblBox.width / 2; origin.y: lblBox.height / 2; xScale: dock.mirrored ? -1 : 1 }
            id: lblBox
            width: Math.ceil(lbl.implicitWidth) + px(20); height: px(26)
            Glass { anchors.fill: parent; radius: height / 2; tintBoost: 0.4; shadow: false }
            Text { id: lbl; anchors.centerIn: parent; text: cell.name; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13) }
        }
        MouseArea {
            id: ma
            anchors.fill: parent; anchors.topMargin: -(dock.maxIcon - dock.bs)
            anchors.leftMargin: -dock.gap / 2; anchors.rightMargin: -dock.gap / 2       // sin huecos muertos entre un icono y el siguiente
            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property real startX: 0
            property bool dragging: false
            readonly property bool held: pressed && dragging
            property real startY: 0
            onPressed: (m) => { startX = m.x; startY = m.y; dragging = false }
            onPositionChanged: (m) => {
                // La ampliación sigue al puntero también encima de los iconos (antes solo en el fondo del Dock)
                if (!pressed) { hoverOff.stop(); dock.hoverX = ma.mapToItem(plateArea, m.x, 0).x + plateArea.x - dock.baseLeft; dock.mag = 1 }
                if (pressed && cell.dragEnabled && (dragging || Math.abs(m.x - startX) > px(8) || Math.abs(m.y - startY) > px(8))) {
                    dragging = true; cell.dragDx = m.x - startX; cell.dragDy = Math.min(0, m.y - startY)
                    dock.dragFrom = cell.cellIndex
                    dock.dragOut = m.y - startY < -dock.bs * 1.4
                    dock.poofAt = ma.mapToItem(dock, m.x, m.y)
                    dock.dragTo = Math.max(0, Math.min(dock.pinnedKinds.length - 1, cell.cellIndex + Math.round(cell.dragDx / (dock.bs + dock.gap))))
                } }
            onContainsMouseChanged: if (!containsMouse) hoverOff.restart()
            // Al soltarlo, va desde donde está hasta su sitio
            onReleased: { if (dragging) { const out = dock.dragOut; if (out) cell.poofed = true; cellSl.off += cell.dragDx; cell.dragDx = 0; cellSl.go(); dock.finishDrag(cell.cellIndex, out); cell.dragDy = 0 } }
            onClicked: (m) => { if (dragging) return; if (m.button === Qt.RightButton) cell.context(dock.menuPoint(cell)); else cell.activated() }
            onPressAndHold: (m) => { if (!dragging) cell.context(dock.menuPoint(cell)) }
        }
        Behavior on dragDy { enabled: !ma.pressed; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    }

    FileModel { id: trashModel; Component.onCompleted: openTrash() }
    // Cambios por inotify; solo se sondea mientras la papelera aún no existe
    Timer { interval: 5000; running: !trashModel.available; repeat: true; onTriggered: trashModel.reload() }

    // ---- Reordenar y menú contextual ----------------------------------------------------------
    function finishDrag(from, out) {
        const list = pinnedKinds.slice()
        const to = dragTo
        dragFrom = -1; dragTo = -1; dragOut = false
        if (from < 0 || from >= list.length) return
        if (out) { list.splice(from, 1); Settings.dockApps = list; poof.play(poofAt.x, poofAt.y); return }   // soltar fuera: quitar del Dock con «poof»
        if (to < 0 || to === from) return
        const k = list.splice(from, 1)[0]
        list.splice(to, 0, k)
        Settings.dockApps = list
    }
    function reorder(from, dx) {
        const list = pinnedKinds.slice()
        if (from >= list.length) return
        const to = Math.max(0, Math.min(list.length - 1, from + Math.round(dx / (bs + gap))))
        if (to === from) return
        const k = list.splice(from, 1)[0]
        list.splice(to, 0, k)
        Settings.dockApps = list
    }
    // Como en macOS: ventanas (✓ la de delante), Opciones, y al final lo de la app. Archivos y Aplicaciones no se quitan
    function appMenu(m, running) {
        const items = [], ws = Sway.windows.filter(w => w.appId === m.appId && !w.dialog), own = m.key === "archivos" || m.key === "lanzador"
        for (const w of ws) items.push({ label: w.title || m.name, checked: w.id === Sway.focusedId, cmd: w.minimized ? "bc:restore:" + w.id : "bc:dock:win:" + w.id })
        if (ws.length) items.push({ sep: true })
        if (m.key === "archivos" && ws.length) items.push({ label: qsTr("Ventana nueva"), cmd: "sway:exec bc-shell --app files" }, { sep: true })
        if (!own) items.push({ label: qsTr("Opciones"), items: [ m.pinned ? { label: qsTr("Quitar del Dock"), cmd: "bc:dock:unpin:" + m.key } : { label: qsTr("Mantener en el Dock"), cmd: "bc:dock:pin:" + m.key },
                                                                 { label: qsTr("Mostrar en Archivos"), cmd: "sway:exec bc-shell --app files --open /usr/share/applications" } ] }, { sep: true })
        if (running) {
            // Exposé de app (macOS): todas las ventanas de esta app, en Mission Control
            items.push({ label: qsTr("Mostrar todas las ventanas"), cmd: "bc:expose:" + m.appId, disabled: !ws.some(w => !w.minimized) })
            items.push({ label: qsTr("Ocultar"), cmd: "bc:hideApp:" + m.appId, disabled: !ws.some(w => !w.minimized) })
            items.push({ label: qsTr("Salir"), cmd: "bc:quitApp:" + m.appId })
        } else items.push({ label: qsTr("Abrir"), cmd: "bc:dock:open:" + m.key })
        return items
    }
    Connections {
        target: UiState
        function onCommand(kind, arg) {
            if (kind !== "bc" || arg.indexOf("dock:") !== 0) return
            const parts = arg.split(":"), act = parts[1], key = parts.slice(2).join(":")
            const list = dock.pinnedKinds.slice()
            if (act === "unpin") { const i = list.indexOf(key); if (i >= 0) { list.splice(i, 1); Settings.dockApps = list } }
            else if (act === "pin") { if (list.indexOf(key) < 0) { list.push(key); Settings.dockApps = list } }
            else if (act === "win") Sway.focusWindow(parseInt(key))
            else if (act === "open") {
                if (key === "lanzador") UiState.toggleLaunchpad()
                else if (key.indexOf("app:") !== 0) dock.launch(key, dock.kindNames[key] || key)
                else { const i = Apps.infoFor(key.substring(4)); if (i.id) dock.launchDesktop(i.id, i.name || key.substring(4)) }     // sin esto, «Abrir» no hacía nada
            }
        }
    }
}
