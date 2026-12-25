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
    readonly property int texPx: Math.max(16, Math.ceil(width / 16) * 16)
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
    // Las manecillas se quedan y solo giran (antes se rehacían las seis cada segundo); el segundero, con un tic suave
    Repeater {
        // Orden: sombras (8 hacia abajo, negro al 14 %), horaria, minutero, buje y segundero
        model: li.key !== "bc-clock" ? 0 : li.width >= 48 ? 6 : 5
        Item {
            id: hand
            required property int index
            readonly property bool shade: index < 2
            readonly property bool sec: index === 5
            readonly property bool hour: index === 0 || index === 2
            readonly property real len: sec ? m.clockSecLen : hour ? m.clockHourLen : m.clockMinLen
            width: li.width; height: li.height
            y: shade ? li.u * 8 : 0
            // Buje oscuro bajo el segundero
            Rectangle { visible: hand.index === 4; x: li.u * (m.clockCX - 24); y: li.u * (m.clockCY - 24); width: li.u * 48; height: width; radius: width / 2; color: m.clockHandColor }
            // Gira alrededor del centro de la esfera (puede no ser el centro del icono)
            transform: Rotation {
                origin.x: li.u * m.clockCX; origin.y: li.u * m.clockCY
                angle: hand.sec ? li.now.getSeconds() * 6 : hand.hour ? ((li.now.getHours() % 12) + li.now.getMinutes() / 60) * 30 : (li.now.getMinutes() + li.now.getSeconds() / 60) * 6
                Behavior on angle { enabled: hand.sec; RotationAnimation { duration: Theme.d(260); direction: RotationAnimation.Shortest; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
            }
            Rectangle {
                visible: hand.index !== 4
                x: li.u * m.clockCX - width / 2; y: li.u * (m.clockCY - hand.len)
                width: Math.max(1, li.u * (hand.sec ? m.clockSecW : hand.hour ? m.clockHourW : m.clockMinW)); height: li.u * (hand.len + (hand.sec ? m.clockSecTail : 0)); radius: width / 2
                color: hand.shade ? Qt.rgba(0, 0, 0, 0.14) : hand.sec ? m.clockSecColor : m.clockHandColor; antialiasing: true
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
