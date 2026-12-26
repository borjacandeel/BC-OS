import QtQuick
import BCShell

// Reloj (como el de macOS): Hora mundial con esferas analógicas, Cronómetro con vueltas y Temporizador con anillo de
// progreso y aviso al terminar. Ciudades en ~/.local/share/bc/reloj.json.
AppWindow {
    id: win
    width: 860
    height: 600
    minimumWidth: 580 + 2 * sh; minimumHeight: 480 + 2 * sh       // en menos, los botones del temporizador quedan fuera
    titlebarHeight: 52
    title: qsTr("Reloj")
    property string tab: AppConfig.openArg === "cronometro" || AppConfig.openArg === "temporizador" ? AppConfig.openArg : "mundial"
    // Lo que se ve: cambia cuando la página anterior ya se ha apagado
    property string drawn: ""
    onTabChanged: if (drawn !== tab) { const o = ["mundial", "cronometro", "temporizador"]; pageSw.run(o.indexOf(tab) > o.indexOf(drawn) ? 1 : -1) }
    Swap { id: pageSw; target: page; shift: 20; onSwap: win.drawn = win.tab }
    readonly property color go: Theme.tone(Theme.green, "#168035")          // en claro, el verde del sistema no se lee sobre blanco
    readonly property color wait: Theme.tone(Theme.orange, "#C46A00")
    // Hora fija (--fixed-time) para capturas; si no, la actual
    function nowMs() { return AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime).getTime() + (Date.now() - started) : Date.now() }
    readonly property double started: Date.now()
    property double now: nowMs()
    // Refresco según lo que se ve: centésimas del cronómetro a ~30 fps; temporizador en marcha 4 veces por segundo;
    // si no, una vez por segundo (segundero de las esferas). Minimizada, solo lo justo para que avise el temporizador.
    readonly property bool shown: win.visibility !== Window.Minimized && win.visibility !== Window.Hidden
    Timer {
        interval: win.shown && win.drawn === "cronometro" && win.swRunning ? 33 : win.shown && win.drawn === "temporizador" && win.tEnd > 0 ? Math.max(40, Math.min(250, win.tTotal / 700)) : 1000      // el anillo avanza sin escalones aunque dure poco
       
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
        const h = Math.abs(t.diffMin) / 60, hs = Number.isInteger(h) ? h : Theme.dec(h, 1)
        return day + ", " + (t.diffMin > 0 ? "+" : "−") + qsTr("%1 h").arg(hs)
    }
    Component.onCompleted: { drawn = tab; load() }

    // ---- Cronómetro (tiempo acumulado mientras corre) ----------------------------------------------
    property bool swRunning: false
    property double swBase: 0          // ms acumulados antes del último inicio
    property double swStart: 0
    property var laps: []              // ms de cada vuelta (la más reciente primero)
    readonly property double swMs: swBase + (swRunning ? now - swStart : 0)
    function swToggle() { if (swRunning) { swBase += now - swStart; swRunning = false } else { swStart = now; swRunning = true } }
    function swLap() {
        if (!swRunning) { swBase = 0; laps = []; return }
        now = nowMs(); const done = laps.reduce((a, b) => a + b, 0), l = laps.slice(); l.unshift(swMs - done); laps = l
    }
    function fmt(ms, cs) {
        const t = Math.max(0, Math.floor(ms)), m = Math.floor(t / 60000), s = Math.floor(t / 1000) % 60, c = Math.floor(t / 10) % 100
        return two(m) + ":" + two(s) + (cs ? (Theme.english ? "." : ",") + two(c) : "")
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
        Segmented {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter
            current: win.tab; onPicked: (k) => win.tab = k
            options: [ { k: "mundial", t: qsTr("Hora mundial") }, { k: "cronometro", t: qsTr("Cronómetro") }, { k: "temporizador", t: qsTr("Temporizador") } ]
        },
        ToolBtn { id: addBtn; opacity: win.tab === "mundial" ? 1 : 0; visible: opacity > 0; enabled: win.tab === "mundial"; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                  icon: "list-add-symbolic"; on: cityPop.open; onClicked: cityPop.toggle(addBtn) }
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
        Rectangle { anchors.fill: parent; radius: width / 2; color: dial.night ? "#1C1C1E" : Theme.paper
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
            Behavior on rotation { RotationAnimation { duration: Theme.d(260); direction: RotationAnimation.Shortest; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }   // tic con muelle, sin saltar
            Rectangle { x: parent.width / 2 - width / 2; y: parent.height * 0.08; width: Math.max(1, dial.size * 0.012); height: parent.height * 0.52; radius: width / 2
                        color: Theme.orange; antialiasing: true }
        }
        // El eje: dos círculos de medidas pares y enteras (uno solo con borde salía cuadrado sin gráfica)
        Rectangle { anchors.centerIn: parent; width: hub.width + 2 * Math.max(1, Math.round(dial.size * 0.015)); height: width; radius: width / 2; color: dial.night ? "#1C1C1E" : Theme.paper }
        Rectangle { id: hub; anchors.centerIn: parent; width: 2 * Math.max(1, Math.round(dial.size * 0.02)); height: width; radius: width / 2; color: Theme.orange }
    }

    Item {
    id: page; anchors.fill: parent
    // ---- Hora mundial ---------------------------------------------------------------------------
    GridView {
        id: worldGrid
        visible: win.drawn === "mundial"
        Keyed { id: kc; list: win.cities; key: "z"; view: worldGrid }
        add: Transition { enabled: !kc.quiet; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.tSlow } NumberAnimation { property: "scale"; from: 0.9; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth } }
        remove: Transition { enabled: !kc.quiet; NumberAnimation { property: "opacity"; to: 0; duration: Theme.tFast } NumberAnimation { property: "scale"; to: 0.9; duration: Theme.tFast } }
        displaced: Transition { enabled: !kc.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { properties: "opacity,scale"; to: 1; duration: Theme.tFast } }
        // Con muchas ciudades se desplaza bajo la barra y se funde en los bordes (se partía contra el filo de la ventana)
        anchors.fill: parent; leftMargin: 24; rightMargin: 24; topMargin: 24; bottomMargin: 8; clip: contentHeight > height - 32
        EdgeFade { flick: worldGrid; visible: worldGrid.visible }
        OverlayScroll { flick: worldGrid }
        readonly property real roomW: width - 48
        cellWidth: Math.floor(roomW / Math.max(1, Math.floor(roomW / 200))); cellHeight: 240
        model: kc.model
        delegate: Item {
            required property string k
            readonly property var modelData: kc.map[k]
            width: worldGrid.cellWidth; height: worldGrid.cellHeight
            readonly property var t: Quick.zoneTime(modelData.z, win.now)
            Dial { anchors.horizontalCenter: parent.horizontalCenter; y: 8; size: 132; h: t.h; m: t.m; s: t.s; night: t.h < 7 || t.h >= 19 }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter; y: 154; spacing: 2
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.n; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: win.diffText(t); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 5         // «9:41 a. m.»: la hora grande y lo demás pequeño, sobre la misma línea
                    readonly property var said: Theme.hour(win.two(t.h) + ":" + win.two(t.m)).split(/[ \u202f](.*)/)
                    Text { id: big; text: parent.said[0]; color: Theme.textPrimary; font.family: Theme.displayFor(22); font.pixelSize: 22; font.weight: Font.Light }
                    Text { visible: text !== ""; anchors.baseline: big.baseline; text: parent.said[1] || ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                }
            }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; onClicked: win.removeCity(modelData.z) }
        }
    }
    component RoundBtn: Rectangle {
        id: rb
        property string text
        property color tint: Theme.textPrimary
        property bool filled: false
        signal clicked()
        width: 86; height: 86; radius: 43
        color: filled ? Qt.rgba(tint.r, tint.g, tint.b, Theme.mix(0.28, 0.18)) : Theme.tone(Qt.rgba(1, 1, 1, 0.10), Qt.rgba(0, 0, 0, 0.06))
        Behavior on color { ColorAnimation { duration: Theme.cBase } }
        scale: rbm.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        opacity: enabled ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        TextFade { anchors.centerIn: parent; fit: rb.width - 14; text: rb.text; color: rb.filled ? rb.tint : Theme.textPrimary
                   Behavior on color { ColorAnimation { duration: Theme.cBase } }
                   font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
        MouseArea { id: rbm; anchors.fill: parent; enabled: rb.enabled; onClicked: rb.clicked() }
        KeyFocus { name: rb.text; onPress: rb.clicked() }
    }

    // ---- Cronómetro -----------------------------------------------------------------------------
    Item {
        visible: win.drawn === "cronometro"
        anchors.fill: parent
        TabularText {
            anchors.horizontalCenter: parent.horizontalCenter; y: 40
            text: win.fmt(win.swMs, true); soft: !win.swRunning; color: Theme.textPrimary
            font.family: Theme.displayFor(86); font.pixelSize: 86; font.letterSpacing: Theme.track(86); font.weight: Font.Light
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; y: 170; spacing: parent.width * 0.3
            RoundBtn { text: win.swRunning ? qsTr("Vuelta") : qsTr("Restablecer"); enabled: win.swRunning || win.swMs > 0; onClicked: win.swLap() }
            RoundBtn { text: win.swRunning ? qsTr("Detener") : qsTr("Iniciar"); filled: true; tint: win.swRunning ? Theme.red : win.go; onClicked: win.swToggle() }
        }
        FluidList {
            id: lapList
            x: parent.width * 0.15; y: 290; width: parent.width * 0.7; height: parent.height - y - 16; clip: true
            OverlayScroll { flick: lapList }
            EdgeFade { flick: lapList }
            // Una fila por número de vuelta: la que corre cambia de cifra sin volver a crear la lista 30 veces por segundo
            readonly property bool any: win.swMs > 0
            list: { const l = []; if (any) for (let n = win.laps.length + 1; n > 0; --n) l.push(n); return l }
            key: ""
            readonly property double done: win.laps.reduce((a, b) => a + b, 0)
            readonly property real best: win.laps.length > 1 ? Math.min.apply(null, win.laps) : -1
            readonly property real worst: win.laps.length > 1 ? Math.max.apply(null, win.laps) : -1
            delegate: Item {
                id: lap
                required property string k
                readonly property int at: win.laps.length + 1 - Number(k)       // 0: la que corre
                property real modelData: 0
                Binding on modelData { when: lap.at >= 0 && lapList.any; value: lap.at > 0 ? win.laps[lap.at - 1] || 0 : win.swMs - lapList.done; restoreMode: Binding.RestoreNone }
                width: lapList.width; height: 38
                property color ink: at > 0 && modelData === lapList.best ? win.go : at > 0 && modelData === lapList.worst ? Theme.red : Theme.textPrimary
                Behavior on ink { ColorAnimation { duration: Theme.cBase } }
                Line { width: parent.width }
                Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Vuelta %1").arg(lap.k); color: parent.ink; font.family: Theme.fontFamily; font.pixelSize: 14 }
                TabularText { soft: false; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: win.fmt(lap.modelData, true); color: lap.ink; font.family: Theme.fontFamily; font.pixelSize: 14 }
            }
        }
    }

    // ---- Temporizador ---------------------------------------------------------------------------
    Item {
        id: timerPage
        visible: win.drawn === "temporizador"
        anchors.fill: parent
        // Elegir la duración ↔ en marcha, con un fundido; al irse conserva lo último que marcaba
        property bool running: false
        readonly property bool active: win.tActive
        onActiveChanged: if (visible) timerSw.run(0); else running = active
        Component.onCompleted: running = active
        Swap { id: timerSw; target: timerBody; onSwap: timerPage.running = win.tActive }
        property double rest: 0
        Binding on rest { when: win.tActive; value: win.tLeft; restoreMode: Binding.RestoreNone }
        Item {
        id: timerBody; anchors.fill: parent
        // Elegir la duración
        Column {
            visible: !timerPage.running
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
                        width: 64; height: 64; radius: 32; color: qm.pressed ? Theme.fillPressed : qm.containsMouse ? Theme.fillHover : Theme.toolFill
                        Behavior on color { ColorAnimation { duration: Theme.cFast } }
                        border.width: 2; border.color: win.tH === 0 && win.tM === modelData && win.tS === 0 ? Theme.orange : Theme.off(Theme.orange)
                        Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
                        Column { anchors.centerIn: parent
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.letterSpacing: Theme.track(18); font.weight: Font.DemiBold }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("min"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 10 } }
                        MouseArea { id: qm; anchors.fill: parent; hoverEnabled: true; onClicked: { win.tH = 0; win.tM = modelData; win.tS = 0 } }
                    }
                }
            }
            RoundBtn { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Iniciar"); filled: true; tint: win.go
                       enabled: win.tH + win.tM + win.tS > 0; onClicked: win.tStart() }
        }
        // En marcha: anillo que se vacía
        Item {
            visible: timerPage.running
            anchors.fill: parent
            Canvas {
                id: ring
                anchors.horizontalCenter: parent.horizontalCenter; y: 30
                width: Math.min(300, parent.height - 160); height: width
                property real frac: win.tTotal > 0 ? timerPage.rest / win.tTotal : 0
                property color track: Theme.tone(Qt.rgba(1, 1, 1, 0.10), Qt.rgba(0, 0, 0, 0.07))
                onFracChanged: requestPaint(); onTrackChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d"), r = width / 2 - 8; c.reset(); c.lineWidth = 9; c.lineCap = "round"
                    c.strokeStyle = track; c.beginPath(); c.arc(width / 2, height / 2, r, 0, 2 * Math.PI); c.stroke()
                    c.strokeStyle = Theme.orange; c.beginPath(); c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * frac); c.stroke()
                }
                TabularText { anchors.centerIn: parent; text: win.hms(timerPage.rest); color: Theme.textPrimary; font.family: Theme.displayFor(ring.width * 0.2); font.pixelSize: ring.width * 0.2; font.weight: Font.Light }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: ring.y + ring.height + 20; spacing: ring.width * 0.5
                RoundBtn { text: qsTr("Cancelar"); onClicked: win.tCancel() }
                RoundBtn { text: win.tLeftPaused > 0 ? qsTr("Reanudar") : qsTr("Pausa"); filled: true; tint: !(win.tLeftPaused > 0) ? win.wait : win.go; onClicked: win.tPause() }
            }
        }
    }
    }
    }

    Popover {
        id: cityPop
        Column {
            width: 220; spacing: 6
            Text { text: qsTr("Añadir ciudad"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
            // Dentro de un Item propio: la barra de desplazamiento y el fundido pasan a ser hermanos de la lista, y en la columna
            // ocupaban otro tanto (el globo salía el doble de alto, por fuera de la ventana)
            Item { width: parent.width; height: 260
            ListView {
                id: cityList
                anchors.fill: parent; clip: true
                EdgeFade { flick: cityList; color: Theme.tone(Qt.rgba(0.16, 0.16, 0.18, 1), Qt.rgba(0.98, 0.98, 0.99, 1)) }
                OverlayScroll { flick: cityList }
                model: win.catalog.filter(c => !win.cities.some(x => x.z === c.z))
                delegate: Rectangle {
                    required property var modelData
                    width: cityList.width; height: 26; radius: 6; color: chm.containsMouse ? Theme.accent : Theme.off(Theme.accent); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: modelData.n; color: chm.containsMouse ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 13 }
                    MouseArea { id: chm; anchors.fill: parent; hoverEnabled: true; onClicked: { cityPop.hide(); win.addCity(modelData) } }      // en este orden: al añadirla se rehace la lista y esta fila deja de existir
                }
            }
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
    Connections { target: AppActions; function onOpenAsked(o) { if (["mundial", "cronometro", "temporizador"].indexOf(o) >= 0) win.tab = o } function onActionInvoked(a) { if (a === "close") win.closeRequested() } }
}
