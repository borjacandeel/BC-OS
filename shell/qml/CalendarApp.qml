import QtQuick
import BCShell

// Calendario (como el de macOS): barra de herramientas con «Hoy», flechas y vista Día/Semana/Mes/Año (aquí Mes),
// rejilla del mes con el día de hoy en rojo y los eventos como píldoras de color; doble clic en un día crea un evento.
// Eventos en ~/.local/share/bc/calendario.json.
AppWindow {
    id: win
    width: 1000
    height: 680
    titlebarHeight: 52
    title: qsTr("Calendario")
    // Hora fija (--fixed-time, capturas y pruebas) o la actual
    property date shown: (AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date())
    property date today: (AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date())
    property var events: []            // [{id, date: "yyyy-MM-dd", title, time, color}]
    property string editDate: ""
    readonly property var loc: Qt.locale(AppConfig.language)
    readonly property int first: (new Date(shown.getFullYear(), shown.getMonth(), 1).getDay() + 6) % 7
    readonly property int days: new Date(shown.getFullYear(), shown.getMonth() + 1, 0).getDate()
    readonly property var colors: ["#0A84FF", "#FF453A", "#30D158", "#FF9F0A", "#BF5AF2"]

    function key(y, m, d) { return y + "-" + ("0" + (m + 1)).slice(-2) + "-" + ("0" + d).slice(-2) }
    function load() { try { events = JSON.parse(Quick.readData("calendario") || "[]") } catch (e) { events = [] } }
    function save() { Quick.writeData("calendario", JSON.stringify(events)) }
    function add(date, title, time, color) {
        if (title.trim() === "") return
        const e = events.slice(); e.push({ id: Date.now(), date: date, title: title.trim(), time: time, color: color || colors[e.length % colors.length] })
        e.sort((a, b) => (a.date + a.time).localeCompare(b.date + b.time)); events = e; save()
    }
    function update(id, changes) {
        const e = events.map(x => x.id === id ? Object.assign({}, x, changes) : x)
        e.sort((a, b) => (a.date + a.time).localeCompare(b.date + b.time)); events = e; save()
    }
    function two(n) { return ("0" + n).slice(-2) }
    // Evento nuevo en un popover que apunta al día (como el evento rápido del Calendario de macOS)
    function newEvent(cellItem, k) {
        editDate = k; titleIn.text = ""; newPop.allDay = true; newPop.hh = 10; newPop.mm = 0
        newPop.color = colors[events.length % colors.length]
        newPop.show(cellItem); titleIn.forceActiveFocus()
    }
    property var detail: null
    function showEvent(item, ev) { detail = ev; detTitle.text = ev.title; detPop.show(item) }
    function remove(id) { events = events.filter(e => e.id !== id); save() }
    function move(n) { shown = new Date(shown.getFullYear(), shown.getMonth() + n, 1) }
    Component.onCompleted: load()
    // Capturas: BC_DEMO=evento-nuevo | evento (popover sobre el día de hoy o su primer evento)
    Timer {
        running: AppConfig.demo.startsWith("evento"); interval: 300
        onTriggered: {
            const i = win.first + win.today.getDate() - 1, c = cells.itemAt(i)
            if (AppConfig.demo === "evento-nuevo") { win.newEvent(c, c.k); titleIn.text = qsTr("Revisión de diseño"); newPop.allDay = false }
            else { const ev = win.events.find(e => e.date === c.k); if (ev) win.showEvent(c, ev); if (AppConfig.demo === "evento-color") detWell.openPicker() }
        }
    }
    Timer { interval: 60000; running: true; repeat: true; onTriggered: win.today = (AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date()) }

    titlebarContent: [
        Row {
            x: 92; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Rectangle {
                width: ht.implicitWidth + 20; height: 24; radius: 6; color: Theme.tileFill
                Text { id: ht; anchors.centerIn: parent; text: qsTr("Hoy"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { anchors.fill: parent; onClicked: win.shown = new Date() }
            }
            Repeater {
                model: [ { t: "‹", n: -1 }, { t: "›", n: 1 } ]
                Rectangle { required property var modelData; width: 24; height: 24; radius: 6; color: am.containsMouse ? Theme.tileFill : "transparent"
                            Text { anchors.centerIn: parent; text: modelData.t; color: Theme.textPrimary; font.pixelSize: 18; font.letterSpacing: Theme.track(18) }
                            MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: win.move(modelData.n) } }
            }
        },
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter
            width: seg.width + 6; height: 26; radius: 7; color: Theme.tileFill
            Row {
                id: seg; x: 3; anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: [qsTr("Día"), qsTr("Semana"), qsTr("Mes"), qsTr("Año")]
                    Rectangle { required property string modelData; required property int index
                                width: st.implicitWidth + 24; height: 20; radius: 5; color: index === 2 ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : "white") : "transparent"
                                opacity: index === 2 ? 1 : 0.5
                                Text { id: st; anchors.centerIn: parent; text: modelData; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 } }
                }
            }
        }
    ]

    // Cabecera del mes
    Text {
        x: 24; y: 10
        text: { const s = win.shown.toLocaleDateString(win.loc, "MMMM"); return "<b>" + s.charAt(0).toUpperCase() + s.slice(1) + "</b> " + win.shown.getFullYear() }
        textFormat: Text.StyledText; color: Theme.textPrimary; font.family: Theme.displayFor(26); font.pixelSize: 26; font.letterSpacing: Theme.track(26)
    }
    Row {
        id: dows; x: 0; y: 56; width: parent.width
        Repeater {
            model: [qsTr("lun"), qsTr("mar"), qsTr("mié"), qsTr("jue"), qsTr("vie"), qsTr("sáb"), qsTr("dom")]
            Text { required property string modelData; width: dows.width / 7; horizontalAlignment: Text.AlignRight; rightPadding: 10
                   text: modelData; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        }
    }
    Grid {
        id: grid
        y: 78; width: parent.width; height: parent.height - 78; columns: 7
        Repeater {
            id: cells
            model: 42
            Rectangle {
                id: cell
                required property int index
                readonly property date d: new Date(win.shown.getFullYear(), win.shown.getMonth(), index - win.first + 1)
                readonly property bool inMonth: d.getMonth() === win.shown.getMonth()
                readonly property bool isToday: d.toDateString() === win.today.toDateString()
                readonly property string k: win.key(d.getFullYear(), d.getMonth(), d.getDate())
                width: grid.width / 7; height: grid.height / 6
                color: (index % 7) >= 5 ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.025) : Qt.rgba(0, 0, 0, 0.02)) : "transparent"
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Theme.hairline }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 6; y: 5; width: Math.max(22, dn.implicitWidth + 10); height: 22; radius: 11
                    color: cell.isToday ? "#FF453A" : "transparent"
                    Text { id: dn; anchors.centerIn: parent; text: cell.d.getDate() === 1 ? cell.d.toLocaleDateString(win.loc, "d MMM") : cell.d.getDate()
                           color: cell.isToday ? "white" : (cell.inMonth ? Theme.textPrimary : Theme.textSecondary); opacity: cell.inMonth ? 1 : 0.5
                           font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: cell.isToday ? Font.Bold : Font.Normal }
                }
                Column {
                    x: 4; y: 30; width: parent.width - 8; spacing: 2
                    Repeater {
                        model: win.events.filter(e => e.date === cell.k).slice(0, 3)
                        Rectangle {
                            required property var modelData
                            width: parent.width; height: 18; radius: 4; color: Qt.rgba(Qt.color(modelData.color).r, Qt.color(modelData.color).g, Qt.color(modelData.color).b, 0.25)
                            Rectangle { width: 3; height: parent.height; radius: 1.5; color: modelData.color }
                            Text { x: 7; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 10; elide: Text.ElideRight
                                   text: (modelData.time ? modelData.time + "  " : "") + modelData.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                            MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: (m) => m.button === Qt.RightButton ? win.remove(modelData.id) : win.showEvent(parent, modelData) }
                        }
                    }
                }
                MouseArea { anchors.fill: parent; z: -1; onDoubleClicked: win.newEvent(cell, cell.k) }
            }
        }
    }

    component Btn: Rectangle {
        id: bb
        property string text
        property bool primary: false
        property bool danger: false
        signal clicked()
        width: Math.max(80, bbt.implicitWidth + 24); height: 26; radius: 13
        color: primary ? Theme.accent : (Theme.lightUi ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.12))
        opacity: enabled ? 1 : 0.45
        Text { id: bbt; anchors.centerIn: parent; text: bb.text; color: bb.primary ? "white" : bb.danger ? "#FF453A" : Theme.textPrimary
               font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: bb.primary ? Font.DemiBold : Font.Normal }
        MouseArea { anchors.fill: parent; enabled: bb.enabled; onClicked: bb.clicked() }
    }
    component Label: Text { color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; width: 54; anchors.verticalCenter: parent ? parent.verticalCenter : undefined }

    // ---- Evento nuevo (popover con flecha hacia el día) ------------------------------------------------
    Popover {
        id: newPop
        property bool allDay: true
        property int hh: 10
        property int mm: 0
        property color color: win.colors[0]
        function commit() { win.add(win.editDate, titleIn.text, allDay ? "" : win.two(hh) + ":" + win.two(mm), newPop.color.toString()); hide() }
        Column {
            width: 280; spacing: 10
            Text { text: qsTr("Evento nuevo"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
            Rectangle { width: parent.width; height: 30; radius: 7; color: Theme.tileFill
                FieldInset { radius: parent.radius; focused: titleIn.activeFocus }
                TextInput {
                    id: titleIn
                    cursorDelegate: TextCursor {}
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; verticalAlignment: TextInput.AlignVCenter; clip: true
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold; selectionColor: Theme.textSelection
                    onAccepted: newPop.commit()
                    Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Título"); color: Theme.textSecondary; font: parent.font }
                } }
            Text { text: { const d = new Date(win.editDate + "T12:00:00"); return isNaN(d) ? "" : d.toLocaleDateString(win.loc, "dddd, d 'de' MMMM 'de' yyyy") }
                   color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Hora") }
                // Interruptor «Todo el día»: sin hora
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter; width: 32; height: 18; radius: 9
                    color: newPop.allDay ? Theme.tileFill : Theme.accent
                    Rectangle { x: newPop.allDay ? 2 : 16; y: 2; width: 14; height: 14; radius: 7; color: "white"
                                Behavior on x { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } } }
                    MouseArea { anchors.fill: parent; onClicked: newPop.allDay = !newPop.allDay }
                }
                Stepper { visible: !newPop.allDay; fieldWidth: 34; value: newPop.hh; from: 0; to: 23; wrap: true; digits: 2; onEdited: (v) => newPop.hh = v }
                Text { visible: !newPop.allDay; anchors.verticalCenter: parent.verticalCenter; text: ":"; color: Theme.textPrimary; font.pixelSize: 13 }
                Stepper { visible: !newPop.allDay; fieldWidth: 34; value: newPop.mm; from: 0; to: 55; stepSize: 5; wrap: true; digits: 2; onEdited: (v) => newPop.mm = v }
                Text { visible: newPop.allDay; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Todo el día"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
            }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Color") }
                Repeater {
                    model: win.colors
                    Rectangle { required property string modelData; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: modelData
                                border.width: Qt.colorEqual(newPop.color, modelData) ? 2 : 0; border.color: Theme.textPrimary
                                MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: newPop.color = modelData } }
                }
                ColorWell { anchors.verticalCenter: parent.verticalCenter; width: 36; height: 20; value: newPop.color; onPicked: (c) => newPop.color = c }
            }
            Row {
                anchors.right: parent.right; spacing: 8
                Btn { text: qsTr("Cancelar"); onClicked: newPop.hide() }
                Btn { primary: true; text: qsTr("Añadir"); enabled: titleIn.text.trim() !== ""; onClicked: newPop.commit() }
            }
        }
    }

    // ---- Detalle de un evento (popover con flecha hacia la píldora) --------------------------------------
    Popover {
        id: detPop
        onClosed: if (win.detail && detTitle.text.trim() !== "" && detTitle.text.trim() !== win.detail.title) win.update(win.detail.id, { title: detTitle.text.trim() })
        Column {
            width: 260; spacing: 10
            Row {
                spacing: 8
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 4; height: 22; radius: 2; color: win.detail ? win.detail.color : "transparent" }
                TextInput {
                    id: detTitle
                    cursorDelegate: TextCursor {}
                    width: 240; anchors.verticalCenter: parent.verticalCenter; clip: true
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; selectionColor: Theme.textSelection
                    onAccepted: detPop.hide()
                }
            }
            Text {
                text: { if (!win.detail) return ""; const d = new Date(win.detail.date + "T12:00:00")
                        return d.toLocaleDateString(win.loc, "dddd, d 'de' MMMM") + (win.detail.time ? " · " + win.detail.time : " · " + qsTr("todo el día")) }
                color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
            }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Hora") }
                Stepper { fieldWidth: 34; enabled: !!win.detail && win.detail.time !== ""; opacity: enabled ? 1 : 0.4
                          value: win.detail && win.detail.time ? parseInt(win.detail.time.slice(0, 2)) : 0; from: 0; to: 23; wrap: true; digits: 2
                          onEdited: (v) => { win.update(win.detail.id, { time: win.two(v) + win.detail.time.slice(2) }); win.detail = win.events.find(e => e.id === win.detail.id) } }
                Text { anchors.verticalCenter: parent.verticalCenter; text: ":"; color: Theme.textPrimary; font.pixelSize: 13 }
                Stepper { fieldWidth: 34; enabled: !!win.detail && win.detail.time !== ""; opacity: enabled ? 1 : 0.4
                          value: win.detail && win.detail.time ? parseInt(win.detail.time.slice(3, 5)) : 0; from: 0; to: 55; stepSize: 5; wrap: true; digits: 2
                          onEdited: (v) => { win.update(win.detail.id, { time: win.detail.time.slice(0, 3) + win.two(v) }); win.detail = win.events.find(e => e.id === win.detail.id) } }
            }
            Row {
                spacing: 8; height: 24
                Label { text: qsTr("Color") }
                ColorWell { id: detWell; anchors.verticalCenter: parent.verticalCenter; value: win.detail ? win.detail.color : "#0A84FF"
                            onPicked: (c) => { win.update(win.detail.id, { color: c.toString() }); win.detail = win.events.find(e => e.id === win.detail.id) } }
            }
            Btn { danger: true; text: qsTr("Eliminar evento"); onClicked: { const id = win.detail.id; win.detail = null; detPop.hide(); win.remove(id) } }
        }
    }
    Item { focus: true; Keys.onLeftPressed: win.move(-1); Keys.onRightPressed: win.move(1) }
    Connections { target: AppActions; function onActionInvoked(a) { if (a === "close") win.closeRequested() } }
}
