import QtQuick
import QtQuick.Window
import BCShell

// Widgets de escritorio Golden Gate (captura): columna pegada a la izquierda bajo la barra, mismo ancho,
// vidrio oscuro tintado por el fondo. Baterías y Recordatorios con datos reales; el del medio aloja widgets
// de otras apps (WidgetHost: ~/.local/share/bc/widgets/*.json) o, si no hay, «Uso del equipo» de BC OS.
// Se pueden arrastrar a cualquier sitio (posición guardada) y volver a su columna desde el menú contextual.
Item {
    id: root
    anchors.fill: parent
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }

    // Tapados del todo por una ventana: nadie los ve, así que no se leen datos ni se redibujan
    function tapado(id) {
        const p = posOf(id), w = px(wide(id)), h = px(tall(id))
        const ox = Screen.virtualX, oy = Screen.virtualY      // las ventanas vienen en coordenadas de todas las pantallas
        for (const v of Sway.windows) {
            if (v.minimized || (v.workspace !== undefined && ocultos[v.workspace])) continue
            if (v.fullscreen || (v.rectW > 0 && v.decoX - ox <= p.x && v.decoY - oy <= p.y && v.decoX - ox + v.rectW >= p.x + w && v.decoY - oy + v.rectH >= p.y + h)) return true
        }
        return false
    }
    readonly property var ocultos: { const o = {}; for (const e of Sway.workspaces) if (!e.visible) o[e.name] = true; return o }
    function vivo(id) { return root.visible && isOn(id) && !tapado(id) }
    Binding { target: Batteries; property: "active"; value: root.visible || UiState.notifCenterOpen }
    readonly property bool musicaVisible: vivo("musica")
    onMusicaVisibleChanged: UiState.mediaWidget = musicaVisible
    Component.onCompleted: UiState.mediaWidget = musicaVisible
    Binding { target: Quick; property: "active"; value: root.musicaVisible || UiState.centerOpen }
    Binding { target: Weather; property: "active"; value: root.vivo("tiempo") || UiState.notifCenterOpen }
    // Solo si el widget «Uso del equipo» está puesto: antes leía todos los procesos cada 2 s aunque no se viera (tirones)
    Binding { target: Monitor; property: "active"; value: root.vivo("app") && WidgetHost.widgets.length === 0 }

    // Posiciones guardadas { id: [x, y] } relativas a 1080p
    property var layout: { try { return JSON.parse(Settings.widgetLayout || "{}") } catch (e) { return {} } }
    function savePos(id, x, y) {
        const l = Object.assign({}, layout); l[id] = [Math.round(x / s), Math.round(y / s)]
        Settings.widgetLayout = JSON.stringify(l)
    }
    // Solo los widgets: los iconos del escritorio guardan ahí también sus sitios y no se tocan
    function resetLayout() { const l = Object.assign({}, layout); for (const k in sizes) delete l[k]; Settings.widgetLayout = JSON.stringify(l) }
    // Tamaños como en macOS: pequeño (164×164), mediano (344×164) y grande (344×344); el primero es el de fábrica
    readonly property var sizes: ({ baterias: ["m", "p"], app: ["m"], recordatorios: ["m", "g"], tiempo: ["m"], calendario: ["p", "m"], reloj: ["p"], musica: ["p", "m"], fotos: ["p", "m", "g"] })
    function sizeOf(id) { const l = sizes[id] || ["m"], t = (layout._tam || {})[id]; return l.indexOf(t) >= 0 ? t : l[0] }
    function setSize(id, t) { const l = Object.assign({}, layout), m = Object.assign({}, l._tam || {}); m[id] = t; l._tam = m; Settings.widgetLayout = JSON.stringify(l) }
    function wide(id) { return sizeOf(id) === "p" ? Theme.widgetSmall : Theme.widgetW }
    function tall(id) { return sizeOf(id) === "g" ? 2 * Theme.widgetMediumH + Theme.widgetGap : sizeOf(id) === "p" ? Theme.widgetSmall : heights[id] || Theme.widgetMediumH }
    function posOf(id) { return layout[id] ? Qt.point(layout[id][0] * s, layout[id][1] * s) : defPos(id) }
    function setOn(id, on) {
        const l = Object.assign({}, layout); let a = active.slice()
        if (on && a.indexOf(id) < 0) a.push(id)
        if (!on) { a = a.filter(x => x !== id); delete l[id] }
        l._activos = a; Settings.widgetLayout = JSON.stringify(l)
    }
    // Widgets activos (Editar widgets…): orden de la columna. Por defecto, los de la captura de referencia.
    readonly property var heights: ({ baterias: Math.max(Theme.widgetMediumH, Math.min(6, Batteries.devices.length) * Theme.batteryRowH) })
    // Sin baterías (máquina virtual, sobremesa) el widget de baterías no aparece: en su lugar, calendario y reloj
    readonly property bool hayBaterias: Batteries.devices.length > 0
    readonly property var active: (layout._activos || (hayBaterias ? ["baterias", "app", "recordatorios"] : ["calendario", "reloj", "recordatorios"]))
                                  .filter(k => k !== "baterias" || hayBaterias)
    function isOn(id) { return active.indexOf(id) >= 0 }
    // Colocación por defecto: de arriba abajo; si no cabe, columna siguiente (como el escritorio de macOS)
    function defPos(id) {
        // Como macOS: los pequeños (164×164) van de dos en dos en una fila; medianos y grandes ocupan el ancho
        let x = Theme.widgetX, y = Theme.widgetY, rowY = y, half = false
        const maxY = UiState.sh / s - Theme.dockIcon - 40
        for (const k of active) {
            const h = tall(k), small = sizeOf(k) === "p"
            if (small && half) {
                if (k === id) return Qt.point(px(x + Theme.widgetSmall + Theme.widgetGap) + UiState.dockLeftInset, px(rowY))
                half = false; y = rowY + h + Theme.widgetGap; continue
            }
            if (half) { half = false; y = rowY + Theme.widgetSmall + Theme.widgetGap }
            if (y + h > maxY && y > Theme.widgetY) { x += Theme.widgetW + Theme.widgetGap; y = Theme.widgetY }
            if (k === id) return Qt.point(px(x) + UiState.dockLeftInset, px(y))
            if (small) { half = true; rowY = y } else y += h + Theme.widgetGap
        }
        return Qt.point(px(Theme.widgetX), px(Theme.widgetY))
    }
    function defY(i) { return defPos(active[i] || "").y }

    // ---- Contenedor arrastrable --------------------------------------------------------------
    component Widget: Item {
        id: w
        property string wid
        property int order: 0
        readonly property real baseH: root.tall(wid)
        readonly property real baseW: root.wide(wid)
        // Al cambiar de tamaño, lo de dentro se funde mientras el cristal crece o encoge
        property string tam: "m"
        readonly property string size: root.sizeOf(wid)
        onSizeChanged: if (live && opacity > 0) tamSw.run(0); else tam = size
        Swap { id: tamSw; target: inner; onSwap: w.tam = w.size }
        // Al ponerlo o quitarlo aparece y se va en su sitio (sin él, posOf ya no sabe dónde estaba)
        readonly property bool on: root.isOn(wid)
        readonly property point goal: root.posOf(wid)
        property point at: Qt.point(0, 0)
        property bool live: false
        function place() { if (on) at = goal }
        onGoalChanged: place()
        onOnChanged: place()
        Component.onCompleted: { place(); tam = size; Qt.callLater(() => w.live = true) }
        opacity: on ? 1 : 0
        Behavior on opacity { enabled: w.live; NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutQuad } }
        signal tapped()                 // clic sin arrastrar
        default property alias content: inner.data
        width: root.px(baseW); height: root.px(baseH)
        visible: opacity > 0; enabled: on
        x: at.x
        y: at.y
        z: grab.drag.active ? 5 : 0
        function dragged() { if (grab.drag.active || grab.pressed && grab.moved) { grab.moved = true; root.guiding = root.snap(wid, x, y) } }
        onXChanged: dragged()
        onYChanged: dragged()
        Behavior on width { enabled: w.live && w.opacity > 0; NumberAnimation { duration: Theme.d(Theme.durPopover); easing: Theme.springSmooth } }
        Behavior on height { enabled: w.live && w.opacity > 0; NumberAnimation { duration: Theme.d(Theme.durPopover); easing: Theme.springSmooth } }
        Glass { anchors.fill: parent; radius: root.px(Theme.widgetRadius); tintBoost: Theme.dark ? 0.42 : 0.18; soft: false }   // oscuro: tinte firme, el mismo tono en todos caiga lo que caiga detrás
        Item { id: inner; anchors.fill: parent }
        // Arrastrar desde cualquier zona sin controles (como en macOS: se coge el widget entero)
        MouseArea {
            id: grab
            anchors.fill: parent; z: -1
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property bool moved: false
            onCanceled: root.guiding = null
            drag.target: w; drag.threshold: 6
            drag.minimumX: 0; drag.maximumX: UiState.sw - w.width
            drag.minimumY: UiState.topInset; drag.maximumY: UiState.sh - w.height
            onReleased: {
                const g = moved ? root.snap(w.wid, w.x, w.y) : null; root.guiding = null
                if (g) root.savePos(w.wid, g.x, g.y)
                else if (moved) root.savePos(w.wid, w.x, w.y)
                // Si vuelve al mismo sitio el valor no cambia: hay que pedirle que vaya
                if (moved) { w.x = Qt.binding(() => w.at.x); w.y = Qt.binding(() => w.at.y) }
            }
            onPressed: moved = false
            onClicked: (m) => { if (m.button === Qt.LeftButton && !moved) w.tapped(); if (m.button === Qt.RightButton) UiState.openContextMenu([
                { label: qsTr("Editar widgets…"), cmd: "bc:widgetGallery" }]
                .concat(root.sizes[w.wid].length > 1 ? [{ sep: true }].concat(["p", "m", "g"].filter(t => root.sizes[w.wid].indexOf(t) >= 0).map(t => (
                    { label: ({ p: qsTr("Pequeño"), m: qsTr("Mediano"), g: qsTr("Grande") })[t], checked: w.size === t, cmd: "bc:widgetSize:" + w.wid + ":" + t }))) : [])
                .concat([{ sep: true }, { label: qsTr("Eliminar widget"), cmd: "bc:widgetOff:" + w.wid }, { sep: true },
                { label: qsTr("Volver a colocar los widgets"), cmd: "bc:widgetsReset" },
                { label: qsTr("Ocultar widgets"), cmd: "bc:toggleWidgets" } ]), w.mapToItem(null, m.x, m.y)) }
        }
        Behavior on x { enabled: w.live && w.opacity > 0; NumberAnimation { duration: Theme.d(Theme.durPopover); easing: Theme.springSmooth } }
        Behavior on y { enabled: w.live && w.opacity > 0; NumberAnimation { duration: Theme.d(Theme.durPopover); easing: Theme.springSmooth } }
    }
    Connections { target: UiState; function onCommand(kind, arg) {
        if (kind !== "bc") return
        if (arg === "widgetsReset") root.resetLayout()
        else if (arg.indexOf("widgetSize:") === 0) root.setSize(arg.split(":")[1], arg.split(":")[2])
        else if (arg.indexOf("widgetOff:") === 0) root.setOn(arg.substring(10), false)
        else if (arg.indexOf("widgetOn:") === 0) root.setOn(arg.substring(9), true) } }

    // Guías al colocar: el hueco donde va a caer el widget, alineado con los demás, y las líneas con las que casa
    property var guiding: null
    function snap(id, x, y) {
        const w = px(wide(id)), h = px(tall(id)), gap = px(Theme.widgetGap), near = px(14)
        const xs = [[px(Theme.widgetX) + UiState.dockLeftInset, 0], [UiState.sw - px(Theme.widgetX) - w, w]], ys = [[px(Theme.widgetY), 0]]
        for (const k of active) {
            if (k === id) continue
            const p = posOf(k), W = px(wide(k)), H = px(tall(k))
            xs.push([p.x, 0], [p.x + W - w, w], [p.x + W + gap, 0], [p.x - gap - w, w])
            ys.push([p.y, 0], [p.y + H - h, h], [p.y + H + gap, 0], [p.y - gap - h, h])
        }
        const free = (X, Y) => X >= 0 && Y >= UiState.topInset && X + w <= UiState.sw && Y + h <= UiState.sh
                               && !active.some(k => { if (k === id) return false; const p = posOf(k); return X < p.x + px(wide(k)) - 1 && X + w > p.x + 1 && Y < p.y + px(tall(k)) - 1 && Y + h > p.y + 1 })
        const best = (l, v) => l.reduce((a, c) => Math.abs(c[0] - v) <= near && (!a || Math.abs(c[0] - v) < Math.abs(a[0] - v)) ? c : a, null)
        const at = (bx, by) => ({ x: bx ? bx[0] : x, y: by ? by[0] : y, w: w, h: h, lx: bx ? bx[0] + bx[1] : -1, ly: by ? by[0] + by[1] : -1 })
        const bx = best(xs, x), by = best(ys, y), r = at(bx, by)
        if ((bx || by) && free(r.x, r.y)) return r
        if (free(x, y)) return null
        // Encima de otro: al hueco libre alineado más cercano, como macOS
        let win = null, far = 1e9
        for (const a of xs) for (const b of ys) { const d = Math.hypot(a[0] - x, b[0] - y); if (d < far && free(a[0], b[0])) { far = d; win = at(a, b) } }
        return win
    }
    // Aparecen y se van con un fundido, y el hueco se desliza de un sitio a otro (se guarda el último para apagarse con él)
    property var hint: null
    onGuidingChanged: if (guiding) hint = guiding
    property real hintT: guiding ? 1 : 0
    Behavior on hintT { NumberAnimation { duration: Theme.tFast } }
    Rectangle { opacity: root.hintT; visible: opacity > 0; x: root.hint ? root.hint.x : 0; y: root.hint ? root.hint.y : 0; width: root.hint ? root.hint.w : 0; height: root.hint ? root.hint.h : 0
                Behavior on x { enabled: root.hintT > 0; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                Behavior on y { enabled: root.hintT > 0; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                radius: root.px(Theme.widgetRadius); color: Qt.rgba(1, 1, 1, 0.14); border.width: 2; border.color: Qt.rgba(1, 1, 1, 0.7) }
    Rectangle { visible: opacity > 0; x: root.hint ? root.hint.lx : 0; y: UiState.topInset; width: 1; height: UiState.sh - y; color: Theme.accent; opacity: root.hint && root.hint.lx >= 0 ? 0.8 * root.hintT : 0 }
    Rectangle { visible: opacity > 0; y: root.hint ? root.hint.ly : 0; width: UiState.sw; height: 1; color: Theme.accent; opacity: root.hint && root.hint.ly >= 0 ? 0.8 * root.hintT : 0 }

    component Label: Text {
        color: Theme.label; font.family: Theme.font; font.pixelSize: root.px(Theme.widgetBodyPx)
        font.letterSpacing: Theme.letterSpacing; elide: Text.ElideRight
    }
    // Mini batería a la derecha de cada fila
    component MiniBattery: Item {
        property int percent: 0
        width: root.px(27); height: root.px(13)
        Rectangle { id: b; width: parent.width - root.px(2); height: parent.height; radius: root.px(3.5); color: "transparent"
                    border.width: 1; border.color: Qt.rgba(Theme.label.r, Theme.label.g, Theme.label.b, 0.5)
                    Rectangle { x: root.px(2); y: root.px(2); height: parent.height - root.px(4); radius: root.px(2)
                                width: Math.max(1, (parent.width - root.px(4)) * percent / 100); Behavior on width { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                                color: percent <= 15 ? Theme.red : Theme.label } }
        Rectangle { anchors.left: b.right; anchors.verticalCenter: parent.verticalCenter; width: root.px(1.5); height: root.px(5); radius: width / 2; color: Qt.rgba(Theme.label.r, Theme.label.g, Theme.label.b, 0.5) }
    }

    // ---- 1. Baterías ------------------------------------------------------------------------
    Widget {
        id: batW
        wid: "baterias"; order: 0
        readonly property var devs: Batteries.devices.length > 0 ? Batteries.devices
                                   : [{ name: qsTr("Este equipo"), percent: -1, kind: "laptop", charging: false }]
        Repeater {
            model: batW.tam === "p" ? 0 : Math.min(6, batW.devs.length)      // tantas filas como aparatos: el widget mide lo que ocupan
            delegate: Item {
                required property int index
                readonly property var dev: batW.devs[index] || null
                y: height * index; width: parent.width; height: batW.height / Math.min(6, batW.devs.length)
                Icon {
                    visible: dev !== null
                    x: root.px(Theme.batteryIconX) - width / 2; anchors.verticalCenter: parent.verticalCenter; size: root.px(17); color: Theme.label
                    name: !dev ? "" : ({ laptop: "computer-symbolic", mouse: "input-mouse-symbolic", keyboard: "input-keyboard-symbolic",
                                        headphones: "audio-headphones-symbolic", phone: "phone-symbolic" })[dev.kind] || "battery-level-80-symbolic"
                }
                Label { visible: dev !== null; x: root.px(Theme.batteryTextX); anchors.verticalCenter: parent.verticalCenter
                        width: root.px(200); text: dev ? dev.name : ""; font.weight: Font.Medium; font.pixelSize: root.px(Theme.widgetSmallPx) }
                Label { visible: dev !== null; anchors.right: mini.left; anchors.rightMargin: root.px(13); anchors.verticalCenter: parent.verticalCenter
                        text: !dev ? "" : (dev.percent < 0 ? qsTr("Corriente") : dev.percent + " %"); font.weight: Font.Medium; font.pixelSize: root.px(Theme.widgetSmallPx) }
                MiniBattery { id: mini; visible: dev !== null && dev.percent >= 0; percent: dev ? dev.percent : 0
                              anchors.right: parent.right; anchors.rightMargin: root.px(20); anchors.verticalCenter: parent.verticalCenter }
                Rectangle { visible: index < Math.min(6, batW.devs.length) - 1; x: root.px(Theme.batteryTextX); anchors.bottom: parent.bottom; width: parent.width - x; height: 1; color: Theme.separator }
            }
        }
    }

    BatteryRings { parent: batW; visible: batW.tam === "p"; anchors.fill: parent; u: root.s }

    // ---- 2. Widget de app (o «Uso del equipo») --------------------------------------------------
    Widget {
        id: appW
        wid: "app"; order: 1
        readonly property var info: WidgetHost.widgets.length > 0 ? WidgetHost.widgets[0] : {
            title: qsTr("Uso del equipo"), icon: "power-profile-performance-symbolic",
            rows: [ { label: qsTr("CPU"), detail: Monitor.cpu.toFixed(0) + " %", value: Monitor.cpu / 100, hasValue: true, right: (100 - Monitor.cpu).toFixed(0) + qsTr("% libre") },
                    { label: qsTr("Memoria"), detail: (Monitor.memUsed / 1073741824).toFixed(1) + " GB", value: Monitor.memTotal > 0 ? Monitor.memUsed / Monitor.memTotal : 0, hasValue: true,
                      right: Monitor.memTotal > 0 ? (100 - 100 * Monitor.memUsed / Monitor.memTotal).toFixed(0) + qsTr("% libre") : "" },
                    { label: qsTr("Disco"), detail: (Monitor.diskUsed / 1073741824).toFixed(0) + " GB", value: Monitor.diskTotal > 0 ? Monitor.diskUsed / Monitor.diskTotal : 0, hasValue: true,
                      right: Monitor.diskTotal > 0 ? (100 - 100 * Monitor.diskUsed / Monitor.diskTotal).toFixed(0) + qsTr("% libre") : "" } ] }
        Row {
            x: root.px(Theme.widgetPad); y: root.px(20); spacing: root.px(8)
            Icon { name: "power-profile-performance-symbolic"; size: root.px(18); color: Theme.label; anchors.verticalCenter: parent.verticalCenter }
            Label { text: appW.info.title; font.pixelSize: root.px(Theme.widgetTitlePx); font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
        }
        Repeater {
            model: appW.info.rows.length          // número, no lista: con cada lectura se rehacían las filas y las barras saltaban
            delegate: Item {
                required property int index
                readonly property var modelData: appW.info.rows[index] || ({ label: "", detail: "", right: "", value: 0, hasValue: false })
                x: root.px(Theme.widgetPad); y: root.px(50 + index * 34); width: parent.width - 2 * root.px(Theme.widgetPad); height: root.px(30)
                Row {
                    spacing: root.px(4)
                    Label { text: modelData.label; font.weight: Font.DemiBold; font.pixelSize: root.px(Theme.widgetSmallPx) }
                    Label { visible: modelData.detail !== ""; text: "·  " + modelData.detail; color: Theme.labelSecondary; font.pixelSize: root.px(Theme.widgetSmallPx) }
                }
                Label { anchors.right: parent.right; text: modelData.right; font.weight: Font.DemiBold; font.pixelSize: root.px(Theme.widgetSmallPx) }
                Rectangle {
                    visible: modelData.hasValue; y: root.px(19); width: parent.width; height: root.px(4); radius: height / 2; color: Qt.rgba(Theme.label.r, Theme.label.g, Theme.label.b, 0.14)
                    Rectangle { width: parent.width * Math.max(0, Math.min(1, modelData.value)); height: parent.height; radius: parent.radius; color: Theme.label
                                Behavior on width { NumberAnimation { duration: Theme.tBase } } }
                }
            }
        }
    }

    // ---- 3. Recordatorios ---------------------------------------------------------------------
    Widget {
        id: remW
        wid: "recordatorios"; order: 2
        property bool adding: false
        // Solo los pendientes, como macOS; uno recién marcado sigue a la vista hasta que se recoge (purge)
        property var keep: ({})
        readonly property var list: Reminders.items.filter(r => !r.done || keep[r.id])
        // Filas que caben (si no caben todas, se deja sitio para «y N más»)
        readonly property real rowsSpace: height - root.px(remW.topY) - root.px(6) - (adding ? root.px(Theme.reminderRowH) : 0)
        readonly property int topY: 54           // cabecera en una línea: caben tres filas en el widget mediano
        readonly property int fitAll: Math.max(0, Math.floor(rowsSpace / root.px(Theme.reminderRowH)))
        readonly property int shown: list.length <= fitAll ? list.length
                                     : Math.max(0, Math.floor((rowsSpace - root.px(16)) / root.px(Theme.reminderRowH)))
        Label { id: remN; x: root.px(Theme.widgetPad); anchors.verticalCenter: listBtn.verticalCenter; text: Reminders.pending; font.pixelSize: root.px(Theme.reminderCountPx - 3); font.weight: Font.Bold }
        Label { x: remN.x + remN.implicitWidth + root.px(9); Behavior on x { enabled: remW.live; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                anchors.verticalCenter: listBtn.verticalCenter; text: qsTr("Recordatorios"); font.pixelSize: root.px(Theme.widgetTitlePx); font.weight: Font.Bold }
        // Botón circular de lista: añadir un recordatorio
        Rectangle {
            id: listBtn
            x: parent.width - root.px(Theme.widgetPad - 4) - width; y: root.px(11)
            width: root.px(30); height: width; radius: width / 2; color: lbMa.pressed ? Theme.fillPressed : lbMa.containsMouse ? Theme.fillHover : Theme.fill
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
            IconFade { anchors.centerIn: parent; name: remW.adding ? "window-close-symbolic" : "view-list-symbolic"; size: root.px(16); color: Theme.label }
            MouseArea { id: lbMa; anchors.fill: parent; hoverEnabled: true; onClicked: { remW.adding = !remW.adding; if (remW.adding) input.forceActiveFocus() } }
        }
        Rectangle { x: root.px(Theme.widgetPad); y: root.px(50); width: parent.width - 2 * root.px(Theme.widgetPad); height: 1; color: Theme.separator }
        Text {
            readonly property int more: remW.list.length - remW.shown
            property int last: 1
            onMoreChanged: if (more > 0) last = more
            opacity: more > 0 ? 1 : 0; visible: opacity > 0; Behavior on opacity { enabled: remW.live; NumberAnimation { duration: Theme.tBase } }
            x: root.px(Theme.widgetPad) + root.px(32); y: remW.height - root.px(8) - height
            text: qsTr("y %1 más").arg(last); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: root.px(12)
        }
        Column {
            x: root.px(Theme.widgetPad); y: root.px(remW.topY); width: parent.width - 2 * root.px(Theme.widgetPad)
            Desplegable { open: remW.adding; Item {
                width: parent.width; height: root.px(Theme.reminderRowH)
                Rectangle { x: root.px(10) - width / 2 + root.px(0); anchors.verticalCenter: parent.verticalCenter; width: root.px(Theme.reminderCircle); height: width; radius: width / 2
                            color: "transparent"; border.width: 1.5; border.color: Theme.labelTertiary }
                TextInput {
                    cursorDelegate: TextCursor {}
                    id: input; x: root.px(32); anchors.verticalCenter: parent.verticalCenter; width: parent.width - x
                    color: Theme.label; font.family: Theme.font; font.pixelSize: root.px(13); clip: true
                    Text { x: 2; visible: !parent.text; text: qsTr("Nuevo recordatorio"); color: Theme.labelTertiary; font: parent.font }
                    onAccepted: { Reminders.add(text); text = ""; remW.adding = false }
                    Keys.onEscapePressed: { text = ""; remW.adding = false }
                }
            } }
            // Solo los que caben en el alto del widget (el resto: «y N más»), nunca se salen
            Keyed { id: kRem; list: remW.list.slice(0, remW.shown); linger: Theme.tSlow }
            Repeater {
                model: kRem.model
                delegate: Desplegable { id: rr; required property string k; required property bool out; open: !out; arrive: !kRem.quiet; readonly property var modelData: kRem.map[k]
                  Item {
                    width: rr.width; height: root.px(Theme.reminderRowH)
                    Rectangle {
                        x: root.px(10) - width / 2; anchors.verticalCenter: parent.verticalCenter
                        width: root.px(Theme.reminderCircle); height: width; radius: width / 2
                        color: modelData.done ? Theme.selection : "transparent"; border.width: 1.5
                        border.color: modelData.done ? Theme.selection : Theme.labelTertiary
                        Behavior on color { ColorAnimation { duration: Theme.tFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.tFast } }
                        Icon { anchors.centerIn: parent; name: "object-select-symbolic"; size: root.px(12); color: "white"; opacity: modelData.done ? 1 : 0; scale: 0.5 + 0.5 * opacity; visible: opacity > 0
                               Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } } }
                        MouseArea { anchors.fill: parent; anchors.margins: -root.px(6); onClicked: { const k = Object.assign({}, remW.keep); k[modelData.id] = true; remW.keep = k; Reminders.toggle(modelData.id); purge.restart() } }
                    }
                    Label { x: root.px(32); anchors.verticalCenter: parent.verticalCenter; width: parent.width - x
                            text: modelData.title; font.pixelSize: root.px(13); color: modelData.done ? Theme.labelSecondary : Theme.label; Behavior on color { ColorAnimation { duration: Theme.tFast } } }
                  }
                }
            }
            Desplegable { open: remW.list.length === 0 && !remW.adding; Label { topPadding: root.px(8); text: qsTr("Sin recordatorios"); color: Theme.labelSecondary; font.pixelSize: root.px(13) } }
        }
        // Como en macOS, los completados desaparecen al poco
        Timer { id: purge; interval: 2500; onTriggered: { Reminders.clearDone(); remW.keep = ({}) } }
    }

    // ---- Tiempo (mediano, el mismo que en el Centro de notificaciones) --------------------------
    Widget {
        wid: "tiempo"
        WeatherCard { anchors.fill: parent; u: root.s; radius: root.px(Theme.widgetRadius); onCityClicked: { UiState.notifCenterOpen = true; UiState.cityEdit = true } }
    }

    // ---- 4. Calendario (pequeño, 164×164, calcado del de macOS 27) ------------------------------
    Widget {
        id: calW
        onTapped: Launcher.run("bc-shell", ["--app", "calendar"])
        wid: "calendario"
        property date now: new Date()
        Timer { interval: 60000; running: calW.visible; repeat: true; triggeredOnStart: true; onTriggered: calW.now = (AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date()) }
        readonly property int first: (new Date(now.getFullYear(), now.getMonth(), 1).getDay() + 6) % 7
        readonly property int days: new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate()
        readonly property real colW: root.px(19.4)
        CalendarCard { visible: calW.tam === "m"; anchors.fill: parent; u: root.s; now: calW.now; clickable: false }
        Label { visible: calW.tam === "p"; x: root.px(17); y: root.px(12); text: calW.now.toLocaleDateString(Qt.locale(AppConfig.language), "MMMM").toUpperCase()
                color: Theme.systemRed; font.pixelSize: root.px(11); font.weight: Font.Bold; font.letterSpacing: 0.2 }
        Grid {
            visible: calW.tam === "p"
            x: root.px(14); y: root.px(28); columns: 7; rowSpacing: root.px(0)
            Repeater { model: Theme.weekInitials
                Label { required property string modelData; required property int index; width: calW.colW; height: root.px(17.5); horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter; text: modelData; font.pixelSize: root.px(10.5); font.weight: Font.DemiBold
                        color: index >= 5 ? Theme.labelSecondary : Theme.label } }
            Repeater { model: 7 * 6
                Item { required property int index; readonly property int d: index - calW.first + 1
                       readonly property bool hoy: d === calW.now.getDate()
                       width: calW.colW; height: root.px(17.5)
                       Rectangle { visible: parent.hoy; anchors.centerIn: parent; width: root.px(17); height: width; radius: width / 2; color: Theme.systemRed }
                       Label { anchors.centerIn: parent; text: parent.d >= 1 && parent.d <= calW.days ? parent.d : ""
                               font.pixelSize: root.px(11.5); font.weight: Font.DemiBold
                               color: parent.hoy ? "white" : (index % 7 >= 5 ? Theme.labelSecondary : Theme.label) } } }
        }
    }
    // ---- 5. Reloj (pequeño) -------------------------------------------------------------------
    Widget {
        id: clockW
        wid: "reloj"
        property date now: new Date()
        Timer { interval: 60050 - (Date.now() % 60000); running: clockW.visible; repeat: true; triggeredOnStart: true; onTriggered: { clockW.now = (AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date()); interval = 60050 - (Date.now() % 60000) } }   // al minuto (antes cada segundo)
        Label { x: root.px(17); y: root.px(14)
                text: { const s = clockW.now.toLocaleDateString(Qt.locale(AppConfig.language), "dddd"); return s.charAt(0).toUpperCase() + s.slice(1) }
                color: Theme.systemRed; font.pixelSize: root.px(13); font.weight: Font.DemiBold }
        Label { x: root.px(16); y: root.px(30); text: clockW.now.getDate(); font.pixelSize: root.px(40); font.letterSpacing: Theme.track(root.px(40)); font.weight: Font.Normal }
        // Próximo evento de hoy (Calendario), como el widget «Siguiente» de macOS; se relee al minuto
        readonly property var next: {
            const d = clockW.now, day = Qt.formatDate(d, "yyyy-MM-dd"), hm = Qt.formatTime(d, "HH:mm")
            let ev = []
            try { ev = JSON.parse(Quick.readData("calendario") || "[]") } catch (e) {}
            return ev.filter(e => e.date === day && (e.time || "") >= hm).sort((a, b) => (a.time || "").localeCompare(b.time || ""))[0] || null
        }
        Item {
            visible: clockW.next !== null
            x: root.px(17); y: root.px(82); width: parent.width - root.px(34); height: root.px(30)
            Rectangle { width: root.px(3); height: parent.height; radius: width / 2; color: clockW.next ? clockW.next.color || Theme.accent : "transparent" }
            Label { x: root.px(8); width: parent.width - x; elide: Text.ElideRight; text: clockW.next ? clockW.next.title : ""
                    font.pixelSize: root.px(12); font.weight: Font.DemiBold }
            Label { x: root.px(8); y: root.px(16); text: clockW.next ? clockW.next.time : ""; font.pixelSize: root.px(11); color: Theme.labelSecondary }
        }
        Label { x: root.px(17); anchors.bottom: parent.bottom; anchors.bottomMargin: root.px(14)
                text: clockW.now.toLocaleTimeString(Qt.locale(AppConfig.language), "H:mm"); font.pixelSize: root.px(28); font.letterSpacing: Theme.track(root.px(28)); font.weight: Font.DemiBold }
    }
    // ---- 6. Música: lo que suena en cualquier app, con su carátula y los controles ----------------
    Widget {
        id: musW
        wid: "musica"
        readonly property var m: Quick.media
        readonly property bool on: !!m.available
        readonly property string art: on && m.art && m.art.indexOf("file://") === 0 ? decodeURIComponent(m.art.substring(7)) : ""
        readonly property bool wideOne: tam === "m"
        onTapped: Launcher.run("bc-shell", ["--app", "music"])
        CoverArt { id: musArt; turn: true; x: root.px(16); y: root.px(16); width: root.px(musW.wideOne ? 132 : 56); height: width; radius: root.px(musW.wideOne ? 14 : 10)
                   path: musW.art; name: musW.on ? musW.m.title : "Música" }
        // Otra canción: el título se apaga y entra el nuevo
        property string t1; property string t2
        readonly property string w1: on ? m.title : qsTr("Nada en reproducción")
        readonly property string w2: on ? m.artist : qsTr("Abre Música")
        Component.onCompleted: { t1 = w1; t2 = w2 }
        onW1Changed: musSw.run(0)
        onW2Changed: musSw.run(0)
        Swap { id: musSw; target: musBox; onSwap: { musW.t1 = musW.w1; musW.t2 = musW.w2 } }
        Item {
            id: musBox
            x: musW.wideOne ? musArt.x + musArt.width + root.px(16) : root.px(16); width: musW.width - x - root.px(16)
            y: root.px(musW.wideOne ? 26 : 80); height: root.px(40)
            Label { id: musT; width: parent.width; text: musW.t1; font.pixelSize: root.px(musW.wideOne ? 15 : 13); font.weight: Font.DemiBold
                    wrapMode: musW.wideOne ? Text.Wrap : Text.NoWrap; maximumLineCount: musW.wideOne ? 2 : 1; elide: Text.ElideRight }
            Label { anchors.top: musT.bottom; anchors.topMargin: root.px(1); width: parent.width; text: musW.t2; color: Theme.labelSecondary; font.pixelSize: root.px(12) }
        }
        Row {
            anchors.bottom: parent.bottom; anchors.bottomMargin: root.px(musW.wideOne ? 18 : 10); opacity: musW.on ? 1 : 0.4
            Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            x: musW.wideOne ? musArt.x + musArt.width + root.px(8) : (musW.width - width) / 2; spacing: root.px(4)
            Repeater {
                model: ["previous", "play-pause", "next"]
                Rectangle { required property string modelData; readonly property bool mid: modelData === "play-pause"
                            width: root.px(38); height: root.px(32); radius: height / 2; color: !musW.on ? Theme.off(Theme.fillHover) : musMa.pressed ? Theme.fillPressed : musMa.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                            IconFade { anchors.centerIn: parent; name: musW.on && musW.m.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"; size: root.px(24); color: Theme.label; visible: parent.mid }
                            SkipGlyph { anchors.centerIn: parent; u: root.s; visible: !parent.mid; back: modelData === "previous" }
                            MouseArea { id: musMa; anchors.fill: parent; hoverEnabled: true; onClicked: if (musW.on) Quick.mediaCommand(modelData) } }
            }
        }
    }
    // ---- 7. Fotos: una de tu carpeta Imágenes, que cambia cada media hora ---------------------------
    Widget {
        id: phoW
        wid: "fotos"
        property var list: []
        property int turn: 0
        readonly property string now: list.length ? list[turn % list.length] : ""
        function read() { list = Quick.recentPhotos(40) }
        onVisibleChanged: if (visible) read()
        Component.onCompleted: if (visible) read()
        Timer { interval: 1800000; running: root.vivo("fotos"); repeat: true; onTriggered: { phoW.read(); phoW.turn++ } }
        onTapped: if (phoW.now !== "") Launcher.run("bc-shell", ["--app", "preview", "--open", phoW.now])
        property string drawn: ""
        onNowChanged: phoSw.run(0)
        Swap { id: phoSw; target: phoBox; busy: phoI.status === Image.Loading; onSwap: phoW.drawn = phoW.now }
        Item { id: phoBox; anchors.fill: parent
        Image { id: phoI; anchors.fill: parent; asynchronous: true; smooth: true
                source: phoW.drawn === "" || width < 20 ? "" : "image://caratula/r" + root.px(Theme.widgetRadius) + "@" + root.px(phoW.baseW) + "x" + root.px(phoW.baseH) + "/" + encodeURIComponent(phoW.drawn)
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.tSlower } } }
        }
        Rectangle { anchors.fill: parent; radius: root.px(Theme.widgetRadius); color: "transparent"; border.width: 1; border.color: Theme.glassRim; visible: phoW.now !== "" }
        Column { visible: phoW.now === ""; anchors.centerIn: parent; spacing: root.px(6); width: parent.width - root.px(28)
                 Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "folder-pictures-symbolic"; size: root.px(34); color: Theme.labelSecondary }
                 Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: qsTr("Guarda fotos en Imágenes"); font.pixelSize: root.px(12); color: Theme.labelSecondary } }
    }
}
