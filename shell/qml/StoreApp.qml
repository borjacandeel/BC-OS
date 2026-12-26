import QtQuick
import QtQuick.Window
import BCShell

// BC Tienda: buscar, instalar y quitar software con pacman.
AppWindow {
    id: win
    sidebarWidth: 220
    width: 980
    height: 640
    titlebarHeight: 52
    title: qsTr("Tienda")
    titlebarContent: [ Item {} ]   // como App Store: sin título centrado

    property int mode: 0            // 0 buscar, 1 instaladas
    property string password: ""    // solo en memoria, mientras la ventana está abierta
    property var pending: null      // { action, name }

    function reload() { if (section !== "discover" && section !== "updates") go(section) }
    function ask(action, name) {
        pending = { action: action, name: name }
        if (Store.flathub || Store.passwordless || password !== "") run()
        else { pw.text = ""; pwDialog.open = true; pw.input.forceActiveFocus() }
    }
    function run() {
        const p = pending
        pending = null
        working = true
        if (p.action === "install") Store.install(p.name, password)
        else if (p.action === "remove") Store.remove(p.name, password)
        else Store.updateAll(password)
    }
    Component.onCompleted: if (AppConfig.openArg === "updates") { section = drawn = "updates" }
    // Acciones de los menús globales (Archivo ▸ Buscar, Visualización ▸ …, Tienda ▸ Actualizar)
    Connections {
        target: AppActions
        function onOpenAsked(o) { if (o === "updates") win.go("updates") }
        function onActionInvoked(a) {
            if (a === "search") field.forceActiveFocus()
            else if (a === "modeSearch") win.go("discover")
            else if (a === "modeInstalled") win.go("installed")
            else if (a === "update") { win.go("updates"); win.ask("update", "") }
            else if (a === "close") win.closeRequested()
        }
    }
    Connections {
        target: Store
        function onBusyChanged() { if (!Store.busy) { win.working = false; Qt.callLater(win.settled) } }
        function onStampChanged() { live.restart() }
        function onFinished(ok, action) {
            if (!ok) win.password = ""
            win.reload()
            Notifications.push(qsTr("Tienda"), ok ? qsTr("Operación completada") : qsTr("La operación ha fallado"), "", "", 3500)
        }
    }

    // ---- Interfaz tipo App Store (Golden Gate): barra lateral de borde a borde + contenido ----------
    property string section: "discover"     // discover | cat:<clave> | installed | updates | search
    // Lo que se ve: cambia cuando la página anterior ya se ha apagado
    property string drawn: "discover"
    property string asked: ""               // lo buscado (el título no cambia mientras se escribe otra cosa)
    property bool loading: false            // esperando la lista de una página recién abierta
    property bool working: false            // instalando, quitando o actualizando (leer la lista también ocupa la Tienda)
    readonly property bool listed: drawn !== "discover" && drawn !== "updates"
    readonly property var order: ["search", "discover"].concat(categories.map(c => "cat:" + c.k), ["installed", "updates"])
    Swap { id: pageSw; target: page; vertical: true; shift: 14; onSwap: { win.drawn = win.section; list.contentY = list.originY; win.load(true) } }
    Timer { id: live; interval: 600 }       // tras instalar o quitar: los botones cambian con un fundido (al desplazar la lista, no)
    function settled() { if (!Store.busy) loading = false }
    readonly property var featured: [
        { id: "firefox", name: "Firefox", desc: qsTr("Navegador web rápido y privado"), c: "#FF7139" },
        { id: "libreoffice-fresh", icon: "libreoffice-main", name: "LibreOffice", desc: qsTr("Documentos, hojas de cálculo y presentaciones"), c: "#18A303" },
        { id: "gimp", name: "GIMP", desc: qsTr("Edición de imágenes profesional"), c: "#5C5543" },
        { id: "inkscape", name: "Inkscape", desc: qsTr("Dibujo vectorial"), c: "#000000" },
        { id: "vlc", name: "VLC", desc: qsTr("Reproduce cualquier vídeo y música"), c: "#FF8800" },
        { id: "thunderbird", name: "Thunderbird", desc: qsTr("Correo, calendario y contactos"), c: Theme.blue },
        { id: "krita", name: "Krita", desc: qsTr("Pintura digital"), c: "#3BABFF" },
        { id: "kdenlive", icon: "kdenlive", name: "Kdenlive", desc: qsTr("Edición de vídeo"), c: "#1D99F3" },
        { id: "audacity", icon: "audacity", name: "Audacity", desc: qsTr("Graba y edita audio"), c: "#0000CC" }
    ]
    readonly property var categories: [
        { k: "office", t: qsTr("Productividad"), q: "office", i: "x-office-document" },
        { k: "graphics", t: qsTr("Creatividad"), q: "graphics", i: "image-x-generic" },
        { k: "dev", t: qsTr("Desarrollo"), q: "editor", i: "text-x-script" },
        { k: "games", t: qsTr("Juegos"), q: "game", i: "multimedia-photo-viewer" },
        { k: "audio", t: qsTr("Música y audio"), q: "audio player", i: "audio-x-generic" },
        { k: "utils", t: qsTr("Utilidades"), q: "utility", i: "accessories-calculator" }
    ]
    function go(s) {
        const from = order.indexOf(section), same = s === section && (s !== "search" || field.text === asked)
        section = s
        if (same) { if (!pageSw.leaving) load(false) }
        else pageSw.run(Math.sign(order.indexOf(s) - from))
    }
    function load(fresh) {
        if (!listed) { loading = false; return }
        if (fresh) loading = true
        if (drawn === "installed") Store.listInstalled()
        else if (drawn === "search") { asked = field.text; Store.search(asked) }
        else Store.search(categories.find(x => "cat:" + x.k === drawn).q)
        if (!Store.busy) loading = false
    }

    Rectangle {
        id: side
        y: -win.titlebarHeight; width: 220; height: parent.height + win.titlebarHeight
        color: Theme.gg ? "transparent" : Theme.sidebarFill
        SidebarGlass { anchors.fill: parent; active: win.active; z: -1 }
        Rectangle { visible: !Theme.gg; anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
        // En una ventana baja las secciones se desplazan (antes quedaban fuera, sin forma de llegar a ellas)
        Flickable {
            id: sideFlick
            OverlayScroll { flick: sideFlick }
            y: win.titlebarHeight; width: parent.width; height: parent.height - y - (Store.flatpakAvailable ? 52 : Theme.radiusWindow * 0.6); topMargin: 6
            contentHeight: sideCol.height; clip: true; boundsBehavior: contentHeight > height ? Flickable.DragAndOvershootBounds : Flickable.StopAtBounds
        Column {
            id: sideCol
            x: 10; width: parent.width - 20; spacing: 2
            Rectangle {
                opacity: Theme.edge(sideFlick, y, height)
                width: parent.width; height: 28; radius: 14; color: Theme.tileFill
                Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                FieldInset { radius: parent.radius; focused: field.activeFocus }   // hundido y anillo de foco, como macOS
                TextInput {
                    cursorDelegate: TextCursor {}
                    id: field; x: 32; width: parent.width - 44; anchors.verticalCenter: parent.verticalCenter
                    color: Theme.textPrimary; selectionColor: Theme.textSelection; selectedTextColor: color; font.family: Theme.fontFamily; font.pixelSize: 13; clip: true
                    onAccepted: if (text !== "") win.go("search")
                    FieldHint { x: 2; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font }
                }
            }
            Item { width: 1; height: 6 }
            component SideItem: Rectangle {
                id: si
                property string sec
                property string icon
                property string label
                width: parent ? parent.width : 200; height: 32; radius: 8
                opacity: Theme.edge(sideFlick, y, height)
                readonly property bool on: win.section === sec
                color: on ? Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.08)) : sm.pressed ? Qt.rgba(0.5, 0.5, 0.5, 0.14) : Theme.clear
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: si.icon; size: 18; color: win.active ? Theme.accentText : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                Text { x: 36; width: parent.width - 44; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: si.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                MouseArea { id: sm; anchors.fill: parent; onClicked: win.go(si.sec) }
                KeyFocus { name: si.label; onPress: win.go(si.sec) }
            }
            SideItem { sec: "discover"; icon: "starred-fill-symbolic"; label: qsTr("Descubrir") }
            Text { opacity: Theme.edge(sideFlick, y, height); leftPadding: 8; topPadding: 10; bottomPadding: 4; text: qsTr("Categorías"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
            Repeater {
                model: win.categories
                SideItem { required property var modelData; sec: "cat:" + modelData.k; label: modelData.t
                           // Un símbolo por categoría, como en la App Store de macOS
                           icon: ({ office: "document-edit-symbolic", graphics: "camera-photo-symbolic", dev: "input-keyboard-symbolic",
                                    games: "input-mouse-symbolic", audio: "audio-headphones-symbolic", utils: "preferences-system-symbolic" })[modelData.k] || "view-grid-symbolic" }
            }
            Item { width: 1; height: 10 }
            SideItem { sec: "installed"; icon: "folder-download-symbolic"; label: qsTr("Instaladas") }
            SideItem { sec: "updates"; icon: "view-refresh-symbolic"; label: qsTr("Actualizaciones") }
        }
        }
        // Origen del software
        Segmented {
            visible: Store.flatpakAvailable; equal: true; minSeg: 97
            anchors.bottom: parent.bottom; anchors.bottomMargin: 12; x: 10
            options: [ { k: false, t: qsTr("Arch") }, { k: true, t: qsTr("Flathub") } ]
            current: Store.flathub
            onPicked: (k) => { if (Store.flathub === k) return; Store.flathub = k; if (win.section !== "discover" && win.section !== "updates") pageSw.run(k ? 1 : -1) }
        }
    }

    component Word: Text { anchors.centerIn: parent; visible: opacity > 0; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
    // Botón «Obtener» de App Store: cápsula gris con texto del color de resalte
    component GetButton: Rectangle {
        id: gb
        property string pkg
        property bool onBanner: false      // sobre el banner de color: cápsula blanca (como App Store)
        // Instalada o no según la base de datos local (se vuelve a mirar tras cada instalación)
        property bool installed: Store.stamp >= 0 && pkg !== "" && Store.isInstalled(pkg)
        property real t: installed ? 1 : 0          // de «Obtener» a «Quitar»: uno se funde en el otro y la cápsula cambia de ancho
        Behavior on t { enabled: live.running; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        width: Math.round(Math.max(72, g0.implicitWidth + 28) * (1 - t) + Math.max(72, g1.implicitWidth + 28) * t); height: 26; radius: 13
        color: onBanner ? Qt.rgba(1, 1, 1, 0.92) : Theme.gg ? Theme.tone(Qt.rgba(1, 1, 1, gbM.containsMouse ? 0.18 : 0.12), gbM.containsMouse ? "#E2E2E5" : "#EEEEF0") : Qt.rgba(1, 1, 1, gbM.containsMouse ? 0.18 : 0.12)
        Behavior on color { ColorAnimation { duration: Theme.cFast } }
        opacity: win.working ? 0.5 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        scale: gbM.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
        Word { id: g0; opacity: 1 - gb.t; text: qsTr("Obtener"); color: gb.onBanner ? "#0A64D6" : Theme.accentText; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        Word { id: g1; opacity: gb.t; text: qsTr("Quitar"); color: gb.onBanner ? "#3C3C43" : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        MouseArea { id: gbM; anchors.fill: parent; enabled: !win.working; hoverEnabled: true; onClicked: win.ask(gb.installed ? "remove" : "install", gb.pkg) }
        KeyFocus { name: gb.installed ? g1.text : g0.text; onPress: if (!win.working) win.ask(gb.installed ? "remove" : "install", gb.pkg) }
    }
    component AppTile: Rectangle {
        id: at
        property string icon
        readonly property string iconFile: icon !== "" ? Quick.iconPath(icon) : ""
        property string letter
        property color tint: Theme.blue
        width: 56; height: 56; radius: 12
        RoundGrad { anchors.fill: parent; visible: at.iconFile === ""; radius: at.radius; from: Qt.lighter(at.tint, 1.25); to: at.tint }
        border.width: at.iconFile !== "" ? 0 : 1; border.color: Qt.rgba(1, 1, 1, 0.12)
        Text { visible: at.iconFile === ""; anchors.centerIn: parent; text: at.letter; color: "white"; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold }
        // Icono real del tema (MacOS-Like) si existe: entonces la placa de color desaparece
        color: "transparent"
        Image { visible: at.iconFile !== ""; anchors.fill: parent; anchors.margins: -2; source: at.iconFile !== "" ? Quick.mini(at.iconFile) : ""; sourceSize: Qt.size(at.width + 4, at.height + 4); smooth: true }
    }

    Item {
        id: content
        x: side.width; width: parent.width - side.width; height: parent.height
        Item {
        id: page; anchors.fill: parent
        // ---- Descubrir ----
        Flickable {
            visible: win.drawn === "discover"
            id: discFlick
            OverlayScroll { flick: discFlick }
            EdgeFade { flick: discFlick; visible: discFlick.visible }
            anchors.fill: parent; contentHeight: disc.height + 40; clip: true; boundsBehavior: Flickable.DragAndOvershootBounds
            Column {
                id: disc; x: 28; y: 18; width: parent.width - 56; spacing: 16
                Text { text: qsTr("Descubrir"); color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold }
                // Destacado (banner)
                Item {
                    width: parent.width; height: 190
                    RoundGrad { id: banner; visible: photo.opacity < 1; anchors.fill: parent; radius: 14; horizontal: true; from: "#2C1F6B"; to: "#0A4FA8" }
                    Image { id: photo; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                            anchors.fill: parent; asynchronous: true; smooth: !banner.hold
                            // Foto y degradado en una sola imagen (dos capas grandes escaladas costaban el doble). Redondeada en origen (sin «clip», que dejaba las esquinas de la foto fuera de la curva); solo la parte baja
                            sourceSize: Qt.size(banner.px.width, 190); // En Retina el recurso incluido (1280 px) se quedaba corto: el fondo a resolución completa
                            property bool falta: false; onStatusChanged: if (status === Image.Error) falta = true
                            source: banner.px.width < 1 ? "" : "image://redonda/14@" + banner.px.width + "~2C1F6B~0A4FA8~55~150/100/" + (Screen.devicePixelRatio > 1.2 && !falta ? "/usr/share/bc/wallpapers/liquid-abismo.jpg" : ":/BCShell/assets/wallpaper-default.png") }
                    Column {
                        x: 24; y: Math.round((parent.height - height) / 2); spacing: 6
                        Text { text: qsTr("APP DESTACADA"); color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
                        Text { text: "LibreOffice"; color: "white"; font.family: Theme.displayFor(28); font.pixelSize: 26; font.letterSpacing: Theme.track(28); font.weight: Font.Bold }
                        Text { text: qsTr("La suite ofimática libre, lista para tus documentos."); color: Qt.rgba(1, 1, 1, 0.85); font.family: Theme.fontFamily; font.pixelSize: 13 }
                        Item { width: 1; height: 4 }
                        GetButton { pkg: "libreoffice-fresh"; onBanner: true }
                    }
                }
                Text { text: qsTr("Imprescindibles"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.letterSpacing: Theme.track(18); font.weight: Font.Bold }
                Grid {
                    id: featGrid
                    // Columnas según el ancho (cada ficha necesita ~280 px para que el nombre no se corte)
                    columns: Math.max(1, Math.min(3, Math.floor((disc.width + 18) / 298))); columnSpacing: 18; rowSpacing: 4; width: parent.width
                    Repeater {
                        model: win.featured
                        Item {
                            required property var modelData
                            required property int index
                            width: (disc.width - 18 * (featGrid.columns - 1)) / featGrid.columns; height: 76
                            AppTile { anchors.verticalCenter: parent.verticalCenter; letter: modelData.name.charAt(0); tint: modelData.c; icon: modelData.icon || modelData.id }
                            Column {
                                x: 68; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 68 - 92
                                Text { text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; width: Math.min(implicitWidth, parent.width); elide: Text.ElideRight }   // si cabe, no se recompone al cambiar el ancho
                                Text { text: modelData.desc; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; width: parent.width; elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap }
                            }
                            GetButton { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; pkg: modelData.id }
                            Line { x: 68; y: parent.height - 1; width: parent.width - 68; visible: index < win.featured.length - ((win.featured.length - 1) % featGrid.columns + 1) }
                        }
                    }
                }
            }
        }
        // ---- Listas (búsqueda, categoría, instaladas) ----
        Text {
            visible: win.listed
            x: 28; y: 18; width: parent.width - 56; elide: Text.ElideRight; color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold
            text: win.drawn === "installed" ? qsTr("Instaladas") : win.drawn === "search" ? qsTr("Resultados de «%1»").arg(win.asked) : (win.categories.find(c => "cat:" + c.k === win.drawn) || { t: "" }).t
        }
        ListView {
            id: list
            OverlayScroll { flick: list }
            EdgeFade { flick: list; visible: list.visible }
            visible: win.listed
            opacity: win.loading ? 0 : 1
            Behavior on opacity { id: listIn; NumberAnimation { duration: listIn.targetValue > 0 ? Theme.tBase : Theme.tPress } }
            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.tSlow; easing.type: Easing.OutQuad } }
            remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Theme.tPress } }
            displaced: Transition { NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
            x: 18; y: 64; width: parent.width - 36; height: parent.height - 64; bottomMargin: 12
            clip: true; model: Store; reuseItems: true; boundsBehavior: Flickable.DragAndOvershootBounds
            // Deslizar para actualizar: tirar de la lista hacia abajo más de 70 pt y soltar vuelve a cargarla
            property bool armed: false
            onContentYChanged: if (contentY - originY < -70 && !Store.busy) armed = true
            property bool reloading: false        // recarga pedida al tirar: el indicador sigue girando hasta acabar
            function pullRefresh() { armed = false; reloading = true; win.go(win.section) }
            onMovementEnded: if (armed) pullRefresh()
            onDraggingChanged: if (!dragging && armed) pullRefresh()
            Connections { target: Store; function onBusyChanged() { if (!Store.busy) list.reloading = false } }
            onReloadingChanged: if (reloading) reloadGuard.restart()
            Timer { id: reloadGuard; interval: 1200; onTriggered: if (!Store.busy) list.reloading = false; else restart() }
            delegate: Item {
                width: list.width; height: 72
                ListView.onReused: opacity = 1
                AppTile { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 48; height: 48; radius: 12; letter: model.name.charAt(0).toUpperCase(); icon: model.name
                          tint: Qt.hsla((model.name.charCodeAt(0) * 53 % 360) / 360, 0.55, 0.45, 1) }
                Column {
                    x: 72; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 72 - 110
                    Text { text: model.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; width: parent.width; elide: Text.ElideRight }
                    Text { visible: text !== ""; text: model.desc; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; width: parent.width; elide: Text.ElideRight }
                    Text { text: model.version + (model.repo !== "" ? " · " + model.repo : ""); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                }
                GetButton { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; pkg: model.id; installed: model.installed || (Store.stamp >= 0 && Store.isInstalled(model.id)) }
                Line { x: 72; y: parent.height - 1; width: parent.width - 82; visible: index < list.count - 1 }
            }
        }
        // Mientras llega la lista (si tarda) y cuando no hay nada
        Item {
            anchors.fill: list; visible: win.listed
            Column {
                anchors.centerIn: parent; spacing: 12
                property bool late: false
                Timer { interval: 220; running: win.loading; onTriggered: parent.late = true }
                opacity: win.loading && late ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                onVisibleChanged: if (!visible) late = false
                Spinner { size: 24; anchors.horizontalCenter: parent.horizontalCenter }
                Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 15; text: qsTr("Buscando…") }
            }
            EmptyState { anchors.centerIn: parent; shown: Store.count === 0 && !win.loading && !Store.busy; icon: win.drawn === "installed" ? "browser-download-symbolic" : Icons.search
                         title: win.drawn === "installed" ? qsTr("No hay software instalado") : qsTr("Sin resultados") }
        }
        // Indicador de «deslizar para actualizar»: aparece al tirar y gira mientras se carga
        Spinner {
            readonly property real pull: Math.max(0, list.originY - list.contentY)
            visible: list.visible && (pull > 4 || list.reloading)
            running: visible && (list.reloading || list.armed)
            size: 22; color: Theme.textSecondary
            anchors.horizontalCenter: list.horizontalCenter
            y: list.y + Math.max(6, pull / 2 - size / 2)
            opacity: list.reloading ? 1 : Math.min(1, pull / 70)
        }
        // ---- Actualizaciones ----
        Column {
            visible: win.drawn === "updates"
            x: 28; y: 18; width: parent.width - 56; spacing: 14
            Text { text: qsTr("Actualizaciones"); color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold }
            Text { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13
                   text: qsTr("Actualiza BC OS y todas las apps instaladas desde los repositorios de BC OS y de Arch Linux.") }
            PushBtn { primary: true; height: 30; text: qsTr("Actualizar todo"); enabled: !Store.busy; onClicked: win.ask("update", "") }
            Rectangle {
                property real t: Store.log !== "" ? 1 : 0
                Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                visible: t > 0; opacity: t
                width: parent.width; height: Math.round(220 * t); radius: 10; color: Theme.tone(Qt.rgba(0, 0, 0, 0.35), "#F2F2F4"); clip: true
                Flickable {
                    id: lf; anchors.fill: parent; anchors.margins: 10; contentHeight: logText.height; clip: true
                    onContentHeightChanged: contentY = Math.max(0, contentHeight - height)
                    Text { id: logText; width: lf.width; text: Store.log; wrapMode: Text.WrapAnywhere; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: 11 }
                }
            }
        }
        }
    }

    FileSheet {
        id: pwDialog
        anchors.fill: parent; z: 50; topInset: win.titlebarHeight
        title: qsTr("Se necesita tu contraseña")
        okEnabled: pw.text !== ""
        onRejected: { open = false; win.pending = null }
        onAccepted: if (pw.text !== "") { win.password = pw.text; open = false; win.run() }
        Text { width: parent.width; wrapMode: Text.WordWrap; text: qsTr("Para instalar o quitar software hace falta permiso de administrador."); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        SheetField { id: pw; caps: true; input.echoMode: TextInput.Password; input.passwordCharacter: "•"; onAccepted: pwDialog.accepted(); onRejected: pwDialog.rejected() }
    }

    // Instalando o quitando: cápsula abajo con barra indeterminada de franjas animadas (como macOS)
    Rectangle {
        z: 40
        id: workPill
        readonly property bool up: Store.busy && win.working
        visible: opacity > 0; opacity: up ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        transform: Translate { y: workPill.up ? 0 : 16; Behavior on y { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
        anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: 110; anchors.bottom: parent.bottom; anchors.bottomMargin: 18
        width: 300; height: 52; radius: 14
        color: Theme.popupFill; border.width: 1; border.color: Theme.hairline
        Text { x: 16; y: 8; text: qsTr("Instalando o quitando software…"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        Rectangle {
            id: stripes
            x: 16; y: 30; width: parent.width - 32; height: 8; radius: 4; clip: true
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
            property real shift: 0
            NumberAnimation on shift { running: workPill.visible; from: 0; to: 16; duration: 700; loops: Animation.Infinite }
            Repeater {
                model: Math.ceil(stripes.width / 16) + 3
                Rectangle { required property int index
                            x: index * 16 - 24 + stripes.shift; y: -6; width: 8; height: 20; rotation: 30
                            color: Qt.rgba(1, 1, 1, 0.35) }
            }
        }
    }
}
