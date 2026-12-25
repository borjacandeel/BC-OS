import QtQuick
import BCShell

// Pantalla de bloqueo del escritorio: misma estética que el login; verifica con PAM.
Item {
    id: root
    property bool active: false
    readonly property var me: Users.users.find(u => u.name === PamAuth.currentUser)
    property string displayName: me ? me.display : PamAuth.currentUser
    signal unlocked()
    anchors.fill: parent
    z: 5000
    opacity: active ? 1 : 0
    visible: opacity > 0
    // Al arrancar ya bloqueado (se reinició el panel) sale puesto: el escritorio no se deja ver ni un instante
    property bool live: false
    Component.onCompleted: Qt.callLater(() => root.live = true)
    Behavior on opacity { id: bh1; enabled: root.live; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? Theme.durLock : Theme.durUnlock); easing.type: Easing.InOutCubic } }
    // Golden Gate: al desbloquear el reloj sube y se desvanece; al bloquear baja a su sitio
    property real lift: active ? 0 : -60
    Behavior on lift { NumberAnimation { duration: Theme.d(Theme.durUnlock); easing: Theme.springSmooth } }

    // El panel de contraseña aparece un instante después que la hora (entrada escalonada)
    property real panelIn: 0
    Timer { id: panelDelay; interval: Theme.reduced ? 0 : 120; onTriggered: root.panelIn = 1 }
    onActiveChanged: { if (active) { panel.clear(); panel.busy = false; panel.focusField(); panelDelay.restart() } else { panelDelay.stop(); panelIn = 0 } }

    Rectangle { anchors.fill: parent; color: Theme.midnight }
    // Como macOS: la pantalla de bloqueo muestra el fondo del escritorio, a su resolución (antes una imagen de
    // 1600×900 incluida en el panel, distinta del escritorio y estirada en pantallas grandes)
    // El fondo se acerca un poco al bloquear y se aleja al desbloquear (profundidad, como macOS)
    AnimatedWallpaper { anchors.fill: parent; running: root.active
                scale: root.active || Render.software ? 1 : 1.04     // sin GPU no se escala la imagen entera (coste por fotograma)
                Behavior on scale { id: bh2; NumberAnimation { duration: Theme.d(bh2.targetValue === 1 ? 520 : Theme.durUnlock); easing: Theme.springSmooth } }
                source: !Theme.gg ? "qrc:/BCShell/assets/wallpaper-login.png"
                      : Settings.wallpaper !== "" ? "file://" + Settings.wallpaper : "file:///usr/share/bc/wallpapers/liquid-abismo.jpg" }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.01, 0.04, 0.10, 0.20) }
            GradientStop { position: 1.0; color: Qt.rgba(0.01, 0.04, 0.10, 0.65) }
        }
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: panel.focusField() }

    BigClock {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.height * 0.07) + root.lift
        scale: Math.min(1, root.height / 800)
        transformOrigin: Item.Top
    }

    LoginPanel {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.height * (Theme.gg ? 0.70 : 0.42)) - root.lift * 0.4     // al desbloquear baja mientras la hora sube
        opacity: root.panelIn
        Behavior on opacity { id: bh3; NumberAnimation { duration: Theme.d(bh3.targetValue > 0 ? 380 : 160); easing: Theme.springSmooth } }
        userName: PamAuth.currentUser
        displayName: root.displayName
        placeholder: qsTr("Introduce la contraseña")
        scale: Math.min(1, root.height / 800)
        transformOrigin: Item.Top
        onSubmitted: (password) => PamAuth.verify(password)
    }

    Connections {
        target: PamAuth
        function onFinished(ok) {
            if (!root.active) return
            if (ok) { panel.busy = false; root.unlocked() }
            else panel.fail(qsTr("Contraseña incorrecta"))
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 36
        text: qsTr("Pantalla bloqueada")
        color: Qt.rgba(1, 1, 1, 0.55)
        font.family: Theme.fontFamily
        font.pixelSize: 13
        opacity: root.panelIn
        Behavior on opacity { NumberAnimation { duration: Theme.tSlower } }
    }
}
