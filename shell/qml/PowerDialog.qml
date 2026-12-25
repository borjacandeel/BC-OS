import QtQuick
import BCShell

// Confirmación de apagar / reiniciar / suspender / cerrar sesión, con cuenta atrás.
Item {
    id: root
    property string action: ""
    property int remaining: 60
    signal confirmed(string action)
    signal cancelled()
    visible: opacity > 0
    property bool shown: false
    opacity: shown ? 1 : 0
    anchors.fill: parent
    z: 900

    readonly property var texts: ({
        poweroff: { title: qsTr("¿Quieres apagar el equipo ahora?"), button: qsTr("Apagar"), icon: Icons.shutdown, countdown: true },
        reboot: { title: qsTr("¿Quieres reiniciar el equipo ahora?"), button: qsTr("Reiniciar"), icon: Icons.reboot, countdown: true },
        suspend: { title: qsTr("¿Quieres suspender el equipo?"), button: qsTr("Suspender"), icon: Icons.suspend, countdown: false },
        logout: { title: qsTr("¿Quieres cerrar la sesión?"), button: qsTr("Cerrar sesión"), icon: Icons.logout, countdown: true }
    })
    readonly property var current: texts[action] || texts.poweroff

    function open(a) {
        action = a
        remaining = 60
        shown = true
        card.forceActiveFocus()
        if (current.countdown) tick.restart()
    }
    function close() { tick.stop(); shown = false }

    Behavior on opacity { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }

    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            root.remaining -= 1
            if (root.remaining <= 0) { stop(); root.confirmed(root.action); root.close() }
        }
    }

    Rectangle { anchors.fill: parent; color: Theme.scrim }
    MouseArea { anchors.fill: parent; enabled: root.shown; onClicked: { root.close(); root.cancelled() } }

    Rectangle {
        id: card
        width: 400; height: 250
        radius: Theme.dialogRadius
        anchors.centerIn: parent
        color: Theme.gg ? Theme.popupFill : Qt.rgba(0.10, 0.15, 0.30, 0.96)
        border.width: 1
        border.color: Theme.hairline
        // Crece un poco al llegar (sin GPU, solo sube: escalar la tarjeta entera por software cuesta)
        property real t: root.shown ? 1 : 0
        Behavior on t { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } }
        scale: Render.scaleAnimations ? 0.94 + 0.06 * t : 1
        anchors.verticalCenterOffset: Render.scaleAnimations ? 0 : Math.round((1 - t) * 10)
        focus: true
        Keys.onEscapePressed: { root.close(); root.cancelled() }
        Keys.onReturnPressed: { root.close(); root.confirmed(root.action) }
        MouseArea { anchors.fill: parent }

        Rectangle {
            id: badge
            width: 64; height: 64; radius: 32
            anchors.horizontalCenter: parent.horizontalCenter
            y: 26
            color: Theme.fill
            Icon { anchors.centerIn: parent; name: root.current.icon; size: 32; color: Theme.textPrimary }
        }
        Text {
            id: title
            anchors.top: badge.bottom
            anchors.topMargin: 16
            width: parent.width - 48
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.current.title
            color: Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: 20; font.letterSpacing: Theme.track(19)
            font.weight: Font.DemiBold
        }
        Text {
            anchors.top: title.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.current.countdown
            text: qsTr("Se hará automáticamente en %1 s.").arg(root.remaining)
            color: Theme.textSecondary
            font.family: Theme.fontFamily
            font.pixelSize: 14
        }
        Row {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 22
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 14
            Rectangle {
                width: 150; height: 34; radius: 17
                color: cancelArea.pressed ? Theme.fillPressed : cancelArea.containsMouse ? Theme.fillHover : Theme.fill
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                Text { anchors.centerIn: parent; text: qsTr("Cancelar"); color: Theme.textPrimary
                       font.family: Theme.fontFamily; font.pixelSize: 14 }
                MouseArea { id: cancelArea; anchors.fill: parent; hoverEnabled: true; enabled: root.shown
                            onClicked: { root.close(); root.cancelled() } }
            }
            Rectangle {
                width: 150; height: 34; radius: 17
                color: okArea.pressed ? Theme.accentSelected : okArea.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                Text { anchors.centerIn: parent; text: root.current.button; color: Theme.white
                       font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Medium }
                MouseArea { id: okArea; anchors.fill: parent; hoverEnabled: true; enabled: root.shown
                            onClicked: { root.close(); root.confirmed(root.action) } }
            }
        }
    }
}
