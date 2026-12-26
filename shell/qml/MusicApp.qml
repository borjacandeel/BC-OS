import QtQuick
import BCShell

// Música (como la app de macOS): barra lateral (Biblioteca: Canciones, Álbumes, Artistas), reproductor en la barra de
// herramientas (anterior · reproducir/pausa · siguiente, carátula, título, barra de progreso) y la tabla de canciones.
// Reproduce ~/Música con mpv.
AppWindow {
    id: win
    sidebarWidth: 210
    width: 1040
    height: 660
    minimumHeight: 420 + 2 * sh       // en menos, «Reproduciendo» se queda sin sitio para la portada
    titlebarHeight: 52
    title: qsTr("Música")
    property string section: "albums"    // songs | albums | artists
    property var album: null             // disco o artista abierto
    property bool nowOpen: false         // «Reproduciendo»
    onSectionChanged: album = null
    // Lo que se ve: cambia cuando lo anterior ya se ha apagado
    property string sec: section
    property var alb: null
    readonly property string want: section + "|" + (album ? album.name : "")
    onWantChanged: pageSw.run(sec !== section ? 0 : album ? 1 : -1)
    Swap { id: pageSw; target: page; shift: 18; onSwap: { win.sec = win.section; win.alb = win.album } }
    property string lcdTitle: ""
    property string lcdSub: ""
    readonly property string curKey: cur ? cur.path : ""
    onCurKeyChanged: lcdSw.run(0)
    Swap { id: lcdSw; target: lcd; onSwap: win.setLcd() }
    function setLcd() { lcdTitle = cur ? cur.title : Music.available ? qsTr("Música") : qsTr("Falta mpv para reproducir"); lcdSub = cur ? [cur.artist, cur.album].filter(x => x).join(" — ") : "" }
    property string query: ""
    readonly property color red: Theme.tone("#FF4D66", "#FA2D48")
    readonly property var cur: Music.current >= 0 ? Music.songs[Music.current] : null
    readonly property var list: Music.songs.map((s, i) => Object.assign({ i: i }, s)).filter(s => query === "" || (s.title + " " + s.artist + " " + s.album).toLowerCase().indexOf(query.toLowerCase()) >= 0)
    readonly property var groups: {
        const k = sec === "albums" ? "album" : "artist", m = {}
        for (const s of list) { const g = s[k] || qsTr("Desconocido"); (m[g] = m[g] || []).push(s) }
        const by = k === "album" ? ((a, b) => (a.track || 999) - (b.track || 999) || a.title.localeCompare(b.title)) : ((a, b) => a.album.localeCompare(b.album) || (a.track || 999) - (b.track || 999))
        return Object.keys(m).sort((a, b) => a.localeCompare(b)).map(g => { const l = m[g].sort(by), who = l.every(s => s.artist === l[0].artist) ? l[0].artist : qsTr("Varios artistas")
                                                                           return { name: g, songs: l, sub: k === "album" ? who : qsTr("%n canciones", "", l.length) } })
    }
    function mmss(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ":" + ("0" + s % 60).slice(-2) }
    function playGroup(g, i) { Music.playList(g.songs.map(s => s.i), i) }
    Component.onCompleted: { sec = section; setLcd(); Music.scan(); if (AppConfig.demo === "musica-canciones") section = "songs" }
    Timer { running: AppConfig.demo === "musica-disco" || AppConfig.demo === "musica-sonando"; interval: 700
            onTriggered: { win.album = win.groups[AppConfig.demo === "musica-sonando" ? 2 : 1] || null; if (AppConfig.demo === "musica-sonando" && win.album) { win.playGroup(win.album, Math.max(0, win.album.songs.findIndex(s => s.title === "Persianas"))); win.nowOpen = true } } }

    covered: nowOpen && cur !== null
    darkTop: Theme.dark || covered
    cover: NowPlaying { anchors.fill: parent; song: win.cur; open: win.covered; onClosed: win.nowOpen = false }

    titlebarContent: [
        Rectangle {
            x: side.width + 14; anchors.verticalCenter: parent.verticalCenter; width: ctl.width + 6; height: Theme.toolH; radius: height / 2; color: Theme.toolFill; border.width: 1; border.color: Theme.toolRim
            Row {
            id: ctl; x: 3; height: parent.height
            Repeater {
                model: [ { i: "media-skip-backward-symbolic", a: "prev" }, { i: "", a: "toggle" }, { i: "media-skip-forward-symbolic", a: "next" } ]
                Item {
                    id: ct
                    required property var modelData
                    width: 38; height: parent.height
                    Rectangle { anchors.centerIn: parent; width: 34; height: 30; radius: 15; color: cta.pressed ? Theme.fillPressed : Theme.fillHover; Behavior on color { ColorAnimation { duration: Theme.cPress } } opacity: cta.containsMouse ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    IconFade { anchors.centerIn: parent; name: ct.modelData.a !== "toggle" ? ct.modelData.i : Music.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"; color: Theme.textPrimary; size: ct.modelData.a === "toggle" ? 22 : 17 }
                    MouseArea { id: cta; anchors.fill: parent; hoverEnabled: true
                                onClicked: ct.modelData.a === "toggle" ? Music.toggle() : (ct.modelData.a === "next" ? Music.next() : Music.previous()) }
                }
            }
            }
        },
        // «LCD» central con carátula, título y progreso
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: 60; anchors.verticalCenter: parent.verticalCenter
            width: Math.min(440, parent.width - side.width - 420); visible: width > 150; height: 38; radius: 8; color: Theme.tileFill; border.width: 1; border.color: Theme.hairline
            RoundGrad { visible: opacity > 0; opacity: win.cur === null ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: 4; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 4; from: "#FF6B81"; to: win.red
                        Text { anchors.centerIn: parent; text: "♪"; color: "white"; font.pixelSize: 16 } }
            CoverArt { turn: true; visible: opacity > 0; opacity: win.cur !== null ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: 4; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 4; path: win.cur ? win.cur.path : ""; name: win.cur ? win.cur.album : ""
                       MouseArea { anchors.fill: parent; onClicked: win.nowOpen = true } }
            Column {
                id: lcd
                x: 42; width: parent.width - 52; y: win.lcdSub !== "" ? 4 : Math.round((parent.height - height) / 2); spacing: 1
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
                       text: win.lcdTitle }
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 10; visible: text !== ""
                       text: win.lcdSub }
            }
            Rectangle {
                    x: 42; y: 31; width: parent.width - 52; height: 3; radius: 1.5; color: Theme.fill; visible: opacity > 0; opacity: win.cur !== null ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    Rectangle { width: Music.duration > 0 ? parent.width * Music.position / Music.duration : 0; height: parent.height; radius: 1.5; color: Theme.textSecondary
                                Behavior on width { enabled: Music.playing; NumberAnimation { duration: 500; easing.type: Easing.Linear } } }
                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: (m) => { if (Music.duration > 0) Music.seek(Music.duration * m.x / width) } }
            }
        },
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            width: 180; height: Theme.toolH; radius: height / 2; color: Theme.toolFill; border.width: 1; border.color: Theme.toolRim
            Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
            FieldInset { radius: parent.radius; focused: search.activeFocus }   // hundido y anillo de foco, como macOS
            TextInput {
                cursorDelegate: TextCursor {}
                id: search; x: 32; width: parent.width - 44; anchors.verticalCenter: parent.verticalCenter; color: Theme.textPrimary
                        font.family: Theme.fontFamily; font.pixelSize: 13; clip: true; onTextChanged: win.query = text
                        FieldHint { x: 2; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font } }
        }
    ]

    Rectangle {
        id: side
        y: -win.titlebarHeight; width: 210; height: parent.height + win.titlebarHeight; color: "transparent"
        SidebarGlass { anchors.fill: parent; active: win.awake; z: -1 }
        Column {
            y: win.titlebarHeight + 8; x: 10; width: parent.width - 20; spacing: 2
            Text { leftPadding: 8; bottomPadding: 4; text: qsTr("Biblioteca"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
            Repeater {
                model: [ { k: "albums", t: qsTr("Álbumes"), i: "folder-music-symbolic" }, { k: "songs", t: qsTr("Canciones"), i: "audio-note-symbolic" }, { k: "artists", t: qsTr("Artistas"), i: "system-users-symbolic" } ]
                Rectangle {
                    required property var modelData
                    width: parent.width; height: 32; radius: 8; color: win.section === modelData.k ? Theme.tileFill : Theme.off(Theme.tileFill)
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: modelData.i; size: 16; color: win.awake ? win.red : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                    Text { x: 34; anchors.verticalCenter: parent.verticalCenter; text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent; onClicked: { win.section = modelData.k; win.album = null } }
                }
            }
        }
    }

    Item {
        id: page
        x: side.width; width: parent.width - side.width; height: parent.height
        Text { visible: win.alb === null; x: 24; y: 10; text: win.sec === "songs" ? qsTr("Canciones") : (win.sec === "albums" ? qsTr("Álbumes") : qsTr("Artistas"))
               color: Theme.textPrimary; font.family: Theme.displayFor(24); font.pixelSize: 22; font.letterSpacing: Theme.track(24); font.weight: Font.Bold }
        // Canciones
        Item {
            visible: win.sec === "songs"
            y: 50; width: parent.width; height: parent.height - 50
            Row {
                id: hdr; x: 16; width: parent.width - 32; height: 24
                Repeater { model: [ { t: qsTr("Título"), w: 0.45 }, { t: qsTr("Artista"), w: 0.27 }, { t: qsTr("Álbum"), w: 0.28 } ]
                    Text { required property var modelData; width: hdr.width * modelData.w; leftPadding: 30; text: modelData.t; color: Theme.textSecondary
                           font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold } }
            }
            FluidList {
                id: songs; x: 16; y: 26; width: parent.width - 32; height: parent.height - 26; clip: true
                OverlayScroll { flick: songs }
                EdgeFade { flick: songs }
                list: win.list; key: "path"; reuseItems: true
                delegate: Rectangle {
                    id: sg
                    required property string k
                    readonly property var modelData: songs.map[k]
                    required property int index
                    readonly property bool cur: modelData.i === Music.current
                    ListView.onReused: opacity = 1
                    readonly property var cells: [modelData.title, modelData.artist, modelData.album]
                    width: songs.width; height: 28; radius: 6
                    color: cur ? Qt.rgba(0.98, 0.18, 0.28, 0.18) : index % 2 ? Theme.tileFill : Theme.off(Theme.tileFill)
                    Behavior on color { enabled: !songs.moving; ColorAnimation { duration: Theme.cBase } }
                    TextFade { x: 8; anchors.verticalCenter: parent.verticalCenter; text: Music.playing ? "♪" : "‖"; opacity: sg.cur ? 1 : 0; visible: opacity > 0; Behavior on opacity { enabled: !songs.moving; NumberAnimation { duration: Theme.tFast } } color: win.red; font: Qt.font({ pixelSize: 12 }) }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        Repeater { model: [0.45, 0.27, 0.28]        // fijo: al reutilizar la fila solo cambia el texto
                            Text { required property real modelData; required property int index; width: hdr.width * modelData; leftPadding: 30; rightPadding: 8; elide: Text.ElideRight; text: sg.cells[index]
                                   color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 } }
                    }
                    MouseArea { anchors.fill: parent; onDoubleClicked: Music.play(sg.modelData.i) }
                }
                EmptyState {
                    shown: win.list.length === 0; anchors.centerIn: parent
                    icon: Music.songs.length ? Icons.search : "folder-music-symbolic"; title: Music.songs.length ? qsTr("Sin resultados") : qsTr("Tu biblioteca está vacía")
                    note: Music.songs.length ? "" : qsTr("Copia canciones en la carpeta Música y aparecerán aquí.")
                }
            }
        }
        // Álbumes / Artistas: portadas grandes que se reparten el ancho
        GridView {
            id: shelf
            visible: win.sec !== "songs" && win.alb === null
            readonly property int cols: Math.max(2, Math.floor((width + 20) / 206))
            x: 24; y: 54; width: parent.width - 28; height: parent.height - 54; clip: true
            cellWidth: Math.floor((parent.width - 48 + 20) / cols); cellHeight: cellWidth + 34
            model: kShelf.model; reuseItems: true
            Keyed { id: kShelf; list: win.sec === "songs" ? [] : win.groups; key: "name"; scope: () => win.sec; view: shelf }
            add: Transition { enabled: !kShelf.quiet; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.tSlow } }
            remove: Transition { enabled: !kShelf.quiet; NumberAnimation { property: "opacity"; to: 0; duration: Theme.tPress } }
            move: Transition { enabled: !kShelf.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
            displaced: Transition { enabled: !kShelf.quiet; NumberAnimation { properties: "x,y"; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { property: "opacity"; to: 1; duration: Theme.tFast } }
            EdgeFade { flick: shelf }
            OverlayScroll { flick: shelf }
            delegate: Item {
                id: card
                required property string k
                readonly property var modelData: kShelf.map[k]
                GridView.onReused: opacity = 1
                readonly property real w: shelf.cellWidth - 20
                width: shelf.cellWidth; height: shelf.cellHeight
                CoverArt { id: ca; width: card.w; height: card.w; artist: win.sec === "artists"; radius: artist ? card.w / 2 : 10; path: card.modelData.songs[0].path; name: card.modelData.name
                           scale: cm.pressed ? 0.98 : 1; Behavior on scale { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } } }
                Rectangle { visible: !ca.artist; width: card.w; height: card.w; radius: 10; color: Qt.rgba(0, 0, 0, cm.pressed ? 0.25 : cm.containsMouse || pm.containsMouse ? 0.14 : 0); border.width: 1; border.color: Theme.hairline; Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                Text { y: card.w + 7; width: card.w; elide: Text.ElideRight; horizontalAlignment: ca.artist ? Text.AlignHCenter : Text.AlignLeft; text: card.modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                Text { y: card.w + 25; width: card.w; elide: Text.ElideRight; horizontalAlignment: ca.artist ? Text.AlignHCenter : Text.AlignLeft; text: card.modelData.sub; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: cm; width: card.w; height: card.w + 40; hoverEnabled: true; onClicked: win.album = card.modelData }
                // Reproducir sin abrirlo, al pasar por encima
                Rectangle {
                    visible: opacity > 0; opacity: cm.containsMouse || pm.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    x: ca.artist ? (card.w - width) / 2 : 10; y: card.w - height - 10; width: 34; height: 34; radius: 17; color: Qt.rgba(0.1, 0.1, 0.12, 0.72)
                    Icon { anchors.centerIn: parent; name: "media-playback-start-symbolic"; size: 18; color: "white" }
                    MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: win.playGroup(card.modelData, 0) }
                }
            }
        }
        // Disco o artista abierto
        ListView {
            id: tracks
            visible: win.sec !== "songs" && win.alb !== null
            x: 24; width: parent.width - 28; height: parent.height; clip: true
            model: win.alb ? win.alb.songs : []; reuseItems: true
            EdgeFade { flick: tracks }
            OverlayScroll { flick: tracks }
            header: Item {
                width: tracks.width - 20; height: 248
                Rectangle { y: 8; width: 28; height: 28; radius: 14; color: bk.pressed ? Theme.fillPressed : bk.containsMouse ? Theme.fillHover : Theme.toolFill; border.width: 1; border.color: Theme.toolRim; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            Icon { anchors.centerIn: parent; name: Icons.chevronLeft; size: 16; color: Theme.textPrimary }
                            Accessible.role: Accessible.Button; Accessible.name: qsTr("Atrás")
                            MouseArea { id: bk; anchors.fill: parent; hoverEnabled: true; onClicked: win.album = null } }
                CoverArt { id: big; x: 44; y: 8; width: 220; height: 220; artist: win.sec === "artists"; radius: artist ? 110 : 12; path: win.alb ? win.alb.songs[0].path : ""; name: win.alb ? win.alb.name : "" }
                Column {
                    x: 288; width: parent.width - x; anchors.verticalCenter: big.verticalCenter; spacing: 4
                    Text { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: win.alb ? win.alb.name : ""; color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold }
                    Text { width: parent.width; elide: Text.ElideRight; visible: win.sec === "albums"; text: win.alb ? win.alb.sub : ""; color: win.red; font.family: Theme.fontFamily; font.pixelSize: 17 }
                    Text { text: win.alb ? qsTr("%n canciones", "", win.alb.songs.length) : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Item { width: 1; height: 8 }
                    Rectangle { width: Math.ceil(pt.implicitWidth) + 52; height: 32; radius: 16; color: win.red; opacity: pb.pressed ? 0.8 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tPress } }
                                Icon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: "media-playback-start-symbolic"; size: 16; color: "white" }
                                Text { id: pt; x: 37; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Reproducir"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Accessible.role: Accessible.Button; Accessible.name: pt.text
                                MouseArea { id: pb; anchors.fill: parent; onClicked: win.playGroup(win.alb, 0) } }
                }
            }
            delegate: Rectangle {
                id: tr
                required property var modelData
                required property int index
                readonly property bool on: modelData.i === Music.current
                width: tracks.width - 20; height: 40; radius: 8; color: tm.containsMouse ? Theme.tileFill : Theme.off(Theme.tileFill)
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                Line { x: 46; width: parent.width - 58; visible: tr.index > 0 }
                Text { width: 32; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: tr.index + 1; opacity: tr.on ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                Text { width: 32; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: Music.playing ? "♪" : "‖"; opacity: tr.on ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } color: win.red; font.family: Theme.fontFamily; font.pixelSize: 13 }
                TextFade { align: Text.AlignLeft; x: 46; width: parent.width - x - 14 - (al.visible ? al.width + 12 : 0); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: tr.modelData.title; color: tr.on ? win.red : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cFast } } font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: tr.on ? Font.DemiBold : Font.Normal }
                Text { id: al; visible: win.sec === "artists"; anchors.right: parent.right; anchors.rightMargin: 14; width: Math.min(implicitWidth, parent.width * 0.4); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: tr.modelData.album; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onDoubleClicked: win.playGroup(win.alb, tr.index) }
            }
            footer: Item { width: 1; height: 16 }
        }
        EmptyState {
            shown: win.sec !== "songs" && win.alb === null && win.list.length === 0; anchors.centerIn: parent
            icon: Music.songs.length ? Icons.search : "folder-music-symbolic"; title: Music.songs.length ? qsTr("Sin resultados") : qsTr("Tu biblioteca está vacía")
            note: Music.songs.length ? "" : qsTr("Copia canciones en la carpeta Música y aparecerán aquí.")
        }
    }
    Shortcut { sequence: "Space"; enabled: !search.activeFocus; onActivated: Music.toggle() }
    Shortcut { sequence: "Escape"; onActivated: { if (win.nowOpen) win.nowOpen = false; else win.album = null } }
    Connections { target: AppActions; function onActionInvoked(a) { if (a === "close") win.closeRequested() } }
}
