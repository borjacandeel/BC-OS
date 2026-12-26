import QtQuick
import QtQuick.Window
import BCShell

// Mission Control (Ctrl+↑, F3, 3 dedos hacia arriba): las ventanas del escritorio actual se despliegan desde su
// posición real a una rejilla sin solaparse; arriba, la barra de Spaces (escritorios) con «+» para crear otro.
// Clic en una ventana: se enfoca; arrastrarla a un escritorio: se mueve allí. Las miniaturas salen de una captura
// de la pantalla con grim tomada al abrir.
Item {
    id: mc
    anchors.fill: parent
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    property bool open: UiState.missionOpen
    property real t: 0                         // 0 = ventanas en su sitio · 1 = rejilla
    property string shot: ""
    property var wins: []
    signal closed()
    // Multipantalla: cada pantalla adicional tiene su propio Mission Control con sus escritorios y ventanas
    property string outName: ""                 // vacío = pantalla principal (escritorio enfocado)
    property point origin: Qt.point(0, 0)       // posición de la pantalla en el escritorio global
    readonly property string tag: "mission" + (outName ? "-" + outName : "")

    readonly property var spaces: Sway.workspaces.filter(w => w.name !== "__i3_scratch" && (outName === "" || w.output === outName))
    readonly property var current: (outName === "" ? spaces.find(w => w.focused) : spaces.find(w => w.visible)) || null

    onOpenChanged: if (open) Sway.fresh(() => { if (mc.open) mc.start() }); else { waiting.stop(); if (t > 0) outAnim.restart(); else done() }
    // La ventana que se ve: las de BC llevan alrededor su sombra (32 px) cuando no la hace el compositor, y sin quitarla
    // cada miniatura arrastraba una franja del escritorio
    // (inX, inY: dónde empieza dentro de su propia captura, que no lleva la barra de título que dibuja sway)
    function framed(w) { const f = Sway.frameOf(w, UiState.sw)
                         return Object.assign({}, w, { decoX: f.x, decoY: f.y, rectW: f.width, rectH: f.height, inX: f.x - w.decoX, inY: f.y - w.decoY - (w.decoH || 0) }) }
    // Las ventanas tapadas por otra, o que se salen de la pantalla, se capturan aparte: en la captura de la pantalla no
    // están enteras y su miniatura enseñaba lo que tienen encima. Las demás salen todas de una sola captura
    property var own: ({})                     // id → ruta de su captura ("" mientras llega; sin entrada: la de la pantalla)
    function hidden(i) {
        const w = wins[i], x = w.decoX - origin.x, y = w.decoY - origin.y
        if (x < 0 || y < 0 || x + w.rectW > width || y + w.rectH > height) return true
        return wins.some((o, j) => j > i && o.decoX < w.decoX + w.rectW && w.decoX < o.decoX + o.rectW && o.decoY < w.decoY + w.rectH && w.decoY < o.decoY + o.rectH)
    }
    function start() {
        ++round
        wins = Sway.windows.filter(w => !w.minimized && current && w.workspace === current.name && w.rectW > 0
                                        && (UiState.missionApp === "" || w.appId === UiState.missionApp)).map(framed)
        shot = ""
        const alone = {}
        wins.forEach((w, i) => { if (w.handle && hidden(i)) alone[w.id] = "" })
        own = alone
        for (const id in alone) Quick.captureWindow("mw-" + id, wins.find(w => String(w.id) === id).handle)
        Quick.capture(tag, outName === "" ? "" : origin.x + "," + origin.y + " " + Math.round(width) + "x" + Math.round(height))
        t = 0; ready = 0; begun = false
        if (primed) begin(); else waiting.restart()
    }
    // El gesto empieza cuando las miniaturas están listas (unas centésimas): antes salía al momento y las ventanas eran
    // tarjetas negras hasta que llegaba la captura. Si tarda demasiado, empieza igual y aparecen por el camino
    property int ready: 0
    property bool begun: false
    property int round: 0                       // cada vez que se abre: las ventanas se ponen de nuevo, sin animar
    Keyed { id: kWins; list: mc.wins; key: "id"; scope: () => mc.round; linger: Theme.tBase }
    // La que se suelta en otro escritorio se va, y las que quedan se reparten el sitio
    function sent(id) { mc.wins = mc.wins.filter(w => w.id !== id) }
    // También el fondo desenfocado: sin él, salía a mitad del gesto, de golpe y a toda la pantalla
    readonly property bool primed: ready >= wins.length && (Quick.realBlur || back.painted)
    onPrimedChanged: if (primed && waiting.running) begin()
    // Si la captura de la pantalla no ha llegado, ya no sirve: saldría en ella Mission Control. Cada ventana, por su cuenta
    property bool late: false
    function begin() {
        waiting.stop(); begun = true; late = shot === ""
        const o = Object.assign({}, own), more = late ? wins.slice() : []
        // Y las de los demás escritorios, para verlas en su miniatura
        if (UiState.missionApp === "") for (const w of Sway.windows) if (!w.minimized && w.rectW > 0 && (!current || w.workspace !== current.name) && spaces.some(s => s.name === w.workspace)) more.push(w)
        for (const w of more) if (w.handle && o[w.id] === undefined) { o[w.id] = ""; Quick.captureWindow("mw-" + w.id, w.handle) }
        own = o; inAnim.restart()
    }
    // Solo la ventana, con sus esquinas redondas
    function part(w, x, y, path) { return "image://redonda/trozo/" + Theme.windowRadius + "/" + [x, y, w.rectW, w.rectH].map(Math.round).join("_") + "/" + path }
    function photo(w) { const p = own[w.id]; return p !== undefined ? (p === "" ? "" : part(w, w.inX, w.inY, p)) : shot === "" || !current || w.workspace !== current.name ? "" : part(w, w.decoX - origin.x, w.decoY - origin.y, shot.substring(7)) }
    Timer { id: waiting; interval: 400; onTriggered: mc.begin() }
    Connections {
        target: Quick
        function onCaptured(tag, path, ok) {
            if (tag === mc.tag) { if (ok && !mc.begun) { mc.shot = ""; mc.shot = "file://" + path } else if (ok) Quick.forgetShot(path) }
            else if (tag.startsWith("mw-") && mc.own[tag.substring(3)] !== undefined) {
                const o = Object.assign({}, mc.own)
                if (ok) o[tag.substring(3)] = path; else delete o[tag.substring(3)]   // sin ella, la de la pantalla
                mc.own = o
            }
        }
    }
    NumberAnimation { id: inAnim; target: mc; property: "t"; to: 1; duration: Theme.d(Theme.durMissionControl); easing: Theme.springSmooth }
    NumberAnimation { id: outAnim; target: mc; property: "t"; to: 0; duration: Theme.d(Theme.durMissionControl * 0.8); easing: Theme.springSmooth; onFinished: mc.done() }

    // Las capturas (unos megas en memoria) no se quedan al cerrar
    function done() {
        if (shot !== "") Quick.forgetShot(shot.substring(7))
        for (const id in own) if (own[id] !== "") Quick.forgetShot(own[id])
        shot = ""; own = ({}); closed()
    }
    function close(focusId) {
        if (focusId !== undefined && focusId >= 0) Sway.focusWindow(focusId)
        UiState.missionOpen = false
    }

    // Fondo: escritorio desenfocado y oscurecido
    readonly property bool solid: back.painted && back.opacity === 1 && width > 0
    onSolidChanged: if (Window.window) Layer.setOpaque(Window.window, solid ? Qt.rect(0, 0, width, height) : Qt.rect(0, 0, 0, 0))
    Glass { id: back; late: mc.begun && mc.t > 0; anchors.fill: parent; radius: 0; shadow: false; rim: false; tintBoost: 0.15 - Theme.glassAdapt; vignette: true
            // Por software, el fundido a pantalla completa es lo más caro: al abrir acaba a la mitad; al cerrar
            // solo cuenta el final, y termina antes que el gesto (los últimos fotogramas, casi parados, ya no lo pagan)
            opacity: !Render.software ? mc.t : outAnim.running ? Math.max(0, Math.min(1, (mc.t - 0.03) / 0.09)) : Math.min(1, mc.t * 2) }
    // Con desenfoque real no hay imagen propia: el oscurecido y la viñeta van aparte
    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.25 * mc.t; visible: Quick.realBlur && mc.t > 0 }
    // Profundidad atmosférica: viñeta suave (bordes más oscuros, centro despejado) con cuatro degradados baratos
    Item {
        anchors.fill: parent; opacity: 0.55 * mc.t; visible: Quick.realBlur && opacity > 0
        Rectangle { width: parent.width; height: parent.height * 0.32
                    gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.55) } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { y: parent.height * 0.72; width: parent.width; height: parent.height * 0.28
                    gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.45) } } }
        Rectangle { width: parent.width * 0.2; height: parent.height
                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.4) } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { x: parent.width * 0.8; width: parent.width * 0.2; height: parent.height
                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.4) } } }
    }
    MouseArea { anchors.fill: parent; onClicked: mc.close() }
    focus: mc.open
    Keys.onEscapePressed: mc.close()

    // ---- Barra de Spaces ---------------------------------------------------------------------
    Row {
        id: spacesRow
        visible: UiState.missionApp === ""   // Exposé de app: sin barra de escritorios, como macOS
        anchors.horizontalCenter: parent.horizontalCenter
        y: px(18) - (1 - mc.t) * px(140)
        Keyed { id: kSp; list: mc.spaces; key: "name"; linger: Theme.tSlow }
        Repeater {
            model: kSp.model
            delegate: Item {
                id: sp
                required property string k
                required property bool out
                readonly property var modelData: kSp.map[k]
                // Un escritorio nuevo abre hueco (y uno que desaparece lo cierra)
                property bool born: kSp.quiet
                Component.onCompleted: born = true
                property real t: born && !out ? 1 : 0
                Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                width: Math.round(px(192 + 18) * t); height: spCol.height; opacity: Math.max(0, 1.6 * t - 0.6)
              Column {
                id: spCol
                spacing: px(6)
                Item {
                    id: thumb
                    width: px(192); height: Math.round(width * UiState.sh / UiState.sw)
                    scale: spDrop.containsDrag ? 1.06 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                    Image { anchors.fill: parent; asynchronous: true; sourceSize: Qt.size(width, height)
                            opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                            source: "image://redonda/" + px(8) + "@" + px(192) + "/50/" + (Settings.wallpaper !== "" ? Settings.wallpaper : ":/BCShell/assets/wallpaper-default.png") }
                  Item {
                    anchors.fill: parent; clip: true
                    // Ventanas del escritorio en miniatura, en su sitio (como macOS), con el icono de su app
                    Keyed { id: kMin; list: Sway.windows.filter(w => w.workspace === sp.k && !w.minimized && w.rectW > 0).map(mc.framed); key: "id"; linger: Theme.tBase }
                    Repeater {
                        model: kMin.model
                        delegate: Rectangle {
                            id: mini
                            required property string k
                            required property bool out
                            readonly property var modelData: kMin.map[k]
                            property bool born: kMin.quiet
                            Component.onCompleted: born = true
                            opacity: born && !out ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                            readonly property real u: thumb.width / Math.max(1, UiState.sw)
                            x: (modelData.decoX - mc.origin.x) * u; y: (modelData.decoY - mc.origin.y) * u
                            width: Math.max(px(6), modelData.rectW * u); height: Math.max(px(4), modelData.rectH * u)
                            radius: px(3); color: Theme.windowBg; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                            // Lo que tiene de verdad; mientras llega (o si no se puede capturar), el icono de su app
                            Image { id: pic; anchors.fill: parent; asynchronous: true; cache: false; source: mc.begun ? mc.photo(mini.modelData) : ""; sourceSize: Qt.size(width, height)
                                    opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
                            FadeImage {
                                level: 1 - pic.opacity
                                readonly property var info: { Apps.count; return Apps.infoFor(parent.modelData.appId) }
                                anchors.centerIn: parent; width: Math.min(px(18), parent.height * 0.7); height: width
                                smooth: true; mipmap: true; sourceSize: Qt.size(64, 64)
                                source: Theme.app(info.iconPath || ":/BCShell/apps/application-default.svg")
                                LiveIcon { anchors.fill: parent; appId: parent.parent.modelData.appId }      // día y hora de ahora
                            }
                        }
                    }
                  }
                    Rectangle { anchors.fill: parent; radius: px(8); color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, spMa.containsMouse ? 0.6 : 0.3)
                                Behavior on border.color { ColorAnimation { duration: Theme.cHover } } }
                    Rectangle { anchors.fill: parent; radius: px(8); color: "transparent"; border.width: px(3); border.color: "white"
                                opacity: sp.modelData.focused || spDrop.containsDrag ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    DropArea { id: spDrop; anchors.fill: parent; keys: ["bc-window"]
                               onDropped: (d) => { const id = d.source.winId; Sway.moveToWorkspace(id, sp.k); if (!mc.current || mc.current.name !== sp.k) mc.sent(id) } }
                    MouseArea { id: spMa; anchors.fill: parent; hoverEnabled: true; onClicked: { Sway.switchWorkspace(sp.k); mc.close() } }
                }
                TextFade { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Escritorio %1").arg(sp.modelData.num >= 0 ? sp.modelData.num : sp.modelData.name)
                       color: "white"; font.family: Theme.font; font.pixelSize: px(12); font.weight: sp.modelData.focused ? Font.DemiBold : Font.Normal }
              }
            }
        }
        // Añadir escritorio
        Rectangle {
            width: px(56); height: Math.round(px(192) * UiState.sh / UiState.sw); radius: px(8); color: Qt.rgba(1, 1, 1, addMa.pressed ? 0.30 : addMa.containsMouse || addDrop.containsDrag ? 0.22 : 0.12)
            Behavior on color { ColorAnimation { duration: Theme.cHover } }
            Text { anchors.centerIn: parent; text: "+"; color: "white"; font.pixelSize: px(30); font.weight: Font.Light }
            // Soltar una ventana aquí crea un escritorio nuevo con ella (como arrastrarla arriba en macOS)
            DropArea { id: addDrop; anchors.fill: parent; keys: ["bc-window"]
                       onDropped: (d) => { let n = 1; for (const w of mc.spaces) n = Math.max(n, w.num + 1); const id = d.source.winId; Sway.moveToWorkspace(id, String(n)); mc.sent(id) } }
            scale: addDrop.containsDrag ? 1.15 : 1
            Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
            MouseArea { id: addMa; anchors.fill: parent; hoverEnabled: true
                        onClicked: { let n = 1; for (const w of mc.spaces) n = Math.max(n, w.num + 1); Sway.switchWorkspace(String(n)); mc.close() } }
        }
    }

    // ---- Ventanas ----------------------------------------------------------------------------
    readonly property rect area: Qt.rect(px(80), px(190), width - px(160), height - px(260))
    // Agrupar por app (Ajustes ▸ Escritorio y Dock): las ventanas de una misma app se apilan juntas en un hueco,
    // ligeramente desplazadas, con un solo icono, como «Agrupar ventanas por aplicación» de macOS
    readonly property bool grouped: Settings.missionGroup && UiState.missionApp === ""
    readonly property var place: {
        const out = [], gi = {}, count = []
        for (let i = 0; i < wins.length; ++i) {
            const k = grouped ? wins[i].appId : "#" + i
            if (gi[k] === undefined) { gi[k] = count.length; count.push(0) }
            out.push({ g: gi[k], j: count[gi[k]]++ })
        }
        for (const o of out) o.n = count[o.g]
        return { list: out, slots: count.length }
    }
    readonly property int nSlots: place.slots
    readonly property int cols: Math.max(1, Math.ceil(Math.sqrt(nSlots * area.width / area.height / 1.6)))
    readonly property int rows: Math.max(1, Math.ceil(nSlots / cols))
    function slot(i, w) {
        const p = place.list[i] || { g: i, j: 0, n: 1 }
        const off = p.n > 1 ? px(22) : 0, spread = off * (p.n - 1)
        const cw = area.width / cols, ch = area.height / rows
        const r = Math.floor(p.g / cols), c = p.g % cols
        const inRow = Math.min(cols, nSlots - r * cols)
        const sc = Math.min(1, (cw - px(40) - spread) / w.rectW, (ch - px(50) - spread) / w.rectH)
        const ww = w.rectW * sc, hh = w.rectH * sc
        const rowOffset = (cols - inRow) * cw / 2
        return Qt.rect(area.x + rowOffset + c * cw + (cw - ww - spread) / 2 + p.j * off,
                       area.y + r * ch + (ch - hh - spread) / 2 + p.j * off, ww, hh)
    }
    Repeater {
        model: kWins.model
        delegate: Item {
            id: wd
            required property string k
            required property bool out
            readonly property var modelData: kWins.map[k]
            readonly property int index: mc.wins.findIndex(w => String(w.id) === k)
            readonly property int winId: modelData.id
            readonly property rect a: Qt.rect(modelData.decoX - mc.origin.x, modelData.decoY - mc.origin.y, modelData.rectW, modelData.rectH)
            readonly property rect b: index < 0 ? Qt.rect(bx, by, bw, bh) : mc.slot(index, modelData)
            property real bx: b.x; property real by: b.y; property real bw: b.width; property real bh: b.height
            component Move: NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth }
            Behavior on bx { enabled: mc.t === 1; Move { } }
            Behavior on by { enabled: mc.t === 1; Move { } }
            Behavior on bw { enabled: mc.t === 1; Move { } }
            Behavior on bh { enabled: mc.t === 1; Move { } }
            readonly property var pl: mc.place.list[index] || { j: 0, n: 1 }
            readonly property bool front: pl.j === pl.n - 1
            visible: mc.begun || mc.t > 0
            z: dma.containsMouse ? 100 : pl.j
            readonly property real tx: a.x + (bx - a.x) * mc.t
            readonly property real ty: a.y + (by - a.y) * mc.t
            x: tx; y: ty
            width: a.width + (bw - a.width) * mc.t; height: a.height + (bh - a.height) * mc.t
            opacity: out ? 0 : 1; Behavior on opacity { enabled: wd.out; NumberAnimation { duration: Theme.tBase } }
            // Soltada donde no toca: vuelve a su hueco
            function bind() { wd.x = Qt.binding(() => wd.tx); wd.y = Qt.binding(() => wd.ty) }
            function home() { if (out) return; if (Theme.reduced) bind(); else backAnim.restart() }
            ParallelAnimation {
                id: backAnim
                Move { target: wd; property: "x"; to: wd.tx }
                Move { target: wd; property: "y"; to: wd.ty }
                onFinished: wd.bind()
            }
            Connections { target: mc; function onOpenChanged() { if (backAnim.running) { backAnim.stop(); wd.bind() } } }
            Drag.active: dma.drag.active; Drag.keys: ["bc-window"]; Drag.source: wd; Drag.hotSpot: Qt.point(dma.gx, dma.gy)
            // Al llevarla hacia los escritorios encoge alrededor del puntero (se ve dónde cae), como en macOS
            property real k2: dma.drag.active ? 0.3 + 0.7 * Math.max(0, Math.min(1, (y + dma.gy - px(110)) / px(150))) : out ? 0.15 : 1
            Behavior on k2 { enabled: !dma.held; Move { } }
            transform: Scale { origin.x: dma.gx; origin.y: dma.gy; xScale: wd.k2; yScale: wd.k2 }
            Rectangle { anchors.fill: parent; anchors.margins: -px(4); radius: px(12); color: "transparent"; border.width: px(3)
                        border.color: Theme.selection; opacity: dma.containsMouse && mc.t > 0.95 ? 1 : 0; visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } } }
            // Sin captura (aún no lista o sin grim): tarjeta con el nombre de la ventana en vez de un rectángulo vacío
            Rectangle {
                anchors.fill: parent; radius: px(10); color: Theme.windowBg; visible: foto.opacity < 1
                border.width: 1; border.color: Theme.hairline
                Text { anchors.centerIn: parent; width: parent.width - px(24); horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                       text: modelData.title || AppMenus.nameFor(modelData.appId); color: Theme.labelSecondary
                       font.family: Theme.font; font.pixelSize: px(13); opacity: mc.t }
            }
            // La captura de una ventana sola no trae la barra de título que dibuja sway
            Rectangle {
                readonly property real k: wd.width / Math.max(1, wd.a.width)
                visible: !!foto.alone && modelData.decoH > 0 && foto.status === Image.Ready; opacity: foto.opacity
                width: parent.width; height: (modelData.decoH + Theme.windowRadius) * k; radius: Theme.windowRadius * k; color: Theme.windowBg
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: (modelData.decoH * parent.k - height) / 2; width: parent.width * 0.7; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                       text: modelData.title; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: Math.max(1, 13 * parent.k); font.weight: Font.Bold }
            }
            Image {
                id: foto
                readonly property var alone: mc.own[modelData.id]
                onStatusChanged: if (status === Image.Ready) mc.ready++
                opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { enabled: mc.t > 0; NumberAnimation { duration: Theme.tFast } }
                anchors.fill: parent; smooth: true; cache: false; asynchronous: true   // leer la captura no frena el gesto
                source: mc.photo(modelData)
            }
            // Icono de la app bajo cada ventana, como Mission Control de macOS
            Image {
                readonly property var info: { Apps.count; return Apps.infoFor(modelData.appId) }
                readonly property string fallback: ":/BCShell/apps/application-default.svg"
                anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.bottom
                width: px(44); height: width; opacity: mc.t; visible: wd.front && mc.t > 0.05 && status === Image.Ready
                sourceSize: Qt.size(px(44), px(44))
                smooth: true; mipmap: true; asynchronous: true
                source: info.iconPath ? Theme.app(info.iconPath) : (fallback !== "" ? Quick.mini(fallback) : "")
                LiveIcon { anchors.fill: parent; appId: modelData.appId }
            }
            Rectangle {
                opacity: dma.containsMouse && !dma.drag.active && mc.t > 0.95 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } }
                anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.bottom; anchors.topMargin: px(10)
                width: Math.ceil(lbl.implicitWidth) + px(20); height: px(24); radius: height / 2; color: Qt.rgba(0, 0, 0, 0.55)
                Text { id: lbl; anchors.centerIn: parent; text: modelData.title || AppMenus.nameFor(modelData.appId); color: "white"
                       font.family: Theme.font; font.pixelSize: px(12); elide: Text.ElideRight; width: Math.min(implicitWidth, px(300)) }
            }
            MouseArea {
                id: dma; anchors.fill: parent; hoverEnabled: true
                drag.target: mc.t >= 1 ? wd : null
                property real gx: 0; property real gy: 0       // por dónde está cogida
                property bool held: false
                onCanceled: held = false
                onPressed: (m) => { backAnim.stop(); held = true; gx = m.x; gy = m.y }
                onReleased: { held = false; if (drag.active) { wd.Drag.drop(); wd.home() } else if (wd.x !== wd.tx || wd.y !== wd.ty) wd.home() }
                onClicked: mc.close(modelData.id)
            }
        }
    }
    Text {
        opacity: mc.wins.length === 0 ? Math.max(0, 2 * mc.t - 1) : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } visible: opacity > 0
        anchors.centerIn: parent; text: qsTr("No hay ventanas en este escritorio"); color: "white"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.35)
        font.family: Theme.font; font.pixelSize: px(16); font.weight: Font.Medium
    }
}
