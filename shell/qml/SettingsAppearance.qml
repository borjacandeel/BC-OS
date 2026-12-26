import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Aspecto (medidas de macOS 27)
Column {
    id: pageCol6
    Connections { target: win; function onDemoMenu() { hlSel.open() } }
    spacing: 10
    // Miniatura del escritorio: fondo, menú resaltado con el color de énfasis y una ventana asomando
    component Desk: Item {
        id: dk
        property bool night: false
        width: 68; height: 46
        RoundGrad { anchors.fill: parent; radius: 8; from: dk.night ? "#3B31B0" : "#9FC3FA"; to: dk.night ? "#0B0A35" : "#2C50C9" }
        Rectangle { x: 5; y: 3; width: 4; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.85) }
        Rectangle { x: 5; y: 10; width: 36; height: 6; radius: 2; color: Theme.accent }
        Rectangle { x: 20; y: 25; width: 48; height: 21; radius: 8; color: dk.night ? "#161618" : "#FFFFFF"
            Rectangle { anchors.left: parent.left; anchors.bottom: parent.bottom; width: 9; height: 9; color: parent.color }
            Row { x: 8; y: 8; spacing: 4; Repeater { model: [Theme.close, Theme.minimize, Theme.zoom]
                  Rectangle { required property color modelData; width: 6; height: 6; radius: 3; color: modelData } } } }
    }
    SettingsApp.Group {
        Item {
            width: parent.width; height: 86
            SettingsApp.Label { x: 10; y: 11; text: qsTr("Aspecto") }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 12; y: 12; spacing: 14
                Repeater {
                    model: [ { v: "light", t: qsTr("Claro") }, { v: "dark", t: qsTr("Oscuro") }, { v: "auto", t: qsTr("Automático") } ]
                    Item {
                        id: ap
                        required property var modelData
                        readonly property bool sel: Settings.appearance === modelData.v
                        width: 68; height: 66
                        Rectangle { opacity: ap.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: -3; y: -3; width: 74; height: 52; radius: 12; color: Theme.accent }
                        Desk { night: ap.modelData.v === "dark" }
                        Item { visible: ap.modelData.v === "auto"; x: 34; width: 34; height: 46; clip: true; Desk { x: -34; night: true } }
                        TextFade { anchors.horizontalCenter: parent.horizontalCenter; y: 50; text: ap.modelData.t; font.family: Theme.fontFamily; font.pixelSize: 11
                               font.weight: ap.sel ? Font.DemiBold : Font.Normal; color: ap.sel ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        MouseArea { anchors.fill: parent; onClicked: Settings.appearance = ap.modelData.v }
                    }
                }
            }
        }
        // Liquid Glass: vista previa sobre el fondo con barra de cristal y deslizador transparente ↔ tintado
        Item {
            width: parent.width; height: 232
            Line { x: 10; width: parent.width - 20 }
            SettingsApp.Label { x: 10; y: 12; text: qsTr("Liquid Glass") }
            Rectangle {
                id: lgPrev
                anchors.right: parent.right; anchors.rightMargin: 10; y: 11; width: 284; height: 180; radius: 12; color: "#33415C"
                PicFade { anchors.fill: parent; px: Qt.size(284, 180)   // Qt lo multiplica por la escala de la pantalla
                        source: win.drawn !== 6 ? "" : "image://redonda/12@284/50/" + (Settings.wallpaper !== "" ? Settings.wallpaper : ":/BCShell/assets/wallpaper-default.png") }
                component Pill: Rectangle {
                    // Tinta del cristal: oscura si el cristal está tintado o el aspecto es claro (fondo claro detrás)
                    readonly property color ink: Theme.tone("white", Theme.ink)
                    y: 8; height: 36; radius: 18
                    property real tn: Settings.glassTint; Behavior on tn { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
                    color: Theme.tone(Qt.rgba(0.10, 0.10, 0.15, 0.30 + 0.60 * tn), Qt.rgba(1, 1, 1, 0.18 + 0.62 * tn))
                    border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.28), Qt.rgba(1, 1, 1, 0.7))
                }
                Pill { x: 8; width: 74
                       Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: "document-send-symbolic"; size: 18; color: parent.ink }
                       Icon { x: 45; anchors.verticalCenter: parent.verticalCenter; name: "view-more-symbolic"; size: 18; color: parent.ink } }
                Pill { x: 89; width: 36
                       Icon { anchors.centerIn: parent; name: "edit-copy-symbolic"; size: 18; color: parent.ink } }
                Pill { x: 132; width: 145
                       Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 15; color: parent.ink; opacity: 0.75 }
                       Text { x: 31; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar"); color: parent.ink; opacity: 0.6; font.family: Theme.fontFamily; font.pixelSize: 13 } }
                Rectangle { x: parent.width - 14; y: 54; width: 10; height: 21; radius: 5; color: Qt.rgba(0, 0, 0, 0.55) }
                Item { anchors.bottom: parent.bottom; width: parent.width; height: 28; clip: true
                       Rectangle { y: -30; width: parent.width; height: 58; radius: 12; color: Theme.tone("#1E1E21", "#F2F3F7") }
                       Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Bienvenido a BC OS"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold } }
            }
            SettingsApp.GSlider { x: lgPrev.x + 31; y: 201; width: 222; dots: 3
                      value: Settings.glassTint; onMoved: (v) => Settings.glassTint = v }
            // Dos hojas superpuestas: en contorno (transparente) y rellenas (tintado)
            Item { x: lgPrev.x + 10; y: 205; width: 16; height: 13
                   Rectangle { width: 12; height: 9; radius: 3; color: "transparent"; border.width: 1; border.color: Theme.textSecondary }
                   Rectangle { x: 3; y: 3; width: 12; height: 9; radius: 3; color: Theme.cardBg; border.width: 1; border.color: Theme.textSecondary } }
            Item { x: lgPrev.x + 258; y: 205; width: 16; height: 13
                   Rectangle { width: 12; height: 9; radius: 3; color: Theme.textSecondary }
                   Rectangle { x: 2; y: 2; width: 14; height: 11; radius: 4; color: Theme.cardBg }
                   Rectangle { x: 3; y: 3; width: 12; height: 9; radius: 3; color: Theme.textSecondary } }
        }
    }
    SettingsApp.Section { text: qsTr("Tema") }
    // Colores de énfasis de macOS; «o»: el tono que guardaban las versiones anteriores
    readonly property var accents: [ { c: "#007AFF", o: Theme.blue, n: qsTr("Azul") }, { c: "#953D96", o: Theme.purple, n: qsTr("Morado") }, { c: "#F74F9E", o: Theme.pink, n: qsTr("Rosa") },
                             { c: "#E0383E", o: Theme.red, n: qsTr("Rojo") }, { c: "#F7821B", o: Theme.orange, n: qsTr("Naranja") }, { c: "#FFC726", o: Theme.yellow, n: qsTr("Amarillo") },
                             { c: "#62BA46", o: Theme.green, n: qsTr("Verde") }, { c: "#8C8C8C", o: Theme.gray, n: qsTr("Grafito") } ]
    function which(v) { const u = v.toUpperCase(); return accents.findIndex(a => a.c === u || a.o === u) }
    SettingsApp.Group {
        Item {
            width: parent.width; height: 63
            SettingsApp.Label { x: 10; y: 11; text: qsTr("Color") }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 10; y: 10; spacing: 12
                component Swatch: Item {
                    id: sc
                    property bool sel: false; property string name; property color ring
                    default property alias face: scF.data
                    signal clicked()
                    width: 24; height: 46
                    Rectangle { opacity: sc.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: -4; y: -4; width: 32; height: 32; radius: 16; color: "transparent"; border.width: 3; border.color: sc.ring }
                    Item { id: scF; width: 24; height: 24; scale: sc.sel ? 0.92 : 1; Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
                    Text { opacity: sc.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.horizontalCenter: parent.horizontalCenter; y: 28; text: sc.name; color: Theme.textSecondary
                           font.family: Theme.fontFamily; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; onClicked: sc.clicked() }
                }
                // Multicolor (el azul de BC OS); al pulsarlo se puede elegir cualquier otro color con el selector
                Swatch {
                    id: customAccent
                    sel: pageCol6.which(Settings.accent) < 0; ring: Settings.accent
                    name: Settings.accent.toUpperCase() === "#2F7BF5" ? qsTr("Multicolor") : qsTr("Personalizado")
                    onClicked: { if (!sel) Settings.accent = "#2F7BF5"; accentPop.toggle(customAccent) }
                    Canvas {
                        anchors.fill: parent
                        onPaint: { const c = getContext("2d"), r = width / 2; c.reset()
                                   const g = c.createConicalGradient(r, r, 0); for (let i = 0; i <= 6; ++i) g.addColorStop(i / 6, Qt.hsva((i / 6) % 1, 0.85, 1, 1))
                                   c.fillStyle = g; c.beginPath(); c.arc(r, r, r, 0, 2 * Math.PI); c.fill() }
                    }
                    Popover { id: accentPop; ColorPicker { value: Settings.accent; onPicked: (c) => Settings.accent = hex(c) } }
                }
                Repeater {
                    model: pageCol6.accents
                    Swatch { required property var modelData; required property int index
                             sel: pageCol6.which(Settings.accent) === index; name: modelData.n; ring: modelData.c; onClicked: Settings.accent = modelData.c
                             Rectangle { anchors.fill: parent; radius: 12; color: modelData.c } }
                }
            }
        }
        SettingsApp.Row2 { label: qsTr("Color de resaltado del texto"); value: ""
               SettingsApp.PopSel { id: hlSel; anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                        options: [qsTr("Color de énfasis")].concat(pageCol6.accents.map(a => a.n)); dots: [String(Theme.accent)].concat(pageCol6.accents.map(a => a.c))
                        current: Settings.highlight === "" ? 0 : pageCol6.which(Settings.highlight) + 1
                        onPicked: (i) => Settings.highlight = i === 0 ? "" : pageCol6.accents[i - 1].c } }
    }
    SettingsApp.Group {
        // Estilo de los iconos: dos muestras con el icono de Archivos
        Item {
            width: parent.width; height: 70
            SettingsApp.Label { x: 10; y: 11; text: qsTr("Estilo de los iconos") }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 10; y: 12; spacing: 16
                Repeater {
                    model: [ { v: "", t: qsTr("Por omisión") }, { v: "tintado", t: qsTr("Tintado") } ]
                    Item {
                        id: is
                        required property var modelData
                        readonly property bool sel: Settings.iconStyle === modelData.v
                        width: Math.ceil(isT.implicitWidth); height: 52
                        Rectangle { opacity: is.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.horizontalCenter: parent.horizontalCenter; y: -4; width: 38; height: 38; radius: 12; color: "transparent"; border.width: 3; border.color: Theme.accent }
                        Image { anchors.horizontalCenter: parent.horizontalCenter; y: -2; width: 34; height: 34; sourceSize: Qt.size(34, 34); smooth: true; mipmap: true
                                source: Quick.mini(":/BCShell/apps/system-file-manager.svg", is.modelData.v === "" ? "" : "" + AppConfig.accent) }
                        TextFade { id: isT; y: 36; text: is.modelData.t; font.family: Theme.fontFamily; font.pixelSize: 11
                               font.weight: is.sel ? Font.DemiBold : Font.Normal; color: is.sel ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: Settings.iconStyle = is.modelData.v }
                        KeyFocus { radius: 8; role: Accessible.RadioButton; on: is.sel; name: is.modelData.t; onPress: Settings.iconStyle = is.modelData.v }
                    }
                }
            }
        }
        Desplegable { open: Settings.iconStyle === "tintado"; SettingsApp.Hint { padding: 10; topPadding: 0; text: qsTr("Los iconos toman el color de énfasis.") } }
    }
    SettingsApp.Group {
        // Estilo de los widgets: cuatro miniaturas, como «Estilo de los iconos y widgets»
        Item {
            width: parent.width; height: 70
            SettingsApp.Label { x: 10; y: 11; text: qsTr("Estilo de los widgets") }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 10; y: 12; spacing: 16
                Repeater {
                    model: [ { v: "", t: qsTr("Por omisión"), a: "#3E9BFF", b: "#1459D6", s: Theme.yellow, n: "white" }, { v: "oscuro", t: qsTr("Oscuro"), a: "#2C2C30", b: "#0E0E10", s: "#FFC21F", n: "#EDEDF0" },
                             { v: "traslucido", t: qsTr("Traslúcido"), a: "#5A5A60", b: "#2B2B2F", s: "#C9C9CE", n: "#F2F2F5" }, { v: "tintado", t: qsTr("Tintado"), a: "#1B1F2A", b: "#0B0D14", s: "", n: "" } ]
                    Item {
                        id: ws
                        required property var modelData
                        readonly property bool sel: Settings.widgetStyle === modelData.v
                        readonly property color sun: modelData.s || Qt.darker(Theme.accent, 1.5)
                        readonly property color cloud: modelData.n || Theme.accent
                        width: Math.ceil(wsT.implicitWidth); height: 52
                        Rectangle { opacity: ws.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.horizontalCenter: parent.horizontalCenter; y: -4; width: 38; height: 38; radius: 12; color: "transparent"; border.width: 3; border.color: Theme.accent }
                        RoundGrad { anchors.horizontalCenter: parent.horizontalCenter; width: 30; height: 30; radius: 8; from: ws.modelData.a; to: ws.modelData.b
                            Rectangle { x: 14; y: 7; width: 9; height: 9; radius: 4.5; color: ws.sun }
                            Rectangle { x: 6; y: 15; width: 18; height: 8; radius: 4; color: ws.cloud }
                            Rectangle { x: 9; y: 11; width: 10; height: 10; radius: 5; color: ws.cloud } }
                        TextFade { id: wsT; y: 36; text: ws.modelData.t; font.family: Theme.fontFamily; font.pixelSize: 11
                               font.weight: ws.sel ? Font.DemiBold : Font.Normal; color: ws.sel ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: Settings.widgetStyle = ws.modelData.v }
                    }
                }
            }
        }
    }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Mostrar barras de desplazamiento"); value: ""
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                        readonly property var vals: ["auto", "desplazar", "siempre"]
                        options: [qsTr("Según el ratón o el trackpad"), qsTr("Al desplazarse"), qsTr("Siempre")]
                        current: Math.max(0, vals.indexOf(Settings.scrollBars)); onPicked: (i) => Settings.scrollBars = vals[i] } }
    }
}
