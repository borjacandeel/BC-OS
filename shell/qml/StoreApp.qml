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
        else { pwDialog.open = true; pwInput.text = ""; pwInput.forceActiveFocus() }
    }
    function run() {
        const p = pending
        pending = null
        if (p.action === "install") Store.install(p.name, password)
        else if (p.action === "remove") Store.remove(p.name, password)
        else Store.updateAll(password)
    }
    Component.onCompleted: if (AppConfig.openArg === "updates") go("updates")
    // Acciones de los menús globales (Archivo ▸ Buscar, Visualización ▸ …, Tienda ▸ Actualizar)
    Connections {
        target: AppActions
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
        function onFinished(ok, action) {
            if (!ok) win.password = ""
            win.reload()
            Notifications.push(qsTr("Tienda"), ok ? qsTr("Operación completada") : qsTr("La operación ha fallado"), "", "", 3500)
        }
    }

    // ---- Interfaz tipo App Store (Golden Gate): barra lateral de borde a borde + contenido ----------
    property string section: "discover"     // discover | cat:<clave> | installed | updates | search
    property string catTitle: ""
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
        section = s
        if (s === "installed") Store.listInstalled()
        else if (s.indexOf("cat:") === 0) { const c = categories.find(x => x.k === s.substring(4)); catTitle = c.t; Store.search(c.q) }
        else if (s === "search") Store.search(field.text)
    }

    Rectangle {
        id: side
        y: -win.titlebarHeight; width: 220; height: parent.height + win.titlebarHeight
        color: Theme.gg ? "transparent" : Theme.sidebarFill
        SidebarGlass { anchors.fill: parent; active: win.active; z: -1 }
        Rectangle { visible: !Theme.gg; anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
        Column {
            y: win.titlebarHeight + 6; x: 10; width: parent.width - 20; spacing: 2
            Rectangle {
                width: parent.width; height: 28; radius: 14; color: Theme.tileFill
                Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
                FieldInset { radius: parent.radius; focused: false }   // hundido y anillo de foco, como macOS
                TextInput {
                    cursorDelegate: TextCursor {}
                    id: field; x: 28; width: parent.width - 34; anchors.verticalCenter: parent.verticalCenter
                    color: Theme.textPrimary; selectionColor: Theme.textSelection; font.family: Theme.fontFamily; font.pixelSize: 13; clip: true
                    onAccepted: if (text !== "") win.go("search")
                    Text { x: 2; visible: !parent.text; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font }
                }
            }
            Item { width: 1; height: 6 }
            component SideItem: Rectangle {
                id: si
                property string sec
                property string icon
                property string label
                property color tint: Theme.accent
                width: parent ? parent.width : 200; height: 32; radius: 8
                readonly property bool on: win.section === sec
                color: on ? Theme.tileFill : (sm.containsMouse ? Qt.rgba(0.5, 0.5, 0.5, 0.08) : "transparent")
                Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: si.icon; size: 16; color: win.active ? si.tint : Theme.textSecondary }
                Text { x: 34; anchors.verticalCenter: parent.verticalCenter; text: si.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13
                       font.weight: si.on ? Font.DemiBold : Font.Normal }
                MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: win.go(si.sec) }
            }
            SideItem { sec: "discover"; icon: "starred-fill-symbolic"; label: qsTr("Descubrir") }
            Text { leftPadding: 8; topPadding: 10; bottomPadding: 4; text: qsTr("Categorías"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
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
        // Origen del software
        Row {
            visible: Store.flatpakAvailable
            anchors.bottom: parent.bottom; anchors.bottomMargin: 14; x: 12; spacing: 6
            Repeater {
                model: [qsTr("Arch"), qsTr("Flathub")]
                Rectangle {
                    required property var modelData
                    required property int index
                    width: srcT.implicitWidth + 20; height: 24; radius: 12
                    color: (index === 1) === Store.flathub ? Theme.accent : Theme.tileFill
                    Text { id: srcT; anchors.centerIn: parent; text: modelData; color: (index === 1) === Store.flathub ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; onClicked: { Store.flathub = index === 1; win.go(win.section === "discover" ? "discover" : win.section) } }
                }
            }
        }
    }

    // Botón «Obtener» de App Store: cápsula gris con texto del color de resalte
    component GetButton: Rectangle {
        id: gb
        property string pkg
        property bool onBanner: false      // sobre el banner de color: cápsula blanca (como App Store)
        // Instalada o no según la base de datos local (se vuelve a mirar tras cada instalación)
        property bool installed: Store.stamp >= 0 && pkg !== "" && Store.isInstalled(pkg)
        width: Math.max(72, gt.implicitWidth + 28); height: 26; radius: 13
        color: onBanner ? Qt.rgba(1, 1, 1, 0.92) : Theme.lightUi ? "#EEEEF0" : Qt.rgba(1, 1, 1, 0.12)
        opacity: Store.busy ? 0.5 : 1
        scale: gbM.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Theme.tPress } }
        Text { id: gt; anchors.centerIn: parent; text: gb.installed ? qsTr("Quitar") : qsTr("Obtener"); color: gb.installed ? (gb.onBanner ? "#3C3C43" : Theme.textSecondary) : (gb.onBanner ? "#0A64D6" : Theme.accentText)
               font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
        MouseArea { id: gbM; anchors.fill: parent; enabled: !Store.busy; onClicked: win.ask(gb.installed ? "remove" : "install", gb.pkg) }
    }
    component AppTile: Rectangle {
        id: at
        property string icon
        readonly property string iconFile: icon !== "" ? Quick.iconPath(icon) : ""
        property string letter
        property color tint: Theme.blue
        width: 56; height: 56; radius: 12
        gradient: at.iconFile !== "" ? null : grad
        Gradient { id: grad; GradientStop { position: 0; color: Qt.lighter(at.tint, 1.25) } GradientStop { position: 1; color: at.tint } }
        border.width: at.iconFile !== "" ? 0 : 1; border.color: Qt.rgba(1, 1, 1, 0.12)
        Text { visible: at.iconFile === ""; anchors.centerIn: parent; text: at.letter; color: "white"; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold }
        // Icono real del tema (MacOS-Like) si existe: entonces la placa de color desaparece
        color: "transparent"
        Image { visible: at.iconFile !== ""; anchors.fill: parent; anchors.margins: -2; source: at.iconFile !== "" ? Quick.mini(at.iconFile) : ""; sourceSize: Qt.size(at.width + 4, at.height + 4); smooth: true }
    }

    Item {
        id: content
        x: side.width; width: parent.width - side.width; height: parent.height
        // ---- Descubrir ----
        Flickable {
            visible: win.section === "discover"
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
                    RoundGrad { id: banner; visible: photo.status !== Image.Ready; anchors.fill: parent; radius: 14; horizontal: true; from: "#2C1F6B"; to: "#0A4FA8" }
                    Image { id: photo; anchors.fill: parent; asynchronous: true; smooth: !banner.hold
                            // Foto y degradado en una sola imagen (dos capas grandes escaladas costaban el doble). Redondeada en origen (sin «clip», que dejaba las esquinas de la foto fuera de la curva); solo la parte baja
                            sourceSize: Qt.size(banner.px.width, 190); // En Retina el recurso incluido (1280 px) se quedaba corto: el fondo a resolución completa
                            property bool falta: false; onStatusChanged: if (status === Image.Error) falta = true
                            source: banner.px.width < 1 ? "" : "image://redonda/14@" + banner.px.width + "~2C1F6B~0A4FA8~55~150/100/" + (Screen.devicePixelRatio > 1.2 && !falta ? "/usr/share/bc/wallpapers/liquid-abismo.jpg" : ":/BCShell/assets/wallpaper-default.png") }
                    Column {
                        x: 24; anchors.verticalCenter: parent.verticalCenter; spacing: 6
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
                            width: (disc.width - 18 * (featGrid.columns - 1)) / featGrid.columns; height: 76
                            AppTile { anchors.verticalCenter: parent.verticalCenter; letter: modelData.name.charAt(0); tint: modelData.c; icon: modelData.icon || modelData.id }
                            Column {
                                x: 68; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 68 - 84
                                Text { text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; width: Math.min(implicitWidth, parent.width); elide: Text.ElideRight }   // si cabe, no se recompone al cambiar el ancho
                                Text { text: modelData.desc; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; width: Math.min(Math.ceil(implicitWidth), parent.width); elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap }
                            }
                            GetButton { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; pkg: modelData.id }
                            Rectangle { x: 68; anchors.bottom: parent.bottom; width: parent.width - 68; height: 1; color: Theme.hairline }
                        }
                    }
                }
            }
        }
        // ---- Listas (búsqueda, categoría, instaladas) ----
        Text {
            visible: win.section !== "discover" && win.section !== "updates"
            x: 28; y: 18; color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold
            text: win.section === "installed" ? qsTr("Instaladas") : (win.section === "search" ? qsTr("Resultados de «%1»").arg(field.text) : win.catTitle)
        }
        ListView {
            id: list
            OverlayScroll { flick: list }
            EdgeFade { flick: list; visible: list.visible }
            visible: win.section !== "discover" && win.section !== "updates"
            x: 18; y: 64; width: parent.width - 36; height: parent.height - 64 - 12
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
                AppTile { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 48; height: 48; radius: 12; letter: model.name.charAt(0).toUpperCase(); icon: model.name
                          tint: Qt.hsla((model.name.charCodeAt(0) * 53 % 360) / 360, 0.55, 0.45, 1) }
                Column {
                    x: 72; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 72 - 110
                    Text { text: model.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; width: parent.width; elide: Text.ElideRight }
                    Text { text: model.desc; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; width: parent.width; elide: Text.ElideRight }
                    Text { text: model.version + (model.repo !== "" ? " · " + model.repo : ""); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                }
                GetButton { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; pkg: model.id; installed: model.installed || (Store.stamp >= 0 && Store.isInstalled(model.id)) }
                Rectangle { x: 72; anchors.bottom: parent.bottom; width: parent.width - 72; height: 1; color: Theme.hairline }
            }
            Column {
                visible: Store.count === 0; anchors.centerIn: parent; spacing: 12
                Spinner { visible: Store.busy; size: 24; anchors.horizontalCenter: parent.horizontalCenter }
                Text { visible: Store.busy; anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 15; text: qsTr("Buscando…") }
                EmptyState { visible: !Store.busy; width: 340; icon: win.section === "installed" ? "browser-download-symbolic" : Icons.search
                             title: win.section === "installed" ? qsTr("No hay software instalado") : qsTr("Sin resultados") }
            }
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
            visible: win.section === "updates"
            x: 28; y: 18; width: parent.width - 56; spacing: 14
            Text { text: qsTr("Actualizaciones"); color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold }
            Text { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13
                   text: qsTr("Actualiza BC OS y todas las apps instaladas desde los repositorios de BC OS y de Arch Linux.") }
            Rectangle {
                width: ut.implicitWidth + 32; height: 30; radius: 15; color: Theme.accent; opacity: Store.busy ? 0.5 : 1
                Text { id: ut; anchors.centerIn: parent; text: qsTr("Actualizar todo"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
                MouseArea { anchors.fill: parent; enabled: !Store.busy; onClicked: win.ask("update", "") }
            }
            Rectangle {
                visible: Store.log !== ""
                width: parent.width; height: 220; radius: 10; color: Theme.dark ? Qt.rgba(0, 0, 0, 0.35) : "#F2F2F4"; clip: true
                Flickable {
                    id: lf; anchors.fill: parent; anchors.margins: 10; contentHeight: logText.height; clip: true
                    onContentHeightChanged: contentY = Math.max(0, contentHeight - height)
                    Text { id: logText; width: lf.width; text: Store.log; wrapMode: Text.WrapAnywhere; color: Theme.textSecondary; font.family: Theme.fontMono; font.pixelSize: 11 }
                }
            }
        }
    }

    Item {
        id: pwDialog
        property bool open: false
        anchors.fill: parent
        z: 50
        visible: opacity > 0
        opacity: open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        SheetScrim { anchors.fill: parent; anchors.topMargin: -win.titlebarHeight; level: 1 }
        MouseArea { anchors.fill: parent; onClicked: { pwDialog.open = false; win.pending = null } }
        Rectangle {
            width: 380; height: 170; radius: Theme.sheetRadius; anchors.centerIn: parent
            color: Theme.popupFill; border.width: 1; border.color: Theme.hairline
            MouseArea { anchors.fill: parent }
            Text { x: 22; y: 18; text: qsTr("Se necesita tu contraseña"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.DemiBold }
            Text { x: 22; y: 44; width: parent.width - 44; wrapMode: Text.WordWrap
                   text: qsTr("Para instalar o quitar software hace falta permiso de administrador."); color: Theme.textSecondary
                   font.family: Theme.fontFamily; font.pixelSize: 13 }
            Rectangle {
                x: 22; y: 84; width: parent.width - 44; height: 32; radius: 8; color: Theme.tileFill
                TextInput {
                    cursorDelegate: TextCursor {}
                    id: pwInput
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password; passwordCharacter: "•"
                    color: Theme.textPrimary; selectionColor: Theme.textSelection
                    font.family: Theme.fontFamily; font.pixelSize: 16
                    onAccepted: { if (text !== "") { win.password = text; pwDialog.open = false; win.run() } }
                    Keys.onEscapePressed: { pwDialog.open = false; win.pending = null }
                }
                CapsMark { input: pwInput; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter }
            }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 22; anchors.bottom: parent.bottom; anchors.bottomMargin: 14; spacing: 10
                Rectangle { width: 92; height: 28; radius: 14; color: Theme.tileFill
                    Text { anchors.centerIn: parent; text: qsTr("Cancelar"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14 }
                    MouseArea { anchors.fill: parent; onClicked: { pwDialog.open = false; win.pending = null } } }
                Rectangle { width: 92; height: 28; radius: 14; color: Theme.accent
                    Text { anchors.centerIn: parent; text: qsTr("Aceptar"); color: Theme.white; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold }
                    MouseArea { anchors.fill: parent; onClicked: pwInput.accepted() } }
            }
        }
    }

    // Instalando o quitando: cápsula abajo con barra indeterminada de franjas animadas (como macOS)
    Rectangle {
        z: 40
        visible: opacity > 0; opacity: Store.busy ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 18
        width: 300; height: 52; radius: 14
        color: Theme.popupFill; border.width: 1; border.color: Theme.hairline
        Text { x: 16; y: 8; text: qsTr("Instalando o quitando software…"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        Rectangle {
            id: stripes
            x: 16; y: 30; width: parent.width - 32; height: 8; radius: 4; clip: true
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
            property real shift: 0
            NumberAnimation on shift { running: Store.busy; from: 0; to: 16; duration: 700; loops: Animation.Infinite }
            Repeater {
                model: Math.ceil(stripes.width / 16) + 3
                Rectangle { required property int index
                            x: index * 16 - 24 + stripes.shift; y: -6; width: 8; height: 20; rotation: 30
                            color: Qt.rgba(1, 1, 1, 0.35) }
            }
        }
    }
}
