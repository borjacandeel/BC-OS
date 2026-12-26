import QtQuick
import QtQuick.Window
import BCShell

// Panel de BC Shell: fondo, barra superior, Dock, notificaciones y capa de ventanas emergentes,
// cada uno como superficie wlr-layer-shell (el compositor es sway; las apps son procesos aparte).
LayerWindow {
    id: root
    // Capa «bottom» (encima del fondo de sway, debajo de las ventanas): al cambiar de fondo o de aspecto sway lanza
    // un swaybg nuevo en «background» que, si el escritorio estuviera ahí, taparía los widgets
    layer: "bottom"
    edges: ["top", "bottom", "left", "right"]
    scope: "bc-desktop"
    width: UiState.sw
    height: UiState.sh
    title: qsTr("BC Shell")
    keyboard: UiState.classic ? "none" : "ondemand"     // los widgets (recordatorios) aceptan texto
    onWidthChanged: if (width > 0) UiState.sw = width
    onHeightChanged: if (height > 0) UiState.sh = height

    readonly property real u: UiState.u
    readonly property int loadErrors: [bar, dockLoader, popLoader].filter(l => l.status === Loader.Error).length
    readonly property string notifTitle: qsTr("Actualizaciones")

    // Bajo sway el fondo lo pinta swaybg con la misma imagen (sin parpadeos); aquí solo en modo ventana (pruebas).
    Wallpaper { id: wall; anchors.fill: parent; visible: !Layer.supported
                property string shown: root.wallNow; source: "file://" + shown }
    // Cambiar de fondo sin GPU: el nuevo aparece fundido encima del de antes y, cuando ya lo cubre, se lo pone quien lo pinta
    // siempre (swaybg arranca tapado, sin su color liso de por medio). Hyprland ya funde él sus capas
    readonly property string wallNow: Settings.wallpaper !== "" ? Settings.wallpaper : "/usr/share/bc/wallpapers/liquid-abismo.jpg"
    onWallNowChanged: if (!Layer.supported) wallTo(wallNow)
    function wallTo(p) { if (Sway.hyprland) wallSet(p); else newWalls.append({ path: p }) }
    function wallSet(p) { if (Layer.supported) Sway.command("output * bg \"" + p + "\" fill #04111F"); else wall.shown = p }
    ListModel { id: newWalls }
    Repeater {
        model: newWalls
        Image {
            id: nw
            required property int index
            required property string path
            readonly property bool last: index === newWalls.count - 1
            anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false
            sourceSize: Qt.size(Math.round(width * Screen.devicePixelRatio), Math.round(height * Screen.devicePixelRatio))
            source: "file://" + path; opacity: 0; visible: opacity > 0
            onStatusChanged: if (status === Image.Ready) wallIn.start(); else if (status === Image.Error) { root.wallSet(path); wallOut.start() }
            NumberAnimation { id: wallIn; target: nw; property: "opacity"; to: 1; duration: Theme.tSlower; easing.type: Easing.InOutQuad
                              onFinished: { if (nw.last) root.wallSet(nw.path); wallOut.start() } }
            Timer { id: wallOut; interval: 2500; onTriggered: if (nw.last) newWalls.clear() }      // el de siempre ya está puesto debajo
        }
    }
    Loader {
        id: brand
        scale: root.u
        transformOrigin: Item.BottomLeft
        x: Math.round(41 * root.u)
        y: root.height - height - Math.round(22 * root.u)
        visible: !Layer.supported && !wall.ready
        sourceComponent: Column {
            spacing: 22
            Brand { logoHeight: 31; withOs: true }
            Text { text: qsTr("LIGERO. POTENTE. FLUIDO."); color: Theme.white; font.family: Theme.fontMono
                   font.pixelSize: 16; font.letterSpacing: 3.6 }
        }
    }

    // Velo bajo la barra de menús, con la fuerza justa para que el texto blanco se lea sobre ese fondo (ninguno si ya se lee)
    Rectangle {
        id: barVeil
        readonly property real v: Quick.wallpaperBarVeil(Settings.wallpaper)
        visible: !UiState.classic && v > 0.02
        width: parent.width; height: Math.round(76 * Theme.s)
        gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, Math.min(0.68, barVeil.v * 1.12)) } GradientStop { position: 0.4; color: Qt.rgba(0, 0, 0, barVeil.v * 0.88) } GradientStop { position: 1; color: "transparent" } }
    }

    // Widgets (reloj, calendario, uso): columna derecha del fondo, bajo la barra superior
    // Golden Gate: widgets de escritorio a la izquierda (captura de referencia)
    // Con el Organizador visual se ocultan los elementos del escritorio (como macOS)
    // y en Mission Control se funden (allí solo cuentan las ventanas). Sin desenfoque real, el fondo de Mission Control es
    // opaco y ya los tapa: fundirlos además redibujaba otra pantalla completa por fotograma (de 60 fps bajaba a 50)
    // También bajo el Centro de control y el de notificaciones: sin desenfoque real asomaban nítidos entre los módulos
    DesktopIcons { visible: !UiState.classic && !UiState.stageManager && opacity > 0
                   opacity: UiState.arrive === 0 || (UiState.missionOpen && Quick.realBlur) || UiState.centerOpen || UiState.notifCenterOpen ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } }
    DesktopWidgets { visible: !UiState.classic && UiState.widgets && !UiState.stageManager && opacity > 0
                     // Siempre igual de nítidos, con el escritorio o con una ventana activa (creador, 2026-12-24: que no se apaguen)
                     opacity: UiState.arrive === 0 || (UiState.missionOpen && Quick.realBlur) ? 0 : 1
                     Behavior on opacity { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
    Loader {
        active: UiState.classic; source: "Widgets.qml"; visible: UiState.widgets && !UiState.minimal
        scale: root.u
        transformOrigin: Item.TopRight
        x: root.width - Math.round(24 * root.u) - width
        y: UiState.topInset + Math.round(28 * root.u)
    }

    function launch(kind, name) {
        if (kind === "lanzador") { UiState.toggleLauncher(); return }
        const appId = Launcher.appIdFor(kind)
        if (kind === "papelera") {
            Launcher.launch("archivos", "trash")        // si alguna ventana ya la enseña, la trae
            return
        }
        if (Sway.focusApp(appId) || (kind === "terminal" && AppMenus.terminals.some(t => Sway.focusApp(t)))) return
        const r = Launcher.launch(kind)
        if (r === "failed") Notifications.push("BC OS", name, qsTr("No se pudo abrir la aplicación"), "", 4000)
    }
    // ---- Minimizar al Dock con efecto genio ----------------------------------------------------
    property var genieShots: ({})       // id de ventana → { path, rect }
    property var geniePending: null
    // Botón verde de las apps que no son de BC: sway no atiende la petición de maximizar de las ventanas, así que lo hace
    // el panel. Ocupa el sitio entre la barra de menús y el Dock; otra vez, vuelve a su tamaño y sitio
    property var zoomBack: ({})
    function zoomWindow(id) { Sway.fresh(() => zoomNow(id)) }
    // Ese sitio en la pantalla de la ventana: lo sabe sway; en Hyprland se calcula
    function areaOf(w) { return w.area && w.area.width > 0 ? w.area : workArea(screenOf(w)) }
    // ¿Sigue donde la dejó el zoom? Hay apps que no llegan a ocuparlo todo: las terminales crecen por letras enteras y los
    // vídeos guardan su proporción
    function zoomed(f, a) {
        return Math.abs(f.x - a.x) <= 2 && Math.abs(f.y - a.y) <= 2 && (f.width >= a.width * 0.94 || f.height >= a.height * 0.94)
    }
    // Las de BC llevan su sombra dentro de la ventana: lo que se coloca es el marco
    function placeFrame(w, r) {
        const m = w.rectW > 0 ? Math.round(Sway.frameOf(w, screenOf(w).width).x - w.decoX) : 0
        Sway.command("[con_id=" + w.id + "] " + morph + "resize set " + Math.round(r.width + 2 * m) + " " + Math.round(r.height + 2 * m) + ", move absolute position " + Math.round(r.x - m) + " " + Math.round(r.y - m))
    }
    function zoomNow(id) {
        const w = Sway.windows.find(x => x.id === id)
        if (!w || w.rectW <= 0 || Sway.tiling) return
        const o = zoomBack[id], a = areaOf(w), f = Sway.frameOf(w, screenOf(w).width)
        let r = a
        if (o && zoomed(f, a)) { r = o; delete zoomBack[id] } else zoomBack[id] = f
        placeFrame(w, r)
    }
    // El sway de BC lleva la ventana de un tamaño a otro sin saltos; los demás no conocen la orden
    readonly property string morph: Sway.frames ? "bc_morph, " : ""
    Connections {
        target: Sway
        function onFramePressed(id, button) {
            if (button === "minimize") root.minimizeGenie(id)
            else if (button === "zoom") root.zoomWindow(id)
            else if (button === "tile-out") root.greenOver = false
            else root.greenMenu(id, Theme.trafficLeft + 2 * (Theme.trafficSize + Theme.trafficGap) + Theme.trafficSize / 2, 16, button === "tile-near")
        }
    }
    // Menú del botón verde. Como en macOS, sale al dejar el puntero encima (`near`): entonces solo coge el puntero dentro de él y
    // se va al apartarlo. Con clic derecho o manteniéndolo pulsado es un menú como los demás. (gx, gy): el centro del botón
    property bool greenOver: false
    property rect tileRect
    function greenMenu(id, gx, gy, near) {
        if (near && UiState.popupOpen) return
        greenOver = near
        Sway.fresh(() => {
            const w = Sway.windows.find(x => x.id === id)
            if (!w || w.fullscreen || Sway.tiling || (near && (!greenOver || !w.focused || UiState.popupOpen))) return
            const f = Sway.frameOf(w, screenOf(w).width)
            if (!near) Sway.focusWindow(id)
            UiState.closePopups()
            UiState.tilePop = { id: id, x: f.x + gx - 15, y: f.y + gy + 13, near: near }
        })
    }
    function greenOrder(o) {
        const p = o.split(":"), at = (p[1] || p[0]).split(",").map(Number)
        if (p[0] === "out") greenOver = false
        else if (p[0] === "off") { greenOver = false; if (UiState.tilePop && UiState.tilePop.near) UiState.tilePop = null }
        else if (at.length === 2 && at.every(isFinite)) greenMenu(Sway.focusedId, at[0], at[1], p[0] !== "menu")
    }
    // Sitio para las ventanas nuevas: el sway de BC las abre ya entre la barra de menús y el Dock
    readonly property rect openArea: Sway.frames ? workArea(UiState.scr) : Qt.rect(0, 0, 0, 0)
    onOpenAreaChanged: areaLater.restart()
    Timer { id: areaLater; interval: 120; onTriggered: { const a = root.openArea; if (a.width > 0) Sway.command("bc_area " + [a.x, a.y, a.width, a.height].map(Math.round).join(" ")) } }
    function minimizeGenie(id) { Sway.fresh(() => minimizeNow(id)) }
    function minimizeNow(id) {
        if (id === undefined || id < 0 || isNaN(id)) id = Sway.focusedId
        const w = Sway.windows.find(x => x.id === id)
        // También sin GPU (máquinas virtuales): la capa ocupa solo la zona del efecto y se repinta lo que cambia. Antes iba a
        // pantalla completa y VirtualBox enseñaba fotogramas a medias. Medido sin 3D a 1080p: 50–56 fps con 1–2 núcleos
        if (!w) return
        if (UiState.classic || w.rectW <= 0) { Sway.minimizeWindow(w.id); return }
        const sc = screenOf(w), fr = Sway.frameOf(w, sc.width)
        if (Theme.reduced || !Render.genie) {      // sin genio, pero con su miniatura en el Dock (captura pequeña, una vez)
            Quick.capture("min-" + w.id, Sway.geom(fr), Math.min(1, 480 / fr.width))
            return
        }
        if (geniePending) { Sway.minimizeWindow(w.id); return }      // ya hay una en marcha
        geniePending = { id: w.id, rect: fr, back: false, screen: sc, shadow: ownShadow(w, sc) }
        Quick.capture("genie-" + w.id, Sway.geom(fr))
    }
    // Sitio libre para ventanas en una pantalla: sin la barra de menús ni el Dock
    function workArea(sc) {
        const main = !sc || sc === UiState.scr, fixed = main && !Settings.dockAutohide && !UiState.classic && !UiState.win, d = fixed ? dockWin.exclusive : 0
        const l = dockWin.pos === "left" ? d : 0, r = dockWin.pos === "right" ? d : 0, b = l + r > 0 ? 0 : d
        const x = sc ? sc.virtualX : 0, y = sc ? sc.virtualY : 0, w = sc ? sc.width : UiState.sw, h = sc ? sc.height : UiState.sh
        return Qt.rect(x + l, y + UiState.topInset, w - l - r, h - UiState.topInset - b)
    }
    // Ventana ajena recién abierta: si no cabe entre la barra y el Dock, se ajusta a ese sitio (SwayControl::fitRect)
    function fitWindow(id) {
        const w = Sway.windows.find(x => x.id === id)
        if (!w || Sway.tiling || !w.floating || w.fullscreen || w.minimized || w.rectW <= 0) return false
        const r = Sway.fitRect(Qt.rect(w.decoX, w.decoY, w.rectW, w.rectH), root.areaOf(w), Theme.px(12))
        if (r.width <= 0) return false
        Sway.command("[con_id=" + id + "] resize set " + r.width + " " + r.height + ", move absolute position " + r.x + " " + r.y)
        return true
    }
    // Abrir ventanas externas: aparecen con un fundido rápido (sway no escala ventanas; la opacidad sí)
    property var seenWins: null
    property var fading: ({})
    Connections {
        target: Sway
        function onWindowsChanged() {
            const now = {}
            for (const w of Sway.windows) now[w.id] = true
            if (root.seenWins !== null && !UiState.classic && !Theme.reduced)
                for (const w of Sway.windows)
                    if (!root.seenWins[w.id] && !(w.appId || "").startsWith("bc-")) root.fadeIn(w.id)
            if (root.seenWins !== null) for (const w of Sway.windows) if (!root.seenWins[w.id] && !(w.appId || "").startsWith("bc-")) { root.fitWindow(w.id); fitLater.add(w.id) }
            // Miniaturas del Dock: se recoge la que deja cada app de BC y se borran las de ventanas que ya no están
            const ms = Object.assign({}, UiState.minShots); let ch = false
            for (const w of Sway.windows) if (w.minimized && !ms[w.id]) { const p = Quick.minShot(w.pid); if (p !== "") { ms[w.id] = "file://" + p; ch = true } }
            for (const k of Object.keys(ms)) if (!now[k]) { Quick.forgetShot(ms[k].substring(7)); delete ms[k]; delete root.genieShots[k]; ch = true }
            if (ch) UiState.minShots = ms
            root.seenWins = now
        }
    }
    // Con varios monitores, el genio va en el de la ventana y hacia SU Dock. Las ventanas llegan en coordenadas del
    // escritorio entero; la superficie y el Dock, en las de su pantalla.
    function screenOf(w) {
        const cx = w.decoX + w.rectW / 2, cy = w.decoY + w.rectH / 2, l = Qt.application.screens
        for (let i = 0; i < l.length; ++i)
            if (cx >= l[i].virtualX && cx < l[i].virtualX + l[i].width && cy >= l[i].virtualY && cy < l[i].virtualY + l[i].height) return l[i]
        return UiState.scr
    }
    function onScreen(r, sc) { return Qt.rect(r.x - sc.virtualX, r.y - sc.virtualY, r.width, r.height) }
    // ¿Lleva la sombra que dibujan las propias apps de BC? (32 px alrededor, AppWindow.qml)
    function ownShadow(w, sc) { return Math.abs(w.rectW - Sway.frameOf(w, sc.width).width - 64) < 1 }
    // Destino del genio: el hueco de esa ventana entre las minimizadas del Dock (también con el Dock girado a un lado)
    function dockTarget(sc, id) {
        if (sc && sc !== UiState.scr)
            for (let i = 0; i < docks2.count; ++i) {
                const o = docks2.objectAt(i)
                if (o && o.modelData === sc) {
                    const t = o.dockItem.targetFor(id), q = o.dockItem.mapToItem(null, t.x, t.y)
                    return Qt.point(q.x + o.dock2.originX, q.y + o.dock2.originY)
                }
            }
        const m = dockGG.targetFor(id), p = dockGG.mapToItem(null, m.x, m.y)
        return Qt.point(p.x + dockWin.originX, p.y + dockWin.originY + (dockWin.side ? UiState.topInset : 0))
    }
    function dockSide(sc) { return sc && sc !== UiState.scr ? 0 : dockWin.pos === "left" ? 1 : dockWin.pos === "right" ? 2 : 0 }
    function runGenie(g, path) {
        const r = onScreen(g.rect, g.screen), t = dockTarget(g.screen, g.id)
        fxHide.stop()
        genieWin.fxScreen = g.screen
        fxBox(r, t, dockGG.bs)
        genie.side = dockSide(g.screen); genie.shadow = !!g.shadow
        UiState.genieId = g.id          // su miniatura no se ve en el Dock mientras vuela
        genieWin.shown = true
        genie.run("file://" + path, r, t, dockGG.bs, g.back)
    }
    // La ventana se esconde en cuanto sway avisa de que existe, antes de que se vea entera, y entra ya en su sitio
    function fadeIn(id) {
        if (Sway.hyprland || Sway.frames || fading[id] !== undefined || Theme.reduced || UiState.classic) return   // Hyprland y el sway de BC animan la apertura
        fading[id] = -0.45                       // los primeros pasos, invisible: el tiempo de recolocarse
        Sway.command("[con_id=" + id + "] opacity 0")
        fadeTick.start()
    }
    Connections { target: Sway; function onOpening(id, appId) { if (!appId.startsWith("bc-")) root.fadeIn(id) } }
    // Algunas apps piden su tamaño después de abrirse: se vuelve a mirar un par de veces
    Timer {
        id: fitLater; interval: 350; repeat: true
        property var left: ({})
        function add(id) { left[id] = 3; restart() }
        onTriggered: Sway.fresh(() => {
            let any = false
            for (const k of Object.keys(left)) { if (root.fitWindow(Number(k)) || --left[k] <= 0) delete left[k]; else any = true }
            if (!any) stop()
        })
    }
    Timer {
        id: fadeTick; interval: 30; repeat: true
        onTriggered: {
            let any = false
            for (const k of Object.keys(root.fading)) {
                const v = Math.min(1, root.fading[k] + 0.13)
                if (v > 0) Sway.command("[con_id=" + k + "] opacity " + (1 - (1 - v) * (1 - v)).toFixed(2))
                if (v >= 1) delete root.fading[k]; else { root.fading[k] = v; any = true }
            }
            if (!any) stop()
        }
    }
    // Cerrar con la animación de macOS: la ventana se encoge un poco y se desvanece (captura con grim)
    property var closePending: null
    function closeAnimated(id) { Sway.fresh(() => closeNow(id)) }
    function closeNow(id) {
        if (id === undefined || id < 0 || isNaN(id)) id = Sway.focusedId
        const w = Sway.windows.find(x => x.id === id)
        // Hyprland y el sway de BC ya animan el cierre en el compositor
        if (!w || Sway.hyprland || Sway.frames || UiState.classic || Theme.reduced || !Render.genie || w.rectW <= 0 || w.minimized) { if (w) Sway.closeWindow(w.id); return }
        const sc = screenOf(w)
        closePending = { id: w.id, rect: Sway.frameOf(w, sc.width), screen: sc }
        Quick.capture("close-" + w.id, Sway.geom(closePending.rect))
    }
    // «Ocultar» (⌘H): todas las ventanas de la app de delante; «Ocultar otros» (⌥⌘H): las de las demás
    function hideApp(others, which) {
        const app = which || Sway.focusedAppId
        if (app === "") return
        for (const w of Sway.windows) if (!w.minimized && ((w.dialog ? w.owner : w.appId) === app) !== others) Sway.hideWindow(w.id)
    }
    // Cerrar sesión, reiniciar y apagar, como en macOS: primero se cierran las apps (la que tenga algo sin guardar pregunta, y
    // entonces no se sigue), después se va todo menos el fondo y solo entonces se hace. El fondo sigue en pantalla (bc-telon)
    // hasta el inicio de sesión o hasta que se apaga el equipo: nunca en negro
    property string leaving: ""
    property real curtain: 0
    property var stayed: ({ action: "", at: 0 })
    property var asked: []            // diálogos que ya estaban abiertos antes de pedirlo
    function leave(a) {
        if (a === "suspend") { Power.suspend(); return }
        if (leaving !== "" && !leaveT.running) return                             // ya se está fundiendo
        const again = leaveT.running || (stayed.action === a && Date.now() - stayed.at < 60000)      // pedido otra vez: ya no se espera a nadie
        leaving = a; leaveT.stop()
        if (again || Sway.windows.length === 0) { curtainIn.start(); return }
        asked = Sway.windows.filter(w => w.dialog).map(w => w.id); leaveT.n = 0; leaveT.start()
        for (const w of Sway.windows) if (!w.dialog) Sway.closeWindow(w.id)
    }
    // «go»: no queda nada abierto. «wait»: una app pregunta algo (un diálogo nuevo) y se espera a la respuesta. «stay»: se ha
    // cancelado (el diálogo se fue y su ventana sigue), o una app no se cierra en 10 s
    function leaveStep(l, before, n) {
        return l.length === 0 ? "go" : l.some(w => w.dialog && before.indexOf(w.id) < 0) ? "wait" : n >= 100 ? "stay" : ""
    }
    function stay() {
        const w = Sway.windows[0], id = w.dialog ? w.owner : w.appId, a = leaving
        stayed = { action: a, at: Date.now() }; leaving = ""
        if (w.minimized) Sway.showWindow(w.id); else Sway.focusWindow(w.id)
        Notifications.push("BC OS", a === "logout" ? qsTr("No se ha cerrado la sesión") : a === "reboot" ? qsTr("No se ha reiniciado") : qsTr("No se ha apagado"),
                           qsTr("%1 sigue abierta. Vuelve a pedirlo para seguir de todas formas.").arg(Apps.infoFor(id).name || AppMenus.nameFor(id)), "", 9000)
    }
    Timer { id: leaveT; property int n: 0; interval: 100; repeat: true
            onTriggered: { const s = root.leaveStep(Sway.windows, root.asked, ++n); if (s === "") return; if (s === "wait") { n = Math.max(n, 90); return }
                           stop(); if (s === "go") curtainIn.start(); else root.stay() } }
    SequentialAnimation {
        id: curtainIn
        PauseAnimation { duration: Theme.d(80) }
        NumberAnimation { target: root; property: "curtain"; to: 1; duration: Theme.d(460); easing.type: Easing.InOutQuad }
        PauseAnimation { duration: 60 }          // que el último fotograma llegue a la pantalla: es el que se queda
        ScriptAction { script: { curtainBack.restart(); Power.leave(root.leaving, root.wallNow) } }
    }
    // Si al final no se apaga (el sistema no ha dejado), el escritorio vuelve
    Timer { id: curtainBack; interval: 15000; onTriggered: { root.leaving = ""; curtainOut.start() } }
    NumberAnimation { id: curtainOut; target: root; property: "curtain"; to: 0; duration: Theme.d(460); easing.type: Easing.InOutQuad }
    Instantiator {
        model: root.curtain > 0 || curtainIn.running ? 1 + UiState.otherScreens.length : 0
        delegate: LayerWindow {
            required property int index
            screen: index > 0 ? UiState.otherScreens[index - 1] : UiState.scr
            layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-telon"; keyboard: "exclusive"
            width: scrW; height: scrH
            Item {
                anchors.fill: parent; opacity: root.curtain
                Wallpaper { anchors.fill: parent; source: "file://" + root.wallNow }
                Text {
                    visible: root.leaving === "reboot" || root.leaving === "poweroff"
                    anchors.horizontalCenter: parent.horizontalCenter; y: Math.round(parent.height * 0.86)
                    text: root.leaving === "reboot" ? qsTr("Reiniciando…") : qsTr("Apagando…")
                    color: Qt.rgba(1, 1, 1, 0.9); font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Medium
                }
            }
            MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.BlankCursor; acceptedButtons: Qt.AllButtons }
        }
    }
    // «Salir» en el Dock: se cierran todas sus ventanas; la de delante, con su animación
    function quitApp(app) {
        const l = Sway.windows.filter(w => w.appId === app && !w.dialog), top = l.find(w => w.id === Sway.focusedId) || l.find(w => !w.minimized)
        for (const w of l) if (w !== top) Sway.closeWindow(w.id)
        if (top) closeAnimated(top.id)
    }
    function restoreGenie(id) {
        const shot = genieShots[id]
        if (!shot || geniePending || UiState.classic || Theme.reduced || !Render.genie) { Sway.showWindow(id); return }
        let sc = UiState.scr
        const l = Qt.application.screens      // (Qt 6.4: no se puede recorrer con for…of)
        for (let i = 0; i < l.length; ++i) if (l[i].name === shot.screen) sc = l[i]
        geniePending = { id: id, rect: shot.rect, back: true, screen: sc, shadow: shot.shadow }
        runGenie(geniePending, shot.path)
    }
    Connections { target: Sway; function onRestoreAsked(id) { root.restoreGenie(id) } }
    Connections {
        target: Quick
        function onCaptured(tag, path, ok) {
            if (tag.indexOf("close-") === 0 && root.closePending) {
                const cp = root.closePending; root.closePending = null
                if (!ok) { Sway.closeWindow(cp.id); return }
                closeLater.wid = cp.id; closeLater.restart()
                const lr = onScreen(cp.rect, cp.screen)
                fxHide.stop()
                genieWin.fxScreen = cp.screen
                fxBox(lr, null, 0)
                genieWin.shown = true
                closeShot.source = ""; closeShot.sourceSize = Qt.size(cp.rect.width, cp.rect.height); closeShot.source = "image://redonda/" + Theme.windowRadius + "@" + Math.round(cp.rect.width) + "/0/" + path
                closeShot.x = lr.x - genieWin.box.x; closeShot.y = lr.y - genieWin.box.y; closeShot.width = lr.width; closeShot.height = lr.height
                closeAnim.restart()
                return
            }
            if (tag.indexOf("min-") === 0) {
                const id = parseInt(tag.substring(4))
                if (ok) { const ms = Object.assign({}, UiState.minShots); ms[id] = "file://" + path; UiState.minShots = ms }
                Sway.minimizeWindow(id)
                return
            }
            if (tag.indexOf("genie-") !== 0 || !root.geniePending) return
            const g = root.geniePending
            // La ventana se oculta cuando el genio ya está encima (Genie.began), no antes
            if (!ok) { Sway.minimizeWindow(g.id); root.geniePending = null; return }
            const s = Object.assign({}, root.genieShots); s[g.id] = { path: path, rect: g.rect, screen: g.screen.name, shadow: g.shadow }; root.genieShots = s
            const ms = Object.assign({}, UiState.minShots); ms[g.id] = "file://" + path; UiState.minShots = ms
            runGenie(g, path)
        }
    }
    // Superficie del genio/cierre del tamaño justo (de la ventana al icono del Dock), no a pantalla completa: mucho menos
    // que dibujar y componer en cada fotograma (el genio iba a tirones en equipos con poca GPU)
    function fxBox(r, tgt, icon) {
        const has = icon > 0, m = 34, sc = genieWin.fxScreen      // margen: la sombra de la ventana al arrancar
        const x0 = Math.max(0, Math.floor(Math.min(r.x, has ? tgt.x - icon : r.x)) - m)
        const y0 = Math.max(0, Math.floor(Math.min(r.y, has ? tgt.y - icon : r.y)) - m)
        const x1 = Math.min(sc.width, Math.ceil(Math.max(r.x + r.width, has ? tgt.x + icon : 0)) + m)
        const y1 = Math.min(sc.height, Math.ceil(Math.max(r.y + r.height, has ? tgt.y + icon : 0)) + m)
        genieWin.box = Qt.rect(x0, y0, Math.max(8, x1 - x0), Math.max(8, y1 - y0))
        genie.offset = Qt.point(x0, y0)
    }
    // Cerrar con animación: la ventana real se cierra cuando la captura ya la tapa (sin parpadeo)
    Timer { id: fxHide; onTriggered: if (!root.geniePending && !closeAnim.running) { genieWin.shown = false; genie.clear(); UiState.genieId = -1 } }
    Timer { id: closeLater; interval: 70; property int wid: -1; onTriggered: Sway.closeWindow(wid) }
    LayerWindow {
        id: genieWin
        property var fxScreen: UiState.scr
        screen: fxScreen
        onFrameSwapped: genie.frameShown()
        layer: "overlay"; edges: ["top", "left"]; scope: "bc-genie"; passthrough: true; absolute: true
        property rect box: Qt.rect(0, 0, UiState.sw, UiState.sh)
        onBoxChanged: if (ready) Qt.callLater(apply)
        margins: [box.y, 0, 0, box.x]
        width: box.width; height: box.height
        shown: false
        Image {
            id: closeShot; visible: closeAnim.running; smooth: true; cache: false
            transformOrigin: Item.Center
        }
        ParallelAnimation {
            id: closeAnim
            NumberAnimation { target: closeShot; property: "scale"; from: 1; to: 0.92; duration: Theme.d(Theme.durWindowClose); easing: Theme.springSmooth }
            NumberAnimation { target: closeShot; property: "opacity"; from: 1; to: 0; duration: Theme.d(Theme.durWindowClose); easing: Theme.springSmooth }
            onFinished: if (!root.geniePending) genieWin.shown = false
        }
        Genie {
            id: genie
            onBegan: { const g = root.geniePending; if (g && !g.back) Sway.minimizeWindow(g.id) }
            onFinished: {
                const g = root.geniePending
                root.geniePending = null
                // Al restaurar, el último fotograma sigue un instante hasta que la ventana real está debajo; al minimizar
                // coincide con la miniatura, que aparece ya en el Dock
                if (g && g.back) Sway.command("[con_id=" + g.id + "] scratchpad show")
                if (!g || !g.back) UiState.genieId = -1
                fxHide.interval = g && g.back ? 120 : 40
                fxHide.restart()
            }
        }
    }

    // ---- Esquinas activas (como en macOS): llevar el puntero a una esquina lanza su acción -------------
    function hotCorner(a) {
        if (a === "mission") UiState.toggleMission()
        else if (a === "desktop") Shell.Action("desktop")
        else if (a === "launchpad") UiState.toggleLaunchpad()
        else if (a === "notifications") UiState.toggleNotifCenter()
        else if (a === "lock") UiState.run("bc:lock")
        else if (a === "notes") Launcher.launch("notas")
    }
    Instantiator {
        model: UiState.classic ? 0 : 4
        delegate: LayerWindow {
            required property int index
            readonly property string action: Settings.hotCorners[index] || ""
            layer: "overlay"; scope: "bc-hotcorner"
            edges: [index < 2 ? "top" : "bottom", index % 2 === 0 ? "left" : "right"]
            width: 2; height: 2
            shown: action !== "" && !UiState.locked && !UiState.splashing
            MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: hcDelay.restart(); onExited: hcDelay.stop() }
            Timer { id: hcDelay; interval: 120; onTriggered: root.hotCorner(parent.action) }
        }
    }

    // ---- Mission Control y selector de aplicaciones --------------------------------------------
    LayerWindow {
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-mission"
        keyboard: UiState.missionOpen ? "exclusive" : "none"
        width: UiState.sw; height: UiState.sh
        shown: !UiState.classic && (UiState.missionOpen || mission.t > 0)
        MissionControl { id: mission }
    }
    LayerWindow {
        layer: "overlay"; scope: "bc-switcher"
        keyboard: UiState.switcherOpen ? "exclusive" : "none"
        width: switcher.width; height: switcher.height
        shown: UiState.switcherOpen || switcher.opacity > 0
        AppSwitcher { id: switcher }
    }
    Connections {
        target: Shell
        function onActionRequested(name) {
            if (name === "away") { root.idle = true; return }
            if (name === "back") { root.idle = false; return }
            if (UiState.locked) return
            if (name === "spotlight") UiState.toggleSpotlight()
            else if (name === "assistant") UiState.toggleAssistant()
            else if (name === "mission") UiState.toggleMission()
            else if (name === "switcher") switcher.step(1)
            else if (name === "switcher-back") switcher.step(-1)
            else if (name === "launchpad") UiState.toggleLaunchpad()
            else if (name === "notifications") UiState.toggleNotifCenter()
            else if (name === "minimize") root.minimizeGenie(Sway.focusedId)
            else if (name === "hide") root.hideApp(false)
            else if (name === "hide-others") root.hideApp(true)
            else if (name === "restore") { const m = Sway.windows.filter(w => w.minimized && !w.hidden); if (m.length) root.restoreGenie(m[m.length - 1].id) }
            else if (name === "zoom") root.zoomWindow(Sway.focusedId)
            else if (name === "close") root.closeAnimated(Sway.focusedId)
            else if (name.indexOf("leave:") === 0) root.leave(name.slice(6))
            else if (name.indexOf("green:") === 0) root.greenOrder(name.slice(6))
            else if (name === "forcequit") UiState.run("bc:forcequit")
            else if (name === "emoji") UiState.run("bc:emoji")
            else if (name === "dictation") UiState.run("bc:dictation")
            else if (name === "screenshot") { const o = UiState.screenshotOpen; UiState.closePopups(); UiState.screenshotOpen = !o }
            else if (name === "screensaver") { if (!UiState.locked && !UiState.welcomeOpen) { UiState.closePopups(); UiState.screensaver = true } }
            else if (name === "whatsnew") { UiState.closePopups(); root.newsOpen = true }
            else if (name === "screensaver-off") UiState.screensaver = false
            else if (name === "recording-on") UiState.recording = true
            else if (name === "recording-off") UiState.recording = false
            else if (name.indexOf("thumb:") === 0) shotThumb.show(name.substring(6))
            else if (name === "appearance") Settings.appearance = Theme.dark ? "light" : "dark"
            else if (name === "desktop") root.showDesktop()
        }
    }

    // Sonidos del sistema (originales de BC OS)
    Connections { target: UiState; function onLockedChanged() { Quick.setLockFlag(UiState.locked); if (UiState.locked && !UiState.classic) Sounds.play("lock") } }
    property bool _notifWas: false
    property bool notifLeaving: false
    property bool _notifWasShown: false
    property bool _soundsReady: false
    Timer { interval: 6000; running: true; onTriggered: root._soundsReady = true }   // sin sonido para los avisos del arranque
    Connections { target: Notifications; function onChanged() { if (Notifications.visible && !root._notifWas && !UiState.classic && root._soundsReady) Sounds.play("notify"); root._notifWas = Notifications.visible } }

    // «Mostrar escritorio» (F11, esquina activa) como macOS: cada ventana se aparta hacia el borde más cercano y deja
    // asomar un filo; otra vez F11, abrir o enfocar una ventana, y vuelven a su sitio. Hyprland anima el desplazamiento.
    // Las ventanas en mosaico (no flotantes) no se pueden apartar: se minimizan y se restauran después.
    property var deskSaved: ({})        // id → { x, y } o { min: true }
    property bool deskShown: false
    property int deskFocus: -1
    function showDesktop() {
        if (deskShown) { restoreDesktop(); return }
        const cur = Sway.workspaces.find(w => w.focused)
        const vis = Sway.windows.filter(w => !w.minimized && w.workspace !== "__i3_scratch" && (!cur || w.workspace === cur.name) && w.rectW > 0)
        if (!vis.length) return
        const W = UiState.sw, H = UiState.sh, peek = Theme.px(36), saved = {}
        for (const w of vis) {
            if (!w.floating && Sway.tiling) { saved[w.id] = { min: true }; Sway.minimizeWindow(w.id); continue }
            const cx = w.decoX + w.rectW / 2, cy = w.decoY + w.rectH / 2
            // Borde más cercano al centro de la ventana (en proporción a la pantalla, como macOS)
            const dl = cx / W, dr = (W - cx) / W, dt = cy / H, db = (H - cy) / H, m = Math.min(dl, dr, dt, db)
            let x = w.decoX, y = w.decoY
            if (m === dl) x = peek - w.rectW
            else if (m === dr) x = W - peek
            else if (m === dt) y = peek - w.rectH
            else y = H - peek
            saved[w.id] = { x: w.decoX, y: w.decoY }
            Sway.command("[con_id=" + w.id + "] move position " + Math.round(x) + " " + Math.round(y))
        }
        deskSaved = saved; deskFocus = Sway.focusedId; deskShown = true
    }
    function restoreDesktop() {
        if (!deskShown) return
        const saved = deskSaved
        deskShown = false; deskSaved = ({})
        for (const id in saved) {
            const p = saved[id]
            if (!Sway.windows.some(w => w.id === Number(id))) continue
            if (p.min) Sway.command("[con_id=" + id + "] scratchpad show")
            else Sway.command("[con_id=" + id + "] move position " + p.x + " " + p.y)
        }
    }
    // Con el escritorio a la vista, enfocar una ventana (pulsar su filo) o abrir otra la devuelve todo a su sitio
    Connections {
        target: Sway
        enabled: root.deskShown
        function onWindowsChanged() {
            if (Sway.focusedId >= 0 && Sway.focusedId !== root.deskFocus) root.restoreDesktop()
            else if (Sway.windows.some(w => !w.minimized && w.workspace !== "__i3_scratch" && root.deskSaved[w.id] === undefined
                                         && Sway.workspaces.some(s => s.focused && s.name === w.workspace))) root.restoreDesktop()
        }
    }

    // Mover y redimensionar (menú Ventana y menú del botón verde): mitades, rellenar y centrar
    function tile(how) { Sway.fresh(() => {
        const w = Sway.windows.find(x => x.id === Sway.focusedId)
        if (!w) return
        if (!w.floating) Sway.command("[con_id=" + w.id + "] floating enable")
        placeFrame(w, Sway.tileRect(how, areaOf(w), Theme.px(8)))
    }) }
    function runningKinds() {
        const ids = Sway.windows.map(w => w.appId), out = []
        for (const k of ["archivos", "ajustes", "monitor", "terminal", "tienda", "navegador"]) {
            const id = Launcher.appIdFor(k)
            if (ids.indexOf(id) >= 0 || (k === "terminal" && AppMenus.terminals.some(t => ids.indexOf(t) >= 0))) out.push(k)
        }
        return out
    }

    Connections {
        target: UiState
        function onCommand(kind, arg) {
            if (kind === "sway") {
                const id = Sway.focusedId
                if (arg.indexOf("exec ") === 0) UiState.whenBack(() => Sway.command(arg))      // las teclas, cuando la app vuelva a tener el teclado
                else Sway.command(id < 0 ? arg : "[con_id=" + id + "] " + arg)
            } else if (kind === "app") {
                Shell.invokeApp(Sway.focusedAppId.replace(/^bc-/, ""), arg, Sway.focusedPid())
            } else if (kind === "gm") UiState.whenBack(() => GlobalMenu.activate(parseInt(arg)))       // orden de los menús que publica la app
            else if (kind === "ga") UiState.whenBack(() => GlobalMenu.act(arg))                        // acción de una app GTK 4
            else if (kind === "da") { const i = arg.lastIndexOf("/"); Apps.launchAction(arg.slice(0, i), arg.slice(i + 1)) }   // acción de su .desktop
            else if (kind === "bc") {
                if (arg === "tiling") Sway.toggleTiling()
                else if (arg === "appearance") Settings.appearance = Theme.dark ? "light" : "dark"
                else if (arg === "trash:open") root.launch("papelera", qsTr("Papelera"))
                else if (arg === "trash:empty") { if (Files.emptyTrash()) Sounds.play("trash") }
                else if (arg === "hide") root.hideApp(false)
                else if (arg.indexOf("hideApp:") === 0) root.hideApp(false, arg.substring(8))
                else if (arg.indexOf("quitApp:") === 0) root.quitApp(arg.substring(8))
                else if (arg === "hideOthers") root.hideApp(true)
                else if (arg === "showAll") { for (const w of Sway.windows) if (w.hidden) Sway.showWindow(w.id) }
                else if (arg === "zoom") root.zoomWindow(Sway.focusedId)
                else if (arg.indexOf("tile:") === 0) root.tile(arg.substring(5))
                else if (arg.indexOf("minimize:") === 0) root.minimizeGenie(parseInt(arg.substring(9)))
                else if (arg.indexOf("close:") === 0) root.closeAnimated(parseInt(arg.substring(6)))
                else if (arg.indexOf("restore:") === 0) root.restoreGenie(parseInt(arg.substring(8)))
                else if (arg.indexOf("backup:") === 0) { const c = arg.slice(7)
                    if (c === "start") Backup.start(); else if (c === "stop") Backup.stop()
                    else if (c === "open") root.launch("copias", qsTr("Copias de seguridad")); else Launcher.run("bc-shell", ["--app", "settings", "--open", "copias"]) }
                else if (arg === "about") { if (UiState.classic) Notifications.push("BC OS", qsTr("BC OS"), Monitor.osName + " · " + Monitor.arch, "", 4000)
                                            else Launcher.run("bc-shell", ["--app", "settings", "--open", "about"]) }
            }
        }
    }
    Connections {
        target: Shell
        function onOptionChanged(key, value) {
            if (key === "widgets") UiState.widgets = value === "1"
            else if (key === "mode") UiState.mode = value === "-" ? "" : value
            else if (key === "accent") AppConfig.setAccent(value)
            else if (key === "wallpaper") {
                const p = value === "-" ? "/usr/share/bc/wallpapers/liquid-abismo.jpg" : value
                if (/^[^"\\$;,\n'`]+$/.test(p)) root.wallTo(p)
            }
        }
        function onStyleChanged(st) { UiState.closePopups(); UiState.style = st === "win" ? "win" : "mac" }
        function onOsdRequested(kind) { SystemStatus.refresh(); osdDelay.kind = kind; osdDelay.restart(); if (kind === "volume") Sounds.play("volume") }
        function onWelcomeRequested() { UiState.closePopups(); UiState.welcomeOpen = true }
        function onLauncherToggled() { UiState.toggleLauncher() }
        function onClipboardToggled() { UiState.toggleClipboard() }
        function onControlCenterToggled() { UiState.toggleCenter() }
        function onLockRequested() { UiState.run("bc:lock") }
        function onTilingToggled() { Sway.toggleTiling() }
        function onPowerRequested(a) { UiState.openPower(a) }
    }

    // Modos: Relajación / Concentración dejan «No molestar»; Noche y Relajación calientan el color de la pantalla.
    // Lo hace NightLight con la curva de gamma; el velo ámbar queda para donde no se puede (máquinas virtuales)
    Binding { target: NightLight; property: "temperature"; value: Settings.nightTemp }
    Binding { target: NightLight; property: "schedule"; value: Settings.nightSchedule }
    Binding { target: NightLight; property: "mode"; value: UiState.mode }
    Connections {
        target: UiState
        function onModeChanged() { SystemStatus.dnd = UiState.mode === "focus" || UiState.mode === "relax" }
    }
    LayerWindow {
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-tint"; passthrough: true
        width: UiState.sw; height: UiState.sh
        shown: NightLight.veil && !UiState.locked
        Rectangle { anchors.fill: parent; color: "#ff8a2a"; opacity: NightLight.on ? 0.06 + 0.16 * (5500 - NightLight.temperature) / 2800 : 0.07 }
    }

    // Mosaico al arrastrar una ventana a un borde (Hyprland): marco translúcido de la zona; por encima de las ventanas
    // y por debajo de menús y avisos. Uno por pantalla (las adicionales, en su Instantiator).
    Binding { target: Sway; property: "snapEnabled"; value: Settings.edgeTiling }
    Binding { target: Sway; property: "shakeEnabled"; value: Settings.shakeCursor }
    LayerWindow {
        id: snapWin
        layer: "top"; edges: ["top", "bottom", "left", "right"]; scope: "bc-mosaico"; passthrough: true
        width: UiState.sw; height: UiState.sh
        shown: Sway.hyprland && !UiState.locked && (Sway.snapRect.width > 0 || snapFrame.busy)
        SnapFrame { id: snapFrame; origin: Qt.point(snapWin.screen ? snapWin.screen.virtualX : 0, snapWin.screen ? snapWin.screen.virtualY : 0) }
    }

    // Progreso de vaciar la Papelera (desde el Dock o el menú): pastilla de vidrio arriba a la derecha
    LayerWindow {
        id: workWin
        layer: "overlay"; edges: ["top", "right"]; margins: [UiState.barH + Theme.px(6), Theme.px(10), 0, 0]
        scope: "bc-progreso"; passthrough: true
        width: Theme.px(300); height: Theme.px(64)
        shown: !UiState.classic && (Files.working || workProg.visible || AppConfig.demo === "progreso")
        WorkProgress { id: workProg; anchors.fill: parent }
    }
    // Novedades: una vez, tras actualizar a una versión nueva
    property bool newsOpen: false
    // Lo que se abre de vez en cuando no retrasa la entrada al escritorio: se prepara después, en segundo plano, y así se abre igual de rápido
    readonly property var later: ["QuickLookCard", "AssistantPanel", "ForceQuit", "AboutApp", "ScreenshotPanel", "EmojiPicker", "PowerDialog", "ClipboardPopup", "NearbyPanel", "DictationPill"]
    property var warm: []
    Timer { interval: 4000; running: UiState.arrive === 1 && root.warm.length === 0; onTriggered: root.warm = root.later.map(n => Qt.createComponent(n + ".qml", Component.Asynchronous)) }
    // Bloqueado y ya tapado: la barra y el Dock no se quitan hasta entonces (antes desaparecían de golpe al empezar el fundido)
    readonly property bool covered: UiState.locked && lockView.opacity >= 1
    LayerWindow {
        id: newsWin
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-novedades"; keyboard: "exclusive"
        width: UiState.sw; height: UiState.sh
        shown: newsOut.up && !UiState.locked && !UiState.splashing && UiState.arrive === 1 && !UiState.welcomeOpen
        Loader { anchors.fill: parent; active: newsWin.shown; focus: true; source: "WhatsNew.qml"
                 onLoaded: { item.focus = true; item.open = Qt.binding(() => root.newsOpen); item.closeRequested.connect(() => { Settings.seenVersion = Quick.systemVersion(); root.newsOpen = false }) } }
        Linger { id: newsOut; on: root.newsOpen; interval: Math.max(1, Theme.tBase) }
    }
    // Asistente: conversación y avisos (viven con el panel) y resplandor alrededor de la pantalla mientras está abierto
    // Avisos de los eventos, los recordatorios y las cuentas de internet (los calcula el motor; aquí solo se enseñan)
    Timer { interval: 2500; running: true; onTriggered: { Agenda.watchAlarms(); Reminders.watchAlarms(); Accounts.watchErrors(); MailWatch.start() } }     // tras el arranque, para no retrasarlo
    Connections { target: Agenda; function onAlarm(id, title, body) { Notifications.push(qsTr("Calendario"), title, body, "", 12000, ["bc-shell", "--app", "calendar"]) } }
    Connections { target: MailWatch; function onArrived(m, more) { Notifications.push(qsTr("Correo"), m.who || m.mail, more > 0 ? (m.subject || qsTr("(sin asunto)")) + "\n" + qsTr("Y %n mensaje(s) más", "", more) : (m.subject || qsTr("(sin asunto)")) + (m.text ? "\n" + m.text : ""), "", 8000, more > 0 ? ["bc-shell", "--app", "mail"] : ["bc-shell", "--app", "mail", "--open", "mensaje:" + m.id]) } }
    Connections { target: Reminders; function onAlarm(id, title, body) { Notifications.push(qsTr("Recordatorios"), title, body, "", 12000, ["bc-shell", "--app", "reminders", "--open", "r:" + id]) } }
    Connections { target: Accounts; function onSignInNeeded(id, name) { Notifications.push(qsTr("Ajustes"), qsTr("Vuelve a entrar en «%1»").arg(name), qsTr("Sus calendarios y recordatorios no se están actualizando."), "preferences-system", 12000, ["bc-shell", "--app", "settings", "--open", "cuentas"]) } }
    // Un aviso pulsado lleva a su app: la que dice, la que se llama así o la del programa que lo mandó. Si está abierta, la trae
    Connections { target: Notifications; function onOpened(n) {
        const own = AppMenus.idOf(n.app), i = own ? {} : Apps.infoFor(n.desktop || n.app), id = own || (i.id || n.desktop || "").replace(/\.desktop$/, "")
        const w = Sway.windows.find(x => !x.dialog && (x.appId === id || (i.id && Apps.infoFor(x.appId).id === i.id)))
        if (w) { Sway.focusApp(w.appId); return }
        const pid = Notifications.pidOf(n.service || "")
        if (pid > 0 && Sway.windows.some(x => x.pid === pid)) { Sway.focusApp(Sway.windows.find(x => x.pid === pid).appId, pid); return }
        if (n.answers) return                                   // ya se lo hemos dicho: la abre ella
        if (own) Launcher.run("bc-shell", ["--app", own.slice(3)]); else if (i.id) Apps.launch(i.id); else UiState.toggleNotifCenter()
    } }
    AssistantCore { id: assistant; onCloseRequested: UiState.closePopups(); onParty: confetti.fire() }
    LayerWindow {
        id: halo
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-halo"; passthrough: true; absolute: true
        width: UiState.sw; height: UiState.sh
        shown: (UiState.assistantOpen || glow.opacity > 0.01 || confetti.running) && !UiState.locked && !UiState.classic
        Confetti { id: confetti; anchors.fill: parent; pieces: 130 }
        Item {
            id: glow
            anchors.fill: parent; opacity: UiState.assistantOpen ? 1 : 0; visible: opacity > 0.005
            Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 420 : 260); easing: Theme.springSmooth } }
            property real t: 0
            // Los colores recorren el borde: tres versiones giradas un tercio que se funden una en otra. Sin gráfica 3D,
            // solo se mueve al abrir y mientras piensa (después queda quieto y no gasta nada).
            NumberAnimation on t { from: 0; to: 1; duration: 7000; loops: Animation.Infinite; running: halo.shown && !Theme.reduced; paused: running && Quick.softwareRender && !assistant.busy && !moving.running }
            Timer { id: moving; interval: 2600; running: false }
            Connections { target: UiState; function onAssistantOpenChanged() { if (UiState.assistantOpen) moving.restart() } }
            readonly property int thick: Theme.px(40)
            Repeater {
                model: halo.shown ? 12 : 0
                Image {
                    required property int index
                    readonly property int f: Math.floor(index / 4)
                    readonly property string e: "tblr"[index % 4]
                    readonly property bool v: e === "l" || e === "r"
                    x: e === "r" ? parent.width - width : 0; y: e === "b" ? parent.height - height : v ? glow.thick : 0
                    width: v ? glow.thick : parent.width; height: v ? parent.height - 2 * glow.thick : glow.thick
                    opacity: (f === 0 ? 1 : Math.max(0, 0.5 + 0.5 * Math.cos(2 * Math.PI * (glow.t - f / 3)))) * (assistant.busy ? 1 : 0.86)
                    cache: true; asynchronous: false; smooth: false
                    source: width > 0 && height > 0 ? "image://redonda/halo/" + e + "/" + f + "/" + parent.width + "x" + parent.height + "/" + glow.thick : ""
                }
            }
        }
    }
    // Envío cercano: buscador de equipos (al enviar) y tarjeta de lo que llega
    property var nearbyFiles: []
    property bool nearbyOpen: false
    function nearbyApply() { Nearby.setReceiving(Settings.nearbyShare, Settings.nearbyName) }
    Connections { target: Settings; function onChanged() { root.nearbyApply() } }
    Connections { target: Shell; function onNearbyRequested(paths) { root.nearbyFiles = paths; Nearby.clearSend(); root.nearbyOpen = true; Nearby.startSearch() } }
    Connections { target: Nearby; function onOfferChanged() { if (Nearby.offer.name) Sounds.play("notify") } }
    // Vista rápida (Espacio) de Archivos y del escritorio: por encima de todas las ventanas. Solo recibe el ratón su
    // tarjeta; el teclado se queda en quien la abrió, así las flechas siguen cambiando de archivo
    property string quickApp: ""          // app que la abrió («» = escritorio)
    property int quickWin: 0
    property int quickPid: 0
    function quickLook(app, paths, index, rect, full) {
        if (!paths.length) { quick.open = false; return }
        quickL.active = true
        const w = app === "" ? null : Sway.windows.find(v => v.focused), sc = quickLookWin.screen
        const ox = (w ? w.decoX : 0) - (w && sc ? sc.virtualX : 0), oy = (w ? w.decoY : 0) - (w && sc ? sc.virtualY : 0)
        quick.from = rect.width > 0 ? Qt.rect(rect.x + ox, rect.y + oy, rect.width, rect.height) : Qt.rect(quickLookWin.width / 2 - 24, quickLookWin.height / 2 - 24, 48, 48)
        quickApp = app; UiState.quickDesk = app === ""; quickWin = w ? w.id : 0; quickPid = w && w.appId === app ? w.pid : 0
        quick.paths = paths; quick.index = index; quick.open = true; if (full) quick.full = true
    }
    function quickKey(k) {
        if (k === "cerrar") { if (quick.full) quick.full = false; else quick.open = false } else if (k === "completa") quick.full = !quick.full
        else quick.step(k === "siguiente" ? 1 : -1)
    }
    Connections {
        target: Shell
        function onQuickLookRequested(app, paths, index, x, y, w, h, full) { root.quickLook(app, paths, index, Qt.rect(x, y, w, h), full) }
        function onQuickLookKey(k) { root.quickKey(k) }
        // Una app pide ponerse delante (sin esto el compositor no la deja) o la que se pide ya estaba abierta
        function onFocusRequested(app, pid) { if (!Sway.focusApp(app, pid)) Sway.fresh(() => Sway.focusApp(app, pid)) }
    }
    Connections {      // al pasar a otra ventana (o al cerrar la suya) se cierra, como al cambiar de app en macOS
        target: Sway
        function onWindowsChanged() { if (quick.open && Sway.available && !Sway.windows.some(v => v.focused && v.id === root.quickWin) && (root.quickWin !== 0 || Sway.windows.some(v => v.focused))) quick.open = false }
    }
    Connections { target: UiState; function onLockedChanged() { if (UiState.locked) quick.open = false } function onQuickLook(p, i, r, f) { root.quickLook("", p, i, r, f) } function onQuickKey(k) { root.quickKey(k) } }
    // La tarjeta se carga al abrir la primera vista rápida; hasta entonces, sus valores en reposo
    QtObject { id: quickNone; property bool open: false; property bool full: false; readonly property bool busy: false; readonly property rect cardRect: Qt.rect(0, 0, 0, 0); function step(n) { } }
    readonly property var quick: quickL.item || quickNone
    LayerWindow {
        id: quickLookWin
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-vista-rapida"
        width: UiState.sw; height: UiState.sh
        shown: quick.busy && !UiState.locked
        inputRect: quick.full ? Qt.rect(0, 0, 0, 0) : quick.cardRect
        Loader {
            id: quickL
            anchors.fill: parent; active: false; source: "QuickLookCard.qml"
            onLoaded: { item.topInset = Qt.binding(() => UiState.barH); const q = item; q.closeRequested.connect(() => q.open = false); q.opened.connect((p) => { q.open = false; Quick.open(p) }) }
            Connections { target: quickL.item; function onOpenChanged() { UiState.quickOpen = quick.open; if (!quick.open && root.quickApp !== "") Shell.invokeApp(root.quickApp.replace(/^bc-/, ""), "quickLookClosed", root.quickPid) } }
        }
    }
    LayerWindow {
        id: nearWin
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-envio"; keyboard: "exclusive"
        width: UiState.sw; height: UiState.sh
        shown: (root.nearbyOpen || nearLoad.leaving) && !UiState.locked
        Loader { id: nearLoad; property bool leaving: false; anchors.fill: parent; active: nearWin.shown; focus: true; source: "NearbyPanel.qml"
                 onLoaded: { item.focus = true; item.files = Qt.binding(() => root.nearbyFiles); item.open = Qt.binding(() => root.nearbyOpen)
                             item.closeRequested.connect(() => { nearLoad.leaving = true; root.nearbyOpen = false; Nearby.stopSearch(); nearOut.restart() }) } }
        Timer { id: nearOut; interval: Theme.tBase + 20; onTriggered: { nearLoad.leaving = false; Nearby.clearSend() } }
    }
    LayerWindow {
        id: nearCardWin
        layer: "overlay"; edges: ["top", "right"]; scope: "bc-envio-aviso"
        margins: [UiState.topInset + Math.round(14 * root.u) - 16, Math.round(14 * root.u) - 20, 0, 0]
        width: Theme.px(330) + 40; height: Theme.px(124) + 36        // el alto mayor: la tarjeta crece y encoge dentro
        inputRect: Qt.rect(nearCard.x, nearCard.y, nearCard.width, Theme.px(nearCard.wanted))
        shown: (nearCard.busy || nearCard.opacity > 0) && !UiState.locked && !UiState.splashing
        NearbyCard { id: nearCard; x: 20; y: 16; width: Theme.px(330); height: Theme.px(wanted); Behavior on height { enabled: nearCard.opacity === 1; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
    }
    // Autorización de administrador (huella o contraseña): por encima de todo y con el teclado para ella
    LayerWindow {
        id: authWin
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-autorizar"; keyboard: "exclusive"
        width: UiState.sw; height: UiState.sh
        property bool live: false         // y lo que tarda en apagarse
        shown: live && !UiState.locked
        Loader { anchors.fill: parent; active: authWin.shown; focus: true; source: "AuthDialog.qml"; onLoaded: item.open = Qt.binding(() => PolkitAgent.active) }
        Timer { id: authOut; interval: Math.max(1, Theme.tBase); onTriggered: authWin.live = false }
        Connections { target: PolkitAgent; function onChanged() { if (PolkitAgent.active) { authOut.stop(); authWin.live = true } else if (authWin.live) authOut.start() } }
        Component.onCompleted: if (AppConfig.demo.indexOf("autorizar") === 0) PolkitAgent.demo(AppConfig.demo.split("-")[1] || "huella")
    }
    Timer { id: osdDelay; property string kind: "volume"; interval: 180; onTriggered: if (!UiState.locked) { osdWin.shown = true; osd.show(kind) } }
    // OSD de volumen y brillo
    LayerWindow {
        id: osdWin
        // Golden Gate (desde Tahoe): el indicador de volumen/brillo es una píldora de vidrio arriba a la derecha
        layer: "overlay"; edges: UiState.classic ? ["bottom"] : ["top", "right"]
        margins: UiState.classic ? [0, 0, Math.round(110 * root.u), 0] : [UiState.barH + Theme.px(6), Theme.px(10), 0, 0]
        scope: "bc-osd"; passthrough: true
        width: UiState.classic ? Math.round(260 * root.u) : Theme.px(300); height: UiState.classic ? Math.round(64 * root.u) : Theme.px(56)
        shown: false
        Osd { id: osd; scale: UiState.classic ? root.u : 1; transformOrigin: Item.TopLeft; onHidden: osdWin.shown = false
              width: UiState.classic ? 260 : osdWin.width; height: UiState.classic ? 64 : osdWin.height }
    }
    Timer { id: demoQ; interval: 300; property string q: "a"; onTriggered: spotlightRef.setText(q) }
    property var spotlightRef: null
    // Ventana recién abierta = ventana activa (como macOS). Si se abría mientras un menú, Spotlight o Aplicaciones
    // aún tenían el teclado (su fundido de salida), el compositor devolvía el foco a la ventana anterior.
    property var _knownWins: null
    Connections {
        target: typeof Sway !== "undefined" ? Sway : null
        function onWindowsChanged() {
            const ids = {}, fresh = []
            for (const w of Sway.windows) { ids[w.id] = true; if (root._knownWins && !root._knownWins[w.id] && !w.minimized) fresh.push(w) }
            root._knownWins = ids
            // (con Hyprland lo hace SwayControl al recibir «openwindow», al instante; esto queda para sway)
            if (!Sway.hyprland && fresh.length && !fresh[fresh.length - 1].focused) newFocus.restartWith(fresh[fresh.length - 1].id)
        }
    }
    Timer { id: newFocus; interval: 120; property int wid: -1
            function restartWith(i) { wid = i; restart() }
            onTriggered: if (wid >= 0) Sway.focusWindow(wid) }
    // Resultado de conectarse a una red Wi-Fi (antes no se avisaba: si fallaba, no se sabía por qué)
    Connections {
        target: Quick
        function onWifiResult(ok, ssid) {
            if (ok) Notifications.push("BC OS", qsTr("Wi-Fi"), qsTr("Conectado a «%1»").arg(ssid), "", 4000)
            else Notifications.push("BC OS", qsTr("Wi-Fi"), qsTr("No se pudo conectar a «%1». Revisa la contraseña.").arg(ssid), "", 8000)
        }
    }
    property var ccRef: null
    Timer { id: welcomeTimer; interval: 700; onTriggered: if (!UiState.locked) UiState.welcomeOpen = true }

    Binding { target: AppMenus; property: "battery"; value: SystemStatus.hasBattery }
    Splash { Component.onCompleted: { AppMenus.lookup = (id) => Apps.infoFor(id).name || ""; AppMenus.entry = (id) => Apps.infoFor(id) } }      // entrada al escritorio (y lo que se sabe de cada app, para la barra)

    // Menús de las apps que no son de BC, en la barra
    Binding { target: GlobalMenu; property: "wanted"; value: !UiState.win }
    Connections {
        target: Sway
        function onWindowsChanged() { root.settleFront() }
    }
    // La app de la barra. Mientras el panel tiene el teclado (Spotlight, Aplicaciones, «Acerca de»…) el compositor no da ninguna
    // ventana por activa, pero la barra sigue con la de antes, como en macOS; y al soltarlo espera a que vuelva
    // Los menús se manejan con el teclado. Hyprland se lo da al abrirse; sway solo si se pide entero (y a cambio Hyprland, pidiéndolo
    // entero, no dejaría pasar de un menú a otro por la barra). El de colocar ventanas sale al pasar por el botón verde: no quita nada
    readonly property bool menuKeys: UiState.typing || (UiState.popupOpen && UiState.tilePop === null && !Sway.hyprland)
    readonly property bool grabbing: menuKeys || UiState.missionOpen || UiState.switcherOpen || UiState.quickOpen || UiState.locked || UiState.welcomeOpen
                                     || UiState.screensaver || newsWin.shown || nearWin.shown || authWin.shown
    onGrabbingChanged: {
        if (!grabbing) { frontBack.restart(); return }
        const w = Sway.focusedWindow()
        if (w.pid > 0) Shell.holdFront(w.pid)       // las apps de BC y la Terminal, para no ponerse en gris mientras tanto
    }
    Timer { id: frontBack; interval: 400; onTriggered: root.settleFront() }
    function settleFront() {
        if (Sway.focusedAppId === "" && (grabbing || frontBack.running)) return
        if (!grabbing) Shell.holdFront(0)
        UiState.frontApp = Sway.focusedAppId
        const w = Sway.focusedWindow()
        if (UiState.menu === "" && !w.dialog) GlobalMenu.follow(w)      // con «Guardar como» delante siguen los menús de su app
    }
    Connections {
        target: UiState
        function onMenuChanged() {
            if (UiState.menu.indexOf("m") !== 0) { GlobalMenu.closed(); root.settleFront(); return }
            const m = AppMenus.menusFor(UiState.frontApp)[parseInt(UiState.menu.substring(1))]
            if (m && m.top !== undefined) GlobalMenu.aboutToShow(m.top)
        }
    }
    Connections {
        target: GlobalMenu
        function onFound(app, menus) { AppMenus.learn(app, menus) }
        function onSkillsFound(app, names) { AppMenus.learnSkills(app, names) }
    }

    // Botones de ventana para las apps que no son de BC
    WindowChrome { }

    // Barra superior
    LayerWindow {
        id: barWin
        layer: "top"; edges: ["top", "left", "right"]; exclusive: UiState.barH; scope: "bc-topbar"
        width: UiState.sw; height: UiState.barH
        // Con la pantalla bloqueada se queda (sin dibujar nada): si se quitara, el sitio útil cambiaría y las ventanas se moverían
        shown: !UiState.splashing && !UiState.win
        Loader { id: bar; anchors.fill: parent; visible: !root.covered; source: UiState.classic ? "TopBar.qml" : "MenuBar.qml"
                 transform: Translate { y: -UiState.barH * (1 - UiState.arrive) } }
        Rectangle { anchors.fill: parent; color: Theme.scrim; opacity: UiState.barDim; visible: opacity > 0 }      // «Reiniciar…» oscurece la pantalla entera, también la barra
    }

    // Pantallas adicionales (conexión en caliente): barra de menús y Dock propios en cada monitor
    Instantiator {
        id: docks2
        model: UiState.classic || UiState.win ? 0 : UiState.otherScreens.length
        delegate: QtObject {
            readonly property DockGG dockItem: dk2
            required property int index
            readonly property var modelData: UiState.otherScreens[index]
            property LayerWindow bar2: LayerWindow {
                screen: modelData
                layer: "top"; edges: ["top", "left", "right"]; exclusive: UiState.barH; scope: "bc-topbar"
                width: modelData.width; height: UiState.barH
                shown: !UiState.splashing
                MenuBar { anchors.fill: parent; visible: !root.covered; transform: Translate { y: -UiState.barH * (1 - UiState.arrive) } }
            }
            property LayerWindow snap2: LayerWindow {
                screen: modelData
                layer: "top"; edges: ["top", "bottom", "left", "right"]; scope: "bc-mosaico"; passthrough: true
                width: modelData.width; height: modelData.height
                shown: Sway.hyprland && !UiState.locked && (Sway.snapRect.width > 0 || sf2.busy)
                SnapFrame { id: sf2; origin: Qt.point(modelData.virtualX, modelData.virtualY) }
            }
            property LayerWindow mission2: LayerWindow {
                screen: modelData
                layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-mission"
                width: modelData.width; height: modelData.height
                shown: !UiState.classic && (UiState.missionOpen || mc2.t > 0)
                MissionControl { id: mc2; outName: modelData.name; origin: Qt.point(modelData.virtualX, modelData.virtualY) }
            }
            property LayerWindow dock2: LayerWindow {
                id: d2
                screen: modelData
                layer: "top"; edges: ["bottom", "left", "right"]; scope: "bc-dock"
                exclusive: Settings.dockAutohide ? 0 : Math.round(dk2.plateH + Theme.px(Theme.dockBottom) + Theme.px(4))
                width: modelData.width; height: Math.round(dk2.plateH + dk2.maxIcon - dk2.bs + Theme.px(60))
                inputRect: dk2.inputRect
                shown: !UiState.splashing && dk2.opacity > 0
                DockGG { id: dk2; anchors.fill: parent; visible: !root.covered && opacity > 0; opacity: UiState.missionOpen ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                         transform: Translate { y: d2.height * (1 - UiState.arrive) }
                         onLaunch: (k, n) => root.launch(k, n)
                         onLaunchDesktop: (id, n) => { if (!Apps.launch(id)) Notifications.push("BC OS", n, qsTr("No se pudo abrir la aplicación"), "", 4000) } }
            }
        }
    }

    // Barra de tareas (estilo Windows)
    LayerWindow {
        layer: "top"; edges: ["bottom", "left", "right"]; exclusive: UiState.taskH; scope: "bc-taskbar"
        width: UiState.sw; height: UiState.taskH
        shown: UiState.win && !UiState.splashing
        Loader {
            anchors.fill: parent; visible: !root.covered; active: UiState.win; source: "Taskbar.qml"
            onLoaded: { item.running = Qt.binding(() => root.runningKinds()); item.launched.connect((k, n) => { if (k !== "lanzador") UiState.closePopups(); root.launch(k, n) }) }
        }
    }

    // Dock
    LayerWindow {
        layer: "top"; edges: ["bottom"]; margins: [0, 0, Math.round(22 * root.u), 0]; scope: "bc-dock"
        width: Math.round(dockLoader.width * root.u); height: Math.round(dockLoader.height * root.u)
        shown: UiState.classic && !UiState.splashing && !root.covered && !UiState.win && !UiState.minimal
        Loader {
            id: dockLoader
            source: "Dock.qml"; active: UiState.classic
            scale: root.u
            transformOrigin: Item.TopLeft
            onLoaded: {
                item.launched.connect((k, n) => root.launch(k, n))
                item.running = Qt.binding(() => root.runningKinds())
            }
        }
    }

    // Dock Golden Gate: superficie a todo lo ancho (para ampliar sin recortes) que solo recibe el puntero en la placa
    Binding { target: UiState; property: "dockLeftInset"; value: dockWin.pos === "left" && !Settings.dockAutohide ? dockWin.thick - Theme.px(40) : 0 }
    Binding { target: UiState; property: "dockRightInset"; value: dockWin.pos === "right" && !Settings.dockAutohide ? dockWin.thick - Theme.px(40) : 0 }
    // Organizador visual (Stage Manager): tira de apps a la izquierda
    LayerWindow {
        id: stageWin
        layer: "top"; edges: ["left", "top", "bottom"]; scope: "bc-stage"
        width: Theme.px(190); height: UiState.sh - UiState.topInset
        exclusive: UiState.stageManager ? Theme.px(176) : 0
        shown: Sway.hyprland && !UiState.classic && !UiState.splashing && stageHold.up
        Linger { id: stageHold; on: UiState.stageManager; interval: Math.max(1, Theme.tSlow) }
        StageStrip { anchors.fill: parent; visible: !root.covered }
    }
    // Posición (Ajustes ▸ Escritorio y Dock): abajo, o a un lado con el Dock girado ±90° (iconos derechos)
    LayerWindow {
        id: dockWin
        readonly property string pos: Settings.dockPosition
        readonly property bool side: pos === "left" || pos === "right"
        readonly property real thick: Math.round(dockGG.plateH + dockGG.maxIcon - dockGG.bs + Theme.px(60))
        layer: "top"; scope: "bc-dock"
        edges: pos === "left" ? ["left", "top", "bottom"] : pos === "right" ? ["right", "top", "bottom"] : ["bottom", "left", "right"]
        exclusive: Settings.dockAutohide ? 0 : Math.round(dockGG.plateH + Theme.px(Theme.dockBottom) + Theme.px(4))
        width: side ? thick : UiState.sw
        height: side ? UiState.sh - UiState.topInset : thick
        // Zona del puntero en coordenadas de la superficie (con el Dock girado, su rectángulo girado)
        inputRect: {
            const r = dockGG.inputRect
            if (!side || r.width <= 0) return r
            const m = dockGG.mapToItem(dockWin.contentItem, r.x, r.y, r.width, r.height)
            return Qt.rect(Math.floor(m.x), Math.floor(m.y), Math.ceil(m.width), Math.ceil(m.height))
        }
        shown: !UiState.classic && !UiState.splashing && !UiState.win && dockGG.opacity > 0
        DockGG {
            id: dockGG
            visible: !root.covered && opacity > 0
            opacity: UiState.missionOpen ? 0 : 1       // Mission Control lo aparta: se apaga y vuelve, sin saltar
            Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
            turn: dockWin.pos === "left" ? 90 : dockWin.pos === "right" ? -90 : 0
            mirrored: dockWin.pos === "right"
            rotation: turn
            width: dockWin.side ? dockWin.height : dockWin.width
            height: dockWin.side ? dockWin.width : dockWin.height
            x: (dockWin.width - width) / 2; y: (dockWin.height - height) / 2
            transform: Translate { x: dockWin.side ? (dockWin.pos === "left" ? -1 : 1) * dockWin.width * (1 - UiState.arrive) : 0
                                   y: dockWin.side ? 0 : dockWin.height * (1 - UiState.arrive) }
            onLaunch: (k, n) => root.launch(k, n)
            onLaunchDesktop: (id, n) => { if (!Apps.launch(id)) Notifications.push("BC OS", n, qsTr("No se pudo abrir la aplicación"), "", 4000) }
        }
    }

    // Dictado: cápsula sobre el Dock; escribe donde esté el cursor y no toma el teclado
    LayerWindow {
        id: dictWin
        layer: "overlay"; edges: ["bottom"]; absolute: true; scope: "bc-dictado"
        margins: [0, 0, UiState.win ? UiState.taskH + 6 : UiState.classic ? Math.round(100 * root.u) : dockWin.side || Settings.dockAutohide ? 18 : dockWin.exclusive + 2, 0]
        width: 720; height: 84
        readonly property real pw: dictL.item ? dictL.item.pillW : 0
        inputRect: Qt.rect(Math.round((width - pw) / 2), 14, pw, 56)
        shown: dictL.item !== null && !dictL.item.gone && !UiState.locked
        Loader { id: dictL; active: false; anchors.fill: parent; source: "DictationPill.qml"; onLoaded: item.settings.connect(() => Launcher.launch("ajustes", "dictado")) }
        Component.onCompleted: { Dictation.watch(); if (AppConfig.demo.indexOf("dictado") === 0) { dictL.active = true; Dictation.demo(AppConfig.demo.split("-")[1] || "") } }
    }
    Connections { target: UiState; function onDictationAsked() { dictL.active = true; Dictation.toggle() } function onLockedChanged() { if (UiState.locked && dictL.active) Dictation.cancel() } }
    Connections { target: Sway; function onControlTapped() { if (!UiState.locked) Dictation.controlTap() } }
    Connections { target: Dictation; function onStateChanged() { if (Dictation.state !== "") dictL.active = true } }
    // Tiempo de uso: se apunta la app de delante mientras hay alguien usando el equipo, y su ventana se tapa al llegar al límite
    property bool idle: false
    readonly property bool notHere: idle || UiState.locked || UiState.screensaver
    onNotHereChanged: Usage.away(notHere)
    function usageId(a) { const i = Apps.infoFor(a); return { id: (i.id || a).replace(/\.desktop$/, ""), name: i.name || AppMenus.nameFor(a), cat: i.category || "" } }
    function usageFront() {
        if (!Usage.on || shield.typing) return          // escribiendo el código, el teclado lo tiene el panel
        const a = Sway.focusedAppId, w = a ? root.usageId(a) : null
        Usage.front(w ? w.id : "", w ? w.name : "", w ? w.cat : "")
    }
    Connections { target: Sway; function onWindowsChanged() { root.usageFront() } }
    Connections { target: Apps; function onChanged() { root.usageFront() } }
    Connections { target: Notifications; enabled: Usage.on; function onArrived(app) { if (app === "BC OS") return; const w = root.usageId(app), n = Apps.search(app).find((x) => x.name === app); Usage.note(n ? n.id.replace(/\.desktop$/, "") : w.id, app, n ? n.category : w.cat) } }
    Connections {
        target: Usage
        function onChanged() { root.usageFront() }
        function onWarned(kind, app, minutes) {
            Notifications.push(qsTr("Tiempo de uso"), kind === "inactividad" ? qsTr("Se acerca el tiempo de inactividad") : qsTr("Quedan %n minuto(s) de %1", "", minutes).arg(app),
                               kind === "inactividad" ? qsTr("Empieza en cinco minutos. Guarda lo que tengas abierto.") : qsTr("Guarda lo que tengas abierto."), "", 9000, ["bc-shell", "--app", "settings", "--open", kind === "inactividad" ? "inactividad" : "limites"])
        }
        function onWeeklyReport(perDay, percent) {
            Notifications.push(qsTr("Tiempo de uso"), qsTr("Tu semana: %1 al día de media").arg(Usage.span(perDay)), percent === 0 ? qsTr("Pulsa para ver el detalle.") : percent > 0 ? qsTr("Un %1 % más que la anterior.").arg(percent) : qsTr("Un %1 % menos que la anterior.").arg(-percent), "", 12000, ["bc-shell", "--app", "settings", "--open", "actividad"])
        }
    }
    LayerWindow {
        id: shieldWin
        layer: "top"; edges: ["top", "bottom", "left", "right"]; scope: "bc-limite"
        width: UiState.sw; height: UiState.sh
        readonly property var w: Usage.block.kind ? Sway.windows.find((v) => v.focused && !v.minimized) || null : null
        property rect at: Qt.rect(0, 0, 0, 0)
        function place() { if (!w) return; const r = Sway.frameOf(w, width); at = Qt.rect(r.x - (screen ? screen.virtualX : 0), r.y - (screen ? screen.virtualY : 0), r.width, r.height) }
        onWChanged: place()
        onWidthChanged: place()
        shown: (shield.on || shield.visible) && !UiState.locked
        keyboard: shield.typing ? "exclusive" : "none"
        inputRect: shield.on ? at : Qt.rect(0, 0, 1, 1)
        UsageShield {
            id: shield
            x: shieldWin.at.x; y: shieldWin.at.y; width: shieldWin.at.width; height: shieldWin.at.height
            block: Usage.block; on: !!Usage.block.kind && (shieldWin.w !== null || typing)
            onAccepted: root.minimizeGenie(Sway.focusedId)
        }
        Component.onCompleted: { if (AppConfig.demo === "uso-tapa") { Usage.demo(); Usage.setLimit({ id: "a", on: true, apps: ["bc-music"], cats: [], min: [0] }); at = Qt.binding(() => Qt.rect(Math.round(UiState.sw / 2) - 430, 150, 860, 560)); shield.block = { kind: "limite", key: "a", app: "bc-music", name: "Música", cats: [] }; shield.on = true } Usage.record(); root.usageFront() }
    }
    // Miniatura flotante de captura (como macOS): entra deslizándose abajo a la derecha, 5 s, pulsar = Vista previa
    LayerWindow {
        id: shotThumb
        layer: "overlay"; edges: ["bottom", "right"]; margins: [0, 16, Math.round(16 * root.u), 0]; scope: "bc-captura"
        width: Math.round(220 * root.u) + 20; height: Math.round(140 * root.u) + 20
        property string path: ""
        property real t: 0
        shown: path !== "" && !UiState.locked
        function show(p) { path = ""; path = p; slide.restart(); hideT.restart() }
        NumberAnimation { id: slide; target: shotThumb; property: "t"; from: 0; to: 1; duration: Theme.tBase; easing: Theme.springSmooth }
        NumberAnimation { id: slideOut; target: shotThumb; property: "t"; to: 0; duration: Theme.tSlow; easing.type: Easing.InCubic; onFinished: shotThumb.path = "" }
        Timer { id: hideT; interval: 5000; onTriggered: slideOut.start() }
        Item {
            x: 10 + (1 - shotThumb.t) * (shotThumb.width); y: 10; width: shotThumb.width - 20; height: shotThumb.height - 20
            opacity: shotThumb.t
            Rectangle { anchors.fill: parent; anchors.margins: -3; radius: 12; color: Qt.rgba(1, 1, 1, 0.85) }
            Image { anchors.fill: parent; source: shotThumb.path !== "" ? "file://" + shotThumb.path : ""; fillMode: Image.PreserveAspectCrop
                    sourceSize.width: Math.round(shotThumb.width * Math.max(1, Screen.devicePixelRatio)) + 2; asynchronous: true; smooth: true }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { hideT.stop(); Launcher.run("bc-shell", ["--app", "preview", "--open", shotThumb.path]); slideOut.start() } }
        }
    }

    // Notificación emergente
    LayerWindow {
        // Con el Dock a la derecha, los avisos se apartan para no taparlo
        layer: "top"; edges: ["top", "right"]; margins: [UiState.topInset + Math.round(14 * root.u) - 16, Math.round(14 * root.u) - 20 + (dockWin.pos === "right" && !Settings.dockAutohide ? dockWin.thick - Theme.px(40) : 0) + (UiState.assistantOpen ? Theme.px(398) : 0), 0, 0]; scope: "bc-notify"
        width: Math.round(321 * root.u) + 40; height: Math.round(80 * root.u) + 36 + (Notifications.buttons.length ? Math.round(34 * root.u) : 0)
        shown: (Notifications.visible || root._notifWasShown || root.notifLeaving) && !UiState.locked && !UiState.splashing && notifHost.opacity > 0.01   // sin encimarse al Centro de control ni al de notificaciones
        // Margen alrededor de la tarjeta: la sombra y el brillo del cristal no se cortan en el borde de la superficie
        Item { id: notifHost; x: 20; y: 16
        opacity: UiState.centerOpen || UiState.notifCenterOpen ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        NotificationCard {
            id: notifCard
            fluid: root._notifWasShown
            u: root.u
            title: Notifications.title
            body: Notifications.body
            app: Notifications.app
            icon: Notifications.icon
            buttons: Notifications.buttons
            onHoveredChanged: Notifications.hold(hovered)       // con el puntero encima no se va, como en macOS
            onDismissed: Notifications.dismiss()
        }
        }
        // La tarjeta vive en su propia superficie (siempre «visible»): la entrada se dispara con cada aviso
        Connections { target: Notifications; function onChanged() {
            if (Notifications.visible && !root._notifWasShown) { notifLeave.stop(); root.notifLeaving = false; notifCard.x = 0; notifCard.opacity = 1; notifSlide.play() }
            // Al irse (tiempo, cerrar o deslizar) sale hacia la derecha desvaneciéndose, en vez de desaparecer de golpe
            else if (!Notifications.visible && root._notifWasShown && !Theme.reducedMotion) { root.notifLeaving = true; notifLeave.restart() }
            root._notifWasShown = Notifications.visible } }
        ParallelAnimation {
            id: notifLeave
            NumberAnimation { target: notifCard; property: "x"; to: notifCard.width + 24; duration: Theme.d(Theme.durNotifyOut); easing: Theme.springSmooth }
            NumberAnimation { target: notifCard; property: "opacity"; to: 0; duration: Theme.d(Theme.durNotifyOut); easing: Theme.springSmooth }
            onFinished: { root.notifLeaving = false; notifCard.x = 0; notifCard.opacity = 1 }
        }
        SlideIn { id: notifSlide; target: notifCard; onSettled: notifCard.sync(); dx: UiState.classic ? 60 : 340; dy: 0; duration: UiState.classic ? 260 : Theme.durNotifyIn }   // Golden Gate: entra desde fuera por la derecha
    }

    // Pantalla completa (sin márgenes): bienvenida, bloqueo y salvapantallas
    LayerWindow {
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-full"
        keyboard: UiState.locked || UiState.welcomeOpen || UiState.screensaver ? "exclusive" : "none"
        width: UiState.sw; height: UiState.sh
        shown: UiState.welcomeOpen || UiState.locked || UiState.screensaver || saver.visible || lockView.visible || welcomeView.visible   // y lo que dura su salida
        Item {
            anchors.fill: parent
            // Solo se ve una vez en la vida del equipo: se carga entonces y se va al acabar
            Loader {
                id: welcomeView
                anchors.fill: parent; source: "Welcome.qml"; active: UiState.welcomeOpen || opacity > 0; focus: active
                opacity: UiState.welcomeOpen ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.tSlower; easing.type: Easing.InOutQuad } }
                onVisibleChanged: if (visible && item) begin()
                onLoaded: { item.finished.connect(() => UiState.welcomeOpen = false); begin() }
                function begin() { item.step = AppConfig.demo === "bienvenida-fondo" ? 2 : 0; item.forceActiveFocus() }
            }
            LockScreen { id: lockView; active: UiState.locked; onUnlocked: UiState.locked = false }
            Screensaver { id: saver; active: UiState.screensaver && !UiState.locked; onDismissed: UiState.screensaver = false }
        }
    }

    // Capa emergente: Centro de control, menús, lanzador, apagado, bloqueo y pantalla de carga
    LayerWindow {
        layer: "overlay"; edges: ["top", "bottom", "left", "right"]; scope: "bc-popups"
        margins: [UiState.topInset, 0, UiState.win ? UiState.taskH : 0, 0]
        id: popWin
        keyboard: root.menuKeys ? "exclusive" : "ondemand"
        Binding { target: UiState; property: "panelKeys"; value: popWin.active && popWin.visible }
        width: UiState.sw; height: UiState.sh - margins[0] - margins[2]      // lo que le da el compositor (anclada a los cuatro bordes)
        // Mientras se desvanece no coge el puntero (un clic justo después de cerrar un menú se perdía)
        inputRect: !UiState.popupOpen ? Qt.rect(0, 0, 1, 1) : UiState.tilePop && UiState.tilePop.near ? root.tileRect : Qt.rect(0, 0, 0, 0)
        // Al cerrar, la capa sigue visible un momento para que menús, Spotlight y paneles se desvanezcan
        shown: popHold.up
        Linger { id: popHold; on: UiState.popupOpen; interval: Theme.reduced ? 1 : Math.max(1, Theme.tSlow) }   // lo que dura el fundido de salida (sigue la escala de animación)
        Loader {
            id: popLoader; focus: true        // es un ámbito de foco: sin esto Esc no llegaba a cerrar nada
            anchors.fill: parent
            sourceComponent: Item {
                id: pop
                focus: true
                Keys.onEscapePressed: UiState.closePopups()
                // Flechas, letras e Intro para el menú abierto, esté donde esté el foco (un campo que se cierra lo deja en nadie)
                Keys.onPressed: (e) => { if (UiState.menu !== "" ? menu.press(e) : UiState.contextItems.length > 0 && ctx.press(e)) e.accepted = true }
                function catchKeys() { if (UiState.popupOpen && !UiState.typing) forceActiveFocus() }
                Connections {
                    target: UiState
                    function onMenuChanged() { Qt.callLater(pop.catchKeys) }
                    function onPopupOpenChanged() { Qt.callLater(pop.catchKeys) }
                }
                readonly property real m: Math.round(14 * root.u)

                Rectangle { anchors.fill: parent; color: "#000"; opacity: UiState.dim && UiState.classic ? 0.35 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                MouseArea { anchors.fill: parent; onClicked: UiState.closePopups() }

                Lazy {
                    id: lzCC; open: UiState.centerOpen && !UiState.classic
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        ControlCenterGG {
                            id: centerGG
                            Component.onCompleted: root.ccRef = centerGG
                            visible: !UiState.classic && opacity > 0
                            x: pop.width - pop.m - width
                            y: Theme.px(10)
                            opacity: lzCC.on ? 1 : 0
                            scale: lzCC.on || !Render.scaleAnimations ? 1 : 0.96     // por software, sin escalar (CPU)
                            transformOrigin: Item.TopRight
                            Behavior on opacity { id: bhCc; NumberAnimation { duration: Theme.d(bhCc.targetValue === 1 ? Theme.durControlCenter : 220); easing: Theme.springSmooth } }
                            Behavior on scale { id: bhCs; NumberAnimation { duration: Theme.d(bhCs.targetValue === 1 ? Theme.durControlCenter : 220); easing: bhCs.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
                        }
                    }
                }
                Lazy {
                    id: lzNC; open: UiState.notifCenterOpen
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        NotificationCenter {
                            id: notifCenter
                            // Solo se anima un desplazamiento corto desde la derecha. Antes se animaba «x», que también cambiaba
                            // al cargarse el panel (su ancho), y el panel cruzaba media pantalla desde la izquierda.
                            property real shift: lzNC.on ? 0 : Theme.px(48)
                            x: pop.width - width - Theme.px(16) + shift
                            // Si el Dock llega hasta la columna, acaba encima de él: «Editar widgets» caía sobre la papelera
                            readonly property bool overDock: dockWin.shown && !dockWin.side && (UiState.sw + dockGG.baseW) / 2 > pop.width - width - Theme.px(16)
                            y: 0; maxH: pop.height - (overDock ? dockWin.exclusive : 0)
                            opacity: lzNC.on ? 1 : 0
                            visible: opacity > 0
                            // Como macOS: sale rápido y frena al final
                            Behavior on shift { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                            Behavior on opacity { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                        }
                    }
                }
                Spotlight {
                    id: spotlight
                    Component.onCompleted: root.spotlightRef = spotlight
                    x: Math.max(8, Math.round((pop.width - width) / 2))
                    y: Math.round(pop.height * 0.22)
                    visible: opacity > 0
                    opacity: UiState.spotlightOpen ? 1 : 0
                    scale: UiState.spotlightOpen || !Render.scaleAnimations ? 1 : 0.97   // por software, sin escalar (CPU)
                    Behavior on opacity { id: bh2; NumberAnimation { duration: Theme.d(bh2.targetValue === 1 ? Theme.durSpotlight : 150); easing: Theme.springSmooth } }
                    Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durSpotlight); easing: Theme.springSmooth } }
                    onDone: UiState.closePopups()
                    Connections { target: UiState; function onSpotlightOpenChanged() { if (UiState.spotlightOpen) spotlight.reset() } }
                }
                SlideIn { target: spotlight; dy: -10; duration: Theme.durSpotlight; fade: false }
                Lazy {
                    id: lzAs; open: UiState.assistantOpen
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        Loader {
                            focus: true; Component.onCompleted: setSource("AssistantPanel.qml", { core: assistant, on: false })
                            onLoaded: { item.on = Qt.binding(() => lzAs.on); item.done.connect(UiState.closePopups) }
                            x: pop.width - Theme.px(14) - width; y: Theme.px(10); visible: opacity > 0
                            opacity: lzAs.on ? 1 : 0; scale: lzAs.on || !Render.scaleAnimations ? 1 : 0.95; transformOrigin: Item.TopRight
                            Behavior on opacity { id: bh3; NumberAnimation { duration: Theme.d(bh3.targetValue === 1 ? 260 : 160); easing: Theme.springSmooth } }
                            Behavior on scale { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSnappy } }
                        }
                    }
                }
                Lazy {
                    id: lzStack; open: UiState.stackOpen
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        // Pila de Descargas como en macOS («Automático»): en abanico con pocos elementos y el Dock abajo; si
                        // no, en rejilla. El abanico sube desde el icono curvándose a la derecha.
                        FileModel { id: dl; Component.onCompleted: place("downloads") }
                        Connections { target: UiState; function onStackOpenChanged() { if (UiState.stackOpen) dl.reload() } }
                        readonly property bool fan: !dockWin.side && dl.count > 0 && dl.count <= 9
                        Item {
                            id: fanStack
                            visible: parent.fan && t > 0.001
                            anchors.fill: parent
                            property real t: lzStack.on && parent.fan ? 1 : 0
                            Behavior on t { id: bh4; NumberAnimation { duration: Theme.d(bh4.targetValue === 1 ? 380 : 200); easing: Theme.springSmooth } }
                            readonly property real cx: dockGG.minimizeTarget.x
                            readonly property real baseY: pop.height - dockGG.plateH - Theme.px(22)
                            readonly property real ih: Theme.px(58)
                            readonly property int n: Math.min(9, dl.count) + 1     // + «Abrir en Archivos» arriba
                            Repeater {
                                model: fanStack.n
                                Item {
                                    id: fi
                                    readonly property bool opener: index === fanStack.n - 1
                                    readonly property var info: opener || fanStack.t <= 0 ? ({}) : dl.infoAt(index)
                                    readonly property string fname: opener ? qsTr("Abrir en Archivos") : (info.name || "")
                                    readonly property string fpath: info.path || ""
                                    // Cada elemento sale un poco después que el de debajo
                                    readonly property real p: Math.max(0, Math.min(1, fanStack.t * (fanStack.n + 2) / 3 - index / 3))
                                    width: Theme.px(64); height: fanStack.ih
                                    x: fanStack.cx - width / 2 + Theme.px(1.1) * index * index * p
                                    y: fanStack.baseY - (index + 1) * fanStack.ih * p
                                    rotation: index * 1.6 * p
                                    opacity: p
                                    transformOrigin: Item.Right
                                    // Icono
                                    FileGlyph { visible: !fi.opener; anchors.centerIn: parent; width: Theme.px(50); height: Theme.px(46); path: fi.fpath
                                                kind: fi.info.kind || "documento" }
                                    Rectangle {
                                        visible: fi.opener; anchors.centerIn: parent; width: Theme.px(40); height: width; radius: width / 2
                                        color: Theme.tone(Qt.rgba(0.2, 0.2, 0.22, 0.85), Qt.rgba(1, 1, 1, 0.9))
                                        border.width: 1; border.color: Theme.hairline
                                        Text { anchors.centerIn: parent; text: "↗"; color: Theme.selection; font.family: Theme.font; font.pixelSize: Theme.px(17); font.weight: Font.DemiBold }
                                    }
                                    // Nombre en pastilla oscura a la izquierda del icono
                                    Rectangle {
                                        anchors.right: parent.left; anchors.rightMargin: Theme.px(2); anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(Theme.px(240), lab.implicitWidth + Theme.px(18)); height: Theme.px(22); radius: height / 2
                                        color: fm.pressed ? Theme.accentSelected : fm.containsMouse ? Theme.accent : Qt.rgba(0.12, 0.12, 0.14, 0.82)
                                        Behavior on color { ColorAnimation { duration: Theme.cHover } }
                                        Text { id: lab; anchors.centerIn: parent; width: Math.min(implicitWidth, Theme.px(222)); text: fi.fname; elide: Text.ElideMiddle
                                               color: "white"; font.family: Theme.font; font.pixelSize: Theme.px(12); font.weight: Font.Medium }
                                    }
                                    MouseArea {
                                        id: fm; anchors.fill: parent; anchors.leftMargin: -Theme.px(240); hoverEnabled: true
                                        onClicked: { UiState.closePopups(); if (fi.opener) Launcher.launch("archivos", Files.placePath("downloads")); else Quick.open(fi.fpath) }
                                    }
                                }
                            }
                        }
                        // Pila de Descargas en rejilla, sobre su icono del Dock
                        Item {
                            id: stack
                            visible: !parent.fan && opacity > 0
                            opacity: lzStack.on ? 1 : 0
                            Behavior on opacity { id: bh5; NumberAnimation { duration: Theme.d(bh5.targetValue === 1 ? Theme.durPopover : 160) } }
                            width: Theme.px(360); height: Theme.px(dl.count === 0 ? 170 : 330)
                            // Junto a su icono: encima con el Dock abajo; al lado con el Dock a la izquierda o la derecha
                            x: dockWin.pos === "left" ? dockWin.thick - Theme.px(30)
                               : dockWin.pos === "right" ? pop.width - width - dockWin.thick + Theme.px(30)
                               : Math.min(pop.width - width - Theme.px(10), dockGG.minimizeTarget.x - width / 2)
                            y: dockWin.side ? Math.max(Theme.px(10), Math.min(pop.height - height - Theme.px(10), dockGG.mapToItem(null, dockGG.minimizeTarget.x, dockGG.minimizeTarget.y).y - height / 2))
                               : pop.height - height - dockGG.plateH - Theme.px(28)
                            Glass { anchors.fill: parent; radius: Theme.px(18); tintBoost: 0.35; originY: UiState.topInset }
                            Text { x: Theme.px(16); y: Theme.px(12); text: qsTr("Descargas"); color: Theme.label; font.family: Theme.font; font.pixelSize: Theme.px(13); font.weight: Font.Bold }
                            GridView {
                                x: Theme.px(8); y: Theme.px(38); width: parent.width - Theme.px(16); height: parent.height - Theme.px(80)
                                cellWidth: width / 4; cellHeight: Theme.px(82); clip: true; model: dl
                                delegate: Item {
                                    required property string name
                                    required property string filePath
                                    required property string kind
                                    width: GridView.view.cellWidth; height: GridView.view.cellHeight
                                    Rectangle { anchors.fill: parent; anchors.margins: Theme.px(2); radius: Theme.px(10); color: Theme.label; opacity: dlm.pressed ? 0.16 : dlm.containsMouse ? 0.08 : 0
                                                Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } } }
                                    FileGlyph { anchors.horizontalCenter: parent.horizontalCenter; y: Theme.px(4); kind: parent.kind; path: parent.filePath; width: Theme.px(52); height: Theme.px(44) }
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; y: Theme.px(54); width: parent.width - Theme.px(6); horizontalAlignment: Text.AlignHCenter
                                           elide: Text.ElideMiddle; text: parent.name; color: Theme.label; font.family: Theme.font; font.pixelSize: Theme.px(11) }
                                    MouseArea { id: dlm; anchors.fill: parent; hoverEnabled: true; onClicked: { UiState.closePopups(); Quick.open(parent.filePath) } }
                                }
                            }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: dl.count === 0 ? Math.round((parent.height - height) / 2 - Theme.px(4)) : Theme.px(14)
                                   text: dl.count === 0 ? qsTr("La carpeta está vacía") : qsTr("Abrir en Archivos") + "  ›"; color: dl.count === 0 ? Theme.labelSecondary : Theme.accentText
                                   font.family: Theme.font; font.pixelSize: Theme.px(12); opacity: dlo.pressed ? 0.6 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
                                   MouseArea { id: dlo; anchors.fill: parent; anchors.margins: -Theme.px(6); onClicked: { UiState.closePopups(); Launcher.launch("archivos", Files.placePath("downloads")) } } }
                        }
                        SlideIn { target: stack; dy: 14; duration: Theme.durPopover; fade: false }
                    }
                }
                Lazy {
                    id: lzGal; open: UiState.widgetGalleryOpen
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        // Galería de widgets («Editar widgets…» de macOS): añadir y quitar widgets del escritorio
                        Item {
                            id: gallery
                            visible: opacity > 0
                            opacity: lzGal.on ? 1 : 0
                            Behavior on opacity { id: bh6; NumberAnimation { duration: Theme.d(bh6.targetValue === 1 ? Theme.durPopover : 180) } }
                            width: Math.min(pop.width - Theme.px(40), Theme.px(1080)); height: Theme.px(230)
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: pop.height - height - Theme.px(90)
                            readonly property var lay: { try { return JSON.parse(Settings.widgetLayout || "{}") } catch (e) { return {} } }
                            readonly property var act: lay._activos || (Batteries.devices.length > 0 ? ["baterias", "app", "recordatorios"] : ["calendario", "reloj", "recordatorios"])   // los de fábrica, como en el escritorio
                            Glass { anchors.fill: parent; radius: Theme.px(24); tintBoost: 0.35; originY: UiState.topInset }
                            MouseArea { anchors.fill: parent }
                            Text { x: Theme.px(24); y: Theme.px(16); text: qsTr("Widgets"); color: Theme.label; font.family: Theme.font; font.pixelSize: Theme.px(17); font.letterSpacing: Theme.track(Theme.px(18)); font.weight: Font.Bold }
                            Rectangle { anchors.right: parent.right; anchors.rightMargin: Theme.px(18); y: Theme.px(14); width: Theme.px(64); height: Theme.px(26); radius: height / 2; color: okm.pressed ? Theme.accentSelected : Theme.accent; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                        Text { anchors.centerIn: parent; text: qsTr("Listo"); color: "white"; font.family: Theme.font; font.pixelSize: Theme.px(12); font.weight: Font.Bold }
                                        MouseArea { id: okm; anchors.fill: parent; onClicked: UiState.closePopups() } }
                            Row {
                                x: Theme.px(24); y: Theme.px(56); spacing: Theme.px(14)
                                Repeater {
                                    model: [ { k: "baterias", t: qsTr("Baterías"), i: "battery-level-80-symbolic" }, { k: "app", t: qsTr("Uso del equipo"), i: "power-profile-performance-symbolic" },
                                             { k: "recordatorios", t: qsTr("Recordatorios"), i: "view-list-symbolic" }, { k: "calendario", t: qsTr("Calendario"), i: "sidebar-calendar-symbolic" },
                                             { k: "reloj", t: qsTr("Reloj"), i: "document-open-recent-symbolic" }, { k: "tiempo", t: qsTr("Tiempo"), i: "weather-few-clouds-symbolic" },
                                             { k: "musica", t: qsTr("Música"), i: "folder-music-symbolic" }, { k: "fotos", t: qsTr("Fotos"), i: "folder-pictures-symbolic" } ]
                                    Item {
                                        required property var modelData
                                        readonly property bool on: gallery.act.indexOf(modelData.k) >= 0
                                        width: (gallery.width - Theme.px(48) - 7 * Theme.px(14)) / 8; height: Theme.px(150)
                                        Rectangle { anchors.fill: parent; radius: Theme.px(18); color: gam.pressed ? Theme.fillPressed : gam.containsMouse ? Theme.fillHover : Theme.fill; border.width: 1; border.color: Theme.separator
                                                    Behavior on color { ColorAnimation { duration: Theme.cHover } } }
                                        Rectangle { anchors.fill: parent; radius: Theme.px(18); color: "transparent"; border.width: 2; border.color: Theme.accent; opacity: parent.on ? 1 : 0; visible: opacity > 0
                                                    Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                                        Icon { anchors.horizontalCenter: parent.horizontalCenter; y: Theme.px(30); name: modelData.i; size: Theme.px(40); color: Theme.label }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; y: Theme.px(88); text: modelData.t; color: Theme.label; font.family: Theme.font; font.pixelSize: Theme.px(13); font.weight: Font.DemiBold }
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter; y: Theme.px(114); width: Theme.px(26); height: width; radius: width / 2
                                            id: gab; property real t: parent.on ? 1 : 0; Behavior on t { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
                                            color: Theme.fill
                                            Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.accent; opacity: 1 - gab.t; visible: opacity > 0 }
                                            // «+» que al ponerlo pierde el palo vertical y queda en «−»
                                            Rectangle { anchors.centerIn: parent; width: Theme.px(11); height: Theme.px(2); radius: height / 2; color: gab.t > 0.5 ? Theme.label : "white" }
                                            Rectangle { anchors.centerIn: parent; width: Theme.px(2); height: Theme.px(11) * (1 - gab.t); radius: width / 2; color: "white"; visible: height > 1 }
                                        }
                                        MouseArea { id: gam; anchors.fill: parent; hoverEnabled: true; onClicked: { if (!Settings.widgets) Settings.widgets = true; UiState.command("bc", (parent.on ? "widgetOff:" : "widgetOn:") + modelData.k) } }
                                    }
                                }
                            }
                        }
                        SlideIn { target: gallery; dy: 30; duration: Theme.durPopover; fade: false }
                    }
                }
                Lazy {
                    id: lzTile; open: UiState.tilePop !== null
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        // Popover del botón verde (macOS 27): «Mover y redimensionar», «Rellenar y organizar», pantalla completa
                        Item {
                            id: tilePop
                            property var at: UiState.tilePop          // se va desde donde estaba
                            Binding on at { when: UiState.tilePop !== null; value: UiState.tilePop; restoreMode: Binding.RestoreNone }
                            opacity: lzTile.on ? 1 : 0; visible: opacity > 0
                            Behavior on opacity { id: bh7; NumberAnimation { duration: Theme.d(bh7.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
                            width: Theme.px(232); height: tpCol.height + Theme.px(16)
                            x: at ? Math.min(pop.width - width - 8, at.x) : 0
                            y: at ? at.y - UiState.topInset + Theme.px(4) : 0
                            Glass { anchors.fill: parent; radius: Theme.px(14); tintBoost: 0.4 }
                            MouseArea { anchors.fill: parent }
                            Binding { target: root; property: "tileRect"; value: Qt.rect(tilePop.x, tilePop.y, tilePop.width, tilePop.height); restoreMode: Binding.RestoreNone }
                            HoverHandler { id: tpOver }
                            Timer { interval: 350; onTriggered: UiState.tilePop = null
                                    running: UiState.tilePop !== null && UiState.tilePop.near === true && !tpOver.hovered && !(root.greenOver && Sway.focusedId === UiState.tilePop.id) }
                            component TileBtn: Rectangle {
                                property string how; property var cells: []   // [x, y, w, h] en fracciones del icono
                                width: Theme.px(40); height: Theme.px(32); radius: Theme.px(8); color: tb.pressed ? Theme.fillPressed : tb.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                                Behavior on color { ColorAnimation { duration: Theme.cHover } }
                                Rectangle {
                                    anchors.centerIn: parent; width: Theme.px(26); height: Theme.px(20); radius: Theme.px(4); color: "transparent"
                                    border.width: Theme.px(2); border.color: Theme.label
                                    Repeater { model: parent.parent.cells
                                               Rectangle { required property var modelData; x: Theme.px(3) + modelData[0] * (parent.width - Theme.px(6)); y: Theme.px(3) + modelData[1] * (parent.height - Theme.px(6))
                                                           width: modelData[2] * (parent.width - Theme.px(6)); height: modelData[3] * (parent.height - Theme.px(6)); radius: Theme.px(1.5); color: Theme.label } }
                                }
                                MouseArea { id: tb; anchors.fill: parent; hoverEnabled: true; onClicked: { UiState.closePopups(); UiState.run("bc:tile:" + parent.how) } }
                            }
                            Column {
                                id: tpCol; x: Theme.px(12); y: Theme.px(10); spacing: Theme.px(4)
                                Text { text: qsTr("Mover y redimensionar"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                                Row { spacing: Theme.px(12)
                                      TileBtn { how: "left"; cells: [[0, 0, 0.5, 1]] }
                                      TileBtn { how: "right"; cells: [[0.5, 0, 0.5, 1]] }
                                      TileBtn { how: "top"; cells: [[0, 0, 1, 0.5]] }
                                      TileBtn { how: "bottom"; cells: [[0, 0.5, 1, 0.5]] } }
                                Line { width: Theme.px(208); color: Theme.separator }
                                Text { text: qsTr("Rellenar y organizar"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                                Row { spacing: Theme.px(12)
                                      TileBtn { how: "fill"; cells: [[0, 0, 1, 1]] }
                                      TileBtn { how: "center"; cells: [[0.2, 0.15, 0.6, 0.7]] }
                                      TileBtn { how: "leftq"; cells: [[0, 0, 0.33, 1]] }
                                      TileBtn { how: "rightq"; cells: [[0.33, 0, 0.67, 1]] } }
                                Line { width: Theme.px(208); color: Theme.separator }
                                Rectangle {
                                    width: Theme.px(208); height: Theme.px(26); radius: Theme.px(6); color: fsm.containsMouse ? Theme.accent : Theme.off(Theme.accent); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                    Text { x: Theme.px(8); anchors.verticalCenter: parent.verticalCenter; text: qsTr("Pantalla completa"); color: fsm.containsMouse ? "white" : Theme.label; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                           font.family: Theme.font; font.pixelSize: Theme.px(13) }
                                    MouseArea { id: fsm; anchors.fill: parent; hoverEnabled: true; onClicked: { UiState.closePopups(); Sway.toggleFullscreen(Sway.focusedId) } }
                                }
                            }
                        }
                        SlideIn { target: tilePop; dy: -4; duration: Theme.durMenuOpen; fade: false }
                    }
                }
                // Menú contextual (Dock, escritorio, widgets…)
                MenuPopup {
                    id: ctx
                    // Se guardan los elementos para que el menú se desvanezca al cerrarse
                    property var keep: []
                    readonly property bool opened: UiState.contextItems.length > 0
                    onOpenedChanged: if (opened) keep = UiState.contextItems
                    Connections { target: UiState; function onContextItemsChanged() { if (UiState.contextItems.length) ctx.keep = UiState.contextItems } }
                    visible: opacity > 0
                    opacity: opened ? 1 : 0
                    Behavior on opacity { id: bh8; NumberAnimation { duration: Theme.d(bh8.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
                    items: keep
                    x: Math.max(8, Math.min(pop.width - width - 8, UiState.contextPos.x))
                    y: Math.max(4, Math.min(pop.height - height - 8, UiState.contextPos.y - UiState.topInset - (UiState.contextPos.y > pop.height * 0.7 ? height : 0)))
                    onActivated: (cmd) => { UiState.closePopups(); UiState.run(cmd) }
                }
                SlideIn { target: ctx; dy: -4; duration: Theme.durMenuOpen; fade: false }
                Lazy {
                    id: lzCCc; open: UiState.centerOpen && UiState.classic
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        Loader {
                            id: center; source: "ControlCenter.qml"
                            scale: root.u
                            transformOrigin: Item.TopRight
                            x: pop.width - pop.m - width
                            y: UiState.win ? pop.height - center.height * root.u - pop.m : pop.m + (Notifications.visible ? (80 + 10) * root.u : 0)
                            opacity: lzCCc.on ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                        }
        SlideIn { target: center; dy: -12; fade: false }
                    }
                }
                SlideIn { target: menu; dy: -6; duration: Theme.tFast; fade: false }
                MenuPopup {
                    id: menu
                    readonly property var all: UiState.menu === "system" ? AppMenus.systemItems
                        : UiState.menu === "app" ? AppMenus.appMenu(UiState.frontApp)
                        : (UiState.menu.indexOf("m") === 0 ? (AppMenus.menusFor(UiState.frontApp)[parseInt(UiState.menu.substring(1))] || {items: []}).items : [])
                    property var keep: []
                    readonly property bool opened: UiState.menu !== "" && all.length > 0
                    onAllChanged: if (all.length) keep = all
                    items: keep
                    readonly property var menusNow: UiState.menu.indexOf("m") === 0 ? AppMenus.menusFor(UiState.frontApp) : null
                    onMenusNowChanged: if (menusNow) searchMenus = menusNow      // al cerrar conserva lo encontrado mientras se apaga
                    readonly property bool helpSearch: opened && keep.length > 0 && keep[0].search === true
                    Binding { target: UiState; property: "menuSearch"; value: menu.helpSearch }
                    onHelpSearchChanged: if (helpSearch && AppConfig.demo === "ayuda") Qt.callLater(() => menu.query = "ventana")   // capturas
                    visible: opacity > 0
                    opacity: opened ? 1 : 0
                    Behavior on opacity { id: bh9; NumberAnimation { duration: Theme.d(bh9.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
                    glide: true
                    x: Math.max(8, Math.min(pop.width - width - 8, UiState.menuX))
                    Behavior on x { enabled: menu.morph; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                    y: 4
                    onActivated: (cmd) => { UiState.closePopups(); UiState.run(cmd) }
                    onSubShown: (top) => GlobalMenu.aboutToShow(top)
                    onSide: (d) => { if (bar.item && bar.item.side) bar.item.side(d) }
                }
                Lazy {
                    id: lzLP; open: UiState.launcherOpen && !UiState.classic
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        Launchpad {
                            id: launchpad
                            visible: opacity > 0 && !UiState.classic
                            opacity: lzLP.on ? 1 : 0
                            Behavior on opacity { id: bh10; NumberAnimation { duration: Theme.d(bh10.targetValue === 1 ? Theme.durLaunchpad : 220); easing: Theme.springSmooth } }
                            Component.onCompleted: { launchpad.reset(); if (AppConfig.demo === "launchpad-editar") Qt.callLater(() => launchpad.editing = true)
                                                   if (AppConfig.demo === "launchpad-buscar") Qt.callLater(() => launchpad.demoSearch("libre"))
                                                   if (AppConfig.demo === "launchpad-menu") Qt.callLater(() => launchpad.more = true)
                                                   if (AppConfig.demo === "launchpad-carpeta") Qt.callLater(() => launchpad.openFolderAt(0, Qt.point(launchpad.width / 2, launchpad.height / 2))) }
                            onDone: UiState.closePopups()
                            onLaunch: (id, name) => { UiState.closePopups(); if (!Apps.launch(id)) Notifications.push("BC OS", name, qsTr("No se pudo abrir la aplicación"), "", 4000) }
                            Connections { target: UiState; function onLauncherOpenChanged() { if (UiState.classic) return; if (UiState.launcherOpen) launchpad.reset(); else launchpad.leave() } }
                        }
                    }
                }
                Lazy {
                    id: lzLW; open: UiState.launcherOpen && UiState.classic
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        Item {
                            id: launcherWrap
                            opacity: lzLW.on ? 1 : 0; visible: opacity > 0
                            Behavior on opacity { id: bh11; NumberAnimation { duration: bh11.targetValue === 1 ? Theme.tBase : Theme.d(Theme.durMenuClose) } }
                            anchors.fill: parent
                            Loader {
                                id: launcher; source: "LauncherPanel.qml"; focus: true
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Math.round(pop.height * 0.16)
                                onLoaded: {
                                    item.launchRequested.connect((id, name) => {
                                        UiState.closePopups()
                                        if (!Apps.launch(id)) Notifications.push("BC OS", name, qsTr("No se pudo abrir la aplicación"), "", 4000)
                                    })
                                    item.closeRequested.connect(UiState.closePopups); item.reset()
                                }
                            }
                            Connections { target: UiState; function onLauncherOpenChanged() { if (UiState.launcherOpen) launcher.item.reset() } }
                        }
        SlideIn { target: launcherWrap; dy: -14; duration: Theme.tBase; fade: false }
                    }
                }
                Lazy {
                    id: lzClip; open: UiState.clipboardOpen
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        Item {
                            id: clipWrap
                            opacity: lzClip.on ? 1 : 0; visible: opacity > 0
                            Behavior on opacity { id: bh12; NumberAnimation { duration: bh12.targetValue === 1 ? Theme.tBase : Theme.d(Theme.durMenuClose) } }
                            anchors.fill: parent
                            Loader {
                                id: clipL; source: "ClipboardPopup.qml"; focus: true
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Math.round(pop.height * 0.14)
                                onLoaded: { item.closeRequested.connect(UiState.closePopups); item.reset() }
                            }
                            Connections { target: UiState; function onClipboardOpenChanged() { if (UiState.clipboardOpen) clipL.item.reset() } }
                        }
                        SlideIn { target: clipWrap; dy: -14; duration: Theme.tBase; fade: false }
                    }
                }
                Lazy {
                    id: lzStart; open: UiState.startOpen
                    sourceComponent: Item {
                        width: pop.width; height: pop.height
                        Loader {
                            id: startMenu; source: "StartMenu.qml"; focus: true
                            opacity: lzStart.on ? 1 : 0; visible: opacity > 0
                            Behavior on opacity { id: bh13; NumberAnimation { duration: bh13.targetValue === 1 ? Theme.tBase : Theme.d(Theme.durMenuClose) } }
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: pop.height - height - 12
                            onLoaded: {
                                item.launchPinned.connect((k, n) => { UiState.closePopups(); root.launch(k, n) })
                                item.launchApp.connect((id, n) => { UiState.closePopups(); if (!Apps.launch(id)) Notifications.push("BC OS", n, qsTr("No se pudo abrir la aplicación"), "", 4000) })
                                item.closeRequested.connect(UiState.closePopups); item.reset()
                            }
                            Connections { target: UiState; function onStartOpenChanged() { if (UiState.startOpen) startMenu.item.reset() } }
                        }
        SlideIn { target: startMenu; dy: 28; duration: Theme.tBase; fade: false }
                    }
                }
                Lazy { id: lzFQ; open: UiState.forceQuitOpen; anchors.fill: parent; source: "ForceQuit.qml"; onLoaded: item.on = Qt.binding(() => lzFQ.on) }
                Lazy { id: lzAbout; open: UiState.aboutApp !== ""; anchors.fill: parent; source: "AboutApp.qml"; onLoaded: item.on = Qt.binding(() => lzAbout.on) }
                Lazy { id: lzShot; open: UiState.screenshotOpen; anchors.fill: parent; source: "ScreenshotPanel.qml"; onLoaded: item.on = Qt.binding(() => lzShot.on) }
                Lazy { id: lzEmoji; open: UiState.emojiOpen; anchors.fill: parent; source: "EmojiPicker.qml"; onLoaded: item.on = Qt.binding(() => lzEmoji.on) }
                Lazy {
                    id: lzPower; open: UiState.powerAction !== ""; anchors.fill: parent; source: "PowerDialog.qml"
                    Binding { target: UiState; property: "barDim"; value: lzPower.item ? lzPower.item.opacity : 0 }
                    onLoaded: {
                        item.cancelled.connect(() => UiState.powerAction = "")
                        item.confirmed.connect((a) => {
                            UiState.powerAction = ""
                            root.leave(a)
                        })
                        const d = item; Qt.callLater(() => { if (UiState.powerAction !== "") d.open(UiState.powerAction) })
                    }
                    // Si se cierra desde fuera también se funde (y si se vuelve a pedir mientras se va, vuelve)
                    Connections { target: UiState; enabled: lzPower.status === Loader.Ready; function onPowerActionChanged() { if (UiState.powerAction === "") lzPower.item.close(); else lzPower.item.open(UiState.powerAction) } }
                }
            }
        }
    }

    Timer { id: liveInstall; interval: 2500; onTriggered: Launcher.run("bc-shell", ["--app", "installer"]) }
    Component.onCompleted: {
        Shell.holdFront(0)
        if (AppConfig.splash) UiState.splashing = true; else UiState.arrive = 1
        if (AppConfig.demo === "") nearbyApply()
        UiState.classic = AppConfig.classic
        // El panel se reinició con la pantalla bloqueada (fallo): sigue bloqueada
        if (AppConfig.demo === "" && Quick.lockFlag()) UiState.locked = true
        // Sistema live (ISO): como el instalador de macOS, «Instalar BC OS» se abre solo al entrar
        if (AppConfig.demo === "" && Installer.live && !UiState.locked) liveInstall.start()
        UiState.style = Settings.desktopStyle === "win" ? "win" : "mac"
        UiState.widgets = Settings.widgets
        UiState.mode = Settings.mode
        // En la ISO live no hay bienvenida (taparía el instalador): se abre «Instalar BC OS»
        if (AppConfig.splash && !Settings.welcomed && !Installer.live) welcomeTimer.start()
        else if (AppConfig.splash && !Installer.live && !UiState.classic && Quick.systemVersion() !== "?" && Settings.seenVersion !== Quick.systemVersion()) newsOpen = true
        if (AppConfig.demo === "win") UiState.style = "win"
        const d = AppConfig.demo
        if (d === "lock" || d === "fondo-animado-bloqueo") UiState.locked = true
        else if (d === "salvapantallas" || d === "fondo-animado-salvapantallas") UiState.screensaver = true
        else if (d === "center") UiState.centerOpen = true
        else if (d === "pila") UiState.stackOpen = true
        else if (d === "mission") UiState.toggleMission()
        else if (d === "ayuda") { const ms = AppMenus.menusFor(UiState.frontApp); UiState.openMenu("m" + (ms.length - 1), Theme.px(420)) }
        else if (d === "tile") UiState.tilePop = { x: 300, y: 90 }
        else if (d === "center-edit") { UiState.centerOpen = true; if (ccRef) ccRef.editing = true }
        else if (d === "notif") UiState.notifCenterOpen = true
        else if (d === "spotlight") UiState.spotlightOpen = true
        else if (d === "asistente") UiState.assistantOpen = true
        else if (d === "spotlight-q") { UiState.spotlightOpen = true; demoQ.start() }
        else if (d === "spotlight-f") { UiState.spotlightOpen = true; demoQ.q = "lago"; demoQ.start() }
        else if (d.indexOf("launchpad") === 0) UiState.launcherOpen = true
        else if (d === "menu") UiState.menu = "system"
        else if (d === "light") Settings.appearance = "light"
        else if (d === "widgets") UiState.widgetGalleryOpen = true
        else if (d === "menu") UiState.openMenu("system", 12)
        else if (d === "power") UiState.openPower("poweroff")
        else if (d === "forzar") UiState.run("bc:forcequit")
        else if (d === "emoji") UiState.run("bc:emoji")
        else if (d === "captura") UiState.screenshotOpen = true
        else if (d === "grabando") UiState.recording = true
        else if (d === "launcher") UiState.toggleLauncher()
        else if (d === "centro") UiState.centerOpen = true
        else if (d === "bienvenida" || d === "bienvenida-fondo") UiState.welcomeOpen = true
        else if (d === "contexto") UiState.openContextMenu([{ label: qsTr("Abrir"), cmd: "" }, { label: qsTr("Vaciar papelera…"), cmd: "" }, { sep: true },
                                                             { label: qsTr("Obtener información"), cmd: "" }, { label: qsTr("Renombrar"), cmd: "" }], Qt.point(UiState.sw * 0.6, UiState.sh - 160))
        else if (d === "inicio") { UiState.style = "win"; UiState.toggleLauncher() }
        else if (d === "tienda" || d === "monitor" || d === "ajustes") launch(d, "")
    }
}
