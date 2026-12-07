import QtQuick
import QtQuick.Window
import BCShell

// Iconos vivos, como en macOS: el Calendario muestra el día de la semana y el número de hoy y el Reloj, la hora con
// sus manecillas. Se ponen encima del icono normal (Dock, Aplicaciones, selector de apps, Spotlight); para cualquier
// otra app no dibujan nada (live = false). Medidas en unidades del lienzo 1024 de los SVG base
// (shell/assets/apps/LEEME-dinamicos.md).
Item {
    id: li
    property string appId: ""
    readonly property string key: appId.replace(/\.desktop$/, "")
    readonly property bool live: key === "bc-calendar" || key === "bc-clock"
    visible: live && base.status !== Image.Error   // sin su SVG base, el icono normal
    readonly property real u: width / 1024
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property int px: Math.max(16, Math.ceil(width * dpr / 16) * 16)
    // Medidas de los SVG base (lienzo 1024), según shell/assets/apps/LEEME-dinamicos.md
    QtObject {
        id: m
        readonly property real calWeekdayY: 250
        readonly property real calWeekdaySize: 150
        readonly property color calWeekdayColor: "#FF453A"
        readonly property real calDayY: 590
        readonly property real calDaySize: 440
        readonly property color calDayColor: "#F2F2F7"
        readonly property real clockCX: 512
        readonly property real clockCY: 512
        readonly property real clockHourLen: 200
        readonly property real clockHourW: 34
        readonly property real clockMinLen: 300
        readonly property real clockMinW: 24
        readonly property real clockSecLen: 330
        readonly property real clockSecW: 10
        readonly property real clockSecTail: 60
        readonly property color clockHandColor: "#1C1C1E"
        readonly property color clockSecColor: "#FF9F0A"
        readonly property real clockDot: 34
    }

    // Hora (fija en las capturas); el reloj se mueve cada segundo solo si el icono es grande, si no cada minuto
    property date now: AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date()
    Timer {
        running: li.live && li.visible
        interval: li.key === "bc-clock" && li.width >= 48 ? 1000 : 30000
        repeat: true; triggeredOnStart: true
        onTriggered: li.now = AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date()
    }

    Image {
        id: base
        anchors.fill: parent
        visible: li.live
        source: li.key === "bc-calendar" ? "qrc:/BCShell/apps/bc-calendar-base.svg" : li.key === "bc-clock" ? "qrc:/BCShell/apps/bc-clock-base.svg" : ""
        sourceSize: Qt.size(li.px, li.px); smooth: true; mipmap: true
    }

    // ---- Calendario ----
    Text {
        visible: li.key === "bc-calendar"
        x: 0; width: li.width; horizontalAlignment: Text.AlignHCenter
        y: li.u * m.calWeekdayY - height / 2
        text: { const s = li.now.toLocaleDateString(Qt.locale(AppConfig.language), "ddd").replace(".", ""); return s.charAt(0).toUpperCase() + s.slice(1) }
        color: m.calWeekdayColor
        font.family: Theme.fontFamily; font.pixelSize: Math.max(4, li.u * m.calWeekdaySize); font.weight: Font.DemiBold
    }
    Text {
        visible: li.key === "bc-calendar"
        x: 0; width: li.width; horizontalAlignment: Text.AlignHCenter
        y: li.u * m.calDayY - height / 2
        text: li.now.getDate()
        color: m.calDayColor
        font.family: Theme.fontFamily; font.pixelSize: Math.max(6, li.u * m.calDaySize); font.weight: Font.Light
    }

    // ---- Reloj ----
    Repeater {
        model: li.key === "bc-clock" ? [
            { a: ((li.now.getHours() % 12) + li.now.getMinutes() / 60) * 30, l: m.clockHourLen, t: m.clockHourW, c: m.clockHandColor, tail: 0 },
            { a: (li.now.getMinutes() + li.now.getSeconds() / 60) * 6, l: m.clockMinLen, t: m.clockMinW, c: m.clockHandColor, tail: 0 },
            { a: li.now.getSeconds() * 6, l: m.clockSecLen, t: m.clockSecW, c: m.clockSecColor, tail: m.clockSecTail }
        ].filter((h, i) => i < 2 || li.width >= 48) : []
        Item {
            required property var modelData
            width: li.width; height: li.height
            // Gira alrededor del centro de la esfera (puede no ser el centro del icono)
            transform: Rotation { origin.x: li.u * m.clockCX; origin.y: li.u * m.clockCY; angle: modelData.a }
            Rectangle {
                x: li.u * m.clockCX - width / 2; y: li.u * (m.clockCY - modelData.l)
                width: Math.max(1, li.u * modelData.t); height: li.u * (modelData.l + modelData.tail); radius: width / 2
                color: modelData.c; antialiasing: true
            }
        }
    }
    Rectangle {
        visible: li.key === "bc-clock"
        x: li.u * m.clockCX - width / 2; y: li.u * m.clockCY - height / 2
        width: Math.max(2, li.u * m.clockDot); height: width; radius: width / 2; color: m.clockSecColor
    }
}
