import QtQuick
import QtQuick.Window
import BCShell

// Recuerdos (Vista previa): tarjetas por fecha y, al abrir una, pase de diapositivas con acercamiento lento y fundidos
Item {
    id: mv
    property bool up: false
    property var list: null              // null = buscando
    property var now: null               // recuerdo que se está viendo
    property int at: 0
    property bool playing: true
    readonly property color bg: flush && now === null ? ((Window.window && Window.window.awake !== undefined ? Window.window.awake : Window.active) ? Theme.windowBg : Theme.windowBgInactive) : "#101014"
    property bool flush: false           // pegada a una barra lateral: solo se redondea la esquina derecha
    function url(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
    visible: opacity > 0.01
    opacity: up ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    function open(dir) { up = true; now = null; if (list === null) lab.findMemories(dir) }
    function close() { if (now) now = null; else up = false }
    function play(m) { now = m; at = 0; playing = true; a.show(0); a.opacity = 1; b.opacity = 0; front = a; bar.restart() }
    function go(d) { if (!now) return; const n = now.paths.length; at = (at + d + n) % n; const next = front === a ? b : a; next.show(at); next.z = 1; front.z = 0; next.opacity = 1; const old = front; front = next; fade.old = old; fade.restart(); if (playing) bar.restart() }
    property Item front: a
    ImageLab { id: lab; onMemoriesReady: (l) => mv.list = l }
    Item { anchors.fill: parent; clip: true; Rectangle { y: -Theme.radiusWindow; x: mv.flush ? -Theme.radiusWindow : 0; width: parent.width - x; height: parent.height + Theme.radiusWindow; radius: Theme.radiusWindow; color: mv.bg } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }

    // ———— Tarjetas ————
    Flickable {
        id: fl
        anchors.fill: parent; opacity: mv.now === null ? 1 : 0; visible: opacity > 0; enabled: mv.now === null; clip: true; contentHeight: col.height + 40
        Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        OverlayScroll { flick: fl }
        Column {
            id: col; x: mv.flush ? 18 : 28; y: mv.flush ? 6 : 22; width: fl.width - 2 * x; spacing: 18
            Text { visible: !mv.flush; text: qsTr("Recuerdos"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 26; font.weight: Font.Bold }
            Text { opacity: mv.list === null || mv.list.length === 0 ? 1 : 0; visible: opacity > 0; height: mv.list === null || mv.list.length === 0 ? implicitHeight : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                   color: mv.flush ? Theme.textSecondary : Qt.rgba(1, 1, 1, 0.6); font.family: Theme.fontFamily; font.pixelSize: 13
                   text: mv.list === null ? qsTr("Buscando fotos…") : qsTr("Aún no hay fotos suficientes en Imágenes para crear recuerdos") }
            Grid {
                id: grid
                columns: Math.max(1, Math.floor((col.width + 16) / 236)); spacing: 16
                opacity: mv.list && mv.list.length > 0 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
                Repeater {
                    model: mv.list || []
                    Item {
                        id: card
                        required property var modelData
                        width: (col.width - (grid.columns - 1) * 16) / grid.columns; height: width * 0.72
                        Item {
                            anchors.fill: parent; clip: true
                            Rectangle { anchors.fill: parent; color: Theme.tileFill }
                            Image { opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                                    anchors.fill: parent; source: mv.url(card.modelData.paths[0]); sourceSize: Qt.size(k, k); fillMode: Image.PreserveAspectCrop; asynchronous: true; autoTransform: true
                                    readonly property int k: Screen.devicePixelRatio > 1.6 ? 1024 : 640
                                    scale: cm.containsMouse ? 1.05 : 1; Behavior on scale { NumberAnimation { duration: Theme.tSlower; easing: Theme.springSmooth } } }
                            Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0.45; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.72) } } }
                        }
                        // Esquinas redondeadas sin máscara: marco del color del fondo
                        Rectangle { anchors.fill: parent; anchors.margins: -8; radius: 24; color: "transparent"; border.width: 8; border.color: mv.bg }
                        Column {
                            x: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 12; width: parent.width - 28; spacing: 1
                            Text { width: parent.width; elide: Text.ElideRight; text: card.modelData.title; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold }
                            Text { text: card.modelData.subtitle + " · " + (card.modelData.count === 1 ? qsTr("1 foto") : qsTr("%1 fotos").arg(card.modelData.count)); color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.fontFamily; font.pixelSize: 11 }
                        }
                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: mv.play(card.modelData) }
                    }
                }
            }
        }
    }

    // ———— Pase ————
    component Slide: Item {
        id: sl
        anchors.fill: parent; opacity: 0; clip: true
        property int n: 0
        function show(i) { n = i; im.source = mv.now ? mv.url(mv.now.paths[i]) : ""; k = 0; kb.restart() }
        property real k: 0
        NumberAnimation { id: kb; target: sl; property: "k"; from: 0; to: 1; duration: 6200; easing.type: Easing.Linear; paused: running && !mv.playing }
        Image {
            id: im
            width: parent.width; height: parent.height; fillMode: Image.PreserveAspectCrop; asynchronous: true; autoTransform: true; smooth: true
            sourceSize: Qt.size(Math.ceil(mv.width * 1.15), 0)
            // Acercamiento y desplazamiento lentos, con dirección distinta en cada foto
            readonly property bool inn: sl.n % 2 === 0
            scale: 1.02 + 0.10 * (inn ? sl.k : 1 - sl.k)
            x: (sl.n % 3 - 1) * parent.width * 0.022 * (sl.k - 0.5) * 2; y: (sl.n % 4 < 2 ? 1 : -1) * parent.height * 0.015 * (sl.k - 0.5) * 2
        }
    }
    Item {
        id: show
        anchors.fill: parent; anchors.margins: 10; opacity: mv.now !== null ? 1 : 0; visible: opacity > 0; enabled: mv.now !== null
        Slide { id: a }
        Slide { id: b }
        // La entrante se funde por encima; la saliente se apaga cuando ya no se ve
        Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        SequentialAnimation { id: fade; property Item old: b
            NumberAnimation { target: mv.front; property: "opacity"; from: 0; to: 1; duration: Theme.d(900); easing.type: Easing.InOutSine }
            ScriptAction { script: if (fade.old && fade.old !== mv.front) fade.old.opacity = 0 } }
        Rectangle { z: 2; width: parent.width; height: parent.height * 0.5; anchors.bottom: parent.bottom; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.6) } } }
        Column {
            z: 4; x: 32; anchors.bottom: ctl.top; anchors.bottomMargin: 14
            opacity: mv.at === 0 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.d(500) } }
            Text { text: mv.film ? mv.film.title : ""; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 40; font.weight: Font.Bold }
            Text { text: mv.film ? mv.film.subtitle : ""; color: Qt.rgba(1, 1, 1, 0.85); font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Medium }
        }
        Rectangle { z: 2; width: parent.width; height: 70; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.42) } GradientStop { position: 1; color: "transparent" } } }
        // Esquinas redondeadas sin máscara: marco del color del fondo por encima de la foto
        Rectangle { z: 3; anchors.fill: parent; anchors.margins: -10; radius: 24; color: "transparent"; border.width: 10; border.color: "#101014" }
        // Una rayita por foto: se llena la que se está viendo
        Row {
            id: ticks
            z: 4; x: 32; y: 16; width: parent.width - 64; spacing: 4
            Repeater {
                model: mv.film ? mv.film.paths.length : 0
                Rectangle { required property int index
                            width: (ticks.width - (mv.film.paths.length - 1) * 4) / mv.film.paths.length; height: 3; radius: 1.5; color: Qt.rgba(1, 1, 1, 0.38)
                            Rectangle { height: 3; radius: 1.5; color: "white"; width: parent.width * (index < mv.at ? 1 : index === mv.at ? prog.v : 0) } }
            }
        }
        QtObject { id: prog; property real v: 0 }
        NumberAnimation { id: bar; target: prog; property: "v"; from: 0; to: 1; duration: 5000; paused: running && !mv.playing; onFinished: if (mv.now && mv.up) mv.go(1) }
        Rectangle {
            id: ctl
            z: 4; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            width: cr.width + 12; height: 40; radius: 20; color: Qt.rgba(0.08, 0.08, 0.1, 0.72); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
            Row { id: cr; anchors.centerIn: parent; spacing: 4
                HudButton { icon: "pan-start-symbolic"; onClicked: mv.go(-1) }
                HudButton { icon: mv.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"; onClicked: { mv.playing = !mv.playing; if (mv.playing && !bar.running) bar.restart() } }
                HudButton { icon: "pan-end-symbolic"; onClicked: mv.go(1) }
                HudButton { text: qsTr("Todos"); onClicked: mv.now = null } }
        }
    }
    HudButton { opacity: !mv.flush || mv.now !== null ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                z: 6; anchors.right: parent.right; anchors.rightMargin: mv.now ? 26 : 14; y: mv.now ? 40 : 16; icon: "window-close-symbolic"; color: mv.now ? Qt.rgba(0.08, 0.08, 0.1, 0.6) : Qt.rgba(1, 1, 1, 0.14); onClicked: { mv.now = null; mv.up = false } }
    property var film: null             // el último: sigue a la vista mientras se apaga
    onNowChanged: { if (now) film = now; else bar.stop() }
}
