import QtQuick
import BCShell

// Una fila de la lista de Correo: quién, asunto y dos líneas del mensaje. Con dos dedos (o arrastrando de lado), a la derecha
// marca como leído y a la izquierda deja archivar o eliminar, como en macOS.
Item {
    id: li
    required property var r
    property bool on: false
    property bool lit: false                    // elegida y con la ventana activa
    property bool faces: true
    property bool showBox: false                // de qué buzón es (búsquedas, marcados…)
    property bool showSubject: true
    property bool can: true                     // se puede deslizar (no en borradores ni en la salida)
    readonly property color ink: lit ? "white" : Theme.textPrimary
    readonly property color ink2: lit ? Qt.rgba(1, 1, 1, 0.82) : Theme.textSecondary
    property real dx: 0
    signal clicked(var mouse)
    signal doubled()
    signal lifted(real x, real y)
    signal dragged(real x, real y)
    signal dropped()
    signal read()
    signal trashed()
    signal archived()
    width: ListView.view ? ListView.view.width : 300; height: 84
    ListView.onPooled: { back.stop(); leave.stop(); dx = 0 }
    ListView.onReused: { opacity = 1; dx = 0 }
    component T: Text { color: li.ink; font.family: Theme.fontFamily; font.pixelSize: 13; elide: Text.ElideRight; Behavior on color { ColorAnimation { duration: Theme.cFast } } }

    // Lo que asoma al deslizar
    readonly property real reach: width * 0.52
    Rectangle {
        visible: li.dx > 0; x: 8; y: 2; height: parent.height - 5; width: Math.max(0, li.dx - 6); radius: 10; color: Theme.blue; clip: true
        IconFade { anchors.verticalCenter: parent.verticalCenter; x: Math.max(14, parent.width / 2 - 10); name: li.r.unread ? "mail-read-symbolic" : "mail-unread-symbolic"; size: 20; color: "white"; scale: Math.min(1, li.dx / 60) }
    }
    Row {
        visible: li.dx < 0; anchors.right: parent.right; anchors.rightMargin: 9; y: 2; height: parent.height - 5; spacing: 4; layoutDirection: Qt.RightToLeft
        readonly property real room: Math.max(0, -li.dx - 6)
        readonly property bool all: -li.dx > li.reach
        Rectangle { height: parent.height; radius: 10; color: Theme.red; clip: true; width: parent.all ? parent.room : Math.max(0, (parent.room - 4) / 2); Behavior on width { enabled: !back.running; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                    Icon { anchors.verticalCenter: parent.verticalCenter; anchors.horizontalCenter: parent.horizontalCenter; name: "user-trash-symbolic"; size: 20; color: "white"; scale: Math.min(1, -li.dx / 90) }
                    MouseArea { anchors.fill: parent; onClicked: li.go() } }
        Rectangle { height: parent.height; radius: 10; color: "#8E5CF6"; clip: true; visible: width > 1; width: parent.all ? 0 : Math.max(0, (parent.room - 4) / 2); Behavior on width { enabled: !back.running; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
                    Icon { anchors.centerIn: parent; name: "mail-archive-symbolic"; size: 20; color: "white"; scale: Math.min(1, -li.dx / 90) }
                    MouseArea { anchors.fill: parent; onClicked: { li.archived(); back.restart() } } }
    }
    function go() { leave.restart() }
    function settle(v) {
        if (dx > width * 0.3 || (v > 700 && dx > 20)) { li.read(); back.restart() } else if (-dx > reach || (v < -1500 && dx < -60)) go()
        else if (dx < -56) { back.to = -152; back.restart() } else back.restart()
    }
    function shut() { if (dx !== 0 && !leave.running) back.restart() }
    NumberAnimation { id: back; target: li; property: "dx"; to: 0; duration: Theme.tSlow; easing: Theme.springSmooth; onStopped: to = 0 }
    NumberAnimation { id: leave; target: li; property: "dx"; to: -li.width; duration: Theme.d(190); easing.type: Easing.OutCubic; onFinished: li.trashed() }
    WheelHandler {
        orientation: Qt.Horizontal; target: null; acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse; enabled: li.can && !leave.running
        onWheel: (e) => { const d = e.pixelDelta.x || e.angleDelta.x / 4; if (Math.abs(e.angleDelta.y) >= Math.abs(e.angleDelta.x)) { e.accepted = false; return } back.stop(); li.dx = Math.max(-li.width, Math.min(li.width * 0.7, li.dx + d)); rest.restart() }
    }
    Timer { id: rest; interval: 150; onTriggered: li.settle(0) }

    Item {
        id: face
        x: li.dx; width: parent.width; height: parent.height
        Rectangle { visible: li.dx !== 0; x: 8; y: 1; width: parent.width - 17; height: parent.height - 3; radius: 10; color: Theme.windowBg }
        Rectangle { x: 8; y: 1; width: parent.width - 17; height: parent.height - 3; radius: 10; color: li.lit ? Theme.accent : li.on ? Theme.fillPressed : ma.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
        Line { x: tx.x; width: parent.width - x - 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 0; opacity: li.on ? 0 : 0.7; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
        Rectangle { x: 13; y: 14; width: 9; height: 9; radius: 5; color: li.lit ? "white" : Theme.blue; Behavior on color { ColorAnimation { duration: Theme.cPress } } scale: li.r.unread ? 1 : 0; visible: scale > 0; Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } } }
        Icon { x: 12; y: 34; size: 12; opacity: li.r.answered || li.r.forwarded ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } name: li.r.answered ? "mail-reply-symbolic" : "mail-forward-symbolic"; color: li.ink2 }
        Icon { x: 12; y: li.r.answered || li.r.forwarded ? 52 : 34; size: 12; visible: li.r.flag >= 0; name: "flag-fill-symbolic"; color: li.lit ? "white" : (li.flags[li.r.flag] || Theme.orange); Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        Face { id: av; visible: li.faces; x: 28; y: 11; size: 34; name: li.r.name || ""; mail: li.r.mail || "" }
        Column {
            id: tx
            x: li.faces ? 72 : 28; y: 8; width: parent.width - x - 20; spacing: 1
            Item {
                width: parent.width; height: 17
                T { id: who; text: li.r.who || ""; font.weight: Font.DemiBold; width: Math.min(implicitWidth, parent.width - meta.width - 8) }
                Icon { anchors.left: who.right; anchors.leftMargin: 4; anchors.verticalCenter: who.verticalCenter; size: 11; visible: !!li.r.vip; name: "starred-fill-symbolic"; color: li.lit ? "white" : "#F5B400"; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                Row {
                    id: meta
                    anchors.right: parent.right; anchors.verticalCenter: who.verticalCenter; spacing: 5
                    Icon { visible: !!li.r.files; anchors.verticalCenter: parent.verticalCenter; name: "mail-attachment-symbolic"; size: 12; color: li.ink2 }
                    T { text: li.when(li.r.date || 0); font.pixelSize: 11; color: li.ink2; Component.onCompleted: Theme.tabular(this) }
                    Rectangle { visible: li.r.count > 1; anchors.verticalCenter: parent.verticalCenter; width: Math.max(18, cn.implicitWidth + 9); height: 15; radius: 7.5; color: li.lit ? Qt.rgba(1, 1, 1, 0.24) : Theme.fillHover; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                T { id: cn; anchors.centerIn: parent; text: li.r.count || ""; font.pixelSize: 10; font.weight: Font.DemiBold; color: li.ink2 } }
                }
            }
            Item {
                width: parent.width; height: 16
                T { anchors.left: parent.left; width: parent.width - (tag.visible ? tag.width + 6 : 0); text: li.r.subject || qsTr("(sin asunto)"); font.pixelSize: 12 }
                Rectangle { id: tag; visible: li.showBox && !!li.r.box; anchors.right: parent.right; y: 1; width: Math.min(96, tg.implicitWidth + 10); height: 14; radius: 4; color: li.lit ? Qt.rgba(1, 1, 1, 0.2) : Theme.toolFill; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                            T { id: tg; anchors.centerIn: parent; width: Math.min(implicitWidth, 86); text: li.r.box || ""; font.pixelSize: 10; color: li.ink2 } }
            }
            T { width: parent.width; text: li.r.text || ""; font.pixelSize: 12; color: li.ink2; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 0.98 }
        }
        MouseArea {
            id: ma
            anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: true
            property bool mouse: true
            property point from
            property bool drag2: false
            onPressed: (m) => { from = Qt.point(m.x, m.y); drag2 = false; mouse = m.source === Qt.MouseEventNotSynthesized; preventStealing = mouse }
            onPositionChanged: (m) => { if (!mouse || !li.can || !(pressedButtons & Qt.LeftButton)) return; if (!drag2 && Math.hypot(m.x - from.x, m.y - from.y) > 7) { drag2 = true; li.lifted(m.x, m.y) } if (drag2) li.dragged(m.x, m.y) }
            onReleased: if (drag2) li.dropped()
            onCanceled: if (drag2) { drag2 = false; li.dropped() }
            onClicked: (m) => { if (!drag2) { if (li.dx !== 0) li.shut(); else li.clicked(m) } }
            onDoubleClicked: li.doubled()
        }
    }
    KeyFocus { tab: false; name: (li.r.unread ? qsTr("Sin leer") + ", " : "") + (li.r.who || "") + ", " + (li.r.subject || "") }
    readonly property var flags: [Theme.red, Theme.orange, "#F5C400", Theme.green, Theme.blue, Theme.purple, "#8E8E93"]
    function when(t) {
        if (!t) return ""; const d = new Date(t * 1000), n = AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date(), day = (x) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime(), k = Math.round((day(n) - day(d)) / 86400000), l = Qt.locale(AppConfig.language)
        return k <= 0 ? Theme.hour(d.toLocaleTimeString(l, "HH:mm")) : k === 1 ? qsTr("Ayer") : k < 7 ? d.toLocaleDateString(l, "dddd").replace(/^./, c => c.toUpperCase()) : d.getFullYear() === n.getFullYear() ? d.toLocaleDateString(l, Theme.dfmt("d MMM")) : d.toLocaleDateString(l, Theme.eng ? "M/d/yy" : "d/M/yy")
    }
}
