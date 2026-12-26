import QtQuick
import BCShell

// Centro de notificaciones (clic en la fecha y hora): notificaciones reales del servicio
// org.freedesktop.Notifications de BC OS apiladas por app, y debajo los widgets (Tiempo, Baterías, Calendario, Recordatorios).
// Medidas de macOS 27: docs/escritorio/REFERENCIA-MACOS27.md
Item {
    id: nc
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    width: px(344)
    property real maxH: 2000            // alto disponible (Panel): si no cabe, se desplaza
    height: Math.min(maxH, col.height)
    readonly property bool lightBg: Quick.wallpaperTopLight(Settings.wallpaper)
    readonly property bool busyBg: Quick.wallpaperTopMixed(Settings.wallpaper)
    // Con una ventana debajo, el color del fondo de pantalla no dice nada: el título va sobre una placa del tema
    function under(w) { return !w.minimized && w.rectW > 0 && w.decoX + w.rectW > UiState.sw - width - px(32) && w.decoX < UiState.sw && w.decoY < px(Theme.barH + 74) }
    readonly property bool covered: {
        const cur = Sway.workspaces.filter(w => w.visible || w.focused).map(w => w.name)
        return Sway.windows.some(w => cur.indexOf(w.workspace) >= 0 && under(w))
    }
    readonly property bool lightHead: covered ? !Theme.dark : lightBg
    readonly property real plate: covered || busyBg ? 1 : 0
    property date now: new Date()
    Timer { interval: 30000; running: nc.visible; repeat: true; triggeredOnStart: true; onTriggered: nc.now = (AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date()) }

    // «Hace 27 min», «8:23 p. m.», «ayer», «18 dic»
    function clock(d) {
        const h = d.getHours(), m = ("0" + d.getMinutes()).slice(-2)
        return Settings.clock24 ? h + ":" + m : (h % 12 || 12) + ":" + m + (h < 12 ? "\u202fa.\u202fm." : "\u202fp.\u202fm.")
    }
    function ago(iso) {
        const d = new Date(iso), m = Math.round((now - d) / 60000)
        if (m < 1) return qsTr("ahora")
        if (m < 60) return qsTr("Hace %1 min").arg(m)
        if (d.toDateString() === now.toDateString()) return clock(d)
        const y = new Date(now); y.setDate(y.getDate() - 1)
        return d.toDateString() === y.toDateString() ? qsTr("ayer") : d.toLocaleDateString(Qt.locale(AppConfig.language), Theme.dfmt("d MMM"))
    }

    // ---- Notificaciones apiladas por app -----------------------------------------------------------------
    property var openApps: ({})        // pilas desplegadas
    property bool showAll: false
    readonly property var groups: {
        const g = [], by = {}
        Notifications.history.forEach((n, i) => { const k = n.app || "", e = Object.assign({ idx: i }, n)
            if (by[k] === undefined) { by[k] = g.length; g.push({ app: k, items: [e] }) } else g[by[k]].items.push(e) })
        return g
    }
    readonly property var rows: {
        const r = [], l = showAll ? groups : groups.slice(0, 3)
        for (const g of l) {
            const open = !!openApps[g.app] && g.items.length > 1
            if (open) g.items.forEach((n, i) => r.push({ k: key(n), n: n, more: 0, app: g.app, first: i === 0, open: true }))
            else r.push({ k: key(g.items[0]), n: g.items[0], more: g.items.length - 1, app: g.app, all: g.items.map(x => x.idx), open: false })
        }
        return r
    }
    function key(n) { return "" + n.id }      // la tarjeta de arriba de la pila sigue siendo la misma al desplegarla
    readonly property int hidden: groups.slice(3).reduce((a, g) => a + g.items.length, 0)
    function setOpen(app, on) { const o = Object.assign({}, openApps); if (on) o[app] = true; else delete o[app]; openApps = o }
    onVisibleChanged: if (!visible) { showAll = false; openApps = ({}); editing = false; UiState.cityEdit = false }

    // ---- Widgets (se guardan en el mismo ajuste que los del escritorio, clave «_centro») ---------------------
    property bool editing: false
    readonly property var catalog: [ { k: "tiempo", t: qsTr("Tiempo"), i: "weather-few-clouds-symbolic" }, { k: "baterias", t: qsTr("Baterías"), i: "battery-level-80-symbolic" },
                                     { k: "calendario", t: qsTr("Calendario"), i: "office-calendar" }, { k: "recordatorios", t: qsTr("Recordatorios"), i: "view-list-symbolic" } ]
    readonly property var layout: { try { return JSON.parse(Settings.widgetLayout || "{}") } catch (e) { return {} } }
    readonly property var list: layout._centro || (Batteries.devices.length > 0 ? ["tiempo", "baterias", "calendario"] : ["tiempo", "calendario", "recordatorios"])
    function setWidget(k, on) { const l = Object.assign({}, layout), a = list.filter(x => x !== k); if (on) a.push(k); l._centro = a; Settings.widgetLayout = JSON.stringify(l) }

    // Cristal que se mantiene alineado con el fondo al desplazar la columna o recolocarse
    component NGlass: Glass {
        id: ng
        anchors.fill: parent; tintBoost: Theme.dark ? 0.42 : 0.18
        Connections { target: flick; function onContentYChanged() { ng.sync() } }
        Connections { target: col; function onHeightChanged() { ng.sync() } }
        Connections { target: ng.parent; function onYChanged() { ng.sync() } ignoreUnknownSignals: true }
        Connections { target: ng.parent ? ng.parent.parent : null; function onYChanged() { ng.sync() } ignoreUnknownSignals: true }
    }
    // Pastilla de texto («7 notificaciones más», «Editar widgets»)
    component Chip: Rectangle {
        id: chip
        property string text
        property bool strong: false
        signal clicked()
        width: chipM2.width + px(20); height: px(24); radius: height / 2; border.width: strong ? 0 : 1; border.color: Theme.toolRim
        color: strong ? (chipM.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent) : Theme.chip(chipM.containsMouse)
        Behavior on color { ColorAnimation { duration: Theme.cHover } }
        Behavior on width { enabled: chip.visible; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        TextMetrics { id: chipM2; font: chipT.font; text: chip.text }
        TextFade { id: chipT; anchors.centerIn: parent; text: chip.text; color: chip.strong ? "white" : Theme.tone("#B8B8BC", "#5A5A5E"); Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.font; font.pixelSize: px(12); font.weight: Font.Medium }
        MouseArea { id: chipM; anchors.fill: parent; hoverEnabled: true; onClicked: chip.clicked() }
        KeyFocus { name: chip.text; onPress: chip.clicked() }
    }
    component Cross: Rectangle {
        id: cr
        signal clicked()
        width: px(20); height: width; radius: width / 2; color: Theme.chip(crM.containsMouse); border.width: 1; border.color: Theme.toolRim
        Behavior on color { ColorAnimation { duration: Theme.cHover } }
        Icon { anchors.centerIn: parent; name: "window-close-symbolic"; size: Math.round(cr.width * 0.6); color: Theme.tone("white", Theme.ink) }
        MouseArea { id: crM; anchors.fill: parent; anchors.margins: -px(3); hoverEnabled: true; onClicked: cr.clicked() }
        KeyFocus { name: qsTr("Cerrar"); onPress: cr.clicked() }
    }
    // Quitar un widget (en edición)
    component Minus: Rectangle {
        property string key
        opacity: nc.editing ? 1 : 0; visible: opacity > 0; scale: 0.6 + 0.4 * opacity; Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
        z: 6; x: -px(6); y: -px(6); width: px(22); height: width; radius: width / 2; color: Theme.tone("#5A5A5E", Theme.gray)
        Rectangle { anchors.centerIn: parent; width: px(10); height: px(2); radius: 1; color: "white" }
        MouseArea { anchors.fill: parent; anchors.margins: -px(4); onClicked: nc.setWidget(parent.key, false) }
    }
    QtObject { id: wob; property real r: 0 }
    SequentialAnimation {
        running: nc.editing && !Theme.reduced && Render.scaleAnimations; loops: Animation.Infinite
        onStopped: wob.r = 0
        NumberAnimation { target: wob; property: "r"; to: 0.5; duration: 110 }
        NumberAnimation { target: wob; property: "r"; to: -0.5; duration: 220 }
        NumberAnimation { target: wob; property: "r"; to: 0; duration: 110 }
    }

    HoverHandler { id: over }
    Flickable {
        id: flick
        // Aire a los lados: los botones × y las sombras asoman por fuera de las tarjetas
        x: -px(12); width: nc.width + px(12) + Math.min(px(16), px(12)); height: parent.height
        contentHeight: col.height; clip: contentHeight > height; interactive: contentHeight > height; boundsBehavior: Flickable.StopAtBounds
    Column {
        id: col
        x: px(12); width: nc.width; bottomPadding: px(12)
        // Cabecera: título centrado a 32 bajo la barra y × a la derecha; las tarjetas empiezan a 50
        Item {
            width: parent.width; height: px(50)
            // Fondos con rayas o detalle: placa tenue detrás del título
            Rectangle { opacity: nc.plate; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                        readonly property bool two: nc.rows.length === 0       // también detrás de «No hay notificaciones»
                        x: -px(10); y: px(16); width: Math.ceil(ncT.implicitWidth) + px(22); height: two ? px(59) : px(32); radius: px(16)
                        Behavior on height { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                        color: nc.covered ? Theme.tone(Qt.rgba(0.13, 0.13, 0.14, 0.92), Qt.rgba(0.97, 0.97, 0.98, 0.94)) : nc.lightBg ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.34)
                        border.width: nc.covered ? 1 : 0; border.color: Theme.hairline }
            Text { id: ncT; x: px(1); y: px(32) - height / 2; text: qsTr("Centro de notificaciones"); color: nc.lightHead ? Theme.ink : nc.covered ? "white" : Theme.barText
                   font.family: Theme.font; font.pixelSize: px(17); font.weight: Font.DemiBold
                   style: nc.lightHead || nc.plate > 0 ? Text.Normal : Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.18) }
            Cross { opacity: Notifications.history.length > 0 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    anchors.right: parent.right; y: px(32) - height / 2; onClicked: Notifications.clearHistory() }
        }
        Keyed { id: kRows; list: nc.rows; key: "k"; linger: Theme.tSlow }
        Repeater {
            model: kRows.model
            delegate: Item {
                id: slot
                required property string k
                required property bool out
                readonly property var modelData: kRows.map[k]
                readonly property var n: modelData.n
                // Al llegar se abre hueco y al quitarla se cierra: las de abajo se mueven, en vez de saltar
                property bool born: kRows.quiet
                // Con sus botones a la vista hasta salir del Centro: si se cerrara al pasar a la de debajo, esa se movería
                property bool lit: false
                Connections { target: over; function onHoveredChanged() { if (!over.hovered) slot.lit = false } }
                Component.onCompleted: born = true
                property real fold: born && !out ? 1 : 0
                Behavior on fold { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                property real tail: modelData.more > 1 ? 14 : modelData.more > 0 ? 8 : 0
                Behavior on tail { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                enabled: !out; opacity: Math.max(0, 1.6 * fold - 0.6); visible: opacity > 0; z: out ? -1 : 0
                function drop() { const l = modelData.all ? modelData.all.slice().sort((a, b) => b - a) : [n.idx]; for (const i of l) Notifications.removeAt(i) }
                width: col.width; height: Math.round(slot.fold * (card.height + px(slot.tail) + px(14)))
                // Pila: las tarjetas de detrás asoman por abajo, cada vez más estrechas
                Repeater {
                    model: 2
                    Rectangle { required property int index; property real t: index < slot.modelData.more ? 1 : 0; Behavior on t { NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
                                opacity: card.opacity * t; visible: opacity > 0; z: -1 - index; x: px(14 + 12 * index); width: card.width - 2 * x; height: px(40); y: card.height - height + px(8 + 6 * index); radius: px(18)
                                color: Theme.tone(Qt.rgba(0.16, 0.16, 0.17, index ? 0.55 : 0.8), Qt.rgba(1, 1, 1, index ? 0.45 : 0.7)); border.width: 1; border.color: Theme.toolRim }
                }
                Item {
                    id: card
                    width: col.width; height: px(26) + tx.height + acts.room
                    SwipeAway { id: away; card: card; onGone: slot.drop(); onTapped: { if (slot.modelData.more > 0) nc.setOpen(slot.modelData.app, true); else if (Notifications.activateAt(slot.n.idx)) UiState.closePopups() } }
                    NGlass { radius: px(Theme.cardRadius) }
                    NotifIcon { x: px(14); y: Math.round((parent.height - acts.room - height) / 2); width: px(32); app: slot.n.app || ""; icon: slot.n.icon || "" }
                    Text { id: when; anchors.right: parent.right; anchors.rightMargin: px(15); y: px(20) - height / 2; text: nc.ago(slot.n.time); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.Medium }
                    Column {
                        id: tx
                        x: px(58); y: px(12); width: parent.width - x - px(15)
                        Text { text: slot.n.title; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.Bold; lineHeightMode: Text.FixedHeight; lineHeight: px(16)
                               width: parent.width - when.width - px(10); wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                        Text { visible: text !== ""; text: slot.n.body; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); lineHeightMode: Text.FixedHeight; lineHeight: px(16)
                               width: parent.width; maximumLineCount: 4; wrapMode: Text.Wrap; elide: Text.ElideRight }
                    }
                    HoverHandler { id: hov; onHoveredChanged: if (hovered) slot.lit = true }
                    NotifButtons { id: acts; x: px(14); y: px(26) + tx.height - px(4); width: card.width - 2 * x; u: nc.s; buttons: slot.n.buttons || []; open: slot.modelData.more === 0 && slot.lit
                                   onPicked: key => { if (Notifications.activateAt(slot.n.idx, key)) UiState.closePopups() } }
                    Cross { opacity: hov.hovered ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } }
                            x: -px(6); y: -px(6)
                            onClicked: away.leave() }
                    Chip { opacity: slot.modelData.open && slot.modelData.first && hov.hovered ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } }
                           anchors.right: parent.right; anchors.rightMargin: px(8); y: -px(12); text: qsTr("Mostrar menos"); onClicked: nc.setOpen(slot.modelData.app, false) }
                }
            }
        }
        Desplegable { open: nc.hidden > 0; cut: false; Item {
            width: parent.width; height: px(40)
            Chip { anchors.horizontalCenter: parent.horizontalCenter; y: px(2); text: nc.showAll ? qsTr("Mostrar menos") : nc.hidden === 1 ? qsTr("1 notificación más") : qsTr("%1 notificaciones más").arg(nc.hidden)
                   onClicked: nc.showAll = !nc.showAll }
        } }
        Desplegable { open: nc.rows.length === 0; cut: false; Item { width: parent.width; height: px(34)
               Text { x: px(1); y: 0; text: qsTr("No hay notificaciones"); color: nc.lightHead ? Qt.rgba(0, 0, 0, 0.6) : Qt.rgba(1, 1, 1, 0.75); font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.Medium } } }

        // Elegir ciudad para el Tiempo
        Desplegable { open: UiState.cityEdit; cut: false; Item {
            width: parent.width; height: cityCol.height + px(20) + px(17)
            Item {
                width: parent.width; height: parent.height - px(17)
                NGlass { radius: px(Theme.widgetRadius); tintBoost: 0.3 }
                MouseArea { anchors.fill: parent }
                Column {
                    id: cityCol; x: px(10); y: px(10); width: parent.width - px(20); spacing: px(4)
                    Rectangle { width: parent.width; height: px(30); radius: height / 2; color: Theme.toolFill
                        FieldInset { radius: parent.radius; focused: cityIn.activeFocus }
                        Icon { x: px(10); anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: px(14); color: Theme.labelSecondary }
                        TextInput { id: cityIn; cursorDelegate: TextCursor {} x: px(30); width: parent.width - px(42); anchors.verticalCenter: parent.verticalCenter; clip: true; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); selectionColor: Theme.textSelection; selectedTextColor: color
                                    onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                                    onTextChanged: cityWait.restart()
                                    onAccepted: if (Weather.results.length) cityRep.pick(Weather.results[0])
                                    Keys.onEscapePressed: UiState.cityEdit = false
                                    FieldHint { x: 2; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar una ciudad"); color: Theme.labelSecondary; font: parent.font } }
                        Timer { id: cityWait; interval: 350; onTriggered: Weather.search(cityIn.text) } }
                    Repeater {
                        id: cityRep
                        function pick(c) { Weather.setCity(c.name, c.lat, c.lon); UiState.cityEdit = false }
                        model: kCity.model
                        delegate: Desplegable { id: cd; required property string k; required property bool out; open: !out; arrive: !kCity.quiet
                        Rectangle { id: crow; readonly property var modelData: kCity.map[cd.k].c; width: cityCol.width; height: px(32); radius: px(9); color: crowM.pressed ? Theme.fillPressed : crowM.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                                    Behavior on color { ColorAnimation { duration: Theme.cHover } }
                                    Text { x: px(10); anchors.verticalCenter: parent.verticalCenter; width: parent.width - px(20); elide: Text.ElideRight; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13)
                                           text: crow.modelData.name + (crow.modelData.detail ? " · " + crow.modelData.detail : "") }
                                    MouseArea { id: crowM; anchors.fill: parent; hoverEnabled: true; onClicked: cityRep.pick(crow.modelData) } } }
                    }
                    Keyed { id: kCity; key: "k"; linger: Theme.tSlow
                            list: cityIn.text.trim() === "" ? [] : Weather.results.slice(0, 5).map(c => ({ k: c.name + "|" + (c.detail || "") + "|" + c.lat, c: c })) }
                    Text { x: px(10); text: qsTr("Datos del tiempo: Open-Meteo.com (CC BY 4.0)"); color: Theme.hint; font.family: Theme.font; font.pixelSize: px(10); topPadding: px(3) }
                }
            }
        } }
        Keyed { id: kWid; list: nc.list; key: ""; linger: Theme.tSlow }
        Repeater {
            model: kWid.model
            Item {
                id: ws
                required property string k
                required property bool out
                readonly property string modelData: k
                property bool born: kWid.quiet
                Component.onCompleted: born = true
                property real fold: born && !out ? 1 : 0
                Behavior on fold { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                enabled: !out; opacity: Math.max(0, 1.6 * fold - 0.6); visible: opacity > 0; z: out ? -1 : 0
                width: col.width; height: Math.round(fold * px(164 + 17))
                Item {
                    width: parent.width; height: px(164); rotation: nc.editing ? wob.r : 0
                    NGlass { visible: ws.modelData !== "tiempo"; radius: px(Theme.widgetRadius) }
                    Loader { anchors.fill: parent; enabled: !nc.editing; sourceComponent: ({ tiempo: wTiempo, baterias: wBaterias, calendario: wCalendario, recordatorios: wRecordatorios })[ws.modelData] || null }
                    Minus { key: ws.modelData }
                }
            }
        }
        // En edición: los que se pueden añadir
        Desplegable { open: nc.editing; cut: false; Item {
            width: parent.width; height: addCol.height + px(12) + px(17)
            Item {
                width: parent.width; height: parent.height - px(17)
                NGlass { radius: px(Theme.widgetRadius) }
                Column {
                    id: addCol; x: px(6); y: px(6); width: parent.width - px(12)
                    Text { padding: px(6); text: qsTr("Añadir widgets"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.Bold }
                    Keyed { id: kAdd; key: "t"; linger: Theme.tSlow
                            list: nc.catalog.filter(c => nc.list.indexOf(c.k) < 0).concat([{ k: "", t: qsTr("Widgets del escritorio…"), i: "video-display-symbolic" }]) }
                    Repeater {
                        model: kAdd.model
                        Desplegable { id: ad; required property string k; required property bool out; open: !out; arrive: !kAdd.quiet
                        Rectangle { id: ar; readonly property var modelData: kAdd.map[ad.k]; width: addCol.width; height: px(34); radius: px(Theme.widgetRadius - 6); color: arM.pressed ? Theme.fillPressed : arM.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover)
                                    Behavior on color { ColorAnimation { duration: Theme.cHover } }
                                    Icon { x: px(8); anchors.verticalCenter: parent.verticalCenter; name: ar.modelData.i; size: px(17); color: Theme.label }
                                    Text { x: px(34); anchors.verticalCenter: parent.verticalCenter; text: ar.modelData.t; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13) }
                                    Rectangle { visible: ar.modelData.k !== ""; anchors.right: parent.right; anchors.rightMargin: px(8); anchors.verticalCenter: parent.verticalCenter; width: px(20); height: width; radius: width / 2; color: Theme.green
                                                Icon { anchors.centerIn: parent; name: "list-add-symbolic"; size: px(13); color: "white" } }
                                    MouseArea { id: arM; anchors.fill: parent; hoverEnabled: true; onClicked: { if (ar.modelData.k !== "") nc.setWidget(ar.modelData.k, true); else { UiState.closePopups(); UiState.widgetGalleryOpen = true } } } } }
                    }
                }
            }
        } }
        // «Editar widgets» y cerrar
        Item {
            width: parent.width; height: px(34)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: px(10)
                Chip { strong: nc.editing; text: nc.editing ? qsTr("Listo") : qsTr("Editar widgets"); onClicked: nc.editing = !nc.editing }
                Item { id: bye; property real t: nc.editing ? 0 : 1; Behavior on t { enabled: nc.visible; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                       width: Math.round(px(32) * t); height: px(24); opacity: Math.max(0, 1.6 * t - 0.6); visible: opacity > 0; enabled: !nc.editing
                       Cross { x: px(8); width: px(24); onClicked: UiState.closePopups() } }
            }
        }
    }
    }
    OverlayScroll { flick: flick }

    Component { id: wTiempo; WeatherCard { u: nc.s; onCityClicked: UiState.cityEdit = !UiState.cityEdit } }
    Component { id: wBaterias; BatteryRings { u: nc.s } }
    Component { id: wCalendario; CalendarCard { u: nc.s; now: nc.now } }
    Component {
        id: wRecordatorios
        Item {
            MouseArea { anchors.fill: parent; onClicked: { UiState.closePopups(); Launcher.run("bc-shell", ["--app", "reminders"]) } }
            Rectangle { x: px(17); y: px(16); width: px(30); height: width; radius: width / 2; color: Theme.accent
                        Icon { anchors.centerIn: parent; name: "view-list-symbolic"; size: px(15); color: "white" } }
            Text { x: px(17); y: px(96); text: Reminders.pending; color: Theme.label; font.family: Theme.font; font.pixelSize: px(26); font.letterSpacing: Theme.track(px(28)); font.weight: Font.Bold }
            Text { x: px(17); y: px(132); text: qsTr("Recordatorios"); color: Theme.tone(Theme.accentText, Theme.gg ? Qt.darker(Theme.accent, 1.25) : Theme.accentText); font.family: Theme.font; font.pixelSize: px(14); font.weight: Font.DemiBold }
            Column {
                x: px(140); y: px(16); spacing: px(10)
                Repeater {
                    model: Reminders.items.filter(r => !r.done).slice(0, 4)
                    Row { required property var modelData; spacing: px(10)
                          Rectangle { width: px(20); height: width; radius: width / 2; color: "transparent"; border.width: 1.5; border.color: Theme.labelTertiary }
                          Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.title; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13)
                                 width: px(157); elide: Text.ElideRight } }
                }
            }
            // Sin pendientes: aviso centrado en la zona de la lista (antes quedaba arriba y dejaba un hueco)
            Column {
                visible: Reminders.pending === 0
                x: px(140); width: parent.width - px(156); anchors.verticalCenter: parent.verticalCenter; spacing: px(6)
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: px(28); height: width; radius: width / 2
                            color: "transparent"; border.width: 1.5; border.color: Theme.labelTertiary
                            Icon { anchors.centerIn: parent; name: "object-select-symbolic"; size: px(14); color: Theme.labelSecondary } }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Todo hecho"); color: Theme.labelSecondary
                       font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.Medium }
            }
        }
    }
}
