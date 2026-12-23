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
            if (open) g.items.forEach((n, i) => r.push({ n: n, more: 0, app: g.app, first: i === 0, open: true }))
            else r.push({ n: g.items[0], more: g.items.length - 1, app: g.app, all: g.items.map(x => x.idx), open: false })
        }
        return r
    }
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
        Connections { target: ng.parent; function onYChanged() { ng.sync() } ignoreUnknownSignals: true }
        Connections { target: ng.parent ? ng.parent.parent : null; function onYChanged() { ng.sync() } ignoreUnknownSignals: true }
    }
    // Pastilla de texto («7 notificaciones más», «Editar widgets»)
    component Chip: Rectangle {
        id: chip
        property string text
        property bool strong: false
        signal clicked()
        width: chipT.implicitWidth + px(20); height: px(24); radius: height / 2; border.width: strong ? 0 : 1; border.color: Theme.toolRim
        color: strong ? Theme.accent : Theme.chip(chipM.containsMouse)
        Text { id: chipT; anchors.centerIn: parent; text: chip.text; color: chip.strong ? "white" : Theme.dark ? "#B8B8BC" : "#5A5A5E"; font.family: Theme.font; font.pixelSize: px(12); font.weight: chip.strong ? Font.DemiBold : Font.Medium }
        MouseArea { id: chipM; anchors.fill: parent; hoverEnabled: true; onClicked: chip.clicked() }
    }
    component Cross: Rectangle {
        id: cr
        signal clicked()
        width: px(20); height: width; radius: width / 2; color: Theme.chip(crM.containsMouse); border.width: 1; border.color: Theme.toolRim
        Icon { anchors.centerIn: parent; name: "window-close-symbolic"; size: Math.round(cr.width * 0.6); color: Theme.dark ? "white" : "#1D1D1F" }
        MouseArea { id: crM; anchors.fill: parent; anchors.margins: -px(3); hoverEnabled: true; onClicked: cr.clicked() }
    }
    // Quitar un widget (en edición)
    component Minus: Rectangle {
        property string key
        visible: nc.editing; z: 6; x: -px(6); y: -px(6); width: px(22); height: width; radius: width / 2; color: Theme.dark ? "#5A5A5E" : "#8E8E93"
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
            Rectangle { visible: nc.busyBg; x: -px(9); y: px(32) - height / 2; width: ncT.implicitWidth + px(20); height: px(28); radius: height / 2; color: nc.lightBg ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.34) }
            Text { id: ncT; x: px(1); y: px(32) - height / 2; text: qsTr("Centro de notificaciones"); color: nc.lightBg ? "#1D1D1F" : Theme.barText
                   font.family: Theme.font; font.pixelSize: px(17); font.weight: Font.DemiBold
                   style: nc.lightBg ? Text.Normal : nc.busyBg ? Text.Normal : Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.18) }
            Cross { visible: Notifications.history.length > 0; anchors.right: parent.right; y: px(32) - height / 2; onClicked: Notifications.clearHistory() }
        }
        Repeater {
            model: nc.rows
            delegate: Item {
                id: slot
                required property var modelData
                required property int index
                readonly property var n: modelData.n
                width: col.width; height: card.height + (modelData.more > 0 ? px(modelData.more > 1 ? 14 : 8) : 0) + px(14)
                // Pila: las tarjetas de detrás asoman por abajo, cada vez más estrechas
                Repeater {
                    model: Math.min(2, slot.modelData.more)
                    Rectangle { required property int index; z: -1 - index; x: px(14 + 12 * index); width: card.width - 2 * x; height: px(40); y: card.height - height + px(8 + 6 * index); radius: px(18)
                                color: Theme.dark ? Qt.rgba(0.16, 0.16, 0.17, index ? 0.55 : 0.8) : Qt.rgba(1, 1, 1, index ? 0.45 : 0.7); border.width: 1; border.color: Theme.toolRim }
                }
                Item {
                    id: card
                    width: col.width; height: px(26) + tx.height
                    NGlass { radius: px(Theme.cardRadius) }
                    NotifIcon { x: px(14); anchors.verticalCenter: parent.verticalCenter; width: px(32); app: slot.n.app || ""; icon: slot.n.icon || "" }
                    Text { id: when; anchors.right: parent.right; anchors.rightMargin: px(15); y: px(20) - height / 2; text: nc.ago(slot.n.time); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.Medium }
                    Column {
                        id: tx
                        x: px(58); y: px(12); width: parent.width - x - px(15)
                        Text { text: slot.n.title; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.Bold; lineHeightMode: Text.FixedHeight; lineHeight: px(16)
                               width: parent.width - when.width - px(10); wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                        Text { visible: text !== ""; text: slot.n.body; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); lineHeightMode: Text.FixedHeight; lineHeight: px(16)
                               width: parent.width; maximumLineCount: 4; wrapMode: Text.Wrap; elide: Text.ElideRight }
                    }
                    HoverHandler { id: hov }
                    MouseArea { anchors.fill: parent; onClicked: { if (slot.modelData.more > 0) nc.setOpen(slot.modelData.app, true); else if (Notifications.activateAt(slot.n.idx)) UiState.closePopups() } }
                    Cross { visible: hov.hovered; x: -px(6); y: -px(6)
                            onClicked: { const l = slot.modelData.all ? slot.modelData.all.slice().sort((a, b) => b - a) : [slot.n.idx]; for (const i of l) Notifications.removeAt(i) } }
                    Chip { visible: slot.modelData.open && slot.modelData.first && hov.hovered; anchors.right: parent.right; anchors.rightMargin: px(8); y: -px(12); text: qsTr("Mostrar menos"); onClicked: nc.setOpen(slot.modelData.app, false) }
                }
            }
        }
        Item {
            visible: nc.hidden > 0; width: parent.width; height: px(40)
            Chip { anchors.horizontalCenter: parent.horizontalCenter; y: px(2); text: nc.showAll ? qsTr("Mostrar menos") : nc.hidden === 1 ? qsTr("1 notificación más") : qsTr("%1 notificaciones más").arg(nc.hidden)
                   onClicked: nc.showAll = !nc.showAll }
        }
        Item { visible: nc.rows.length === 0; width: parent.width; height: px(34)
               Text { x: px(1); y: 0; text: qsTr("No hay notificaciones"); color: nc.lightBg ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(1, 1, 1, 0.7); font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.Medium } }

        // Elegir ciudad para el Tiempo
        Item {
            visible: UiState.cityEdit; width: parent.width; height: visible ? cityCol.height + px(20) + px(17) : 0
            Item {
                width: parent.width; height: parent.height - px(17)
                NGlass { radius: px(Theme.widgetRadius); tintBoost: 0.3 }
                MouseArea { anchors.fill: parent }
                Column {
                    id: cityCol; x: px(10); y: px(10); width: parent.width - px(20); spacing: px(4)
                    Rectangle { width: parent.width; height: px(30); radius: height / 2; color: Theme.toolFill
                        FieldInset { radius: parent.radius; focused: cityIn.activeFocus }
                        Icon { x: px(10); anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: px(14); color: Theme.labelSecondary }
                        TextInput { id: cityIn; cursorDelegate: TextCursor {} x: px(30); width: parent.width - px(42); anchors.verticalCenter: parent.verticalCenter; clip: true; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); selectionColor: Theme.textSelection
                                    onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                                    onTextChanged: cityWait.restart()
                                    onAccepted: if (Weather.results.length) cityRep.pick(Weather.results[0])
                                    Keys.onEscapePressed: UiState.cityEdit = false
                                    Text { x: 2; visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar una ciudad"); color: Theme.labelSecondary; font: parent.font } }
                        Timer { id: cityWait; interval: 350; onTriggered: Weather.search(cityIn.text) } }
                    Repeater {
                        id: cityRep
                        function pick(c) { Weather.setCity(c.name, c.lat, c.lon); UiState.cityEdit = false }
                        model: cityIn.text.trim() === "" ? [] : Weather.results.slice(0, 5)
                        Rectangle { id: crow; required property var modelData; width: cityCol.width; height: px(32); radius: px(9); color: crowM.containsMouse ? Theme.fillHover : "transparent"
                                    Text { x: px(10); anchors.verticalCenter: parent.verticalCenter; width: parent.width - px(20); elide: Text.ElideRight; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13)
                                           text: crow.modelData.name + (crow.modelData.detail ? " · " + crow.modelData.detail : "") }
                                    MouseArea { id: crowM; anchors.fill: parent; hoverEnabled: true; onClicked: cityRep.pick(crow.modelData) } }
                    }
                    Text { x: px(10); text: qsTr("Datos del tiempo: Open-Meteo.com (CC BY 4.0)"); color: Theme.labelTertiary; font.family: Theme.font; font.pixelSize: px(10); topPadding: px(3) }
                }
            }
        }
        Repeater {
            model: nc.list
            Item {
                id: ws
                required property string modelData
                width: col.width; height: px(164 + 17)
                Item {
                    width: parent.width; height: px(164); rotation: nc.editing ? wob.r : 0
                    NGlass { visible: ws.modelData !== "tiempo"; radius: px(Theme.widgetRadius) }
                    Loader { anchors.fill: parent; enabled: !nc.editing; sourceComponent: ({ tiempo: wTiempo, baterias: wBaterias, calendario: wCalendario, recordatorios: wRecordatorios })[ws.modelData] || null }
                    Minus { key: ws.modelData }
                }
            }
        }
        // En edición: los que se pueden añadir
        Item {
            visible: nc.editing; width: parent.width; height: visible ? addCol.height + px(12) + px(17) : 0
            Item {
                width: parent.width; height: parent.height - px(17)
                NGlass { radius: px(Theme.widgetRadius) }
                Column {
                    id: addCol; x: px(6); y: px(6); width: parent.width - px(12)
                    Text { padding: px(6); text: qsTr("Añadir widgets"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.Bold }
                    Repeater {
                        model: nc.catalog.filter(c => nc.list.indexOf(c.k) < 0).concat([{ k: "", t: qsTr("Widgets del escritorio…"), i: "video-display-symbolic" }])
                        Rectangle { id: ar; required property var modelData; width: addCol.width; height: px(34); radius: px(9); color: arM.containsMouse ? Theme.fillHover : "transparent"
                                    Icon { x: px(8); anchors.verticalCenter: parent.verticalCenter; name: ar.modelData.i; size: px(17); color: Theme.label }
                                    Text { x: px(34); anchors.verticalCenter: parent.verticalCenter; text: ar.modelData.t; color: Theme.label; font.family: Theme.font; font.pixelSize: px(13) }
                                    Rectangle { visible: ar.modelData.k !== ""; anchors.right: parent.right; anchors.rightMargin: px(8); anchors.verticalCenter: parent.verticalCenter; width: px(20); height: width; radius: width / 2; color: "#30D158"
                                                Icon { anchors.centerIn: parent; name: "list-add-symbolic"; size: px(13); color: "white" } }
                                    MouseArea { id: arM; anchors.fill: parent; hoverEnabled: true; onClicked: { if (ar.modelData.k !== "") nc.setWidget(ar.modelData.k, true); else { UiState.closePopups(); UiState.widgetGalleryOpen = true } } } }
                    }
                }
            }
        }
        // «Editar widgets» y cerrar
        Item {
            width: parent.width; height: px(34)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: px(10); spacing: px(8)
                Chip { strong: nc.editing; text: nc.editing ? qsTr("Listo") : qsTr("Editar widgets"); onClicked: nc.editing = !nc.editing }
                Cross { visible: !nc.editing; width: px(24); onClicked: UiState.closePopups() }
            }
        }
    }
    }
    OverlayScroll { flick: flick }

    Component { id: wTiempo; WeatherCard { u: nc.s; onCityClicked: UiState.cityEdit = !UiState.cityEdit } }
    Component { id: wBaterias; BatteryRings { u: nc.s } }
    Component {
        id: wCalendario
        Item {
            id: cal
            readonly property int first: (new Date(nc.now.getFullYear(), nc.now.getMonth(), 1).getDay() + 6) % 7
            readonly property int days: new Date(nc.now.getFullYear(), nc.now.getMonth() + 1, 0).getDate()
            MouseArea { anchors.fill: parent; onClicked: { UiState.closePopups(); Launcher.run("bc-shell", ["--app", "calendar"]) } }
            Column {
                x: px(17); y: px(14); width: px(120); spacing: px(2)
                Text { text: { const s = nc.now.toLocaleDateString(Qt.locale(AppConfig.language), "dddd"); return s.charAt(0).toUpperCase() + s.slice(1) }
                       color: Theme.systemRed; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold }
                Text { text: nc.now.getDate(); color: Theme.label; font.family: Theme.font; font.pixelSize: px(40); font.letterSpacing: Theme.track(px(40)) }
                // Eventos de hoy que quedan (Calendario), como el widget de macOS; antes ponía siempre «Sin eventos hoy»
                Text { visible: cal.today.length === 0; text: qsTr("Sin eventos hoy"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12) }
                Repeater {
                    model: cal.today.slice(0, 2)
                    Item {
                        required property var modelData
                        width: px(120); height: px(30)
                        Rectangle { y: px(2); width: px(3); height: parent.height - px(4); radius: width / 2; color: modelData.color || Theme.accent }
                        Text { x: px(8); y: px(1); width: parent.width - x; elide: Text.ElideRight; text: modelData.title
                               color: Theme.label; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.DemiBold }
                        Text { x: px(8); y: px(15); text: modelData.time || qsTr("Todo el día"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(10) }
                    }
                }
            }
            readonly property var today: {
                const d = nc.now, day = Qt.formatDate(d, "yyyy-MM-dd"), hm = Qt.formatTime(d, "HH:mm")
                let ev = []
                try { ev = JSON.parse(Quick.readData("calendario") || "[]") } catch (e) {}
                return ev.filter(e => e.date === day && (!e.time || e.time >= hm)).sort((a, b) => (a.time || "").localeCompare(b.time || ""))
            }
            Grid {
                x: px(150); y: px(12); columns: 7
                Repeater { model: Theme.weekInitials
                           Text { required property string modelData; required property int index; width: px(25); height: px(18); horizontalAlignment: Text.AlignHCenter
                                  text: modelData; color: index >= 5 ? Theme.labelSecondary : Theme.label; font.family: Theme.font; font.pixelSize: px(10); font.weight: Font.DemiBold } }
                Repeater {
                    model: 42
                    Item {
                        required property int index
                        readonly property int day: index - cal.first + 1
                        width: px(25); height: px(19.5)
                        visible: index < cal.first + cal.days
                        Rectangle { anchors.centerIn: parent; width: px(18); height: width; radius: width / 2; color: Theme.systemRed; visible: parent.day === nc.now.getDate() }
                        Text { anchors.centerIn: parent; text: parent.day >= 1 ? parent.day : ""; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.DemiBold
                               color: parent.day === nc.now.getDate() ? "white" : (index % 7 >= 5 ? Theme.labelSecondary : Theme.label) }
                    }
                }
            }
        }
    }
    Component {
        id: wRecordatorios
        Item {
            MouseArea { anchors.fill: parent; onClicked: { UiState.closePopups(); Launcher.run("bc-shell", ["--app", "reminders"]) } }
            Rectangle { x: px(17); y: px(16); width: px(30); height: width; radius: width / 2; color: Theme.accent
                        Icon { anchors.centerIn: parent; name: "view-list-symbolic"; size: px(15); color: "white" } }
            Text { x: px(17); y: px(96); text: Reminders.pending; color: Theme.label; font.family: Theme.font; font.pixelSize: px(28); font.letterSpacing: Theme.track(px(28)); font.weight: Font.Bold }
            Text { x: px(17); y: px(132); text: qsTr("Recordatorios"); color: Theme.accentText; font.family: Theme.font; font.pixelSize: px(14); font.weight: Font.DemiBold }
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
