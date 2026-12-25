import QtQuick
import BCShell

// Fecha y hora grandes de la pantalla de login y de bloqueo.
Item {
    id: root
    property date now: new Date()
    function tell() { now = AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date() }
    property bool h24: Settings.clock24
    property bool waking: false
    onVisibleChanged: if (visible) { waking = true; tell(); waking = false }        // al volver a verse, la hora buena desde el primer fotograma
    Component.onCompleted: tell()
    readonly property var loc: Qt.locale(AppConfig.language)
    readonly property string dateFormat: AppConfig.language.indexOf("en") === 0 ? "dddd, MMMM d" : (Theme.gg ? "dddd, d 'de' MMMM" : "dddd d 'de' MMMM")
    width: col.width
    height: col.height

    Timer {
        interval: 60050 - (Date.now() % 60000); running: root.visible; repeat: true; triggeredOnStart: true   // al minuto
        onTriggered: { root.tell(); interval = 60050 - (Date.now() % 60000) }
    }
    Column {
        id: col
        spacing: 2
        TextFade {
            anchors.horizontalCenter: parent.horizontalCenter; quiet: root.waking; time: Theme.tSlow
            text: { const s = root.now.toLocaleDateString(root.loc, root.dateFormat); return s.charAt(0).toUpperCase() + s.slice(1) }
            color: Qt.rgba(1, 1, 1, 0.88)
            font: Qt.font({ family: Theme.fontFamily, pixelSize: Theme.gg ? 22 : 24, weight: Theme.gg ? Font.DemiBold : Font.Medium })
        }
        TextFade {
            anchors.horizontalCenter: parent.horizontalCenter; quiet: root.waking; time: Theme.tSlow
            // macOS 27: «8:52», sin cero delante y, con el reloj de 12 horas, sin «p. m.»
            text: { const h = root.now.getHours(), m = ("0" + root.now.getMinutes()).slice(-2); return (!root.h24 ? h % 12 || 12 : Theme.gg ? h : ("0" + h).slice(-2)) + ":" + m }
            // Golden Gate: hora enorme y gruesa, blanca translúcida (efecto vidrio sobre el fondo)
            color: Theme.gg ? Qt.rgba(1, 1, 1, 0.82) : Theme.white
            font: Qt.font({ family: Theme.fontFamily, pixelSize: Theme.gg ? 132 : 112, weight: Theme.gg ? Font.DemiBold : Font.Light, letterSpacing: Theme.gg ? -4 : -2 })
            style: Theme.gg ? Text.Raised : Text.Normal; styleColor: Qt.rgba(0, 0, 0, 0.12)
        }
    }
}
