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
        wins = Sway.windows.filter(w => !w.minimized && current && w.workspace === current.name && w.rectW > 0
                                        && (UiState.missionApp === "" || w.appId === UiState.missionApp)).map(framed)
        shot = ""
        const alone = {}
        wins.forEach((w, i) => { if (w.handle && hidden(i)) alone[w.id] = "" })
        own = alone
        for (const id in alone) Quick.captureWindow("mw-" + id, wins.find(w => String(w.id) === id).handle)
        Quick.capture(tag, outName === "" ? "" : origin.x + "," + origin.y + " " + Math.round(width) + "x" + Math.round(height))
        t = 0; ready = 0; begun = false
        if (wins.length) waiting.restart(); else begin()
    }
    // El gesto empieza cuando las miniaturas están listas (unas centésimas): antes salía al momento y las ventanas eran
    // tarjetas negras hasta que llegaba la captura. Si tarda demasiado, empieza igual y aparecen por el camino
    property int ready: 0
    property bool begun: false
    onReadyChanged: if (waiting.running && ready >= wins.length) begin()
    function begin() { waiting.stop(); begun = true; inAnim.restart() }
    Timer { id: waiting; interval: 400; onTriggered: mc.begin() }
    Connections {
        target: Quick
        function onCaptured(tag, path, ok) {
            if (tag === mc.tag && ok) { mc.shot = ""; mc.shot = "file://" + path }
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
    Glass { id: back; anchors.fill: parent; radius: 0; shadow: false; rim: false; tintBoost: 0.15 - Theme.glassAdapt; vignette: true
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
        spacing: px(18)
        Repeater {
            model: mc.spaces
            delegate: Column {
                required property var modelData
                spacing: px(6)
                Rectangle {
                    id: thumb
                    width: px(192); height: width * UiState.sh / UiState.sw; radius: px(8); clip: true
                    color: "transparent"
                    border.width: modelData.focused ? px(3) : 1
                    border.color: modelData.focused ? "white" : Qt.rgba(1, 1, 1, 0.3)
                    Image { anchors.fill: parent; anchors.margins: parent.border.width; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 480
                            source: Settings.wallpaper !== "" ? "file://" + Settings.wallpaper : "qrc:/BCShell/assets/wallpaper-default.png" }
                    // Ventanas del escritorio en miniatura, en su sitio (como macOS), con el icono de su app
                    Repeater {
                        model: Sway.windows.filter(w => w.workspace === modelData.name && !w.minimized && w.rectW > 0).map(mc.framed)
                        delegate: Rectangle {
                            required property var modelData
                            readonly property real k: thumb.width / Math.max(1, UiState.sw)
                            x: (modelData.decoX - mc.origin.x) * k; y: (modelData.decoY - mc.origin.y) * k
                            width: Math.max(px(6), modelData.rectW * k); height: Math.max(px(4), modelData.rectH * k)
                            radius: px(3); color: Theme.windowBg; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                            Image {
                                readonly property var info: Apps.infoFor(parent.modelData.appId)
                                anchors.centerIn: parent; width: Math.min(px(18), parent.height * 0.7); height: width
                                smooth: true; mipmap: true; sourceSize: Qt.size(64, 64); asynchronous: true
                                source: Theme.app(info.iconPath || ":/BCShell/apps/application-default.svg")
                                LiveIcon { anchors.fill: parent; appId: parent.parent.modelData.appId }      // día y hora de ahora
                            }
                        }
                    }
                    DropArea { anchors.fill: parent; keys: ["bc-window"]
                               onDropped: (d) => { Sway.moveToWorkspace(d.source.winId, modelData.name) } }
                    MouseArea { anchors.fill: parent; onClicked: { Sway.switchWorkspace(modelData.name); mc.close() } }
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Escritorio %1").arg(modelData.num >= 0 ? modelData.num : modelData.name)
                       color: "white"; font.family: Theme.font; font.pixelSize: px(12); font.weight: modelData.focused ? Font.DemiBold : Font.Normal }
            }
        }
        // Añadir escritorio
        Rectangle {
            width: px(56); height: px(108); radius: px(8); color: Qt.rgba(1, 1, 1, addMa.containsMouse || addDrop.containsDrag ? 0.22 : 0.12)
            Text { anchors.centerIn: parent; text: "+"; color: "white"; font.pixelSize: px(30); font.weight: Font.Light }
            // Soltar una ventana aquí crea un escritorio nuevo con ella (como arrastrarla arriba en macOS)
            DropArea { id: addDrop; anchors.fill: parent; keys: ["bc-window"]
                       onDropped: (d) => { let n = 1; for (const w of mc.spaces) n = Math.max(n, w.num + 1); Sway.moveToWorkspace(d.source.winId, String(n)) } }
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
        model: mc.wins
        delegate: Item {
            id: wd
            required property var modelData
            required property int index
            readonly property int winId: modelData.id
            readonly property rect a: Qt.rect(modelData.decoX - mc.origin.x, modelData.decoY - mc.origin.y, modelData.rectW, modelData.rectH)
            readonly property rect b: mc.slot(index, modelData)
            readonly property var pl: mc.place.list[index] || { j: 0, n: 1 }
            readonly property bool front: pl.j === pl.n - 1
            visible: mc.begun || mc.t > 0
            z: dma.containsMouse ? 100 : pl.j
            x: a.x + (b.x - a.x) * mc.t; y: a.y + (b.y - a.y) * mc.t
            width: a.width + (b.width - a.width) * mc.t; height: a.height + (b.height - a.height) * mc.t
            Drag.active: dma.drag.active; Drag.keys: ["bc-window"]; Drag.source: wd; Drag.hotSpot: Qt.point(width / 2, height / 2)
            Rectangle { anchors.fill: parent; anchors.margins: -px(4); radius: px(12); color: "transparent"; border.width: px(3)
                        border.color: Theme.selection; visible: dma.containsMouse && mc.t > 0.95 }
            // Sin captura (aún no lista o sin grim): tarjeta con el nombre de la ventana en vez de un rectángulo vacío
            Rectangle {
                anchors.fill: parent; radius: px(10); color: Theme.windowBg; visible: foto.status !== Image.Ready
                border.width: 1; border.color: Theme.hairline
                Text { anchors.centerIn: parent; width: parent.width - px(24); horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                       text: modelData.title || AppMenus.nameFor(modelData.appId); color: Theme.labelSecondary
                       font.family: Theme.font; font.pixelSize: px(13); opacity: mc.t }
            }
            // La captura de una ventana sola no trae la barra de título que dibuja sway
            Rectangle {
                readonly property real k: wd.width / Math.max(1, wd.a.width)
                visible: !!foto.alone && modelData.decoH > 0 && foto.status === Image.Ready
                width: parent.width; height: (modelData.decoH + Theme.windowRadius) * k; radius: Theme.windowRadius * k; color: Theme.windowBg
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: (modelData.decoH * parent.k - height) / 2; width: parent.width * 0.7; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                       text: modelData.title; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: Math.max(1, 13 * parent.k); font.weight: Font.Bold }
            }
            Image {
                id: foto
                readonly property var alone: mc.own[modelData.id]
                onStatusChanged: if (status === Image.Ready) mc.ready++
                anchors.fill: parent; smooth: true; cache: false; asynchronous: true   // leer la captura no frena el gesto
                // Solo la ventana, con sus esquinas redondas
                function part(x, y, path) { return "image://redonda/trozo/" + Theme.windowRadius + "/" + [x, y, wd.a.width, wd.a.height].map(Math.round).join("_") + "/" + path }
                source: alone !== undefined ? (alone === "" ? "" : part(modelData.inX, modelData.inY, alone)) : mc.shot === "" ? "" : part(wd.a.x, wd.a.y, mc.shot.substring(7))
            }
            // Icono de la app bajo cada ventana, como Mission Control de macOS
            Image {
                readonly property var info: Apps.infoFor(modelData.appId)
                readonly property string fallback: ":/BCShell/apps/application-default.svg"
                anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.bottom
                width: px(44); height: width; opacity: mc.t; visible: wd.front && mc.t > 0.05 && status === Image.Ready
                sourceSize: Qt.size(px(44), px(44))
                smooth: true; mipmap: true; asynchronous: true
                source: info.iconPath ? Theme.app(info.iconPath) : (fallback !== "" ? Quick.mini(fallback) : "")
                LiveIcon { anchors.fill: parent; appId: modelData.appId }
            }
            Rectangle {
                visible: dma.containsMouse && mc.t > 0.95; anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.bottom; anchors.topMargin: px(10)
                width: lbl.implicitWidth + px(20); height: px(24); radius: height / 2; color: Qt.rgba(0, 0, 0, 0.55)
                Text { id: lbl; anchors.centerIn: parent; text: modelData.title || AppMenus.nameFor(modelData.appId); color: "white"
                       font.family: Theme.font; font.pixelSize: px(12); elide: Text.ElideRight; width: Math.min(implicitWidth, px(300)) }
            }
            MouseArea {
                id: dma; anchors.fill: parent; hoverEnabled: true
                drag.target: mc.t >= 1 ? wd : null
                onReleased: { if (drag.active) { wd.Drag.drop(); x = Qt.binding(() => a.x + (b.x - a.x) * mc.t); y = Qt.binding(() => a.y + (b.y - a.y) * mc.t) } }
                onClicked: mc.close(modelData.id)
            }
        }
    }
    Text {
        visible: mc.wins.length === 0 && mc.t > 0.5
        anchors.centerIn: parent; text: qsTr("No hay ventanas en este escritorio"); color: Qt.rgba(1, 1, 1, 0.8)
        font.family: Theme.font; font.pixelSize: px(16)
    }
}
