import QtQuick
import BCShell

// Calendario mediano (344×164): día y eventos que quedan hoy a la izquierda, mes a la derecha. Lo usan el Centro de
// notificaciones y el widget del escritorio.
Item {
    id: cal
    property real u: 1
    property date now: new Date()
    function px(v) { return Math.round(v * u) }
    readonly property int first: (new Date(cal.now.getFullYear(), cal.now.getMonth(), 1).getDay() + 6) % 7
    readonly property int days: new Date(cal.now.getFullYear(), cal.now.getMonth() + 1, 0).getDate()
    property bool clickable: true          // en el escritorio lo atiende el propio widget, que además se arrastra
    MouseArea { enabled: cal.clickable; anchors.fill: parent; onClicked: { UiState.closePopups(); Launcher.run("bc-shell", ["--app", "calendar"]) } }
    Column {
        x: cal.px(17); y: cal.px(14); width: cal.px(120); spacing: cal.px(2)
        Text { text: { const s = cal.now.toLocaleDateString(Qt.locale(AppConfig.language), "dddd"); return s.charAt(0).toUpperCase() + s.slice(1) }
               color: Theme.systemRed; font.family: Theme.font; font.pixelSize: cal.px(13); font.weight: Font.DemiBold }
        Text { text: cal.now.getDate(); color: Theme.label; font.family: Theme.font; font.pixelSize: cal.px(40); font.letterSpacing: Theme.track(cal.px(40)) }
        // Eventos de hoy que quedan (Calendario), como el widget de macOS; antes ponía siempre «Sin eventos hoy»
        Text { visible: cal.today.length === 0; text: qsTr("Sin eventos hoy"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: cal.px(12) }
        Repeater {
            model: cal.today.slice(0, 2)
            Item {
                required property var modelData
                width: cal.px(120); height: cal.px(30)
                Rectangle { y: cal.px(2); width: cal.px(3); height: parent.height - cal.px(4); radius: width / 2; color: modelData.color || Theme.accent }
                Text { x: cal.px(8); y: cal.px(1); width: parent.width - x; elide: Text.ElideRight; text: modelData.title
                       color: Theme.label; font.family: Theme.font; font.pixelSize: cal.px(11); font.weight: Font.DemiBold }
                Text { x: cal.px(8); y: cal.px(15); text: modelData.time || qsTr("Todo el día"); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: cal.px(10) }
            }
        }
    }
    readonly property var today: {
        const d = cal.now, day = Qt.formatDate(d, "yyyy-MM-dd"), hm = Qt.formatTime(d, "HH:mm")
        let ev = []
        try { ev = JSON.parse(Quick.readData("calendario") || "[]") } catch (e) {}
        return ev.filter(e => e.date === day && (!e.time || e.time >= hm)).sort((a, b) => (a.time || "").localeCompare(b.time || ""))
    }
    Grid {
        x: cal.px(150); y: cal.px(12); columns: 7
        Repeater { model: Theme.weekInitials
                   Text { required property string modelData; required property int index; width: cal.px(25); height: cal.px(18); horizontalAlignment: Text.AlignHCenter
                          text: modelData; color: index >= 5 ? Theme.labelSecondary : Theme.label; font.family: Theme.font; font.pixelSize: cal.px(10); font.weight: Font.DemiBold } }
        Repeater {
            model: 42
            Item {
                required property int index
                readonly property int day: index - cal.first + 1
                width: cal.px(25); height: cal.px(19.5)
                visible: index < cal.first + cal.days
                Rectangle { anchors.centerIn: parent; width: cal.px(18); height: width; radius: width / 2; color: Theme.systemRed; visible: parent.day === cal.now.getDate() }
                Text { anchors.centerIn: parent; text: parent.day >= 1 ? parent.day : ""; font.family: Theme.font; font.pixelSize: cal.px(11); font.weight: Font.DemiBold
                       color: parent.day === cal.now.getDate() ? "white" : (index % 7 >= 5 ? Theme.labelSecondary : Theme.label) }
            }
        }
    }
}
