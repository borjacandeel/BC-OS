import QtQuick
import BCShell

// Monitor de Actividad (como el de macOS): barra de herramientas unificada con pestañas CPU · Memoria · Disco · Red,
// botón de detener proceso y búsqueda; tabla de procesos reales (/proc) ordenable; panel inferior con el resumen y la
// gráfica de la pestaña.
AppWindow {
    id: win
    width: 900
    height: 620
    minimumWidth: 680 + 2 * sh
    readonly property bool narrow: width - 2 * sh < 780
    titlebarHeight: 52
    title: Theme.gg ? qsTr("Monitor de Actividad") : qsTr("Monitor del sistema")
    property string tab: "cpu"
    // Lo que se ve: cambia cuando la tabla anterior ya se ha apagado
    property string drawn: "cpu"
    property string sort: "cpu"
    readonly property var tabOrder: ["cpu", "mem", "disk", "net"]
    function pick(k) {
        if (k === tab) return
        const d = Math.sign(tabOrder.indexOf(k) - tabOrder.indexOf(tab))
        tab = k; sort = k === "mem" || k === "disk" ? "mem" : "cpu"; back = false; tableSw.run(d); panelSw.run(0)
    }
    // Otro clic en la misma columna le da la vuelta al orden, como en macOS
    property bool back: false
    function order(k) { back = k === sort && !back; sort = k; listSw.run(0) }
    function put() { Processes.sortKey = sort; Processes.reverse = back }
    Swap { id: tableSw; target: table; shift: 18; onSwap: { win.drawn = win.tab; win.put() } }
    Swap { id: panelSw; target: panelBody }
    Swap { id: listSw; target: list; onSwap: { win.put(); Processes.filter = win.sought } }
    property string sought: ""
    Timer { id: picking; interval: 200 }
    property int selPid: -1
    Component.onCompleted: { Monitor.active = Qt.binding(() => win.visible); Processes.active = Qt.binding(() => win.visible) }
    Component.onDestruction: { Monitor.active = false; Processes.active = false }

    function dur(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        return (d > 0 ? d + " d " : "") + h + " h " + m + " min"
    }
    readonly property var columns: ({
        cpu: [ { t: qsTr("Nombre del proceso"), k: "name", w: 0.40 }, { t: qsTr("% CPU"), k: "cpu", w: 0.12 }, { t: qsTr("Tiempo de CPU"), k: "cpuTime", w: 0.16 },
               { t: qsTr("Hilos"), k: "threads", w: 0.10 }, { t: "PID", k: "pid", w: 0.10 }, { t: qsTr("Usuario"), k: "user", w: 0.12 } ],
        mem: [ { t: qsTr("Nombre del proceso"), k: "name", w: 0.46 }, { t: qsTr("Memoria"), k: "mem", w: 0.18 }, { t: qsTr("Hilos"), k: "threads", w: 0.12 },
               { t: "PID", k: "pid", w: 0.12 }, { t: qsTr("Usuario"), k: "user", w: 0.12 } ],
        disk: [ { t: qsTr("Nombre del proceso"), k: "name", w: 0.58 }, { t: qsTr("Memoria"), k: "mem", w: 0.16 }, { t: "PID", k: "pid", w: 0.12 }, { t: qsTr("Usuario"), k: "user", w: 0.14 } ],
        net: [ { t: qsTr("Nombre del proceso"), k: "name", w: 0.58 }, { t: qsTr("% CPU"), k: "cpu", w: 0.14 }, { t: "PID", k: "pid", w: 0.14 }, { t: qsTr("Usuario"), k: "user", w: 0.14 } ]
    })
    function cell(p, k) { return k === "mem" ? p.memText : (k === "cpu" ? Theme.dec(p.cpu, 1) : String(p[k])) }

    // ---- Barra de herramientas unificada ----------------------------------------------------
    titlebarContent: [
        Column {
            x: 100; anchors.verticalCenter: parent.verticalCenter
            Text { text: win.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
            Text { text: qsTr("Todos los procesos"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
        },
        Row {
            x: 250; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            // Detener (Salir / Forzar salida) e información
            ToolBtn { icon: "process-stop-symbolic"; enabled: win.selPid > 0; onClicked: quitSheet.open = true }
        },
        // Pestañas (control segmentado centrado, como en macOS)
        Segmented {
            id: tabs      // en ventanas estrechas se aparta del botón de la izquierda y el buscador encoge
            anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: Math.max(60, 296 + width / 2 - parent.width / 2); anchors.verticalCenter: parent.verticalCenter
            current: win.tab; onPicked: (k) => win.pick(k)
            options: [ { k: "cpu", t: qsTr("CPU") }, { k: "mem", t: qsTr("Memoria") }, { k: "disk", t: qsTr("Disco") }, { k: "net", t: qsTr("Red") } ]
        },
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            width: Math.max(90, Math.min(180, parent.width - 22 - tabs.x - tabs.width)); height: Theme.toolH; radius: height / 2; color: Theme.toolFill; border.width: 1; border.color: Theme.toolRim
            Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 14; color: Theme.textSecondary }
            FieldInset { radius: parent.radius; focused: q.activeFocus }   // hundido y anillo de foco, como macOS
            TextInput {
                cursorDelegate: TextCursor {}
                id: q; x: 32; width: parent.width - 44; anchors.verticalCenter: parent.verticalCenter; color: Theme.textPrimary
                        font.family: Theme.fontFamily; font.pixelSize: 13; clip: true; onTextChanged: { win.sought = text; listSw.run(0) }
                        FieldHint { x: 2; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font } }
        }
    ]

    // ---- Tabla de procesos --------------------------------------------------------------------
    Item {
        id: table
        width: parent.width; height: parent.height - bottomPanel.height
        readonly property var cols: win.columns[win.drawn]
        Row {
            id: hdr; x: 10; width: parent.width - 20; height: 26
            Repeater {
                model: table.cols
                Item {
                    id: hc
                    required property var modelData
                    readonly property bool on: win.sort === modelData.k
                    width: hdr.width * modelData.w; height: 26
                    Text { anchors.verticalCenter: parent.verticalCenter; leftPadding: 8; rightPadding: 12; width: parent.width; text: modelData.t; font.family: Theme.fontFamily; font.pixelSize: 11
                           horizontalAlignment: modelData.k === "name" || modelData.k === "user" ? Text.AlignLeft : Text.AlignRight
                           font.weight: Font.DemiBold; color: hm.pressed || hc.on ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                    Text { visible: opacity > 0; opacity: hc.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                           anchors.right: parent.right; anchors.rightMargin: 0
                           anchors.verticalCenter: parent.verticalCenter; text: "⌄"; color: Theme.textSecondary; font.pixelSize: 11
                           // Abajo: de más a menos; arriba: de menos a más (los nombres, de la A a la Z)
                           rotation: hc.on && win.back !== ["name", "user", "pid"].includes(modelData.k) ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } }
                    MouseArea { id: hm; anchors.fill: parent; onClicked: win.order(modelData.k) }
                }
            }
        }
        Line { y: 26; width: parent.width }
        ListView {
            id: list
            OverlayScroll { flick: list }
            EdgeFade { flick: list }
            x: 10; y: 28; width: parent.width - 20; height: parent.height - 28; clip: true
            // Los huecos se quedan y cambian sus datos: con la lista como modelo, cada refresco rehacía todas las filas
            // (un tirón cada dos segundos) y la devolvía arriba si se había desplazado
            readonly property var rows: Processes.list
            onRowsChanged: fill()
            Component.onCompleted: fill()
            // La primera lectura llega un instante después de abrir: entra con un fundido
            opacity: 0
            property bool filled: false
            function fill() { if (!filled && rows.length) { filled = true; listSw.now(0) } const n = rows.length; if (slots.count > n) slots.remove(n, slots.count - n); while (slots.count < n) slots.append({}) }
            ListModel { id: slots }
            model: slots; reuseItems: true; boundsBehavior: Flickable.DragAndOvershootBounds
            delegate: Rectangle {
                id: row
                required property int index
                readonly property var modelData: list.rows[index] || null
                width: list.width; height: 22; radius: 6
                color: modelData && modelData.pid === win.selPid ? Theme.accent : (index % 2 ? Theme.tileFill : Theme.off(Theme.tileFill))
                Behavior on color { enabled: picking.running; ColorAnimation { duration: Theme.cPress } }     // al elegir; al refrescar, no
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: table.cols
                        Item {
                            required property var modelData
                            width: hdr.width * modelData.w; height: 22
                          TextFade {
                            readonly property var modelData: parent.modelData
                            readonly property bool word: modelData.k === "name" || modelData.k === "user"
                            x: 8; width: parent.width - 20; height: 22; elide: Text.ElideRight; quiet: !win.awake || list.moving
                            text: row.modelData ? win.cell(row.modelData, modelData.k) : ""
                            align: word ? Text.AlignLeft : Text.AlignRight; tabular: !word
                            color: row.modelData && row.modelData.pid === win.selPid ? "white" : (modelData.k === "name" ? Theme.textPrimary : Theme.textSecondary); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                            font.family: Theme.fontFamily; font.pixelSize: 12
                          }
                        }
                    }
                }
                MouseArea { anchors.fill: parent; onPressed: { picking.restart(); win.selPid = row.modelData.pid } onDoubleClicked: quitSheet.open = true }
            }
        }
    }

    // ---- Panel inferior (resumen de la pestaña) ------------------------------------------------
    Rectangle {
        id: bottomPanel
        anchors.bottom: parent.bottom; width: parent.width; height: 132; color: "transparent"
        // Fondo con las esquinas inferiores de la ventana (un rectángulo redondeado recortado por arriba)
        Item { anchors.fill: parent; clip: true; z: -1
            Rectangle { y: -Theme.radiusWindow; width: parent.width; height: parent.height + Theme.radiusWindow; radius: Theme.radiusWindow
                        color: Theme.gg ? Theme.sidebarBg : Theme.tileFill } }
        Line { width: parent.width }
        component Stat: Row {
            property string k
            property string v
            property color c: Theme.textPrimary
            spacing: 8
            Text { width: win.narrow ? 110 : 150; text: parent.k; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; horizontalAlignment: Text.AlignRight }
            TextFade { text: parent.v; align: Text.AlignLeft; tabular: true; color: parent.c; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
        }
        Item {
        id: panelBody; anchors.fill: parent
        Column {
            x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            visible: win.drawn === "cpu"
            Stat { k: qsTr("Sistema:"); v: Theme.dec(Processes.systemCpu, 2) + " %"; c: Theme.red }
            Stat { k: qsTr("Usuario:"); v: Theme.dec(Processes.userCpu, 2) + " %"; c: Theme.blue }
            Stat { k: qsTr("Inactivo:"); v: Theme.dec(Math.max(0, 100 - Processes.userCpu - Processes.systemCpu), 2) + " %" }
        }
        Column {
            x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            visible: win.drawn === "mem"
            Stat { k: qsTr("Memoria física:"); v: Monitor.formatBytes(Monitor.memTotal) }
            Stat { k: qsTr("Memoria usada:"); v: Monitor.formatBytes(Monitor.memUsed) }
            Stat { k: qsTr("Intercambio usado:"); v: Monitor.formatBytes(Monitor.swapUsed) }
        }
        Column {
            x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            visible: win.drawn === "disk"
            Stat { k: qsTr("Capacidad:"); v: Monitor.formatBytes(Monitor.diskTotal) }
            Stat { k: qsTr("Usado:"); v: Monitor.formatBytes(Monitor.diskUsed) }
            Stat { k: qsTr("Disponible:"); v: Monitor.formatBytes(Monitor.diskTotal - Monitor.diskUsed) }
        }
        Column {
            x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            visible: win.drawn === "net"
            Stat { k: qsTr("Datos recibidos/s:"); v: Monitor.formatBytes(Monitor.netDown); c: Theme.blue }
            Stat { k: qsTr("Datos enviados/s:"); v: Monitor.formatBytes(Monitor.netUp); c: Theme.red }
            Stat { k: qsTr("Activo desde hace:"); v: win.dur(Monitor.uptime) }
        }
        // Gráfica (carga de CPU / presión de memoria) en el centro, como en macOS
        Column {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter; spacing: 4
            Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11
                   text: win.drawn === "mem" ? qsTr("PRESIÓN DE MEMORIA") : (win.drawn === "net" ? qsTr("RED") : (win.drawn === "disk" ? qsTr("OCUPACIÓN") : qsTr("CARGA DE CPU"))) }
            Rectangle {
                id: graph
                readonly property int step: win.narrow ? 4 : 5          // cada muestra ocupa puntos enteros: todas las barras iguales
                width: 40 * step + 3; height: 76; radius: 4; color: Theme.tone("#141416", "#FFFFFF"); border.width: 1; border.color: Theme.hairline
                Item {
                    visible: win.drawn === "cpu" || win.drawn === "net"
                    anchors.fill: parent; anchors.margins: 2; clip: true
                    // La muestra nueva entra por la derecha y empuja a las demás, en vez de cambiar todas de golpe
                    Item {
                        id: bars
                        readonly property var h: Monitor.cpuHistory
                        height: parent.height; width: parent.width
                        onHChanged: if (h.length && !Theme.reduced && parent.visible) push.restart()
                        NumberAnimation { id: push; target: bars; property: "x"; from: graph.step; to: 0; duration: Theme.tSlower; easing: Theme.springSmooth }
                        Repeater {
                            model: 40
                            Rectangle { required property int index; readonly property int at: index - 40 + bars.h.length
                                        visible: at >= 0; x: index * graph.step; width: graph.step - 1; height: Math.max(1, Math.round(bars.height * (at >= 0 ? bars.h[at] : 0) / 100)); y: bars.height - height; color: Theme.green }
                        }
                    }
                }
                Rectangle {
                    visible: win.drawn === "mem" || win.drawn === "disk"
                    anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.margins: 2; radius: 2
                    readonly property real f: win.drawn === "mem" ? (Monitor.memTotal > 0 ? Monitor.memUsed / Monitor.memTotal : 0) : (Monitor.diskTotal > 0 ? Monitor.diskUsed / Monitor.diskTotal : 0)
                    height: Math.round((parent.height - 4) * f)
                    Behavior on height { enabled: !panelSw.running; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                    Behavior on color { enabled: !panelSw.running; ColorAnimation { duration: Theme.cSlow } }
                    color: f > 0.85 ? Theme.red : (f > 0.65 ? Theme.yellow : Theme.green)
                }
            }
        }
        }
        Column {
            anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Stat { k: qsTr("Procesos:"); v: String(Processes.list.length) }
            Stat { k: qsTr("Hilos:"); v: String(Processes.threadCount) }
            Stat { k: qsTr("Núcleos:"); v: String(Monitor.cpuCount) }
        }
    }

    // ---- Hoja «¿Seguro que quieres salir de este proceso?» ----------------------------------
    FileSheet {
        id: quitSheet
        readonly property var proc: Processes.list.find(p => p.pid === win.selPid) || null
        property string who: ""          // el nombre se queda mientras la hoja se va, aunque el proceso ya no exista
        property bool mine: false
        onProcChanged: if (proc) { who = proc.name; mine = proc.mine }
        anchors.fill: parent; z: 60; topInset: win.titlebarHeight; sheetW: 420
        title: qsTr("¿Seguro que quieres salir de «%1»?").arg(who)
        okText: qsTr("Salir"); okEnabled: mine
        extraText: qsTr("Forzar salida"); extraEnabled: mine
        function end(force) { if (mine && proc) Processes.quit(win.selPid, force); open = false; Processes.refresh() }
        onAccepted: end(false); onExtraClicked: end(true); onRejected: open = false
        Text { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
               text: !quitSheet.mine ? qsTr("Este proceso es de otro usuario: no se puede cerrar desde aquí.") : qsTr("«Forzar salida» cierra el proceso sin guardar cambios.") }
    }
}
