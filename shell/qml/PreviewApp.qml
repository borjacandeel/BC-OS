import QtQuick
import QtQuick.Window
import BCShell

// Vista previa (como la de macOS): abre imágenes (y texto) de la carpeta, miniaturas en la barra lateral,
// zoom (ajustar / tamaño real / + / −), girar, flechas para pasar de imagen, información del archivo,
// Texto en vivo, Elevar al sujeto, Borrador (ImageTools) y Recuerdos (MemoriesView).
AppWindow {
    id: win
    sidebarWidth: Math.round(180 * sideT)
    property real sideT: showSidebar ? 1 : 0        // las miniaturas entran y salen por la izquierda
    Behavior on sideT { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    width: 980
    height: 680
    minimumWidth: 740 + 2 * sh; minimumHeight: 420 + 2 * sh      // el nombre del archivo y los botones, sin pisarse
    titlebarHeight: 52
    edgeFade: !memories.up
    edgeBlur: view.contentY > 1 || !img.visible ? 1 : 0; Behavior on edgeBlur { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
    title: info ? info.name : qsTr("Vista previa")
    property int index: -1
    property real zoom: 0            // 0 = ajustar a la ventana
    property int rot: 0
    property bool showSidebar: true
    property bool retouched: false   // ya hubo retoques: las versiones se cargan al momento, sin hueco
    property string editedPath: ""   // versión retocada con el Borrador (el original no se toca)
    // La que se ve: cambia cuando la anterior ya se ha apagado, y entra cuando está cargada
    property int shown: -1
    readonly property var info: shown >= 0 ? folder.infoAt(shown) : null
    onIndexChanged: if (shown < 0) pageSw.now(0); else pageSw.run(index > shown ? 1 : -1)
    // La siguiente se va cargando mientras se apaga la de ahora: el hueco entre una y otra casi no se ve
    Image { visible: false; asynchronous: true; autoTransform: true; mipmap: true
            source: { const n = win.index !== win.shown && win.index >= 0 ? folder.infoAt(win.index) : null; return n && n.kind === "imagen" ? "file://" + n.path : "" } }
    Swap { id: pageSw; target: pages; shift: 22; busy: img.visible && img.status === Image.Loading
           onSwap: { win.zoom = 0; win.rot = 0; win.retouched = false; win.editedPath = ""; tools.reset(); win.shown = win.index } }

    FileModel {
        id: folder
        Component.onCompleted: {
            const p = AppConfig.openArg
            const dir = p !== "" ? p.substring(0, p.lastIndexOf("/")) : placePath("pictures")
            open(dir || "/")
            for (let i = 0; i < count; ++i) if (infoAt(i).path === p) { win.index = i; return }
            for (let i = 0; i < count; ++i) if (infoAt(i).kind === "imagen") { win.index = i; return }
        }
    }
    Binding { target: AppActions; property: "showing"; value: win.info ? win.info.path : "" }
    function step(d) {
        for (let i = index + d; i >= 0 && i < folder.count; i += d) {
            const k = folder.infoAt(i).kind
            if (k === "imagen" || k === "texto" || k === "codigo") { index = i; return }
        }
    }

    titlebarContent: [
        Column {
            x: 92 + Math.round(104 * win.sideT); anchors.verticalCenter: parent.verticalCenter
            Text { text: win.info ? win.info.name : qsTr("Vista previa"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold; width: Math.min(300, win.width - parent.x - 504); elide: Text.ElideMiddle }
            Text { text: win.info ? win.info.size + (img.status === Image.Ready ? " · " + img.sourceSize.width + "×" + img.sourceSize.height : "") : ""; color: Theme.textSecondary; width: Math.min(300, win.width - parent.x - 504); elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 11 }
        },
        // Botones agrupados en cápsulas de vidrio, como la barra de herramientas de macOS 27 (misma medida que Archivos)
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            Repeater {
                model: [ [ { i: "view-sidebar-symbolic", a: "side", t: qsTr("Miniaturas") } ],
                         [ { i: "zoom-out-symbolic", a: "out", t: qsTr("Reducir") }, { i: "zoom-in-symbolic", a: "in", t: qsTr("Ampliar") },
                           { i: "view-restore-symbolic", a: "fit", t: qsTr("Ajustar / tamaño real") } ],
                         [ { i: "subject-lift-symbolic", a: "subject", t: qsTr("Elevar al sujeto") }, { i: "document-edit-symbolic", a: "erase", t: qsTr("Borrador") },
                           { i: "memories-symbolic", a: "memories", t: qsTr("Recuerdos") } ],
                         [ { i: "view-refresh-symbolic", a: "rot", t: qsTr("Girar") }, { i: "printer-symbolic", a: "print", t: qsTr("Imprimir") }, { i: "dialog-information-symbolic", a: "info", t: qsTr("Información") } ] ]
                Rectangle {
                    required property var modelData
                    width: modelData.length * 34 + 8; height: Theme.toolH; radius: height / 2; color: Theme.toolFill; border.width: 1; border.color: Theme.toolRim
                    Row {
                        x: 4; anchors.verticalCenter: parent.verticalCenter
                        Repeater {
                            model: parent.parent.modelData
                            Rectangle {
                                required property var modelData
                                width: 34; height: 30; radius: 15; color: tools.mode === modelData.a ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) : tm.pressed ? Theme.fillPressed : tm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                                Behavior on color { ColorAnimation { duration: Theme.cHover } }
                                Icon { anchors.centerIn: parent; name: modelData.i; size: 16; color: tools.mode === modelData.a ? Theme.accentText : Theme.textPrimary }
                                MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onClicked: win.act(modelData.a) }
                                Tip { text: modelData.t }
                            }
                        }
                    }
                }
            }
        }
    ]
    // Cambia el tamaño dejando quieto el punto de la imagen que está en (vx, vy), como al pellizcar en macOS
    function zoomAt(z, vx, vy) {
        const fx = (vx + view.contentX - frame.x) / Math.max(0.001, frame.width), fy = (vy + view.contentY - frame.y) / Math.max(0.001, frame.height)
        zoom = Math.max(0.05, Math.min(8, z))
        view.contentX = Math.max(0, Math.min(view.contentWidth - view.width, fx * frame.width - vx))
        view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, fy * frame.height - vy))
    }
    function smartZoom(vx, vy) { if (zoom !== 0) glide(0, vx, vy); else glide(Math.max(1, frame.fit * 2.5), vx, vy) }
    // Con los botones, el teclado o el doble clic, el tamaño se desliza hasta el nuevo (0 = ajustar)
    function glide(z, vx, vy) {
        if (Theme.reduced || !img.visible) { zoom = z; return }
        zoomGo.stop(); zoomGo.vx = vx === undefined ? view.width / 2 : vx; zoomGo.vy = vy === undefined ? view.height / 2 : vy
        zoomGo.goal = z; zoomGo.from = frame.s; zoomGo.to = z === 0 ? frame.fit : z; zoomGo.start()
    }
    property real zoomNow: 0
    onZoomNowChanged: if (zoomGo.running) zoomAt(zoomNow, zoomGo.vx, zoomGo.vy)
    NumberAnimation { id: zoomGo; property real goal: 0; property real vx: 0; property real vy: 0
                      target: win; property: "zoomNow"; duration: Theme.tSlow; easing: Theme.springSmooth; onFinished: win.zoom = goal }
    function act(a) {
        const fit = Math.min(view.width / Math.max(1, img.implicitWidth), view.height / Math.max(1, img.implicitHeight))
        const cur = zoomGo.running ? (zoomGo.goal || fit) : zoom === 0 ? fit : zoom
        if (a === "side") showSidebar = !showSidebar
        else if (a === "in") glide(Math.min(8, cur * 1.25))
        else if (a === "out") glide(Math.max(0.05, cur / 1.25))
        else if (a === "fit") glide(zoom === 0 ? 1 : 0)
        else if (a === "rot") { frame.turning = true; rot = (rot + 270) % 360 }
        else if (a === "subject" || a === "erase" || a === "text") { if (win.info && win.info.kind === "imagen" && !tools.busy) tools.setMode(a) }
        else if (a === "memories") { if (memories.up) memories.close(); else { tools.setMode(""); memories.open(folder.placePath("pictures")) } }
        else if (a === "info") infoPop.shown = !infoPop.shown
        else if (a === "print") { if (win.info) printSheet.files([win.editedPath !== "" ? win.editedPath : win.info.path]) }
    }

    // Miniaturas
    Rectangle {
        id: side
        visible: win.sideT > 0; x: win.sidebarWidth - 180
        y: -win.titlebarHeight; width: 180; height: parent.height + win.titlebarHeight
        color: Theme.gg ? "transparent" : Theme.sidebarFill
        // El vidrio no se desliza con las miniaturas: se ensancha desde el borde, así la esquina de la ventana sigue redonda
        SidebarGlass { x: 180 - win.sidebarWidth; width: win.sidebarWidth; height: parent.height; active: win.awake; z: -1 }
        Rectangle { visible: !Theme.gg; anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
        ListView {
            id: thumbs
            // Solo las imágenes: con una fila de alto cero por cada otro archivo se creaban todas de golpe al abrir
            property var rows: []
            function load() { const r = folder.rowsOf("imagen"); if (r.join() !== rows.join()) { rows = r; here(); if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain) } }
            // La de la foto abierta. A mano: al cambiar el modelo, la lista vuelve sola a la primera y una ligadura no se entera
            function here() { currentIndex = rows.indexOf(win.index) }
            Connections { target: win; function onIndexChanged() { thumbs.here() } }
            Connections { target: folder; function onCountChanged() { Qt.callLater(thumbs.load) } }
            Component.onCompleted: load()
            highlightMoveDuration: win.shown < 0 ? 0 : Theme.tSlow
            y: win.titlebarHeight + 8; x: 0; width: parent.width; height: parent.height - y - 8; clip: true
            model: rows; reuseItems: true
            delegate: Item {
                id: cell
                required property int modelData
                readonly property var f: folder.infoAt(modelData)
                width: ListView.view.width; height: 126
                opacity: Theme.edge(ListView.view, y, height, 1)
                // Mientras llega la miniatura (o si no se puede leer), su hueco
                Rectangle { anchors.centerIn: th; width: 118; height: 76; radius: 5; visible: opacity > 0; opacity: 1 - th.opacity
                            color: Theme.tone(Qt.rgba(1, 1, 1, 0.07), Qt.rgba(0, 0, 0, 0.05)) }
                Rectangle { visible: opacity > 0; opacity: th.opacity; anchors.centerIn: th; width: 2 * Math.round(th.paintedWidth / 2) + 8; height: 2 * Math.round(th.paintedHeight / 2) + 8; radius: 6; color: "transparent"
                            border.width: 3; border.color: win.index === cell.modelData ? Theme.accent : Theme.off(Theme.accent)
                            Behavior on border.color { ColorAnimation { duration: Theme.cFast } } }
                Image { id: th; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: parent.width - 40; height: 92; fillMode: Image.PreserveAspectFit
                        source: cell.f.path ? Quick.mini(cell.f.path) : ""; sourceSize: Qt.size(240, 184); asynchronous: true }
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 102; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
                       text: cell.f.name || ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { anchors.fill: parent; onClicked: win.index = cell.modelData }
            }
        }
    }

    Item {
    id: pages; anchors.fill: parent; z: -1
    // Imagen
    Flickable {
        id: view
        OverlayScroll { flick: view }
        x: win.sidebarWidth; width: parent.width - x; height: parent.height
        contentWidth: Math.max(width, frame.width); contentHeight: Math.max(height, frame.height); clip: true
        boundsBehavior: Flickable.DragAndOvershootBounds
        // Imagen más grande que la ventana: mano abierta, y cerrada al arrastrarla (como Vista previa de macOS)
        readonly property bool pannable: contentWidth > width + 1 || contentHeight > height + 1
        HoverHandler { cursorShape: !view.pannable ? Qt.ArrowCursor : (view.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor) }
        Item {
            id: frame
            readonly property real fit: Math.min(view.width / Math.max(1, img.implicitWidth), view.height / Math.max(1, img.implicitHeight), 1)
            property bool turning: false
            property real s: win.zoom === 0 ? fit : win.zoom
            Behavior on s { enabled: frame.turning; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            // La caja pasa de un lado al otro con el giro (de golpe, la foto saltaba al empezar)
            readonly property real side: { const k = Math.sin(img.rotation * Math.PI / 180); return Math.abs(k) < 1e-6 ? 0 : k * k > 1 - 1e-9 ? 1 : k * k }
            width: (img.implicitWidth * (1 - side) + img.implicitHeight * side) * s
            height: (img.implicitHeight * (1 - side) + img.implicitWidth * side) * s
            readonly property real least: turning && win.zoom === 0 ? -1e6 : 0
            x: Math.max(least, (view.width - width) / 2); y: Math.max(least, (view.height - height) / 2)
            Image {
                id: img
                anchors.centerIn: parent
                width: implicitWidth * frame.s; height: implicitHeight * frame.s
                rotation: win.rot
                Behavior on rotation { enabled: frame.turning; RotationAnimation { direction: RotationAnimation.Shortest; duration: Theme.tSlow; easing: Theme.springSmooth; onRunningChanged: if (!running) frame.turning = false } }
                visible: win.info && win.info.kind === "imagen"
                source: visible ? "file://" + (win.editedPath !== "" ? win.editedPath : win.info.path) : ""
                asynchronous: !win.retouched; smooth: true; mipmap: true; autoTransform: true
                opacity: rounded.visible ? 0 : 1        // no «visible: false»: dejaría de actualizar su textura
            }
            // Al retocar o deshacer, la foto de antes se apaga sobre la nueva
            Image {
                id: was
                anchors.fill: img; rotation: img.rotation; smooth: true; mipmap: true; autoTransform: true; cache: true; visible: opacity > 0; opacity: 0
                function hold() { wasOut.stop(); source = img.source; opacity = 1 }
                NumberAnimation { id: wasOut; target: was; property: "opacity"; to: 0; duration: Theme.tSlow; easing.type: Easing.InOutQuad; onFinished: was.source = "" }
                Connections { target: img; function onStatusChanged() { if (img.status === Image.Ready && was.opacity === 1) wasOut.restart() } }
            }
            ImageTools {
                id: tools
                anchors.centerIn: parent; width: img.width; height: img.height; rotation: win.rot; visible: img.visible
                original: win.info ? win.info.path : ""; path: win.editedPath !== "" ? win.editedPath : original
                onEdited: (p) => { was.hold(); win.retouched = true; win.editedPath = p; if (img.status === Image.Ready) wasOut.restart() }
            }
        }
        Rectangle {
            visible: win.info && (win.info.kind === "texto" || win.info.kind === "codigo")
            anchors.centerIn: parent; width: Math.min(parent.width - 60, 760); height: parent.height - 40; color: Theme.tone("#2A2A2C", "#FFFFFD"); radius: 4
            // Hoja de papel, con la sombra de las ventanas más tenue (el papel, liso: el fundido del texto es de su mismo color)
            ShadowFrame { z: -1; anchors.fill: parent; anchors.margins: -32; opacity: Theme.dark ? 0.6 : 0.35 }
            LongText { id: page; anchors.fill: parent; anchors.margins: 24; focus: visible
                       text: parent.visible && win.info ? Files.textPreview(win.info.path, 1000000) : "" }
            OverlayScroll { flick: page }
            EdgeFade { flick: page; color: Theme.tone("#2A2A2C", "#FFFFFD") }
        }
        EmptyState { shown: win.index < 0; anchors.centerIn: parent; icon: "folder-pictures-symbolic"; title: qsTr("No hay imágenes en esta carpeta") }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; enabled: img.visible
                    onClicked: (m) => ctx.at(this, m.x, m.y, [ { label: qsTr("Copiar imagen"), cmd: "copy" }, { label: qsTr("Elevar al sujeto"), cmd: "subject" },
                        { label: qsTr("Mostrar texto"), cmd: "text", disabled: !tools.canRead }, { label: qsTr("Borrador"), cmd: "erase" }, { sep: true }, { label: qsTr("Girar"), cmd: "rot" }, { label: qsTr("Información"), cmd: "info" } ],
                        (c) => c === "copy" ? tools.copyImage() : win.act(c)) }
        MouseArea { anchors.fill: parent; z: -1; onWheel: (w) => { if (w.modifiers & Qt.ControlModifier) win.zoomAt(frame.s * (w.pixelDelta.y ? Math.pow(1.008, w.pixelDelta.y) : Math.pow(1.25, w.angleDelta.y / 120)), w.x - view.contentX, w.y - view.contentY); else w.accepted = false }
                    // Zoom inteligente (doble clic): acerca a tamaño real centrado donde se pulsó; otra vez, vuelve a ajustar
                    onDoubleClicked: (m) => win.smartZoom(m.x - view.contentX, m.y - view.contentY) }
    }
    // La imagen, cuando llega a las esquinas de la ventana: recortada con su misma curva
    RoundView {
        id: rounded
        z: -1; x: view.x; width: view.width; height: view.height
        readonly property real ex: frame.x + frame.width - view.contentX
        readonly property real ey: frame.y + frame.height - view.contentY
        readonly property real sx: frame.x - view.contentX
        visible: img.visible && img.status === Image.Ready && ey > height - radius * 0.3 && (ex > width - radius * 0.3 || (leftCorner && sx < radius * 0.3))
                 && !(Render.software && frame.s * (Screen.devicePixelRatio || 1) < 0.6)     // reducida, por software se vería peor
        image: img; radius: Theme.radiusWindow; leftCorner: win.sideT === 0; turn: img.rotation
        place: Qt.rect(sx + (frame.width - img.width) / 2, frame.y - view.contentY + (frame.height - img.height) / 2, img.width, img.height)
    }
    }
    // Fondo con la esquina inferior derecha de la ventana (las demás quedan fuera del recorte)
    Item {
        z: -2; x: view.x; width: view.width; height: view.height; clip: true
        Rectangle { x: win.sideT > 0 ? -Theme.radiusWindow : 0; y: -Theme.radiusWindow; width: parent.width - x; height: parent.height - y
                    radius: Theme.radiusWindow; color: Theme.tone("#1C1C1E", "#ECECEE") }
    }
    // Pellizco en el trackpad o en la pantalla táctil: la imagen crece bajo los dedos; por debajo de su tamaño ajustado, vuelve
    Item {
        x: view.x; width: view.width; height: view.height
        PinchHandler {
            target: null; enabled: img.visible; xAxis.enabled: false; yAxis.enabled: false
            property real from: 1
            onActiveChanged: if (active) from = frame.s; else if (win.zoom !== 0 && win.zoom <= frame.fit * 1.02) win.zoom = 0
            onActiveScaleChanged: if (active) win.zoomAt(Math.max(frame.fit * 0.7, from * activeScale), centroid.position.x, centroid.position.y)
        }
    }

    // Botón de Texto en vivo en la esquina de la foto, como en macOS
    Rectangle {
        opacity: img.visible && tools.canRead && !memories.up ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        anchors.right: parent.right; anchors.rightMargin: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 16
        width: 34; height: 34; radius: 17; color: tools.mode === "text" ? Theme.accent : Qt.rgba(0.11, 0.11, 0.13, lvm.containsMouse ? 0.85 : 0.66)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
        Behavior on color { ColorAnimation { duration: Theme.cHover } }
        Icon { anchors.centerIn: parent; name: "live-text-symbolic"; size: 18; color: "white" }
        MouseArea { id: lvm; anchors.fill: parent; hoverEnabled: true; onClicked: win.act("text") }
        Tip { text: qsTr("Texto en vivo") }
    }
    // Barra flotante con las acciones de la herramienta en uso
    Rectangle {
        id: hud
        readonly property bool up: tools.mode !== "" || tools.message !== "" || tools.steps.length > 0
        visible: opacity > 0.01 && !memories.up; opacity: up ? 1 : 0
        // Lo que enseña: al cambiar, lo de antes se apaga y la cápsula toma la medida de lo nuevo; al irse conserva lo último
        property var s: ({ note: "", busy: false, tools: false, mode: "", words: false, part: false, link: false, cut: false, edits: false })
        readonly property var want: {
            const m = tools.mode, say = tools.message !== "" ? tools.message : tools.busy ? (m === "text" ? qsTr("Leyendo el texto…") : m === "subject" ? qsTr("Buscando al sujeto…") : qsTr("Borrando…")) : m === "erase" && tools.steps.length === 0 ? qsTr("Pinta sobre lo que quieras quitar") : ""
            return { note: say, busy: tools.busy, tools: tools.message === "" && !tools.busy, mode: m, words: m === "text" && tools.ws.length > 0, part: tools.selected !== "", link: m === "text" && tools.link !== "", cut: m === "subject" && tools.cut !== null, edits: tools.steps.length > 0 }
        }
        onWantChanged: look()
        onUpChanged: look()
        function look() { if (!up || JSON.stringify(want) === JSON.stringify(s)) return; if (opacity < 0.05) { hudSw.end(); s = want } else hudSw.run(0) }
        Swap { id: hudSw; target: hudRow; onSwap: hud.s = hud.want }
        Behavior on opacity { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        x: view.x + (view.width - width) / 2; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
        transform: Translate { y: hud.up ? 0 : 14; Behavior on y { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
        property real wide: hudRow.width + 12
        Behavior on wide { enabled: hud.opacity > 0.05; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        clip: Math.abs(wide - hudRow.width - 12) > 0.5
        width: Math.round(wide); height: 40; radius: 20; color: Qt.rgba(0.11, 0.11, 0.13, 0.88); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
        Row {
            id: hudRow
            anchors.centerIn: parent; spacing: 4
            component Note: Text { anchors.verticalCenter: parent.verticalCenter; leftPadding: 10; rightPadding: 10; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12 }
            Spinner { visible: hud.s.busy; anchors.verticalCenter: parent.verticalCenter; size: 18; color: "white" }
            Note { visible: text !== ""; text: hud.s.note }
            Row {
                visible: hud.s.tools; spacing: 4
                HudButton { visible: hud.s.words; primary: true; icon: "edit-copy-symbolic"; text: hud.s.part ? qsTr("Copiar") : qsTr("Copiar todo"); onClicked: tools.copyText() }
                HudButton { visible: hud.s.link; text: qsTr("Abrir enlace"); onClicked: Launcher.run("xdg-open", [tools.link]) }
                HudButton { visible: hud.s.words && hud.s.part && !hud.s.link; icon: "edit-find-symbolic"; text: qsTr("Buscar en internet"); onClicked: Launcher.run("xdg-open", ["https://duckduckgo.com/?q=" + encodeURIComponent(tools.selected)]) }
                HudButton { visible: hud.s.cut; primary: true; icon: "edit-copy-symbolic"; text: qsTr("Copiar sujeto"); onClicked: tools.copySubject() }
                HudButton { visible: hud.s.cut; icon: "document-save-symbolic"; text: qsTr("Guardar como PNG"); onClicked: tools.saveSubject() }
                // Tamaño del pincel
                Item {
                    visible: hud.s.mode === "erase"; width: 130; height: 28
                    Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 5; height: 5; radius: 2.5; color: Qt.rgba(1, 1, 1, 0.7) }
                    Rectangle { x: 108; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: Qt.rgba(1, 1, 1, 0.7) }
                    Rectangle { x: 22; anchors.verticalCenter: parent.verticalCenter; width: 78; height: 3; radius: 1.5; color: Qt.rgba(1, 1, 1, 0.3) }
                    Rectangle { x: 22 + (tools.brush - 6) / 84 * 78 - 8; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: "white" }
                    MouseArea { x: 14; width: 94; height: 28; preventStealing: true
                                function set(m) { tools.brush = Math.max(6, Math.min(90, 6 + (m.x - 8) / 78 * 84)) }
                                property real x0: 0
                                onPressed: (m) => { x0 = m.x; set(m) } onPositionChanged: (m) => { if (Math.abs(m.x - x0) > 2) tools.brushHeld = true; set(m) }
                                onReleased: tools.brushHeld = false; onCanceled: tools.brushHeld = false }
                }
                HudButton { visible: hud.s.edits; icon: "edit-undo-symbolic"; text: qsTr("Deshacer"); onClicked: tools.undo() }
                HudButton { visible: hud.s.edits && hud.s.mode !== "subject"; primary: true; icon: "document-save-symbolic"; text: qsTr("Guardar copia"); onClicked: tools.saveEdited() }
                HudButton { visible: hud.s.mode !== ""; text: qsTr("OK"); onClicked: tools.setMode("") }
            }
        }
    }
    MemoriesView { id: memories; anchors.fill: parent; z: 20 }

    // Inspector de información: panel HUD flotante como el de macOS (vidrio oscuro, barra de título ultradelgada con
    // un punto de cierre y el título pequeño); se arrastra por la barra y aparece/desaparece con un fundido
    Item {
        id: infoPop
        property bool shown: false
        visible: opacity > 0.01; z: 10
        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        x: parent.width - width - 16; y: 12; width: 270; height: Math.round(tall)
        property real tall: hudBar.height + infoCol.height + 22
        Behavior on tall { enabled: infoPop.opacity === 1; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        ShadowFrame { z: -1; anchors.fill: parent; anchors.margins: -32; opacity: 0.6 }
        Rectangle {
            anchors.fill: parent; radius: 10; color: Qt.rgba(0.11, 0.11, 0.13, 0.97)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
        }
        Item {
            id: hudBar
            width: parent.width; height: 22
            MouseArea { anchors.fill: parent; drag.target: infoPop; drag.minimumX: 0; drag.minimumY: 0
                        drag.maximumX: infoPop.parent.width - infoPop.width; drag.maximumY: infoPop.parent.height - infoPop.height }
            Rectangle {
                x: 8; anchors.verticalCenter: parent.verticalCenter; width: 11; height: 11; radius: 5.5
                color: hudX.containsMouse ? Theme.close : Qt.rgba(1, 1, 1, 0.28); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                Text { anchors.centerIn: parent; opacity: hudX.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tPress } } text: "×"; color: Qt.rgba(0, 0, 0, 0.6); font.pixelSize: 10; font.weight: Font.Black }
                MouseArea { id: hudX; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; onClicked: infoPop.shown = false }
            }
            Text { anchors.centerIn: parent; text: qsTr("Información"); color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
            Line { y: parent.height - 1; width: parent.width; color: Qt.rgba(1, 1, 1, 0.08) }
        }
        Column {
            id: infoCol; x: 14; y: hudBar.height + 10; width: parent.width - 28; spacing: 6
            Repeater {
                model: win.info ? [ [qsTr("Nombre"), win.info.name], [qsTr("Tipo"), win.info.mime], [qsTr("Tamaño"), win.info.size],
                                    [qsTr("Dimensiones"), img.status === Image.Ready ? img.implicitWidth + " × " + img.implicitHeight : "—"], [qsTr("Modificado"), win.info.modified] ] : []
                Row { required property var modelData; spacing: 8
                      Text { width: 80; text: modelData[0]; color: Qt.rgba(1, 1, 1, 0.55); font.family: Theme.fontFamily; font.pixelSize: 11; horizontalAlignment: Text.AlignRight }
                      Text { width: infoCol.width - 88; text: modelData[1]; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 11; wrapMode: Text.WrapAnywhere } }
            }
        }
    }

    Item {
        focus: true
        Keys.onRightPressed: memories.now ? memories.go(1) : win.step(1); Keys.onDownPressed: win.step(1)
        Keys.onLeftPressed: memories.now ? memories.go(-1) : win.step(-1); Keys.onUpPressed: win.step(-1)
        Keys.onEscapePressed: { if (memories.up) memories.close(); else if (tools.mode !== "") tools.setMode("") }
        Keys.onSpacePressed: if (memories.now) memories.playing = !memories.playing
        Keys.onPressed: (e) => { if (e.text === "+") win.act("in"); else if (e.text === "-") win.act("out"); else if (e.text === "0") win.glide(0) }
    }
    Shortcut { sequence: "Ctrl+R"; onActivated: win.act("rot") }
    Shortcut { sequence: "Ctrl+C"; onActivated: { if (page.lines.length) { page.copy(); return } if (!win.info || win.info.kind !== "imagen") return; if (tools.mode === "text") tools.copyText(); else if (tools.mode === "subject") tools.copySubject(); else tools.copyImage() } }
    Shortcut { sequence: "Ctrl+A"; onActivated: page.lines.length ? page.selectAll() : tools.selectAll() }
    Shortcut { sequence: "Ctrl+Z"; onActivated: tools.undo() }
    Shortcut { sequence: "Ctrl+S"; onActivated: tools.saveEdited() }
    PopMenu { id: ctx }
    Shortcut { sequence: "Ctrl+I"; onActivated: win.act("info") }
    Shortcut { sequence: "Ctrl+P"; onActivated: win.act("print") }
    PrintLater { id: printSheet; topInset: win.titlebarHeight }
    Timer { running: AppConfig.demo === "imprimir"; interval: 600; onTriggered: win.act("print") }     // capturas
    Connections { target: AppActions; function onActionInvoked(a) { if (a === "close") win.closeRequested(); else if (a === "print") win.act("print") } }
}
