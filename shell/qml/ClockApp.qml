import QtQuick
import BCShell

// Reloj (como el de macOS): Hora mundial con esferas analógicas, Cronómetro con vueltas y Temporizador con anillo de
// progreso y aviso al terminar. Ciudades en ~/.local/share/bc/reloj.json.
AppWindow {
    id: win
    width: 860
    height: 600
    titlebarHeight: 52
    title: qsTr("Reloj")
    property string tab: AppConfig.openArg === "cronometro" || AppConfig.openArg === "temporizador" ? AppConfig.openArg : "mundial"
    // Hora fija (--fixed-time) para capturas; si no, la actual
    function nowMs() { return AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime).getTime() + (Date.now() - started) : Date.now() }
    readonly property double started: Date.now()
    property double now: nowMs()
    // Refresco según lo que se ve: centésimas del cronómetro a ~30 fps; temporizador en marcha 4 veces por segundo;
    // si no, una vez por segundo (segundero de las esferas). Minimizada, solo lo justo para que avise el temporizador.
    readonly property bool shown: win.visibility !== Window.Minimized && win.visibility !== Window.Hidden
    Timer {
        interval: win.shown && win.tab === "cronometro" && win.swRunning ? 33 : win.shown && win.tab === "temporizador" && win.tEnd > 0 ? 250 : 1000
        running: win.shown || win.tEnd > 0; repeat: true; onTriggered: win.now = win.nowMs()
    }

    // ---- Hora mundial -------------------------------------------------------------------------
    readonly property var catalog: [
        { n: qsTr("Madrid"), z: "Europe/Madrid" }, { n: qsTr("Canarias"), z: "Atlantic/Canary" }, { n: qsTr("Lisboa"), z: "Europe/Lisbon" },
        { n: qsTr("Londres"), z: "Europe/London" }, { n: qsTr("París"), z: "Europe/Paris" }, { n: qsTr("Berlín"), z: "Europe/Berlin" },
        { n: qsTr("Moscú"), z: "Europe/Moscow" }, { n: qsTr("Dubái"), z: "Asia/Dubai" }, { n: qsTr("Bombay"), z: "Asia/Kolkata" },
        { n: qsTr("Singapur"), z: "Asia/Singapore" }, { n: qsTr("Pekín"), z: "Asia/Shanghai" }, { n: qsTr("Tokio"), z: "Asia/Tokyo" },
        { n: qsTr("Sídney"), z: "Australia/Sydney" }, { n: qsTr("Honolulu"), z: "Pacific/Honolulu" }, { n: qsTr("Los Ángeles"), z: "America/Los_Angeles" },
        { n: qsTr("Ciudad de México"), z: "America/Mexico_City" }, { n: qsTr("Bogotá"), z: "America/Bogota" }, { n: qsTr("Nueva York"), z: "America/New_York" },
        { n: qsTr("Buenos Aires"), z: "America/Argentina/Buenos_Aires" }, { n: qsTr("São Paulo"), z: "America/Sao_Paulo" }
    ]
    property var cities: []
    function load() {
        try { cities = JSON.parse(Quick.readData("reloj") || "null") || [] } catch (e) { cities = [] }
        if (!cities.length) cities = [catalog[0], catalog[17], catalog[11]]
    }
    function save() { Quick.writeData("reloj", JSON.stringify(cities)) }
    function addCity(c) { if (cities.some(x => x.z === c.z)) return; const l = cities.slice(); l.push(c); cities = l; save() }
    function removeCity(z) { cities = cities.filter(x => x.z !== z); save() }
    function two(n) { return ("0" + n).slice(-2) }
    function diffText(t) {
        const day = t.dayDiff < 0 ? qsTr("Ayer") : t.dayDiff > 0 ? qsTr("Mañana") : qsTr("Hoy")
        if (!t.diffMin) return day
        const h = Math.abs(t.diffMin) / 60, hs = Number.isInteger(h) ? h : h.toFixed(1).replace(".", ",")
        return day + ", " + (t.diffMin > 0 ? "+" : "−") + qsTr("%1 h").arg(hs)
    }
    Component.onCompleted: load()

    // ---- Cronómetro (tiempo acumulado mientras corre) ----------------------------------------------
    property bool swRunning: false
    property double swBase: 0          // ms acumulados antes del último inicio
    property double swStart: 0
    property var laps: []              // ms de cada vuelta (la más reciente primero)
    readonly property double swMs: swBase + (swRunning ? now - swStart : 0)
    function swToggle() { if (swRunning) { swBase += now - swStart; swRunning = false } else { swStart = now; swRunning = true } }
    function swLap() {
        if (!swRunning) { swBase = 0; laps = []; return }
        const done = laps.reduce((a, b) => a + b, 0), l = laps.slice(); l.unshift(swMs - done); laps = l
    }
    function fmt(ms, cs) {
        const t = Math.max(0, Math.floor(ms)), m = Math.floor(t / 60000), s = Math.floor(t / 1000) % 60, c = Math.floor(t / 10) % 100
        return two(m) + ":" + two(s) + (cs ? "," + two(c) : "")
    }

    // ---- Temporizador -------------------------------------------------------------------------
    property int tH: 0
    property int tM: 5
    property int tS: 0
    property double tTotal: 0
    property double tEnd: 0            // instante final (corriendo) o 0
    property double tLeftPaused: 0     // restante en pausa
    readonly property bool tActive: tEnd > 0 || tLeftPaused > 0
    readonly property double tLeft: tEnd > 0 ? Math.max(0, tEnd - now) : tLeftPaused
    function tStart() { tTotal = (tH * 3600 + tM * 60 + tS) * 1000; if (tTotal <= 0) return; tEnd = now + tTotal; tLeftPaused = 0 }
    function tPause() { if (tEnd > 0) { tLeftPaused = tEnd - now; tEnd = 0 } else if (tLeftPaused > 0) { tEnd = now + tLeftPaused; tLeftPaused = 0 } }
    function tCancel() { tEnd = 0; tLeftPaused = 0 }
    onTLeftChanged: if (tEnd > 0 && tLeft <= 0) {
        tEnd = 0
        Sounds.play("notify")
        Notifications.push(qsTr("Reloj"), qsTr("Temporizador"), qsTr("El tiempo ha terminado."), "", 8000)
    }
    function hms(ms) {
        const t = Math.ceil(ms / 1000), h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = t % 60
        return (h ? h + ":" + two(m) : two(m)) + ":" + two(s)
    }

    titlebarContent: [
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter
            width: seg.width + 6; height: 28; radius: 8; color: Theme.tileFill
            Row {
                id: seg; x: 3; anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: [ { k: "mundial", t: qsTr("Hora mundial") }, { k: "cronometro", t: qsTr("Cronómetro") }, { k: "temporizador", t: qsTr("Temporizador") } ]
                    Rectangle {
                        required property var modelData
                        width: st.implicitWidth + 26; height: 22; radius: 6
                        color: win.tab === modelData.k ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : "white") : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                        Text { id: st; anchors.centerIn: parent; text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12
                               font.weight: win.tab === modelData.k ? Font.DemiBold : Font.Normal }
                        MouseArea { anchors.fill: parent; onClicked: win.tab = modelData.k }
                    }
                }
            }
        },
        Rectangle {
            id: addBtn
            visible: win.tab === "mundial"
            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
            width: 30; height: 26; radius: 7; color: addM.containsMouse || cityPop.open ? Theme.tileFill : "transparent"
            Text { anchors.centerIn: parent; text: "+"; color: Theme.textSecondary; font.pixelSize: 20; font.letterSpacing: Theme.track(20) }
            MouseArea { id: addM; anchors.fill: parent; hoverEnabled: true; onClicked: cityPop.toggle(addBtn) }
        }
    ]

    // Esfera analógica (también la usan el Dock y los widgets con otro tamaño)
    component Dial: Item {
        id: dial
        property real h: 0
        property real m: 0
        property real s: 0
        property bool night: false
        property real size: 120
        width: size; height: size
        Rectangle { anchors.fill: parent; radius: width / 2; color: dial.night ? "#1C1C1E" : "#F5F5F7"
                    border.width: 1; border.color: dial.night ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10) }
        Repeater {
            model: 12
            Rectangle {
                required property int index
                x: dial.width / 2 - width / 2; y: dial.height * 0.06
                width: index % 3 === 0 ? dial.size * 0.025 : dial.size * 0.015; height: dial.size * (index % 3 === 0 ? 0.09 : 0.06); radius: width / 2
                color: dial.night ? "#EBEBF0" : "#3A3A3C"
                transform: Rotation { origin.x: width / 2; origin.y: dial.height / 2 - dial.height * 0.06; angle: index * 30 }
            }
        }
        Item {
            anchors.fill: parent
            rotation: (dial.h % 12 + dial.m / 60) * 30
            Rectangle { x: parent.width / 2 - width / 2; y: parent.height * 0.24; width: dial.size * 0.045; height: parent.height * 0.29; radius: width / 2
                        color: dial.night ? "white" : "#1C1C1E"; antialiasing: true }
        }
        Item {
            anchors.fill: parent
            rotation: (dial.m + dial.s / 60) * 6
            Rectangle { x: parent.width / 2 - width / 2; y: parent.height * 0.10; width: dial.size * 0.032; height: parent.height * 0.43; radius: width / 2
                        color: dial.night ? "white" : "#1C1C1E"; antialiasing: true }
        }
        Item {
            anchors.fill: parent
            rotation: dial.s * 6
            Rectangle { x: parent.width / 2 - width / 2; y: parent.height * 0.08; width: Math.max(1, dial.size * 0.012); height: parent.height * 0.52; radius: width / 2
                        color: "#FF9F0A"; antialiasing: true }
        }
        Rectangle { anchors.centerIn: parent; width: dial.size * 0.07; height: width; radius: width / 2; color: "#FF9F0A"
                    border.width: dial.size * 0.015; border.color: dial.night ? "#1C1C1E" : "#F5F5F7" }
    }

    // ---- Hora mundial ---------------------------------------------------------------------------
    GridView {
        id: worldGrid
        visible: win.tab === "mundial"
        anchors.fill: parent; anchors.margins: 24
        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 200))); cellHeight: 240
        model: win.cities
        delegate: Item {
            required property var modelData
            width: worldGrid.cellWidth; height: worldGrid.cellHeight
            readonly property var t: Quick.zoneTime(modelData.z, win.now)
            Dial { anchors.horizontalCenter: parent.horizontalCenter; y: 8; size: 132; h: t.h; m: t.m; s: t.s; night: t.h < 7 || t.h >= 19 }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter; y: 154; spacing: 2
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.n; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: win.diffText(t); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: t.h + ":" + win.two(t.m); color: Theme.textPrimary; font.family: Theme.displayFor(22); font.pixelSize: 22; font.letterSpacing: Theme.track(22); font.weight: Font.Light }
            }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; onClicked: win.removeCity(modelData.z) }
        }
    }
    Popover {
        id: cityPop
        Column {
            width: 220; spacing: 6
            Text { text: qsTr("Añadir ciudad"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
            ListView {
                id: cityList
                width: parent.width; height: 260; clip: true
                OverlayScroll { flick: cityList }
                model: win.catalog.filter(c => !win.cities.some(x => x.z === c.z))
                delegate: Rectangle {
                    required property var modelData
                    width: cityList.width; height: 26; radius: 5; color: chm.containsMouse ? Theme.accent : "transparent"
                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: modelData.n; color: chm.containsMouse ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    MouseArea { id: chm; anchors.fill: parent; hoverEnabled: true; onClicked: { win.addCity(modelData); cityPop.hide() } }
                }
            }
        }
    }

    component RoundBtn: Rectangle {
        id: rb
        property string text
        property color tint: Theme.textPrimary
        property bool filled: false
        signal clicked()
        width: 86; height: 86; radius: 43
        color: filled ? Qt.rgba(tint.r, tint.g, tint.b, Theme.dark ? 0.28 : 0.18) : (Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06))
        scale: rbm.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Theme.dur(110); easing.type: Easing.OutCubic } }
        opacity: enabled ? 1 : 0.4
        Text { anchors.centerIn: parent; width: parent.width - 14; horizontalAlignment: Text.AlignHCenter; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10
               text: rb.text; color: rb.filled ? rb.tint : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
        MouseArea { id: rbm; anchors.fill: parent; enabled: rb.enabled; onClicked: rb.clicked() }
    }

    // ---- Cronómetro -----------------------------------------------------------------------------
    Item {
        visible: win.tab === "cronometro"
        anchors.fill: parent
        TabularText {
            anchors.horizontalCenter: parent.horizontalCenter; y: 40
            text: win.fmt(win.swMs, true); color: Theme.textPrimary
            font.family: Theme.displayFor(86); font.pixelSize: 86; font.letterSpacing: Theme.track(86); font.weight: Font.Light
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; y: 170; spacing: parent.width * 0.3
            RoundBtn { text: win.swRunning ? qsTr("Vuelta") : qsTr("Restablecer"); enabled: win.swRunning || win.swMs > 0; onClicked: win.swLap() }
            RoundBtn { text: win.swRunning ? qsTr("Detener") : qsTr("Iniciar"); filled: true; tint: win.swRunning ? "#FF453A" : "#30D158"; onClicked: win.swToggle() }
        }
        ListView {
            id: lapList
            x: parent.width * 0.15; y: 290; width: parent.width * 0.7; height: parent.height - y - 16; clip: true
            OverlayScroll { flick: lapList }
            model: win.swMs > 0 ? [win.swMs - win.laps.reduce((a, b) => a + b, 0)].concat(win.laps) : []
            readonly property real best: win.laps.length > 1 ? Math.min.apply(null, win.laps) : -1
            readonly property real worst: win.laps.length > 1 ? Math.max.apply(null, win.laps) : -1
            delegate: Item {
                required property real modelData
                required property int index
                width: lapList.width; height: 38
                readonly property color ink: index > 0 && modelData === lapList.best ? "#30D158" : index > 0 && modelData === lapList.worst ? "#FF453A" : Theme.textPrimary
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Theme.hairline }
                Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Vuelta %1").arg(win.laps.length + 1 - index); color: parent.ink; font.family: Theme.fontFamily; font.pixelSize: 14 }
                Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: win.fmt(modelData, true); color: parent.ink; font.family: Theme.fontFamily; font.pixelSize: 14 }
            }
        }
    }

    // ---- Temporizador ---------------------------------------------------------------------------
    Item {
        visible: win.tab === "temporizador"
        anchors.fill: parent
        // Elegir la duración
        Column {
            visible: !win.tActive
            anchors.horizontalCenter: parent.horizontalCenter; y: 60; spacing: 26
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 18
                Repeater {
                    model: [ { k: "tH", t: qsTr("horas"), max: 23 }, { k: "tM", t: qsTr("min"), max: 59 }, { k: "tS", t: qsTr("s"), max: 59 } ]
                    Column {
                        required property var modelData
                        spacing: 6
                        Stepper { fieldWidth: 64; value: win[modelData.k]; from: 0; to: modelData.max; wrap: true; digits: 2; onEdited: (v) => win[modelData.k] = v }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.t; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    }
                }
            }
            // Duraciones rápidas
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 14
                Repeater {
                    model: [1, 3, 5, 10, 15, 30]
                    Rectangle {
                        required property int modelData
                        width: 64; height: 64; radius: 32; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
                        border.width: win.tH === 0 && win.tM === modelData && win.tS === 0 ? 2 : 0; border.color: "#FF9F0A"
                        Column { anchors.centerIn: parent
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 18; font.letterSpacing: Theme.track(18); font.weight: Font.DemiBold }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("min"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 10 } }
                        MouseArea { anchors.fill: parent; onClicked: { win.tH = 0; win.tM = modelData; win.tS = 0 } }
                    }
                }
            }
            RoundBtn { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Iniciar"); filled: true; tint: "#30D158"
                       enabled: win.tH + win.tM + win.tS > 0; onClicked: win.tStart() }
        }
        // En marcha: anillo que se vacía
        Item {
            visible: win.tActive
            anchors.fill: parent
            Canvas {
                id: ring
                anchors.horizontalCenter: parent.horizontalCenter; y: 30
                width: Math.min(300, parent.height - 160); height: width
                property real frac: win.tTotal > 0 ? win.tLeft / win.tTotal : 0
                property color track: Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.07)
                onFracChanged: requestPaint(); onTrackChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d"), r = width / 2 - 8; c.reset(); c.lineWidth = 9; c.lineCap = "round"
                    c.strokeStyle = track; c.beginPath(); c.arc(width / 2, height / 2, r, 0, 2 * Math.PI); c.stroke()
                    c.strokeStyle = "#FF9F0A"; c.beginPath(); c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * frac); c.stroke()
                }
                TabularText { anchors.centerIn: parent; text: win.hms(win.tLeft); color: Theme.textPrimary; font.family: Theme.displayFor(ring.width * 0.2); font.pixelSize: ring.width * 0.2; font.weight: Font.Light }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: ring.y + ring.height + 20; spacing: ring.width * 0.5
                RoundBtn { text: qsTr("Cancelar"); onClicked: win.tCancel() }
                RoundBtn { text: win.tEnd > 0 ? qsTr("Pausa") : qsTr("Reanudar"); filled: true; tint: win.tEnd > 0 ? "#FF9F0A" : "#30D158"; onClicked: win.tPause() }
            }
        }
    }

    // Capturas: BC_DEMO=reloj-cronometro | reloj-temporizador
    Timer {
        running: AppConfig.demo.startsWith("reloj-"); interval: 200
        onTriggered: {
            if (AppConfig.demo === "reloj-cronometro") { win.tab = "cronometro"; win.swBase = 83470; win.laps = [21380, 19840, 22950] }
            else if (AppConfig.demo === "reloj-temporizador") { win.tab = "temporizador"; win.tTotal = 300000; win.tLeftPaused = 187000 }
        }
    }
    Connections { target: AppActions; function onActionInvoked(a) { if (a === "close") win.closeRequested() } }
}
