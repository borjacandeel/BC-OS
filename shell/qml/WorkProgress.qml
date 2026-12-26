import QtQuick
import BCShell

// Progreso de una operación larga de archivos (copiar, mover a otro disco, comprimir, vaciar la Papelera), como el de macOS:
// qué se hace, la barra que avanza con suavidad, cuánto va y cuánto queda, y ✕ para pararla. Solo aparece si dura más de 350 ms.
Item {
    id: wp
    property var model: Files
    property bool plain: false          // dentro de una ventana: fondo liso, sin cristal, y a tamaño fijo como todo lo de las apps
    function u(v) { return plain ? v : Theme.px(v) }
    property bool show: demo
    readonly property bool demo: AppConfig.demo === "progreso"      // capturas: estado fijo a medias
    readonly property bool active: model && model.working
    // Al acabar se queda con lo que decía mientras se apaga
    property string title: demo ? qsTr("Copiando «%1»").arg("Vacaciones.mp4") + " " + qsTr("a «%1»").arg("FOTOS") : ""
    property string sub: demo ? qsTr("%1 de %2").arg("1,3 GB").arg("3,1 GB") + " · " + qsTr("quedan unos %1 segundos").arg(40) : ""
    function read() { if (!active) return; title = model.workLabel; sub = model.workDetail }
    Connections { target: wp.model; function onWorkChanged() { wp.read() } }
    onActiveChanged: { if (active) { hideLater.stop(); read(); if (!show) { bar.jump(); appear.restart() } } else { appear.stop(); hideLater.restart() } }
    Timer { id: appear; interval: 350; onTriggered: wp.show = true }
    Timer { id: hideLater; interval: 450; onTriggered: wp.show = false }   // deja ver la barra llena
    implicitWidth: wp.u(320); implicitHeight: wp.u(80)
    enabled: show
    opacity: show ? 1 : 0
    visible: opacity > 0
    scale: show ? 1 : 0.96
    Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
    Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    Loader { anchors.fill: parent; active: !wp.plain; sourceComponent: Component { Glass { radius: wp.u(Theme.cardRadius); tintBoost: 0.45 } } }
    Loader { anchors.fill: parent; active: wp.plain; sourceComponent: Component { Item {
        ShadowFrame { anchors.fill: parent; anchors.margins: -32; opacity: 0.6 }
        Rectangle { anchors.fill: parent; radius: Theme.cardRadius; color: Qt.rgba(Theme.popupFill.r, Theme.popupFill.g, Theme.popupFill.b, 1); border.width: 1; border.color: Theme.hairline }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    } } }
    Text {
        id: lbl
        x: wp.u(18); y: wp.u(13); width: parent.width - 2 * x; elide: Text.ElideMiddle; textFormat: Text.PlainText
        text: wp.title; color: Theme.label; font.family: Theme.font; font.pixelSize: wp.u(13); font.weight: Font.DemiBold
    }
    Rectangle {
        id: track
        x: lbl.x; y: wp.u(39); width: parent.width - x - wp.u(46); height: wp.u(6); radius: height / 2; clip: true
        color: Theme.tone(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(0, 0, 0, 0.10))
        Rectangle {
            id: bar
            property bool still: false
            function jump() { still = true; shown = Qt.binding(() => wp.demo ? 0.42 : wp.model ? wp.model.workProgress : 0); still = false }
            property real shown: wp.demo ? 0.42 : wp.model ? wp.model.workProgress : 0
            Behavior on shown { enabled: !bar.still; NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutQuad } }
            width: shown > 0 ? Math.max(height, parent.width * shown) : 0; height: parent.height; radius: parent.radius; color: Theme.accent
        }
    }
    Rectangle {
        id: stopB
        width: wp.u(20); height: width; radius: width / 2; x: wp.width - wp.u(16) - width; y: Math.round(track.y + track.height / 2 - height / 2)
        color: xm.pressed ? Theme.fillPressed : xm.containsMouse ? Theme.fillHover : Theme.fill; Behavior on color { ColorAnimation { duration: Theme.cHover } }
        opacity: wp.demo || wp.model && wp.model.workStoppable ? 1 : 0.35; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Icon { anchors.centerIn: parent; name: "window-close-symbolic"; size: wp.u(11); color: Theme.label }
        MouseArea { id: xm; anchors.fill: parent; anchors.margins: -wp.u(5); hoverEnabled: true; enabled: !!wp.model && wp.model.workStoppable; onClicked: wp.model.stopWork() }
        Accessible.role: Accessible.Button; Accessible.name: qsTr("Cancelar"); Accessible.onPressAction: if (wp.model) wp.model.stopWork()
    }
    Text {
        x: lbl.x; y: wp.u(53); width: track.width; elide: Text.ElideRight; textFormat: Text.PlainText
        text: wp.sub; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: wp.u(11); Component.onCompleted: Theme.tabular(this)
    }
}
