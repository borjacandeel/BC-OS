import QtQuick
import QtQuick.Window
import BCShell

// Vista rápida (Espacio), como la de macOS: crece desde el icono del archivo, toma el tamaño del contenido y vuelve a él
// al cerrar. Se mueve por su barra y se redimensiona por los bordes. La usan el panel (por encima de todas las ventanas)
// y Archivos cuando no hay panel (dentro de su ventana).
Item {
    id: ql
    property var paths: []
    property int index: 0
    property bool open: false
    property bool full: false                              // a pantalla completa
    property bool grid: false                              // índice de los elegidos
    property rect from: Qt.rect(width / 2 - 24, height / 2 - 24, 48, 48)   // icono de origen
    property real topInset: 0                              // barra de menús
    signal closeRequested()
    signal opened(string path)
    readonly property string path: paths.length ? paths[Math.max(0, Math.min(paths.length - 1, index))] : ""
    readonly property bool busy: open || t > 0.001
    readonly property rect cardRect: Qt.rect(card.x, card.y, card.width, card.height)
    function step(d) { if (paths.length > 1) { grid = false; turn = d; index = (index + d + paths.length) % paths.length } }
    // Del índice a un archivo: se espera a tener sus datos (si no, pasaba antes por el tamaño del anterior)
    property bool zooming: false
    function zoomTo(i) { if (i === index || info.path === paths[i]) { index = i; grid = false } else { zooming = true; index = i } }

    // ---- Datos del archivo (se leen en otro hilo) ----
    property var info: ({})
    // Otro archivo con la ventana abierta: lo de antes se apaga y entra lo nuevo hacia donde se avanza, a la vez que cambia de tamaño
    property var next: null
    property int turn: 0
    Swap { id: sw; target: body; shift: 24; onSwap: if (ql.next) { ql.spin = false; ql.rot = 0; ql.info = ql.next; ql.next = null } }
    function show(i) {
        if (open && t > 0.5 && info.path !== undefined && info.path !== i.path && !grid) { next = i; sw.run(turn); turn = 0 }
        else { if (info.path !== i.path) { spin = false; rot = 0 } info = i }
        if (zooming) { zooming = false; grid = false }
    }
    onPathChanged: if (path !== "") { Peek.stop(); Peek.load(path) }
    onOpenChanged: {
        if (open) {
            moved = false; sized = false; grid = false; sw.end(); next = null; turn = 0; zooming = false
            if (path !== "") {
                // Mientras se lee, lo que ya se sabe del archivo (si no, el vuelo empezaba con lo del anterior)
                if (info.path !== path) { const f = Files.infoForPath(path); show({ path: path, name: f.name || "", kind: f.kind || "", w: 0, h: 0 }) }
                Peek.load(path)
            }
        }
        else { Peek.stop(); full = false }
        t = open ? 1 : 0
    }
    Connections { target: Peek; function onLoaded(i) { if (i.path === ql.path) ql.show(i) } }
    readonly property string kind: info.kind || ""
    readonly property bool media: kind === "imagen" || kind === "video"
    property int rot: 0
    property bool spin: false                              // girando con el botón (al pasar a otro archivo vuelve a 0 sin dar la vuelta)
    // Pantalla completa, índice y contenido ya en su sitio: 0–1, para fundir de un estado a otro
    property real fullT: full ? 1 : 0
    Behavior on fullT { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    property real gridT: grid ? 1 : 0
    Behavior on gridT { enabled: ql.t > 0.9; NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutQuad } }
    property real inT: card.ready ? 1 : 0
    Behavior on inT { NumberAnimation { duration: ql.open ? Theme.tFast : Theme.tPress; easing.type: Easing.OutQuad } }
    property real wholeT: sized ? 1 : 0                    // al redimensionar, las imágenes pequeñas pasan a llenar la ventana
    Behavior on wholeT { NumberAnimation { duration: Theme.tFast } }
    property color ink: full ? "white" : Theme.textPrimary
    Behavior on ink { enabled: ql.t > 0.9; ColorAnimation { duration: Theme.tBase } }

    // ---- Tamaño: el del contenido, sin pasar del 80 % de la pantalla; si se redimensiona, se queda ----
    readonly property real barH: 46
    property bool sized: false
    property bool moved: false
    property real userW: 0; property real userH: 0; property real userX: 0; property real userY: 0
    readonly property size gridSize: Qt.size(Math.round(Math.min(width * 0.8, 820)), Math.round(Math.min((height - topInset) * 0.86, 560)))
    readonly property size want: {
        const maxW = width * 0.8, maxH = (height - topInset) * 0.86
        if (grid) return gridSize
        if (media && info.w > 0) {
            const turned = rot % 180 !== 0, w = turned ? info.h : info.w, h = turned ? info.w : info.h
            const k = Math.min(1, (maxW - 16) / w, (maxH - barH - 8) / h)
            // Las imágenes pequeñas no se amplían, pero la ventana no baja de un tamaño útil
            return Qt.size(Math.round(Math.max(Math.min(420, maxW), w * k + 16)), Math.round(Math.max(Math.min(260, maxH), h * k + barH + 8)))   // con el margen de 8 alrededor
        }
        if (kind === "pdf") { const r = info.w > 0 ? info.h / info.w : 1.414, h = maxH; return Qt.size(Math.min(maxW, Math.max(420, (h - barH) / Math.min(r, 1.5) + 32)), h) }
        if (kind === "texto" || kind === "codigo") return Qt.size(Math.min(maxW, 680), Math.min(maxH, 760))
        return Qt.size(Math.min(maxW, 560), Math.min(maxH, 300))
    }
    property real goalW: full ? width : sized ? userW : want.width
    property real goalH: full ? height : sized ? userH : want.height
    readonly property real goalX: (1 - fullT) * (moved ? userX : (width - goalW) / 2)
    readonly property real goalY: (1 - fullT) * (moved ? userY : topInset + (height - topInset - goalH) / 2)
    // Al pasar a otro archivo la ventana cambia de tamaño con suavidad; al arrastrar, al instante
    Behavior on goalW { enabled: ql.t > 0.02 && !dragging; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    Behavior on goalH { enabled: ql.t > 0.02 && !dragging; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    property bool dragging: false

    property real t: 0
    Behavior on t { NumberAnimation { duration: Theme.d(ql.open ? Theme.durQuickLook : Theme.durQuickLook * 0.85); easing: Theme.springSmooth } }
    function mix(a, b) { return a + (b - a) * t }

    Rectangle { anchors.fill: parent; visible: opacity > 0; color: "black"; opacity: Math.min(ql.t, ql.fullT) }
    Rectangle {      // sombra suave, sin desenfoque (barata también sin GPU)
        visible: opacity > 0; anchors.fill: card; anchors.margins: -1; radius: card.radius + 1; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.45); opacity: card.opacity * (1 - ql.fullT)
    }
    Repeater {
        model: 9
        Rectangle { required property int index; visible: opacity > 0; opacity: Math.max(0, ql.t - 0.9) * 10 * (1 - ql.fullT) * (0.17 - index * 0.018); color: "transparent"; border.width: 3; border.color: "black"
                    x: card.x - (index + 1) * 3; y: card.y - (index + 1) * 3 + 6; width: card.width + (index + 1) * 6; height: card.height + (index + 1) * 6; radius: card.radius + (index + 1) * 3 }
    }
    Rectangle {
        id: card
        x: ql.mix(ql.from.x, ql.goalX); y: ql.mix(ql.from.y, ql.goalY)
        width: Math.max(1, ql.mix(ql.from.width, ql.goalW)); height: Math.max(1, ql.mix(ql.from.height, ql.goalH))
        radius: ql.mix(6, Theme.windowRadius) * (1 - ql.fullT)
        // Funde con el icono al nacer y al volver, como el Finder
        opacity: Math.min(1, ql.t * 3.2); visible: ql.t > 0.001
        // El contenido y la barra no pintan su propio fondo: eran rectángulos y tapaban las esquinas redondas de la ventana
        readonly property color paper: ql.grid ? Theme.windowBg : ql.kind === "texto" || ql.kind === "codigo" ? (Theme.dark ? "#1E1E1E" : "white") : ql.kind === "pdf" ? (Theme.dark ? "#2A2A2C" : "#E4E4E6") : Theme.windowBg
        color: ql.full && ql.media ? "black" : ready ? paper : Theme.windowBg; clip: true
        Behavior on color { enabled: ql.t > 0.9; ColorAnimation { duration: Theme.tBase } }
        readonly property bool ready: ql.t > 0.97       // durante el zoom solo viaja lo imprescindible: va a la velocidad de la pantalla
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }

        // ---- Contenido ----
        Item {
          anchors.fill: parent; anchors.topMargin: ql.barH * Math.min(1, ql.t) * (1 - ql.fullT)
          opacity: 1 - ql.gridT; visible: opacity > 0; enabled: !ql.grid
          Item {
            id: body
            width: parent.width; height: parent.height

            // Imagen o fotograma: viaja con la ventana desde el icono
            Image {
                id: pic
                visible: ql.media; anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -m / 2
                readonly property real m: 8 * ql.t * (1 - ql.fullT)      // margen con esquinas concéntricas a las de la ventana
                readonly property real bw: Math.max(1, body.width - 2 * m); readonly property real bh: Math.max(1, body.height - m)
                // Encaja en la ventana en cualquier ángulo (al girar no da un salto de tamaño); las pequeñas se quedan a su tamaño
                readonly property real iw: ql.info.w || 0; readonly property real ih: ql.info.h || 0
                readonly property real cs: Math.abs(Math.cos(rotation * Math.PI / 180)); readonly property real sn: Math.abs(Math.sin(rotation * Math.PI / 180))
                readonly property real fit: iw > 0 && ih > 0 ? Math.min(bw / (iw * cs + ih * sn), bh / (iw * sn + ih * cs)) : 0
                readonly property real k: fit > 1 ? 1 + (fit - 1) * ql.wholeT : fit
                width: fit > 0 ? iw * k : ql.rot % 180 ? bh : bw; height: fit > 0 ? ih * k : ql.rot % 180 ? bw : bh
                rotation: ql.rot
                Behavior on rotation { enabled: ql.spin; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                fillMode: Image.PreserveAspectFit
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { enabled: ql.t > 0.5; NumberAnimation { duration: Theme.tFast } }
                asynchronous: true; smooth: true; cache: true
                sourceSize: Qt.size(Math.min(2400, ql.width), Math.min(2400, ql.height))
                source: ql.kind === "imagen" ? Peek.image(ql.info.path, ql.info.w > 200 ? 8 / Math.max(1, ql.want.width - 16) : 0) : ql.kind === "video" ? Peek.frame(ql.info.path) : ""
            }
            Image {      // miniatura ya hecha mientras llega la grande
                visible: ql.kind === "imagen" && pic.opacity < 1; anchors.centerIn: pic; width: pic.width; height: pic.height; fillMode: Image.PreserveAspectFit; asynchronous: true
                sourceSize: Qt.size(256, 256); source: visible ? Quick.mini(ql.info.path) : ""
            }
            // Reproducir (vídeo): con el reproductor del sistema
            Rectangle {
                visible: ql.kind === "video" && opacity > 0; opacity: ql.inT; anchors.centerIn: parent; width: 72; height: 72; radius: 36
                color: plM.pressed ? Qt.rgba(0, 0, 0, 0.72) : plM.containsMouse ? Qt.rgba(0, 0, 0, 0.62) : Qt.rgba(0, 0, 0, 0.5); Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
                Icon { anchors.centerIn: parent; anchors.horizontalCenterOffset: 2; name: "media-playback-start-symbolic"; size: 30; color: "white" }
                MouseArea { id: plM; anchors.fill: parent; hoverEnabled: true; onClicked: ql.opened(ql.path) }
            }

            // Texto y código: se desplaza y se puede seleccionar
            Rectangle {
                visible: (ql.kind === "texto" || ql.kind === "codigo") && opacity > 0; opacity: ql.inT; anchors.fill: parent; color: "transparent"
                // Solo compone los renglones que se ven: un texto largo se abre al instante y no frena al cambiar de tamaño
                LongText {
                    id: tf
                    anchors.fill: parent; anchors.margins: 4; anchors.leftMargin: 18; anchors.rightMargin: 18; topMargin: 8; bottomMargin: 16
                    text: parent.visible ? ql.info.text || "" : ""
                    family: ql.kind === "codigo" ? Theme.fontMono : Theme.fontFamily; size: ql.kind === "codigo" ? 12 : 13; spacePages: false
                }
                OverlayScroll { flick: tf; edge: -14 }
            }

            // PDF: todas las páginas, dibujadas según se ven
            Rectangle {
                visible: ql.kind === "pdf" && opacity > 0; opacity: ql.inT; anchors.fill: parent; color: "transparent"
                ListView {
                    id: pages
                    OverlayScroll { flick: pages }
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; clip: true; spacing: 12
                    topMargin: 12; bottomMargin: 12; cacheBuffer: 600
                    model: ql.kind === "pdf" ? ql.info.pages : 0
                    delegate: Rectangle {
                        required property int index
                        width: pages.width; height: pg.status === Image.Ready ? width * pg.implicitHeight / Math.max(1, pg.implicitWidth) : width * (ql.info.w > 0 ? ql.info.h / ql.info.w : 1.414); color: "white"
                        Image { id: pg; anchors.fill: parent; asynchronous: true; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                sourceSize.width: Math.round(pages.width); source: Peek.page(ql.info.path, index + 1) }
                        Spinner { anchors.centerIn: parent; visible: pg.status === Image.Loading; running: visible }
                    }
                }
                Rectangle { visible: ql.info.pages > 1; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 14; width: pn.implicitWidth + 18; height: 24; radius: 12; color: Qt.rgba(0, 0, 0, 0.55)
                            Text { id: pn; anchors.centerIn: parent; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12
                                   text: qsTr("%1 de %2").arg(Math.max(1, pages.indexAt(10, pages.contentY + pages.height / 2) + 1)).arg(ql.info.pages || 0) } }
            }

            // Lo demás (carpetas, audio, comprimidos…): icono grande a la izquierda y sus datos, como el Finder
            Item {
                // Con texto y PDF solo hace el viaje: al llegar deja sitio al contenido
                opacity: ["", "texto", "codigo", "pdf"].indexOf(ql.kind) < 0 ? 1 : 1 - ql.inT; visible: opacity > 0 && !ql.media; anchors.fill: parent
                // Del tamaño con el que se queda, y en el viaje se escala (si cambia de medida hay que volver a dibujarlo y parpadea)
                readonly property bool free: ql.sized || ql.full
                readonly property real g: Math.round(Math.min(140, ((free ? ql.goalH : ql.want.height) - ql.barH) * 0.72, (free ? ql.goalW : ql.want.width) * 0.3))
                FileGlyph { id: bigG; readonly property real mid: (parent.width - width) / 2; x: ["", "texto", "codigo", "pdf"].indexOf(ql.kind) < 0 ? mid + (40 - mid) * ql.inT : mid; anchors.verticalCenter: parent.verticalCenter; width: parent.g; height: parent.g
                            scale: Math.min(1, parent.height * 0.9 / Math.max(1, parent.g), parent.width * 0.9 / Math.max(1, parent.g))
                            kind: ["video", "audio"].indexOf(ql.kind) >= 0 ? "archivo" : ql.kind || "archivo"; path: ql.info.path || "" }
                Column {
                    opacity: Math.max(0, 2 * ql.inT - 1); visible: opacity > 0; anchors.verticalCenter: parent.verticalCenter; x: 40 + parent.g + 32; width: parent.width - x - 28; spacing: 6
                    Text { width: parent.width; text: ql.info.name || ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 22; font.weight: Font.Bold; wrapMode: Text.WrapAnywhere; maximumLineCount: 3; elide: Text.ElideRight }
                    Text { width: parent.width; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13; wrapMode: Text.Wrap
                           text: ql.kind === "carpeta" ? (ql.info.items === 1 ? qsTr("1 ítem") : qsTr("%1 ítems").arg(ql.info.items || 0)) + " · " + (ql.info.partial ? qsTr("más de %1").arg(ql.info.size) : ql.info.size)
                                                       : (ql.info.mime || "") + " · " + (ql.info.size || "") }
                    Text { width: parent.width; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13; text: qsTr("Modificado: %1").arg(ql.info.modified || ""); wrapMode: Text.Wrap }
                    Item { visible: ql.kind === "audio"; width: 1; height: 6 }
                    ToolBtn { visible: ql.kind === "audio"; icon: Peek.playing === ql.path ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                              onClicked: Peek.playing === ql.path ? Peek.stop() : Peek.play(ql.path) }
                }
            }
          }
        }

        // ---- Índice de los elegidos ----
        GridView {
            id: idx
            opacity: ql.gridT * ql.inT; visible: opacity > 0; enabled: ql.grid; clip: true
            // Con su ancho definitivo: mientras la ventana cambia de tamaño las columnas no se reparten de nuevo
            anchors.horizontalCenter: parent.horizontalCenter; width: (ql.sized || ql.full ? card.width : ql.gridSize.width) - 32; y: ql.barH; height: parent.height - y - 16
            readonly property int cols: Math.max(1, Math.min(ql.paths.length, Math.floor(width / 170)))
            cellWidth: width / cols; cellHeight: 150; model: visible ? ql.paths : []
            OverlayScroll { flick: idx }
            delegate: Item {
                id: ic
                required property int index
                required property string modelData
                readonly property var inf: Files.infoForPath(modelData)
                width: idx.cellWidth; height: idx.cellHeight
                Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 10; color: im.pressed ? Theme.fillPressed : im.containsMouse || ql.index === ic.index ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } } }
                Image { id: ith; anchors.horizontalCenter: parent.horizontalCenter; y: 14; width: parent.width - 32; height: 92; fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize: Qt.size(256, 256)
                        source: ic.inf.kind === "imagen" ? Quick.mini(ic.modelData) : ""; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                FileGlyph { opacity: 1 - ith.opacity; visible: opacity > 0; anchors.horizontalCenter: parent.horizontalCenter; y: 20; width: 80; height: 80; kind: ic.inf.kind || "archivo"; path: ic.modelData }
                Text { x: 8; width: parent.width - 16; y: 116; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle; text: ic.inf.name || ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: im; anchors.fill: parent; hoverEnabled: true; onClicked: ql.zoomTo(ic.index) }
            }
        }

        // ---- Barra: cerrar, ampliar, nombre y acciones ----
        Rectangle {
            id: bar
            width: parent.width; height: ql.barH; color: Qt.rgba(0, 0, 0, 0.55 * ql.fullT); opacity: Math.max(0, (ql.t - 0.7) / 0.3); visible: opacity > 0
            MouseArea {
                anchors.fill: parent; enabled: !ql.full
                property point p
                onPressed: (m) => { p = Qt.point(m.x, m.y); ql.userX = ql.goalX; ql.userY = ql.goalY; ql.moved = true; ql.dragging = true }
                onPositionChanged: (m) => { ql.userX = Math.max(60 - card.width, Math.min(ql.width - 60, ql.userX + m.x - p.x)); ql.userY = Math.max(ql.topInset, Math.min(ql.height - 40, ql.userY + m.y - p.y)) }
                onReleased: ql.dragging = false
                onCanceled: ql.dragging = false
                onDoubleClicked: ql.full = true
            }
            Row {
                id: lb; x: 9; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                component B: ToolBtn { height: 28; iconSize: 13; ink: ql.ink }
                B { icon: Icons.closeX; onClicked: ql.closeRequested() }
                B { icon: ql.full ? "view-restore-symbolic" : "view-fullscreen-symbolic"; onClicked: ql.full = !ql.full }
                B { visible: ql.paths.length > 1; icon: "go-previous-symbolic"; onClicked: ql.step(-1) }
                B { visible: ql.paths.length > 1; icon: "go-next-symbolic"; onClicked: ql.step(1) }
                B { visible: ql.paths.length > 1; icon: "view-grid-symbolic"; on: ql.grid; onClicked: ql.grid = !ql.grid }
            }
            Text {
                x: lb.x + lb.width + 10; width: rb.x - x - 10; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle
                text: ql.grid ? qsTr("%1 ítems").arg(ql.paths.length) : (ql.info.name || ql.path.substring(ql.path.lastIndexOf("/") + 1)); color: ql.ink; opacity: ql.grid ? 1 : body.opacity
                font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold
            }
            Row {
                id: rb; anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                ToolBtn { opacity: body.opacity * (1 - ql.gridT); visible: ql.kind === "imagen" && opacity > 0; height: 28; text: qsTr("Girar"); ink: ql.ink; onClicked: { ql.spin = true; ql.rot -= 90 } }
                ToolBtn { opacity: 1 - ql.gridT; visible: opacity > 0; height: 28; text: qsTr("Abrir"); ink: ql.ink; onClicked: ql.opened(ql.path) }
            }
        }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 1; border.color: Theme.hairline; opacity: 1 - ql.fullT; visible: opacity > 0 }

        // ---- Redimensionar por los bordes ----
        Repeater {
            model: ql.full || !card.ready ? [] : [{ l: 1 }, { r: 1 }, { b: 1 }, { l: 1, b: 1 }, { r: 1, b: 1 }]
            MouseArea {
                id: rz
                required property var modelData
                readonly property bool l: !!modelData.l; readonly property bool r: !!modelData.r; readonly property bool b: !!modelData.b
                readonly property bool corner: b && (l || r)
                x: l ? 0 : r ? card.width - width : 14; y: b ? card.height - height : ql.barH
                width: corner ? 14 : b ? card.width - 28 : 6; height: corner ? 14 : b ? 6 : card.height - ql.barH - 14
                cursorShape: corner ? (l ? Qt.SizeBDiagCursor : Qt.SizeFDiagCursor) : b ? Qt.SizeVerCursor : Qt.SizeHorCursor
                property point p0; property rect g0
                onPressed: (m) => { p0 = mapToItem(ql, m.x, m.y); g0 = Qt.rect(ql.goalX, ql.goalY, ql.goalW, ql.goalH); ql.userW = g0.width; ql.userH = g0.height; ql.userX = g0.x; ql.userY = g0.y
                                    ql.sized = true; ql.moved = true; ql.dragging = true }
                onPositionChanged: (m) => {
                    const p = mapToItem(ql, m.x, m.y), dx = p.x - p0.x, dy = p.y - p0.y
                    if (r) ql.userW = Math.max(360, g0.width + dx)
                    if (l) { ql.userW = Math.max(360, g0.width - dx); ql.userX = g0.x + g0.width - ql.userW }
                    if (b) ql.userH = Math.max(220, g0.height + dy)
                }
                onReleased: ql.dragging = false
                onCanceled: ql.dragging = false
            }
        }
    }
}
