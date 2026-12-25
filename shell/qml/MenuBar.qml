import QtQuick
import BCShell

// Barra de menús Golden Gate (captura de referencia): totalmente transparente sobre el fondo, logo BC,
// nombre de la app activa en negrita y sus menús; a la derecha iconos de estado monocromos y fecha/hora.
Item {
    id: bar
    // La app que se ve en la barra: al cambiar de ventana, el nombre y los menús de antes se apagan y entran los nuevos
    property string app
    Component.onCompleted: app = nowApp
    property string nowApp: Sway.focusedAppId
    onNowAppChanged: if (app !== nowApp) appSw.run(0); else appSw.end()
    Swap { id: appSw; target: appRow; onSwap: bar.app = bar.nowApp }
    // Solo los títulos, y solo si cambian (antes se volvían a crear todos al marcar una opción de cualquier menú)
    readonly property string titles: AppMenus.menusFor(bar.app).map(m => m.title).join("\n")
    readonly property real s: Theme.s
    property date now: new Date()
    readonly property var loc: Qt.locale(AppConfig.language)
    // Como macOS: texto oscuro si el fondo bajo la barra es claro, blanco si es oscuro (no depende del modo claro/oscuro)
    property color ink: Quick.wallpaperTopLight(Settings.wallpaper) ? Theme.ink : Theme.barText
    Behavior on ink { ColorAnimation { id: inkA; duration: Theme.tSlower } }
    readonly property bool darkInk: ink.hslLightness < 0.5

    Timer {
        // Reloj: se actualiza al cambiar el minuto (antes cada segundo: 60 redibujados por minuto sin cambiar nada)
        interval: 60050 - (Date.now() % 60000); running: true; repeat: true; triggeredOnStart: true
        onTriggered: { bar.now = AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date(); interval = 60050 - (Date.now() % 60000) }
    }

    // Formato de la captura: «Dom 15 nov 12:19 a.m.»
    function clockText(d) {
        const days = ["Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb"]
        const months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic"]
        let h = d.getHours(); const pm = h >= 12; h = h % 12; if (h === 0) h = 12
        const m = ("0" + d.getMinutes()).slice(-2)
        if (Settings.clock24) return days[d.getDay()] + " " + d.getDate() + " " + months[d.getMonth()] + " " + d.getHours() + ":" + m
        if (AppConfig.language.indexOf("es") !== 0)
            return d.toLocaleDateString(loc, Theme.dfmt("ddd d MMM")) + "  " + d.toLocaleTimeString(loc, "h:mm AP")
        return days[d.getDay()] + " " + d.getDate() + " " + months[d.getMonth()] + " " + h + ":" + m + (pm ? " p.m." : " a.m.")
    }

    // Elemento de la barra con resaltado al pasar / abrir (Golden Gate: cápsula redondeada suave)
    component BarItem: Item {
        id: bi
        property bool open: false
        // Los iconos de estado que aparecen o se van abren y cierran su hueco; los demás se apartan con ellos
        property bool on: true
        property real w: 0
        property real t: on ? 1 : 0
        Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        width: Math.round(w * t); opacity: t; visible: t > 0; enabled: on
        property alias hovered: ma.containsMouse
        signal clicked(real x)
        height: bar.height
        Rectangle {
            anchors.fill: parent; anchors.topMargin: Math.round(3 * bar.s); anchors.bottomMargin: Math.round(3 * bar.s)
            radius: Theme.barHoverRadius * bar.s
            // Resalte con el color de la tinta: blanco sobre fondos oscuros, negro sobre fondos claros (como macOS)
            color: bar.darkInk ? Qt.rgba(0, 0, 0, bi.open ? 0.12 : (ma.containsMouse ? 0.07 : 0))
                           : Qt.rgba(1, 1, 1, bi.open ? 0.22 : (ma.containsMouse ? 0.12 : 0))
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
        }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: bi.clicked(bi.mapToItem(bar, 0, 0).x) }
    }

    // Anchura que ocuparían todos los iconos de estado (estimación fija: sin depender de su visibilidad)
    readonly property real rightFull: Math.round((Theme.barIconPx + Theme.barStatusGap) * bar.s) * 6 + clock.implicitWidth + Math.round(110 * bar.s)
    readonly property bool overflow: leftRow.x + leftRow.implicitWidth + rightFull > width
    property bool expanded: false
    onOverflowChanged: if (!overflow) expanded = false

    // ---- Izquierda: logo, app activa, menús --------------------------------------------------
    Row {
        id: leftRow
        opacity: bar.expanded ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover * 2) } }
        x: Math.round((Theme.barLogoX - 9) * bar.s)
        height: bar.height
        BarItem {
            id: logoItem
            w: Math.round((Theme.barLogoH * 2103 / 856) * bar.s) + Math.round(18 * bar.s)
            open: UiState.menu === "system"
            onClicked: (x) => UiState.openMenu("system", x)
            Brand { anchors.centerIn: parent; logoHeight: Math.round(Theme.barLogoH * bar.s); color: bar.ink }
        }
        Row {
            id: appRow
            height: bar.height
            BarItem {
                w: appName.implicitWidth + Math.round(Theme.barItemGap * bar.s)
                open: UiState.menu === "app"
                onClicked: (x) => UiState.openMenu("app", x)
                Text {
                    id: appName; anchors.centerIn: parent
                    text: AppMenus.nameFor(bar.app)
                    color: bar.ink; font.family: Theme.font; font.pixelSize: Math.round(Theme.barTextPx * bar.s)
                    font.weight: Font.Bold; font.letterSpacing: 0     // captura: «Ajustes del Sistema» = 127 px
                }
            }
            Repeater {
                model: bar.titles === "" ? [] : bar.titles.split("\n")
                delegate: BarItem {
                    id: mi
                    required property var modelData
                    required property int index
                    w: label.implicitWidth + Math.round(Theme.barItemGap * bar.s)
                    open: UiState.menu === "m" + mi.index
                    // Al pasar con un menú abierto se cambia de menú, como en macOS
                    onHoveredChanged: if (hovered && UiState.menu !== "" && UiState.menu !== "m" + mi.index) UiState.openMenu("m" + mi.index, mi.mapToItem(bar, 0, 0).x)
                    onClicked: (x) => UiState.openMenu("m" + mi.index, x)
                    Text {
                        id: label; anchors.centerIn: parent; text: mi.modelData; color: bar.ink
                        font.family: Theme.font; font.pixelSize: Math.round(Theme.barTextPx * bar.s); font.letterSpacing: Theme.letterSpacing
                    }
                }
            }
        }
    }

    // ---- Derecha: estado y reloj -------------------------------------------------------------
    Row {
        id: rightRow
        anchors.right: parent.right
        anchors.rightMargin: Math.round((Theme.barRightMargin - 8) * bar.s)
        height: bar.height
        spacing: 0
        readonly property int cell: Math.round((Theme.barIconPx + Theme.barStatusGap) * bar.s)

        // Golden Gate: si los iconos no caben (pantalla estrecha o menús largos), se ocultan los menos importantes tras
        // una flecha nativa; al pulsarla se muestran todos sobre la zona de los menús.
        BarItem {
            on: bar.overflow
            w: rightRow.cell
            open: bar.expanded
            onClicked: bar.expanded = !bar.expanded
            Icon { anchors.centerIn: parent; name: "menubar-overflow-symbolic"; size: Math.round((Theme.barIconPx - 2) * bar.s); color: bar.ink
                   rotation: bar.expanded ? 180 : 0
                   Behavior on rotation { NumberAnimation { duration: Theme.d(Theme.durHover * 2); easing.type: Easing.OutCubic } } }
        }
        // Mosaico (función propia de BC OS, integrada como un icono de estado más). En Golden Gate solo se ve
        // mientras está activo, como la luna de Concentración; se activa desde el Centro de control.
        BarItem {
            on: (!bar.overflow || bar.expanded) && (!Theme.gg || Sway.tiling)
            w: rightRow.cell
            open: Sway.tiling
            onClicked: Sway.toggleTiling()
            IconFade { anchors.centerIn: parent; name: Sway.tiling ? "view-grid-symbolic" : "view-restore-symbolic"; size: Math.round(Theme.barIconPx * bar.s); color: bar.ink }
        }
        // Micrófono (naranja) o cámara (verde) en uso: punto de privacidad de macOS
        BarItem {
            on: SystemStatus.micActive || SystemStatus.camActive
            w: Math.round(14 * bar.s)
            Rectangle { anchors.centerIn: parent; width: Math.round(7 * bar.s); height: width; radius: width / 2
                        color: SystemStatus.camActive ? Theme.green : Theme.orange; Behavior on color { ColorAnimation { duration: Theme.tBase } } }
        }
        // Concentración (luna) — visible cuando hay un modo activo o «No molestar»
        BarItem {
            on: SystemStatus.dnd || UiState.mode !== ""
            w: rightRow.cell
            onClicked: UiState.toggleCenter()
            Icon { anchors.centerIn: parent; name: "focus-moon-fill-symbolic"; size: Math.round((Theme.barIconPx - 1) * bar.s); color: bar.ink }
        }
        // Fuente de entrada: «ES» en una placa redondeada rellena
        BarItem {
            on: Settings.barLayout && Sway.layout !== "" && (!bar.overflow || bar.expanded)
            w: rightRow.cell
            Rectangle {
                anchors.centerIn: parent
                width: Math.round(22 * bar.s); height: Math.round(15 * bar.s); radius: Math.round(4 * bar.s); color: bar.ink
                Text { anchors.centerIn: parent; text: Sway.layout; color: bar.darkInk ? "#FFFFFF" : "#101018"; Behavior on color { ColorAnimation { duration: Theme.tPress } } font.family: Theme.font
                       font.pixelSize: Math.round(9.5 * bar.s); font.weight: Font.Black }
            }
        }
        // Grabación de pantalla en curso: botón ⏹ como en macOS (pulsar = detener y guardar)
        BarItem {
            on: UiState.recording
            w: Math.round(28 * bar.s)
            onClicked: Launcher.run("bc-screenshot", ["detener"])
            Rectangle { anchors.centerIn: parent; width: Math.round(16 * bar.s); height: width; radius: width / 2; color: "transparent"
                        border.width: Math.max(1, Math.round(1.5 * bar.s)); border.color: bar.ink
                Rectangle { anchors.centerIn: parent; width: Math.round(6 * bar.s); height: width; radius: Math.round(1 * bar.s); color: bar.ink } }
        }
        // Batería como en macOS: contorno fino, relleno del color de la barra (rojo solo si queda poco y no carga), rayo
        // dibujado (no el emoji de color, que se veía naranja y rojo) y el porcentaje discreto a la izquierda
        BarItem {
            id: batItem
            on: SystemStatus.hasBattery
            readonly property int pct: Math.max(0, Math.min(100, SystemStatus.batteryPercent))
            readonly property bool low: pct <= 20 && !SystemStatus.batteryCharging
            w: batRow.width + Math.round(Theme.barStatusGap * bar.s)
            onClicked: UiState.toggleCenter()
            Row {
                id: batRow
                anchors.centerIn: parent
                spacing: Math.round(5 * bar.s)
                Text { visible: Settings.barPercent; anchors.verticalCenter: parent.verticalCenter; text: batItem.pct + " %"; color: bar.ink; opacity: 0.9
                       font.family: Theme.font; font.pixelSize: Math.round(12 * bar.s); font.weight: Font.Medium }
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(26 * bar.s); height: Math.round(12.5 * bar.s)
                    Rectangle {   // carcasa
                        id: batBody
                        width: parent.width - Math.round(2.5 * bar.s); height: parent.height; radius: Math.round(3.6 * bar.s)
                        color: "transparent"; border.width: Math.max(1, Math.round(1 * bar.s)); border.color: Qt.rgba(bar.ink.r, bar.ink.g, bar.ink.b, 0.5)
                        Rectangle {   // carga
                            readonly property real inset: Math.max(2, Math.round(2 * bar.s))
                            x: inset; y: inset; height: parent.height - 2 * inset
                            width: Math.max(Math.round(2 * bar.s), (parent.width - 2 * inset) * batItem.pct / 100)
                            radius: Math.max(1, parent.radius - inset + 0.5)
                            Behavior on width { enabled: batItem.t === 1; NumberAnimation { duration: Theme.tSlower; easing: Theme.springSmooth } }
                            color: batItem.low ? Theme.red : bar.ink
                            Behavior on color { enabled: batItem.t === 1 && !inkA.running; ColorAnimation { duration: Theme.tSlow } }
                        }
                        Canvas {   // rayo de carga, con un fino recorte del color del fondo para que se lea sobre el relleno
                            opacity: SystemStatus.batteryCharging ? 1 : 0; visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
                            anchors.centerIn: parent; width: Math.round(9 * bar.s); height: Math.round(13 * bar.s)
                            property color ink: bar.ink
                            onInkChanged: requestPaint()
                            onVisibleChanged: if (visible) requestPaint()
                            onPaint: {
                                const c = getContext("2d"), w = width, h = height
                                c.reset()
                                c.beginPath()
                                c.moveTo(w * 0.62, 0); c.lineTo(w * 0.08, h * 0.58); c.lineTo(w * 0.47, h * 0.58)
                                c.lineTo(w * 0.36, h); c.lineTo(w * 0.92, h * 0.40); c.lineTo(w * 0.53, h * 0.40); c.closePath()
                                c.lineJoin = "round"; c.lineWidth = Math.max(1.5, w * 0.16)
                                c.strokeStyle = ink.hslLightness > 0.5 ? "#1c1c22" : "#ffffff"; c.stroke()
                                c.fillStyle = ink; c.fill()
                            }
                        }
                    }
                    Rectangle {   // polo
                        anchors.left: batBody.right; anchors.leftMargin: Math.round(1 * bar.s); anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(1, Math.round(1.5 * bar.s)); height: Math.round(4.5 * bar.s); radius: width / 2
                        color: Qt.rgba(bar.ink.r, bar.ink.g, bar.ink.b, 0.5)
                    }
                }
            }
        }
        // VPN conectada
        BarItem {
            on: Vpn.active
            w: rightRow.cell
            Component.onCompleted: Vpn.watch()
            onClicked: UiState.openCenterPanel("wifi")
            Icon { anchors.centerIn: parent; size: Math.round(Theme.barIconPx * bar.s); color: bar.ink; name: "network-vpn-symbolic" }
        }
        // Copias de seguridad (cuando hay un disco elegido): estado, copiar ahora y volver atrás
        BarItem {
            id: bkI
            Timer { running: AppConfig.demo === "copias"; interval: 1200; onTriggered: bkI.clicked(bkI.mapToItem(bar, 0, 0).x) }     // capturas
            visible: Backup.configured && (!bar.overflow || bar.expanded)
            width: rightRow.cell
            onClicked: (x) => UiState.openContextMenu([{ label: Backup.summary, disabled: true }, { sep: true },
                Backup.running ? { label: qsTr("Parar la copia"), cmd: "bc:backup:stop" } : { label: qsTr("Hacer copia ahora"), cmd: "bc:backup:start", disabled: !Backup.present },
                { label: qsTr("Explorar copias de seguridad"), cmd: "bc:backup:open", disabled: !Backup.present }, { sep: true }, { label: qsTr("Ajustes de las copias…"), cmd: "bc:backup:settings" }], Qt.point(x, bar.height))
            Icon { anchors.centerIn: parent; size: Math.round(Theme.barIconPx * bar.s); color: bar.ink; name: "document-revert-symbolic"; opacity: Backup.present || Backup.running ? 1 : 0.5; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
            // Copiando: una barra fina con lo que lleva (sin animación continua: la barra no gasta nada)
            Rectangle { visible: Backup.running; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: Math.round(4 * bar.s); width: Math.round(16 * bar.s); height: 2; radius: 1; color: Qt.rgba(bar.ink.r, bar.ink.g, bar.ink.b, 0.3)
                        Rectangle { height: 2; radius: 1; width: Math.max(2, parent.width * (Backup.state.pct || 0) / 100); color: bar.ink } }
        }
        // Red
        BarItem {
            w: rightRow.cell
            onClicked: { UiState.openCenterPanel("wifi"); if (SystemStatus.hasWifi) Quick.scanWifi() }
            IconFade { anchors.centerIn: parent; size: Math.round(Theme.barIconPx * bar.s); color: bar.ink
                   name: Icons.networkIcon(SystemStatus.online, SystemStatus.wired, SystemStatus.signalBars(SystemStatus.signal)) }
        }
        // Spotlight (lupa), como en la barra de macOS
        BarItem {
            on: Settings.barSpotlight && (!bar.overflow || bar.expanded)
            w: rightRow.cell
            open: UiState.spotlightOpen
            onClicked: UiState.toggleSpotlight()
            Icon { anchors.centerIn: parent; name: "system-search-symbolic"; size: Math.round((Theme.barIconPx - 1) * bar.s); color: bar.ink }
        }
        // Control Center
        BarItem {
            w: rightRow.cell
            open: UiState.centerOpen
            onClicked: UiState.toggleCenter()
            Icon { anchors.centerIn: parent; name: Icons.toggles; size: Math.round(Theme.barIconPx * bar.s); color: bar.ink }
        }
        Item { width: Math.round((Theme.barClockGap - Theme.barStatusGap) * bar.s); height: 1 }
        // Fecha y hora → Centro de notificaciones
        BarItem {
            w: clock.implicitWidth + Math.round(16 * bar.s)
            open: UiState.notifCenterOpen
            onClicked: UiState.toggleNotifCenter()
            Text { id: clock; anchors.centerIn: parent; text: bar.clockText(bar.now); color: bar.ink
                   font.family: Theme.font; font.pixelSize: Math.round(Theme.barTextPx * bar.s); font.letterSpacing: 0.3 }   // captura: reloj = 142 px
        }
    }
}
