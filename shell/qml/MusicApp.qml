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
    titlebarHeight: 52
    title: qsTr("Música")
    property string section: "albums"    // songs | albums | artists
    property var album: null             // disco o artista abierto
    property bool nowOpen: false         // «Reproduciendo»
    onSectionChanged: album = null
    property string query: ""
    readonly property color red: Theme.dark ? "#FF4D66" : "#FA2D48"
    readonly property var cur: Music.current >= 0 ? Music.songs[Music.current] : null
    readonly property var list: Music.songs.map((s, i) => Object.assign({ i: i }, s)).filter(s => query === "" || (s.title + " " + s.artist + " " + s.album).toLowerCase().indexOf(query.toLowerCase()) >= 0)
    readonly property var groups: {
        const k = section === "albums" ? "album" : "artist", m = {}
        for (const s of list) { const g = s[k] || qsTr("Desconocido"); (m[g] = m[g] || []).push(s) }
        const by = k === "album" ? ((a, b) => (a.track || 999) - (b.track || 999) || a.title.localeCompare(b.title)) : ((a, b) => a.album.localeCompare(b.album) || (a.track || 999) - (b.track || 999))
        return Object.keys(m).sort((a, b) => a.localeCompare(b)).map(g => { const l = m[g].sort(by), who = l.every(s => s.artist === l[0].artist) ? l[0].artist : qsTr("Varios artistas")
                                                                           return { name: g, songs: l, sub: k === "album" ? who : qsTr("%n canciones", "", l.length) } })
    }
    function mmss(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ":" + ("0" + s % 60).slice(-2) }
    function playGroup(g, i) { Music.playList(g.songs.map(s => s.i), i) }
    Component.onCompleted: { Music.scan(); if (AppConfig.demo === "musica-canciones") section = "songs" }
    Timer { running: AppConfig.demo === "musica-disco" || AppConfig.demo === "musica-sonando"; interval: 700
            onTriggered: { win.album = win.groups[AppConfig.demo === "musica-sonando" ? 2 : 1] || null; if (AppConfig.demo === "musica-sonando" && win.album) { win.playGroup(win.album, Math.max(0, win.album.songs.findIndex(s => s.title === "Persianas"))); win.nowOpen = true } } }

    covered: nowOpen && cur !== null
    cover: NowPlaying { anchors.fill: parent; song: win.cur; open: win.covered; onClosed: win.nowOpen = false }

    titlebarContent: [
        Row {
            x: side.width + 20; anchors.verticalCenter: parent.verticalCenter; spacing: 14
            Repeater {
                model: [ { i: "media-skip-backward-symbolic", a: "prev" }, { i: Music.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic", a: "toggle" }, { i: "media-skip-forward-symbolic", a: "next" } ]
                Icon { required property var modelData; anchors.verticalCenter: parent.verticalCenter; name: modelData.i; color: Theme.textPrimary
                       size: modelData.a === "toggle" ? 24 : 18
                       MouseArea { anchors.fill: parent; anchors.margins: -6
                                   onClicked: modelData.a === "toggle" ? Music.toggle() : (modelData.a === "next" ? Music.next() : Music.previous()) } }
            }
        },
        // «LCD» central con carátula, título y progreso
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: 60; anchors.verticalCenter: parent.verticalCenter
            width: Math.min(440, parent.width - side.width - 420); visible: width > 150; height: 38; radius: 7; color: Theme.tileFill; border.width: 1; border.color: Theme.hairline
            RoundGrad { visible: win.cur === null; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 4; from: "#FF6B81"; to: win.red
                        Text { anchors.centerIn: parent; text: "♪"; color: "white"; font.pixelSize: 16 } }
            CoverArt { visible: win.cur !== null; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 4; path: win.cur ? win.cur.path : ""; name: win.cur ? win.cur.album : ""
                       MouseArea { anchors.fill: parent; onClicked: win.nowOpen = true } }
            Column {
                x: 42; width: parent.width - 52; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
                       text: win.cur ? win.cur.title : (Music.available ? qsTr("Música") : qsTr("Falta mpv para reproducir")) }
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 10; visible: text !== ""
                       text: win.cur ? [win.cur.artist, win.cur.album].filter(x => x).join(" — ") : "" }
                Rectangle {
                    width: parent.width; height: 3; radius: 1.5; color: Theme.fill; visible: win.cur !== null
                    Rectangle { width: Music.duration > 0 ? parent.width * Music.position / Music.duration : 0; height: parent.height; radius: 1.5; color: Theme.textSecondary
                                Behavior on width { enabled: Music.playing; NumberAnimation { duration: 500; easing.type: Easing.Linear } } }
                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: (m) => { if (Music.duration > 0) Music.seek(Music.duration * m.x / width) } }
                }
            }
        },
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            width: 180; height: Theme.toolH; radius: height / 2; color: Theme.toolFill
            Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
            FieldInset { radius: parent.radius; focused: search.activeFocus }   // hundido y anillo de foco, como macOS
            TextInput {
                cursorDelegate: TextCursor {}
                id: search; x: 32; width: parent.width - 44; anchors.verticalCenter: parent.verticalCenter; color: Theme.textPrimary
                        font.family: Theme.fontFamily; font.pixelSize: 13; clip: true; onTextChanged: win.query = text
                        Text { x: 2; visible: !parent.text; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font } }
        }
    ]

    Rectangle {
        id: side
        y: -win.titlebarHeight; width: 210; height: parent.height + win.titlebarHeight; color: "transparent"
        SidebarGlass { anchors.fill: parent; active: win.active; z: -1 }
        Column {
            y: win.titlebarHeight + 8; x: 10; width: parent.width - 20; spacing: 2
            Text { leftPadding: 8; bottomPadding: 4; text: qsTr("Biblioteca"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
            Repeater {
                model: [ { k: "albums", t: qsTr("Álbumes"), i: "folder-music-symbolic" }, { k: "songs", t: qsTr("Canciones"), i: "audio-note-symbolic" }, { k: "artists", t: qsTr("Artistas"), i: "system-users-symbolic" } ]
                Rectangle {
                    required property var modelData
                    width: parent.width; height: 32; radius: 8; color: win.section === modelData.k ? Theme.tileFill : "transparent"
                    Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: modelData.i; size: 16; color: win.active ? win.red : Theme.textSecondary }
                    Text { x: 34; anchors.verticalCenter: parent.verticalCenter; text: modelData.t; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent; onClicked: { win.section = modelData.k; win.album = null } }
                }
            }
        }
    }

    Item {
        x: side.width; width: parent.width - side.width; height: parent.height
        Text { visible: win.album === null; x: 24; y: 10; text: win.section === "songs" ? qsTr("Canciones") : (win.section === "albums" ? qsTr("Álbumes") : qsTr("Artistas"))
               color: Theme.textPrimary; font.family: Theme.displayFor(24); font.pixelSize: 24; font.letterSpacing: Theme.track(24); font.weight: Font.Bold }
        // Canciones
        Item {
            visible: win.section === "songs"
            y: 50; width: parent.width; height: parent.height - 50
            Row {
                id: hdr; x: 16; width: parent.width - 32; height: 24
                Repeater { model: [ { t: qsTr("Título"), w: 0.45 }, { t: qsTr("Artista"), w: 0.27 }, { t: qsTr("Álbum"), w: 0.28 } ]
                    Text { required property var modelData; width: hdr.width * modelData.w; leftPadding: 30; text: modelData.t; color: Theme.textSecondary
                           font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold } }
            }
            ListView {
                id: songs; x: 16; y: 26; width: parent.width - 32; height: parent.height - 26; clip: true
                OverlayScroll { flick: songs }
                EdgeFade { flick: songs }
                model: win.list; reuseItems: true
                delegate: Rectangle {
                    id: sg
                    required property var modelData
                    required property int index
                    readonly property var cells: [modelData.title, modelData.artist, modelData.album]
                    width: songs.width; height: 28; radius: 5
                    color: modelData.i === Music.current ? Qt.rgba(0.98, 0.18, 0.28, 0.18) : (index % 2 ? Theme.tileFill : "transparent")
                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: modelData.i === Music.current ? (Music.playing ? "♪" : "‖") : ""; color: win.red; font.pixelSize: 12 }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        Repeater { model: [0.45, 0.27, 0.28]        // fijo: al reutilizar la fila solo cambia el texto
                            Text { required property real modelData; required property int index; width: hdr.width * modelData; leftPadding: 30; rightPadding: 8; elide: Text.ElideRight; text: sg.cells[index]
                                   color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 } }
                    }
                    MouseArea { anchors.fill: parent; onDoubleClicked: Music.play(modelData.i) }
                }
                Column {
                    visible: Music.songs.length === 0; anchors.centerIn: parent; spacing: 8
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "♫"; color: win.red; font.pixelSize: 48; font.letterSpacing: Theme.track(48) }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Tu biblioteca está vacía"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Copia canciones en la carpeta Música y aparecerán aquí."); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                }
            }
        }
        // Álbumes / Artistas: portadas grandes que se reparten el ancho
        GridView {
            id: shelf
            visible: win.section !== "songs" && win.album === null
            readonly property int cols: Math.max(2, Math.floor((width + 20) / 206))
            x: 24; y: 54; width: parent.width - 28; height: parent.height - 54; clip: true
            cellWidth: Math.floor((parent.width - 48 + 20) / cols); cellHeight: cellWidth + 34
            model: win.groups; reuseItems: true
            EdgeFade { flick: shelf }
            OverlayScroll { flick: shelf }
            delegate: Item {
                id: card
                required property var modelData
                readonly property real w: shelf.cellWidth - 20
                width: shelf.cellWidth; height: shelf.cellHeight
                CoverArt { id: ca; width: card.w; height: card.w; artist: win.section === "artists"; radius: artist ? card.w / 2 : 10; path: card.modelData.songs[0].path; name: card.modelData.name
                           scale: cm.pressed ? 0.98 : 1; Behavior on scale { NumberAnimation { duration: Theme.d(120) } } }
                Rectangle { visible: !ca.artist; width: card.w; height: card.w; radius: 10; color: Qt.rgba(0, 0, 0, cm.pressed ? 0.25 : cm.containsMouse || pm.containsMouse ? 0.14 : 0); border.width: 1; border.color: Theme.hairline }
                Text { y: card.w + 7; width: card.w; elide: Text.ElideRight; horizontalAlignment: ca.artist ? Text.AlignHCenter : Text.AlignLeft; text: card.modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                Text { y: card.w + 25; width: card.w; elide: Text.ElideRight; horizontalAlignment: ca.artist ? Text.AlignHCenter : Text.AlignLeft; text: card.modelData.sub; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: cm; width: card.w; height: card.w + 40; hoverEnabled: true; onClicked: win.album = card.modelData }
                // Reproducir sin abrirlo, al pasar por encima
                Rectangle {
                    visible: opacity > 0; opacity: cm.containsMouse || pm.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.d(150) } }
                    x: ca.artist ? (card.w - width) / 2 : 10; y: card.w - height - 10; width: 34; height: 34; radius: 17; color: Qt.rgba(0.1, 0.1, 0.12, 0.72)
                    Icon { anchors.centerIn: parent; name: "media-playback-start-symbolic"; size: 18; color: "white" }
                    MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: win.playGroup(card.modelData, 0) }
                }
            }
        }
        // Disco o artista abierto
        ListView {
            id: tracks
            visible: win.section !== "songs" && win.album !== null
            x: 24; width: parent.width - 28; height: parent.height; clip: true
            model: win.album ? win.album.songs : []; reuseItems: true
            EdgeFade { flick: tracks }
            OverlayScroll { flick: tracks }
            header: Item {
                width: tracks.width - 20; height: 248
                Rectangle { y: 8; width: 28; height: 28; radius: 14; color: bk.containsMouse ? Theme.fill : Theme.toolFill
                            Icon { anchors.centerIn: parent; name: Icons.chevronLeft; size: 16; color: Theme.textPrimary }
                            Accessible.role: Accessible.Button; Accessible.name: qsTr("Atrás")
                            MouseArea { id: bk; anchors.fill: parent; hoverEnabled: true; onClicked: win.album = null } }
                CoverArt { id: big; x: 44; y: 8; width: 220; height: 220; artist: win.section === "artists"; radius: artist ? 110 : 12; path: win.album ? win.album.songs[0].path : ""; name: win.album ? win.album.name : "" }
                Column {
                    x: 288; width: parent.width - x; anchors.verticalCenter: big.verticalCenter; spacing: 4
                    Text { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: win.album ? win.album.name : ""; color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26); font.weight: Font.Bold }
                    Text { width: parent.width; elide: Text.ElideRight; visible: win.section === "albums"; text: win.album ? win.album.sub : ""; color: win.red; font.family: Theme.fontFamily; font.pixelSize: 17 }
                    Text { text: win.album ? qsTr("%n canciones", "", win.album.songs.length) : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Item { width: 1; height: 8 }
                    Rectangle { width: pt.implicitWidth + 52; height: 32; radius: 16; color: win.red; opacity: pb.pressed ? 0.8 : 1
                                Icon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: "media-playback-start-symbolic"; size: 16; color: "white" }
                                Text { id: pt; x: 37; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Reproducir"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Accessible.role: Accessible.Button; Accessible.name: pt.text
                                MouseArea { id: pb; anchors.fill: parent; onClicked: win.playGroup(win.album, 0) } }
                }
            }
            delegate: Rectangle {
                id: tr
                required property var modelData
                required property int index
                readonly property bool on: modelData.i === Music.current
                width: tracks.width - 20; height: 40; radius: 8; color: tm.containsMouse ? Theme.tileFill : "transparent"
                Rectangle { x: 40; width: parent.width - 52; height: 1; color: Theme.hairline; visible: tr.index > 0 }
                Text { width: 32; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: tr.on ? (Music.playing ? "♪" : "‖") : tr.index + 1; color: tr.on ? win.red : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                Text { x: 46; width: parent.width - x - 14 - (al.visible ? al.width + 12 : 0); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: tr.modelData.title; color: tr.on ? win.red : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: tr.on ? Font.DemiBold : Font.Normal }
                Text { id: al; visible: win.section === "artists"; anchors.right: parent.right; anchors.rightMargin: 14; width: Math.min(implicitWidth, parent.width * 0.4); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: tr.modelData.album; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onDoubleClicked: win.playGroup(win.album, tr.index) }
            }
            footer: Item { width: 1; height: 16 }
        }
        Column {
            visible: win.section !== "songs" && Music.songs.length === 0; anchors.centerIn: parent; spacing: 8
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "♫"; color: win.red; font.pixelSize: 48; font.letterSpacing: Theme.track(48) }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Tu biblioteca está vacía"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Copia canciones en la carpeta Música y aparecerán aquí."); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        }
    }
    Shortcut { sequence: "Space"; enabled: !search.activeFocus; onActivated: Music.toggle() }
    Shortcut { sequence: "Escape"; onActivated: { if (win.nowOpen) win.nowOpen = false; else win.album = null } }
    Connections { target: AppActions; function onActionInvoked(a) { if (a === "close") win.closeRequested() } }
}
