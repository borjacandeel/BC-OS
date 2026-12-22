import QtQuick
import BCShell

// Ventana de progreso de una operación larga de archivos (vaciar la Papelera), como la de macOS:
// vidrio con el texto, la barra que avanza con suavidad y el porcentaje. Solo aparece si dura más de 350 ms.
Item {
    id: wp
    property var model: Files
    property bool show: demo
    readonly property bool demo: AppConfig.demo === "progreso"      // capturas: estado fijo a medias
    readonly property bool active: model && model.working
    onActiveChanged: { if (active) appear.restart(); else { appear.stop(); hideLater.restart() } }
    Timer { id: appear; interval: 350; onTriggered: wp.show = true }
    Timer { id: hideLater; interval: 450; onTriggered: if (!wp.active) wp.show = false }   // deja ver la barra llena
    opacity: show ? 1 : 0
    visible: opacity > 0
    scale: show ? 1 : 0.96
    Behavior on opacity { NumberAnimation { duration: Theme.d(180) } }
    Behavior on scale { NumberAnimation { duration: Theme.d(220); easing: Theme.springSmooth } }
    Glass { anchors.fill: parent; radius: Theme.px(Theme.cardRadius); tintBoost: 0.45 }
    Column {
        x: Theme.px(Theme.cardRadius); width: parent.width - 2 * x; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.px(8)
        Item {
            width: parent.width; height: lbl.implicitHeight
            Text { id: lbl; text: wp.demo ? qsTr("Vaciando la Papelera…") : wp.model ? wp.model.workLabel : ""; color: Theme.label; font.family: Theme.font; font.pixelSize: Theme.px(13); font.weight: Font.DemiBold
                   width: parent.width - pct.width - Theme.px(8); elide: Text.ElideRight }
            Text { id: pct; anchors.right: parent.right; text: Math.round(bar.shown * 100) + " %"; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: Theme.px(12) }
        }
        Rectangle {
            width: parent.width; height: Theme.px(6); radius: height / 2
            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
            Rectangle {
                id: bar
                property real shown: wp.demo ? 0.42 : wp.model ? wp.model.workProgress : 0
                Behavior on shown { NumberAnimation { duration: Theme.d(260); easing: Theme.springSmooth } }
                width: parent.width * shown; height: parent.height; radius: parent.radius; color: Theme.accent
            }
        }
    }
}
