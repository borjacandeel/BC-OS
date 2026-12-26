import QtQuick
import BCShell

// Aviso emergente. Golden Gate: vidrio, icono de la app a la izquierda, título en negrita, hora y cierre al pasar.
// En la sesión «BC clásico» conserva el aspecto anterior.
Item {
    id: card
    // Medidas a escala propia (no con «scale»: por software las esquinas escaladas salían dentadas y el texto borroso)
    property real u: 1
    function px(v) { return Math.round(v * u) }
    function sync() { glass.sync() }
    width: px(321)
    height: px(80) + acts.room
    property string title: qsTr("Actualizaciones")
    property string body: qsTr("BC OS está al día")
    property string app: "BC OS"
    property string icon: ""
    property var buttons: []
    readonly property alias hovered: over.hovered
    signal dismissed()
    // Otro aviso con este a la vista: lo de dentro se apaga y entra lo nuevo (el primero llega ya puesto)
    property bool fluid: false
    property var d: ({ title: title, body: body, app: app, icon: icon, buttons: buttons })
    Component.onCompleted: take()
    function take() { d = { title: title, body: body, app: app, icon: icon, buttons: buttons } }
    function fresh() { if (fluid) sw.run(0); else { sw.end(); take() } }
    onTitleChanged: fresh()
    onBodyChanged: fresh()
    onAppChanged: fresh()
    onIconChanged: fresh()
    onButtonsChanged: if (!fluid) take()
    HoverHandler { id: over }
    Swap { id: sw; target: inner; onSwap: card.take() }

    // Pulsar lleva a la app; deslizar hacia la derecha lo quita. Debajo de los botones, por ser el primero
    SwipeAway { card: card; onGone: card.dismissed(); onTapped: { if (Notifications.activate()) return; if (!UiState.classic) { card.dismissed(); UiState.toggleNotifCenter() } } }

    Glass { id: glass; visible: !UiState.classic; anchors.fill: parent; radius: card.px(Theme.cardRadius); tintBoost: 0.3 }
    Rectangle { visible: UiState.classic; anchors.fill: parent; radius: card.px(22); color: Theme.panelFill; border.width: card.px(1); border.color: Theme.hairline }

    Item {
    id: inner
    width: parent.width; height: card.px(80)
    NotifIcon { visible: !UiState.classic; x: card.px(14); anchors.verticalCenter: parent.verticalCenter; width: card.px(38); app: card.d.app; icon: card.d.icon }
    Icon { visible: UiState.classic; x: card.px(18); y: card.px(22); name: Icons.refresh; size: card.px(38); color: Theme.accent }
    Column {
        x: card.px(UiState.classic ? 75 : 64); anchors.verticalCenter: parent.verticalCenter; spacing: 2; width: parent.width - x - card.px(40)
        Text { text: card.d.title; textFormat: Text.PlainText; color: UiState.classic ? Theme.textPrimary : Theme.label
               font.family: UiState.classic ? Theme.fontFamily : Theme.font; font.pixelSize: card.px(UiState.classic ? 15 : 13); font.weight: Font.Bold
               width: parent.width; elide: Text.ElideRight }
        Text { text: card.d.body; textFormat: Text.PlainText; color: UiState.classic ? Theme.textPrimary : Theme.label
               font.family: UiState.classic ? Theme.fontFamily : Theme.font; font.pixelSize: card.px(UiState.classic ? 14 : 13)
               width: parent.width; elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap }
    }
    Text { visible: !UiState.classic; anchors.right: parent.right; anchors.rightMargin: card.px(14); y: card.px(14); text: qsTr("ahora")
           color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: card.px(11) }
    }
    NotifButtons { id: acts; x: card.px(14); y: card.px(78); width: card.width - 2 * x; u: card.u; buttons: card.d.buttons; open: !UiState.classic && over.hovered
                   onPicked: key => Notifications.activate(key) }
    Rectangle {
        opacity: !UiState.classic && over.hovered ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } }
        x: -card.px(6); y: -card.px(6); width: card.px(20); height: card.px(20); radius: card.px(10); color: Theme.windowBg; border.width: 1; border.color: Theme.separator
        Icon { anchors.centerIn: parent; name: "window-close-symbolic"; size: card.px(12); color: Theme.label }
        MouseArea { id: xm; anchors.fill: parent; hoverEnabled: true; onClicked: card.dismissed() }
    }
    Item {
        visible: UiState.classic
        x: parent.width - card.px(46); y: card.px(10); width: card.px(36); height: card.px(36)
        Icon { anchors.centerIn: parent; name: Icons.closeX; size: card.px(18); }
        MouseArea { anchors.fill: parent; onClicked: card.dismissed() }
    }
}
