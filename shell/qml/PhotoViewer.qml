import QtQuick
import QtQuick.Window
import BCShell

// Una foto a ventana completa (Fotos): crece desde su sitio en la cuadrícula, con tira de miniaturas, zoom, información y
// edición (PhotoEditor). El vídeo se abre en el reproductor.
Item {
    id: pv
    property bool open: false
    property int row: -1
    property rect origin: Qt.rect(0, 0, 0, 0)   // celda de la que sale, en coordenadas de esta vista
    property bool editing: false
    property bool infoOn: false
    property var cell: null                     // función(row) → celda a la que volver al cerrar
    readonly property var it: { Photos.count; rev; return open || t > 0 ? Photos.at(row) : ({}) }
    property int rev: 0
    signal closed()
    signal trash(string path)
    signal menu(Item src)
    signal message(string text)
    readonly property bool has: it.path !== undefined
    property real t: 0                          // 0 = en la cuadrícula · 1 = abierta
    visible: open || t > 0.001
    Behavior on t { NumberAnimation { id: hero; duration: Theme.d(320); easing: Theme.springSmooth } }
    function show(r, rect) { row = r; origin = rect; z1 = 1; px = 0; py = 0; editing = false; open = true; t = 1; strip.sync(true); pv.forceActiveFocus() }
    function close() {
        if (editing) { stopEdit(false); return }
        z1 = 1; px = 0; py = 0; infoOn = false
        if (cell) origin = cell(row)
        open = false; t = 0; closed()
    }
    // De una foto a otra: la nueva entra con un paso corto hacia donde se avanza
    property real slide: 0
    property real seen: 1
    ParallelAnimation { id: turnTo; NumberAnimation { target: pv; property: "slide"; to: 0; duration: Theme.tSlow; easing: Theme.springSmooth } NumberAnimation { target: pv; property: "seen"; from: 0; to: 1; duration: Theme.tBase; easing.type: Easing.OutQuad } }
    function go(d) { const n = row + d; if (n < 0 || n >= Photos.count || editing) return; was.hold(true); if (!Theme.reduced && d) { slide = d > 0 ? 22 : -22; turnTo.restart() } row = n; z1 = 1; px = 0; py = 0; strip.sync(false) }
    function startEdit() { if (!has || it.video) return; z1 = 1; px = 0; py = 0; infoOn = false; edit.open(it.path); panel.tab = "ajustar"; panel.lock = 0; panel.lockKey = "libre"; editing = true }
    function stopEdit(keep) { if (keep) edit.save(); else { editing = false; edit.cropping = false; edit.open("") } }
    function turn() { if (has && !it.video) { want = it.path; edit.rotateFile(it.path) } }
    function fav() { if (has) Photos.setFavorite([it.path], !it.fav) }

    PhotoEdit {
        id: edit
        onSaved: (a, b) => { Photos.replaced(a, b); if (pv.editing) { pv.editing = false; edit.cropping = false } Photos.scan(); pv.rev++; pv.want = b; refresh.restart() }
        onFailed: (m) => pv.message(m)
    }
    property string want: ""
    // Tras guardar, la foto puede haber cambiado de nombre o de sitio en la lista
    Connections { target: Photos; function onListChanged() { if (pv.want !== "") { const r = Photos.rowOf(pv.want); if (r >= 0) pv.row = r } if (pv.open && pv.row >= Photos.count) pv.row = Photos.count - 1; if (pv.open && Photos.count === 0) pv.close(); pv.rev++ } }
    Timer { id: refresh; interval: 1500; onTriggered: { pv.want = ""; edit.open("") } }

    // Fondo, con las esquinas de la ventana
    Rectangle { anchors.fill: parent; radius: Theme.radiusWindow; opacity: Math.min(1, pv.t * 1.6); color: pv.editing ? "#161618" : Theme.tone("#1c1c1e", "#ffffff"); Behavior on color { ColorAnimation { duration: Theme.cSlow } } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }

    property real edK: editing ? 1 : 0; Behavior on edK { NumberAnimation { duration: Theme.tBase; easing.type: Easing.InOutQuad } }
    readonly property color ink: Theme.blend(Theme.tone("#ffffff", "#1c1c1e"), Qt.rgba(1, 1, 1, 1), edK)
    readonly property real panelW: 284

    // ———— La foto ————
    Item {
        id: stage
        x: 0; y: 56; width: parent.width - (pv.editing ? pv.panelW : 0); height: parent.height - y - (pv.editing ? 20 : 74)
        Behavior on width { enabled: pv.t === 1; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        Behavior on height { enabled: pv.t === 1; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        clip: pv.z1 > 1.001
        readonly property bool live: pv.editing && edit.preview !== ""
        readonly property real ratio: live ? edit.ratio : pv.has && pv.it.h > 0 ? pv.it.w / pv.it.h : big.implicitHeight > 1 ? big.implicitWidth / big.implicitHeight : 1.5
        readonly property real pad: pv.editing ? 28 : 0
        // Sin ampliar una foto pequeña más allá del doble
        readonly property real most: live || !pv.has || !pv.it.w ? 1e6 : pv.it.w * 2 / Math.max(1, Screen.devicePixelRatio)
        readonly property real fw: Math.max(1, Math.min(most, width - 2 * pad, (height - 2 * pad) * ratio))
        readonly property real fh: fw / ratio
        // La foto de antes, que se apaga donde estaba mientras entra la nueva (al pasar, al borrar y al girarla)
        Image {
            id: was
            property var last: null                 // lo último que se vio entero, con su tamaño
            property bool held: false
            function note() { last = { src: big.source, side: big.side, w: pv.has ? pv.it.w : 0, h: pv.has ? pv.it.h : 0 } }
            function hold(now) {                     // now: aún está puesta la de antes; si no, se calcula dónde estaba
                if (pv.t < 1 || !pv.open || pv.editing || Theme.reduced || !last) return
                if (now) { held = true; Qt.callLater(() => was.held = false); x = pic.x; y = pic.y; width = pic.width; height = pic.height }
                else { if (held || !(last.w > 0 && last.h > 0)) return; const r = last.w / last.h, f = Math.min(last.w * 2 / Math.max(1, Screen.devicePixelRatio), stage.width, stage.height * r)
                       width = f; height = f / r; x = (stage.width - width) / 2; y = (stage.height - height) / 2; if (!turnTo.running) pv.seen = 0; turnTo.restart() }
                source = ""                          // si aún se apagaba otra, ya borrada, cambiar el tamaño la volvería a pedir
                sourceSize = Qt.size(last.side, last.side); source = last.src; out.restart()
            }
            fillMode: Image.PreserveAspectFit; smooth: true; visible: opacity > 0; opacity: 0
            // No se suelta de la memoria al cambiar: si se ha borrado, ya no se podría volver a leer y no habría qué apagar
            // Con el mismo encaje que ellas: si no, para Qt es otra imagen y no guarda la que hace falta
            Image { visible: false; fillMode: Image.PreserveAspectFit; sourceSize: was.last ? Qt.size(was.last.side, was.last.side) : Qt.size(1, 1); source: was.last ? was.last.src : ""; asynchronous: true }
            NumberAnimation { id: out; target: was; property: "opacity"; from: 1; to: 0; duration: Theme.tSlow; easing.type: Easing.InOutQuad; onFinished: was.source = "" }
        }
        readonly property string shownKey: pv.has ? pv.it.path + pv.it.stamp : ""
        onShownKeyChanged: if (shownKey !== "") was.hold(false)
        Item {
            id: pic
            readonly property real ex: (stage.width - width1) / 2 + pv.px + pv.slide
            readonly property real ey: (stage.height - height1) / 2 + pv.py
            readonly property real width1: stage.fw * pv.z1
            readonly property real height1: stage.fh * pv.z1
            // Quieta, a puntos enteros de la pantalla: a medio punto, al 125 y al 150 % asomaban rayitas en los bordes
            readonly property bool still: pv.t >= 1 && pv.z1 === 1
            readonly property real dpr: Math.max(1, Screen.devicePixelRatio)
            function snap(v) { return still ? Math.round(v * dpr) / dpr : v }
            x: pv.t >= 1 ? snap(ex) : pv.origin.x - stage.x + (ex - pv.origin.x + stage.x) * pv.t
            y: pv.t >= 1 ? snap(ey) : pv.origin.y - stage.y + (ey - pv.origin.y + stage.y) * pv.t
            width: pv.t >= 1 ? snap(width1) : pv.origin.width + (width1 - pv.origin.width) * pv.t
            height: pv.t >= 1 ? snap(height1) : pv.origin.height + (height1 - pv.origin.height) * pv.t
            opacity: (!pv.open && pv.origin.width === 0 ? pv.t : 1) * pv.seen
            // Miniatura (ya hecha) mientras llega la grande; al crecer solo se dibuja ella
            Image { id: mini; anchors.fill: parent; visible: big.opacity < 1 || pv.t < 1; fillMode: Image.PreserveAspectCrop; asynchronous: false; smooth: true; sourceSize: Qt.size(512, 512); source: pv.has ? (pv.it.stamp, Quick.mini(pv.it.path, "encaja")) : "" }
            Image {
                id: big
                anchors.fill: parent; opacity: status === Image.Ready && pv.t >= 1 ? 1 : 0; visible: opacity > 0 && !stage.live; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true         // con caché: la que se va la aprovecha para apagarse entera
                onStatusChanged: if (status === Image.Ready) was.note()
                readonly property int side: Math.min(2400, Math.ceil(Math.max(stage.width, stage.height) * Math.max(1, Screen.devicePixelRatio) / 200) * 200)
                sourceSize: Qt.size(side, side)
                source: !pv.has || pv.t < 1 && !pv.open ? "" : pv.it.video ? Peek.frame(pv.it.path) : Peek.image(pv.it.path, 0, pv.it.stamp)
            }
            // Ampliada: la foto con todos sus píxeles
            Image { anchors.fill: parent; visible: status === Image.Ready && pv.z1 > 1.05 && !stage.live; fillMode: Image.PreserveAspectFit; asynchronous: true; autoTransform: true; smooth: pv.z1 * stage.fw < 2 * sourceSize.width; cache: false
                    source: pv.z1 > 1.3 && pv.has && !pv.it.video && !pv.editing ? "file://" + pv.it.path.split("/").map(encodeURIComponent).join("/") : "" }
            Image { anchors.fill: parent; visible: stage.live; fillMode: Image.PreserveAspectFit; cache: false; smooth: true; source: visible ? (cmp.pressed ? edit.before : edit.preview) : "" }
            PhotoCrop { anchors.fill: parent; visible: stage.live && panel.tab === "recortar"; crop: panel.crop; lock: panel.lock; onMoved: (c) => edit.set("recorte", c); onReleased: edit.commit() }
            Rectangle {
                opacity: pv.has && pv.it.video && pv.t >= 1 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.centerIn: parent; width: 76; height: 76; radius: 38; color: play.pressed ? Qt.rgba(0, 0, 0, 0.7) : Qt.rgba(0, 0, 0, 0.45); Behavior on color { ColorAnimation { duration: Theme.cPress } } border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
                Icon { anchors.centerIn: parent; anchors.horizontalCenterOffset: 2; name: "media-playback-start-symbolic"; size: 32; color: "white" }
                MouseArea { id: play; z: 2; anchors.fill: parent; onClicked: Launcher.run("mpv", ["--", pv.it.path]) }
            }
        }
    }
    // Zoom y desplazamiento
    property real z1: 1
    property real px: 0
    property real py: 0
    readonly property real maxZ: Math.max(3, has && it.w ? it.w * 2 / Math.max(1, stage.fw) : 6)
    function clampPan() { const mx = Math.max(0, (stage.fw * z1 - stage.width) / 2), my = Math.max(0, (stage.fh * z1 - stage.height) / 2); px = Math.max(-mx, Math.min(mx, px)); py = Math.max(-my, Math.min(my, py)) }
    function zoomTo(z, vx, vy) { z = Math.max(1, Math.min(maxZ, z)); const cx = vx - stage.width / 2, cy = vy - stage.height / 2, k = z / z1; px = cx - (cx - px) * k; py = cy - (cy - py) * k; z1 = z; clampPan() }
    ParallelAnimation { id: zoomAn; property real zz: 1; property real xx: 0; property real yy: 0
        NumberAnimation { target: pv; property: "z1"; to: zoomAn.zz; duration: Theme.tSlow; easing: Theme.springSmooth }
        NumberAnimation { target: pv; property: "px"; to: zoomAn.xx; duration: Theme.tSlow; easing: Theme.springSmooth }
        NumberAnimation { target: pv; property: "py"; to: zoomAn.yy; duration: Theme.tSlow; easing: Theme.springSmooth } }
    function smartZoom(vx, vy) {
        const z0 = z1, x0 = px, y0 = py
        if (z1 > 1.01) { zoomAn.zz = 1; zoomAn.xx = 0; zoomAn.yy = 0 } else { zoomTo(2.5, vx, vy); zoomAn.zz = z1; zoomAn.xx = px; zoomAn.yy = py; z1 = z0; px = x0; py = y0 }
        zoomAn.restart()
    }
    MouseArea {
        x: stage.x; y: stage.y; width: stage.width; height: stage.height; enabled: pv.t >= 1 && !pv.editing && pv.has; z: -1; parent: stage
        property real x0: 0; property real y0: 0; property real a: 0; property real b: 0
        cursorShape: pv.z1 > 1.01 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: (e) => { x0 = e.x; y0 = e.y; a = pv.px; b = pv.py; if (e.button === Qt.RightButton) pv.menu(this) }
        onPositionChanged: (e) => { if (pv.z1 > 1.01) { pv.px = a + e.x - x0; pv.py = b + e.y - y0; pv.clampPan() } }
        onDoubleClicked: (e) => pv.smartZoom(e.x, e.y)
        onWheel: (w) => { if (w.modifiers & Qt.ControlModifier) pv.zoomTo(pv.z1 * Math.pow(1.0018, w.angleDelta.y), w.x, w.y)
                          else if (pv.z1 > 1.01) { pv.px += w.angleDelta.x / 2; pv.py += w.angleDelta.y / 2; pv.clampPan() }
                          else { acc += Math.abs(w.angleDelta.x) > Math.abs(w.angleDelta.y) ? w.angleDelta.x : 0; if (Math.abs(acc) >= 120) { pv.go(acc > 0 ? -1 : 1); acc = 0 } } }
        property real acc: 0
    }
    PinchHandler { target: null; enabled: pv.t >= 1 && !pv.editing; property real base: 1; onActiveChanged: if (active) base = pv.z1; onActiveScaleChanged: if (active) pv.zoomTo(base * activeScale, centroid.position.x - stage.x, centroid.position.y - stage.y) }

    // ———— Barra ————
    component Cap: Rectangle {
        default property alias kids: capRow.data
        width: capRow.width + 8; height: Theme.toolH; radius: height / 2; color: Theme.blend(Theme.tone(Qt.rgba(1, 1, 1, 0.09), Qt.rgba(0, 0, 0, 0.05)), Qt.rgba(1, 1, 1, 0.09), pv.edK); border.width: 1; border.color: Theme.blend(Theme.tone(Qt.rgba(1, 1, 1, 0.1), Qt.rgba(0, 0, 0, 0.08)), Qt.rgba(1, 1, 1, 0.1), pv.edK)
        Row { id: capRow; x: 4; anchors.verticalCenter: parent.verticalCenter }
    }
    component TB: Rectangle {
        id: tb
        property string icon; property string tip; property color c: pv.ink; property bool on: false
        signal hit()
        width: 36; height: 28; radius: 14; color: tbm.pressed ? Qt.rgba(0.5, 0.5, 0.5, 0.4) : tbm.containsMouse || on ? Qt.rgba(0.5, 0.5, 0.5, 0.22) : Qt.rgba(0.5, 0.5, 0.5, 0); opacity: enabled ? 1 : 0.35
        Behavior on color { ColorAnimation { duration: Theme.cFast } }
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        IconFade { anchors.centerIn: parent; name: tb.icon; size: 16; color: tb.c }
        MouseArea { id: tbm; anchors.fill: parent; hoverEnabled: true; onClicked: tb.hit() }
        KeyFocus { name: tb.tip; onPress: tb.hit() }
        Tip { text: tb.tip }
    }
    property Item barHost: null                 // hueco en la barra de la ventana: por debajo de ella no llegaban los clics
    Item {
        id: bar
        parent: pv.barHost || pv
        width: parent ? parent.width : 0; height: 52; opacity: pv.t; visible: opacity > 0
        // Ver
        // De ver a editar, los botones se funden
        property real e: pv.editing ? 1 : 0
        Behavior on e { enabled: pv.t === 1; NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
        Cap { opacity: 1 - bar.e; visible: opacity > 0; x: 96; anchors.verticalCenter: parent.verticalCenter; TB { icon: "go-previous-symbolic"; tip: qsTr("Volver"); onHit: pv.close() } }
        Column {
            opacity: 1 - bar.e; visible: opacity > 0; anchors.verticalCenter: parent.verticalCenter
            // Centrado en la ventana; si no cabe, se aparta de los botones antes que recortar la fecha
            readonly property real room: tools.x - 24 - 148
            width: Math.max(80, Math.min(room, Math.max(whenT.implicitWidth, orderT.implicitWidth) + 2)); x: Math.min((parent.width - width) / 2, tools.x - 12 - width)
            Text { id: whenT; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: pv.it.when || ""; color: pv.ink; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
            Text { id: orderT; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: pv.has ? Theme.hour(pv.it.hour) + " · " + qsTr("%1 de %2").arg(pv.row + 1).arg(Photos.count) : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
        }
        Row {
            id: tools
            opacity: 1 - bar.e; visible: opacity > 0; enabled: !pv.editing; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            Cap {
                TB { icon: "dialog-information-symbolic"; tip: qsTr("Información"); on: pv.infoOn; onHit: pv.infoOn = !pv.infoOn }
                TB { icon: "share-symbolic"; tip: qsTr("Compartir"); onHit: pv.menu(this) }
                TB { icon: pv.it.fav ? "heart-fill-symbolic" : "heart-symbolic"; c: pv.it.fav ? Theme.systemRed : pv.ink; tip: pv.it.fav ? qsTr("Quitar de Favoritas") : qsTr("Añadir a Favoritas"); onHit: pv.fav() }
                TB { icon: "rotate-left-symbolic"; tip: qsTr("Girar"); enabled: pv.has && !pv.it.video; onHit: pv.turn() }
                TB { icon: "user-trash-symbolic"; tip: qsTr("Eliminar"); onHit: pv.trash(pv.it.path) }
            }
            ToolBtn { text: qsTr("Editar"); enabled: pv.has && !pv.it.video; onClicked: pv.startEdit() }
        }
        // Editar
        ToolBtn { id: back; opacity: bar.e; visible: opacity > 0; enabled: pv.editing; x: 96; anchors.verticalCenter: parent.verticalCenter; dark: true; text: edit.edited ? qsTr("Volver al original") : qsTr("Cancelar"); onClicked: { if (edit.edited) edit.revert(); else pv.stopEdit(false) } }
        Segmented { dark: true; opacity: bar.e; visible: opacity > 0; enabled: pv.editing; anchors.centerIn: parent; anchors.horizontalCenterOffset: -20; current: panel.tab; onPicked: (k) => panel.tab = k
                    options: [ { k: "ajustar", icon: "photo-adjust-symbolic" }, { k: "filtros", icon: "photo-filters-symbolic" }, { k: "recortar", icon: "crop-symbolic" } ] }
        Row {
            opacity: bar.e; visible: opacity > 0; enabled: pv.editing; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            Cap {
                TB { icon: "edit-undo-symbolic"; tip: qsTr("Deshacer"); enabled: edit.canUndo; onHit: edit.undo() }
                TB { icon: "edit-redo-symbolic"; tip: qsTr("Rehacer"); enabled: edit.canRedo; onHit: edit.redo() }
                TB { id: cmpB; icon: "view-reveal-symbolic"; tip: qsTr("Mantén pulsado para ver el original")
                     MouseArea { id: cmp; anchors.fill: parent; enabled: panel.tab !== "recortar" } }
                TB { icon: "photo-enhance-symbolic"; tip: qsTr("Mejorar"); onHit: edit.enhance() }
            }
            Rectangle {
                width: Math.ceil(okT.implicitWidth) + 32; height: Theme.toolH; radius: height / 2; color: okM.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent; Behavior on color { ColorAnimation { duration: Theme.cPress } } opacity: edit.ready && !edit.saving ? 1 : 0.6; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                Text { id: okT; anchors.centerIn: parent; text: edit.saving ? qsTr("Guardando…") : qsTr("OK"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                MouseArea { id: okM; anchors.fill: parent; enabled: edit.ready && !edit.saving; onClicked: pv.stopEdit(true) }
                KeyFocus { name: qsTr("OK"); onPress: pv.stopEdit(true) }
            }
        }
    }
    PhotoEditor {
        id: panel
        edit: edit; visible: pv.editing || x < pv.width; enabled: pv.editing
        width: pv.panelW; height: parent.height - 60; y: 56; x: pv.editing ? parent.width - width : parent.width
        Behavior on x { enabled: pv.t === 1; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    }

    // ———— Tira de miniaturas ————
    ListView {
        id: strip
        anchors.bottom: parent.bottom; anchors.bottomMargin: 14; x: 20; width: parent.width - 40; height: 46; orientation: ListView.Horizontal; clip: true; spacing: 3; reuseItems: true
        opacity: pv.editing ? 0 : pv.t; visible: opacity > 0; Behavior on opacity { enabled: pv.t === 1; NumberAnimation { duration: Theme.tBase } }
        model: pv.visible ? Photos : null; boundsBehavior: Flickable.StopAtBounds
        header: Item { width: strip.width / 2 - 23; height: 1 } footer: Item { width: strip.width / 2 - 23; height: 1 }
        // Al centro la que se ve; se pone en el sitio sin recorrer las demás
        function sync(now) { const x = originX + strip.width / 2 - 23 + pv.row * 43 + 23 - width / 2 + (pv.row > 0 ? 0 : 0); mv.stop(); if (now || !pv.open) positionViewAtIndex(pv.row, ListView.Center); else { const from = contentX; positionViewAtIndex(pv.row, ListView.Center); const to = contentX; contentX = from; if (Math.abs(to - from) < 900) { mv.to = to; mv.restart() } else contentX = to } }
        NumberAnimation { id: mv; target: strip; property: "contentX"; duration: Theme.tSlow; easing: Theme.springSmooth }
        delegate: Item {
            required property int index
            required property string path
            required property var stamp
            width: 40; height: 46
            Image { opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; asynchronous: true; sourceSize: Qt.size(40 * Math.max(1, Screen.devicePixelRatio), 40 * Math.max(1, Screen.devicePixelRatio)); source: (parent.stamp, Quick.mini(parent.path, "recorta")) }
            Rectangle { opacity: parent.index === pv.row ? 1 : 0; visible: opacity > 0; Behavior on opacity { enabled: !strip.moving; NumberAnimation { duration: Theme.tFast } }
                        anchors.fill: parent; anchors.margins: 1; color: "transparent"; border.width: 2; border.color: Theme.accent; radius: 3 }
            MouseArea { anchors.fill: parent; onClicked: pv.go(parent.index - pv.row) }
        }
    }

    // ———— Información ————
    Rectangle {
        id: infoCard
        readonly property var x1: pv.infoOn && pv.has && !pv.it.video ? Files.imageInfo(pv.it.path) : ({})
        anchors.right: parent.right; anchors.rightMargin: 14; y: 60; width: 304; height: Math.round(tall); radius: 16; clip: tall !== ic.height + 30      // 304: «ISO 100 · 35 mm» en una línea
        property real tall: ic.height + 30
        Behavior on tall { enabled: infoCard.opacity === 1; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        color: Theme.tone("#2b2b2e", "#f6f6f8"); border.width: 1; border.color: Theme.hairline
        opacity: pv.infoOn && !pv.editing ? 1 : 0; visible: opacity > 0; scale: pv.infoOn ? 1 : 0.96; transformOrigin: Item.TopRight
        Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        Behavior on scale { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        MouseArea { anchors.fill: parent }
        Column {
            id: ic; x: 16; y: 14; width: parent.width - 32; spacing: 8
            Text { width: parent.width; wrapMode: Text.WrapAnywhere; maximumLineCount: 2; elide: Text.ElideRight; text: pv.it.name || ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold }
            Text { width: parent.width; wrapMode: Text.Wrap; text: (pv.it.when || "") + " · " + Theme.hour(pv.it.hour); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
            Line { width: parent.width }
            Repeater {
                model: [ [qsTr("Cámara"), infoCard.x1.camera], [qsTr("Objetivo"), infoCard.x1.lens], [qsTr("Exposición"), infoCard.x1.exposure], [qsTr("Tamaño"), pv.it.w ? pv.it.w + " × " + pv.it.h + (pv.it.video ? "" : " · " + (pv.it.w * pv.it.h / 1e6).toLocaleString(Qt.locale(), "f", 1) + " MP") : ""], [qsTr("Archivo"), pv.it.size], [qsTr("Carpeta"), pv.it.folder] ].filter(r => r[1])
                Item { required property var modelData; width: ic.width; height: v.height
                       Text { text: parent.modelData[0]; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                       Text { id: v; anchors.right: parent.right; width: parent.width - 76; horizontalAlignment: Text.AlignRight; wrapMode: Text.Wrap; text: parent.modelData[1]; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 } }
            }
        }
    }

    Keys.onPressed: (e) => {
        e.accepted = true
        const ctrl = e.modifiers & Qt.ControlModifier
        if (editing) {
            if (e.key === Qt.Key_Escape) stopEdit(false); else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) stopEdit(true)
            else if (ctrl && e.key === Qt.Key_Z) { if (e.modifiers & Qt.ShiftModifier) edit.redo(); else edit.undo() }
            else if (e.key === Qt.Key_A) panel.tab = "ajustar"; else if (e.key === Qt.Key_F) panel.tab = "filtros"; else if (e.key === Qt.Key_C) panel.tab = "recortar"
            else e.accepted = false
        } else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Space) close()
        else if (e.key === Qt.Key_Left) go(-1); else if (e.key === Qt.Key_Right) go(1)
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) startEdit()
        else if (e.key === Qt.Key_Period || !ctrl && e.key === Qt.Key_F) fav()
        else if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) trash(it.path)
        else if (ctrl && e.key === Qt.Key_I) infoOn = !infoOn
        else if (ctrl && e.key === Qt.Key_R) turn()
        else if (e.key === Qt.Key_Plus) zoomTo(z1 * 1.25, stage.width / 2, stage.height / 2); else if (e.key === Qt.Key_Minus) zoomTo(z1 / 1.25, stage.width / 2, stage.height / 2)
        else e.accepted = false
    }
    readonly property alias editor: edit
    readonly property alias tabs: panel
}
