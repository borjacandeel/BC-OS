import QtQuick
import BCShell

// Control Center Golden Gate: módulos de vidrio (Wi-Fi, Bluetooth, Concentración, Mosaico, Pantalla, Sonido,
// Reproducción) conectados a los servicios reales; cada módulo de red se despliega en su subpanel.
Item {
    id: cc
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    // macOS 27: sin panel de fondo, módulos de vidrio sueltos (pastillas de 140×64, círculos de 64, deslizadores de 292×64, cada 12)
    width: px(292) + (main ? 0 : px(24))
    height: main ? mainCol.height + px(2) : subCol.height + px(24)
    Binding { target: Quick; property: "active"; value: cc.visible || UiState.mediaWidget }

    // Controles editables (como «Editar controles» de macOS): qué módulos se muestran, guardado en Ajustes
    readonly property real tileTint: Theme.dark ? 0.16 : 0.34      // claro: más blanco, para que cada control se distinga sobre fondos vivos
    readonly property var defaults: ["red", "accesos", "pantalla", "sonido", "musica"]
    readonly property var catalog: [
        { k: "red", t: qsTr("Red, Modos y Mosaico"), i: "network-wireless-signal-excellent-symbolic" },
        { k: "accesos", t: qsTr("Aspecto, Captura, Bloquear, Portapapeles"), i: "camera-photo-symbolic" },
        { k: "pantalla", t: qsTr("Pantalla"), i: "display-brightness-symbolic" },
        { k: "sonido", t: qsTr("Sonido"), i: "audio-volume-high-symbolic" },
        { k: "musica", t: qsTr("En reproducción"), i: "media-playback-start-symbolic" },
        { k: "noche", t: qsTr("Turno de noche"), i: "weather-clear-night-symbolic" },
        { k: "calculadora", t: qsTr("Calculadora"), i: "view-grid-symbolic" },
        { k: "notas", t: qsTr("Nota rápida"), i: "document-edit-symbolic" },
        { k: "ajustes", t: qsTr("Ajustes del Sistema"), i: "preferences-system-symbolic" } ].concat(Sway.hyprland ? [
        { k: "organizador", t: qsTr("Organizador visual"), i: "stage-manager-symbolic" } ] : [])
    // A mano manda sobre el horario hasta el siguiente cambio (atardecer o amanecer), como en macOS
    function toggleNight() {
        if (NightLight.on) { if (UiState.mode === "night") Settings.mode = ""; if (NightLight.due) NightLight.skip = true }
        else if (NightLight.due) NightLight.skip = false
        else Settings.mode = "night"
    }
    readonly property var extras: ["noche", "calculadora", "notas", "ajustes", "organizador"]
    readonly property var shownList: { try { const v = JSON.parse(Settings.ccModules || "null"); return Array.isArray(v) ? v : defaults } catch (e) { return defaults } }
    property bool editing: false
    onVisibleChanged: if (!visible) editing = false
    function has(k) { return shownList.indexOf(k) >= 0 }
    function toggleModule(k) { const v = shownList.slice(); const i = v.indexOf(k); if (i >= 0) v.splice(i, 1); else v.push(k); Settings.ccModules = JSON.stringify(v) }
    // Entrar en un subpanel y volver: lo de antes se apaga y entra lo nuevo desde el lado hacia el que se va
    property string drawn: ""
    readonly property bool main: drawn === ""
    Component.onCompleted: drawn = UiState.centerPanel
    function go() {
        if (!UiState.centerOpen) return        // al cerrar se va con lo que tenía
        if (opacity < 0.05) { ccSw.end(); drawn = UiState.centerPanel } else if (drawn !== UiState.centerPanel || ccSw.leaving) ccSw.run(UiState.centerPanel === "" ? -1 : 1)
    }
    Connections { target: UiState; function onCenterPanelChanged() { Qt.callLater(cc.go) } function onCenterOpenChanged() { Qt.callLater(cc.go) } }
    Swap { id: ccSw; target: body; shift: cc.px(16); onSwap: cc.drawn = UiState.centerPanel }

    // Símbolo de dos colores (apagado/encendido) que se funde de uno a otro
    component Duo: Item {
        id: duo
        property string name; property real size; property bool on: false; property color off: Theme.label; property color lit: "white"
        property real t: on ? 1 : 0
        Behavior on t { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
        width: size; height: size
        Icon { name: duo.name; size: duo.size; color: duo.off; opacity: 1 - duo.t; visible: opacity > 0 }
        Icon { name: duo.name; size: duo.size; color: duo.lit; opacity: duo.t; visible: opacity > 0 }
    }
    // Texto que cambia (estado, título de lo que suena): se apaga y entra el nuevo
    component Say: Item {
        id: say
        property string text; property font font; property color color: Theme.label; property int lines: 1
        property string now
        implicitHeight: sayT.implicitHeight; height: implicitHeight
        Component.onCompleted: now = text
        onTextChanged: if (now === "" || text === "") { saySw.end(); now = text } else saySw.run(0)
        Text { id: sayT; width: parent.width; text: say.now; font: say.font; fontSizeMode: say.lines > 1 ? Text.FixedSize : Text.HorizontalFit; minimumPixelSize: Math.round(say.font.pixelSize * 0.85); color: say.color; elide: Text.ElideRight; textFormat: Text.PlainText
               lineHeight: say.lines > 1 ? 0.95 : 1; wrapMode: say.lines > 1 ? Text.Wrap : Text.NoWrap; maximumLineCount: say.lines }
        Swap { id: saySw; target: sayT; onSwap: say.now = say.text }
    }

    // ---- Piezas de macOS 27 ----
    component Badge: Rectangle {
        property string key
        opacity: cc.editing && key !== "" ? 1 : 0; visible: opacity > 0; scale: 0.6 + 0.4 * opacity
        Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
        x: -px(5); y: -px(5); width: px(20); height: width; radius: width / 2; color: Theme.tone("#5A5A5E", Theme.gray); z: 5
        Rectangle { anchors.centerIn: parent; width: px(9); height: px(2); radius: 1; color: "white" }
        MouseArea { anchors.fill: parent; anchors.margins: -px(4); onClicked: cc.toggleModule(parent.key) }
    }
    // Pastilla: círculo de 36 con icono (activo: blanco con el icono en el color de énfasis) + nombre y estado (hasta 2 líneas)
    component Pill: Item {
        id: pl
        property string icon; property string label; property string status
        property bool on: false; property bool available: true; property string key: ""
        signal toggled(); signal expand()
        width: px(140); height: px(64)
        rotation: cc.editing && key !== "" ? wob.r : 0
        Glass { anchors.fill: parent; radius: height / 2; tintBoost: cc.tileTint; shadow: false; glint: true }
        // No disponible: velo del color del cristal sobre el contenido (el cristal sigue opaco y legible en modo claro)
        Rectangle { z: 5; anchors.fill: parent; radius: height / 2; visible: opacity > 0; color: Theme.glassTintColor; opacity: pl.available ? 0 : 0.55
                    Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
        Rectangle { x: px(14); anchors.verticalCenter: parent.verticalCenter; width: px(36); height: width; radius: width / 2
                    color: pl.on ? "#FFFFFF" : Theme.tone(Qt.rgba(1, 1, 1, 0.16), Qt.rgba(0, 0, 0, 0.10))
                    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                    Duo { anchors.centerIn: parent; name: pl.icon; size: px(19); on: pl.on; lit: Theme.accent }
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "#000"; opacity: plm.pressed ? 0.16 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tPress } } }
                    MouseArea { id: plm; anchors.fill: parent; enabled: pl.available && !cc.editing; onClicked: pl.toggled() } }
        Column { x: px(56); anchors.verticalCenter: parent.verticalCenter; width: parent.width - px(66); spacing: 1
                 Text { text: pl.label; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold; width: parent.width; fontSizeMode: Text.HorizontalFit; minimumPixelSize: px(10); elide: Text.ElideRight }
                 Say { visible: now !== ""; text: pl.status; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); lines: stM.width > width * 1.15 ? 2 : 1; width: parent.width } }
        TextMetrics { id: stM; font.family: Theme.font; font.pixelSize: px(11); text: pl.status }
        MouseArea { x: px(54); width: parent.width - px(54); height: parent.height; enabled: pl.available && !cc.editing; onClicked: pl.expand() }
        KeyFocus { radius: height / 2; enabled: pl.available && !cc.editing; role: Accessible.CheckBox; on: pl.on; name: pl.label + (pl.status ? ", " + pl.status : ""); onPress: pl.toggled() }
        Badge { key: pl.key }
    }
    // Botón redondo de 64: activo, relleno blanco con el símbolo negro
    component Round: Item {
        id: rd
        property string icon; property bool on: false; property string key: ""; property string tip
        signal clicked()
        width: px(64); height: px(64)
        rotation: cc.editing && key !== "" ? wob.r : 0
        Glass { anchors.fill: parent; radius: width / 2; tintBoost: cc.tileTint; shadow: false; glint: true }
        Rectangle { anchors.fill: parent; radius: width / 2; color: "white"; opacity: rd.on ? 1 : 0; visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
        Rectangle { anchors.fill: parent; radius: width / 2; color: rd.on ? "black" : Theme.label; Behavior on color { ColorAnimation { duration: Theme.tPress } } opacity: rma.pressed ? (rd.on ? 0.14 : 0.20) : rma.containsMouse && !rd.on ? 0.10 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } } }
        Duo { anchors.centerIn: parent; name: rd.icon; size: px(24); on: rd.on; lit: "#000000" }
        MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; enabled: !cc.editing; onClicked: rd.clicked() }
        KeyFocus { radius: height / 2; enabled: !cc.editing; name: rd.tip; icon: rd.icon; onPress: rd.clicked() }
        Badge { key: rd.key }
    }
    // Deslizador de 292×64: título arriba, barra fina de 4 sin tirador entre los símbolos y, si procede, botón redondo a la derecha
    component SliderPill: Item {
        id: sp
        property string title; property string icon; property string iconMax; property real value: 0; property bool available: true; property string key: ""
        property string button: ""         // símbolo del botón de la derecha (salida de audio)
        signal moved(real v)
        signal buttonClicked()
        width: px(292); height: px(64)
        rotation: cc.editing && key !== "" ? wob.r : 0
        Glass { anchors.fill: parent; radius: px(24); tintBoost: cc.tileTint; shadow: false; glint: true }
        Text { x: px(16); y: px(19) - height / 2; text: sp.title; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold }
        // El valor cambiado desde fuera (teclas, rueda, silencio) llega deslizándose; con el ratón va pegado a él
        property real shown: value
        Behavior on shown { enabled: !trkMa.pressed; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        Item {
            anchors.fill: parent; opacity: sp.available ? 1 : 0.4
            Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            IconFade { x: px(22) - width / 2; y: px(42) - height / 2; name: sp.icon; size: px(15); color: Theme.label }
            Icon { x: parent.width - px(sp.button ? 61 : 24) - width / 2; y: px(42) - height / 2; name: sp.iconMax || sp.icon; size: px(17); color: Theme.label }
            Item {
                id: trk
                x: px(36); y: px(42) - height / 2; width: parent.width - x - px(sp.button ? 77 : 37); height: px(4)
                Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.rgba(Theme.label.r, Theme.label.g, Theme.label.b, 0.18) }
                // Al arrastrar la barra engorda un poco, como en macOS 27
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: sp.available ? Math.max(sp.shown > 0.002 ? height : 0, sp.shown * parent.width) : 0
                            height: trkMa.pressed ? px(7) : px(4); radius: height / 2; color: Theme.label
                            Behavior on height { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
                MouseArea { id: trkMa; anchors.fill: parent; anchors.margins: -px(12); enabled: sp.available && !cc.editing
                            function upd(m) { sp.moved(Math.max(0, Math.min(1, (m.x - px(12)) / (width - px(24))))) }
                            onPressed: (m) => upd(m); onPositionChanged: (m) => { if (pressed) upd(m) } 
                            onWheel: (w) => sp.moved(Math.max(0, Math.min(1, sp.value + (w.angleDelta.y > 0 ? 0.04 : -0.04)))) }
            }
        }
        Rectangle {
            visible: sp.button !== ""; x: parent.width - px(27) - width / 2; y: px(42) - height / 2; width: px(26); height: width; radius: width / 2
            color: Theme.label; opacity: spb.pressed ? 0.42 : spb.containsMouse ? 0.34 : 0.24
            Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } }
        }
        Icon { visible: sp.button !== ""; x: parent.width - px(27) - width / 2; y: px(42) - height / 2; size: px(15); name: sp.button || "audio-headphones-symbolic"; color: Theme.label
               MouseArea { id: spb; anchors.fill: parent; anchors.margins: -px(6); hoverEnabled: true; enabled: sp.available && !cc.editing; onClicked: sp.buttonClicked() } }
        Badge { key: sp.key }
    }
    // ⏪ ⏩: dos triángulos seguidos, como los controles de reproducción de macOS
    component Module: Item {
        id: mod
        default property alias content: inner.data
        property bool hot: false
        property string key: ""
        Rectangle { anchors.fill: parent; radius: px(14); color: Theme.fill; border.width: 1; border.color: Theme.separator }    // concéntrico: 26 − 12
        Item { id: inner; anchors.fill: parent; enabled: !cc.editing }
        // En edición: tiembla un poco y muestra «−» para quitarlo
        rotation: cc.editing && key !== "" ? wob.r : 0
        Rectangle {
            visible: cc.editing && mod.key !== ""
            x: -px(6); y: -px(6); width: px(20); height: width; radius: width / 2; color: Theme.tone("#5A5A5E", Theme.gray)
            Rectangle { anchors.centerIn: parent; width: px(9); height: px(2); radius: 1; color: "white" }
            MouseArea { anchors.fill: parent; anchors.margins: -px(4); onClicked: cc.toggleModule(mod.key) }
        }
    }
    component Toggle: Item {
        id: tg
        property string icon
        property string label
        property string status
        property bool on: false
        property bool available: true
        signal toggled()
        signal expand()
        height: px(44); width: parent ? parent.width : px(140)
        opacity: available ? 1 : 0.45; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Rectangle {
            id: dot; x: px(8); anchors.verticalCenter: parent.verticalCenter
            width: px(30); height: width; radius: width / 2; color: tg.on ? Theme.selection : Theme.fill
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
            Icon { anchors.centerIn: parent; name: tg.icon; size: px(16); color: tg.on ? "white" : Theme.label; Behavior on color { ColorAnimation { duration: Theme.tPress } } }
            MouseArea { anchors.fill: parent; enabled: tg.available; onClicked: tg.toggled() }
        }
        Column {
            id: txt
            anchors.left: dot.right; anchors.leftMargin: px(8); anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            Text { text: tg.label; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold; width: parent.width; elide: Text.ElideRight }
            Text { visible: text !== ""; text: tg.status; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); width: parent.width; elide: Text.ElideRight }
        }
        MouseArea { anchors.fill: txt; enabled: tg.available; onClicked: tg.expand() }
    }
    component Slider: Item {
        id: sl
        property string icon
        property string title
        property real value: 0
        property bool available: true
        signal moved(real v)
        height: px(62); width: parent.width
        opacity: available ? 1 : 0.45; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Text { x: px(14); y: px(8); text: sl.title; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold }
        Rectangle {
            id: track; x: px(12); y: px(32); width: parent.width - px(24); height: px(22); radius: height / 2; color: Theme.fill; clip: false
            Rectangle { width: Math.max(height, sl.value * parent.width); height: parent.height; radius: parent.radius; color: Theme.label; opacity: 0.92 }
            Icon { x: px(5); anchors.verticalCenter: parent.verticalCenter; name: sl.icon; size: px(13); color: Theme.tone("#1C1C1E", "white") }
            MouseArea {
                anchors.fill: parent; enabled: sl.available
                function upd(m) { sl.moved(Math.max(0, Math.min(1, m.x / width))) }
                onPressed: (m) => upd(m); onPositionChanged: (m) => { if (pressed) upd(m) }
            }
        }
    }

    QtObject { id: wob; property real r: 0 }
    SequentialAnimation {
        running: cc.editing && !Theme.reduced && Render.scaleAnimations; loops: Animation.Infinite
        onStopped: wob.r = 0
        NumberAnimation { target: wob; property: "r"; to: 0.6; duration: 110 }
        NumberAnimation { target: wob; property: "r"; to: -0.6; duration: 220 }
        NumberAnimation { target: wob; property: "r"; to: 0; duration: 110 }
    }
    Item {
      id: body
      width: cc.width; height: cc.height
      Glass { visible: !cc.main; anchors.fill: parent; radius: px(26); tintBoost: 0.30 }
      Column {
        id: mainCol
        visible: cc.main; width: px(292); spacing: px(12)

        // Filas 1-2: Wi-Fi y Bluetooth (izquierda) y En reproducción (derecha, 140×140)
        Desplegable {
          cut: false; open: cc.has("red") || cc.has("musica")
          Item {
            id: duoRow
            width: parent.width; height: px(140)
            property real t: cc.has("red") ? 1 : 0           // sin Red, la música se corre a su sitio
            property real m: cc.has("musica") ? 1 : 0
            Behavior on t { enabled: cc.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            Behavior on m { enabled: cc.visible; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
            Column {
                opacity: Math.max(0, 1.6 * duoRow.t - 0.6); visible: opacity > 0; enabled: cc.has("red"); spacing: px(12)
                Pill { key: "red"; icon: Icons.networkIcon(true, false, SystemStatus.online && !SystemStatus.wired ? SystemStatus.signalBars(SystemStatus.signal) : 3); label: qsTr("Wi-Fi"); available: SystemStatus.hasWifi
                       on: SystemStatus.wifiEnabled; status: SystemStatus.online && !SystemStatus.wired ? SystemStatus.connection : (SystemStatus.wifiEnabled ? qsTr("Activado") : qsTr("Desactivado"))
                       onToggled: SystemStatus.setWifi(!SystemStatus.wifiEnabled); onExpand: { UiState.centerPanel = "wifi"; Quick.scanWifi() } }
                Pill { icon: "bluetooth-active-symbolic"; label: qsTr("Bluetooth"); available: SystemStatus.bluetoothAvailable
                       on: SystemStatus.bluetoothOn; status: SystemStatus.bluetoothOn ? qsTr("Activado") : qsTr("Desactivado")
                       onToggled: SystemStatus.setBluetooth(!SystemStatus.bluetoothOn); onExpand: { UiState.centerPanel = "bluetooth"; Quick.scanBluetooth() } }
            }
            Item {
                x: Math.round(duoRow.t * px(152)); opacity: duoRow.m; visible: opacity > 0; enabled: cc.has("musica"); width: px(140); height: px(140)
                rotation: cc.editing ? wob.r : 0
                Glass { anchors.fill: parent; radius: px(30); tintBoost: cc.tileTint; shadow: false; glint: true }
                Rectangle { x: px(14); y: px(14); width: px(40); height: width; radius: px(8); color: Theme.label; opacity: 0.13 }
                Image { id: ccArt; opacity: status === Image.Ready && implicitWidth > 1 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                        x: px(14); y: px(14); width: px(40); height: width; asynchronous: true; smooth: true
                        source: Quick.media.art && Quick.media.art.indexOf("file://") === 0 ? "image://caratula/r" + px(8) + "@" + width + "x" + height + "/" + encodeURIComponent(decodeURIComponent(Quick.media.art.substring(7))) : "" }
                Icon { visible: Quick.media.available && ccArt.implicitWidth < 2; x: px(34) - width / 2; y: px(34) - height / 2; name: "audio-note-symbolic"; size: px(18); color: Theme.labelSecondary }
                Say { x: px(14); y: px(79) - height / 2; width: parent.width - px(28)
                       text: Quick.media.available ? Quick.media.title : qsTr("Sin contenido"); color: Theme.label
                       font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold }
                Item {
                    anchors.fill: parent; opacity: Quick.media.available ? 1 : 0.4
                    Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                    SkipGlyph { u: cc.px(100) / 100; back: true; x: px(29) - width / 2; y: px(112) - height / 2 }
                    IconFade { x: px(71) - width / 2; y: px(112) - height / 2; size: px(26); color: Theme.label
                           name: Quick.media.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic" }
                    SkipGlyph { u: cc.px(100) / 100; x: px(111) - width / 2; y: px(112) - height / 2 }
                    Repeater {
                        model: ["previous", "play-pause", "next"]
                        MouseArea { id: mcm; required property string modelData; required property int index; x: px(8) + index * px(42); y: px(94); width: px(42); height: px(36); hoverEnabled: true
                                    Rectangle { z: -1; anchors.centerIn: parent; anchors.horizontalCenterOffset: [0, 0, -px(2)][mcm.index]; width: px(36); height: width; radius: width / 2; color: Theme.label; opacity: mcm.pressed ? 0.18 : mcm.containsMouse ? 0.08 : 0
                                                Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } } }
                                    enabled: Quick.media.available && !cc.editing; onClicked: Quick.mediaCommand(modelData) }
                    }
                }
                Badge { key: "musica" }
            }
          }
        }
        // Fila 3: Red (pastilla) y Mosaico + Portapapeles (círculos)
        Desplegable { cut: false; open: cc.has("red"); Row {
            spacing: px(12)
            Pill { icon: "network-wired-symbolic"; label: qsTr("Red"); on: SystemStatus.online
                   status: SystemStatus.online ? (SystemStatus.wired ? qsTr("Ethernet") : SystemStatus.connection) : qsTr("Sin conexión")
                   onToggled: { UiState.centerPanel = "wifi"; if (SystemStatus.hasWifi) Quick.scanWifi() } onExpand: toggled() }
            Round { icon: "view-grid-symbolic"; on: Sway.tiling; onClicked: Sway.toggleTiling() }
            Round { icon: "edit-paste-symbolic"; onClicked: UiState.toggleClipboard() }
        } }
        // Fila 4: Aspecto y Captura (círculos) y Concentración (pastilla)
        Desplegable { cut: false; open: cc.has("accesos"); Row {
            spacing: px(12)
            Round { key: "accesos"; icon: "appearance-symbolic"; on: Theme.dark
                    onClicked: Settings.appearance = Theme.dark ? "light" : "dark" }
            Round { icon: "camera-photo-symbolic"; onClicked: { UiState.closePopups(); Launcher.run("bc-screenshot", []) } }
            Pill { icon: "weather-clear-night-fill-symbolic"; label: qsTr("Modos")
                   on: UiState.mode === "focus" || SystemStatus.dnd; status: on ? qsTr("Activado") : ""
                   onToggled: Settings.mode = (UiState.mode === "focus" ? "" : "focus"); onExpand: UiState.centerPanel = "focus" }
        } }
        Desplegable { cut: false; open: cc.has("pantalla"); SliderPill { key: "pantalla"; title: qsTr("Pantalla"); icon: "brightness-low-symbolic"; iconMax: "brightness-high-symbolic"
                     available: SystemStatus.hasBacklight; value: SystemStatus.brightness; onMoved: (v) => SystemStatus.setBrightness(Math.max(0.05, v)) } }
        Desplegable { cut: false; open: cc.has("sonido"); SliderPill { key: "sonido"; title: qsTr("Sonido"); icon: SystemStatus.muted || SystemStatus.volume <= 0.001 ? "audio-volume-muted-fill-symbolic" : "audio-volume-low-fill-symbolic"; iconMax: "audio-volume-high-fill-symbolic"
                     available: SystemStatus.audioAvailable; value: SystemStatus.muted ? 0 : SystemStatus.volume; onMoved: (v) => SystemStatus.setVolume(v)
                     button: "audio-output-symbolic"; onButtonClicked: { UiState.centerPanel = "sound"; Quick.scanAudio() } } }
        // Controles añadidos: círculos
        Keyed { id: kExtra; list: cc.catalog.filter(m => cc.extras.indexOf(m.k) >= 0 && cc.has(m.k)); key: "k"; linger: Theme.tSlow }
        Desplegable { cut: false; open: kExtra.list.length > 0; Item { width: parent.width; height: extraFlow.height - px(12); Flow {
            id: extraFlow
            width: parent.width + px(12)
            Repeater {
                model: kExtra.model
                Item { id: ex; required property string k; required property bool out; readonly property var modelData: kExtra.map[k]
                       property bool born: kExtra.quiet; Component.onCompleted: born = true
                       property real t: born && !out ? 1 : 0; Behavior on t { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                       width: Math.round(px(76) * t); height: px(76); opacity: Math.max(0, 1.6 * t - 0.6)
                Round { readonly property var modelData: ex.modelData; key: modelData.k; icon: modelData.i
                        on: (modelData.k === "noche" && NightLight.on) || (modelData.k === "organizador" && UiState.stageManager)
                        onClicked: {
                            const k = modelData.k
                            if (k === "noche") { cc.toggleNight(); return }
                            if (k === "organizador") { UiState.stageManager = !UiState.stageManager; return }
                            UiState.closePopups()
                            if (k === "calculadora") Launcher.run("bc-shell", ["--app", "calculator"])
                            else if (k === "notas") Launcher.run("bc-shell", ["--app", "notes"])
                            else Launcher.run("bc-shell", ["--app", "settings"]) } } }
            }
        } } }
        // Edición: controles para añadir
        Desplegable { open: cc.editing; Item {
            width: parent.width; height: addCol.height + px(12)
            Glass { anchors.fill: parent; radius: px(22); tintBoost: 0.18; shadow: false; glint: true }
            Column {
                id: addCol; x: px(6); y: px(6); width: parent.width - px(12)
                Text { padding: px(6); text: qsTr("Añadir controles"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.Bold }
                Desplegable { open: kAdd.list.length === 0; Text { padding: px(6); text: qsTr("Ya están todos"); color: Theme.hint; font.family: Theme.font; font.pixelSize: px(12) } }
                Keyed { id: kAdd; list: cc.catalog.filter(m => !cc.has(m.k)); key: "k"; linger: Theme.tSlow }
                Repeater {
                    model: kAdd.model
                    delegate: Desplegable { id: ad; required property string k; required property bool out; open: !out; arrive: !kAdd.quiet; readonly property var modelData: kAdd.map[k]; Rectangle {
                        width: addCol.width; height: px(34); radius: px(16); color: ama.pressed ? Theme.fillPressed : ama.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                        Icon { x: px(8); anchors.verticalCenter: parent.verticalCenter; name: modelData.i; size: px(15); color: Theme.label }
                        Text { x: px(32); anchors.verticalCenter: parent.verticalCenter; width: parent.width - px(70); elide: Text.ElideRight
                               text: modelData.t; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13) }
                        Rectangle { anchors.right: parent.right; anchors.rightMargin: px(8); anchors.verticalCenter: parent.verticalCenter
                                    width: px(20); height: width; radius: width / 2; color: Theme.green
                                    Text { anchors.centerIn: parent; text: "+"; color: "white"; font.pixelSize: px(15); font.weight: Font.Bold } }
                        MouseArea { id: ama; anchors.fill: parent; hoverEnabled: true; onClicked: cc.toggleModule(modelData.k) }
                    } }
                }
            }
        } }
        // «Editar controles» (pastilla centrada, como en macOS 27)
        Item {
            width: parent.width; height: px(28)
            Item {
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; height: px(26); width: editTxt.want + px(24)
                Behavior on width { enabled: cc.visible; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                Glass { visible: edFill.opacity < 1; anchors.fill: parent; radius: height / 2; tintBoost: cc.tileTint; shadow: false; glint: true }   // del mismo cristal que los controles
                Rectangle { id: edFill; anchors.fill: parent; radius: height / 2; color: Theme.accent; opacity: cc.editing ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                Rectangle { anchors.fill: parent; radius: height / 2; color: cc.editing ? "#000" : Theme.label; Behavior on color { ColorAnimation { duration: Theme.tPress } } opacity: ema.pressed ? 0.16 : ema.containsMouse && !cc.editing ? 0.08 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } } }
                TextFade { id: editTxt; anchors.centerIn: parent; text: cc.editing ? qsTr("Listo") : qsTr("Editar controles")
                       property real want: tmEdit.width
                       TextMetrics { id: tmEdit; font: editTxt.font; text: editTxt.text }
                       color: cc.editing ? "white" : Theme.label; Behavior on color { ColorAnimation { duration: Theme.tFast } }
                       font.family: Theme.font; font.pixelSize: px(12); font.weight: Font.Medium }
                MouseArea { id: ema; anchors.fill: parent; hoverEnabled: true; onClicked: cc.editing = !cc.editing }
            }
        }

      }
      // ---- Subpaneles ---------------------------------------------------------------------
      Column {
        id: subCol
        visible: !cc.main; x: px(12); y: px(12); width: px(292); spacing: px(12)
        Item {
            width: parent.width; height: px(34)
            Text { anchors.verticalCenter: parent.verticalCenter; x: px(4); color: Theme.label; font.family: Theme.font; font.pixelSize: px(15); font.weight: Font.Bold
                   text: ({ wifi: SystemStatus.hasWifi && !SystemStatus.wired ? qsTr("Wi-Fi") : qsTr("Red"), bluetooth: qsTr("Bluetooth"), focus: qsTr("Modos"), sound: qsTr("Sonido") })[cc.drawn] || "" }
            Rectangle {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: px(26); height: width; radius: width / 2; color: bkm.pressed ? Theme.fillPressed : bkm.containsMouse ? Theme.fillHover : Theme.fill
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                Icon { anchors.centerIn: parent; name: "go-previous-symbolic"; size: px(14); color: Theme.label }
                MouseArea { id: bkm; anchors.fill: parent; hoverEnabled: true; onClicked: UiState.centerPanel = "" }
            }
        }
        // La conexión en uso, con su dirección IP; un clic en un dato lo copia
        Module {
            visible: cc.drawn === "wifi"
            width: parent.width; height: netCol.height + px(12)
            NetInfo { id: net; active: UiState.centerOpen && cc.drawn === "wifi" }
            Column {
                id: netCol; x: px(6); y: px(6); width: parent.width - px(12)
                Desplegable { open: net.list.length === 0; Text { padding: px(10); text: SystemStatus.online ? qsTr("Obteniendo dirección…") : qsTr("Sin conexión"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12) } }
                Keyed { id: kNet; list: net.list.map((n, i) => ({ k: i, n: n })); key: "k"; linger: Theme.tSlow }
                Repeater {
                    model: kNet.model
                    delegate: Desplegable {
                        id: nd
                        required property string k
                        required property bool out
                        open: !out; arrive: !kNet.quiet
                        readonly property var modelData: kNet.map[k].n
                        width: netCol.width
                        Item {
                            width: parent.width; height: px(40)
                            Rectangle { x: px(6); anchors.verticalCenter: parent.verticalCenter; width: px(26); height: width; radius: width / 2; color: Theme.selection
                                        Icon { anchors.centerIn: parent; size: px(14); color: "white"; name: nd.modelData.wired ? "network-wired-symbolic" : Icons.networkIcon(true, false, SystemStatus.signalBars(SystemStatus.signal)) } }
                            Text { x: px(42); y: px(4); width: parent.width - px(50); elide: Text.ElideRight; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold
                                   text: nd.modelData.wired ? qsTr("Ethernet") : SystemStatus.connection || qsTr("Wi-Fi") }
                            Text { x: px(42); y: px(21); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); text: qsTr("Conectado") }
                        }
                        Repeater {
                            model: net.rows(nd.modelData)
                            delegate: Rectangle {
                                id: nr
                                required property var modelData
                                required property int index
                                width: nd.width; height: px(28); radius: px(8); color: nma.pressed ? Theme.fillPressed : nma.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                                Text { id: nk; x: px(10); anchors.verticalCenter: parent.verticalCenter; text: nr.modelData.k; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12) }
                                Text { anchors.right: parent.right; anchors.rightMargin: px(10); anchors.verticalCenter: parent.verticalCenter; width: parent.width - nk.implicitWidth - px(30); horizontalAlignment: Text.AlignRight; elide: Text.ElideMiddle
                                       text: copied.running ? qsTr("Copiado") : nr.modelData.v; color: copied.running ? Theme.accent : Theme.label; Behavior on color { ColorAnimation { duration: Theme.tPress } }
                                       font.family: Theme.font; font.pixelSize: px(nr.index === 0 ? 13 : 12); font.weight: nr.index === 0 ? Font.DemiBold : Font.Normal }
                                Timer { id: copied; interval: 1200 }
                                Accessible.role: Accessible.Button; Accessible.name: qsTr("Copiar %1").arg(nr.modelData.k + " " + nr.modelData.v)
                                MouseArea { id: nma; anchors.fill: parent; hoverEnabled: true; onClicked: { Quick.copyText(nr.modelData.v); copied.restart() } }
                            }
                        }
                    }
                }
                // VPN guardadas: un clic conecta o desconecta
                Repeater {
                    model: Vpn.list
                    delegate: Rectangle {
                        id: vd
                        required property var modelData
                        width: netCol.width; height: px(40); radius: px(8); color: vma.pressed ? Theme.fillPressed : vma.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                        Rectangle { x: px(6); anchors.verticalCenter: parent.verticalCenter; width: px(26); height: width; radius: width / 2; color: vd.modelData.active ? Theme.selection : Theme.fill
                                    Behavior on color { ColorAnimation { duration: Theme.tFast } }
                                    Duo { anchors.centerIn: parent; size: px(14); on: vd.modelData.active; name: "network-vpn-symbolic" } }
                        Text { x: px(42); y: px(4); width: parent.width - px(50); elide: Text.ElideRight; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold; text: vd.modelData.name }
                        Text { x: px(42); y: px(21); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); text: "VPN · " + (vd.modelData.busy ? qsTr("Conectando…") : vd.modelData.active ? qsTr("Conectado") : qsTr("Sin conexión")) }
                        Accessible.role: Accessible.Button; Accessible.name: "VPN " + vd.modelData.name
                        MouseArea { id: vma; anchors.fill: parent; hoverEnabled: true; onClicked: if (!vd.modelData.busy) Vpn.toggle(vd.modelData.uuid, !vd.modelData.active) }
                    }
                }
                Rectangle { width: parent.width; height: px(30); radius: px(8); color: nsm.pressed ? Theme.fillPressed : nsm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                            Text { x: px(10); anchors.verticalCenter: parent.verticalCenter; text: qsTr("Ajustes de red…"); color: Theme.label; font.family: Theme.font; font.pixelSize: px(13) }
                            MouseArea { id: nsm; anchors.fill: parent; hoverEnabled: true; onClicked: { UiState.closePopups(); Launcher.run("bc-shell", ["--app", "settings", "--open", "red"]) } } }
            }
        }
        Module {
            visible: cc.drawn === "wifi" && SystemStatus.hasWifi
            width: parent.width; height: Math.min(px(320), wifiCol.height + px(12))
            clip: true
            Column {
                id: wifiCol; x: px(6); y: px(6); width: parent.width - px(12)
                // Contraseña ARRIBA de la lista: al final quedaba fuera del panel (alto máximo) con muchas redes y no
                // se podía escribir. Esc la cierra; Intro conecta.
                Desplegable {
                  id: pw; open: false; property string ssid
                  Item {
                    width: wifiCol.width; height: px(40)
                    Rectangle { anchors.fill: parent; anchors.margins: px(4); radius: px(8); color: Theme.controlBg; border.width: 1; border.color: Theme.selection
                        TextInput {
                            cursorDelegate: TextCursor {}
                            id: pwIn; anchors.fill: parent; anchors.leftMargin: px(10); verticalAlignment: TextInput.AlignVCenter; echoMode: TextInput.Password
                                    color: Theme.label; font.family: Theme.font; font.pixelSize: px(13)
                                    onAccepted: { Quick.connectWifi(pw.ssid, text); text = ""; pw.open = false }
                                    Keys.onEscapePressed: { text = ""; pw.open = false }
                                    Text { x: 2; visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Contraseña de «%1»").arg(pw.ssid); color: Theme.hint; font: parent.font } } }
                  }
                }
                Desplegable { open: Quick.networks.length === 0; Text { padding: px(10); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12)
                       text: Quick.busy ? qsTr("Buscando redes…") : qsTr("No se encontraron redes") } }
                Keyed { id: kWifi; list: Quick.networks.slice(0, pw.open ? 7 : 9); key: "ssid"; linger: Theme.tSlow }
                Repeater {
                    model: kWifi.model
                    delegate: Desplegable { id: wd; required property string k; required property bool out; open: !out; arrive: !kWifi.quiet; readonly property var modelData: kWifi.map[k]; Rectangle {
                        width: wifiCol.width; height: px(34); radius: px(8); color: wma.pressed ? Theme.fillPressed : (pw.open && pw.ssid === modelData.ssid) || wma.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                        Icon { x: px(8); anchors.verticalCenter: parent.verticalCenter; size: px(15); color: modelData.active ? Theme.selection : Theme.label; Behavior on color { ColorAnimation { duration: Theme.tPress } }
                               name: Icons.networkIcon(true, false, SystemStatus.signalBars(modelData.signal)) }
                        TextFade { align: Text.AlignLeft; x: px(32); anchors.verticalCenter: parent.verticalCenter; text: modelData.ssid; color: Theme.label; font.family: Theme.font
                               font.pixelSize: px(13); font.weight: modelData.active ? Font.DemiBold : Font.Normal; width: parent.width - px(70); elide: Text.ElideRight }
                        Icon { visible: modelData.secure; anchors.right: parent.right; anchors.rightMargin: px(10); anchors.verticalCenter: parent.verticalCenter; name: Icons.lock; size: px(13); color: Theme.labelSecondary }
                        MouseArea { id: wma; anchors.fill: parent; hoverEnabled: true
                                    onClicked: { if (modelData.active) return; if (modelData.secure) { pw.ssid = modelData.ssid; pw.open = true; pwIn.forceActiveFocus() } else Quick.connectWifi(modelData.ssid) } }
                    } }
                }
            }
        }
        Module {
            visible: cc.drawn === "bluetooth"
            width: parent.width; height: Math.min(px(320), btCol.height + px(12))
            clip: true
            Column {
                id: btCol; x: px(6); y: px(6); width: parent.width - px(12)
                Desplegable { open: Quick.btDevices.length === 0; Text { padding: px(10); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12)
                       text: !SystemStatus.bluetoothAvailable ? qsTr("No hay adaptador Bluetooth") : (Quick.busy ? qsTr("Buscando dispositivos…") : qsTr("Sin dispositivos")) } }
                Keyed { id: kBt; list: Quick.btDevices.slice(0, 9); key: "mac"; linger: Theme.tSlow }
                Repeater {
                    model: kBt.model
                    delegate: Desplegable { id: bd; required property string k; required property bool out; open: !out; arrive: !kBt.quiet; readonly property var modelData: kBt.map[k]; Rectangle {
                        width: btCol.width; height: px(34); radius: px(8); color: bma.pressed ? Theme.fillPressed : bma.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                        Rectangle { x: px(6); anchors.verticalCenter: parent.verticalCenter; width: px(22); height: width; radius: width / 2
                                    color: modelData.connected ? Theme.selection : Theme.fill
                                    Behavior on color { ColorAnimation { duration: Theme.tFast } }
                                    Duo { anchors.centerIn: parent; name: "bluetooth-active-symbolic"; size: px(12); on: modelData.connected === true } }
                        Text { x: px(36); anchors.verticalCenter: parent.verticalCenter; text: modelData.name; color: Theme.label; font.family: Theme.font
                               font.pixelSize: px(13); width: parent.width - px(46); elide: Text.ElideRight }
                        MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: Quick.toggleBluetoothDevice(modelData.mac, !modelData.connected) }
                    } }
                }
            }
        }
        Module {
            visible: cc.drawn === "sound"
            width: parent.width; height: Math.min(px(320), auCol.height + px(12))
            clip: true
            Column {
                id: auCol; x: px(6); y: px(6); width: parent.width - px(12)
                Text { padding: px(8); leftPadding: px(10); bottomPadding: px(4); text: qsTr("Salida"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.Bold }
                Desplegable { open: Quick.audioOutputs.length === 0; Text { padding: px(10); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12); text: qsTr("No hay salidas de audio") } }
                Keyed { id: kOut; list: Quick.audioOutputs.slice(0, 8); linger: Theme.tSlow }
                Repeater {
                    model: kOut.model
                    delegate: Desplegable { id: od; required property string k; required property bool out; open: !out; arrive: !kOut.quiet; readonly property var modelData: kOut.map[k]; Rectangle {
                        width: auCol.width; height: px(36); radius: px(8); color: aum.pressed ? Theme.fillPressed : aum.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                        Rectangle { x: px(6); anchors.verticalCenter: parent.verticalCenter; width: px(26); height: width; radius: width / 2
                                    color: modelData.active ? Theme.selection : Theme.fill
                                    Behavior on color { ColorAnimation { duration: Theme.tFast } }
                                    Duo { anchors.centerIn: parent; name: modelData.icon; size: px(14); on: modelData.active === true } }
                        TextFade { align: Text.AlignLeft; x: px(42); anchors.verticalCenter: parent.verticalCenter; width: parent.width - px(50); elide: Text.ElideRight; text: modelData.name; color: Theme.label
                               font.family: Theme.font; font.pixelSize: px(13); font.weight: modelData.active ? Font.DemiBold : Font.Normal }
                        MouseArea { id: aum; anchors.fill: parent; hoverEnabled: true; onClicked: Quick.setAudioOutput(modelData.id) }
                    } }
                }
                // Volumen de cada app que suena
                Desplegable { open: Quick.audioApps.length > 0; Text { padding: px(8); topPadding: px(10); bottomPadding: px(4); text: qsTr("Apps"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.Bold } }
                Keyed { id: kApps; list: Quick.audioApps.slice(0, 6); linger: Theme.tSlow }
                Repeater {
                    model: kApps.model      // por clave: al arrastrar no se rehace la fila
                    delegate: Desplegable { id: apd; required property string k; required property bool out; open: !out; arrive: !kApps.quiet; Item {
                        id: apr
                        readonly property var a: kApps.map[apd.k] || ({ id: "", name: "", icon: "", volume: 0, muted: false })
                        width: auCol.width; height: px(48)
                        NotifIcon { x: px(6); anchors.verticalCenter: parent.verticalCenter; width: px(26); app: apr.a.name; icon: apr.a.icon; opacity: apr.a.muted ? 0.45 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                    MouseArea { anchors.fill: parent; onClicked: Quick.toggleAppMute(apr.a.id) }
                                    KeyFocus { name: (apr.a.muted ? qsTr("Activar el sonido de %1") : qsTr("Silenciar %1")).arg(apr.a.name); onPress: Quick.toggleAppMute(apr.a.id) } }
                        Text { x: px(42); y: px(5); width: parent.width - px(50); elide: Text.ElideRight; text: apr.a.name; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: px(12) }
                        Rectangle {
                            id: apt; x: px(42); y: px(26); width: parent.width - px(52); height: px(14); radius: height / 2; color: Theme.fill
                            property bool held: apm.pressed
                            property real mine: 0
                            readonly property real v: apr.a.muted ? 0 : held ? mine : apr.a.volume
                            property real shown: v; Behavior on shown { enabled: !apm.pressed; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                            Rectangle { visible: apt.shown > 0.002; width: Math.max(height, Math.min(1, apt.shown) * parent.width); height: parent.height; radius: height / 2; color: Theme.label; opacity: 0.92 }
                            MouseArea { id: apm; anchors.fill: parent; anchors.margins: -px(4)
                                        function upd(m) { apt.mine = Math.max(0, Math.min(1, (m.x - px(4)) / apt.width)); Quick.setAppVolume(apr.a.id, apt.mine) }
                                        onPressed: (m) => upd(m); onPositionChanged: (m) => { if (pressed) upd(m) } }
                        }
                    } }
                }
            }
        }
        Module {
            visible: cc.drawn === "focus"
            width: parent.width; height: focusCol.height + px(12)
            Column {
                id: focusCol; x: px(6); y: px(6); width: parent.width - px(12)
                Repeater {
                    model: [ { m: "focus", t: qsTr("No molestar"), i: "weather-clear-night-fill-symbolic" }, { m: "relax", t: qsTr("Relajación"), i: "weather-clear-symbolic" },
                             { m: "night", t: qsTr("Noche"), i: "weather-clear-night-symbolic" } ]
                    delegate: Rectangle {
                        required property var modelData
                        width: focusCol.width; height: px(38); radius: px(8); color: fma.pressed ? Theme.fillPressed : fma.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                        Rectangle { x: px(6); anchors.verticalCenter: parent.verticalCenter; width: px(26); height: width; radius: width / 2
                                    color: UiState.mode === modelData.m ? Theme.selection : Theme.fill
                                    Behavior on color { ColorAnimation { duration: Theme.tFast } }
                                    Duo { anchors.centerIn: parent; name: modelData.i; size: px(14); on: UiState.mode === modelData.m } }
                        Text { x: px(42); anchors.verticalCenter: parent.verticalCenter; text: modelData.t; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13) }
                        MouseArea { id: fma; anchors.fill: parent; hoverEnabled: true; onClicked: Settings.mode = (UiState.mode === modelData.m ? "" : modelData.m) }
                    }
                }
            }
        }
      }
    }
}
