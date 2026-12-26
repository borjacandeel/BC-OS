import QtQuick
import QtQuick.Window
import BCShell

Window {
    id: win
    visible: true
    flags: Qt.FramelessWindowHint
    visibility: Qt.platform.pluginName === "wayland" ? Window.FullScreen : Window.Windowed
    width: 1280
    height: 800
    title: qsTr("Inicio de sesión de BC OS")
    color: Theme.midnight

    property int userIndex: 0
    readonly property var userList: Users.users
    onUserIndexChanged: if (userList.length > 0) Sessions.selectFor(current.name)
    Component.onCompleted: Sessions.selectFor(current.name)
    readonly property var current: userList.length > 0 ? userList[Math.min(userIndex, userList.length - 1)] : ({ name: "bc", display: "BC" })

    // cage estira esta ventana por todas las pantallas conectadas: sin esto, la hora y la contraseña salían en el centro
    // del conjunto (a un lado de la principal, o partidas entre dos). Se dibuja en una sola, con la misma regla que el
    // escritorio (bc-display): digital antes que VGA y, si no, la más grande. Un clic en otra pantalla lo lleva a ella
    property string chosen: ""
    readonly property var areas: {
        const out = [], ss = Qt.application.screens
        if (Qt.platform.pluginName.startsWith("wayland") && ss.length > 1) {
            let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
            for (let i = 0; i < ss.length; i++) {
                const s = ss[i]
                out.push({ name: s.name, x: s.virtualX, y: s.virtualY, width: s.width, height: s.height })
                x0 = Math.min(x0, s.virtualX); y0 = Math.min(y0, s.virtualY)
                x1 = Math.max(x1, s.virtualX + s.width); y1 = Math.max(y1, s.virtualY + s.height)
            }
            // Solo si la ventana ocupa de verdad todas (con «cage -m last», por ejemplo, no)
            if (Math.abs(x1 - x0 - win.width) <= 2 && Math.abs(y1 - y0 - win.height) <= 2) {
                for (const a of out) { a.x -= x0; a.y -= y0 }
                return out
            }
        }
        return [{ name: "", x: 0, y: 0, width: win.width, height: win.height }]
    }
    readonly property var mainArea: {
        let best = areas[0]
        const rank = (a) => (a.name === win.chosen && a.name !== "" ? 2e9 : 0) + (/^(VGA|DVI-A)/i.test(a.name) ? 0 : 1e9) + a.width * a.height
        for (const a of areas) if (rank(a) > rank(best)) best = a
        return best
    }

    Wallpaper { anchors.fill: parent; visible: !Theme.gg; source: "qrc:/BCShell/assets/wallpaper-login.png" }
    // Golden Gate: el fondo del usuario (copia en /var/lib/bc-greeter), igual que en la pantalla de bloqueo
    Repeater {
        model: win.areas
        Item {
            id: bg
            required property var modelData
            x: modelData.x; y: modelData.y; width: modelData.width; height: modelData.height; clip: true
            Image {
                id: wall
                // Quieto y a su medida: es el mismo que se ve antes (escritorio, arranque) y después
                visible: Theme.gg; anchors.fill: parent; smooth: true; asynchronous: ready      // el primero, ya puesto cuando sale la ventana
                property bool ready: false
                opacity: status === Image.Ready || ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
                onStatusChanged: if (status === Image.Ready) { ready = true; if (old.opacity > 0) oldOut.start() }
                                sourceSize: Qt.size(Math.max(640, bg.width), Math.max(400, bg.height))
                source: "image://fondo/" + encodeURIComponent("/var/lib/bc-greeter/fondo-" + bg.who)
            }
            // Al elegir otro usuario, su fondo se funde con el del anterior (que se queda hasta que el nuevo está listo)
            property string who: win.current.name
            readonly property string whoNow: win.current.name
            onWhoNowChanged: { if (Theme.gg && wall.ready && !Theme.reduced) { oldOut.stop(); old.source = wall.source; old.opacity = 1 } who = whoNow }
            Image { id: old; opacity: 0; visible: opacity > 0; anchors.fill: parent; smooth: true; sourceSize: wall.sourceSize }
            NumberAnimation { id: oldOut; target: old; property: "opacity"; to: 0; duration: Theme.tSlower; easing.type: Easing.InOutQuad; onFinished: old.source = "" }
            Rectangle {
                anchors.fill: parent; opacity: win.stage(0, 0.7) * (1 - win.out)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0.01, 0.04, 0.10, 0.20) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.01, 0.04, 0.10, 0.65) }
                }
            }
            // Pantalla secundaria: solo el fondo y cómo traer aquí el inicio de sesión
            Text {
                visible: bg.modelData.name !== win.mainArea.name
                anchors.horizontalCenter: parent.horizontalCenter; y: Math.round(parent.height * 0.9)
                width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                text: qsTr("Haz clic para iniciar sesión en esta pantalla"); opacity: win.eBottom * (1 - win.out)
                color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.fontFamily; font.pixelSize: 13
            }
            MouseArea { anchors.fill: parent; enabled: win.areas.length > 1
                        onClicked: { win.chosen = bg.modelData.name; panel.focusField() } }
        }
    }

    // Entrada escalonada como macOS: primero la hora (baja a su sitio), luego el usuario y la contraseña (suben) y al
    // final los botones de abajo. «out»: salida al iniciar sesión (la hora sube, el panel baja y todo se desvanece).
    property real enter: 0
    NumberAnimation on enter { from: 0; to: 1; duration: Theme.dur(900); easing.type: Easing.Linear; running: true }
    function stage(a, b) { const t = Math.max(0, Math.min(1, (enter - a) / (b - a))); return 1 - Math.pow(1 - t, 3) }   // OutCubic por tramo
    readonly property real eClock: stage(0, 0.7)
    readonly property real ePanel: stage(0.15, 0.85)
    readonly property real eBottom: stage(0.35, 1)
    property real out: 0
    MouseArea { anchors.fill: parent; z: 2000; enabled: win.out > 0; visible: enabled; hoverEnabled: true; cursorShape: Qt.BlankCursor; acceptedButtons: Qt.AllButtons }

    Item {
        id: scr
        x: win.mainArea.x; y: win.mainArea.y; width: win.mainArea.width; height: win.mainArea.height

        BigClock {
            h24: Settings.hours24(win.current.name)          // como la tenga cada usuario
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(scr.height * 0.07) - (1 - win.eClock) * 24 - win.out * 40
            opacity: win.eClock * (1 - win.out)
            scale: Math.min(1, scr.height / 800)
            transformOrigin: Item.Top
        }

        LoginPanel {
            id: panel
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(scr.height * (Theme.gg ? 0.635 : 0.42)) + (1 - win.ePanel) * 28 + win.out * 24
            opacity: win.ePanel * (1 - win.out)
            userName: win.current.name
            displayName: win.current.display
            scale: Math.min(1, scr.height / 800)
            transformOrigin: Item.Top
            onSubmitted: (password) => Greetd.login(win.current.name, password)
            Component.onCompleted: focusField()
        }

        // Entorno de escritorio: pastilla discreta bajo la contraseña (pulsar alterna BC OS / Dotfiles), como el menú de
        // sesión de los logins de macOS con varias opciones
        Rectangle {
            visible: Sessions.sessions.length > 1
            x: parent.width - width - 24; y: parent.height - height - 24
            height: 26; width: Math.ceil(sesT.implicitWidth) + 34; radius: 13
            Behavior on width { enabled: win.enter === 1; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
            color: sesM.pressed ? Qt.rgba(1, 1, 1, 0.3) : sesM.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.12)
            Behavior on color { ColorAnimation { duration: Theme.cHover } }
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
            opacity: win.eBottom * (1 - win.out)
            TextFade { id: sesT; anchors.centerIn: parent; anchors.horizontalCenterOffset: -5
                   text: Sessions.sessions.length ? Sessions.sessions[Math.max(0, Sessions.current)].name : ""
                   color: Theme.white; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
            Text { anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; anchors.rightMargin: 10
                   text: "⌄"; color: Qt.rgba(1, 1, 1, 0.7); font.pixelSize: 11 }
            MouseArea { id: sesM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { Sessions.current = (Sessions.current + 1) % Sessions.sessions.length; panel.focusField() } }
        }

        // Selector de usuario (solo si hay más de uno).
        Row {
            visible: win.userList.length > 1
            anchors.horizontalCenter: parent.horizontalCenter
            // Encima del avatar (el panel está escalado desde arriba: su «bottom» no coincide con lo que se ve y la fila
            // acababa encima de los botones de Reposo/Reiniciar)
            y: panel.y - height - 18
            spacing: 12
            opacity: win.eBottom * (1 - win.out)
            Repeater {
                model: win.userList
                Rectangle {
                    width: 38; height: 38; radius: 19
                    color: Qt.rgba(1, 1, 1, index === win.userIndex ? 0.9 : usm.pressed ? 0.36 : usm.containsMouse ? 0.28 : 0.18)
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    Avatar { anchors.centerIn: parent; width: 34; user: modelData.name; display: modelData.display
                             from: "transparent"; to: "transparent"; ink: index === win.userIndex ? Theme.midnight : Theme.white; Behavior on ink { ColorAnimation { duration: Theme.cFast } } }
                    MouseArea { id: usm; anchors.fill: parent; hoverEnabled: true; onClicked: { win.userIndex = index; panel.clear(); panel.focusField() } }
                }
            }
        }

        // macOS: Reposo, Reiniciar y Apagar abajo, con iconos redondos de vidrio y su nombre
        Row {
            visible: Theme.gg
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: Math.round(34 * Math.min(1, scr.height / 800))
            spacing: 34
            opacity: win.eBottom * (1 - win.out)
            Repeater {
                model: [ { i: Icons.suspend, t: qsTr("Reposo"), a: "suspend" }, { i: Icons.reboot, t: qsTr("Reiniciar"), a: "reboot" },
                         { i: Icons.shutdown, t: qsTr("Apagar"), a: "poweroff" } ]
                Column {
                    required property var modelData
                    spacing: 6
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 40; height: 40; radius: 20
                        color: pbm.pressed ? Qt.rgba(1, 1, 1, 0.36) : pbm.containsMouse ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(1, 1, 1, 0.14)
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                        Behavior on color { ColorAnimation { duration: Theme.cFast } }
                        Icon { anchors.centerIn: parent; name: modelData.i; size: 18; color: Theme.white }
                        MouseArea { id: pbm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dialog.open(modelData.a) }
                    }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.t; color: Qt.rgba(1, 1, 1, 0.85)
                           font.family: Theme.fontFamily; font.pixelSize: 12 }
                }
            }
        }
        Rectangle {
            visible: false
            x: parent.width - width - 14; y: 9; width: 28; height: 28; radius: 14
            color: pwm.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0); Behavior on color { ColorAnimation { duration: Theme.cPress } } opacity: win.eBottom * (1 - win.out)
            Icon { anchors.centerIn: parent; name: Icons.shutdown; size: 16; color: Theme.white }
            MouseArea { id: pwm; anchors.fill: parent; hoverEnabled: true; onClicked: pwMenu.visible = !pwMenu.visible }
        }
        Column {
            id: pwMenu; visible: false
            x: parent.width - width - 14; y: 42; width: 170
            Repeater {
                model: [ { t: qsTr("Suspender"), a: "suspend" }, { t: qsTr("Reiniciar…"), a: "reboot" }, { t: qsTr("Apagar…"), a: "poweroff" } ]
                Rectangle {
                    required property var modelData
                    width: 170; height: 30; radius: 8; color: mi.containsMouse ? Theme.accent : Qt.rgba(0.12, 0.12, 0.16, 0.86); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                    Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: modelData.t; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    MouseArea { id: mi; anchors.fill: parent; hoverEnabled: true; onClicked: { pwMenu.visible = false; dialog.open(modelData.a) } }
                }
            }
        }
        Row {
            visible: !Theme.gg
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round(36 * Math.min(1, scr.height / 800))
            spacing: 26
            opacity: win.eBottom * (1 - win.out)
            PowerButton { icon: Icons.suspend; label: qsTr("Suspender"); onClicked: dialog.open("suspend") }
            PowerButton { icon: Icons.reboot; label: qsTr("Reiniciar"); onClicked: dialog.open("reboot") }
            PowerButton { icon: Icons.shutdown; label: qsTr("Apagar"); onClicked: dialog.open("poweroff") }
        }

        PowerDialog {
            id: dialog
            onConfirmed: (a) => { if (a === "suspend") Power.suspend(); else { win.leaving = a; goodbye.restart() } }
            onCancelled: panel.focusField()
        }
    }

    SequentialAnimation {
        id: leave
        NumberAnimation { target: win; property: "out"; to: 1; duration: Theme.tSlower; easing.type: Easing.InOutCubic }
        PauseAnimation { duration: 60 }          // que el último fotograma llegue a la pantalla: es el que se queda
        ScriptAction { script: { if (Sessions.currentId === "bc") Power.hold(); Qt.quit() } }      // otro entorno no sabría pedirla
    }

    Connections {
        target: Greetd
        function onAuthFailed(message) { panel.fail(message) }
        function onErrorOccurred(message) { panel.fail(message) }
        function onSucceeded() { leave.start() }
    }
    // Nunca a negro: al entrar, al apagar y al reiniciar se va todo menos el fondo, que sigue en pantalla (bc-telon) hasta que
    // el escritorio pone el suyo, el mismo. Y al llegar a esta pantalla, igual al revés
    property string leaving: ""
    Text {
        id: bye
        x: scr.x + (scr.width - width) / 2; y: scr.y + Math.round(scr.height * 0.86)
        text: win.leaving === "reboot" ? qsTr("Reiniciando…") : qsTr("Apagando…")
        color: Qt.rgba(1, 1, 1, 0.9); font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Medium
        opacity: 0; visible: opacity > 0
    }
    SequentialAnimation {
        id: goodbye
        NumberAnimation { target: win; property: "out"; to: 1; duration: Theme.d(460); easing.type: Easing.InOutQuad }
        NumberAnimation { target: bye; property: "opacity"; to: 1; duration: Theme.d(300); easing.type: Easing.OutQuad }
        PauseAnimation { duration: 60 }
        ScriptAction { script: Power.leave(win.leaving) }
        PauseAnimation { duration: 15000 }       // si el sistema no ha dejado, vuelve
        NumberAnimation { target: bye; property: "opacity"; to: 0; duration: Theme.d(200) }
        NumberAnimation { target: win; property: "out"; to: 0; duration: Theme.d(460); easing.type: Easing.InOutQuad }
    }
}
