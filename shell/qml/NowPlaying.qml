import QtQuick
import BCShell

// «Reproduciendo» (como la vista a ventana completa de Música): portada grande, controles y, a la derecha, la letra
// —que avanza con la canción si va sincronizada— o las que siguen. El fondo son los colores de la portada.
Item {
    id: np
    property var song: null
    property bool open: false
    property string side: "letra"             // letra | cola | ""
    signal closed()
    readonly property string path: song ? song.path : ""
    // Lo que se ve a la derecha: cambia cuando lo anterior ya se ha apagado
    property string shown: "letra"
    property string shownPath: ""
    readonly property string sideWant: (side || shown) + "|" + path
    onSideWantChanged: if (visible && sideOn) sideSw.run(0); else take()
    onOpenChanged: if (open) take()
    function take() { sideSw.end(); shown = side || shown; shownPath = path; nameSw.end(); name() }
    property string title: ""
    property string sub: ""
    function name() { title = song ? song.title : ""; sub = song ? [song.artist, song.album].filter(x => x).join(" — ") : "" }
    onPathChanged: if (visible) nameSw.run(0); else name()
    Component.onCompleted: name()
    Swap { id: nameSw; target: names; onSwap: np.name() }
    Swap { id: sideSw; target: sideBox; onSwap: { np.shown = np.side || np.shown; np.shownPath = np.path } }
    readonly property var lines: visible && shownPath !== "" ? Music.lyrics(shownPath) : []
    readonly property bool timed: lines.length > 0 && lines[0].t >= 0
    readonly property int line: { if (!timed) return -1; let n = -1; for (let i = 0; i < lines.length && lines[i].t <= Music.position + 0.25; ++i) n = i; return n }
    readonly property bool wide: width > 700
    readonly property bool sideOn: wide && side !== ""
    function mmss(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ":" + ("0" + s % 60).slice(-2) }
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }

    // Fondo: los colores de la portada, ya con las esquinas de la ventana. Dos imágenes que se turnan: la nueva entra con un
    // fundido cuando está lista, así no parpadea al cambiar de canción ni al redimensionar
    Rectangle { anchors.fill: parent; radius: Theme.radiusWindow; color: Qt.hsla(cover.hue, 0.45, 0.16, 1) }
    property int front: 0
    readonly property string want: !visible || path === "" || width < 2 ? "" : "image://caratula/f" + Theme.radiusWindow + "@" + Math.round(width) + "x" + Math.round(height) + "/" + encodeURIComponent(path)
    onWantChanged: settle.restart()
    Timer { id: settle; interval: 60; onTriggered: { const i = pair.itemAt(1 - np.front); if (np.want !== "" && i) { if (i.source == np.want) np.front = 1 - np.front; else i.source = np.want } } }
    Repeater {
        id: pair; model: 2
        Image { required property int index
                anchors.fill: parent; asynchronous: true; smooth: true; opacity: np.front === index && status === Image.Ready && implicitWidth > 1 ? 1 : 0; z: np.front === index ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
                onStatusChanged: if (status === Image.Ready || status === Image.Error) np.front = index }
    }

    Item {
        id: left; z: 2
        width: np.sideOn ? np.width * 0.46 : np.width; height: np.height
        Behavior on width { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        readonly property real art: Math.round(Math.min(width - 96, height - 250, 420))
        Column {
            anchors.centerIn: parent; anchors.verticalCenterOffset: 14; width: Math.max(left.art, 260); spacing: 0      // los textos no encogen con la portada
            transform: Translate { y: np.open ? 0 : 24; Behavior on y { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
            // En pausa la portada encoge un poco, como en Música
            CoverArt { id: cover; anchors.horizontalCenter: parent.horizontalCenter; turn: true; width: left.art; height: width; radius: 12; path: np.path; name: np.song ? np.song.album : ""
                       scale: Music.playing ? 1 : 0.88; Behavior on scale { NumberAnimation { duration: Theme.tSlower; easing: Theme.springSmooth } } }
            Item { width: 1; height: 18 }
            Column {
            id: names; width: parent.width
            Text { width: parent.width; horizontalAlignment: left.art < parent.width ? Text.AlignHCenter : Text.AlignLeft; elide: Text.ElideRight; text: np.title; color: "white"; font.family: Theme.displayFor(20); font.pixelSize: 20; font.letterSpacing: Theme.track(20); font.weight: Font.Bold }
            Text { width: parent.width; horizontalAlignment: left.art < parent.width ? Text.AlignHCenter : Text.AlignLeft; elide: Text.ElideRight; text: np.sub; color: Qt.rgba(1, 1, 1, 0.72); font.family: Theme.fontFamily; font.pixelSize: 14 }
            }
            Item { width: 1; height: 12 }
            Item {
                width: parent.width; height: 26
                readonly property real frac: Music.duration > 0 ? Math.min(1, Music.position / Music.duration) : 0
                id: bar
                property real hop: 0
                NumberAnimation { id: hopTo; target: bar; property: "hop"; duration: Theme.tBase; easing: Theme.springSmooth }      // al pulsar en la barra, se desliza hasta ahí
                Rectangle { y: 4 - (height - 5) / 2; width: parent.width; height: 5 + 2 * grow; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.26)
                            property real grow: sk.containsMouse ? 1 : 0; Behavior on grow { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
                            Rectangle { width: parent.width * (hopTo.running ? bar.hop : bar.frac); height: parent.height; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.9) } }
                MouseArea { id: sk; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: (m) => { if (Music.duration > 0) { const t = Math.max(0, Math.min(1, (m.x - 4) / parent.width)); if (!Theme.reduced) { hopTo.from = bar.frac; hopTo.to = t; hopTo.restart() } Music.seek(Music.duration * t) } } }
                Text { y: 13; text: np.mmss(Music.position); color: Qt.rgba(1, 1, 1, 0.66); font.family: Theme.fontFamily; font.pixelSize: 11 }
                Text { y: 13; anchors.right: parent.right; text: "−" + np.mmss(Music.duration - Music.position); color: Qt.rgba(1, 1, 1, 0.66); font.family: Theme.fontFamily; font.pixelSize: 11 }
            }
            Item { width: 1; height: 8 }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 34
                Repeater {
                    model: [ { i: "media-skip-backward-symbolic", a: "prev", t: qsTr("Anterior") }, { i: "", a: "toggle", t: "" }, { i: "media-skip-forward-symbolic", a: "next", t: qsTr("Siguiente") } ]
                    IconFade { required property var modelData; anchors.verticalCenter: parent.verticalCenter; color: "white"
                           name: modelData.a !== "toggle" ? modelData.i : Music.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"; size: modelData.a === "toggle" ? 40 : 28
                           scale: ta.pressed ? 0.88 : 1; Behavior on scale { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
                           Accessible.role: Accessible.Button; Accessible.name: modelData.t || (Music.playing ? qsTr("Pausa") : qsTr("Reproducir"))
                           MouseArea { id: ta; anchors.fill: parent; anchors.margins: -8
                                       onClicked: parent.modelData.a === "toggle" ? Music.toggle() : (parent.modelData.a === "next" ? Music.next() : Music.previous()) } }
                }
            }
        }
    }

    // Letra / A continuación
    Item {
        z: 2
        x: np.width * 0.46; width: np.width - x - 40; y: 64; height: np.height - y - 64
        opacity: np.sideOn ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        Item {
        id: sideBox; anchors.fill: parent
        ListView {
            id: ly
            visible: np.shown === "letra"; anchors.fill: parent; clip: true; spacing: np.timed ? 14 : 6; model: np.lines
            header: Item { width: 1; height: np.timed ? ly.height * 0.32 : 0 }
            footer: Item { width: 1; height: np.timed ? ly.height * 0.5 : 0 }
            currentIndex: np.line
            preferredHighlightBegin: height * 0.32; preferredHighlightEnd: height * 0.32 + 1
            highlightRangeMode: np.timed && !dragging && !flicking ? ListView.ApplyRange : ListView.NoHighlightRange
            highlightMoveDuration: Theme.d(520); highlightFollowsCurrentItem: true
            delegate: Text {
                required property var modelData
                required property int index
                width: ly.width - 8; wrapMode: Text.Wrap; text: modelData.text || (np.timed ? "♪" : " "); color: "white"
                opacity: !np.timed ? 0.92 : index === np.line ? 1 : 0.38
                Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
                font.family: np.timed ? Theme.displayFor(26) : Theme.fontFamily; font.pixelSize: np.timed ? 26 : 16; font.letterSpacing: Theme.track(np.timed ? 26 : 16); font.weight: np.timed ? Font.Bold : Font.DemiBold
                MouseArea { anchors.fill: parent; enabled: np.timed; onClicked: Music.seek(parent.modelData.t) }
            }
        }
        Column { visible: np.shown === "letra" && np.lines.length === 0; anchors.centerIn: parent; width: parent.width; spacing: 6
                 Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("Sin letra"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold }
                 Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: qsTr("Pon junto a la canción un archivo .lrc con su mismo nombre."); color: Qt.rgba(1, 1, 1, 0.7); font.family: Theme.fontFamily; font.pixelSize: 13 } }
        ListView {
            id: qv
            visible: np.shown === "cola"; anchors.fill: parent; clip: true; spacing: 4
            model: np.shown === "cola" && np.visible ? Music.queue.map(i => Object.assign({ i: i }, Music.songs[i])) : []
            header: Text { height: 34; text: qv.count ? qsTr("A continuación") : qsTr("No hay más canciones"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold }
            delegate: Rectangle {
                required property var modelData
                width: qv.width; height: 48; radius: 8; color: Qt.rgba(1, 1, 1, qm.containsMouse ? 0.12 : 0); Behavior on color { ColorAnimation { duration: Theme.cFast } }
                CoverArt { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; radius: 6; path: modelData.path; name: modelData.album }
                Text { x: 54; y: 7; width: parent.width - 62; elide: Text.ElideRight; text: modelData.title; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                Text { x: 54; y: 25; width: parent.width - 62; elide: Text.ElideRight; text: modelData.artist; color: Qt.rgba(1, 1, 1, 0.66); font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: qm; anchors.fill: parent; hoverEnabled: true; onDoubleClicked: { const k = Music.queue.indexOf(parent.modelData.i); for (let n = 0; n <= k; ++n) Music.next() } }
            }
        }
        }
    }
    // Abajo a la derecha: letra y cola
    Row {
        z: 2; visible: np.wide; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 18; spacing: 8
        Repeater {
            model: [ { k: "letra", t: qsTr("Letra") }, { k: "cola", t: qsTr("A continuación") } ]
            Rectangle {
                required property var modelData
                readonly property bool on: np.side === modelData.k
                width: Math.ceil(bt.implicitWidth) + 24; height: 28; radius: 14; color: Qt.rgba(1, 1, 1, on ? 0.92 : bm.containsMouse ? 0.24 : 0.14); Behavior on color { ColorAnimation { duration: Theme.cFast } }
                Text { id: bt; anchors.centerIn: parent; text: parent.modelData.t; color: parent.on ? Theme.ink : "white"; Behavior on color { ColorAnimation { duration: Theme.cFast } } font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                Accessible.role: Accessible.Button; Accessible.name: modelData.t
                MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: np.side = parent.on ? "" : parent.modelData.k }
            }
        }
    }
    // Cerrar
    Rectangle {
        z: 2
        anchors.right: parent.right; y: 14; anchors.rightMargin: 16; width: 28; height: 28; radius: 14; color: Qt.rgba(1, 1, 1, cm.containsMouse ? 0.28 : 0.16); Behavior on color { ColorAnimation { duration: Theme.cFast } }
        Icon { anchors.centerIn: parent; name: "pan-down-symbolic"; size: 16; color: "white" }
        Accessible.role: Accessible.Button; Accessible.name: qsTr("Cerrar «Reproduciendo»")
        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: np.closed() }
    }
}
