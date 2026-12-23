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
    readonly property int texPx: Math.max(16, Math.ceil(width * dpr / 16) * 16)
    // Medidas de los SVG base (lienzo 1024), según shell/assets/apps/LEEME-dinamicos.md
    QtObject {
        id: m
        readonly property real calWeekdayY: 272
        readonly property real calWeekdaySize: 176
        readonly property color calWeekdayColor: Theme.iconTinted ? Theme.iconInk : "#FF5F57"
        readonly property real calDayY: 615
        readonly property real calDaySize: 508
        readonly property color calDayColor: Theme.iconTinted ? Theme.iconInk : Theme.paper
        readonly property real clockCX: 512
        readonly property real clockCY: 512
        readonly property real clockHourLen: 178
        readonly property real clockHourW: 32
        readonly property real clockMinLen: 262
        readonly property real clockMinW: 22
        readonly property real clockSecLen: 284
        readonly property real clockSecW: 9
        readonly property real clockSecTail: 64
        readonly property color clockHandColor: "#0B1220"
        readonly property color clockSecColor: Theme.iconTinted ? "#1C1C1F" : "#2F7BFF"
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
        source: li.key === "bc-calendar" ? Theme.app(":/BCShell/apps/bc-calendar-base.svg") : li.key === "bc-clock" ? Theme.app(":/BCShell/apps/bc-clock-base.svg") : ""
        sourceSize: Qt.size(li.texPx, li.texPx); smooth: true; mipmap: true
    }

    // ---- Calendario ----
    Text {
        visible: li.key === "bc-calendar"
        x: 0; width: li.width; horizontalAlignment: Text.AlignHCenter
        y: li.u * 336 - baselineOffset   // línea base del LEEME
        text: { const s = li.now.toLocaleDateString(Qt.locale(AppConfig.language), "ddd").replace(".", ""); return s.charAt(0).toUpperCase() + s.slice(1) }
        color: m.calWeekdayColor
        font.family: Theme.fontFamily; font.pixelSize: Math.max(4, li.u * m.calWeekdaySize); font.weight: Font.DemiBold
    }
    Text {
        visible: li.key === "bc-calendar"
        x: 0; width: li.width; horizontalAlignment: Text.AlignHCenter
        y: li.u * 800 - baselineOffset
        text: li.now.getDate()
        color: m.calDayColor
        font.family: Theme.fontFamily; font.pixelSize: Math.max(6, li.u * m.calDaySize); font.weight: Font.Light; font.letterSpacing: -10 * li.u
    }

    // ---- Reloj ----
    Repeater {
        // Orden: sombras (8 hacia abajo, negro al 14 %), horaria, minutero, buje y segundero
        model: li.key === "bc-clock" ? [
            { a: ((li.now.getHours() % 12) + li.now.getMinutes() / 60) * 30, l: m.clockHourLen, t: m.clockHourW, c: Qt.rgba(0, 0, 0, 0.14), tail: 0, dy: 8 },
            { a: (li.now.getMinutes() + li.now.getSeconds() / 60) * 6, l: m.clockMinLen, t: m.clockMinW, c: Qt.rgba(0, 0, 0, 0.14), tail: 0, dy: 8 },
            { a: ((li.now.getHours() % 12) + li.now.getMinutes() / 60) * 30, l: m.clockHourLen, t: m.clockHourW, c: m.clockHandColor, tail: 0 },
            { a: (li.now.getMinutes() + li.now.getSeconds() / 60) * 6, l: m.clockMinLen, t: m.clockMinW, c: m.clockHandColor, tail: 0 },
            { a: 0, l: 0, t: 0, c: "transparent", tail: 0, hub: true },
            { a: li.now.getSeconds() * 6, l: m.clockSecLen, t: m.clockSecW, c: m.clockSecColor, tail: m.clockSecTail }
        ].filter((h, i) => i < 5 || li.width >= 48) : []
        Item {
            required property var modelData
            width: li.width; height: li.height
            y: li.u * (modelData.dy || 0)
            // Buje oscuro bajo el segundero
            Rectangle { visible: !!modelData.hub; x: li.u * (m.clockCX - 24); y: li.u * (m.clockCY - 24); width: li.u * 48; height: width; radius: width / 2; color: m.clockHandColor }
            // Gira alrededor del centro de la esfera (puede no ser el centro del icono)
            transform: Rotation { origin.x: li.u * m.clockCX; origin.y: li.u * m.clockCY; angle: modelData.a }
            Rectangle {
                x: li.u * m.clockCX - width / 2; y: li.u * (m.clockCY - modelData.l)
                width: Math.max(1, li.u * modelData.t); height: li.u * (modelData.l + modelData.tail); radius: width / 2
                color: modelData.c; antialiasing: true
            }
        }
    }
    // Tapa central azul con un punto claro
    Rectangle {
        visible: li.key === "bc-clock"
        x: li.u * m.clockCX - width / 2; y: li.u * m.clockCY - height / 2
        width: Math.max(2, li.u * 26); height: width; radius: width / 2; color: m.clockSecColor
        Rectangle { anchors.centerIn: parent; width: li.u * 10; height: width; radius: width / 2; color: Theme.paper; visible: li.width >= 48 }
    }
}
