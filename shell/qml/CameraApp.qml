import QtQuick
import QtQuick.Window
import BCShell

// Cámara: la imagen ocupa la ventana y los mandos van encima. Foto, tira de cuatro, vídeo con sonido y lector de códigos QR;
// temporizador, ampliación, espejo, cuadrícula y efectos en directo. El motor es Camera (src/camera.h).
AppWindow {
    id: win
    width: 960 + 2 * sh
    height: 540 + 2 * sh
    minimumWidth: 560 + 2 * sh
    minimumHeight: 420 + 2 * sh
    title: qsTr("Cámara")
    edgeFade: false
    allDark: true

    readonly property bool live: Camera.state === "viva"
    readonly property bool rec: Camera.recording
    property var ui: { try { return JSON.parse(Quick.readData("camara-vista") || "{}") } catch (e) { return ({}) } }
    function saveUi(c) { ui = Object.assign({}, ui, c); Quick.writeData("camara-vista", JSON.stringify(ui)) }
    readonly property var modes: [ { k: "video", t: qsTr("Vídeo") }, { k: "foto", t: qsTr("Foto") }, { k: "cuatro", t: qsTr("Cuatro") }, { k: "codigo", t: qsTr("Código QR") } ]
    property string mode: "foto"
    readonly property int modeAt: modes.findIndex(m => m.k === mode)
    function setMode(k) { if (k === mode || rec) return; stopCount(); mode = k; found = null; if (k === "codigo") tray.open = false }
    onModeChanged: Camera.scan(mode === "codigo")
    property string last: ""                   // la última que se hizo
    property bool lastVideo: false
    property var found: null                   // lo que dice el código QR
    readonly property var names: ({ "": qsTr("Original"), "intenso": qsTr("Intenso"), "intenso-calido": qsTr("Cálido"), "intenso-frio": qsTr("Frío"), "dramatico": qsTr("Dramático"), "mono": qsTr("Mono"), "noir": qsTr("Noir"), "sepia": qsTr("Sepia"), "termica": qsTr("Térmica"), "rayos-x": qsTr("Rayos X"), "pop": qsTr("Pop"),
                                    "espejo": qsTr("Espejo"), "abombar": qsTr("Abombar"), "contraer": qsTr("Contraer"), "remolino": qsTr("Remolino"), "ojo-de-pez": qsTr("Ojo de pez"), "tunel": qsTr("Túnel") })

    Component.onCompleted: { const o = AppConfig.openArg; if (modes.some(m => m.k === o)) mode = o; Camera.start(); keys.forceActiveFocus(); if (AppConfig.demo !== "") demo.start() }
    onCloseRequested: Camera.stop()
    // Capturas: BC_DEMO=camara-efectos | camara-remolino… | camara-grabar | camara-cuenta
    Timer { id: demo; interval: 900; onTriggered: { const d = AppConfig.demo.replace("camara-", ""); if (d === "efectos") tray.open = true; else if (win.names[d] !== undefined) { Camera.effect = d; tray.open = true } else if (d === "grabar") { win.mode = "video"; win.press() } else if (d === "cuenta") { win.saveUi({ timer: 3 }); win.press() } } }

    Connections {
        target: Camera
        function onTaken(path, video) { win.last = path; win.lastVideo = video; if (video) thumb.pop() }
        function onFailed(what) { hud.say(what === "video" ? qsTr("No se ha podido grabar el vídeo") : qsTr("No se ha podido guardar la foto")) }
        function onScanned(code) { if (win.mode === "codigo") win.found = Camera.meaning(code) }
        function onRecordingChanged() { if (Camera.recording) clock.from = Date.now(); }
        function onCounted(n) { win.stripAt = n }
        function onStateChanged() { if (Camera.state !== "viva") { win.stopCount(); win.found = null } }
    }

    // ---- Disparar ------------------------------------------------------------------------------------------------
    property int count: 0                      // cuenta atrás que se ve
    property int left: 0                       // fotos que faltan de la tira
    property int stripAt: 0
    readonly property bool busy: count > 0 || left > 0
    function press() {
        if (!live) return
        if (rec) { pic.copy(view); lastVideo = true; Camera.finish(); return }
        if (busy) { stopCount(); return }
        if (mode === "codigo") { if (found) useCode(); return }
        left = mode === "cuatro" ? 4 : 1; stripAt = 0
        const wait = ui.timer || (mode === "cuatro" ? 3 : 0); if (wait) { count = wait; tick.restart() } else fire()
    }
    function stopCount() { tick.stop(); again.stop(); count = 0; left = 0; stripAt = 0; Camera.forgetStrip() }
    function fire() {
        count = 0
        if (mode === "video") { left = 0; Camera.record(); return }
        Camera.shoot(mode === "cuatro" ? 4 : 1); Sounds.play("screenshot"); flash.restart(); fly.go()
        left--; if (left > 0) again.restart()
    }
    Timer { id: tick; interval: 1000; repeat: true; onTriggered: { win.count--; if (win.count <= 0) { stop(); win.fire() } } }
    Timer { id: again; interval: 700; onTriggered: { win.count = 2; tick.restart() } }
    function useCode() {
        const c = found; if (!c) return
        if (c.kind === "wifi") { Quick.connectWifi(c.ssid, c.password); hud.say(qsTr("Conectando a «%1»…").arg(c.ssid)) } else if (c.kind === "codigo") Launcher.launch("contrasenas", c.url)
        else if (c.kind === "texto") { Quick.copyText(c.text); hud.say(qsTr("Copiado")) } else Quick.open(c.url)
    }
    function codeLabel(c) { return !c ? "" : c.kind === "web" ? qsTr("Abrir %1").arg(c.text) : c.kind === "wifi" ? qsTr("Conectar a «%1»").arg(c.text) : c.kind === "codigo" ? qsTr("Añadir a Contraseñas") : c.kind === "correo" ? qsTr("Escribir a %1").arg(c.text) : c.kind === "telefono" ? qsTr("Llamar al %1").arg(c.text) : qsTr("Copiar: %1").arg(c.text.length > 60 ? c.text.slice(0, 60) + "…" : c.text) }
    function openLast() { if (last === "") Launcher.launch("fotos"); else if (lastVideo) Quick.open(last); else Launcher.launch("fotos", last) }

    component T: Text { color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13 }
    // Botón redondo de cristal oscuro, como los de la cámara del teléfono
    component Glass: Rectangle {
        id: g
        property string icon
        property string text: ""
        property bool on: false
        property string tip: ""
        signal hit()
        width: text !== "" ? gt.implicitWidth + 24 : height; height: 44; radius: height / 2
        color: on ? "white" : Qt.rgba(gm.pressed ? 0.35 : 0.12, gm.pressed ? 0.35 : 0.12, gm.pressed ? 0.37 : 0.13, gm.containsMouse ? 0.72 : 0.55); border.width: 1; border.color: Qt.rgba(1, 1, 1, on ? 0 : 0.14); Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
        opacity: enabled ? 1 : 0.4; scale: gm.pressed ? 0.93 : 1
        Behavior on color { ColorAnimation { duration: Theme.cFast } }
        Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSnappy } }
        Icon { visible: g.icon !== ""; anchors.centerIn: parent; name: g.icon; size: Math.round(g.height * 0.45); color: g.on ? "#1C1C1E" : "white"; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        T { id: gt; visible: g.text !== ""; anchors.centerIn: parent; text: g.text; color: g.on ? "#1C1C1E" : "white"; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.weight: Font.DemiBold; font.pixelSize: 12 }
        MouseArea { id: gm; anchors.fill: parent; hoverEnabled: true; onClicked: g.hit() }
        KeyFocus { name: g.tip || g.text; onPress: g.hit() }
        Tip { text: g.tip }
    }

    titlebarContent: Row {
        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
        opacity: win.rec || !win.live ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        Glass { id: timerBtn; height: 34; visible: win.mode !== "codigo"; icon: win.ui.timer ? "" : "camera-timer-symbolic"; text: win.ui.timer ? qsTr("%1 s").arg(win.ui.timer) : ""; on: !!win.ui.timer; tip: qsTr("Temporizador")
                onHit: menu.drop(timerBtn, [[0, qsTr("Sin temporizador")], [3, qsTr("3 segundos")], [5, qsTr("5 segundos")], [10, qsTr("10 segundos")]].map(o => ({ label: o[1], cmd: String(o[0] + 100), checked: (win.ui.timer || 0) === o[0] })), (c) => { win.stopCount(); win.saveUi({ timer: parseInt(c) - 100 }) }, true) }
        Glass { id: optBtn; height: 34; icon: "photo-adjust-symbolic"; tip: qsTr("Opciones"); onHit: menu.drop(optBtn, win.options(), win.option, true) }
    }
    function options() {
        const l = []
        if (Camera.devices.length > 1) l.push({ label: qsTr("Cámara"), items: Camera.devices.map(d => ({ label: d.t, cmd: "cam:" + d.k, checked: d.k === Camera.device })) })
        l.push({ label: qsTr("Resolución"), items: [{ label: qsTr("Automática"), cmd: "size:", checked: Camera.size === "" }, { sep: true }].concat(Camera.sizes.map(s => ({ label: s.t, cmd: "size:" + s.k, checked: s.k === Camera.size }))) }, { sep: true },
               { label: qsTr("Imagen en espejo"), cmd: "mirror", checked: Camera.mirror }, { label: qsTr("Cuadrícula"), cmd: "grid", checked: !!ui.grid }, { label: qsTr("Grabar el sonido"), cmd: "mic", checked: Camera.mic }, { sep: true }, { label: qsTr("Abrir la carpeta"), cmd: "folder" })
        return l
    }
    function option(c) {
        if (c === "mirror") Camera.mirror = !Camera.mirror; else if (c === "grid") saveUi({ grid: !ui.grid }); else if (c === "mic") Camera.mic = !Camera.mic; else if (c === "folder") Launcher.launch("archivos", Camera.folder(mode === "video"))
        else if (c.indexOf("cam:") === 0) Camera.device = c.slice(4); else if (c.indexOf("size:") === 0) Camera.size = c.slice(5)
    }

    cover: Item {
        id: stage
        anchors.fill: parent
        Rectangle { anchors.fill: parent; radius: win.corner; color: "black" }
        CameraView {
            id: view
            anchors.fill: parent; source: Camera; radius: win.corner
            opacity: win.live && ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
        }
        // Cuadrícula de tercios
        Item {
            anchors.fill: parent; opacity: win.ui.grid && win.live && win.mode !== "codigo" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            Repeater { model: 2; Rectangle { required property int index; x: Math.round(parent.width * (index + 1) / 3); width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, 0.35) } }
            Repeater { model: 2; Rectangle { required property int index; y: Math.round(parent.height * (index + 1) / 3); height: 1; width: parent.width; color: Qt.rgba(1, 1, 1, 0.35) } }
        }
        MouseArea { anchors.fill: parent; onClicked: { keys.forceActiveFocus(); tray.open = false } onDoubleClicked: win.toggleZoom()
                    onWheel: (w) => { if (!win.rec && win.live) win.zoomBy(w.angleDelta.y / 120 * 0.15) } }
        PinchHandler { target: null; enabled: win.live && !win.rec; property real z0: 1; onActiveChanged: if (active) z0 = Camera.zoom; onActiveScaleChanged: if (active) win.zoomTo(z0 * activeScale) }

        // Marco del lector de códigos
        Item {
            id: aim
            anchors.centerIn: parent; anchors.verticalCenterOffset: -30; width: Math.min(parent.width, parent.height) * 0.46 * (win.found ? 0.86 : 1); height: width
            Behavior on width { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            opacity: win.mode === "codigo" && win.live ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            Repeater { model: 4
                       Item { required property int index; width: 34; height: 34; x: index % 2 ? aim.width - 34 : 0; y: index > 1 ? aim.height - 34 : 0; rotation: [0, 90, 270, 180][index]; clip: true
                              Rectangle { width: 80; height: 80; radius: 18; color: "transparent"; border.width: 4; border.color: win.found ? "#FFD60A" : "white"; Behavior on border.color { ColorAnimation { duration: Theme.cBase } } } } }
        }
        Glass { id: codeBtn; z: 1; height: 40; anchors.horizontalCenter: parent.horizontalCenter; y: Math.min(bar.y - 8, aim.y + aim.height + 22); text: win.codeLabel(shownCode); property var shownCode: null; on: true; enabled: !!win.found && win.mode === "codigo"; opacity: enabled ? 1 : 0; visible: opacity > 0; onHit: win.useCode()
                Connections { target: win; function onFoundChanged() { if (win.found) codeBtn.shownCode = win.found } } }

        // Sin imagen: por qué y qué hacer
        Column {
            id: none
            readonly property string s: Camera.state
            property string said: ""           // no cambia mientras se va
            onSChanged: if (s !== "viva" && s !== "abriendo" && s !== "apagada") said = s
            anchors.centerIn: parent; width: Math.min(380, parent.width - 60); spacing: 8; opacity: s === said && said !== "" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "camera-video-symbolic"; size: 58; color: Qt.rgba(1, 1, 1, 0.45) }
            T { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; font.pixelSize: 19; font.weight: Font.Bold; font.letterSpacing: Theme.track(19)
                text: none.said === "sin-camara" ? qsTr("No se encuentra ninguna cámara") : none.said === "ocupada" ? qsTr("Otra app está usando la cámara") : none.said === "sin-permiso" ? qsTr("No hay permiso para usar la cámara") : none.said === "sin-formato" ? qsTr("Esta cámara no es compatible") : qsTr("Se ha perdido la cámara") }
            T { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; lineHeight: 1.12; color: Qt.rgba(1, 1, 1, 0.6)
                text: none.said === "sin-camara" ? qsTr("Conecta una por USB y aparecerá sola. En una máquina virtual, actívala en Dispositivos ▸ Cámaras web.") : none.said === "ocupada" ? qsTr("Ciérrala y la imagen volverá sola.") : none.said === "sin-permiso" ? qsTr("Tu usuario no puede abrirla. Cierra la sesión y vuelve a entrar.") : none.said === "sin-formato" ? qsTr("No ofrece ningún formato de imagen conocido.") : qsTr("Comprueba el cable: volverá en cuanto conteste.") }
        }

        // Fundido de abajo para que los mandos se lean sobre cualquier imagen
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Math.min(220, parent.height * 0.5); radius: win.corner; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.62) } } }
        Rectangle { width: parent.width; height: 90; radius: win.corner; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.42) } GradientStop { position: 1; color: "transparent" } } }

        // Efectos en directo
        Item {
            id: tray
            property bool open: false
            onOpenChanged: if (open) Camera.sampling = true; else keys.forceActiveFocus()
            readonly property bool wanted: open && win.live && !win.rec
            width: parent.width; height: 104; y: bar.y - (wanted ? height + 2 : height - 26); opacity: wanted ? 1 : 0; visible: opacity > 0
            onVisibleChanged: if (!visible) Camera.sampling = false
            Behavior on y { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            ListView {
                id: fx
                readonly property real full: count * 112 - 8
                width: Math.min(parent.width - 24, full + 16); height: parent.height; anchors.horizontalCenter: parent.horizontalCenter; orientation: ListView.Horizontal; spacing: 8; leftMargin: 8; rightMargin: 8; clip: true; model: Camera.effects; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 0
                currentIndex: Math.max(0, Camera.effects.indexOf(Camera.effect)); highlightRangeMode: ListView.ApplyRange; preferredHighlightBegin: 120; preferredHighlightEnd: width - 230; highlightMoveDuration: Theme.tSlow; highlightFollowsCurrentItem: true
                delegate: Item {
                    id: fxi
                    required property string modelData
                    readonly property bool on: Camera.effect === modelData
                    width: 104; height: 100
                    Rectangle { x: -1; y: 5; width: 106; height: 72; radius: 13; color: "transparent"; border.width: 2; border.color: "white"; opacity: fxi.on ? 1 : 0; scale: fxi.on ? 1 : 0.94; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } } }
                    CameraView { x: 3; y: 9; width: 98; height: 64; radius: 9; sample: true; effect: fxi.modelData; source: tray.visible ? Camera : null; scale: fxm.pressed ? 0.95 : 1; Behavior on scale { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } } }
                    TextFade { y: 81; width: parent.width; elide: Text.ElideRight; text: win.names[fxi.modelData] || fxi.modelData; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: fxi.on ? Font.Bold : Font.Medium; color: fxi.on ? "white" : Qt.rgba(1, 1, 1, 0.75); Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    MouseArea { id: fxm; anchors.fill: parent; onClicked: Camera.effect = fxi.modelData }
                    KeyFocus { name: win.names[fxi.modelData] || ""; on: fxi.on; onPress: Camera.effect = fxi.modelData }
                }
            }
            WheelHandler { onWheel: (w) => fx.contentX = Math.max(-8, Math.min(fx.contentWidth - fx.width + 8, fx.contentX - (w.angleDelta.y || w.angleDelta.x) * 0.8)) }
        }

        // ---- Mandos -------------------------------------------------------------------------------------------------
        Item {
            id: bar
            width: Math.min(parent.width - 40, 620); height: 124; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - height
            enabled: win.live; opacity: win.live ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
            // Modo: la fila se desliza hasta dejar el elegido en el centro
            Item {
                id: wheel
                anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(600, parent.width); height: 28; clip: true; opacity: win.rec ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                Rectangle { anchors.centerIn: parent; height: 26; radius: 13; width: (modeRow.now ? modeRow.now.width : 40) + 4; color: Qt.rgba(0.12, 0.12, 0.13, 0.55); Behavior on width { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } }
                Row {
                    id: modeRow
                    readonly property Item now: modeRep.count > win.modeAt && win.modeAt >= 0 ? modeRep.itemAt(win.modeAt) : null
                    height: parent.height; x: now ? Math.round(wheel.width / 2 - now.x - now.width / 2) : 0; Behavior on x { enabled: wheel.set; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                    Repeater { id: modeRep; model: win.modes
                               Item { id: mi; required property var modelData; readonly property bool on: win.mode === modelData.k; width: Math.ceil(mt.implicitWidth) + 24; height: 28
                                      T { id: mt; anchors.centerIn: parent; text: mi.modelData.t; font.weight: Font.DemiBold; color: mi.on ? "#FFD60A" : Qt.rgba(1, 1, 1, mm.containsMouse ? 1 : 0.82); Behavior on color { ColorAnimation { duration: Theme.cBase } } }
                                      MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; onClicked: win.setMode(mi.modelData.k) } KeyFocus { name: mi.modelData.t; on: mi.on; onPress: win.setMode(mi.modelData.k) } } }
                }
                property bool set: false; Timer { running: true; interval: 60; onTriggered: wheel.set = true }
            }
            // Ampliación
            Glass { anchors.right: shutter.left; anchors.rightMargin: 26; anchors.verticalCenter: shutter.verticalCenter; height: 34; width: 46; visible: opacity > 0; opacity: win.rec ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } enabled: !win.rec; tip: qsTr("Ampliar"); text: (Math.round(Camera.zoom * 10) / 10).toLocaleString(Qt.locale(AppConfig.language), "f", Math.round(Camera.zoom * 10) % 10 ? 1 : 0) + "×"; onHit: win.zoomTo(Camera.zoom < 1.95 ? 2 : 1, true) }
            // Disparador
            Item {
                id: shutter
                anchors.horizontalCenter: parent.horizontalCenter; y: 38; width: 66; height: 66
                Rectangle { anchors.fill: parent; radius: 33; color: Qt.rgba(0, 0, 0, 0.18); border.width: 4; border.color: "white" }
                Rectangle {
                    id: core
                    property real d: win.rec ? 28 : shM.pressed ? 48 : 52
                    property real q: win.rec ? 1 : 0          // 0 redondo, 1 cuadrado
                    anchors.centerIn: parent; width: d; height: d; radius: d / 2 + (7 - d / 2) * q; color: win.mode === "video" ? "#FF3B30" : win.mode === "codigo" && !win.found ? Qt.rgba(1, 1, 1, 0.45) : "white"
                    Behavior on d { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                    Behavior on q { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                    Behavior on color { ColorAnimation { duration: Theme.cBase } }
                    T { anchors.centerIn: parent; text: win.left > 0 && win.mode === "cuatro" ? win.left : "4"; color: "#1C1C1E"; font.pixelSize: 21; font.weight: Font.Bold; opacity: win.mode === "cuatro" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
                }
                MouseArea { id: shM; anchors.fill: parent; onClicked: { win.press(); keys.forceActiveFocus() } }
                KeyFocus { name: win.rec ? qsTr("Parar") : win.mode === "video" ? qsTr("Grabar") : qsTr("Hacer foto"); onPress: win.press() }
            }
            // Lo último que se hizo
            Item {
                id: thumb
                anchors.left: parent.left; anchors.verticalCenter: shutter.verticalCenter; width: 52; height: 52
                function pop() { popA.restart() }
                Rectangle { anchors.fill: parent; radius: 12; color: Qt.rgba(1, 1, 1, 0.10); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.25); opacity: pic.ready ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } Icon { anchors.centerIn: parent; name: "folder-pictures-symbolic"; size: 22; color: Qt.rgba(1, 1, 1, 0.8) } }
                Rectangle { anchors.fill: parent; anchors.margins: -2; radius: 14; color: "white"; opacity: pic.ready ? 0.95 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
                CameraView { id: pic; anchors.fill: parent; radius: 12; sample: true }
                Icon { visible: win.lastVideo && pic.ready; anchors.centerIn: parent; name: "media-playback-start-symbolic"; size: 20; color: "white" }
                scale: thM.pressed ? 0.94 : 1; Behavior on scale { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
                SequentialAnimation { id: popA; NumberAnimation { target: thumb; property: "scale"; to: 1.12; duration: Theme.tFast } NumberAnimation { target: thumb; property: "scale"; to: 1; duration: Theme.tBase; easing: Theme.springBouncy } }
                MouseArea { id: thM; anchors.fill: parent; onClicked: win.openLast() }
                KeyFocus { name: qsTr("Ver la última"); onPress: win.openLast() }
            }
            Glass { anchors.right: parent.right; anchors.verticalCenter: shutter.verticalCenter; icon: "photo-filters-symbolic"; tip: qsTr("Efectos"); on: tray.open || Camera.effect !== ""; enabled: !win.rec && win.mode !== "codigo"; onHit: tray.open = !tray.open }
        }

        // Grabando
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; y: 12; width: recT.width + 40; height: 28; radius: 14; color: "#E0FF3B30"; opacity: win.rec ? 1 : 0; visible: opacity > 0; scale: win.rec ? 1 : 0.9
            Behavior on opacity { NumberAnimation { duration: Theme.tBase } } Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
            Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 5; color: "white"; SequentialAnimation on opacity { running: win.rec && !Theme.reducedMotion; loops: Animation.Infinite; NumberAnimation { to: 0.25; duration: 700 } NumberAnimation { to: 1; duration: 700 } } }
            T { id: recT; x: 28; anchors.verticalCenter: parent.verticalCenter; font.weight: Font.DemiBold; Component.onCompleted: Theme.tabular(this); text: { const s = clock.secs; return (s >= 3600 ? Math.floor(s / 3600) + ":" : "") + String(Math.floor(s / 60) % 60).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0") } }
        }
        Timer { id: clock; property double from: 0; property int secs: 0; interval: 250; repeat: true; running: win.rec; triggeredOnStart: true; onTriggered: secs = Math.max(0, Math.floor((Date.now() - from) / 1000)) }

        // Cuenta atrás
        T {
            id: num
            property int n: win.count
            property int shown: 0
            onNChanged: if (n > 0) { shown = n; numA.restart() }
            anchors.centerIn: parent; anchors.verticalCenterOffset: -30; text: shown; font.family: Theme.displayFor(150); font.pixelSize: 150; font.weight: Font.Bold; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.25); opacity: 0; visible: opacity > 0
            SequentialAnimation { id: numA; ParallelAnimation { NumberAnimation { target: num; property: "opacity"; from: 0; to: 0.96; duration: 140 } NumberAnimation { target: num; property: "scale"; from: 1.3; to: 1; duration: 300; easing: Theme.springSmooth } } PauseAnimation { duration: 380 } NumberAnimation { target: num; property: "opacity"; to: 0; duration: 180 } }
        }
        // Cuántas van de la tira
        Row { anchors.horizontalCenter: parent.horizontalCenter; y: 22; spacing: 8; opacity: win.mode === "cuatro" && win.left > 0 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
              Repeater { model: 4; Rectangle { required property int index; width: 9; height: 9; radius: 5; color: index < win.stripAt ? "#FFD60A" : Qt.rgba(1, 1, 1, 0.45); Behavior on color { ColorAnimation { duration: Theme.cFast } } } } }

        // Destello y foto que vuela a la esquina
        CameraView {
            id: ghost
            property real t: 0
            readonly property point to: { t; return thumb.mapToItem(stage, 0, 0) }
            sample: t > 0; visible: fly.running
            x: to.x * t; y: to.y * t; width: stage.width + (52 - stage.width) * t; height: stage.height + (52 - stage.height) * t; radius: win.corner + (12 - win.corner) * t
        }
        SequentialAnimation { id: fly; function go() { ghost.t = 0; ghost.copy(view); restart() } PauseAnimation { duration: 120 } NumberAnimation { target: ghost; property: "t"; from: 0; to: 1; duration: Theme.d(460); easing.type: Easing.InOutCubic } ScriptAction { script: { pic.copy(ghost); thumb.pop() } } }
        Rectangle { id: white; anchors.fill: parent; radius: win.corner; color: "white"; opacity: 0; visible: opacity > 0; SequentialAnimation { id: flash; NumberAnimation { target: white; property: "opacity"; to: 0.92; duration: 50 } NumberAnimation { target: white; property: "opacity"; to: 0; duration: Theme.d(380); easing.type: Easing.OutQuad } } }

        Rectangle {
            id: hud
            property bool up: false
            function say(t) { hudT.text = t; up = true; hudOff.restart() }
            Timer { id: hudOff; interval: 2200; onTriggered: hud.up = false }
            anchors.horizontalCenter: parent.horizontalCenter; y: 58; width: Math.ceil(hudT.implicitWidth) + 32; height: 34; radius: 17; color: Qt.rgba(0.12, 0.12, 0.13, 0.86); opacity: up ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            T { id: hudT; anchors.centerIn: parent; font.weight: Font.Medium }
        }
    }
    PopMenu { id: menu; edge: win.sh }

    function zoomTo(z, glide) { if (glide) { zoomA.to = z; zoomA.restart() } else { zoomA.stop(); Camera.zoom = z } }
    function zoomBy(d) { zoomTo(Camera.zoom * (1 + d)) }
    NumberAnimation { id: zoomA; target: Camera; property: "zoom"; duration: Theme.d(320); easing.type: Easing.InOutCubic }
    Item {
        id: keys
        focus: true
        Keys.onPressed: (e) => {
            if (e.isAutoRepeat && e.key === Qt.Key_Space) { e.accepted = true; return }
            if (e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.press()
            else if (e.key === Qt.Key_Escape) { if (win.busy) win.stopCount(); else if (tray.open) tray.open = false; else return }
            else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) { const d = e.key === Qt.Key_Right ? 1 : -1; if (tray.open) Camera.effect = Camera.effects[Math.max(0, Math.min(Camera.effects.length - 1, Camera.effects.indexOf(Camera.effect) + d))]; else win.setMode(win.modes[Math.max(0, Math.min(3, win.modeAt + d))].k) }
            else if (e.key === Qt.Key_Plus) win.zoomTo(Math.min(4, Camera.zoom + 0.5), true); else if (e.key === Qt.Key_Minus) win.zoomTo(Math.max(1, Camera.zoom - 0.5), true); else return
            e.accepted = true
        }
    }
    function act(a) {
        if (a === "shoot") press(); else if (a === "effects") { if (live && !rec && mode !== "codigo") tray.open = !tray.open } else if (a === "last") openLast(); else if (a.indexOf("mode-") === 0) setMode(a.slice(5)); else if (a === "prefs") { if (live && !rec) menu.drop(optBtn, options(), option, true) } else if (["mirror", "grid", "mic", "folder"].indexOf(a) >= 0) option(a)
    }
    Shortcut { sequence: "Ctrl+E"; onActivated: win.act("effects") }
    Shortcut { sequence: "Ctrl+,"; onActivated: win.act("prefs") }
    Repeater { model: 4; Item { required property int index; Shortcut { sequence: "Ctrl+" + (index + 1); onActivated: win.setMode(win.modes[index].k) } } }
    Connections { target: AppActions; function onOpenAsked(o) { if (win.modes.some(m => m.k === o)) win.setMode(o) } function onActionInvoked(a) { win.act(a) } }
}
