import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Tiempo de inactividad
Column {
    id: doP
    spacing: 10
    readonly property var d: Usage.downtime
    readonly property bool live: !!d.on
    readonly property var days: d.days && d.days.length === 7 ? d.days : [1, 1, 1, 1, 1, 1, 1]
    function put(o) { win.useSheet.guard(() => Usage.setDowntime(Object.assign({ on: false, from: "22:00", to: "07:00", days: doP.days }, doP.d, o))) }
    SettingsApp.HeaderCard { m: win.subs.find((x) => x.idx === 33); text: qsTr("Un rato para dejar el equipo. Solo funcionan las apps que hayas permitido; cinco minutos antes llega un aviso.") }
    SettingsApp.Group {
        SettingsApp.SwRow { label: qsTr("Tiempo de inactividad"); on: doP.live; onToggled: (v) => doP.put({ on: v }) }
        SettingsApp.Row2 { shown: doP.live; rowH: 44; label: qsTr("Desde"); SettingsApp.TimeStep { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: qsTr("Desde"); time: doP.d.from || "22:00"; onPicked: (t) => doP.put({ from: t }) } }
        SettingsApp.Row2 { shown: doP.live; rowH: 44; label: qsTr("Hasta"); value: ""; SettingsApp.TimeStep { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: qsTr("Hasta"); time: doP.d.to || "07:00"; onPicked: (t) => doP.put({ to: t }) } }
        SettingsApp.Row2 { shown: doP.live; rowH: 52; label: qsTr("Días")
               Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                     Repeater { model: 7
                         Rectangle { id: dy; required property int index; readonly property bool on: !!doP.days[index]; width: 28; height: 28; radius: 14; color: on ? Theme.accent : dyM.containsMouse ? Theme.fillHover : Theme.tileFill; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                     function flip() { const l = doP.days.slice(); l[index] = l[index] ? 0 : 1; doP.put({ days: l }) }
                                     Text { anchors.centerIn: parent; text: Theme.dayLetter(dy.index); color: dy.on ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium; Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                                     MouseArea { id: dyM; anchors.fill: parent; hoverEnabled: true; onClicked: dy.flip() }
                                     KeyFocus { radius: 14; role: Accessible.CheckBox; on: dy.on; name: Theme.dayName(dy.index); onPress: dy.flip() } } } } }
    }
    Desplegable { open: doP.live || !Usage.on; SettingsApp.Hint { width: parent.width; text: !Usage.on ? qsTr("Los límites funcionan con Tiempo de uso activado.") : (doP.d.from || "22:00") > (doP.d.to || "07:00") ? qsTr("Termina a la mañana siguiente. El día elegido es el que empieza.") : qsTr("Empieza y termina el mismo día.") } }
}
