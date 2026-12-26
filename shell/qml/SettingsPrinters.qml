import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Impresoras
Column {
    id: prP
    spacing: 10
    Binding { target: Printers; property: "watching"; value: win.visible && win.page === 27 }
    property string open: ""                  // la que enseña sus detalles
    property string gone: ""
    property bool adding: false
    Component.onCompleted: { Printers.refresh(); if (AppConfig.demo === "impresora-nueva") { adding = true; Printers.scan() } }
    onVisibleChanged: if (!visible) adding = false
    Connections { target: Printers; function onAdded(name) { prP.adding = false; prP.open = name } }
    SettingsApp.Hint { visible: !Printers.available; width: parent.width; text: qsTr("El servicio de impresión no está en marcha. Actualiza el sistema con «sudo bc-actualizar» y reinicia.") }
    SettingsApp.Section { visible: Printers.available; text: qsTr("Impresoras") }
    Desplegable { open: Printers.available && !Printers.list.length
    Rectangle {
        width: parent.width; height: 132; radius: 12; color: Theme.cardBg
        Icon { anchors.horizontalCenter: parent.horizontalCenter; y: 26; name: "printer-symbolic"; size: 40; color: Theme.textSecondary }
        SettingsApp.Label { anchors.horizontalCenter: parent.horizontalCenter; y: 82; text: qsTr("No hay impresoras"); font.weight: Font.DemiBold }
        SettingsApp.Hint { anchors.horizontalCenter: parent.horizontalCenter; y: 102; text: qsTr("Las de tu red y las USB se añaden con un clic.") }
    } }
    Keyed { id: kPr; list: Printers.list; key: "name"; linger: Theme.tSlow }
    Repeater {
        model: kPr.model
        Desplegable { id: pd; required property string k; required property bool out; open: !out; arrive: !kPr.quiet
        SettingsApp.Group {
            id: pg
            readonly property var modelData: kPr.map[pd.k]
            readonly property var m: modelData
            readonly property bool wide: prP.open === m.name
            SettingsApp.Row2 {
                rowH: 58; label: ""
                Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "printer-symbolic"; size: 28; color: Theme.textPrimary }
                Column { x: 56; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 200; spacing: 2
                         SettingsApp.Label { text: pg.m.title; width: parent.width; elide: Text.ElideRight; font.weight: Font.Medium }
                         Text { width: parent.width; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 11; color: pg.m.state === "parada" ? Theme.orange : Theme.textSecondary
                                text: [pg.m.note, pg.m.jobs > 0 ? qsTr("%n documento(s) en cola", "", pg.m.jobs) : "", pg.m.location].filter((x) => x !== "").join(" · ") } }
                SettingsApp.Label { anchors.right: prC.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; visible: pg.m.isDefault; text: qsTr("Predeterminada"); color: Theme.textSecondary; font.pixelSize: 12 }
                Icon { id: prC; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: "pan-end-symbolic"; size: 15; color: Theme.textSecondary; rotation: pg.wide ? 90 : 0
                       Behavior on rotation { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
                MouseArea { anchors.fill: parent; onClicked: prP.open = pg.wide ? "" : pg.m.name }
                KeyFocus { name: pg.m.title; onPress: prP.open = pg.wide ? "" : pg.m.name }
            }
            SettingsApp.Row2 { shown: pg.wide && pg.m.model !== "" && pg.m.model !== pg.m.title; label: qsTr("Modelo"); value: pg.m.model }
            // Tinta o tóner: una barra por color
            SettingsApp.Row2 { shown: pg.wide && pg.m.inks.length > 0; rowH: 64; label: qsTr("Nivel de tinta")
                   Row { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                         Repeater { model: pg.m.inks
                                    Item { id: ink; required property var modelData; width: 14; height: 48
                                           Rectangle { width: 14; height: 34; radius: 5; color: Theme.tone(Qt.rgba(1, 1, 1, 0.12), Qt.rgba(0, 0, 0, 0.08)); border.width: 1; border.color: Theme.hairline
                                               Rectangle { x: 2; width: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 2; height: Math.max(3, 30 * ink.modelData.level / 100); radius: 3; color: ink.modelData.color
                                                           border.width: ink.modelData.color.toUpperCase() === "#000000" ? 1 : 0; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.35), "black") } }
                                           Text { anchors.horizontalCenter: parent.horizontalCenter; y: 37; text: ink.modelData.level; color: ink.modelData.level <= 10 ? Theme.red : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 9 }
                                           Tip { text: ink.modelData.name } } } } }
            Keyed { id: kJob; list: pg.wide ? Printers.jobs.filter((j) => j.printer === pg.m.name) : []; linger: Theme.tSlow }
            Repeater { model: kJob.model
                       SettingsApp.Row2 { id: jr; required property string k; required property bool out; readonly property var modelData: kJob.map[k]; shown: !out; arrive: !kJob.quiet; label: modelData.title || qsTr("Documento")
                              SettingsApp.Label { anchors.right: jx.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: jr.modelData.state; color: Theme.textSecondary }
                              SettingsApp.SmallBtn { id: jx; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cancelar"); onClicked: Printers.cancelJob(jr.modelData.id) } } }
            SettingsApp.Row2 { shown: pg.wide; rowH: 46; label: prP.gone === pg.m.name ? qsTr("¿Eliminar esta impresora?") : ""
                   Row { visible: opacity > 0; opacity: prP.gone !== pg.m.name ? 1 : 0; enabled: opacity === 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                         SettingsApp.SmallBtn { visible: !pg.m.isDefault; text: qsTr("Usar como predeterminada"); onClicked: Printers.setDefault(pg.m.name) }
                         SettingsApp.SmallBtn { text: qsTr("Página de prueba"); onClicked: Printers.testPage(pg.m.name) }
                         SettingsApp.SmallBtn { text: pg.m.state === "parada" ? qsTr("Reanudar") : qsTr("Pausar"); onClicked: Printers.setPaused(pg.m.name, pg.m.state !== "parada") }
                         SettingsApp.SmallBtn { text: qsTr("Eliminar…"); onClicked: prP.gone = pg.m.name } }
                   Row { visible: opacity > 0; opacity: prP.gone === pg.m.name ? 1 : 0; enabled: opacity === 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                         SettingsApp.SmallBtn { text: qsTr("Cancelar"); onClicked: prP.gone = "" }
                         SettingsApp.SmallBtn { text: qsTr("Eliminar"); onClicked: { Printers.remove(pg.m.name); prP.gone = "" } } } }
        } }
    }
    Desplegable { open: Printers.available && !prP.adding
    Row { anchors.right: parent.right; SettingsApp.SmallBtn { text: qsTr("Añadir impresora…"); onClicked: { prP.adding = true; Printers.scan() } } } }
    // Añadir: las que se encuentran en la red y por USB, o la dirección a mano
    Desplegable { open: prP.adding
    SettingsApp.Section { text: qsTr("Impresoras cercanas") }
    SettingsApp.Group {
        Keyed { id: kNew; list: Printers.found; key: "title"; linger: Theme.tSlow }
        Repeater {
            model: kNew.model
            SettingsApp.Row2 { id: fr; required property string k; required property bool out; readonly property var modelData: kNew.map[k]; shown: !out; arrive: !kNew.quiet; rowH: 48; label: ""
                   Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: fr.modelData.usb ? "drive-removable-media-usb-symbolic" : "printer-symbolic"; size: 20; color: Theme.textPrimary }
                   Column { x: 44; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 150
                            SettingsApp.Label { width: parent.width; elide: Text.ElideRight; text: fr.modelData.title }
                            Text { width: parent.width; elide: Text.ElideRight; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; text: [fr.modelData.usb ? qsTr("USB") : qsTr("Red"), fr.modelData.location || ""].filter((x) => x !== "").join(" · ") } }
                   Spinner { anchors.right: parent.right; anchors.rightMargin: 22; anchors.verticalCenter: parent.verticalCenter; size: 16; visible: Printers.adding === fr.modelData.title }
                   SettingsApp.SmallBtn { visible: Printers.adding !== fr.modelData.title; opacity: Printers.adding === "" ? 1 : 0.4; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir"); onClicked: Printers.add(fr.modelData) } }
        }
        SettingsApp.Row2 { shown: Printers.scanning; label: qsTr("Buscando impresoras…"); Spinner { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; size: 16 } }
        SettingsApp.Row2 { shown: !Printers.scanning && !Printers.found.length; label: qsTr("No se ha encontrado ninguna"); SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar otra vez"); onClicked: Printers.scan() } }
        SettingsApp.Row2 { rowH: 46; label: qsTr("Dirección IP o nombre")
               Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                     SheetField { id: ipF; width: 190; hint: "192.168.1.50"; onAccepted: Printers.addAddress(text) }
                     SettingsApp.SmallBtn { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir"); onClicked: Printers.addAddress(ipF.text) } } }
    } }
    SettingsApp.Fault { text: Printers.error }
    SettingsApp.Hint { visible: Printers.available; width: parent.width; text: qsTr("Con Ctrl+P se imprime desde Archivos, Vista previa y Notas. Casi todas las impresoras de los últimos diez años funcionan sin instalar nada.") }
}
