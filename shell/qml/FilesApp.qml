import QtQuick
import BCShell

// BC Archivos (equivalente a Finder, Golden Gate): barra lateral de borde a borde (Favoritos, Ubicaciones, Etiquetas),
// barra de herramientas unificada, vistas Iconos · Lista · Columnas · Galería, barra de ruta, pestañas, búsqueda
// (en la carpeta o en toda la carpeta personal), etiquetas de color y Vista rápida (Espacio).
AppWindow {
    id: win
    sidebarWidth: sideW
    width: 1060
    height: 600
    titlebarHeight: 52
    title: qsTr("Archivos")
    property int current: -1
    property string view: "icons"          // icons | list | columns | gallery
    property bool pathBar: true
    // Panel de vista previa a la derecha (Iconos y Lista; Columnas y Galería ya la llevan), con los datos de la foto
    property bool previewPane: false
    // Lista: carpetas desplegadas (ruta → true) y elemento elegido dentro de una (por ruta)
    property var expanded: ({})
    property string subSel: ""
    onCurrentChanged: if (current >= 0) subSel = ""
    function toggleExpand(p) { const e = Object.assign({}, expanded); if (e[p]) delete e[p]; else e[p] = true; expanded = e }
    function selectSub(p) { current = -1; subSel = p; fx.forceActiveFocus() }
    readonly property var colW: [hdrW * 0.44, hdrW * 0.26, hdrW * 0.12, hdrW * 0.18]
    property real hdrW: 600
    readonly property bool showPane: previewPane && (view === "icons" || view === "list") && !searchAll && !recents
    property bool sidebar: true
    property var tabs: [Files.path]
    property int tab: 0
    property bool searchAll: false
    property bool recents: false
    property var recentList: []
    Connections { target: Files; function onPathChanged() { win.recents = false } }
    // Barra lateral: ancho ajustable arrastrando su borde (160–320; por debajo de 110 se pliega, como el Finder) y
    // ocultar/mostrar deslizándose (sideT 0–1) mientras el contenido se ensancha a la vez
    property real userSideW: 220
    property real sideT: sidebar ? 1 : 0
    Behavior on sideT { enabled: !Theme.reduced; NumberAnimation { duration: 280; easing: Theme.springSmooth } }
    readonly property real sideW: Math.round(userSideW * sideT)
    readonly property var places: [
        { key: "home", name: qsTr("Inicio"), icon: Icons.home },
        { key: "desktop", name: qsTr("Escritorio"), icon: Icons.desktop },
        { key: "documents", name: qsTr("Documentos"), icon: Icons.document },
        { key: "downloads", name: qsTr("Descargas"), icon: Icons.download },
        { key: "pictures", name: qsTr("Imágenes"), icon: Icons.image },
        { key: "music", name: qsTr("Música"), icon: Icons.music }
    ]
    readonly property var tagColors: ({ rojo: "#FF453A", naranja: "#FF9F0A", amarillo: "#FFD60A", verde: "#30D158", azul: "#0A84FF", morado: "#BF5AF2", gris: "#8E8E93" })
    property string tagFilter: ""
    Connections { target: Files; function onPathChanged() { win.current = -1; win.subSel = ""; win.expanded = ({}); const t = win.tabs.slice(); t[win.tab] = Files.path; win.tabs = t } }
    // --open [vista:]destino — vista: icons | list | columns | gallery (p. ej. «columns:/home/ana/Documentos»)
    Component.onCompleted: {
        let a = AppConfig.openArg
        const m = /^(icons|list|columns|gallery):(.*)$/.exec(a)
        if (m) { view = m[1]; a = m[2] }
        if (a === "trash") Files.openTrash(); else if (a === "recientes") { recents = true; recentList = Quick.recentFiles() } else if (a !== "") Files.open(a)
        if (AppConfig.demo === "vista-rapida" || AppConfig.demo === "seleccion") qlDemo.start()
    }
    Timer { id: qlDemo; interval: 700; onTriggered: { win.current = Math.min(AppConfig.demo === "seleccion" ? 1 : 4, Files.count - 1); ql.open = AppConfig.demo === "vista-rapida" } }

    function newTab() { const t = tabs.slice(); t.push(Files.path); tabs = t; tab = t.length - 1 }
    function closeTab(i) { if (tabs.length < 2) { win.closeRequested(); return } const t = tabs.slice(); t.splice(i, 1); tabs = t; tab = Math.min(tab, t.length - 1); Files.open(tabs[tab]) }
    function goTab(i) { tab = i; Files.open(tabs[i]) }
    readonly property var sel: current >= 0 ? Files.infoAt(current) : subSel !== "" ? Files.infoForPath(subSel) : null

    // ---- Arrastrar y soltar (como el Finder) -----------------------------------------------
    // Se arrastra un elemento de Iconos o Lista hasta una carpeta, un lugar de la barra lateral, la barra de ruta
    // o la Papelera. Con ⌥ (Alt) o Ctrl se copia: el icono lleva la insignia verde «+». Al soltar, el icono vuela
    // encogiendo hasta el destino y este rebota; si no hay destino, vuelve a su sitio.
    property var drag: null              // { path, name, kind, from: punto de origen en fx }
    property point dragPos: Qt.point(0, 0)
    property bool dragCopy: false
    property Item dropItem: null
    property string dropPath: ""
    property bool dropTrash: false
    property string movedPath: ""        // ya soltado: oculto mientras el destino rebota y se mueve de verdad
    function beginDrag(path, name, kind, src, mx, my) {
        if (Files.inTrash) return
        const o = src.mapToItem(fx, mx, my)
        drag = { path: path, name: name, kind: kind, from: o }
        dragPos = o
    }
    function moveDrag(src, mx, my, mods) {
        const p = src.mapToItem(fx, mx, my)
        dragPos = p
        dragCopy = (mods & (Qt.AltModifier | Qt.ControlModifier)) !== 0
        const t = fx.dropTargetAt(p.x, p.y)
        dropItem = t ? t.item : null; dropPath = t ? t.path : ""; dropTrash = !!t && !!t.trash
    }
    function endDrag() {
        if (!drag) return
        if (dropItem) fx.flyTo(dropItem); else fx.flyBack()
    }

            component Head: Text { x: 18; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold; height: 26; verticalAlignment: Text.AlignBottom; bottomPadding: 4 }
            component Place: Rectangle {
                id: pl
                property string icon
                property string label
                property bool on: false
                property color tint: Theme.accentText
                property bool fill: true
                property string dropPath: ""
                property bool isTrash: false
                signal hit()
                x: 10; width: side.width - 20; height: 28; radius: 7
                color: win.dropItem === pl ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                     : on ? Theme.tileFill : (phov.containsMouse ? Qt.rgba(0.5, 0.5, 0.5, 0.08) : "transparent")
                border.width: win.dropItem === pl ? 1.5 : 0; border.color: Theme.accent
                // Golden Gate: iconos en color solo en la ventana activa
                Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: pl.icon; size: 16; color: win.active ? pl.tint : Theme.textSecondary; filled: pl.on && pl.fill }
                Text { x: 34; anchors.verticalCenter: parent.verticalCenter; text: pl.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                MouseArea { id: phov; anchors.fill: parent; hoverEnabled: true; onClicked: pl.hit() }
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
            Text { visible: !pv.info; anchors.centerIn: parent; text: qsTr("Selecciona un elemento"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
            Image { id: pim; visible: !!pv.info && pv.info.kind === "imagen"; anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width; height: parent.height - pv.infoH - 8; fillMode: Image.PreserveAspectFit; asynchronous: true
                    source: visible ? "file://" + pv.info.path : ""; sourceSize: Qt.size(1200, 1200) }
            Rectangle { visible: !!pv.info && (pv.info.kind === "texto" || pv.info.kind === "codigo"); width: parent.width; height: parent.height - pv.infoH - 8; radius: 8; color: Theme.tileFill; clip: true
                        Text { anchors.fill: parent; anchors.margins: 10; text: visible && pv.info ? Files.textPreview(pv.info.path, 6000) : ""; color: Theme.textPrimary
                               font.family: Theme.fontMono; font.pixelSize: 11; wrapMode: Text.WrapAnywhere } }
            FileGlyph { visible: !!pv.info && pv.info.kind !== "imagen" && pv.info.kind !== "texto" && pv.info.kind !== "codigo"; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.2
                        kind: pv.info ? pv.info.kind : "archivo"; width: 128; height: 108 }
            Column {
                id: infoCol
                visible: !!pv.info && !pv.big; anchors.bottom: parent.bottom; width: parent.width; spacing: 2
                Text { text: pv.info ? pv.info.name : ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold; width: parent.width; elide: Text.ElideMiddle }
                Text { text: pv.info ? pv.info.mime + " · " + pv.info.size : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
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
                Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: Theme.hairline }
                Repeater {
                    model: [ { name: Icons.chevronLeft, on: Files.canBack, act: 0 }, { name: Icons.chevronRight, on: Files.canForward, act: 1 } ]
                    Item {
                        x: index * 36; width: 36; height: 34
                        required property var modelData; required property int index
                        Icon { anchors.centerIn: parent; name: modelData.name; size: 16; color: Theme.textPrimary; opacity: modelData.on ? 1 : 0.3 }
                        MouseArea { anchors.fill: parent; enabled: modelData.on; onClicked: modelData.act === 0 ? Files.back() : Files.forward() }
                        Tip { text: modelData.act === 0 ? qsTr("Atrás") : qsTr("Adelante") }
                    }
                }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; leftPadding: 8; text: win.recents ? qsTr("Recientes") : Files.inTrash ? qsTr("Papelera") : (Files.crumbs.length ? Files.crumbs[Files.crumbs.length - 1].name || qsTr("Inicio") : "")
                   color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold; elide: Text.ElideRight
                   width: Math.max(60, Math.min(200, win.width - 2 * win.sh - win.sideW - 72 - 26 - 4 * 38 - 8 - 40 - 30 - Math.max(30, Math.min(220, win.width - 2 * win.sh - win.sideW - 470)) - 40)) }
        },
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            // Selector de vista (control segmentado)
            Rectangle {
                width: 4 * 38 + 8; height: Theme.toolH; radius: height / 2; color: Theme.toolFill
                border.width: 1; border.color: Theme.toolRim
                Row {
                    x: 4; anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: [ { v: "icons", i: "view-grid-symbolic", t: qsTr("Iconos") }, { v: "list", i: "view-list-symbolic", t: qsTr("Lista") },
                                 { v: "columns", i: "view-sidebar-symbolic", t: qsTr("Columnas") }, { v: "gallery", i: "view-gallery-symbolic", t: qsTr("Galería") } ]
                        Rectangle {
                            width: 38; height: 26; radius: 13; color: win.view === modelData.v ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.08)) : "transparent"
                            Icon { anchors.centerIn: parent; name: modelData.i; size: 16; color: Theme.textPrimary }
                            MouseArea { anchors.fill: parent; onClicked: win.view = modelData.v }
                            Tip { text: modelData.t }
                        }
                    }
                }
            }
            // Etiquetar
            Rectangle {
                id: tagBtn
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.toolH; height: Theme.toolH; radius: height / 2; color: tg.containsMouse || tagMenu.open ? Theme.fillHover : (Theme.toolFill)
                border.width: 1; border.color: Theme.toolRim
                Icon { anchors.centerIn: parent; name: "tag-symbolic"; size: 16; color: Theme.textPrimary; opacity: win.current >= 0 ? 1 : 0.35 }
                MouseArea { id: tg; anchors.fill: parent; hoverEnabled: true; enabled: win.current >= 0; onClicked: tagMenu.toggle(tagBtn) }
                Tip { text: qsTr("Editar etiquetas") }
            }
            // Búsqueda (en ventanas estrechas se encoge hasta quedarse en la lupa, como en el Finder)
            Rectangle {
                width: Math.max(30, Math.min(220, win.width - 2 * win.sh - win.sideW - 470)); height: Theme.toolH; radius: height / 2; color: Theme.toolFill
                anchors.verticalCenter: parent.verticalCenter
                Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                FieldInset { radius: parent.radius; focused: search.activeFocus }   // hundido y anillo de foco, como macOS
                TextInput {
                    cursorDelegate: TextCursor {}
                    id: search
                    x: 32; width: Math.max(0, parent.width - 60); anchors.verticalCenter: parent.verticalCenter
                    text: Files.filter
                    onTextEdited: { Files.filter = text; if (win.searchAll) Quick.searchFiles(text) }
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13
                    selectionColor: Theme.textSelection; clip: true
                    Keys.onEscapePressed: { Files.filter = ""; win.searchAll = false; focus = false }
                    Text { x: 2; visible: !search.text && !search.activeFocus; text: qsTr("Buscar"); color: Theme.textSecondary; font: search.font }
                }
                Item {
                    visible: search.text !== ""
                    x: parent.width - 27; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter
                    Icon { anchors.centerIn: parent; name: Icons.closeX; size: 11; color: Theme.textSecondary }
                    MouseArea { anchors.fill: parent; onClicked: { Files.filter = ""; win.searchAll = false } }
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
            SidebarGlass { anchors.fill: parent; active: win.active; z: -1 }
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
                Head { text: qsTr("Favoritos") }
                Place { icon: "document-open-symbolic"; label: qsTr("Recientes"); on: win.recents; fill: false
                        onHit: { win.recents = true; win.recentList = Quick.recentFiles() } }
                Repeater {
                    model: win.places
                    Place { icon: modelData.icon; label: modelData.name; on: Files.path === Files.placePath(modelData.key) && !Files.inTrash && !win.recents
                            dropPath: Files.placePath(modelData.key)
                            onHit: { win.tagFilter = ""; Files.setTagFilter(""); Files.place(modelData.key) } }
                }
                Head { text: qsTr("Ubicaciones") }
                Place { icon: "computer-symbolic"; label: qsTr("Este equipo"); on: Files.path === "/"; tint: Theme.textSecondary; onHit: Files.open("/") }
                Place { icon: Icons.trash; label: qsTr("Papelera"); on: Files.inTrash; tint: Theme.textSecondary; onHit: Files.openTrash(); isTrash: true }
                Head { text: qsTr("Etiquetas") }
                Repeater {
                    model: ["rojo", "naranja", "amarillo", "verde", "azul", "morado", "gris"]
                    Rectangle {
                        required property string modelData
                        x: 10; width: side.width - 20; height: 26; radius: 7
                        color: win.tagFilter === modelData ? Theme.tileFill : (thov.containsMouse ? Qt.rgba(0.5, 0.5, 0.5, 0.08) : "transparent")
                        Rectangle { x: 13; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: win.tagColors[modelData] }
                        Text { x: 34; anchors.verticalCenter: parent.verticalCenter; text: modelData.charAt(0).toUpperCase() + modelData.slice(1); color: Theme.textPrimary
                               font.family: Theme.fontFamily; font.pixelSize: 13 }
                        MouseArea { id: thov; anchors.fill: parent; hoverEnabled: true
                                    onClicked: { win.tagFilter = win.tagFilter === modelData ? "" : modelData; Files.setTagFilter(win.tagFilter) } }
                    }
                }
            }
            }
        }

        // ---- Contenido ----------------------------------------------------------------------
        Item {
            id: body
            x: win.sideW; width: parent.width - win.sideW; height: parent.height
            // Pestañas (solo con más de una, como en Finder)
            Row {
                id: tabBar
                visible: win.tabs.length > 1
                width: parent.width; height: visible ? 30 : 0
                Repeater {
                    model: win.tabs
                    Rectangle {
                        required property string modelData
                        required property int index
                        width: (body.width - 30) / win.tabs.length; height: 30
                        color: index === win.tab ? "transparent" : Theme.tileFill
                        border.width: index === win.tab ? 0 : 1; border.color: Theme.hairline
                        Text { anchors.centerIn: parent; text: modelData.split("/").pop() || "/"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; width: parent.width - 40; elide: Text.ElideMiddle; horizontalAlignment: Text.AlignHCenter }
                        Text { anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: "×"; color: Theme.textSecondary; font.pixelSize: 14; visible: tabHov.containsMouse
                               MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: win.closeTab(index) } }
                        MouseArea { id: tabHov; anchors.fill: parent; hoverEnabled: true; z: -1; onClicked: win.goTab(index) }
                    }
                }
                // «+» alineado a la derecha: pestaña nueva (como Finder)
                Rectangle {
                    width: 30; height: 30; color: addTab.containsMouse ? Qt.rgba(Theme.textPrimary.r, Theme.textPrimary.g, Theme.textPrimary.b, 0.12) : Theme.tileFill
                    border.width: 1; border.color: Theme.hairline
                    Text { anchors.centerIn: parent; text: "+"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 17 }
                    MouseArea { id: addTab; anchors.fill: parent; hoverEnabled: true; onClicked: win.newTab() }
                }
            }
            // Ámbito de búsqueda
            Row {
                id: scope
                visible: Files.filter !== ""
                y: tabBar.height; x: 12; height: visible ? 32 : 0; spacing: 8
                Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar en:"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Repeater {
                    model: [ { all: true, t: qsTr("Inicio") }, { all: false, t: qsTr("«%1»").arg(Files.path.split("/").pop() || "/") } ]
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: st.implicitWidth + 16; height: 22; radius: 11; color: win.searchAll === modelData.all ? Theme.accent : Theme.tileFill
                        Text { id: st; anchors.centerIn: parent; text: modelData.t; color: win.searchAll === modelData.all ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        MouseArea { anchors.fill: parent; onClicked: { win.searchAll = modelData.all; if (modelData.all) Quick.searchFiles(Files.filter) } }
                    }
                }
            }
            Item {
                id: area
                y: tabBar.height + scope.height; width: parent.width - (win.showPane ? pane.width : 0); height: parent.height - y - (pathRow.visible ? pathRow.height : 0)
                clip: true
                // Al entrar en una carpeta el contenido nuevo llega con un zoom de acercamiento; al volver atrás o subir,
                // con uno de alejamiento (como el Finder). Solo opacidad y escala: barato también sin GPU.
                property string lastPath: Files.path
                Connections {
                    target: Files
                    function onPathChanged() {
                        const deeper = Files.path.indexOf(area.lastPath + "/") === 0
                        area.lastPath = Files.path
                        if (Theme.reduced) return
                        areaZoom.from = deeper ? 0.955 : 1.035; areaZoom.restart()
                    }
                }
                property real z0: 1
                ParallelAnimation {
                    id: areaZoom
                    property real from: 0.955
                    NumberAnimation { target: area; property: "z0"; from: areaZoom.from; to: 1; duration: 260; easing: Theme.springSmooth }
                    NumberAnimation { target: area; property: "opacity"; from: 0.25; to: 1; duration: 200; easing: Theme.springSmooth }
                }
                transform: Scale { origin.x: area.width / 2; origin.y: area.height / 3; xScale: area.z0; yScale: area.z0 }

                // Iconos
                GridView {
                    id: grid
                    OverlayScroll { flick: grid }
                    visible: win.view === "icons" && !win.searchAll && !win.recents
                    anchors.fill: parent; anchors.margins: 10
                    cellWidth: Math.max(104, Math.floor(width / Math.max(1, Math.floor(width / 112)))); cellHeight: 112
                    model: Files; boundsBehavior: Flickable.DragAndOvershootBounds
                    delegate: Item {
                        id: cell
                        required property int index
                        required property string name
                        required property string kind
                        required property var tags
                        required property string filePath
                        width: grid.cellWidth; height: grid.cellHeight
                        readonly property bool isFolder: cell.kind === "carpeta"
                        readonly property string dropPath: isFolder ? cell.filePath : ""
                        // El elemento que se arrastra se queda atenuado en su sitio (como en el Finder)
                        opacity: win.movedPath === cell.filePath ? 0 : win.drag && win.drag.path === cell.filePath ? 0.45 : 1
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 74; height: 66; radius: 7
                                    color: win.dropItem === cell ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) : win.current === cell.index ? Theme.tileFill : "transparent"
                                    border.width: win.dropItem === cell ? 1.5 : 0; border.color: Theme.accent }
                        FileGlyph { visible: cell.kind !== "imagen" || thumb.status !== Image.Ready; kind: cell.kind; path: cell.filePath; anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 70; height: 58 }
                        // Miniatura de las imágenes (como Finder), con borde blanco fino y sombra
                        Rectangle { visible: thumb.status === Image.Ready; anchors.centerIn: thumb; width: thumb.paintedWidth + 4; height: thumb.paintedHeight + 4; color: "white"; radius: 2
                                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.15) }
                        Image { id: thumb; visible: status === Image.Ready; anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 66; height: 56
                                fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize: Qt.size(132, 112)
                                source: cell.kind === "imagen" ? "file://" + cell.filePath : "" }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 72
                            width: Math.min(parent.width - 8, nm.implicitWidth + (cell.tags.length ? 16 : 8)); height: nm.height + 2; radius: 4
                            color: win.current === cell.index ? Theme.accent : "transparent"
                            Row { visible: cell.tags.length > 0; x: 4; anchors.verticalCenter: parent.verticalCenter; spacing: -3
                                  Repeater { model: cell.tags; Rectangle { required property string modelData; width: 9; height: 9; radius: 4.5; color: win.tagColors[modelData] || "gray"; border.width: 1; border.color: Theme.windowBg } } }
                            Text { id: nm; x: cell.tags.length ? 14 : 4; width: Math.min(implicitWidth, grid.cellWidth - 24); text: cell.name; elide: Text.ElideMiddle
                                   color: win.current === cell.index ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        }
                        MouseArea {
                            id: cma
                            anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                            property point press
                            preventStealing: win.drag !== null
                            onPressed: (m) => press = Qt.point(m.x, m.y)
                            onPositionChanged: (m) => {
                                if (!(m.buttons & Qt.LeftButton)) return
                                if (!win.drag && Math.hypot(m.x - press.x, m.y - press.y) > 6) { win.current = cell.index; win.beginDrag(cell.filePath, cell.name, cell.kind, cma, press.x, press.y) }
                                if (win.drag) win.moveDrag(cma, m.x, m.y, m.modifiers)
                            }
                            onReleased: (m) => { if (win.drag) win.dragCopy = (m.modifiers & (Qt.AltModifier | Qt.ControlModifier)) !== 0; win.endDrag() }
                            onCanceled: win.endDrag()
                            onClicked: (m) => { win.current = cell.index; fx.forceActiveFocus(); if (m.button === Qt.RightButton) { const p = mapToItem(fx, m.x, m.y); fx.showMenu(p.x, p.y, true) } }
                            onDoubleClicked: Files.activate(cell.index)
                        }
                    }
                }
                // Lista
                Item {
                    visible: win.view === "list" && !win.searchAll && !win.recents
                    anchors.fill: parent
                    Row {
                        id: hdr; x: 10; width: parent.width - 20; height: 26
                        onWidthChanged: win.hdrW = width
                        Repeater {
                            model: [ { t: qsTr("Nombre"), w: 0.44 }, { t: qsTr("Fecha de modificación"), w: 0.26 }, { t: qsTr("Tamaño"), w: 0.12 }, { t: qsTr("Tipo"), w: 0.18 } ]
                            Text { required property var modelData; width: hdr.width * modelData.w; height: 26; verticalAlignment: Text.AlignVCenter; leftPadding: 8
                                   text: modelData.t; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                        }
                    }
                    Rectangle { y: 26; width: parent.width; height: 1; color: Theme.hairline }
                    ListView {
                        id: list
                        OverlayScroll { flick: list }
                        y: 28; x: 10; width: parent.width - 20; height: parent.height - 28; clip: true
                        model: Files; boundsBehavior: Flickable.DragAndOvershootBounds
                        delegate: Column {
                            id: lr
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
                            width: list.width
                            opacity: win.movedPath === lr.filePath ? 0 : win.drag && win.drag.path === lr.filePath ? 0.45 : 1
                            readonly property color ink: win.current === index ? "white" : Theme.textPrimary
                            Rectangle {
                            width: list.width; height: 24; radius: 5
                            color: win.dropItem === lr ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) : win.current === lr.index ? Theme.accent : (lr.index % 2 ? Theme.tileFill : "transparent")
                            border.width: win.dropItem === lr ? 1.5 : 0; border.color: Theme.accent
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                Item { width: hdr.width * 0.44; height: 24
                                       // Triángulo ▸ de las carpetas: despliega su contenido debajo, sangrado
                                       Text { visible: lr.kind === "carpeta"; x: 2; anchors.verticalCenter: parent.verticalCenter; text: "▸"; font.pixelSize: 11
                                              color: win.current === lr.index ? "white" : Theme.textSecondary; rotation: lr.open ? 90 : 0
                                              Behavior on rotation { NumberAnimation { duration: Theme.d(160); easing: Theme.springSmooth } }
                                              MouseArea { anchors.fill: parent; anchors.margins: -5; z: 2; onClicked: win.toggleExpand(lr.filePath) } }
                                       FileGlyph { x: 16; anchors.verticalCenter: parent.verticalCenter; kind: lr.kind; path: lr.name; width: 18; height: 16 }
                                       Text { x: 40; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60; text: lr.name; elide: Text.ElideMiddle; color: lr.ink; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                       Row { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; spacing: -3
                                             Repeater { model: lr.tags; Rectangle { required property string modelData; width: 9; height: 9; radius: 4.5; color: win.tagColors[modelData] || "gray"; border.width: 1; border.color: Theme.windowBg } } } }
                                Text { width: hdr.width * 0.26; leftPadding: 8; text: lr.modifiedText; color: win.current === lr.index ? "white" : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight }
                                Text { width: hdr.width * 0.12; leftPadding: 8; text: lr.sizeText; color: win.current === lr.index ? "white" : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                Text { width: hdr.width * 0.18; leftPadding: 8; text: lr.mime; color: win.current === lr.index ? "white" : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight }
                            }
                            MouseArea { id: lma; anchors.fill: parent; z: -1; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        property point press
                                        preventStealing: win.drag !== null
                                        onPressed: (m) => press = Qt.point(m.x, m.y)
                                        onPositionChanged: (m) => {
                                            if (!(m.buttons & Qt.LeftButton)) return
                                            if (!win.drag && Math.hypot(m.x - press.x, m.y - press.y) > 6) { win.current = lr.index; win.beginDrag(lr.filePath, lr.name, lr.kind, lma, press.x, press.y) }
                                            if (win.drag) win.moveDrag(lma, m.x, m.y, m.modifiers)
                                        }
                                        onReleased: (m) => { if (win.drag) win.dragCopy = (m.modifiers & (Qt.AltModifier | Qt.ControlModifier)) !== 0; win.endDrag() }
                                        onCanceled: win.endDrag()
                                        onClicked: (m) => { win.current = lr.index; fx.forceActiveFocus(); if (m.button === Qt.RightButton) { const p = mapToItem(fx, m.x, m.y); fx.showMenu(p.x, p.y, true) } }
                                        onDoubleClicked: Files.activate(lr.index) }
                            }
                            Loader {
                                active: lr.open
                                visible: active
                                sourceComponent: Component { FilesTreeRows { host: win; path: lr.filePath; rowWidth: list.width } }
                            }
                        }
                    }
                }
                // Columnas como el Finder: todas las carpetas de la ruta + la actual + vista previa; al entrar en una
                // carpeta la vista se desliza suavemente hasta la columna nueva (antes, como mucho 3 y de golpe)
                Flickable {
                    id: colFlick
                    visible: win.view === "columns" && !win.searchAll && !win.recents
                    anchors.fill: parent
                    clip: true
                    contentWidth: colRow.width; contentHeight: height
                    flickableDirection: Flickable.HorizontalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    function toEnd() { colScroll.to = Math.max(0, contentWidth - width); colScroll.restart() }
                    onContentWidthChanged: toEnd()
                    onWidthChanged: contentX = Math.max(0, contentWidth - width)
                    NumberAnimation { id: colScroll; target: colFlick; property: "contentX"; duration: Theme.d(260); easing: Theme.springSmooth }
                Row {
                    id: colRow
                    height: colFlick.height
                    readonly property var anc: Files.crumbs.slice(Math.max(0, Files.crumbs.length - 12), Files.crumbs.length - 1)
                    Repeater {
                        model: colRow.anc
                        Rectangle {
                            id: colItem
                            required property var modelData
                            required property int index
                            width: 210; height: parent.height; color: "transparent"
                            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
                            FileModel { id: cm; Component.onCompleted: open(colItem.modelData.path) }
                            ListView {
                                anchors.fill: parent; anchors.margins: 4; clip: true; model: cm
                                delegate: Rectangle {
                                    required property string name
                                    required property string filePath
                                    required property string kind
                                    required property bool isDir
                                    readonly property bool onPath: (Files.path + "/").indexOf(filePath + "/") === 0
                                    width: ListView.view.width; height: 22; radius: 5; color: onPath ? Theme.tileFill : "transparent"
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
                        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
                        ListView {
                            anchors.fill: parent; anchors.margins: 4; clip: true; model: Files
                            delegate: Rectangle {
                                required property int index
                                required property string name
                                required property string kind
                                required property bool isDir
                                width: ListView.view.width; height: 22; radius: 5; color: win.current === index ? Theme.accent : "transparent"
                                FileGlyph { x: 4; anchors.verticalCenter: parent.verticalCenter; kind: parent.kind; path: parent.name; width: 16; height: 14 }
                                Text { x: 26; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 44; text: parent.name; elide: Text.ElideMiddle; color: win.current === parent.index ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                Text { visible: parent.isDir; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: "›"; color: Theme.textSecondary; font.pixelSize: 14 }
                                MouseArea { anchors.fill: parent; onClicked: { win.current = parent.index; fx.forceActiveFocus() } onDoubleClicked: Files.activate(parent.index) }
                            }
                        }
                    }
                    Item {
                        width: Math.max(260, colFlick.width - 230 - colRow.anc.length * 210); height: parent.height
                        Preview { anchors.fill: parent; anchors.margins: 16; info: win.sel }
                    }
                }
                }
                // Galería: vista previa grande y tira de miniaturas
                Item {
                    visible: win.view === "gallery" && !win.searchAll && !win.recents
                    anchors.fill: parent
                    // Al cambiar de archivo, la vista previa entra con un fundido y un leve desplazamiento en el sentido del avance
                    Preview {
                        id: galPrev
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: strip.top; anchors.margins: 16; info: win.sel; big: true
                        property int last: -1
                        property real dx: 0
                        transform: Translate { x: galPrev.dx }
                        Connections {
                            target: win
                            function onCurrentChanged() {
                                if (win.view !== "gallery" || Theme.reduced) return
                                galPrev.dx = (win.current >= galPrev.last ? 18 : -18); galPrev.last = win.current
                                galIn.restart()
                            }
                        }
                        ParallelAnimation {
                            id: galIn
                            NumberAnimation { target: galPrev; property: "opacity"; from: 0.35; to: 1; duration: 220; easing: Theme.springSmooth }
                            NumberAnimation { target: galPrev; property: "dx"; to: 0; duration: 260; easing: Theme.springSmooth }
                        }
                    }
                    // Tira de miniaturas: la seleccionada se centra deslizándose y crece un poco, con anillo de resalte
                    ListView {
                        id: strip
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 8; x: 10; width: parent.width - 20; height: 88
                        orientation: ListView.Horizontal; spacing: 8; clip: true; model: Files
                        currentIndex: win.current
                        preferredHighlightBegin: width / 2 - 38; preferredHighlightEnd: width / 2 + 38
                        highlightRangeMode: ListView.ApplyRange; highlightMoveDuration: Theme.d(280); highlightFollowsCurrentItem: true
                        delegate: Rectangle {
                            required property int index
                            required property string kind
                            required property string filePath
                            readonly property bool on: win.current === index
                            y: 8; width: 72; height: 72; radius: 8; color: Theme.tileFill
                            scale: on ? 1.1 : 1
                            Behavior on scale { NumberAnimation { duration: Theme.d(180); easing: Theme.springSmooth } }
                            border.width: on ? 2.5 : 0; border.color: Theme.accent
                            Image { anchors.fill: parent; anchors.margins: 4; visible: parent.kind === "imagen"; source: visible ? "file://" + parent.filePath : ""
                                    sourceSize: Qt.size(128, 128); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                            FileGlyph { anchors.centerIn: parent; visible: parent.kind !== "imagen"; kind: parent.kind; path: parent.filePath; width: 48; height: 40 }
                            MouseArea { anchors.fill: parent; onClicked: { win.current = parent.index; fx.forceActiveFocus() } onDoubleClicked: Files.activate(parent.index) }
                        }
                    }
                }
                // Resultados de búsqueda en toda la carpeta personal
                // Recientes como en macOS: iconos agrupados por fecha (Hoy, Ayer, Últimos 7 días…)
                Flickable {
                    id: recentView
                    OverlayScroll { flick: recentView }
                    visible: win.recents && !win.searchAll
                    anchors.fill: parent; anchors.margins: 14; clip: true
                    contentHeight: recentCol.height; boundsBehavior: Flickable.DragAndOvershootBounds
                    readonly property var groups: {
                        const g = []
                        for (const r of win.recentList) { if (!g.length || g[g.length - 1].t !== r.group) g.push({ t: r.group, items: [] }); g[g.length - 1].items.push(r) }
                        return g
                    }
                    Column {
                        id: recentCol; width: recentView.width; spacing: 6
                        Text { visible: win.recentList.length === 0; topPadding: 40; width: parent.width; horizontalAlignment: Text.AlignHCenter
                               text: qsTr("No hay archivos recientes"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 15 }
                        Repeater {
                            model: recentView.groups
                            Column {
                                required property var modelData
                                width: recentCol.width; spacing: 4
                                Text { text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold; topPadding: 6 }
                                Rectangle { width: parent.width; height: 1; color: Theme.separator }
                                Flow {
                                    width: parent.width; spacing: 4
                                    Repeater {
                                        model: modelData.items
                                        Rectangle {
                                            required property var modelData
                                            width: 104; height: 108; radius: 8
                                            color: rma.containsMouse ? Theme.tileFill : "transparent"
                                            readonly property bool audio: /\.(mp3|ogg|oga|opus|flac|wav|m4a|aac)$/i.test(modelData.name)
                                            FileGlyph { visible: parent.modelData.kind !== "imagen" && !parent.audio; anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 60; height: 60; scale: 0.8; kind: parent.modelData.kind || "texto"; path: parent.modelData.name || "" }
                                            Image { visible: parent.audio; anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 54; height: 54; sourceSize: Qt.size(108, 108)
                                                    source: visible ? "qrc:/BCShell/apps/multimedia-audio-player.svg" : "" }
                                            // Imágenes: miniatura real con borde blanco, como en Finder
                                            Rectangle {
                                                visible: parent.modelData.kind === "imagen"; anchors.horizontalCenter: parent.horizontalCenter; y: 8
                                                width: thumb.paintedWidth + 6; height: thumb.paintedHeight + 6; color: "white"; radius: 2
                                                Image { id: thumb; anchors.centerIn: parent; width: 58; height: 46; fillMode: Image.PreserveAspectFit; asynchronous: true
                                                        sourceSize: Qt.size(116, 92); source: parent.visible ? "file://" + parent.parent.modelData.path : "" }
                                            }
                                            Text { x: 4; y: 66; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; maximumLineCount: 2; wrapMode: Text.Wrap
                                                   elide: Text.ElideMiddle; text: parent.modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                            MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true
                                                        onDoubleClicked: parent.modelData.dir ? Files.open(parent.modelData.path) : Quick.open(parent.modelData.path) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                ListView {
                    visible: win.searchAll
                    anchors.fill: parent; anchors.margins: 10; clip: true
                    model: Quick.fileResults
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: ListView.view.width; height: 28; radius: 5; color: rh.containsMouse ? Theme.tileFill : "transparent"
                        Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; name: modelData.dir ? "folder-symbolic" : "document-open-symbolic"; size: 14; color: Theme.textSecondary }
                        Text { x: 30; anchors.verticalCenter: parent.verticalCenter; text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; width: parent.width * 0.5; elide: Text.ElideMiddle }
                        Text { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: modelData.parent; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; width: parent.width * 0.4; horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft }
                        MouseArea { id: rh; anchors.fill: parent; hoverEnabled: true; onDoubleClicked: modelData.dir ? Files.open(modelData.path) : Quick.open(modelData.path) }
                    }
                }
                Column {
                    visible: Files.count === 0 && !win.searchAll && !win.recents
                    anchors.centerIn: parent; spacing: 6
                    Text { anchors.horizontalCenter: parent.horizontalCenter
                           text: !Files.available ? qsTr("La carpeta no existe o no se puede leer") : (Files.filter !== "" || win.tagFilter !== "" ? qsTr("Sin resultados") : qsTr("Carpeta vacía"))
                           color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 15 }
                }
                MouseArea {
                    z: -1; anchors.fill: parent; acceptedButtons: Qt.RightButton | Qt.LeftButton
                    onClicked: (m) => { win.current = -1; fx.forceActiveFocus(); if (m.button === Qt.RightButton) { const p = mapToItem(fx, m.x, m.y); fx.showMenu(p.x, p.y, false) } }
                }
            }
            Rectangle {
                id: pane
                visible: win.showPane
                x: area.width; y: area.y; width: Math.min(300, Math.max(220, body.width * 0.3)); height: area.height
                color: "transparent"
                Rectangle { width: 1; height: parent.height; color: Theme.hairline }
                Preview { anchors.fill: parent; anchors.margins: 16; anchors.leftMargin: 17; info: win.sel }
            }
            // Barra de ruta
            Rectangle {
                id: pathRow
                visible: win.pathBar
                anchors.bottom: parent.bottom; width: parent.width; height: 26; color: "transparent"
                Rectangle { width: parent.width; height: 1; color: Theme.hairline }
                Row {
                    id: crumbRow
                    x: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                    Text { visible: win.recents; text: qsTr("Recientes"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
                    Icon { visible: Files.inTrash; name: Icons.trash; size: 12; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    Text { visible: Files.inTrash; text: qsTr("Papelera"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
                    Repeater {
                        model: win.recents || Files.inTrash ? [] : Files.crumbs
                        Row {
                            id: crumb
                            required property var modelData
                            required property int index
                            readonly property string dropPath: modelData.path
                            spacing: 4
                            Text { visible: index > 0; text: "›"; color: Theme.textSecondary; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                            Icon { name: "folder-symbolic"; size: 12; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: modelData.home ? qsTr("Inicio") : modelData.name; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter
                                   Rectangle { z: -1; anchors.fill: parent; anchors.margins: -3; anchors.leftMargin: -22; radius: 4
                                               visible: win.dropItem === crumb; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) }
                                   MouseArea { anchors.fill: parent; onClicked: Files.open(modelData.path) } }
                        }
                    }
                }
                // Barra de estado del Finder: elementos (o selección) y espacio disponible del volumen
                Text {
                    visible: !win.recents && crumbRow.width < parent.width - implicitWidth - 30
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    readonly property string free: Files.count >= 0 && Files.path !== "" ? Files.freeSpace() : ""
                    text: (win.current >= 0 ? qsTr("1 de %1 seleccionado").arg(Files.count) : Files.count === 1 ? qsTr("1 elemento") : qsTr("%1 elementos").arg(Files.count))
                          + (free !== "" ? qsTr(", %1 disponibles").arg(free) : "")
                    color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11
                }
            }
        }


        // ---- Arrastrar: destino bajo el puntero, icono que sigue al puntero y vuelo al soltar ----------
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
            return ok(it) ? { item: it, path: it.dropPath, trash: false } : null
        }
        function flyTo(t) {
            const c = t.mapToItem(fx, t.width / 2, t.dropPath === undefined || t.height > 60 ? 36 : t.height / 2)
            fly.tx = c.x; fly.ty = c.y; fly.target = t
            fly.start()
        }
        function flyBack() { back.start() }
        function finishDrop() {
            const d = win.drag
            bump.src = d.path; bump.dir = win.dropPath; bump.copy = win.dragCopy; bump.trash = win.dropTrash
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
            FileGlyph { anchors.fill: parent; visible: !win.drag || win.drag.kind !== "imagen" || pthumb.status !== Image.Ready
                        kind: win.drag ? win.drag.kind : ""; path: win.drag ? win.drag.path : "" }
            Image { id: pthumb; anchors.fill: parent; anchors.margins: 3; fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize: Qt.size(128, 112)
                    source: win.drag && win.drag.kind === "imagen" ? "file://" + win.drag.path : "" }
            opacity: 0.85
            Rectangle {   // nombre bajo el icono, como en el Finder
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height + 2
                width: Math.min(150, pn.implicitWidth + 10); height: pn.implicitHeight + 2; radius: 4; color: Theme.accent
                Text { id: pn; anchors.centerIn: parent; width: Math.min(implicitWidth, 140); elide: Text.ElideMiddle; text: win.drag ? win.drag.name : ""
                       color: "white"; font.family: Theme.fontFamily; font.pixelSize: 11 }
            }
            // Insignia de copia (⌥): círculo verde con «+» arriba a la derecha
            Rectangle {
                x: parent.width - 14; y: -6; width: 20; height: 20; radius: 10
                color: "#30D158"; border.width: 1.5; border.color: "white"
                scale: win.dragCopy && !win.dropTrash ? 1 : 0
                Behavior on scale { NumberAnimation { duration: Theme.d(140); easing: Theme.springSnappy } }
                Rectangle { anchors.centerIn: parent; width: 10; height: 2; radius: 1; color: "white" }
                Rectangle { anchors.centerIn: parent; width: 2; height: 10; radius: 1; color: "white" }
            }
        }
        ParallelAnimation {
            id: fly
            property real tx; property real ty; property Item target
            NumberAnimation { target: proxy; property: "x"; to: fly.tx - 32; duration: Theme.d(240); easing.type: Easing.InOutCubic }
            NumberAnimation { target: proxy; property: "y"; to: fly.ty - 30; duration: Theme.d(240); easing.type: Easing.InOutCubic }
            NumberAnimation { target: proxy; property: "scale"; to: 0.2; duration: Theme.d(240); easing.type: Easing.InCubic }
            NumberAnimation { target: proxy; property: "opacity"; to: 0; duration: Theme.d(240); easing.type: Easing.InQuad }
            onFinished: { fx.finishDrop(); proxy.x = Qt.binding(() => win.dragPos.x - 32); proxy.y = Qt.binding(() => win.dragPos.y - 30) }
        }
        ParallelAnimation {
            id: back
            NumberAnimation { target: proxy; property: "x"; to: win.drag ? win.drag.from.x - 32 : 0; duration: Theme.d(280); easing: Theme.springSmooth }
            NumberAnimation { target: proxy; property: "y"; to: win.drag ? win.drag.from.y - 30 : 0; duration: Theme.d(280); easing: Theme.springSmooth }
            NumberAnimation { target: proxy; property: "opacity"; to: 0.2; duration: Theme.d(280) }
            onFinished: { win.drag = null; win.dropItem = null; win.dragCopy = false; proxy.opacity = 0.85
                          proxy.x = Qt.binding(() => win.dragPos.x - 32); proxy.y = Qt.binding(() => win.dragPos.y - 30) }
        }
        // El destino rebota al recibir el archivo
        // (el archivo se mueve al terminar: al recargar la carpeta se rehacen las celdas y se cortaría el rebote)
        SequentialAnimation {
            id: bump
            property Item target
            property string src; property string dir; property bool copy; property bool trash
            onFinished: {
                if (bump.trash) Files.trashFile(bump.src); else Files.transfer(bump.src, bump.dir, bump.copy)
                win.movedPath = ""
            }
            NumberAnimation { target: bump.target; property: "scale"; to: 1.12; duration: Theme.d(110); easing: Theme.springSmooth }
            NumberAnimation { target: bump.target; property: "scale"; to: 1; duration: Theme.d(260); easing: Theme.springSnappy }
        }

        // Progreso de vaciar la Papelera
        WorkProgress { z: 80; width: 300; height: 64; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 40 }

        // ---- Vista rápida (Espacio) -----------------------------------------------------------
        Item {
            id: ql
            property bool open: false
            anchors.fill: parent; z: 70
            visible: opacity > 0
            opacity: open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durQuickLook * 0.6) } }
            // Zoom de expansión desde el icono del archivo (como macOS); si no está a la vista, desde el centro
            property point from: Qt.point(width / 2, height / 2)
            function originOf() {
                let it = null
                if (win.current >= 0 && grid.visible) it = grid.itemAtIndex(win.current)
                else if (win.current >= 0 && list.visible) it = list.itemAtIndex(win.current)
                if (!it) return Qt.point(width / 2, height / 2)
                return it.mapToItem(ql, it.width / 2, Math.min(it.height / 2, 36))
            }
            onOpenChanged: if (open) from = originOf()
            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.25) }
            MouseArea { anchors.fill: parent; onClicked: ql.open = false }
            Rectangle {
                id: qlCard
                anchors.centerIn: parent; width: parent.width * 0.72; height: parent.height * 0.82; radius: Theme.windowRadius
                color: Theme.popupFill; border.width: 1; border.color: Theme.hairline
                property real t: ql.open ? 1 : 0
                Behavior on t { NumberAnimation { duration: Theme.d(Theme.durQuickLook * 1.4); easing: Theme.springSmooth } }
                scale: 0.08 + 0.92 * t
                transform: Translate { x: (ql.from.x - ql.width / 2) * (1 - qlCard.t); y: (ql.from.y - ql.height / 2) * (1 - qlCard.t) }
                MouseArea { anchors.fill: parent }
                Text { x: 16; y: 12; text: win.sel ? win.sel.name : ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold; width: parent.width - 120; elide: Text.ElideMiddle }
                Rectangle { anchors.right: parent.right; anchors.rightMargin: 12; y: 8; width: 84; height: 24; radius: 12; color: Theme.tileFill
                            Text { anchors.centerIn: parent; text: qsTr("Abrir con…"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                            MouseArea { anchors.fill: parent; onClicked: { ql.open = false; Files.activate(win.current) } } }
                Preview { x: 16; y: 44; width: parent.width - 32; height: parent.height - 60; info: ql.open ? win.sel : null; big: true }
            }
        }

        // ---- Etiquetas: popover con flecha hacia el botón de la barra (como el del Finder) ------------
        Popover {
            id: tagMenu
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
                            Behavior on scale { NumberAnimation { duration: Theme.dur(120); easing: Theme.springSmooth } }
                            MouseArea { id: tgm; anchors.fill: parent; hoverEnabled: true
                                        onContainsMouseChanged: tagMenu.hover = containsMouse ? parent.modelData : (tagMenu.hover === parent.modelData ? "" : tagMenu.hover)
                                        onClicked: { Files.setTag(win.current, parent.modelData); tagMenu.hide() } }
                        }
                    }
                    // Quitar etiquetas
                    Rectangle {
                        width: 22; height: 22; radius: 11; color: "transparent"; border.width: 1.5; border.color: Theme.textSecondary
                        Icon { anchors.centerIn: parent; name: Icons.closeX; size: 10; color: Theme.textSecondary }
                        MouseArea { anchors.fill: parent; hoverEnabled: true
                                    onContainsMouseChanged: tagMenu.hover = containsMouse ? "-" : ""
                                    onClicked: { Files.setTag(win.current, ""); tagMenu.hide() } }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tagMenu.hover === "" ? qsTr("Etiquetar") : tagMenu.hover === "-" ? qsTr("Quitar etiquetas") : qsTr("Añadir la etiqueta «%1»").arg(tagMenu.hover.charAt(0).toUpperCase() + tagMenu.hover.slice(1))
                    color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
                }
            }
        }

        // ---- Operaciones: menú contextual, nombre y teclado -----------------------------------
        property bool ctxOnItem: false
        property string nameMode: ""   // "new" | "rename"
        Connections {
            target: AppActions
            function onActionInvoked(a) {
                if (a === "newFolder") fx.openName("new")
                else if (a === "open") Files.activate(win.current)
                else if (a === "rename" && win.current >= 0 && !Files.inTrash) fx.openName("rename")
                else if (a === "trash" && win.current >= 0 && !Files.inTrash) { if (Files.trashAt(win.current)) Sounds.play("trash") }
                else if (a === "emptyTrash") { if (Files.emptyTrash()) Sounds.play("trash") }
                else if (a === "newTab") win.newTab()
                else if (a === "quickLook") ql.open = win.current >= 0
                else if (a === "back") Files.back()
                else if (a === "forward") Files.forward()
                else if (a === "up") Files.up()
                else if (a === "togglePath") win.pathBar = !win.pathBar
                else if (a === "togglePreview") win.previewPane = !win.previewPane
                else if (a === "toggleSidebar") win.sidebar = !win.sidebar
                else if (a.indexOf("view-") === 0) win.view = a.substring(5)
                else if (a.indexOf("tag:") === 0) { if (win.current >= 0) Files.setTag(win.current, a.substring(4)) }
                else if (a.indexOf("go-") === 0) { const k = a.substring(3); k === "trash" ? Files.openTrash() : Files.place(k) }
            }
        }
        Shortcut { sequence: "Ctrl+Shift+N"; onActivated: fx.openName("new") }
        Shortcut { sequence: "Ctrl+T"; onActivated: win.newTab() }
        Shortcut { sequence: "Ctrl+1"; onActivated: win.view = "icons" }
        Shortcut { sequence: "Ctrl+2"; onActivated: win.view = "list" }
        Shortcut { sequence: "Ctrl+3"; onActivated: win.view = "columns" }
        Shortcut { sequence: "Ctrl+4"; onActivated: win.view = "gallery" }
        Shortcut { sequence: "Ctrl+Shift+P"; onActivated: win.previewPane = !win.previewPane }
        Shortcut { sequence: "Ctrl+F"; onActivated: search.forceActiveFocus() }
        Shortcut { sequence: "Ctrl+Up"; onActivated: Files.up() }
        Keys.onDeletePressed: if (win.current >= 0 && !Files.inTrash) { if (Files.trashAt(win.current)) Sounds.play("trash") }
        Keys.onSpacePressed: ql.open = !ql.open && win.current >= 0
        Keys.onEscapePressed: { ql.open = false; tagMenu.open = false }
        Keys.onReturnPressed: if (win.current >= 0) Files.activate(win.current)
        Keys.onRightPressed: win.current = Math.min(Files.count - 1, win.current + 1)
        Keys.onLeftPressed: win.current = Math.max(0, win.current - 1)
        Keys.onPressed: (e) => { if (e.key === Qt.Key_F2 && win.current >= 0 && !Files.inTrash) { openName("rename"); e.accepted = true } }
        Connections { target: Files; function onOperationFailed(m) { Notifications.push(qsTr("Archivos"), qsTr("No se pudo completar la operación"), m, "", 4000) } }

        function showMenu(x, y, onItem) {
            ctxOnItem = onItem
            ctx.x = Math.min(x, fx.width - ctx.width - 6)
            ctx.y = Math.min(y, fx.height - ctx.height - 6)
            ctx.open = true
        }
        function openName(mode) {
            nameMode = mode
            nameInput.text = mode === "rename" ? Files.nameAt(win.current) : qsTr("carpeta sin título")
            nameDialog.open = true
            nameInput.forceActiveFocus()
            nameInput.selectAll()
        }
        function acceptName() {
            if (nameMode === "new") Files.newFolder(nameInput.text)
            else Files.renameAt(win.current, nameInput.text)
            nameDialog.open = false
            fx.forceActiveFocus()
        }

        Item {
            id: ctx
            property bool open: false
            z: 50
            width: 230
            height: ctxCol.height + 12
            visible: opacity > 0
            opacity: open ? 1 : 0
            scale: open ? 1 : 0.95
            transformOrigin: Item.TopLeft
            Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durMenuOpen) } }
            Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durMenuOpen); easing: Theme.springSmooth } }
            Rectangle { anchors.fill: parent; radius: Theme.menuRadius; color: Theme.popupFill; border.width: 1; border.color: Theme.hairline }
            Column {
                id: ctxCol
                x: 5; y: 6; width: parent.width - 10
                Repeater {
                    model: {
                        if (Files.inTrash) return fx.ctxOnItem
                            ? [{ id: "restore", t: qsTr("Restaurar") }, { id: "delete", t: qsTr("Eliminar inmediatamente…") }, { sep: true }, { id: "empty", t: qsTr("Vaciar papelera") }]
                            : [{ id: "empty", t: qsTr("Vaciar papelera") }]
                        return fx.ctxOnItem
                            ? [{ id: "open", t: qsTr("Abrir") }, { id: "ql", t: qsTr("Vista rápida") }, { sep: true }, { id: "rename", t: qsTr("Renombrar") },
                               { id: "tab", t: qsTr("Abrir en una pestaña nueva") }, { sep: true }, { id: "tags", t: qsTr("Etiquetas…") }, { sep: true },
                               { id: "trash", t: qsTr("Mover a la papelera") }]
                            : [{ id: "new", t: qsTr("Nueva carpeta") }, { sep: true }, { id: "icons", t: qsTr("Como iconos") }, { id: "list", t: qsTr("Como lista") },
                               { id: "columns", t: qsTr("Como columnas") }, { id: "gallery", t: qsTr("Como galería") },
                               { sep: true }, { id: "preview", t: win.previewPane ? qsTr("Ocultar vista previa") : qsTr("Mostrar vista previa") }]
                    }
                    Item {
                        required property var modelData
                        width: ctxCol.width; height: modelData.sep ? 9 : 24
                        Rectangle { visible: !!modelData.sep; anchors.verticalCenter: parent.verticalCenter; x: 8; width: parent.width - 16; height: 1; color: Theme.hairline }
                        Rectangle {
                            visible: !modelData.sep; anchors.fill: parent; radius: 5
                            color: cm2.containsMouse ? Theme.accent : "transparent"
                            Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: modelData.t || ""; color: cm2.containsMouse ? "white" : Theme.textPrimary
                                   font.family: Theme.fontFamily; font.pixelSize: 13 }
                            MouseArea {
                                id: cm2; anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    ctx.open = false
                                    const a = modelData.id
                                    if (a === "open") Files.activate(win.current)
                                    else if (a === "ql") ql.open = true
                                    else if (a === "rename") fx.openName("rename")
                                    else if (a === "tab") { const i = win.sel; win.newTab(); if (i && i.isDir) Files.open(i.path) }
                                    else if (a === "tags") tagMenu.open = true
                                    else if (a === "trash") { if (Files.trashAt(win.current)) Sounds.play("trash") }
                                    else if (a === "new") fx.openName("new")
                                    else if (a === "restore") Files.restoreAt(win.current)
                                    else if (a === "delete") Files.deleteAt(win.current)
                                    else if (a === "empty") { if (Files.emptyTrash()) Sounds.play("trash") }
                                    else if (a === "preview") win.previewPane = !win.previewPane
                                    else win.view = a
                                }
                            }
                        }
                    }
                }
            }
        }
        MouseArea { anchors.fill: parent; z: 40; enabled: ctx.open; onClicked: ctx.open = false }

        // Hoja (sheet) para el nombre: baja desde la barra de herramientas, como en macOS
        Item {
            id: nameDialog
            property bool open: false
            anchors.fill: parent
            z: 60
            visible: opacity > 0
            opacity: open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durSheet * 0.6) } }
            SheetScrim { anchors.fill: parent; anchors.topMargin: -win.titlebarHeight; level: 0.4 }
            MouseArea { anchors.fill: parent; onClicked: { nameDialog.open = false; fx.forceActiveFocus() } }
            Rectangle {
                width: 380; height: 152; radius: 16; anchors.horizontalCenter: parent.horizontalCenter
                y: nameDialog.open ? 20 : -40
                Behavior on y { NumberAnimation { duration: Theme.d(Theme.durSheet); easing: Theme.springSmooth } }
                color: Theme.popupFill; border.width: 1; border.color: Theme.hairline
                MouseArea { anchors.fill: parent }
                Text { x: 20; y: 20; text: fx.nameMode === "new" ? qsTr("Nueva carpeta") : qsTr("Cambiar nombre")
                       color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold }
                Rectangle {
                    x: 20; y: 50; width: parent.width - 40; height: 30; radius: 7; color: Theme.tileFill
                    border.width: 2; border.color: Theme.accent
                    TextInput {
                        cursorDelegate: TextCursor {}
                        id: nameInput
                        anchors.fill: parent; anchors.margins: 7
                        color: Theme.textPrimary; selectionColor: Theme.textSelection
                        font.family: Theme.fontFamily; font.pixelSize: 13
                        onAccepted: fx.acceptName()
                        Keys.onEscapePressed: { nameDialog.open = false; fx.forceActiveFocus() }
                    }
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 20; spacing: 8
                    Rectangle { width: 92; height: 28; radius: 14; color: Theme.tileFill
                        Text { anchors.centerIn: parent; text: qsTr("Cancelar"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                        MouseArea { anchors.fill: parent; onClicked: { nameDialog.open = false; fx.forceActiveFocus() } } }
                    Rectangle { width: 92; height: 28; radius: 14; color: Theme.accent
                        Text { anchors.centerIn: parent; text: qsTr("Aceptar"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; onClicked: fx.acceptName() } }
                }
            }
        }
    }
}
